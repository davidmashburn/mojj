import Std

/-! Mathematical integers only. This model does not claim equivalence of
Int64 overflow, Float64 rounding, or ordinary Mojj evaluation failures. -/
namespace PolynomialPilot

inductive Tree where
  | variable
  | integer (value : Int)
  | add (left right : Tree)
  | subtract (left right : Tree)
  | multiply (left right : Tree)
  | square (argument : Tree)
  deriving Repr

def evalTree (x : Int) : Tree → Int
  | .variable => x
  | .integer n => n
  | .add a b => evalTree x a + evalTree x b
  | .subtract a b => evalTree x a - evalTree x b
  | .multiply a b => evalTree x a * evalTree x b
  | .square a => evalTree x a * evalTree x a

-- Ascending coefficients, interpreted independently of tree extraction.
def evalCoefficients (x : Int) : List Int → Int
  | [] => 0
  | c :: cs => c + x * evalCoefficients x cs

end PolynomialPilot


/-! Checked Int64 model for one authored polynomial phrase. All arithmetic is
mathematical Int followed by an explicit Int64 range check, mirroring the native
Int128 helpers. No native_decide, external axioms, or unchecked machine arithmetic.
-/
namespace CheckedPolynomialTrial

def intMin : Int := -9223372036854775808
def intMax : Int := 9223372036854775807
def radius : Int := 3037000499

def Fits (z : Int) : Prop := intMin ≤ z ∧ z ≤ intMax
instance (z : Int) : Decidable (Fits z) := inferInstanceAs (Decidable (_ ∧ _))

def SourceDomain (x : Int) : Prop := -3037000499 ≤ x ∧ x ≤ 3037000498
instance (x : Int) : Decidable (SourceDomain x) := inferInstanceAs (Decidable (_ ∧ _))

def HornerDomain (x : Int) : Prop := -4611686018427387904 ≤ x ∧ x ≤ 4611686018427387903
instance (x : Int) : Decidable (HornerDomain x) := inferInstanceAs (Decidable (_ ∧ _))

inductive Failure where
  | add | subtract | multiply
  deriving DecidableEq, Repr

deriving instance DecidableEq for Except

def checked (failure : Failure) (z : Int) : Except Failure Int :=
  if Fits z then .ok z else .error failure

-- The repeated x+1 is evaluated twice, before left multiplication. The right
-- square is evaluated only after the left product succeeds. Errors short-circuit.
def source (x : Int) : Except Failure Int := do
  let a ← checked .add (x + 1)
  let b ← checked .add (x + 1)
  let left ← checked .multiply (a * b)
  let right ← checked .multiply (x * x)
  checked .subtract (left - right)

-- CheckedPolynomial.evaluate_int starts at leading coefficient 2 for [1, 2],
-- then multiplies by x and adds coefficient 1, each checked separately.
def horner (x : Int) : Except Failure Int := do
  let product ← checked .multiply (2 * x)
  checked .add (product + 1)

def guarded (x : Int) : Except Failure Int :=
  if SourceDomain x then horner x else source x

theorem integer_identity (x : Int) :
    (x + 1) * (x + 1) - x * x = 2 * x + 1 := by
  simp only [Int.add_mul, Int.mul_add, Int.one_mul, Int.mul_one]
  omega

theorem square_fits_iff (x : Int) :
    Fits (x * x) ↔ -radius ≤ x ∧ x ≤ radius := by
  unfold Fits intMin intMax radius
  have nonneg : 0 ≤ x * x := by
    by_cases hx : 0 ≤ x
    · exact Int.mul_nonneg hx hx
    · exact Int.mul_nonneg_of_nonpos_of_nonpos (by omega) (by omega)
  constructor
  · intro h
    constructor
    · by_cases good : -3037000499 ≤ x
      · exact good
      have hx : x ≤ -3037000500 := by omega
      have hprod := Int.mul_le_mul_of_nonpos_right hx (show x ≤ 0 by omega)
      have hprod2 := Int.mul_le_mul_of_nonpos_left (by omega : (-3037000500 : Int) ≤ 0) hx
      omega
    · by_cases good : x ≤ 3037000499
      · exact good
      have hx : 3037000500 ≤ x := by omega
      have hprod := Int.mul_le_mul_of_nonneg_right hx (show 0 ≤ x by omega)
      have hprod2 := Int.mul_le_mul_of_nonneg_left hx (by omega : (0 : Int) ≤ 3037000500)
      omega
  · intro h
    have h1 := Int.mul_nonneg (show 0 ≤ 3037000499 - x by omega)
      (show 0 ≤ 3037000499 + x by omega)
    have hid : (3037000499 - x) * (3037000499 + x) =
        9223372030926249001 - x * x := by grind
    omega

