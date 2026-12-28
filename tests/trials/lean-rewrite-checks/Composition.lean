import Std

/-!
Whole-result composition and contiguous recipe regrouping.

This is a model of `ComposeAll`, `_edge`, `_outside`, and `_group_recipe`.
Non-composition syntax (including forks and rank-sensitive verbs) is an opaque
stage. A stage may inspect and update arbitrary state and may fail; failures
retain that state and prevent every subsequent stage from running. State can
include an effect/call trace. Only the rightmost stage receives dyadic input;
every successful stage changes the input mode to monadic.

The structural proof covers arbitrary binary trees, partial matches on both
sides of a join, and depth-limited edge windows. A consumed frontier node must
be a non-composition stage. Deeper opaque composition nodes remain outside the
match. This condition matters: `_outside` counts composition leaves, not opaque
frontier nodes. Recipe matching must reject a composed opaque node when matching
a flattened recipe stage.

Manual boundaries: this does not verify the Mojo arena/index implementation,
sentinel zero, traversal bounds, recipe recognition, kernel equivalence, rank
metadata, descriptions, allocation/resource failures, or external concurrency.
The matcher must establish `ValidSelection`, a nonempty matched phrase, and
at least one remaining outside context. The latter is its partial-span guard.
The functional window is the prefix of the depth-limited traversal; connecting
it to the mutable bounded collector remains a code-review obligation. The
effect model covers sequential state and short-circuit errors, not all IO.
-/

namespace Composition

inductive Tree (Stage : Type) where
  | stage (name : Stage)
  | compose (outer inner : Tree Stage)
  deriving Repr, DecidableEq

open Tree

/-- Stages in written outer-to-inner order; execution runs in reverse. -/
def stages : Tree α → List α
  | .stage a => [a]
  | .compose f g => stages f ++ stages g

def optionalStages : Option (Tree α) → List α
  | none => []
  | some t => stages t

theorem stages_ne_nil (t : Tree α) : stages t ≠ [] := by
  induction t with
  | stage a => simp [stages]
  | compose f g ihf _ => simp [stages, ihf]

/-- Absence denotes the identity context, not an executable empty verb. -/
def join : Option (Tree α) → Option (Tree α) → Option (Tree α)
  | none, t => t
  | t, none => t
  | some f, some g => some (.compose f g)

theorem stages_join (f g : Option (Tree α)) :
    optionalStages (join f g) = optionalStages f ++ optionalStages g := by
  cases f <;> cases g <;> simp [join, optionalStages, stages]

inductive Input (Value : Type) where
  | monad (y : Value)
  | dyad (x y : Value)
  deriving Repr, DecidableEq

/-- State is kept even when a stage raises an error. -/
abbrev Result (Error State Value : Type) := Except Error Value × State

def next (r : Result ε σ α) (k : α → σ → Result ε σ β) : Result ε σ β :=
  match r with
  | (.error error, state) => (.error error, state)
  | (.ok value, state) => k value state

theorem next_assoc (r : Result ε σ α)
    (f : α → σ → Result ε σ β) (g : β → σ → Result ε σ γ) :
    next (next r f) g = next r (fun a state => next (f a state) g) := by
  rcases r with ⟨result, state⟩
  cases result <;> rfl

theorem next_identity (r : Result ε σ α) :
    next r (fun a state => (.ok a, state)) = r := by
  rcases r with ⟨result, state⟩
  cases result <;> rfl

structure Semantics (Stage Error State Value : Type) where
  monad : Stage → Value → State → Result Error State Value
  dyad : Stage → Value → Value → State → Result Error State Value

/-- Stage internals remain opaque, including all their error/effect behavior. -/
def invoke (sem : Semantics α ε σ ν) (a : α) (args : Input ν) (state : σ) :
    Result ε σ (Input ν) :=
  let result := match args with
    | .monad y => sem.monad a y state
    | .dyad x y => sem.dyad a x y state
  next result (fun y state => (.ok (.monad y), state))

def evaluate (sem : Semantics α ε σ ν) : Tree α → Input ν → σ → Result ε σ (Input ν)
  | .stage a, args, state => invoke sem a args state
  | .compose f g, args, state =>
      next (evaluate sem g args state) (evaluate sem f)

