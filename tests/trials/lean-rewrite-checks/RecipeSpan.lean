import Composition

/-!
Match a contiguous recipe across an "of" boundary. Both edge windows start
at the join. Opaque compositions at the depth limit can be context, never a
matched stage. The pattern fits in a window, and each side consumes at least
one stage, so a successful match leaves room to see one extra node per side.
-/
namespace RecipeSpan
open Composition Composition.Tree

variable {α β : Type}

-- The Mojo collector appends into a shared list and returns as soon as
-- the list fills. Thread that list through the two recursive visits.
def collect (cap : Nat) (edge : Edge) : Nat → Tree α → List (Tree α) → List (Tree α)
  | 0, t, acc => if acc.length = cap then acc else acc ++ [t]
  | _ + 1, .stage x, acc => if acc.length = cap then acc else acc ++ [.stage x]
  | d + 1, .compose f g, acc =>
      if acc.length = cap then acc
      else match edge with
        | .outer => collect cap .outer d f (collect cap .outer d g acc)
        | .inner => collect cap .inner d g (collect cap .inner d f acc)

theorem truncate_twice (xs ys : List α) (cap : Nat) :
    (xs.take cap ++ ys).take cap = (xs ++ ys).take cap := by
  by_cases h : xs.length ≤ cap
  · rw [List.take_of_length_le h]
  · rw [List.take_append_of_le_length (by rw [List.length_take]; omega),
        List.take_append_of_le_length (by omega), List.take_take, Nat.min_self]

theorem collect_spec (cap : Nat) (edge : Edge) (d : Nat) (t : Tree α)
    (acc : List (Tree α)) (h : acc.length ≤ cap) :
    collect cap edge d t acc = (acc ++ frontier d edge t).take cap := by
  induction d generalizing t acc with
  | zero =>
    rw [collect, frontier]
    split
    · subst cap
      rw [List.take_left]
    · exact (List.take_of_length_le (by simp; omega)).symm
  | succ d ih =>
    cases t with
    | stage =>
      rw [collect, frontier]
      split
      · subst cap
        rw [List.take_left]
      · exact (List.take_of_length_le (by simp; omega)).symm
    | compose f g =>
      cases edge <;> rw [collect] <;> split
      all_goals first
        | subst cap; rw [List.take_left]
        | rw [frontier, ih _ acc h, ih _ _ (by rw [List.length_take]; omega),
              truncate_twice, List.append_assoc]

theorem collected (cap : Nat) (edge : Edge) (d : Nat) (t : Tree α) :
    collect cap edge d t [] = window d cap edge t := by
  rw [collect_spec _ _ _ _ _ (Nat.zero_le _), List.nil_append, window]

-- Model the structural check on a non-composition stage separately. Its
-- acceptance policy cannot change grouping or move an argument to a new stage.
def fits (same : α → β → Bool) : List (Tree α) → List β → Bool
  | [], [] => true
  | .stage x :: xs, y :: ys => same x y && fits same xs ys
  | _, _ => false

theorem only_stages {same : α → β → Bool} {xs : List (Tree α)} {ys : List β}
    (h : fits same xs ys) : ∀ t ∈ xs, Atomic t := by
  induction xs generalizing ys with
  | nil => simp
  | cons x xs ih =>
    cases x <;> cases ys <;> simp [fits] at h
    exact List.forall_mem_cons.mpr ⟨trivial, ih h.2⟩

-- One candidate of the bounded search. Capacity is the maximum recipe
-- length. Pre-filtering by first word can only discard a candidate.
def accepts (same : α → β → Bool) (pattern : List β) (dyad : Bool)
    (capacity : Nat) (outer inner : List (Tree α)) (left right : Nat) : Bool :=
  decide (pattern.length ≤ capacity ∧ 0 < left ∧ 0 < right ∧
    left + right = pattern.length ∧ left ≤ outer.length ∧ right ≤ inner.length ∧
    (left ≠ outer.length ∨ right ≠ inner.length) ∧
    (dyad = true → right = inner.length)) &&
    fits same ((outer.take left).reverse ++ inner.take right) pattern

theorem view_ne_nil (edge : Edge) (t : Tree α) : view edge t ≠ [] := by
  cases edge <;> simp [view, stages_ne_nil]

theorem expansion_length (edge : Edge) (xs : List (Tree α)) :
    xs.length ≤ (xs.flatMap (view edge)).length := by
  induction xs with
  | nil => exact Nat.le_refl _
  | cons x xs ih =>
    have h := List.length_pos_iff.mpr (view_ne_nil edge x)
    simp only [List.length_cons, List.flatMap_cons, List.length_append]
    omega

