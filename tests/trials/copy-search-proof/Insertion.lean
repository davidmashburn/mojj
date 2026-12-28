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

#print axioms count_le
#print axioms search_eq_count

end Insertion
