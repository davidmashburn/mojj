import Std

/-!
A constructive model of one signed-iota axis. The fold starts with a scalar
seed, represented by a singleton list. Each ignored dummy slot appends the
previous last integer plus one. The accumulator grows at each step.
The initial seed is discarded before taking natural absolute values.

The model uses lists and unbounded integers. The bounds below describe
the intermediate values. Allocation and Mojo execution are outside the proof.
-/

namespace AxisDigits

/-- The dummy's value is unused, as in the axis-growth phrase. -/
def appendNext (_ : Unit) (values : List Int) : List Int :=
  values ++ [values.getLastD 0 + 1]

/-- A right fold over the dummy slots grows the list one entry at a time. -/
def grow (seed : Int) (n : Nat) : List Int :=
  (List.replicate n ()).foldr appendNext [seed]

theorem grow_succ (seed : Int) (n : Nat) :
    grow seed (n + 1) = grow seed n ++ [(grow seed n).getLastD 0 + 1] := rfl

theorem grow_last (seed : Int) (n : Nat) :
    (grow seed n).getLastD 0 = seed + (n : Int) := by
  induction n with
  | zero => simp [grow]
  | succ n ih =>
      rw [grow_succ, List.getLastD_concat, ih]
      omega

theorem grow_closed (seed : Int) (n : Nat) :
    grow seed n = (List.range (n + 1)).map (fun i : Nat => seed + (i : Int)) := by
  induction n with
  | zero => simp [grow]
  | succ n ih =>
      rw [grow_succ, grow_last, List.range_succ (n := n + 1), List.map_append, ih]
      simp [Int.add_assoc]

theorem grow_length (seed : Int) (n : Nat) :
    (grow seed n).length = n + 1 := by
  simp [grow_closed]

theorem discard_seed (seed : Int) (n : Nat) :
    (grow seed n).tail = (List.range n).map (fun i : Nat => seed + (i : Int) + 1) := by
  rw [grow_closed, List.range_succ_eq_map]
  simp [List.map_map, Function.comp_def, Int.add_assoc]

inductive Orientation where
  | positive
  | negative

def signedExtent : Orientation → Nat → Int
  | .positive, n => (n : Int)
  | .negative, n => -(n : Int)

def seed (orientation : Orientation) (n : Nat) : Int :=
  min (signedExtent orientation n) (-1)

def digits (orientation : Orientation) (n : Nat) : List Nat :=
  ((grow (seed orientation n) n).tail).map Int.natAbs

theorem digits_formula (orientation : Orientation) (n : Nat) :
    digits orientation n = (List.range n).map
      (fun i : Nat => (seed orientation n + (i : Int) + 1).natAbs) := by
  simp [digits, discard_seed, List.map_map, Function.comp_def]

theorem digits_length (orientation : Orientation) (n : Nat) :
    (digits orientation n).length = n := by
  simp [digits_formula]

theorem digits_at (orientation : Orientation) (n i : Nat) (hi : i < n) :
    (digits orientation n)[i]? =
      some (seed orientation n + (i : Int) + 1).natAbs := by
  rw [digits_formula, List.getElem?_map, List.getElem?_range hi]
  rfl

theorem positive_seed (n : Nat) : seed .positive n = -1 := by
  simp only [seed, signedExtent]
  exact Int.min_eq_right (by omega)

theorem negative_seed (n : Nat) (hn : 0 < n) :
    seed .negative n = -(n : Int) := by
  simp only [seed, signedExtent]
  exact Int.min_eq_left (by omega)

theorem positive_at (n i : Nat) (hi : i < n) :
    (digits .positive n)[i]? = some i := by
  rw [digits_at _ n i hi, positive_seed]
  have h : (-1 : Int) + (i : Int) + 1 = (i : Int) := by omega
  simp [h]

theorem negative_at (n i : Nat) (hi : i < n) :
    (digits .negative n)[i]? = some (n - 1 - i) := by
  rw [digits_at _ n i hi, negative_seed n (by omega)]
  have h : -(n : Int) + (i : Int) + 1 = -((n - 1 - i : Nat) : Int) := by
    omega
  simp [h]

theorem zero (orientation : Orientation) : digits orientation 0 = [] := by
  simp [digits_formula]


/-- Every stored value lies between the starting seed and seed+k. -/
theorem grow_integer_bounds (start : Int) (k : Nat) (value : Int)
    (hv : value ∈ grow start k) :
    start ≤ value ∧ value ≤ start + (k : Int) := by
  rw [grow_closed] at hv
  obtain ⟨i, hi, rfl⟩ := List.mem_map.mp hv
  have hi' := List.mem_range.mp hi
  omega

/-- For a forward axis, every partial fold stays between -1 and n-1. -/
theorem positive_partial_bounds (n k : Nat) (hk : k ≤ n) (value : Int)
    (hv : value ∈ grow (seed .positive n) k) :
    -1 ≤ value ∧ value ≤ (n : Int) - 1 := by
  have h := grow_integer_bounds (seed .positive n) k value hv
  rw [positive_seed] at h
  omega

/-- For a nonempty reversed axis, all partial folds stay between -n and zero. -/
theorem negative_partial_bounds (n k : Nat) (hn : 0 < n) (hk : k ≤ n)
    (value : Int) (hv : value ∈ grow (seed .negative n) k) :
    -(n : Int) ≤ value ∧ value ≤ 0 := by
  have h := grow_integer_bounds (seed .negative n) k value hv
  rw [negative_seed n hn] at h
  omega

/-- Both orientations keep the scalar -1 and perform no append at width zero. -/
theorem zero_accumulator (orientation : Orientation) :
    grow (seed orientation 0) 0 = [-1] := by
  cases orientation <;> rfl

/-- In particular, every stored integer fits any symmetric bound covering n and 1.
The bound holds at every stage k. -/
theorem bounded_intermediates (orientation : Orientation) (n k bound : Nat)
    (hbound : 1 ≤ bound) (hn : n ≤ bound) (hk : k ≤ n) (value : Int)
    (hv : value ∈ grow (seed orientation n) k) :
    -(bound : Int) ≤ value ∧ value ≤ (bound : Int) := by
  cases orientation with
  | positive =>
      have h := positive_partial_bounds n k hk value hv
      omega
  | negative =>
      by_cases hn0 : n = 0
      · have hk0 : k = 0 := by omega
        subst n
        subst k
        rw [zero_accumulator] at hv
        simp only [List.mem_singleton] at hv
        omega
      · have h := negative_partial_bounds n k (by omega) hk value hv
        omega

end AxisDigits

#print axioms AxisDigits.grow_succ
#print axioms AxisDigits.grow_last
#print axioms AxisDigits.grow_closed
#print axioms AxisDigits.grow_length
#print axioms AxisDigits.discard_seed
#print axioms AxisDigits.digits_formula
#print axioms AxisDigits.digits_length
#print axioms AxisDigits.digits_at
#print axioms AxisDigits.positive_seed
#print axioms AxisDigits.negative_seed
#print axioms AxisDigits.positive_at
#print axioms AxisDigits.negative_at
#print axioms AxisDigits.zero
#print axioms AxisDigits.grow_integer_bounds
#print axioms AxisDigits.positive_partial_bounds
#print axioms AxisDigits.negative_partial_bounds
#print axioms AxisDigits.zero_accumulator
#print axioms AxisDigits.bounded_intermediates
