import Init

/-! Model of materialize/map followed by right insert versus a fused reverse
scan. `roundedMap` includes the materialization rounding step. The carrier may
be an exact floating-point bit pattern; no arithmetic laws are assumed.
-/
namespace MappedFoldTrial

-- Reference: right-associated reduction seeded by the last item, not `empty`.
def reduceNonempty (op : β → β → β) (first : β) : List β → β
  | [] => first
  | next :: rest => op first (reduceNonempty op next rest)

def reduce1Right (empty : β) (op : β → β → β) : List β → β
  | [] => empty
  | first :: rest => reduceNonempty op first rest

def materializeThenReduce (roundedMap : α → β) (op : β → β → β)
    (empty : β) (xs : List α) : β :=
  reduce1Right empty op (xs.map roundedMap)

-- Implementation model: visit source atoms from last to first. `none` is the
-- not-started state; the first visited atom is copied without applying `op`.
def pushMapped (roundedMap : α → β) (op : β → β → β)
    (state : Option β) (x : α) : Option β :=
  some (match state with
    | none => roundedMap x
    | some total => op (roundedMap x) total)

def reverseAccumulator (roundedMap : α → β) (op : β → β → β)
    (empty : β) (xs : List α) : β :=
  (xs.reverse.foldl (pushMapped roundedMap op) none).getD empty

-- Proof bridge: the right fold's optional result before empty handling.
def rightState (op : β → β → β) : List β → Option β
  | [] => none
  | first :: rest => some (match rightState op rest with
      | none => first
      | some total => op first total)

theorem rightState_nonempty (op : β → β → β) (first : β) (rest : List β) :
    rightState op (first :: rest) = some (reduceNonempty op first rest) := by
  induction rest generalizing first with
  | nil => rfl
  | cons next rest ih =>
    change some (match rightState op (next :: rest) with
      | none => first
      | some total => op first total) =
      some (op first (reduceNonempty op next rest))
    rw [ih]

theorem rightState_result (empty : β) (op : β → β → β) (xs : List β) :
    (rightState op xs).getD empty = reduce1Right empty op xs := by
  cases xs with
  | nil => rfl
  | cons first rest => rw [rightState_nonempty]; rfl

theorem reverse_scan_state (roundedMap : α → β) (op : β → β → β)
    (xs : List α) :
    xs.reverse.foldl (pushMapped roundedMap op) none =
      rightState op (xs.map roundedMap) := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    simp only [List.reverse_cons, List.foldl_append, List.foldl_cons,
      List.foldl_nil, List.map_cons]
    rw [ih]
    rfl

theorem materialize_eq_reverse_scan (roundedMap : α → β) (op : β → β → β)
    (empty : β) (xs : List α) :
    materializeThenReduce roundedMap op empty xs =
      reverseAccumulator roundedMap op empty xs := by
  unfold materializeThenReduce reverseAccumulator
  rw [reverse_scan_state, rightState_result]

theorem empty_result (roundedMap : α → β) (op : β → β → β) (empty : β) :
    reverseAccumulator roundedMap op empty [] = empty := by
  rfl

theorem singleton_result (roundedMap : α → β) (op : β → β → β)
    (empty : β) (x : α) :
    reverseAccumulator roundedMap op empty [x] = roundedMap x := by
  rfl

-- No identity property of `empty` is needed; it is never an operand on a
-- nonempty input. In particular no spurious final `+ 0` is introduced.
theorem nonempty_ignores_empty (roundedMap : α → β) (op : β → β → β)
    (empty other : β) (x : α) (xs : List α) :
    reverseAccumulator roundedMap op empty (x :: xs) =
      reverseAccumulator roundedMap op other (x :: xs) := by
  rw [← materialize_eq_reverse_scan, ← materialize_eq_reverse_scan]
  rfl

def materializeThenFinish (roundedMap : α → β) (op : β → β → β)
    (empty : β) (finish : Nat → β → γ) (xs : List α) : γ :=
  let mapped := xs.map roundedMap
  finish mapped.length (reduce1Right empty op mapped)

