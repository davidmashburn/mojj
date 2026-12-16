import Std

/-! Natural-number model of the copy-reference endpoint binary-search loop.
Fuel makes recursion structural; the width invariant proves `n` steps suffice.
-/
namespace CopySearch

def search (endpoint : Nat → Nat) (query : Nat) : Nat → Nat → Nat → Nat
  | 0, lower, _ => lower
  | fuel + 1, lower, upper =>
      if lower < upper then
        let middle := lower + (upper - lower) / 2
        if endpoint middle ≤ query then
          search endpoint query fuel (middle + 1) upper
        else
          search endpoint query fuel lower middle
      else lower

/-- Explicit invariant: the answer is inside the search interval, every tested
index is valid, and the remaining width is at most the remaining fuel. -/
theorem search_partition (endpoint : Nat → Nat) (query n cutoff fuel lower upper : Nat)
    (partition : ∀ i, i < n → (endpoint i ≤ query ↔ i < cutoff))
    (left : lower ≤ cutoff) (right : cutoff ≤ upper) (valid : upper ≤ n)
    (width : upper - lower ≤ fuel) :
    search endpoint query fuel lower upper = cutoff := by
  induction fuel generalizing lower upper with
  | zero => simp only [search]; omega
  | succ fuel ih =>
      simp only [search]
      split
      next active =>
        let middle := lower + (upper - lower) / 2
        have middle_left : lower ≤ middle := by dsimp [middle]; omega
        have middle_right : middle < upper := by dsimp [middle]; omega
        have middle_valid : middle < n := by omega
        change (if endpoint middle ≤ query then
          search endpoint query fuel (middle + 1) upper
          else search endpoint query fuel lower middle) = cutoff
        by_cases tested : endpoint middle ≤ query
        · rw [ite_eq_left tested]
          have before : middle < cutoff := (partition middle middle_valid).mp tested
          apply ih <;> omega
        · rw [ite_eq_right tested]
          have after : ¬middle < cutoff := by
            intro before
            exact tested ((partition middle middle_valid).mpr before)
          apply ih <;> omega
      next inactive => omega

/-- A monotone endpoint sequence has the required partition for every finite
length and every query, including duplicates and queries beyond the last end. -/
theorem monotone_partition (endpoint : Nat → Nat) (query n : Nat)
    (monotone : ∀ i j, i ≤ j → endpoint i ≤ endpoint j) :
    ∃ cutoff, cutoff ≤ n ∧
      ∀ i, i < n → (endpoint i ≤ query ↔ i < cutoff) := by
  induction n with
  | zero =>
      refine ⟨0, by omega, ?_⟩
      intro i hi
      omega
  | succ n ih =>
      by_cases last : endpoint n ≤ query
      · refine ⟨n + 1, by omega, ?_⟩
        intro i hi
        have below := monotone i n (by omega)
        constructor <;> intro h <;> omega
      · obtain ⟨cutoff, bound, partition⟩ := ih
        refine ⟨cutoff, by omega, ?_⟩
        intro i hi
        by_cases earlier : i < n
        · exact partition i earlier
        · have eq : i = n := by omega
          subst i
          constructor <;> intro h <;> omega

/-- The modeled loop returns the first endpoint strictly greater than query,
or `n` when no such endpoint exists. -/
theorem search_first_strict_upper (endpoint : Nat → Nat) (query n : Nat)
    (monotone : ∀ i j, i ≤ j → endpoint i ≤ endpoint j) :
    let result := search endpoint query n 0 n
    result ≤ n ∧
      (∀ i, i < result → endpoint i ≤ query) ∧
      (result < n → query < endpoint result) := by
  obtain ⟨cutoff, bound, partition⟩ := monotone_partition endpoint query n monotone
  have result := search_partition endpoint query n cutoff n 0 n partition
    (by omega) bound (by omega) (by omega)
  dsimp
  rw [result]
  refine ⟨bound, ?_, ?_⟩
  · intro i before
    exact (partition i (by omega)).mpr before
  · intro inside
    have not_le : ¬endpoint cutoff ≤ query := by
      intro le
      have := (partition cutoff inside).mp le
      omega
    omega

/-- Inclusive cumulative endpoints built from nonnegative counts. -/
def prefixEndpoint (counts : Nat → Nat) : Nat → Nat
  | 0 => counts 0
  | i + 1 => prefixEndpoint counts i + counts (i + 1)

theorem prefix_monotone (counts : Nat → Nat) (i j : Nat) (order : i ≤ j) :
    prefixEndpoint counts i ≤ prefixEndpoint counts j := by
  induction j generalizing i with
  | zero =>
      have eq : i = 0 := by omega
      subst i
      exact Nat.le_refl _
  | succ j ih =>
      by_cases earlier : i ≤ j
      · have below := ih i earlier
        simp only [prefixEndpoint]
        omega
      · have eq : i = j + 1 := by omega
        subst i
        exact Nat.le_refl _

/-- No arbitrary-cutoff assumption remains for cumulative count endpoints. -/
theorem prefix_search_correct (counts : Nat → Nat) (query n : Nat) :
    let result := search (prefixEndpoint counts) query n 0 n
    result ≤ n ∧
      (∀ i, i < result → prefixEndpoint counts i ≤ query) ∧
      (result < n → query < prefixEndpoint counts result) := by
  exact search_first_strict_upper (prefixEndpoint counts) query n (prefix_monotone counts)

-- Empty input, repeated endpoints, exact boundary, and past-total query.
example : search (fun _ => 0) 0 0 0 0 = 0 := by decide
example : search (fun i => if i < 3 then 2 else 5) 2 4 0 4 = 3 := by decide
example : search (fun _ => 2) 2 4 0 4 = 4 := by decide

end CopySearch

#print axioms CopySearch.search_partition
#print axioms CopySearch.monotone_partition
#print axioms CopySearch.search_first_strict_upper
#print axioms CopySearch.prefix_monotone
#print axioms CopySearch.prefix_search_correct
