import Init

/-!
Offset-sequence model of the contiguous-axis coalescing in `_broadcast_arrays`
in `src/mojj/numpy_arrays.mojo`.

Axes here are outermost first. The Mojo builder scans right to left and stores
them in the opposite order; its last stored axis is the first built axis here.
`trace` enumerates the complete row-major list of (left, right) input offsets,
including order and duplicates. Strides and offsets are mathematical naturals;
zero strides are permitted without any special assumptions.

The local merge theorem needs exactly the two stride equalities tested by Mojo.
The greedy theorem also proves repeated coalescing and dropping singleton axes.
It assumes positive input extents, corresponding to the early empty-output
return before Mojo builds any axes. No broadcast-shape, bounds, machine-overflow,
carry-loop, specialized inner-loop, scalar-fast-path, or Mojo-refinement claim is
made here. In particular, natural-number arithmetic does not model Int overflow.
-/
namespace BroadcastRuns

abbrev Offset := Nat × Nat

structure Axis where
  extent : Nat
  left : Nat
  right : Nat
  deriving DecidableEq, Repr

-- Emit one block at each successive pair of source offsets.
def runs (count left right leftStep rightStep : Nat)
    (emit : Nat → Nat → List Offset) : List Offset :=
  match count with
  | 0 => []
  | count + 1 =>
      emit left right ++
        runs count (left + leftStep) (right + rightStep) leftStep rightStep emit

-- The last logical axis varies fastest; a rank-zero traversal visits its base.
def trace : List Axis → Nat → Nat → List Offset
  | [], left, right => [(left, right)]
  | axis :: rest, left, right =>
      runs axis.extent left right axis.left axis.right (trace rest)

def Mergeable (outer inner : Axis) : Prop :=
  outer.left = inner.left * inner.extent ∧
    outer.right = inner.right * inner.extent

instance (outer inner : Axis) : Decidable (Mergeable outer inner) :=
  inferInstanceAs (Decidable (_ ∧ _))

-- Retain the inner strides and multiply its extent by the new outer extent.
def merged (outer inner : Axis) : Axis :=
  ⟨outer.extent * inner.extent, inner.left, inner.right⟩

theorem runs_append (first second left right leftStep rightStep : Nat)
    (emit : Nat → Nat → List Offset) :
    runs (first + second) left right leftStep rightStep emit =
      runs first left right leftStep rightStep emit ++
        runs second (left + leftStep * first) (right + rightStep * first)
          leftStep rightStep emit := by
  induction first generalizing left right with
  | zero => simp [runs]
  | succ first ih =>
      simp only [Nat.succ_add, runs]
      rw [ih]
      simp [Nat.mul_succ, Nat.add_assoc, Nat.add_comm, Nat.add_left_comm,
        List.append_assoc]

theorem runs_congr (count left right leftStep rightStep : Nat)
    (first second : Nat → Nat → List Offset)
    (agree : ∀ l r, first l r = second l r) :
    runs count left right leftStep rightStep first =
      runs count left right leftStep rightStep second := by
  induction count generalizing left right with
  | zero => rfl
  | succ count ih => simp only [runs, agree, ih]

-- Replace outer blocks of width `width` by one uninterrupted inner traversal.
-- There is no positivity condition on either stride, width, or block count.
theorem runs_coalesce (blocks width left right leftStep rightStep : Nat)
    (emit : Nat → Nat → List Offset) :
    runs blocks left right (leftStep * width) (rightStep * width)
        (fun l r => runs width l r leftStep rightStep emit) =
      runs (blocks * width) left right leftStep rightStep emit := by
  induction blocks generalizing left right with
  | zero => simp [runs]
  | succ blocks ih =>
      calc
        _ = runs width left right leftStep rightStep emit ++
              runs (blocks * width) (left + leftStep * width)
                (right + rightStep * width) leftStep rightStep emit := by
              rw [runs, ih]
        _ = runs (width + blocks * width) left right leftStep rightStep emit :=
              (runs_append width (blocks * width) left right leftStep rightStep emit).symm
        _ = _ := by rw [Nat.succ_mul, Nat.add_comm (blocks * width) width]