def scanThenFinish (roundedMap : α → β) (op : β → β → β)
    (empty : β) (finish : Nat → β → γ) (xs : List α) : γ :=
  finish xs.length (reverseAccumulator roundedMap op empty xs)

-- `finish count total` may implement mean, including its empty-input result.
-- No algebraic law or special handling of count = 0 is required here.
theorem finalized_materialize_eq_reverse_scan (roundedMap : α → β)
    (op : β → β → β) (empty : β) (finish : Nat → β → γ) (xs : List α) :
    materializeThenFinish roundedMap op empty finish xs =
      scanThenFinish roundedMap op empty finish xs := by
  change finish (xs.map roundedMap).length
    (materializeThenReduce roundedMap op empty xs) =
    finish xs.length (reverseAccumulator roundedMap op empty xs)
  rw [List.length_map, materialize_eq_reverse_scan]

/-! `COMPOSE` trees preserve every primitive map/rounding boundary. A stage
may change its carrier; e.g. values, exact Float64 bits or paired inputs.
Only whole-result composition is flattened, with the inner stage first.
-/
universe u

structure RoundedStage (α β : Type u) where
  run : α → β
  round : β → β

def RoundedStage.apply (stage : RoundedStage α β) (x : α) : β :=
  stage.round (stage.run x)

-- A heterogeneous execution-order list. Its endpoints enforce adjacent types.
inductive StageSeq : Type u → Type u → Type (u + 1) where
  | nil : StageSeq α α
  | cons : RoundedStage α β → StageSeq β γ → StageSeq α γ

def StageSeq.append : StageSeq α β → StageSeq β γ → StageSeq α γ
  | .nil, rest => rest
  | .cons stage rest, tail => .cons stage (rest.append tail)

def StageSeq.apply : StageSeq α β → α → β
  | .nil, x => x
  | .cons stage rest, x => rest.apply (stage.apply x)

theorem StageSeq.append_apply (first : StageSeq α β) (second : StageSeq β γ)
    (x : α) :
    (first.append second).apply x = second.apply (first.apply x) := by
  induction first with
  | nil => rfl
  | cons stage rest ih => exact ih second (stage.apply x)

-- Written outer @: inner trees; either child may itself be a COMPOSE tree.
inductive MapTree : Type u → Type u → Type (u + 1) where
  | leaf : RoundedStage α β → MapTree α β
  | compose : MapTree β γ → MapTree α β → MapTree α γ

def MapTree.stages : MapTree α β → StageSeq α β
  | .leaf stage => .cons stage .nil
  | .compose outer inner => inner.stages.append outer.stages

-- Reference evaluator: materialize the whole list after EACH rounded leaf.
def MapTree.materialize : MapTree α β → List α → List β
  | .leaf stage, xs => xs.map stage.apply
  | .compose outer inner, xs => outer.materialize (inner.materialize xs)

-- This associativity concerns pure whole-result composition only. It does
-- not reassociate the stage arithmetic, rounding, or the binary reduction.
theorem MapTree.materialize_compose_assoc (outer : MapTree γ δ)
    (middle : MapTree β γ) (inner : MapTree α β) (xs : List α) :
    (MapTree.compose (MapTree.compose outer middle) inner).materialize xs =
      (MapTree.compose outer (MapTree.compose middle inner)).materialize xs := by
  rfl

-- Compositional bridge: arbitrary written association gives the same ordered
-- per-item sequence. No laws about a stage or its rounding function are used.
theorem MapTree.materialize_eq_stages_map (tree : MapTree α β) (xs : List α) :
    tree.materialize xs = xs.map tree.stages.apply := by
  induction tree with
  | leaf stage => rfl
  | compose outer inner outer_ih inner_ih =>
    simp only [MapTree.materialize, MapTree.stages, outer_ih, inner_ih,
      List.map_map]
    apply List.map_congr_left
    intro x _
    exact (StageSeq.append_apply _ _ x).symm

-- Reference for a whole written tree, then a seeded right insert and finalizer.
def materializedTreeThenFinish (tree : MapTree α β) (op : β → β → β)
    (empty : β) (finish : Nat → β → γ) (xs : List α) : γ :=
  let mapped := tree.materialize xs
  finish mapped.length (reduce1Right empty op mapped)

