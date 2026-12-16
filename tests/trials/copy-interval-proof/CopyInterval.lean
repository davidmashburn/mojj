import Std

/-! A natural-number model of counted-copy source-index lookup.
Expansion uses only replication and concatenation. The independent lookup
specification builds cumulative endpoints and finds the first strict upper bound.
-/
namespace CopyInterval

/-- Repeat each source index by its count, starting at `index`. -/
def expandFrom (index : Nat) : List Nat → List Nat
  | [] => []
  | count :: counts =>
      List.replicate count index ++ expandFrom (index + 1) counts

def expand (counts : List Nat) : List Nat := expandFrom 0 counts

/-- Inclusive cumulative sums, with an initial accumulated total. -/
def cumulativeFrom (total : Nat) : List Nat → List Nat
  | [] => []
  | count :: counts =>
      (total + count) :: cumulativeFrom (total + count) counts

def upperBounds (counts : List Nat) : List Nat := cumulativeFrom 0 counts

/-- First endpoint strictly greater than the query; no endpoint means `none`. -/
def prefixLookup (counts : List Nat) (query : Nat) : Option Nat :=
  (upperBounds counts).findIdx? (fun upper => decide (query < upper))

/-- Generalized offsets allow the induction to remove one repeated block. -/
theorem lookup_from (counts : List Nat) (index total query : Nat) :
    (expandFrom index counts)[query]? =
      ((cumulativeFrom total counts).findIdx?
        (fun upper => decide (total + query < upper))).map (index + ·) := by
  induction counts generalizing index total query with
  | nil => simp [expandFrom, cumulativeFrom]
  | cons count counts ih =>
      by_cases hit : query < count
      · have upper : total + query < total + count := by omega
        simp [expandFrom, cumulativeFrom, List.getElem?_append,
          List.findIdx?_cons, hit, upper]
      · have upper : ¬total + query < total + count := by omega
        have shift : total + count + (query - count) = total + query := by omega
        have tail := ih (index + 1) (total + count) (query - count)
        rw [shift] at tail
        simp [expandFrom, cumulativeFrom, List.getElem?_append,
          List.findIdx?_cons, hit, upper]
        simpa [Option.map_map, Function.comp_def,
          Nat.add_assoc, Nat.add_comm, Nat.add_left_comm] using tail

/-- Universal Option equality, without positivity or in-range assumptions. -/
theorem lookup_eq_first_strict_upper (counts : List Nat) (query : Nat) :
    (expand counts)[query]? = prefixLookup counts query := by
  simpa [expand, prefixLookup, upperBounds] using lookup_from counts 0 0 query

theorem expansion_length (counts : List Nat) (index : Nat) :
    (expandFrom index counts).length = counts.sum := by
  induction counts generalizing index with
  | nil => rfl
  | cons count counts ih => simp [expandFrom, ih]

/-- Both sides return `none` exactly at or beyond the total count. -/
theorem prefixLookup_none_iff (counts : List Nat) (query : Nat) :
    prefixLookup counts query = none ↔ counts.sum ≤ query := by
  rw [← lookup_eq_first_strict_upper]
  simp [expand, expansion_length]

-- Kernel-checked boundary examples supplement the universal theorem.
example : expand [0, 2, 0, 1, 0] = [1, 1, 3] := by decide
example : upperBounds [0, 2, 0, 1, 0] = [0, 2, 2, 3, 3] := by decide
example : prefixLookup [] 0 = none := by decide
example : prefixLookup [0, 0, 0] 0 = none := by decide
example : prefixLookup [0, 2, 0, 1, 0] 0 = some 1 := by decide
example : prefixLookup [0, 2, 0, 1, 0] 1 = some 1 := by decide
example : prefixLookup [0, 2, 0, 1, 0] 2 = some 3 := by decide
example : prefixLookup [0, 2, 0, 1, 0] 3 = none := by decide
example : prefixLookup [0, 2, 0, 1, 0] 100 = none := by decide

end CopyInterval

#print axioms CopyInterval.lookup_from
#print axioms CopyInterval.lookup_eq_first_strict_upper
#print axioms CopyInterval.expansion_length
#print axioms CopyInterval.prefixLookup_none_iff
