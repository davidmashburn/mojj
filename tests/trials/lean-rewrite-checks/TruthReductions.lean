import Init

/-!
Pure lane models for truth reductions and wrapping Int64 addition. `truth`
is an arbitrary total Boolean test, so the theorems cover every finite lane,
including empty lanes, independently of its element type. A caller must still
connect that test to Mojo/NumPy truth conversion (including NaNs and signed
zeros), and connect lane extraction, output shapes, dtypes and errors to the
implementation. These proofs establish extensional results, not evaluation
cost or the absence of runtime/allocation failures.

`Word` uses the same modulo-2^64 addition as an Int64 reduction. Signed
interpretation is explicit through `BitVec.toInt`; no mathematical-Int
associativity claim is substituted for a floating-point sum.
-/
namespace TruthReductions

abbrev Word := BitVec 64

def boolWord (b : Bool) : Word := BitVec.ofNat 64 b.toNat

def logicalNot (truth : α → Bool) (x : α) : Bool := !(truth x)

-- Only the sum widens its Boolean input to Int64.
def widenedDoubleNot (truth : α → Bool) (x : α) : Word :=
  boolWord (logicalNot id (logicalNot truth x))

theorem widenedDoubleNot_eq (truth : α → Bool) (x : α) :
    widenedDoubleNot truth x = boolWord (truth x) := by
  simp [widenedDoubleNot, logicalNot]

-- The conditional branches model early exit in the primitive reductions.
def anyEarly (truth : α → Bool) : List α → Bool
  | [] => false
  | x :: xs => if truth x then true else anyEarly truth xs

def allEarly (truth : α → Bool) : List α → Bool
  | [] => true
  | x :: xs => if truth x then allEarly truth xs else false

theorem any_as_not_all_not (truth : α → Bool) (xs : List α) :
    anyEarly truth xs =
      !(allEarly id (xs.map (logicalNot truth))) := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    simp only [anyEarly, List.map_cons, allEarly, logicalNot, id_eq]
    cases h : truth x <;> simp_all

theorem all_as_not_any_not (truth : α → Bool) (xs : List α) :
    allEarly truth xs =
      !(anyEarly id (xs.map (logicalNot truth))) := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    simp only [allEarly, List.map_cons, anyEarly, logicalNot, id_eq]
    cases h : truth x <;> simp_all

def countNonzero (truth : α → Bool) : List α → Nat
  | [] => 0
  | x :: xs => (truth x).toNat + countNonzero truth xs

theorem countNonzero_le_length (truth : α → Bool) (xs : List α) :
    countNonzero truth xs ≤ xs.length := by
  induction xs with
  | nil => simp [countNonzero]
  | cons x xs ih =>
    cases h : truth x <;> simp [countNonzero, h] <;> omega

-- A mathematical fixed-width sum. Modular addition is associative; the
-- cumulative model below explicitly uses the other association (foldl).
def numpyInt64Sum (xs : List Word) : Word := xs.foldr (· + ·) 0

theorem sum_double_logicalNot_mod (truth : α → Bool) (xs : List α) :
    numpyInt64Sum (xs.map (widenedDoubleNot truth)) =
      BitVec.ofNat 64 (countNonzero truth xs) := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    simp only [List.map_cons, numpyInt64Sum, List.foldr_cons,
      widenedDoubleNot_eq, countNonzero] at ih ⊢
    rw [ih, BitVec.ofNat_add]
    rfl

-- The modular equality above has no size restriction. A signed nonnegative
-- count needs this bound; at 2^63 true elements it would be Int64.MIN.
theorem sum_double_logicalNot_int64 (truth : α → Bool) (xs : List α)
    (fits : xs.length < 2^63) :
    (numpyInt64Sum (xs.map (widenedDoubleNot truth))).toInt =
      (countNonzero truth xs : Int) := by
  rw [sum_double_logicalNot_mod]
  have countBound : countNonzero truth xs < 2^63 :=
    Nat.lt_of_le_of_lt (countNonzero_le_length truth xs) fits
  have unsignedBound : countNonzero truth xs < 2^64 := by omega
  have value : (BitVec.ofNat 64 (countNonzero truth xs)).toNat =
      countNonzero truth xs := by
    simp [BitVec.toNat_ofNat, Nat.mod_eq_of_lt unsignedBound]
  rw [BitVec.toInt_eq_toNat_of_lt (by rw [value]; omega), value]

theorem sum_double_logicalNot_nonnegative (truth : α → Bool) (xs : List α)
    (fits : xs.length < 2^63) :
    0 ≤ (numpyInt64Sum (xs.map (widenedDoubleNot truth))).toInt := by
  rw [sum_double_logicalNot_int64 truth xs fits]
  exact Int.natCast_nonneg _

theorem foldl_add_eq_acc_add_sum (xs : List Word) (acc : Word) :
    xs.foldl (· + ·) acc = acc + numpyInt64Sum xs := by
  induction xs generalizing acc with
  | nil => simp [numpyInt64Sum]
  | cons x xs ih =>
    simp [List.foldl_cons, numpyInt64Sum, ih, BitVec.add_assoc]

-- scanl includes the initial zero; NumPy cumsum omits that seed.
def cumulativeInt64Sum (xs : List Word) : List Word :=
  (xs.scanl (· + ·) 0).tail

theorem last_cumulativeInt64Sum (xs : List Word) (nonempty : xs ≠ []) :
    (cumulativeInt64Sum xs).getLast? = some (numpyInt64Sum xs) := by
  cases xs with
  | nil => contradiction
  | cons x xs =>
    simp [cumulativeInt64Sum, List.getLast?_scanl,
      foldl_add_eq_acc_add_sum, numpyInt64Sum]