-- The codomain γ is unrestricted: the finalizer may change dtype or shape,
-- include the mean's division, and apply all remaining pure outer verbs.
theorem materialized_tree_eq_fused_scan (tree : MapTree α β)
    (op : β → β → β) (empty : β) (finish : Nat → β → γ) (xs : List α) :
    materializedTreeThenFinish tree op empty finish xs =
      scanThenFinish tree.stages.apply op empty finish xs := by
  unfold materializedTreeThenFinish
  rw [MapTree.materialize_eq_stages_map]
  exact finalized_materialize_eq_reverse_scan tree.stages.apply op empty finish xs

-- A type-changing three-stage example. Rounding is deliberately not an
-- identity, so dropping or moving a leaf's rounding changes the answer.
private def toPair : RoundedStage Nat (Nat × Nat) :=
  ⟨fun x => (x, x * x), fun p => (p.1 + 10, p.2)⟩
private def pairDifference : RoundedStage (Nat × Nat) Nat :=
  ⟨fun p => p.1 - p.2, fun x => x + 1⟩
private def finalDouble : RoundedStage Nat Nat :=
  ⟨fun x => 2 * x, fun x => x + 1⟩

example :
    materializedTreeThenFinish
      (.compose (.compose (.leaf finalDouble) (.leaf pairDifference)) (.leaf toPair))
      (· - ·) 999 (fun n total => (n, total)) [2, 3, 4] = (3, 11) := by
  decide

example :
    scanThenFinish
      (MapTree.compose (.leaf finalDouble)
        (.compose (.leaf pairDifference) (.leaf toPair))).stages.apply
      (· - ·) 999 (fun n total => (n, total)) [2, 3, 4] = (3, 11) := by
  decide

-- Separate law for the reflex-product fallback in strings.mojo. Unlike the
-- fold theorem, this permits a fast path that differs on flagged NaN bits.
def replayOnNaN (isNaN : β → Bool) (fast reference : β) : β :=
  if isNaN fast then reference else fast

theorem replay_flagged (isNaN : β → Bool) (fast reference : β)
    (flagged : isNaN fast = true) :
    replayOnNaN isNaN fast reference = reference := by
  simp [replayOnNaN, flagged]

-- A sufficient guard must flag EVERY possible differing result. Proving that
-- the actual Float64 fast path agrees on unflagged results remains separate.
theorem replay_eq_reference (isNaN : β → Bool) (fast reference : β)
    (unflagged_agreement : isNaN fast = false → fast = reference) :
    replayOnNaN isNaN fast reference = reference := by
  cases flag : isNaN fast with
  | false => simpa [replayOnNaN, flag] using unflagged_agreement flag
  | true => simp [replayOnNaN, flag]

-- Small noncommutative/nonassociative and nonidentity sanity examples.
example : reverseAccumulator (fun n : Nat => n) (· - ·) 999 [10, 3, 1] = 8 := by
  decide

example : reverseAccumulator (fun n : Nat => n) (fun a b => a + b + 1) 0 [7] = 7 := by
  rfl

end MappedFoldTrial

#print axioms MappedFoldTrial.rightState_nonempty
#print axioms MappedFoldTrial.rightState_result
#print axioms MappedFoldTrial.reverse_scan_state
#print axioms MappedFoldTrial.materialize_eq_reverse_scan
#print axioms MappedFoldTrial.empty_result
#print axioms MappedFoldTrial.singleton_result
#print axioms MappedFoldTrial.nonempty_ignores_empty
#print axioms MappedFoldTrial.finalized_materialize_eq_reverse_scan
#print axioms MappedFoldTrial.replay_flagged
#print axioms MappedFoldTrial.replay_eq_reference

#print axioms MappedFoldTrial.StageSeq.append_apply
#print axioms MappedFoldTrial.MapTree.materialize_compose_assoc
#print axioms MappedFoldTrial.MapTree.materialize_eq_stages_map
#print axioms MappedFoldTrial.materialized_tree_eq_fused_scan
