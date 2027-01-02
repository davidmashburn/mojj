import CheckedAddition

/-!
Checked Int64 addition as c(c(x) - y), where c(t) = -1 - t.

Integers represent signed values. `Fits` gives the Int64 range. Each arithmetic
stage checks its result before the next stage runs. The equality assumes a valid
first operand. A valid second operand is usual at the call boundary but is not
needed by this arithmetic law. This model does not verify evaluator dispatch,
array behavior, or machine code.
-/
namespace ComplementAddition

def Fits (n : Int) : Prop := -(2 ^ 63) ≤ n ∧ n < 2 ^ 63

instance (n : Int) : Decidable (Fits n) := inferInstanceAs
  (Decidable (-(2 ^ 63) ≤ n ∧ n < 2 ^ 63))

def check (n : Int) : Option Int := if Fits n then some n else none

def complement (n : Int) : Int := -1 - n

def checkedComplement (n : Int) : Option Int := check (complement n)

def checkedSub (x y : Int) : Option Int := check (x - y)

def checkedAdd (x y : Int) : Option Int := check (x + y)

def complementAdd (x y : Int) : Option Int := do
  let first ← checkedComplement x
  let middle ← checkedSub first y
  checkedComplement middle

theorem complement_fits (n : Int) : Fits (complement n) ↔ Fits n := by
  unfold Fits complement
  omega

theorem complement_difference (x y : Int) :
    complement (complement x - y) = x + y := by
  unfold complement
  omega

-- The checked subtraction fails exactly when the desired sum is out of range.
theorem intermediate_fits_iff (x y : Int) :
    Fits (complement x - y) ↔ Fits (x + y) := by
  rw [← complement_fits (complement x - y), complement_difference]

theorem checkedComplement_total (x : Int) (hx : Fits x) :
    checkedComplement x = some (complement x) := by
  simp [checkedComplement, check, (complement_fits x).mpr hx]

-- Both complements are safe, including at Int64.MIN and Int64.MAX.
theorem all_stages_fit (x y : Int) (hx : Fits x) :
    (Fits (complement x) ∧ Fits (complement x - y) ∧
      Fits (complement (complement x - y))) ↔ Fits (x + y) := by
  rw [complement_fits x, intermediate_fits_iff, complement_difference]
  exact ⟨fun h => h.2.1, fun h => ⟨hx, h, h⟩⟩

-- Exact equality includes failure on both sides.
theorem complementAdd_eq_checkedAdd (x y : Int) (hx : Fits x) :
    complementAdd x y = checkedAdd x y := by
  unfold complementAdd
  rw [checkedComplement_total x hx]
  by_cases safe : Fits (complement x - y)
  · simp [checkedSub, check, safe, checkedComplement,
      complement_difference, checkedAdd]
  · have sumFails : ¬ Fits (x + y) :=
      fun h => safe ((intermediate_fits_iff x y).mpr h)
    simp [checkedSub, check, safe, checkedAdd, sumFails]

-- Decode the carry circuit independently, then compare it to the three subtractions.
theorem bitvec_fits (x : BitVec 64) : Fits x.toInt := by
  exact ⟨BitVec.le_toInt x, BitVec.toInt_lt⟩

theorem checkedAdd_decoded (x y : BitVec 64) :
    (CheckedAddition.checkedAdd x y).map BitVec.toInt =
      checkedAdd x.toInt y.toInt := by
  cases resultEq : CheckedAddition.checkedAdd x y with
  | none =>
    have fails := (CheckedAddition.checkedAdd_none_iff x y).mp resultEq
    have notFits : ¬ Fits (x.toInt + y.toInt) := by
      unfold Fits
      omega
    simp [checkedAdd, check, notFits]
  | some result =>
    have exactSum := CheckedAddition.checkedAdd_success_exact x y result resultEq
    have fits := bitvec_fits result
    rw [exactSum] at fits
    simp [checkedAdd, check, fits, exactSum]

theorem complementAdd_eq_circuit (x y : BitVec 64) :
    complementAdd x.toInt y.toInt =
      (CheckedAddition.checkedAdd x y).map BitVec.toInt := by
  rw [complementAdd_eq_checkedAdd _ _ (bitvec_fits x), checkedAdd_decoded]

end ComplementAddition

#print axioms ComplementAddition.complement_fits
#print axioms ComplementAddition.complement_difference
#print axioms ComplementAddition.intermediate_fits_iff
#print axioms ComplementAddition.checkedComplement_total
#print axioms ComplementAddition.all_stages_fit
#print axioms ComplementAddition.complementAdd_eq_checkedAdd
#print axioms ComplementAddition.bitvec_fits
#print axioms ComplementAddition.checkedAdd_decoded
#print axioms ComplementAddition.complementAdd_eq_circuit
