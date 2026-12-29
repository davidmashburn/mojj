import RecipeSpan

namespace RecipeSpan
open Composition Composition.Tree

variable {α β : Type}

-- One more level refines each depth-opaque node independently.
theorem frontier_step (d : Nat) (edge : Edge) (t : Tree α) :
    frontier (d + 1) edge t = (frontier d edge t).flatMap (frontier 1 edge) := by
  induction d generalizing t with
  | zero => simp [frontier]
  | succ d ih =>
    cases t with
    | stage a => simp [frontier]
    | compose f g =>
      cases edge <;> simp only [frontier, List.flatMap_append] <;> rw [ih, ih]

theorem atomic_refinement_prefix (xs : List (Tree α)) (edge : Edge) (n : Nat)
    (atomic : ∀ t ∈ xs.take n, Atomic t) :
    (xs.flatMap (frontier 1 edge)).take n = xs.take n := by
  induction n generalizing xs with
  | zero => simp
  | succ n ih =>
    cases xs with
    | nil => simp
    | cons t xs =>
      have first := atomic t (by simp)
      have rest : ∀ t ∈ xs.take n, Atomic t := by
        intro t member
        exact atomic t (by simp [member])
      cases t with
      | compose f g => cases first
      | stage a => simpa [frontier] using congrArg (List.cons (.stage a)) (ih xs rest)

theorem frontier_atomic_prefix (d : Nat) (edge : Edge) (t : Tree α) (n : Nat)
    (atomic : ∀ x ∈ (frontier d edge t).take n, Atomic x) :
    (frontier (d + 1) edge t).take n = (frontier d edge t).take n := by
  rw [frontier_step]
  exact atomic_refinement_prefix _ _ _ atomic

-- A binary composition can at most double the node count at the next level.
theorem frontier_step_length (d : Nat) (edge : Edge) (t : Tree α) :
    (frontier (d + 1) edge t).length ≤ 2 * (frontier d edge t).length := by
  induction d generalizing t with
  | zero => cases t <;> cases edge <;> simp [frontier]
  | succ d ih =>
    cases t with
    | stage a => simp [frontier]
    | compose f g =>
      cases edge
      · have hf := ih f
        have hg := ih g
        simp only [frontier, List.length_append] at hf hg ⊢
        omega
      · have hf := ih f
        have hg := ih g
        simp only [frontier, List.length_append] at hf hg ⊢
        omega

theorem repeated_window_full {d cap : Nat} {edge : Edge} {f : Tree α}
    (full : (window d cap edge f).length = cap) :
    (window d cap edge (.compose f f)).length = cap := by
  cases d with
  | zero => simpa only [window, frontier, List.length_take, List.length_singleton] using full
  | succ d =>
    have enough : cap ≤ (frontier (d + 1) edge f).length := by
      simp only [window, List.length_take] at full
      omega
    have growth := frontier_step_length d edge f
    cases edge <;> simp only [window, frontier, List.length_take, List.length_append] <;> omega

-- An accepted prefix cannot cross a depth-opaque node. Fullness prevents it
-- from exhausting the near copy of f and reaching the second copy.
theorem repeated_window_prefix {d cap n : Nat} {edge : Edge} {f : Tree α}
    (full : (window d cap edge f).length = cap) (bound : n ≤ cap)
    (atomic : ∀ t ∈ (window d cap edge (.compose f f)).take n, Atomic t) :
    (window d cap edge (.compose f f)).take n = (window d cap edge f).take n := by
  cases d with
  | zero =>
    cases n with
    | zero => simp
    | succ n =>
      cases cap with
      | zero => omega
      | succ cap =>
        have impossible := atomic (.compose f f) (by simp [window, frontier])
        cases impossible
  | succ d =>
    have doubled : frontier (d + 1) edge (.compose f f) =
        frontier d edge f ++ frontier d edge f := by cases edge <;> rfl
    simp only [window, List.take_take, Nat.min_eq_left bound] at atomic ⊢
    rw [doubled] at atomic ⊢
    have near : ∀ t ∈ (frontier d edge f).take n, Atomic t := by
      intro t member
      apply atomic t
      rw [List.take_append]
      exact List.mem_append_left _ member
    have stable := frontier_atomic_prefix d edge f n near
    have enough : n ≤ (frontier (d + 1) edge f).length := by
      simp only [window, List.length_take] at full
      omega
    have size := congrArg List.length stable
    simp only [List.length_take] at size
    rw [List.take_append_of_le_length (by omega)]
    exact stable.symm

