import AxisDigits

/-!
Reshape to [n,0] and append the scalar's shape to obtain n empty Int64
rows plus one final empty row. Start with the final row. For each preceding
row append the current accumulator's singleton shape vector, modeled here
as its length. The signed shift and absolute value use mathematical Int
arithmetic as in AxisDigits. The model assumes the row layout and leaves
allocation and Mojo evaluation to separate checks.
-/

namespace RowCounter

def appendLength (_ : List Int64) (acc : List Int64) : List Int64 :=
  acc ++ [Int64.ofNat acc.length]

def reduceRows : List (List Int64) → List Int64
  | [] => []
  | [row] => row
  | row :: next :: rows => appendLength row (reduceRows (next :: rows))

def counter (n : Nat) : List Int64 :=
  reduceRows (List.replicate (n + 1) [])

theorem reduceRows_append_singleton (rows : List (List Int64)) (last : List Int64) :
    reduceRows (rows ++ [last]) = rows.foldr appendLength last := by
  induction rows with
  | nil => rfl
  | cons row rows ih =>
      cases rows with
      | nil => rfl
      | cons next rows =>
          change appendLength row (reduceRows ((next :: rows) ++ [last])) =
            appendLength row ((next :: rows).foldr appendLength last)
          rw [ih]

theorem counter_eq_foldr (n : Nat) :
    counter n = (List.replicate n []).foldr appendLength [] := by
  rw [counter, List.replicate_succ', reduceRows_append_singleton]

theorem counter_zero : counter 0 = [] := rfl

theorem counter_succ (n : Nat) :
    counter (n + 1) = counter n ++ [Int64.ofNat (counter n).length] := rfl

theorem counter_eq_range (n : Nat) :
    counter n = (List.range n).map Int64.ofNat := by
  induction n with
  | zero => rfl
  | succ n ih =>
      rw [counter_succ, ih, List.length_map, List.length_range,
        List.range_succ, List.map_append]
      rfl

theorem counter_length (n : Nat) : (counter n).length = n := by
  simp [counter_eq_range]

/-- At every stage up to 2^63, stored counts are exact signed Int64 values. -/
theorem counter_toInt (n : Nat) (hn : n ≤ 2^63) :
    (counter n).map Int64.toInt = (List.range n).map (fun j : Nat => (j : Int)) := by
  rw [counter_eq_range, List.map_map]
  apply List.map_congr_left
  intro j hj
  have hj' := List.mem_range.mp hj
  simp only [Function.comp_def]
  rw [← Int64.ofInt_eq_ofNat]
  exact Int64.toInt_ofInt_of_le (by omega) (by omega)

def orientation (extent : Int) : AxisDigits.Orientation :=
  if extent < 0 then .negative else .positive

def shift (extent : Int) : Int := min extent (-1) + 1

theorem shift_eq_shifted_min (extent : Int) : shift extent = min 0 (extent + 1) := by
  unfold shift
  by_cases h : extent ≤ -1
  · rw [Int.min_eq_left h, Int.min_eq_right (by omega)]
  · rw [Int.min_eq_right (by omega), Int.min_eq_left (by omega)]
    omega

/-- The safe shift excludes Int64.MIN, so subsequent absolute value is exact. -/
theorem shift_bounds (extent : Int) (hmin : -(2^63) ≤ extent) :
    -(2^63) < shift extent ∧ shift extent ≤ 0 := by
  unfold shift
  by_cases h : extent ≤ -1
  · rw [Int.min_eq_left h]
    omega
  · rw [Int.min_eq_right (by omega)]
    omega

/-- Every mapped sum also fits Int64 and excludes its unnegatable minimum. -/
theorem mapped_digit_bounds (extent : Int) (hmin : -(2^63) ≤ extent)
    (j : Nat) (hj : j < extent.natAbs) (hn : extent.natAbs ≤ 2^63) :
    -(2^63) < (j : Int) + shift extent ∧ (j : Int) + shift extent < 2^63 := by
  have hs := shift_bounds extent hmin
  omega

def signedCounter (extent : Int) : List Nat :=
  (counter extent.natAbs).map (fun j => (j.toInt + shift extent).natAbs)

theorem shift_eq_seed (extent : Int) :
    shift extent = AxisDigits.seed (orientation extent) extent.natAbs + 1 := by
  rw [shift_eq_shifted_min]
  by_cases h : extent < 0
  · simp only [orientation, h, ite_true]
    rw [AxisDigits.negative_seed extent.natAbs (by omega)]
    have habs : (extent.natAbs : Int) = -extent := Int.ofNat_natAbs_of_nonpos (by omega)
    rw [habs, Int.min_eq_right (by omega)]
    omega
  · simp only [orientation, h, ite_false]
    rw [AxisDigits.positive_seed, Int.min_eq_left (by omega)]
    omega

/-- Ordered list equality with the existing signed-axis fold, including zero. -/
theorem signedCounter_eq_digits (extent : Int) (hn : extent.natAbs ≤ 2^63) :
    signedCounter extent = AxisDigits.digits (orientation extent) extent.natAbs := by
  have hmap := congrArg
    (List.map (fun j : Int => (j + shift extent).natAbs))
    (counter_toInt extent.natAbs hn)
  simp only [List.map_map, Function.comp_def] at hmap
  rw [signedCounter, hmap, AxisDigits.digits_formula, shift_eq_seed]
  apply List.map_congr_left
  intro j _
  congr 1
  omega

end RowCounter

#print axioms RowCounter.reduceRows_append_singleton
#print axioms RowCounter.counter_eq_foldr
#print axioms RowCounter.counter_zero
#print axioms RowCounter.counter_succ
#print axioms RowCounter.counter_eq_range
#print axioms RowCounter.counter_length
#print axioms RowCounter.counter_toInt
#print axioms RowCounter.shift_eq_shifted_min
#print axioms RowCounter.shift_bounds
#print axioms RowCounter.mapped_digit_bounds
#print axioms RowCounter.shift_eq_seed
#print axioms RowCounter.signedCounter_eq_digits