theorem empty_truth_reductions (truth : α → Bool) :
    anyEarly truth [] = false ∧ allEarly truth [] = true ∧
      countNonzero truth [] = 0 ∧
      numpyInt64Sum (([] : List α).map (widenedDoubleNot truth)) = 0 ∧
      (cumulativeInt64Sum []).getLast? = none := by
  exact ⟨rfl, rfl, rfl, rfl, rfl⟩

/-!
The finite list below is the lane already produced by `ravel`, in its original
order. `truth` remains the arbitrary total Boolean test from the existing file;
its identification with `(unequal bind 0)` is a separate implementation boundary.

The insertion model keeps empty, singleton, and longer inputs distinct. It
starts a nonempty reduction with its final element, as `Insert.monad` does.
No associativity or reordering is used to describe the longer-input fold.
-/

def andInsert : List Bool → Bool
  | [] => true
  | [b] => b
  | b :: c :: bs => b && andInsert (c :: bs)

/-- Exact ordered right fold: the final input supplies the initial value. -/
theorem andInsert_ordered_right_fold (before : List Bool) (last : Bool) :
    andInsert (before ++ [last]) = before.foldr (· && ·) last := by
  induction before with
  | nil => rfl
  | cons b bs ih =>
    cases bs with
    | nil => rfl
    | cons c cs =>
      simpa only [List.cons_append, andInsert, List.foldr_cons] using
        congrArg (fun tail => b && tail) ih

/-- Lane model of `(and insert) of (unequal bind 0) of ravel`. -/
def allByInsert (truth : α → Bool) (raveled : List α) : Bool :=
  andInsert (raveled.map truth)

theorem allByInsert_longer (truth : α → Bool) (x y : α) (xs : List α) :
    allByInsert truth (x :: y :: xs) =
      (truth x && allByInsert truth (y :: xs)) := rfl

theorem allByInsert_ordered_right_fold (truth : α → Bool)
    (before : List α) (last : α) :
    allByInsert truth (before ++ [last]) =
      (before.map truth).foldr (· && ·) (truth last) := by
  simpa only [allByInsert, List.map_append, List.map_cons, List.map_nil] using
    andInsert_ordered_right_fold (before.map truth) (truth last)

/-- The constructive phrase agrees with the primitive lane's result. -/
theorem allByInsert_eq_allEarly (truth : α → Bool) (xs : List α) :
    allByInsert truth xs = allEarly truth xs := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    cases xs with
    | nil =>
      cases h : truth x <;> simp [allByInsert, andInsert, allEarly, h]
    | cons y ys =>
      rw [allByInsert_longer, ih]
      cases h : truth x <;> simp [allEarly, h]

/-- Derived `any`: logical not after all of the negated input lane. -/
def anyByNotAllNot (truth : α → Bool) (raveled : List α) : Bool :=
  !(allByInsert id (raveled.map (logicalNot truth)))

theorem anyByNotAllNot_eq_anyEarly (truth : α → Bool) (xs : List α) :
    anyByNotAllNot truth xs = anyEarly truth xs := by
  rw [anyByNotAllNot, allByInsert_eq_allEarly]
  exact (any_as_not_all_not truth xs).symm

/- `sum` expands to plus insertion. Empty and multi-item lanes give
   integers. A singleton retains its bit until the final addition of zero. -/
inductive SumValue where
  | bit : Bool → SumValue
  | integer : Nat → SumValue

def widen : SumValue → Nat
  | .bit b => b.toNat
  | .integer n => n

def plusInsert : List Bool → SumValue
  | [] => .integer 0
  | [b] => .bit b
  | b :: c :: bs => .integer (b.toNat + widen (plusInsert (c :: bs)))

def countByInsert (truth : α → Bool) (raveled : List α) : Nat :=
  widen (plusInsert (raveled.map truth)) + 0

theorem countByInsert_eq (truth : α → Bool) (xs : List α) :
    countByInsert truth xs = countNonzero truth xs := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    cases xs with
    | nil => rfl
    | cons y ys =>
      change (truth x).toNat + countByInsert truth (y :: ys) = _
      rw [ih]
      rfl

-- Every accumulator, including the sum before the final widening, is a
-- suffix count. Checked signed addition cannot overflow on a fitting lane.
theorem countByInsert_suffix_fits (truth : α → Bool) (before suffix : List α)
    (fits : (before ++ suffix).length < 2^63) :
    countByInsert truth suffix < 2^63 := by
  rw [countByInsert_eq]
  have bound := countNonzero_le_length truth suffix
  rw [List.length_append] at fits
  omega

end TruthReductions

#print axioms TruthReductions.any_as_not_all_not
#print axioms TruthReductions.all_as_not_any_not
#print axioms TruthReductions.countNonzero_le_length
#print axioms TruthReductions.sum_double_logicalNot_mod
#print axioms TruthReductions.sum_double_logicalNot_int64
#print axioms TruthReductions.sum_double_logicalNot_nonnegative
#print axioms TruthReductions.foldl_add_eq_acc_add_sum
#print axioms TruthReductions.last_cumulativeInt64Sum
#print axioms TruthReductions.empty_truth_reductions

#print axioms TruthReductions.andInsert_ordered_right_fold
#print axioms TruthReductions.allByInsert_longer
#print axioms TruthReductions.allByInsert_ordered_right_fold
#print axioms TruthReductions.allByInsert_eq_allEarly
#print axioms TruthReductions.anyByNotAllNot_eq_anyEarly
#print axioms TruthReductions.countByInsert_eq
#print axioms TruthReductions.countByInsert_suffix_fits
