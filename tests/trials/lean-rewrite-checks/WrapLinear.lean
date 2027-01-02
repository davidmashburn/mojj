import ComplementAddition
import Difference
import WrapProduct

/-!
NumPy add/subtract on pairs already supplied in broadcast order.

The checked add is the existing complement/subtraction recipe. Checked subtract
and its modular counterpart reuse Difference. A single pass/retry argument
handles both operations and both orders of mixed Bool/Int64 inputs. The first
overflow discards the checked prefix and retries the complete original stream.
Two Bool inputs add by OR, derived as NAND of their negations. Their subtraction
is rejected. Float64 shares an arbitrary scalar operation, checking dispatch only.

This is a finite pure model of valid inputs. Mojo/SK execution, validation,
allocation, diagnostics, machine floating point and resource limits are outside
the model. BroadcastLinearPaths connects the shared pair model to actual paths.
-/
namespace WrapLinear

open WrapProduct (Bits signedRange maskWord Batch Result)

inductive Op where
  | add
  | subtract

def exact (op : Op) (x y : Int) : Int :=
  match op with
  | .add => x + y
  | .subtract => x - y

def checked (op : Op) (x y : Bits) : Option Int :=
  match op with
  | .add => ComplementAddition.complementAdd x.toInt y.toInt
  | .subtract => Difference.checkedSub x.toInt y.toInt

def native (op : Op) (x y : Bits) : Int :=
  match op with
  | .add => (x + y).toInt
  | .subtract => Difference.wrappingSub x.toInt y.toInt

theorem checked_spec (op : Op) (x y : Bits) :
    checked op x y =
      if signedRange (exact op x.toInt y.toInt) then
        some (exact op x.toInt y.toInt) else none := by
  cases op with
  | add =>
    rw [checked, ComplementAddition.complementAdd_eq_checkedAdd _ _
      (ComplementAddition.bitvec_fits x)]
    rfl
  | subtract => rfl

theorem checked_add_eq_circuit (x y : Bits) :
    checked .add x y = (CheckedAddition.checkedAdd x y).map BitVec.toInt :=
  ComplementAddition.complementAdd_eq_circuit x y

theorem checked_subtract_eq_circuit (x y : Bits) :
    checked .subtract x y = (CheckedAddition.checkedSub x y).map BitVec.toInt := by
  cases result : CheckedAddition.checkedSub x y with
  | none =>
    have fails := (CheckedAddition.checkedSub_none_iff x y).mp result
    have outside : ¬ signedRange (exact .subtract x.toInt y.toInt) := by
      change ¬ (-(2 ^ 63) ≤ x.toInt - y.toInt ∧ x.toInt - y.toInt < 2 ^ 63)
      omega
    simp [checked_spec, outside]
  | some word =>
    have result_exact := CheckedAddition.checkedSub_success_exact x y word result
    have inside : signedRange (exact .subtract x.toInt y.toInt) := by
      change signedRange (x.toInt - y.toInt)
      rw [← result_exact]
      exact ⟨BitVec.le_toInt word, BitVec.toInt_lt⟩
    simp only [checked_spec, ite_eq_left inside, Option.map_some]
    exact congrArg some result_exact.symm

theorem native_subtract_eq_words (x y : Bits) : native .subtract x y = (x - y).toInt := by
  simp only [native, Difference.wrappingSub, BitVec.ofInt_toInt]

theorem native_exact (op : Op) (x y : Bits)
    (inside : signedRange (exact op x.toInt y.toInt)) :
    native op x y = exact op x.toInt y.toInt := by
  cases op with
  | add =>
    have encoded : BitVec.ofInt 64 (x.toInt + y.toInt) = x + y := by
      rw [BitVec.ofInt_add, BitVec.ofInt_toInt, BitVec.ofInt_toInt]
    change (x + y).toInt = x.toInt + y.toInt
    rw [← encoded]
    exact BitVec.toInt_ofInt_eq_self (by decide) inside.1 inside.2
  | subtract =>
    exact Difference.wrapping_exact x.toInt y.toInt
      ⟨BitVec.le_toInt x, BitVec.toInt_lt⟩
      ⟨BitVec.le_toInt y, BitVec.toInt_lt⟩ inside

theorem checked_none_iff (op : Op) (x y : Bits) :
    checked op x y = none ↔ ¬ signedRange (exact op x.toInt y.toInt) := by
  rw [checked_spec]
  simp

theorem checked_agrees_iff (op : Op) (x y : Bits) :
    checked op x y = some (native op x y) ↔
      signedRange (exact op x.toInt y.toInt) := by
  rw [checked_spec]
  by_cases inside : signedRange (exact op x.toInt y.toInt)
  · simp [inside, native_exact op x y inside]
  · simp [inside]