/-- Doubling at a fixed cutoff can remove eligible candidates, never add one,
provided both edge windows of the original repeated child are already full. -/
theorem repeated_candidate_of_full {same : α → β → Bool} {pattern : List β}
    {dyad : Bool} {d cap left right : Nat} {f : Tree α}
    (outerFull : (window d cap .outer f).length = cap)
    (innerFull : (window d cap .inner f).length = cap)
    (accepted : accepts same pattern dyad cap
      (window d cap .outer (.compose f f)) (window d cap .inner (.compose f f)) left right) :
    accepts same pattern dyad cap (window d cap .outer f) (window d cap .inner f) left right := by
  simp only [accepts, Bool.and_eq_true, decide_eq_true_eq] at accepted ⊢
  obtain ⟨⟨size, lp, rp, sum, lb, rb, partialSpan, innermost⟩, matched⟩ := accepted
  have outerRepeated := repeated_window_full outerFull
  have innerRepeated := repeated_window_full innerFull
  have atomic := only_stages matched
  have l := repeated_window_prefix outerFull (by omega : left ≤ cap)
    (fun t member => atomic t (List.mem_append_left _ (List.mem_reverse.mpr member)))
  have r := repeated_window_prefix innerFull (by omega : right ≤ cap)
    (fun t member => atomic t (List.mem_append_right _ member))
  constructor
  · simpa only [outerFull, innerFull, outerRepeated, innerRepeated] using
      And.intro size (And.intro lp (And.intro rp (And.intro sum
        (And.intro lb (And.intro rb (And.intro partialSpan innermost))))))
  · simpa only [l, r] using matched

theorem repeated_miss_of_full {same : α → β → Bool} {pattern : List β}
    {dyad : Bool} {d cap left right : Nat} {f : Tree α}
    (outerFull : (window d cap .outer f).length = cap)
    (innerFull : (window d cap .inner f).length = cap)
    (miss : ¬ accepts same pattern dyad cap
      (window d cap .outer f) (window d cap .inner f) left right) :
    ¬ accepts same pattern dyad cap (window d cap .outer (.compose f f))
      (window d cap .inner (.compose f f)) left right := by
  exact fun accepted => miss (repeated_candidate_of_full outerFull innerFull accepted)

-- The transfer is nonvacuous at a cutoff that exposes the matched stages.
example : let f : Tree Nat := .compose (.stage 2) (.stage 3)
    (window 2 2 .outer f).length = 2 ∧ (window 2 2 .inner f).length = 2 ∧
    accepts (· == ·) [3, 2] false 2 (window 2 2 .outer (.compose f f))
      (window 2 2 .inner (.compose f f)) 1 1 := by decide

-- One less level makes the repeated child opaque and removes the candidate.
example : let f : Tree Nat := .compose (.stage 2) (.stage 3)
    accepts (· == ·) [3, 2] false 2 (window 1 2 .outer f) (window 1 2 .inner f) 1 1 ∧
    ¬ accepts (· == ·) [3, 2] false 2 (window 1 2 .outer (.compose f f))
      (window 1 2 .inner (.compose f f)) 1 1 := by decide

-- Fullness is necessary: otherwise doubling can expose a proper subphrase
-- where the original candidate occupied the entire expression.
example : let f : Tree Nat := .stage 2
    ¬ accepts (· == ·) [2, 2] false 2 (window 1 2 .outer f) (window 1 2 .inner f) 1 1 ∧
    accepts (· == ·) [2, 2] false 2 (window 1 2 .outer (.compose f f))
      (window 1 2 .inner (.compose f f)) 1 1 := by decide

end RecipeSpan

#print axioms RecipeSpan.frontier_step
#print axioms RecipeSpan.atomic_refinement_prefix
#print axioms RecipeSpan.frontier_atomic_prefix
#print axioms RecipeSpan.frontier_step_length
#print axioms RecipeSpan.repeated_window_full
#print axioms RecipeSpan.repeated_window_prefix
#print axioms RecipeSpan.repeated_candidate_of_full
#print axioms RecipeSpan.repeated_miss_of_full
