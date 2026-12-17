import CopyInterval
import CopySearch

/-! Relate the finite expanded source-index list to the binary-search loop. -/
namespace CopyLookup
open CopyInterval CopySearch

/-- Extend a finite count list by zero outside its domain. -/
def countAt (counts : List Nat) (i : Nat) : Nat :=
  counts[i]?.getD 0

/-- The search returns the number of source rows when no row covers the query. -/
def binaryLookup (counts : List Nat) (query : Nat) : Option Nat :=
  let n := counts.length
  let result := search (prefixEndpoint (countAt counts)) query n 0 n
  if result < n then some result else none

theorem cumulative_length (counts : List Nat) (total : Nat) :
    (cumulativeFrom total counts).length = counts.length := by
  induction counts generalizing total with
  | nil => rfl
  | cons x xs ih => simp [cumulativeFrom, ih]

theorem cumulative_get (counts : List Nat) (total i : Nat) (hi : i < counts.length) :
    (cumulativeFrom total counts)[i]? = some (total + (counts.take (i + 1)).sum) := by
  induction counts generalizing total i with
  | nil => simp at hi
  | cons x xs ih =>
      cases i with
      | zero => simp [cumulativeFrom]
      | succ i =>
          have valid : i < xs.length := by simpa using hi
          simpa [cumulativeFrom, Nat.add_assoc] using ih (total + x) i valid

theorem prefix_take (counts : List Nat) (i : Nat) (hi : i < counts.length) :
    prefixEndpoint (countAt counts) i = (counts.take (i + 1)).sum := by
  induction i with
  | zero =>
      rw [List.take_succ_eq_append_getElem hi]
      simp [prefixEndpoint, countAt, List.getElem?_eq_getElem hi]
  | succ i ih =>
      rw [prefixEndpoint, ih (by omega), List.take_succ_eq_append_getElem hi]
      simp only [List.sum_append, List.sum_cons, List.sum_nil, Nat.add_zero,
        countAt, List.getElem?_eq_getElem hi, Option.getD_some]

/-- Every endpoint that the search can read agrees with the finite list. -/
theorem endpoint_eq (counts : List Nat) (i : Nat) (hi : i < (upperBounds counts).length) :
    (upperBounds counts)[i] = prefixEndpoint (countAt counts) i := by
  have valid : i < counts.length := by simpa [upperBounds, cumulative_length] using hi
  have eq := cumulative_get counts 0 i valid
  rw [← prefix_take counts i valid, Nat.zero_add] at eq
  change (upperBounds counts)[i]? = _ at eq
  rw [List.getElem?_eq_getElem hi] at eq
  exact Option.some.inj eq

/-- A hit is the first strict upper bound. A miss corresponds to the end sentinel. -/
theorem search_eq_lookup (counts : List Nat) (query : Nat) :
    binaryLookup counts query = prefixLookup counts query := by
  let result := search (prefixEndpoint (countAt counts)) query counts.length 0 counts.length
  have len : (upperBounds counts).length = counts.length := cumulative_length counts 0
  obtain ⟨bound, earlier, hit⟩ := prefix_search_correct (countAt counts) query counts.length
  change (if result < counts.length then some result else none) = _
  unfold prefixLookup
  split
  next inside =>
    symm
    apply List.findIdx?_eq_some_iff_getElem.mpr
    refine ⟨by omega, ?_, ?_⟩
    · rw [endpoint_eq, decide_eq_true_eq]
      exact hit inside
    · intro j before
      rw [endpoint_eq, decide_eq_true_eq]
      exact Nat.not_lt.mpr (earlier j before)
  next outside =>
    symm
    apply List.findIdx?_eq_none_iff.mpr
    intro x member
    obtain ⟨i, hi, rfl⟩ := List.mem_iff_getElem.mp member
    rw [endpoint_eq, decide_eq_false_iff_not]
    exact Nat.not_lt.mpr (earlier i (show i < result by omega))

/-- No premise on the counts or on the position of the query. -/
theorem search_eq_expansion (counts : List Nat) (query : Nat) :
    binaryLookup counts query = (expand counts)[query]? := by
  rw [search_eq_lookup, lookup_eq_first_strict_upper]

theorem search_none_iff (counts : List Nat) (query : Nat) :
    binaryLookup counts query = none ↔ counts.sum ≤ query := by
  rw [search_eq_lookup, prefixLookup_none_iff]

example : binaryLookup [] 0 = none := by decide
example : binaryLookup [0, 0] 0 = none := by decide
example : binaryLookup [0, 2, 0, 1, 0] 0 = some 1 := by decide
example : binaryLookup [0, 2, 0, 1, 0] 1 = some 1 := by decide
example : binaryLookup [0, 2, 0, 1, 0] 2 = some 3 := by decide
example : binaryLookup [0, 2, 0, 1, 0] 3 = none := by decide
example : binaryLookup [0, 2, 0, 1, 0] 100 = none := by decide

end CopyLookup

#print axioms CopyLookup.endpoint_eq
#print axioms CopyLookup.search_eq_lookup
#print axioms CopyLookup.search_eq_expansion
#print axioms CopyLookup.search_none_iff