/-- Shared sequencing, including its immediate failure on the first none. -/
def checkedPass (op : Op) (pairs : List (Bits × Bits)) : Option (List Int) :=
  WrapProduct.collect (pairs.map (fun p => checked op p.1 p.2))

def nativeResult (op : Op) (pairs : List (Bits × Bits)) : List Int :=
  pairs.map (fun p => native op p.1 p.2)

/-- The fallback receives the original complete stream, never only its suffix. -/
def reference (op : Op) (pairs : List (Bits × Bits)) : List Int :=
  (checkedPass op pairs).getD (nativeResult op pairs)

theorem checkedPass_none_iff (op : Op) (pairs : List (Bits × Bits)) :
    checkedPass op pairs = none ↔
      ∃ p ∈ pairs, ¬ signedRange (exact op p.1.toInt p.2.toInt) := by
  induction pairs with
  | nil => simp [checkedPass, WrapProduct.collect]
  | cons p ps ih =>
    by_cases inside : signedRange (exact op p.1.toInt p.2.toInt)
    · simpa [checkedPass, WrapProduct.collect, checked_spec, inside] using ih
    · simp [checkedPass, WrapProduct.collect, checked_spec, inside]

theorem checkedPass_exact (op : Op) (pairs : List (Bits × Bits)) :
    checkedPass op pairs = none ∨ checkedPass op pairs = some (nativeResult op pairs) := by
  induction pairs with
  | nil => exact Or.inr rfl
  | cons p ps ih =>
    by_cases inside : signedRange (exact op p.1.toInt p.2.toInt)
    · have head := (checked_agrees_iff op p.1 p.2).mpr inside
      rcases ih with failed | exactTail
      · left
        simpa only [checkedPass, List.map_cons, WrapProduct.collect, head, Option.map_none] using
          congrArg (fun tail => tail.map (List.cons (native op p.1 p.2))) failed
      · right
        simpa only [checkedPass, List.map_cons, WrapProduct.collect, nativeResult,
          Option.map_some, head] using
          congrArg (fun tail => tail.map (List.cons (native op p.1 p.2))) exactTail
    · left
      simp [checkedPass, WrapProduct.collect, checked_spec, inside]

theorem reference_eq_native (op : Op) (pairs : List (Bits × Bits)) :
    reference op pairs = nativeResult op pairs := by
  rcases checkedPass_exact op pairs with failed | success
  · simp [reference, failed]
  · simp [reference, success]

theorem checkedPass_of_fits (op : Op) (pairs : List (Bits × Bits))
    (fits : ∀ p ∈ pairs, signedRange (exact op p.1.toInt p.2.toInt)) :
    checkedPass op pairs = some (nativeResult op pairs) := by
  rcases checkedPass_exact op pairs with failed | success
  · obtain ⟨p, mem, overflow⟩ := (checkedPass_none_iff op pairs).mp failed
    exact (overflow (fits p mem)).elim
  · exact success

theorem overflow_restarts_entire_stream (op : Op)
    (before after : List (Bits × Bits)) (x y : Bits)
    (overflow : ¬ signedRange (exact op x.toInt y.toInt)) :
    checkedPass op (before ++ (x, y) :: after) = none ∧
      reference op (before ++ (x, y) :: after) =
        nativeResult op (before ++ (x, y) :: after) := by
  constructor
  · rw [checkedPass_none_iff]
    exact ⟨(x, y), by simp, overflow⟩
  · exact reference_eq_native _ _

/-- A successful checked prefix is discarded when the next pair first fails. -/
theorem first_overflow_discards_prefix (op : Op)
    (before after : List (Bits × Bits)) (x y : Bits)
    (prefix_fits : ∀ p ∈ before, signedRange (exact op p.1.toInt p.2.toInt))
    (overflow : ¬ signedRange (exact op x.toInt y.toInt)) :
    checkedPass op before = some (nativeResult op before) ∧
      checkedPass op (before ++ (x, y) :: after) = none ∧
      reference op (before ++ (x, y) :: after) =
        nativeResult op (before ++ (x, y) :: after) := by
  exact ⟨checkedPass_of_fits op before prefix_fits,
    overflow_restarts_entire_stream op before after x y overflow⟩

theorem belowOne_eq_not (b : Bool) : WrapProduct.belowOne b = !b := by
  cases b <;> decide

def nand (x y : Bool) : Bool := WrapProduct.belowOne (WrapProduct.andFromLess x y)

theorem nand_eq_not_and (x y : Bool) : nand x y = !(x && y) := by
  rw [nand, belowOne_eq_not, WrapProduct.andFromLess_eq_and]

/-- The Boolean recipe is NAND applied to both negations. -/
def orFromNand (x y : Bool) : Bool := nand (WrapProduct.belowOne x) (WrapProduct.belowOne y)