theorem source_bounds_iff (x : Int) :
    Fits (x + 1) ∧ Fits ((x + 1) * (x + 1)) ∧ Fits (x * x) ∧
      Fits ((x + 1) * (x + 1) - x * x) ↔ SourceDomain x := by
  rw [square_fits_iff, square_fits_iff, integer_identity]
  unfold Fits intMin intMax radius SourceDomain
  omega

theorem source_success_iff (x v : Int) :
    source x = .ok v ↔ SourceDomain x ∧ v = 2 * x + 1 := by
  have h := source_bounds_iff x
  by_cases ha : Fits (x + 1) <;>
    by_cases hl : Fits ((x + 1) * (x + 1)) <;>
    by_cases hr : Fits (x * x) <;>
    by_cases hd : Fits ((x + 1) * (x + 1) - x * x) <;>
    simp_all [source, checked, bind, Except.bind, integer_identity, eq_comm]


theorem horner_success_iff (x v : Int) :
    horner x = .ok v ↔ HornerDomain x ∧ v = 2 * x + 1 := by
  have h : Fits (2 * x) ∧ Fits (2 * x + 1) ↔ HornerDomain x := by
    unfold Fits intMin intMax HornerDomain
    omega
  by_cases hm : Fits (2 * x) <;> by_cases ha : Fits (2 * x + 1) <;>
    simp_all [horner, checked, bind, Except.bind, eq_comm]

theorem source_domain_machine_input (x : Int) (h : SourceDomain x) : Fits x := by
  unfold SourceDomain at h
  unfold Fits intMin intMax
  omega

theorem source_domain_horner_domain (x : Int) (h : SourceDomain x) : HornerDomain x := by
  unfold SourceDomain at h
  unfold HornerDomain
  omega

-- Precisely the inputs where both evaluations succeed with the same value.
-- Outside this interval they may both fail; that is not successful agreement.
theorem successful_agreement_iff (x : Int) :
    (∃ v, source x = .ok v ∧ horner x = .ok v) ↔ SourceDomain x := by
  constructor
  · rintro ⟨v, hs, _⟩
    exact ((source_success_iff x v).mp hs).1
  · intro h
    exact ⟨2 * x + 1, (source_success_iff _ _).mpr ⟨h, rfl⟩,
      (horner_success_iff _ _).mpr ⟨source_domain_horner_domain x h, rfl⟩⟩

-- Exact equality of modeled results, including the Failure constructor on
-- failure, for every Int (and hence every Int64 input). No catch-and-ignore.
theorem guarded_eq_source (x : Int) : guarded x = source x := by
  by_cases h : SourceDomain x
  · have hs := (source_success_iff x (2 * x + 1)).mpr ⟨h, rfl⟩
    have hh := (horner_success_iff x (2 * x + 1)).mpr
      ⟨source_domain_horner_domain x h, rfl⟩
    simp [guarded, h, hs, hh]
  · simp [guarded, h]

theorem guard_preserves_failures (x : Int) (e : Failure) :
    guarded x = .error e ↔ source x = .error e := by
  rw [guarded_eq_source]

-- Concrete kernel-checked controls at both endpoints and the adjacent failures.
theorem endpoints :
    source (-3037000499) = .ok (-6074000997) ∧
    source 3037000498 = .ok 6074000997 := by decide

theorem unconditional_replacement_changes_success :
    source (-3037000500) = .error .multiply ∧
    horner (-3037000500) = .ok (-6074000999) ∧
    source 3037000499 = .error .multiply ∧
    horner 3037000499 = .ok 6074000999 := by decide

-- At MAX the very first x+1 fails. At MIN x+1 succeeds, but the left
-- square fails. These failures occur before the right square/subtraction.
theorem extrema_and_order :
    checked .add (intMax + 1) = .error .add ∧
    source intMax = .error .add ∧
    checked .add (intMin + 1) = .ok (intMin + 1) ∧
    source intMin = .error .multiply ∧
    horner intMin = .error .multiply ∧
    horner intMax = .error .multiply := by decide

end CheckedPolynomialTrial