/-- A reference list evaluator, independent of tree grouping. -/
def execute (sem : Semantics α ε σ ν) : List α → Input ν → σ → Result ε σ (Input ν)
  | [], args, state => (.ok args, state)
  | a :: rest, args, state => next (execute sem rest args state) (invoke sem a)

theorem execute_append (sem : Semantics α ε σ ν) (xs ys : List α)
    (args : Input ν) (state : σ) :
    execute sem (xs ++ ys) args state =
      next (execute sem ys args state) (execute sem xs) := by
  induction xs generalizing args state with
  | nil => simp [execute, next_identity]
  | cons a xs ih =>
      simp only [List.cons_append, execute, ih, next_assoc]

theorem evaluate_stages (sem : Semantics α ε σ ν) (t : Tree α)
    (args : Input ν) (state : σ) :
    evaluate sem t args state = execute sem (stages t) args state := by
  induction t generalizing args state with
  | stage a => rfl
  | compose f g ihf ihg =>
      simp only [evaluate, stages, execute_append, ihg]
      generalize execute sem (stages g) args state = result
      rcases result with ⟨result, state'⟩
      cases result with
      | error error => rfl
      | ok value => exact ihf value state'

/-- Equality includes the value/error and final effect state. -/
theorem same_stages_same_evaluation (sem : Semantics α ε σ ν) (a b : Tree α)
    (same : stages a = stages b) (args : Input ν) (state : σ) :
    evaluate sem a args state = evaluate sem b args state := by
  rw [evaluate_stages, evaluate_stages, same]

theorem success_is_monadic (sem : Semantics α ε σ ν) (t : Tree α)
    (args : Input ν) (state : σ) (out : Input ν) (finalState : σ)
    (success : evaluate sem t args state = (.ok out, finalState)) :
    ∃ y, out = .monad y := by
  induction t generalizing args state with
  | stage a =>
      cases args <;> simp only [evaluate, invoke] at success
      all_goals
        unfold next at success
        split at success
        · cases success
        · cases success
          exact ⟨_, rfl⟩
  | compose f g ihf _ =>
      simp only [evaluate, next] at success
      split at success
      · cases success
      · exact ihf _ _ success

/-- The original dyadic input can reach only the innermost/rightmost stage. -/
theorem rightmost_receives_input (sem : Semantics α ε σ ν) (prefixStages : List α)
    (rightmost : α) (args : Input ν) (state : σ) :
    execute sem (prefixStages ++ [rightmost]) args state =
      next (invoke sem rightmost args state) (execute sem prefixStages) := by
  rw [execute_append]
  rfl

theorem inner_error_stops_outer (sem : Semantics α ε σ ν) (outer inner : Tree α)
    (args : Input ν) (state finalState : σ) (error : ε)
    (failed : evaluate sem inner args state = (.error error, finalState)) :
    evaluate sem (.compose outer inner) args state = (.error error, finalState) := by
  rw [evaluate, failed]
  rfl

inductive Edge where
  | outer
  | inner
  deriving Repr, DecidableEq

/-- Near-to-far order: the outer tree's right edge or inner tree's left edge. -/
def view (edge : Edge) (t : Tree α) : List α :=
  match edge with
  | .outer => (stages t).reverse
  | .inner => stages t

def optionalView (edge : Edge) (t : Option (Tree α)) : List α :=
  match edge with
  | .outer => (optionalStages t).reverse
  | .inner => optionalStages t

/-- Functional `_outside`: remove near-edge leaves, threading unused count. -/
def outside (edge : Edge) : Tree α → Nat → Option (Tree α) × Nat
  | t, 0 => (some t, 0)
  | .stage _, n + 1 => (none, n)
  | .compose f g, n + 1 =>
      match edge with
      | .outer =>
          let (near, left) := outside .outer g (n + 1)
          let (far, left) := outside .outer f left
          (join far near, left)
      | .inner =>
          let (near, left) := outside .inner f (n + 1)
          let (far, left) := outside .inner g left
          (join near far, left)