theorem orFromNand_eq_or (x y : Bool) : orFromNand x y = (x || y) := by
  cases x <;> cases y <;> decide

def typedReference (op : Op) (floatOp : Bits → Bits → Bits) : Batch → Option Result
  | .integers pairs => some (.integers (reference op pairs))
  | .maskIntegers pairs =>
      some (.integers (reference op (pairs.map (fun p => (maskWord p.1, p.2)))))
  | .integerMasks pairs =>
      some (.integers (reference op (pairs.map (fun p => (p.1, maskWord p.2)))))
  | .masks pairs =>
      match op with
      | .add => some (.masks (pairs.map (fun p => orFromNand p.1 p.2)))
      | .subtract => none
  | .floats pairs => some (.floats (pairs.map (fun p => floatOp p.1 p.2)))

def typedNative (op : Op) (floatOp : Bits → Bits → Bits) : Batch → Option Result
  | .integers pairs => some (.integers (pairs.map (fun p => native op p.1 p.2)))
  | .maskIntegers pairs =>
      some (.integers (pairs.map (fun p => native op (maskWord p.1) p.2)))
  | .integerMasks pairs =>
      some (.integers (pairs.map (fun p => native op p.1 (maskWord p.2))))
  | .masks pairs =>
      match op with
      | .add => some (.masks (pairs.map (fun p => p.1 || p.2)))
      | .subtract => none
  | .floats pairs => some (.floats (pairs.map (fun p => floatOp p.1 p.2)))

theorem typed_reference_eq_native (op : Op) (floatOp : Bits → Bits → Bits) (batch : Batch) :
    typedReference op floatOp batch = typedNative op floatOp batch := by
  cases batch with
  | integers pairs => simp only [typedReference, typedNative, reference_eq_native, nativeResult]
  | maskIntegers pairs =>
    simp only [typedReference, typedNative, reference_eq_native, nativeResult,
      List.map_map, Function.comp_def]
  | integerMasks pairs =>
    simp only [typedReference, typedNative, reference_eq_native, nativeResult,
      List.map_map, Function.comp_def]
  | masks pairs => cases op <;> simp only [typedReference, typedNative, orFromNand_eq_or]
  | floats pairs => rfl

theorem bool_add_is_or (floatOp : Bits → Bits → Bits) (pairs : List (Bool × Bool)) :
    typedReference .add floatOp (.masks pairs) =
      some (.masks (pairs.map (fun p => p.1 || p.2))) := by
  simp only [typedReference, orFromNand_eq_or]

theorem bool_subtract_rejected (floatOp : Bits → Bits → Bits) (pairs : List (Bool × Bool)) :
    typedReference .subtract floatOp (.masks pairs) = none := rfl

/-- Unlike multiplication, true plus the largest integer fails in either order. -/
theorem mixed_add_can_overflow :
    checked .add (maskWord true) (BitVec.intMax 64) = none ∧
      checked .add (BitVec.intMax 64) (maskWord true) = none ∧
      native .add (maskWord true) (BitVec.intMax 64) = -(2 ^ 63) ∧
      native .add (BitVec.intMax 64) (maskWord true) = -(2 ^ 63) := by decide

/-- Even false minus MIN overflows. MIN minus true underflows. -/
theorem mixed_subtract_can_overflow :
    checked .subtract (maskWord false) (BitVec.intMin 64) = none ∧
      checked .subtract (BitVec.intMin 64) (maskWord true) = none ∧
      native .subtract (maskWord false) (BitVec.intMin 64) = -(2 ^ 63) ∧
      native .subtract (BitVec.intMin 64) (maskWord true) = 2 ^ 63 - 1 := by decide

end WrapLinear

#print axioms WrapLinear.checked_spec
#print axioms WrapLinear.checked_add_eq_circuit
#print axioms WrapLinear.checked_subtract_eq_circuit
#print axioms WrapLinear.native_subtract_eq_words
#print axioms WrapLinear.native_exact
#print axioms WrapLinear.checked_none_iff
#print axioms WrapLinear.checked_agrees_iff
#print axioms WrapLinear.checkedPass_none_iff
#print axioms WrapLinear.checkedPass_exact
#print axioms WrapLinear.reference_eq_native
#print axioms WrapLinear.checkedPass_of_fits
#print axioms WrapLinear.overflow_restarts_entire_stream
#print axioms WrapLinear.first_overflow_discards_prefix
#print axioms WrapLinear.belowOne_eq_not
#print axioms WrapLinear.nand_eq_not_and
#print axioms WrapLinear.orFromNand_eq_or
#print axioms WrapLinear.typed_reference_eq_native
#print axioms WrapLinear.bool_add_is_or
#print axioms WrapLinear.bool_subtract_rejected
#print axioms WrapLinear.mixed_add_can_overflow
#print axioms WrapLinear.mixed_subtract_can_overflow
