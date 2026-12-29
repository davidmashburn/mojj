import FlipAll
import SliceRows
import Gather

/-!
Leading-item definitions on valid arrays. A signed one-item take
supplies a leading axis even for scalars and fills any missing item.
Gathering at scalar index zero checks that axis and selects one block,
including when the block holds no atoms. The model uses mathematical
indices. Machine limits, storage and native execution are outside it.
-/
namespace StructuralBodies
open FlipAll SliceRows

variable {α : Type}

inductive Edge where
  | first
  | last

def count : Edge → Int
  | .first => 1
  | .last => -1

@[simp] theorem count_magnitude (edge : Edge) : (count edge).natAbs = 1 := by
  cases edge <;> rfl

-- headD 1 and tail express _take_drop's singleton promotion of a scalar.
def sample (y : FlipAll.Array α) (fill : α) (c : Int) (row col : Nat) : α :=
  match shift (takeAxis (y.shape.headD 1) c) row with
  | none => fill
  | some sourceRow =>
      (y.data[sourceRow * y.shape.tail.prod + col]?).getD fill

def takeLeading (c : Int) (fill : α) (y : FlipAll.Array α) : FlipAll.Array α :=
  ⟨c.natAbs :: y.shape.tail,
    List.ofFn (fun i : Fin (c.natAbs * y.shape.tail.prod) =>
      sample y fill c (i.val / y.shape.tail.prod) (i.val % y.shape.tail.prod)),
    by simp⟩

theorem takeLeading_at (c : Int) (fill : α) (y : FlipAll.Array α) (i : Nat)
    (inside : i < c.natAbs * y.shape.tail.prod) :
    (takeLeading c fill y).data[i]? =
      some (sample y fill c (i / y.shape.tail.prod) (i % y.shape.tail.prod)) := by
  simp [takeLeading, inside]

theorem takeOne_length (edge : Edge) (fill : α) (y : FlipAll.Array α) :
    (takeLeading (count edge) fill y).data.length = y.shape.tail.prod := by
  simp [takeLeading]

def dropLeading (c : Int) (fill : α) (y : FlipAll.Array α) : FlipAll.Array α :=
  takeLeading (DropTake.retained c (y.shape.headD 1)) fill y

-- These wrappers mirror the separate monadic and dyadic dispatch bodies.
def nativeBehead (fill : α) (y : FlipAll.Array α) : FlipAll.Array α :=
  takeLeading (DropTake.retained 1 (y.shape.headD 1)) fill y

def nativeCurtail (fill : α) (y : FlipAll.Array α) : FlipAll.Array α :=
  takeLeading (DropTake.retained (-1) (y.shape.headD 1)) fill y

theorem behead_eq_drop (fill : α) (y : FlipAll.Array α) :
    nativeBehead fill y = dropLeading 1 fill y := rfl

theorem curtail_eq_drop (fill : α) (y : FlipAll.Array α) :
    nativeCurtail fill y = dropLeading (-1) fill y := rfl

theorem unit_drop_magnitude (edge : Edge) (width : Nat) :
    (DropTake.retained (count edge) width).natAbs = width - 1 := by
  cases edge <;> simp only [count, DropTake.retained] <;>
    repeat' first | split | omega

theorem behead_shape (fill : α) (y : FlipAll.Array α) :
    (nativeBehead fill y).shape = (y.shape.headD 1 - 1) :: y.shape.tail := by
  simpa [nativeBehead, takeLeading, count] using
    congrArg (fun n => n :: y.shape.tail) (unit_drop_magnitude .first (y.shape.headD 1))

theorem curtail_shape (fill : α) (y : FlipAll.Array α) :
    (nativeCurtail fill y).shape = (y.shape.headD 1 - 1) :: y.shape.tail := by
  simpa [nativeCurtail, takeLeading, count] using
    congrArg (fun n => n :: y.shape.tail) (unit_drop_magnitude .last (y.shape.headD 1))