theorem adjacent_merge_preserves_trace (outer inner : Axis) (rest : List Axis)
    (compatible : Mergeable outer inner) (left right : Nat) :
    trace (merged outer inner :: rest) left right =
      trace (outer :: inner :: rest) left right := by
  rcases compatible with ⟨leftCompatible, rightCompatible⟩
  simp only [trace, merged]
  rw [leftCompatible, rightCompatible]
  exact (runs_coalesce outer.extent inner.extent left right
    inner.left inner.right (trace rest)).symm

theorem singleton_preserves_trace (axis : Axis) (rest : List Axis)
    (singleton : axis.extent = 1) (left right : Nat) :
    trace (axis :: rest) left right = trace rest left right := by
  simp [trace, singleton, runs]

-- This is the source's `dims[k] > 1` guard, followed by the two stride tests.
-- On a positive extent, its skipped case is precisely a singleton axis.
def pushOuter (outer : Axis) (built : List Axis) : List Axis :=
  if 1 < outer.extent then
    match built with
    | [] => [outer]
    | inner :: rest =>
        if Mergeable outer inner then merged outer inner :: rest
        else outer :: inner :: rest
  else built

-- Recursing into the tail models scanning from the innermost axis outwards.
def greedy : List Axis → List Axis
  | [] => []
  | outer :: rest => pushOuter outer (greedy rest)

theorem pushOuter_preserves_trace (outer : Axis) (built : List Axis)
    (positive : 0 < outer.extent) (left right : Nat) :
    trace (pushOuter outer built) left right =
      trace (outer :: built) left right := by
  by_cases large : 1 < outer.extent
  ·
    cases built with
    | nil => simp [pushOuter, large]
    | cons inner rest =>
        by_cases compatible : Mergeable outer inner
        · simpa only [pushOuter, large, compatible, ite_true] using
            adjacent_merge_preserves_trace outer inner rest compatible left right
        · simp [pushOuter, large, compatible]
  ·
    have singleton : outer.extent = 1 := by omega
    simpa only [pushOuter, large, ite_false] using
      (singleton_preserves_trace outer built singleton left right).symm

theorem greedy_preserves_trace (axes : List Axis)
    (positive : ∀ axis ∈ axes, 0 < axis.extent) (left right : Nat) :
    trace (greedy axes) left right = trace axes left right := by
  induction axes generalizing left right with
  | nil => rfl
  | cons outer rest ih =>
    have outerPositive : 0 < outer.extent := positive outer (by simp)
    have restPositive : ∀ axis ∈ rest, 0 < axis.extent :=
      fun axis member => positive axis (List.mem_cons_of_mem outer member)
    rw [greedy, pushOuter_preserves_trace outer (greedy rest) outerPositive]
    exact runs_congr outer.extent left right outer.left outer.right
      (trace (greedy rest)) (trace rest) (fun l r => ih restPositive l r)

-- The actual source-offset origin, preserving the full sequence of input pairs.
theorem greedy_preserves_visits (axes : List Axis)
    (positive : ∀ axis ∈ axes, 0 < axis.extent) :
    trace (greedy axes) 0 0 = trace axes 0 0 :=
  greedy_preserves_trace axes positive 0 0

-- An explicit all-broadcast case: both tests pass even when both strides vanish.
theorem zero_stride_merge (outerExtent innerExtent : Nat) (rest : List Axis)
    (left right : Nat) :
    trace (⟨outerExtent * innerExtent, 0, 0⟩ :: rest) left right =
      trace (⟨outerExtent, 0, 0⟩ :: ⟨innerExtent, 0, 0⟩ :: rest) left right := by
  exact adjacent_merge_preserves_trace ⟨outerExtent, 0, 0⟩ ⟨innerExtent, 0, 0⟩
    rest (by simp [Mergeable]) left right

#print axioms adjacent_merge_preserves_trace
#print axioms singleton_preserves_trace
#print axioms greedy_preserves_trace
#print axioms greedy_preserves_visits
#print axioms zero_stride_merge

end BroadcastRuns