theorem outside_spec (edge : Edge) (t : Tree α) (count : Nat) :
    optionalView edge (outside edge t count).1 = (view edge t).drop count ∧
      (outside edge t count).2 = count - (view edge t).length := by
  induction t generalizing count edge with
  | stage a =>
      cases count <;> cases edge <;>
        simp [outside, optionalView, optionalStages, view, stages]
  | compose f g ihf ihg =>
      cases count with
      | zero => cases edge <;> simp [outside, optionalView, optionalStages, view]
      | succ count =>
          cases edge with
          | outer =>
              rcases ihg .outer (count + 1) with ⟨near, nearCount⟩
              rcases ihf .outer (outside .outer g (count + 1)).2 with ⟨far, farCount⟩
              simp only [outside, optionalView, stages_join, List.reverse_append]
              change _ ++ _ = _ ∧ _ = _
              change _ at near far
              rw [show (optionalStages (outside Edge.outer g (count + 1)).1).reverse =
                    ((stages g).reverse).drop (count + 1) from near]
              rw [show (optionalStages (outside Edge.outer f
                    (outside Edge.outer g (count + 1)).2).1).reverse =
                    ((stages f).reverse).drop (outside Edge.outer g (count + 1)).2 from far]
              simp only [view, List.length_reverse] at nearCount farCount
              rw [nearCount] at farCount ⊢
              rw [farCount]
              simp [view, stages, List.reverse_append, List.drop_append, Nat.sub_sub]
          | inner =>
              rcases ihf .inner (count + 1) with ⟨near, nearCount⟩
              rcases ihg .inner (outside .inner f (count + 1)).2 with ⟨far, farCount⟩
              simp only [outside, optionalView, stages_join]
              change _ ++ _ = _ ∧ _ = _
              rw [show optionalStages (outside Edge.inner f (count + 1)).1 =
                    (stages f).drop (count + 1) from near]
              rw [show optionalStages (outside Edge.inner g
                    (outside Edge.inner f (count + 1)).2).1 =
                    (stages g).drop (outside Edge.inner f (count + 1)).2 from far]
              simp only [view] at nearCount farCount
              rw [nearCount] at farCount ⊢
              rw [farCount]
              simp [view, stages, List.drop_append, Nat.sub_sub]

theorem outside_inner_partition (t : Tree α) (count : Nat) :
    (stages t).take count ++ optionalStages (outside .inner t count).1 = stages t := by
  rw [show optionalStages (outside .inner t count).1 = (stages t).drop count from
    (outside_spec .inner t count).1]
  exact List.take_append_drop count (stages t)

theorem outside_outer_partition (t : Tree α) (count : Nat) :
    optionalStages (outside .outer t count).1 ++
      ((stages t).reverse.take count).reverse = stages t := by
  have partition := List.take_append_drop count (view .outer t)
  rw [← (outside_spec .outer t count).1] at partition
  have reversed := congrArg List.reverse partition
  simpa [optionalView, view, List.reverse_append] using reversed

theorem outside_remaining_zero_of_some (edge : Edge) (t kept : Tree α) (count : Nat)
    (remains : (outside edge t count).1 = some kept) :
    (outside edge t count).2 = 0 := by
  have preserved := (outside_spec edge t count).1
  rw [remains] at preserved
  have lengths := congrArg List.length preserved
  have positive : 0 < (stages kept).length := by
    cases equality : stages kept with
    | nil => exact False.elim (stages_ne_nil kept equality)
    | cons a rest => simp
  have positiveView : 0 < (optionalView edge (some kept)).length := by
    cases edge <;> simpa [optionalView, optionalStages] using positive
  simp only [List.length_drop] at lengths
  rw [(outside_spec edge t count).2]
  omega

/-- The source never calls `_composed` with an absent far subtree. -/
theorem untouched_far_when_near_remains (edge : Edge) (near far kept : Tree α) (count : Nat)
    (remains : (outside edge near count).1 = some kept) :
    outside edge far (outside edge near count).2 = (some far, 0) := by
  rw [outside_remaining_zero_of_some edge near kept count remains]
  simp only [outside]