-- The imported coordinate theorem ensures a retained drop row never fills.
theorem drop_sample (c : Int) (fill : α) (y : FlipAll.Array α) (row col : Nat)
    (inside : row < (takeAxis (y.shape.headD 1)
      (DropTake.retained c (y.shape.headD 1))).output) :
    sample y fill (DropTake.retained c (y.shape.headD 1)) row col =
      (y.data[(row + c.toNat) * y.shape.tail.prod + col]?).getD fill := by
  unfold sample
  rw [drop_inside (y.shape.headD 1) c row inside]

theorem leading_product (y : FlipAll.Array α) :
    y.data.length = y.shape.headD 1 * y.shape.tail.prod := by
  have valid := y.valid
  cases shape : y.shape <;> simpa [shape] using valid

theorem drop_source_inside (c : Int) (y : FlipAll.Array α) (row col : Nat)
    (inside : row < (takeAxis (y.shape.headD 1)
      (DropTake.retained c (y.shape.headD 1))).output)
    (column : col < y.shape.tail.prod) :
    (row + c.toNat) * y.shape.tail.prod + col < y.data.length := by
  have rowBound := shift_lt (drop_inside (y.shape.headD 1) c row inside)
  change row + c.toNat < y.shape.headD 1 at rowBound
  have productBound := Nat.mul_le_mul_right y.shape.tail.prod rowBound
  rw [Nat.succ_mul] at productBound
  rw [leading_product]
  omega

def ravel (y : FlipAll.Array α) : FlipAll.Array α :=
  ⟨[y.data.length], y.data, by simp⟩

-- _head_tail removes the leading singleton shape after its ±1 take.
def item (edge : Edge) (fill : α) (y : FlipAll.Array α) : FlipAll.Array α :=
  ⟨y.shape.tail, (takeLeading (count edge) fill y).data,
    takeOne_length edge fill y⟩

def nativeHeadTail (edge : Edge) (fill : α) (y : FlipAll.Array α) : FlipAll.Array α :=
  if y.shape = [] then y else item edge fill y

-- `_gather` normalizes every integral control before concatenating items.
-- Scalar controls have shape [], so their one selected item loses its
-- leading axis. An empty item still requires a valid control.
def gatherLeading (indices : FlipAll.Array Int) (y : FlipAll.Array α) :
    Option (FlipAll.Array α) :=
  match success : Gather.gather y.data (y.shape.headD 1) y.shape.tail.prod indices.data with
  | none => none
  | some data => some ⟨indices.shape ++ y.shape.tail, data, by
      rw [Gather.result_length (leading_product y) indices.data success,
        indices.valid, List.prod_append]⟩

-- This block operation is the total specialization of actual gather at
-- scalar zero, with a proof that zero is a legal leading-item position.
def gatherZero (y : FlipAll.Array α) (positive : 0 < y.shape.headD 1) :
    FlipAll.Array α :=
  ⟨y.shape.tail, Gather.block y.data y.shape.tail.prod 0,
    Gather.block_length (leading_product y) positive⟩

theorem gatherLeading_zero (y : FlipAll.Array α) (positive : 0 < y.shape.headD 1) :
    gatherLeading (scalar 0) y = some (gatherZero y positive) := by
  have normal : NormalizeIndex.normalize (y.shape.headD 1) 0 = some 0 := by
    simpa [NormalizeIndex.normalize] using Nat.ne_of_gt positive
  have gathered : Gather.gather y.data (y.shape.headD 1) y.shape.tail.prod (scalar 0).data =
      some (Gather.block y.data y.shape.tail.prod 0) := by
    change Gather.gather y.data (y.shape.headD 1) y.shape.tail.prod [0] = _
    rw [Gather.gather_cons, normal]
    simp [Gather.gather]
  unfold gatherLeading
  split
  · rename_i failure
    rw [gathered] at failure
    contradiction
  · rename_i data success
    apply congrArg some
    apply FlipAll.Array.ext
    · rfl
    · exact Option.some.inj (success.symm.trans gathered)

-- (0 bind gather) of (±1 bind take).
-- Take always supplies leading extent one, so index zero is valid.
def derivedHeadTail (edge : Edge) (fill : α) (y : FlipAll.Array α) : FlipAll.Array α :=
  gatherZero (takeLeading (count edge) fill y) (by simp [takeLeading])

