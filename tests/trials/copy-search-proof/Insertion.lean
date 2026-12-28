import CopySearch

/-!
Compare one column of the written insertion table with the LEFT search
loop in numpy_searchsorted.mojo. For a fixed key, a sorted input gives a
true prefix followed by a false suffix, including all-true and all-false
columns. No comparison is needed on an empty column.
-/
namespace Insertion

-- The written insertion adds the promoted truth values from right to left.
def count (before : Nat → Bool) (start : Nat) : Nat → Nat
  | 0 => 0
  | n + 1 => (before start).toNat + count before (start + 1) n

theorem count_le (before : Nat → Bool) (start n : Nat) :
    count before start n ≤ n := by
  induction n generalizing start with
  | zero => exact Nat.le_refl _
  | succ n ih =>
    have := ih (start + 1)
    rw [count]
    cases before start <;> simp <;> omega

-- The cutoff counts exactly those rows below the key, even with duplicates.
theorem count_partition (before : Nat → Bool) (start n : Nat)
    (sorted : ∀ i j, start ≤ i → i ≤ j → j < start + n → before j → before i) :
    ∀ i, start ≤ i → i < start + n → (before i ↔ i < start + count before start n) := by
  induction n generalizing start with
  | zero => intro i lo hi; omega
  | succ n ih =>
    have tail := ih (start + 1) (fun i j lo ij hi => sorted i j (by omega) ij (by omega))
    intro i lo hi
    rw [count]
    cases h : before start with
    | false =>
      have empty : count before (start + 1) n = 0 := by
        have bound := count_le before (start + 1) n
        by_cases zero : count before (start + 1) n = 0
        · exact zero
        exfalso
        have yes := (tail (start + 1) (by omega) (by omega)).mpr (by omega)
        have := sorted start (start + 1) (by omega) (by omega) (by omega) yes
        simp [h] at this
      have no : before i ≠ true := fun yes => by
        have := sorted start i (by omega) lo hi yes
        simp [h] at this
      simp [empty, no, Nat.not_lt_of_ge lo]
    | true =>
      by_cases first : i = start
      · subst i; simp [h]; omega
      · rw [tail i (by omega) (by omega)]
        simp only [Bool.toNat_true]
        omega

-- CopySearch advances on endpoint <= query. Encode true as 0 and false
-- as 1 so its test at query 0 is exactly "before middle".
def search (before : Nat → Bool) (n : Nat) : Nat :=
  CopySearch.search (fun i => (!before i).toNat) 0 n 0 n

theorem search_eq_count (before : Nat → Bool) (n : Nat)
    (sorted : ∀ i j, i ≤ j → j < n → before j → before i) :
    search before n = count before 0 n := by
  apply CopySearch.search_partition _ _ _ _ _ _ _ _ (Nat.zero_le _) (count_le _ _ _)
    (Nat.le_refl _) (by omega)
  intro i hi
  have cut := count_partition before 0 n
    (fun a b _ ab hb => sorted a b ab (by omega)) i (Nat.zero_le _) (by omega)
  cases h : before i <;> simp [h] at cut ⊢ <;> assumption

/-- Strict weak order laws allow distinct values to tie. In particular, they
do not require tied signed zeros or NaNs to be equal as stored values. -/
structure StrictWeakOrder {α : Type} (less : α → α → Bool) : Prop where
  asymmetric : ∀ a b, less a b → ¬less b a
  negative_transitive : ∀ a b c, ¬less a b → ¬less b c → ¬less a c

/-- The actual ascending guard: reject a row when it is below its predecessor.
It makes no comparison for empty and singleton arrays. -/
def Ascending {α : Type} (less : α → α → Bool) (rows : Nat → α) (n : Nat) : Prop :=
  ∀ i, i + 1 < n → ¬less (rows (i + 1)) (rows i)

-- With a weak order, "not below the previous row" preserves every key's
-- true prefix. Negative transitivity supplies this step even when rows tie.
theorem ascending_true_prefix {α : Type} (less : α → α → Bool)
    (order : StrictWeakOrder less) (rows : Nat → α) (n : Nat)
    (sorted : Ascending less rows n) (key : α) :
    ∀ i j, i ≤ j → j < n → less (rows j) key → less (rows i) key := by
  intro i j
  induction j generalizing i with
  | zero =>
    intro ij _ before
    have first : i = 0 := by omega
    simpa [first] using before
  | succ j ih =>
    intro ij inside before
    by_cases last : i = j + 1
    · simpa [last] using before
    · by_cases previous : less (rows j) key
      · exact ih i (by omega) (by omega) previous
      · exact False.elim (order.negative_transitive (rows (j + 1)) (rows j) key
          (sorted j inside) previous before)

/-- An array passing the adjacent guard has the same left insertion point
whether we count the rows below a key or run the modeled binary search. The
same theorem covers integer and NaN-last float comparators satisfying the laws. -/
theorem search_eq_count_of_ascending {α : Type} (less : α → α → Bool)
    (order : StrictWeakOrder less) (rows : Nat → α) (n : Nat)
    (sorted : Ascending less rows n) (key : α) :
    search (fun i => less (rows i) key) n = count (fun i => less (rows i) key) 0 n := by
  exact search_eq_count _ n (ascending_true_prefix less order rows n sorted key)

-- Discharge the comparison laws used by _int_less. As before, Int models
-- mathematical integers; the runtime's separate Int64 bounds remain outside.
def intLess (a b : Int) : Bool := decide (a < b)

theorem int_strict_weak_order : StrictWeakOrder intLess := by
  constructor
  · intro a b ab ba
    simp only [intLess, decide_eq_true_eq] at ab ba
    omega
  · intro a b c ab bc ac
    simp only [intLess, decide_eq_true_eq] at ab bc ac
    omega

theorem int_search_eq_count (rows : Nat → Int) (n : Nat)
    (sorted : Ascending intLess rows n) (key : Int) :
    search (fun i => intLess (rows i) key) n = count (fun i => intLess (rows i) key) 0 n := by
  exact search_eq_count_of_ascending intLess int_strict_weak_order rows n sorted key

#print axioms count_le
#print axioms search_eq_count
#print axioms ascending_true_prefix
#print axioms search_eq_count_of_ascending
#print axioms int_strict_weak_order
#print axioms int_search_eq_count

end Insertion