/-- At zero remaining depth, even a composition becomes an opaque chunk. -/
def frontier : Nat → Edge → Tree α → List (Tree α)
  | 0, _, t => [t]
  | _ + 1, _, .stage a => [.stage a]
  | depth + 1, .outer, .compose f g =>
      frontier depth .outer g ++ frontier depth .outer f
  | depth + 1, .inner, .compose f g =>
      frontier depth .inner f ++ frontier depth .inner g

/-- `_edge` with independent depth and stage-count bounds (both are four in Mojo). -/
def window (depth capacity : Nat) (edge : Edge) (t : Tree α) : List (Tree α) :=
  (frontier depth edge t).take capacity

theorem frontier_expands (depth : Nat) (edge : Edge) (t : Tree α) :
    (frontier depth edge t).flatMap (view edge) = view edge t := by
  induction depth generalizing edge t with
  | zero => simp [frontier]
  | succ depth ih =>
      cases t with
      | stage a => simp [frontier]
      | compose f g =>
          cases edge <;>
            simp [frontier, List.flatMap_append, ih, view, stages, List.reverse_append]

def Atomic : Tree α → Prop
  | .stage _ => True
  | .compose _ _ => False

theorem atomic_view_singleton (edge : Edge) (t : Tree α) (atomic : Atomic t) :
    ∃ a, view edge t = [a] := by
  cases t with
  | stage a => exact ⟨a, by cases edge <;> rfl⟩
  | compose f g => cases atomic

theorem flatMap_take_singletons (f : α → List β) (xs : List α) (count : Nat)
    (singletons : ∀ x ∈ xs.take count, ∃ y, f x = [y]) :
    (xs.take count).flatMap f = (xs.flatMap f).take count := by
  induction count generalizing xs with
  | zero => simp
  | succ count ih =>
      cases xs with
      | nil => simp
      | cons x xs =>
          obtain ⟨y, first⟩ := singletons x (by simp)
          have rest : ∀ a ∈ xs.take count, ∃ b, f a = [b] := by
            intro a member
            exact singletons a (by simp [member])
          simpa [List.flatMap_cons, first] using congrArg (List.cons y) (ih xs rest)

/-- A match may not consume a depth-opaque composition chunk. -/
def ValidSelection (depth capacity : Nat) (edge : Edge) (t : Tree α) (count : Nat) : Prop :=
  count ≤ (window depth capacity edge t).length ∧
    ∀ node ∈ (window depth capacity edge t).take count, Atomic node

theorem selected_prefix (depth capacity : Nat) (edge : Edge) (t : Tree α) (count : Nat)
    (valid : ValidSelection depth capacity edge t count) :
    ((window depth capacity edge t).take count).flatMap (view edge) =
      (view edge t).take count := by
  have capacityBound : count ≤ capacity := by
    have bound := valid.1
    simp only [window, List.length_take] at bound
    omega
  have windowPrefix : (window depth capacity edge t).take count =
      (frontier depth edge t).take count := by
    simp [window, List.take_take, Nat.min_eq_left capacityBound]
  have atomic := valid.2
  rw [windowPrefix] at atomic ⊢
  rw [flatMap_take_singletons (view edge) (frontier depth edge t) count]
  · rw [frontier_expands]
  · intro node member
    exact atomic_view_singleton edge node (atomic node member)

/-- Build the inner recipe stages in their written order. -/
def chainNodes : List (Tree α) → Option (Tree α)
  | [] => none
  | t :: rest => join (some t) (chainNodes rest)

/-- Then prepend the outer edge's stages, which arrive near-to-far. -/
def phrase (outer inner : List (Tree α)) : Option (Tree α) :=
  outer.foldl (fun rest t => join (some t) rest) (chainNodes inner)

theorem stages_chainNodes (nodes : List (Tree α)) :
    optionalStages (chainNodes nodes) = nodes.flatMap stages := by
  induction nodes with
  | nil => rfl
  | cons t nodes ih =>
      change optionalStages (join (some t) (chainNodes nodes)) = _
      rw [stages_join, ih]
      rfl