theorem derivedHeadTail_runs_gather (edge : Edge) (fill : α) (y : FlipAll.Array α) :
    gatherLeading (scalar 0) (takeLeading (count edge) fill y) =
      some (derivedHeadTail edge fill y) :=
  gatherLeading_zero _ _

theorem derivedHeadTail_eq_item (edge : Edge) (fill : α) (y : FlipAll.Array α) :
    derivedHeadTail edge fill y = item edge fill y := by
  apply FlipAll.Array.ext
  · rfl
  · change ((takeLeading (count edge) fill y).data.drop (0 * y.shape.tail.prod)).take
      y.shape.tail.prod = (takeLeading (count edge) fill y).data
    simp only [Nat.zero_mul, List.drop_zero]
    simpa only [takeOne_length] using (List.take_length (l := (takeLeading (count edge) fill y).data))

theorem item_scalar (edge : Edge) (fill a : α) :
    item edge fill (scalar a) = scalar a := by
  apply FlipAll.Array.ext
  · rfl
  · cases edge <;>
      simp [item, takeLeading, sample, scalar, count, takeAxis, shift, List.ofFn_succ]

theorem scalar_of_shape_nil (y : FlipAll.Array α) (shape : y.shape = []) :
    ∃ a, y = scalar a := by
  have length : y.data.length = 1 := by simpa [shape] using y.valid
  obtain ⟨a, data⟩ := List.length_eq_one_iff.mp length
  exact ⟨a, FlipAll.Array.ext shape data⟩

theorem headTail_eq_body (edge : Edge) (fill : α) (y : FlipAll.Array α) :
    nativeHeadTail edge fill y = derivedHeadTail edge fill y := by
  rw [derivedHeadTail_eq_item]
  unfold nativeHeadTail
  split
  · rename_i empty
    obtain ⟨a, rfl⟩ := scalar_of_shape_nil y empty
    exact (item_scalar edge fill a).symm
  · rfl

-- Full Option-valued execution statement for the actual gather model.
-- No source-rank, nonempty-data or positive-item-width assumption is needed.
theorem headTail_gather_body (edge : Edge) (fill : α) (y : FlipAll.Array α) :
    gatherLeading (scalar 0) (takeLeading (count edge) fill y) =
      some (nativeHeadTail edge fill y) := by
  rw [derivedHeadTail_runs_gather, ← headTail_eq_body]

theorem headTail_shape (edge : Edge) (fill : α) (y : FlipAll.Array α) :
    (nativeHeadTail edge fill y).shape = y.shape.tail := by
  rw [headTail_eq_body, derivedHeadTail_eq_item]
  rfl

theorem zero_item_atoms (edge : Edge) (fill : α) (y : FlipAll.Array α)
    (empty : y.shape.tail.prod = 0) :
    (derivedHeadTail edge fill y).data = [] := by
  apply List.length_eq_zero_iff.mp
  rw [derivedHeadTail_eq_item]
  simpa only [item, empty] using takeOne_length edge fill y

theorem empty_axis_shift (c : Int) (row : Nat) :
    shift (takeAxis 0 c) row = none := by
  simp only [shift, takeAxis]
  split <;> simp_all <;> omega

-- An empty leading axis with a nonempty item shape produces fill items.
-- Trailing zero axes produce no atoms.
theorem empty_headTail_fill (edge : Edge) (fill : α) (y : FlipAll.Array α)
    (empty : y.shape.headD 1 = 0) :
    (nativeHeadTail edge fill y).data = List.replicate y.shape.tail.prod fill := by
  rw [headTail_eq_body, derivedHeadTail_eq_item]
  simp only [item, takeLeading]
  simp only [sample, empty, empty_axis_shift]
  apply List.ext_getElem (by simp)
  intro i hi hj
  simp

def nativeTally (y : FlipAll.Array α) : Nat := y.shape.headD 1

-- Append a scalar one to the rank-one shape vector, then take its head.
def derivedTally (y : FlipAll.Array α) : Nat := (y.shape ++ [1]).headD 0

theorem tally_eq_body (y : FlipAll.Array α) : nativeTally y = derivedTally y := by
  cases h : y.shape <;> simp [nativeTally, derivedTally, h]

def nativeLaminate (y : FlipAll.Array α) : FlipAll.Array α :=
  ⟨1 :: y.shape, y.data, by simpa using y.valid⟩