-- A full window can hide additional stages. A shorter consumed prefix
-- cannot. The dyadic guard relies on this distinction.
theorem no_context {d cap n : Nat} {edge : Edge} {t : Tree α}
    (valid : ValidSelection d cap edge t n) (spare : n < cap) :
    (outside edge t n).1 = none ↔ n = (window d cap edge t).length := by
  have rem := (outside_spec edge t n).1
  constructor
  · intro closed
    have length := expansion_length edge (frontier d edge t)
    rw [frontier_expands] at length
    rw [closed] at rem
    have empty : (view edge t).drop n = [] := by
      rw [← rem]
      cases edge <;> rfl
    have size := congrArg List.length empty
    have bound := valid.1
    simp only [window, List.length_take, List.length_drop, List.length_nil] at size bound ⊢
    omega
  · intro eq
    have full : (window d cap edge t).take n = frontier d edge t := by
      simp only [window, List.length_take] at eq
      rw [window, List.take_take, Nat.min_eq_left (by omega : n ≤ cap)]
      exact List.take_of_length_le (by omega)
    have part := selected_prefix d cap edge t n valid
    rw [full, frontier_expands] at part
    have empty : (view edge t).drop n = [] := by
      have len := congrArg List.length part
      rw [List.length_take] at len
      exact List.drop_eq_nil_of_le (by omega)
    rw [empty] at rem
    cases ho : (outside edge t n).1 with
    | none => rfl
    | some kept =>
      rw [ho] at rem
      exact False.elim (view_ne_nil edge kept (by cases edge <;> exact rem))

theorem present {xs ys : List (Tree α)} (positive : 0 < ys.length) :
    phrase xs ys ≠ none := by
  intro h
  have empty := stages_phrase xs ys
  rw [h] at empty
  have len := congrArg List.length empty
  have bound := expansion_length .inner ys
  simp only [optionalStages, List.length_nil, List.length_append] at len
  omega

-- This uses the source's three reconstruction cases. The observations are
-- the stage result (including errors) and the final state of the computation.
theorem accepted {same : α → β → Bool} {pattern : List β} {dyad : Bool}
    {d cap left right : Nat} {outer inner : Tree α}
    (h : accepts same pattern dyad cap (window d cap .outer outer)
      (window d cap .inner inner) left right)
    (sem : Semantics α ε σ ν) :
    (dyad = true → (outside .inner inner right).1 = none) ∧
    ∃ rebuilt,
      sourceRebuild (outside .outer outer left).1
        (phrase ((window d cap .outer outer).take left)
          ((window d cap .inner inner).take right))
        (outside .inner inner right).1 = some rebuilt ∧
      ∀ args state, evaluate sem rebuilt args state =
        evaluate sem (.compose outer inner) args state := by
  simp only [accepts, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨size, lp, rp, sum, lb, rb, partialSpan, innermost⟩, matched⟩ := h
  have atomic := only_stages matched
  have lv : ValidSelection d cap .outer outer left :=
    ⟨lb, fun t ht => atomic t (List.mem_append_left _ (List.mem_reverse.mpr ht))⟩
  have rv : ValidSelection d cap .inner inner right :=
    ⟨rb, fun t ht => atomic t (List.mem_append_right _ ht)⟩
  have l := no_context lv (by omega)
  have r := no_context rv (by omega)
  refine ⟨fun dy => r.mpr (innermost dy), source_regroup_correct sem d cap _ _ _ _ lv rv ?_ ?_⟩
  · apply present
    rw [List.length_take]
    omega
  · exact partialSpan.imp (mt l.mp) (mt r.mp)

-- Both windows are full. The same two stages are eligible for a monadic
-- substitution and ineligible for a dyadic one because stage 4 follows.
example : accepts (· == ·) [2, 3] false 2 [.stage 2, .stage 1] [.stage 3, .stage 4] 1 1 := by
  decide
example : ¬ accepts (· == ·) [2, 3] true 2 [.stage 2, .stage 1] [.stage 3, .stage 4] 1 1 := by
  decide
example : ¬ accepts (fun _ _ => true) [2, 3] true 2
    [.compose (.stage 1) (.stage 2), .stage 0] [.stage 3] 1 1 := by decide

end RecipeSpan

#print axioms RecipeSpan.collected
#print axioms RecipeSpan.only_stages
#print axioms RecipeSpan.no_context
#print axioms RecipeSpan.present
#print axioms RecipeSpan.accepted
