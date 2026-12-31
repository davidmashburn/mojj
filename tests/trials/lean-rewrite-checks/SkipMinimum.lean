import Extrema
import Std.Tactic.BVDecide

/-!
Replace NaNs with positive infinity unless the whole lane consists of NaNs.
In that case, ordinary minimum keeps the first payload and quiets it only for
longer lanes. This equality concerns result bits in the Extrema model.
Native classification, floating-point flags and traps are outside the model.
-/

namespace SkipMinimum

open Extrema

def replaceNaN (value : Bits) : Bits :=
  if nan value then positiveInfinity else value

theorem infinity_numeric : nan positiveInfinity = false := by decide

theorem minimum_infinity_right (value : Bits) (numeric : nan value = false) :
    minimumBits value positiveInfinity = value := by
  unfold minimumBits less nan magnitude sign positiveInfinity at *
  bv_decide

theorem minimum_numeric (left right : Bits)
    (leftNumeric : nan left = false) (rightNumeric : nan right = false) :
    nan (minimumBits left right) = false := by
  simp only [minimumBits, leftNumeric, rightNumeric, Bool.false_eq_true, ↓reduceIte]
  repeat' split
  all_goals assumption

theorem seen_replaced (result : Bits) (numeric : nan result = false)
    (firstNaN : Option Bits) (values : List Bits) :
    skipScan minimumBits result true firstNaN values =
      some (scan minimumBits result (values.map replaceNaN)) := by
  induction values generalizing result firstNaN with
  | nil => rfl
  | cons value rest ih =>
    cases h : nan value with
    | false =>
      simpa only [skipScan, List.map_cons, replaceNaN, h, Bool.false_eq_true,
        ↓reduceIte, scan] using
        ih (minimumBits result value) (minimum_numeric result value numeric h) firstNaN
    | true =>
      simpa only [skipScan, List.map_cons, replaceNaN, h, ↓reduceIte, scan,
        infinity_numeric, Bool.false_eq_true, minimum_infinity_right result numeric] using
        ih result numeric (rememberFirst firstNaN value)

theorem unseen_replaced (result : Bits) (numeric : nan result = false)
    (firstNaN : Option Bits) (values : List Bits) (mixed : values.all nan = false) :
    skipScan minimumBits result false firstNaN values =
      some (scan minimumBits result (values.map replaceNaN)) := by
  induction values generalizing result firstNaN with
  | nil => simp at mixed
  | cons value rest ih =>
    cases h : nan value with
    | false =>
      simpa only [skipScan, List.map_cons, replaceNaN, h, Bool.false_eq_true,
        ↓reduceIte, scan] using
        seen_replaced (minimumBits result value)
          (minimum_numeric result value numeric h) firstNaN rest
    | true =>
      have restMixed : rest.all nan = false := by simpa [List.all_cons, h] using mixed
      simpa only [skipScan, List.map_cons, replaceNaN, h, ↓reduceIte, scan,
        infinity_numeric, Bool.false_eq_true, minimum_infinity_right result numeric] using
        ih result numeric (rememberFirst firstNaN value) restMixed

theorem nanminimum_choose_replacement (values : List Bits) :
    nanminimumReduction values =
      if values.all nan then minimumReduction values
      else minimumReduction (values.map replaceNaN) := by
  cases values with
  | nil => rfl
  | cons first rest =>
    cases rest with
    | nil =>
      cases h : nan first <;>
        simp [nanminimumReduction, skipReduction, minimumReduction, reduction, replaceNaN, h]
    | cons second rest =>
      cases h : (first :: second :: rest).all nan with
      | false =>
        simp only [Bool.false_eq_true, ↓reduceIte, nanminimumReduction, skipReduction]
        rw [unseen_replaced positiveInfinity infinity_numeric none (first :: second :: rest) h]
        rfl
      | true =>
        have all : ∀ value ∈ first :: second :: rest, nan value = true :=
          List.all_eq_true.mp h
        have head := all first (by simp)
        have tail : ∀ value ∈ second :: rest, nan value = true := by
          intro value member
          exact all value (by simp [member])
        simp only [↓reduceIte, nanminimumReduction, minimumReduction]
        rw [skipReduction_all_nan minimumBits positiveInfinity first second rest head tail]
        simp only [reduction, scan, head, ↓reduceIte]

#print axioms minimum_infinity_right
#print axioms minimum_numeric
#print axioms nanminimum_choose_replacement
#print axioms infinity_numeric
#print axioms seen_replaced
#print axioms unseen_replaced

end SkipMinimum