-- ((1 bind append) of shape) reshape ravel.
def derivedLaminate (y : FlipAll.Array α) : FlipAll.Array α :=
  let flat := ravel y
  reshapeExact (([1] ++ y.shape) ++ flat.shape.tail) flat.data
    (by simpa [flat, ravel] using y.valid)

theorem laminate_eq_body (y : FlipAll.Array α) : nativeLaminate y = derivedLaminate y := by
  apply FlipAll.Array.ext
  · simp [nativeLaminate, derivedLaminate, reshapeExact, ravel]
  · simp only [nativeLaminate, derivedLaminate, reshapeExact_data, ravel]

-- Explicit nonvacuous boundary witnesses.
example (a fill : α) : nativeHeadTail .last fill (scalar a) = scalar a := by
  simp [nativeHeadTail, scalar]

example (edge : Edge) (a fill : α) :
    gatherLeading (scalar 0) (takeLeading (count edge) fill (scalar a)) =
      some (scalar a) := by
  rw [headTail_gather_body]
  simp [nativeHeadTail, scalar]

example : derivedHeadTail .first 0 (⟨[3], [1, 2, 3], rfl⟩ : FlipAll.Array Nat) =
    scalar 1 := by
  apply FlipAll.Array.ext <;> rfl

example : derivedHeadTail .last 0 (⟨[3], [1, 2, 3], rfl⟩ : FlipAll.Array Nat) =
    scalar 3 := by
  apply FlipAll.Array.ext <;> rfl

example (fill : α) :
    derivedHeadTail .first fill (⟨[0], [], rfl⟩ : FlipAll.Array α) = scalar fill := by
  apply FlipAll.Array.ext <;> rfl

example (fill : α) :
    derivedHeadTail .last fill (⟨[0, 2], [], rfl⟩ : FlipAll.Array α) =
      ⟨[2], [fill, fill], rfl⟩ := by
  rw [← headTail_eq_body]
  apply FlipAll.Array.ext
  · rfl
  · simpa using empty_headTail_fill .last fill (⟨[0, 2], [], rfl⟩ : FlipAll.Array α) rfl

example (fill : α) :
    derivedHeadTail .first fill (⟨[2, 0], [], rfl⟩ : FlipAll.Array α) =
      ⟨[0], [], rfl⟩ := by
  apply FlipAll.Array.ext <;> rfl

example (fill : α) :
    derivedHeadTail .last fill (⟨[0, 0], [], rfl⟩ : FlipAll.Array α) =
      ⟨[0], [], rfl⟩ := by
  apply FlipAll.Array.ext <;> rfl

example : nativeTally (⟨[0, 2], [], rfl⟩ : FlipAll.Array α) = 0 := rfl

example (a : α) : nativeTally (scalar a) = 1 := rfl

end StructuralBodies

#print axioms StructuralBodies.behead_eq_drop
#print axioms StructuralBodies.curtail_eq_drop
#print axioms StructuralBodies.count_magnitude
#print axioms StructuralBodies.takeLeading_at
#print axioms StructuralBodies.takeOne_length
#print axioms StructuralBodies.unit_drop_magnitude
#print axioms StructuralBodies.behead_shape
#print axioms StructuralBodies.curtail_shape
#print axioms StructuralBodies.drop_sample
#print axioms StructuralBodies.leading_product
#print axioms StructuralBodies.drop_source_inside
#print axioms StructuralBodies.gatherLeading_zero
#print axioms StructuralBodies.derivedHeadTail_runs_gather
#print axioms StructuralBodies.derivedHeadTail_eq_item
#print axioms StructuralBodies.item_scalar
#print axioms StructuralBodies.scalar_of_shape_nil
#print axioms StructuralBodies.headTail_eq_body
#print axioms StructuralBodies.headTail_gather_body
#print axioms StructuralBodies.headTail_shape
#print axioms StructuralBodies.zero_item_atoms
#print axioms StructuralBodies.empty_axis_shift
#print axioms StructuralBodies.empty_headTail_fill
#print axioms StructuralBodies.tally_eq_body
#print axioms StructuralBodies.laminate_eq_body