theorem stages_prepend (nodes : List (Tree α)) (seed : Option (Tree α)) :
    optionalStages (nodes.foldl (fun rest t => join (some t) rest) seed) =
      nodes.reverse.flatMap stages ++ optionalStages seed := by
  induction nodes generalizing seed with
  | nil => rfl
  | cons t nodes ih =>
      rw [List.foldl_cons, ih, stages_join]
      simp [optionalStages, List.reverse_cons, List.flatMap_append, List.append_assoc]

theorem reverse_node_views (nodes : List (Tree α)) :
    (nodes.flatMap (view .outer)).reverse = nodes.reverse.flatMap stages := by
  induction nodes with
  | nil => rfl
  | cons t nodes ih =>
      simp only [List.flatMap_cons, List.reverse_append, List.reverse_cons,
        List.flatMap_append]
      rw [ih]
      simp [view]

theorem stages_phrase (outer inner : List (Tree α)) :
    optionalStages (phrase outer inner) =
      (outer.flatMap (view .outer)).reverse ++ inner.flatMap (view .inner) := by
  rw [phrase, stages_prepend, stages_chainNodes, reverse_node_views]
  rfl

/-- Totalized strip/phrase/rebuild; absent contexts are identities. -/
def regroup (depth capacity : Nat) (outer inner : Tree α) (left right : Nat) :
    Option (Tree α) :=
  let matched := phrase ((window depth capacity .outer outer).take left)
    ((window depth capacity .inner inner).take right)
  let before := (outside .outer outer left).1
  let after := (outside .inner inner right).1
  join before (join matched after)

/-- No stage is removed, duplicated, or permuted by a valid contiguous regroup. -/
theorem regroup_stages (depth capacity : Nat) (outer inner : Tree α) (left right : Nat)
    (outerValid : ValidSelection depth capacity .outer outer left)
    (innerValid : ValidSelection depth capacity .inner inner right) :
    optionalStages (regroup depth capacity outer inner left right) =
      stages (.compose outer inner) := by
  simp only [regroup, stages_join, stages_phrase]
  rw [selected_prefix depth capacity .outer outer left outerValid,
    selected_prefix depth capacity .inner inner right innerValid]
  have before := outside_outer_partition outer left
  have after := outside_inner_partition inner right
  calc
    _ = (optionalStages (outside .outer outer left).1 ++
          ((stages outer).reverse.take left).reverse) ++
        ((stages inner).take right ++ optionalStages (outside .inner inner right).1) := by
      simp only [view, List.append_assoc]
    _ = _ := by rw [before, after]; rfl

/-- Valid selection always rebuilds an actual nonempty composition tree. -/
theorem regroup_tree (depth capacity : Nat) (outer inner : Tree α) (left right : Nat)
    (outerValid : ValidSelection depth capacity .outer outer left)
    (innerValid : ValidSelection depth capacity .inner inner right) :
    ∃ rebuilt, regroup depth capacity outer inner left right = some rebuilt ∧
      stages rebuilt = stages (.compose outer inner) := by
  have preserved := regroup_stages depth capacity outer inner left right outerValid innerValid
  cases result : regroup depth capacity outer inner left right with
  | none =>
      rw [result] at preserved
      exact False.elim (stages_ne_nil (.compose outer inner) preserved.symm)
  | some rebuilt =>
      rw [result] at preserved
      exact ⟨rebuilt, rfl, preserved⟩

/-- Applies to monadic and dyadic calls, arbitrary state changes, and all errors. -/
theorem regroup_correct (sem : Semantics α ε σ ν) (depth capacity : Nat)
    (outer inner : Tree α) (left right : Nat)
    (outerValid : ValidSelection depth capacity .outer outer left)
    (innerValid : ValidSelection depth capacity .inner inner right) :
    ∃ rebuilt, regroup depth capacity outer inner left right = some rebuilt ∧
      ∀ args state, evaluate sem rebuilt args state =
        evaluate sem (.compose outer inner) args state := by
  obtain ⟨rebuilt, result, preserved⟩ :=
    regroup_tree depth capacity outer inner left right outerValid innerValid
  exact ⟨rebuilt, result, fun args state =>
    same_stages_same_evaluation sem rebuilt (.compose outer inner) preserved args state⟩