#print axioms CheckedPolynomialTrial.integer_identity
#print axioms CheckedPolynomialTrial.square_fits_iff
#print axioms CheckedPolynomialTrial.source_bounds_iff
#print axioms CheckedPolynomialTrial.source_success_iff
#print axioms CheckedPolynomialTrial.horner_success_iff
#print axioms CheckedPolynomialTrial.source_domain_machine_input
#print axioms CheckedPolynomialTrial.source_domain_horner_domain
#print axioms CheckedPolynomialTrial.successful_agreement_iff
#print axioms CheckedPolynomialTrial.guarded_eq_source
#print axioms CheckedPolynomialTrial.guard_preserves_failures
#print axioms CheckedPolynomialTrial.endpoints
#print axioms CheckedPolynomialTrial.unconditional_replacement_changes_success
#print axioms CheckedPolynomialTrial.extrema_and_order

-- Appended after the existing mathematical model and this trial's checked model.
-- exportedTree and exportedCoefficients below come from the real exporter.
open PolynomialPilot CheckedPolynomialTrial

def evalCheckedTree (x : Int) : Tree → Except Failure Int
  | .variable => .ok x
  | .integer n => .ok n
  | .add a b => do
      let left ← evalCheckedTree x a
      let right ← evalCheckedTree x b
      checked .add (left + right)
  | .subtract a b => do
      let left ← evalCheckedTree x a
      let right ← evalCheckedTree x b
      checked .subtract (left - right)
  | .multiply a b => do
      let left ← evalCheckedTree x a
      let right ← evalCheckedTree x b
      checked .multiply (left * right)
  | .square a => do
      let value ← evalCheckedTree x a
      checked .multiply (value * value)

-- Explicit leading coefficient, then descending tail: no extra zero*x or
-- multiplication by x after the constant. Empty/canonical checks stay native.
def evalCheckedHorner (x acc : Int) : List Int → Except Failure Int
  | [] => .ok acc
  | c :: cs => do
      let product ← checked .multiply (acc * x)
      let value ← checked .add (product + c)
      evalCheckedHorner x value cs

-- bind associativity follows by cases on the first result; no semantic premise.
theorem checked_bind_assoc (a : Except Failure Int)
    (f g : Int → Except Failure Int) :
    Except.bind (Except.bind a f) g = Except.bind a (fun x => Except.bind (f x) g) := by
  cases a <;> rfl
#print axioms checked_bind_assoc

theorem checked_ok_bind (x : Int) (f : Int → Except Failure Int) :
    Except.bind (.ok x) f = f x := by rfl
#print axioms checked_ok_bind

theorem checked_bind_ok (a : Except Failure Int) :
    Except.bind a Except.ok = a := by cases a <;> rfl
#print axioms checked_bind_ok

def exportedTree : Tree := (Tree.subtract (Tree.multiply (Tree.add Tree.variable (Tree.integer (1))) (Tree.add Tree.variable (Tree.integer (1)))) (Tree.multiply Tree.variable Tree.variable))
def exportedCoefficients : List Int := [1, 2]
def exportedLeading : Int := 2
def exportedTail : List Int := [1]

theorem exported_integer_equation (x : Int) :
    evalTree x exportedTree = evalCoefficients x exportedCoefficients := by
  simp [exportedTree, exportedCoefficients, evalTree, evalCoefficients] <;> grind
#print axioms exported_integer_equation

theorem exported_tree_correspondence (x : Int) :
    evalCheckedTree x exportedTree = source x := by
  simp only [exportedTree, evalCheckedTree, source, bind, checked_ok_bind, checked_bind_assoc]
#print axioms exported_tree_correspondence

theorem exported_coefficients_order :
    exportedLeading :: exportedTail = exportedCoefficients.reverse := by decide
#print axioms exported_coefficients_order

theorem exported_horner_correspondence (x : Int) :
    evalCheckedHorner x exportedLeading exportedTail = horner x := by
  simp only [exportedLeading, exportedTail, evalCheckedHorner, horner, bind, checked_bind_ok]
#print axioms exported_horner_correspondence

theorem exported_success_iff (x v : Int) :
    evalCheckedTree x exportedTree = .ok v ↔ SourceDomain x ∧ v = 2 * x + 1 := by
  rw [exported_tree_correspondence, source_success_iff]
#print axioms exported_success_iff

theorem exported_guarded_equivalence (x : Int) :
    (if SourceDomain x then evalCheckedHorner x exportedLeading exportedTail
     else evalCheckedTree x exportedTree) = evalCheckedTree x exportedTree := by
  simp only [exported_tree_correspondence, exported_horner_correspondence]
  exact guarded_eq_source x
#print axioms exported_guarded_equivalence