/-- The actual source branches retain a composition at the rewritten root.
`none` rejects the empty-phrase and whole-span cases excluded by the matcher. -/
def sourceRebuild (before matched after : Option (Tree α)) : Option (Tree α) :=
  match before, matched, after with
  | some b, some m, some a => some (.compose b (.compose m a))
  | some b, some m, none => some (.compose b m)
  | none, some m, some a => some (.compose m a)
  | _, _, _ => none

theorem sourceRebuild_join (before matched after : Option (Tree α))
    (phrasePresent : matched ≠ none) (partialSpan : before ≠ none ∨ after ≠ none) :
    sourceRebuild before matched after = join before (join matched after) := by
  cases before <;> cases matched <;> cases after <;>
    simp_all [sourceRebuild, join]

/-- Exact source reconstruction is safe once the matcher's shape guards hold. -/
theorem source_regroup_correct (sem : Semantics α ε σ ν) (depth capacity : Nat)
    (outer inner : Tree α) (left right : Nat)
    (outerValid : ValidSelection depth capacity .outer outer left)
    (innerValid : ValidSelection depth capacity .inner inner right)
    (phrasePresent : phrase ((window depth capacity .outer outer).take left)
      ((window depth capacity .inner inner).take right) ≠ none)
    (partialSpan : (outside .outer outer left).1 ≠ none ∨
      (outside .inner inner right).1 ≠ none) :
    ∃ rebuilt,
      sourceRebuild (outside .outer outer left).1
        (phrase ((window depth capacity .outer outer).take left)
          ((window depth capacity .inner inner).take right))
        (outside .inner inner right).1 = some rebuilt ∧
      ∀ args state, evaluate sem rebuilt args state =
        evaluate sem (.compose outer inner) args state := by
  obtain ⟨rebuilt, result, correct⟩ :=
    regroup_correct sem depth capacity outer inner left right outerValid innerValid
  refine ⟨rebuilt, ?_, correct⟩
  rw [sourceRebuild_join _ _ _ phrasePresent partialSpan]
  exact result

/- Checked witnesses: both sides can retain context; depth-opaque nodes remain
untouched and cannot themselves be selected as flattened recipe stages. -/
example :
    regroup 4 4
      (.compose (.stage 0) (.compose (.stage 1) (.stage 2)))
      (.compose (.compose (.stage 3) (.stage 4)) (.stage 5)) 1 2 =
    some (.compose (.compose (.stage 0) (.stage 1))
      (.compose (.compose (.stage 2) (.compose (.stage 3) (.stage 4))) (.stage 5))) := rfl

example : ValidSelection 1 4 .outer
    (.compose (.compose (.stage 0) (.stage 1)) (.stage 2)) 1 := by
  simp [ValidSelection, window, frontier, Atomic]

example : ¬ ValidSelection 1 4 .outer
    (.compose (.compose (.stage 0) (.stage 1)) (.stage 2)) 2 := by
  simp [ValidSelection, window, frontier, Atomic]

private inductive Call where
  | monad (stage : Nat)
  | dyad (stage : Nat)
  deriving DecidableEq

private def traced : Semantics Nat Nat (List Call) Nat where
  monad a y calls :=
    if a = 2 then (.error 2, calls ++ [.monad a])
    else (.ok (a + y), calls ++ [.monad a])
  dyad a x y calls := (.ok (a + x + y), calls ++ [.dyad a])

/-- A dyadic rightmost call, then a monadic failure, then no outer call. -/
example : evaluate traced (.compose (.stage 1) (.compose (.stage 2) (.stage 3)))
    (.dyad 5 6) [] = (.error 2, [.dyad 3, .monad 2]) := rfl

#print axioms evaluate_stages
#print axioms success_is_monadic
#print axioms rightmost_receives_input
#print axioms inner_error_stops_outer
#print axioms outside_spec
#print axioms untouched_far_when_near_remains
#print axioms frontier_expands
#print axioms selected_prefix
#print axioms regroup_stages
#print axioms regroup_correct
#print axioms source_regroup_correct

end Composition
