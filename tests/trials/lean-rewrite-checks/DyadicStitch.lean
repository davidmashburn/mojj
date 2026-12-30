import JoinShape

/-!
Dyadic stitch as `append rank _1`, on agreeing leading frames.

The rank construction materializes each finite cell, appends corresponding
cells using the padded takes in JoinShape, then concatenates the results.
The native loop in arrays.mojo appends two regions for each item.

A scalar repeats at source offset zero across the whole frame. A vector
supplies a different scalar at each item. Inside a pair of cells, append
can extend either scalar to match the other item's shape.

The proof uses natural-number shapes, exact source and fill values,
and a common atom type. Bounds on source indices justify finite cell
copies. The model assumes successful shape construction. It leaves
dtype promotion, diagnostics, allocation, overflow and the translation
to Mojo outside the proof.
-/
namespace DyadicStitch

variable {α : Type}
open JoinRegion JoinShape

/-- Successful native decoding always stays inside the aligned input. -/
theorem region_index_bound (ds : List Dim) (flat index : Nat)
    (h : sourceIndex ds flat 1 0 = some index) :
    index < (ds.map Dim.input).prod := by
  rw [sourceIndex_eq, SliceRows.loop_eq] at h
  have hp : SliceRows.position ((ds.map request).map SliceOffsets.axis) flat =
      some index := by simpa using h
  have bound := SliceRows.position_lt _ hp
  simpa [List.map_map, Function.comp_def, request, SliceOffsets.axis,
    SliceRows.takeAxis] using bound

/-- The region depends only on source atoms inside its aligned layout. -/
theorem region_congr (source target : Nat → α) (fill : α) (scalar : Bool)
    (ds : List Dim) (rows total : Nat)
    (atom : scalar = true → source 0 = target 0)
    (inside : scalar = false → ∀ j, j < (ds.map Dim.input).prod * rows →
      source j = target j) :
    JoinRegion.native source fill scalar ds rows total =
      JoinRegion.native target fill scalar ds rows total := by
  unfold JoinRegion.native
  apply List.map_congr_left
  intro flat _
  cases hs : scalar with
  | true => simp only [↓reduceIte]; rw [atom hs]
  | false =>
    simp only [Bool.false_eq_true, ↓reduceIte]
    cases h : sourceIndex (ds ++ [Dim.mk rows total]) flat 1 0 with
    | none => rfl
    | some j =>
      simp only [Option.map_some, Option.getD_some]
      apply inside hs j
      simpa using region_index_bound (ds ++ [Dim.mk rows total]) flat j h

private theorem map_inputs_zip (xs ys : List Nat) (h : xs.length = ys.length) :
    (xs.zipWith Dim.mk ys).map Dim.input = xs := by
  induction xs generalizing ys with
  | nil => simp
  | cons x xs ih =>
    cases ys with
    | nil => simp at h
    | cons y ys => simp [ih _ (by simpa using h)]

theorem dims_input_size (xs ys out : List Nat)
    (h : out.length = (layout xs ys).tail.length) :
    ((dims xs ys out).map Dim.input).prod * rows xs ys = (layout xs ys).prod := by
  rw [dims, List.map_reverse, List.prod_reverse, map_inputs_zip _ _ h.symm]
  unfold rows
  cases layout xs ys <;> simp [Nat.mul_comm]

/-- Finite extraction suffices: padding never reads outside a source cell. -/
theorem side_congr (xs ys : List Nat) (source target : Nat → α) (fill : α)
    (total : Nat) (out : List Nat)
    (shape : out.length = (layout xs ys).tail.length)
    (inside : ∀ j, j < xs.prod → source j = target j) :
    JoinRegion.native source fill xs.isEmpty (dims xs ys out) (rows xs ys) total =
      JoinRegion.native target fill xs.isEmpty (dims xs ys out) (rows xs ys) total := by
  apply region_congr
  · intro hs
    have empty : xs = [] := by cases xs <;> simp_all
    apply inside 0
    simp [empty]
  · intro hs j hj
    apply inside j
    have nonempty : xs ≠ [] := by
      intro empty
      simp [empty] at hs
    rw [dims_input_size xs ys out shape, layout_prod xs ys nonempty] at hj
    exact hj

/-- Extensionality on just the finite input cells, for the complete append. -/
theorem appended_congr (xs ys : List Nat) (x x' y y' : Nat → α) (fill : α)
    (hx : ∀ j, j < xs.prod → x j = x' j)
    (hy : ∀ j, j < ys.prod → y j = y' j) :
    appended xs ys x y fill = appended xs ys x' y' fill := by
  have right : (item xs ys).length = (layout ys xs).tail.length := by
    rw [item_length, List.length_tail, List.length_tail, layout_rank, layout_rank]
    omega
  unfold appended
  dsimp only
  rw [side_congr xs ys x x' fill _ _ (item_length xs ys) hx,
    side_congr ys xs y y' fill _ _ right hy]

/-- Whole-noun atom versus an array whose cells may themselves be atoms. -/
inductive Operand where
  | atom
  | framed (cellShape : List Nat)
  deriving DecidableEq

def cellShape : Operand → List Nat
  | .atom => []
  | .framed shape => shape

def cellStart : Operand → Nat → Nat
  | .atom, _ => 0
  | .framed shape, frame => frame * shape.prod

def storageSize : Operand → Nat → Nat
  | .atom, _ => 1
  | .framed shape, count => count * shape.prod

theorem cell_address_bound (operand : Operand) (count frame j : Nat)
    (hf : frame < count) (hj : j < (cellShape operand).prod) :
    cellStart operand frame + j < storageSize operand count := by
  cases operand with
  | atom => simpa [cellStart, cellShape, storageSize] using hj
  | framed shape =>
    have bound := Nat.mul_le_mul_right shape.prod hf
    change (frame + 1) * shape.prod ≤ _ at bound
    simp only [Nat.add_mul, Nat.one_mul] at bound
    simp only [cellStart, cellShape, storageSize] at *
    omega

def view (operand : Operand) (source : Nat → α) (frame : Nat) : Nat → α :=
  fun j => source (cellStart operand frame + j)

/-- `_cell` copies precisely the atoms of the trailing cell. -/
def extracted (operand : Operand) (source : Nat → α) (frame : Nat) : List α :=
  List.ofFn (fun j : Fin (cellShape operand).prod => view operand source frame j.val)

def readCell (operand : Operand) (source : Nat → α) (fill : α) (frame j : Nat) : α :=
  ((extracted operand source frame)[j]?).getD fill

theorem readCell_agrees (operand : Operand) (source : Nat → α) (fill : α)
    (frame j : Nat) (inside : j < (cellShape operand).prod) :
    readCell operand source fill frame j = view operand source frame j := by
  simp [readCell, extracted, inside]

def rowShape (left right : Operand) : List Nat :=
  JoinShape.shape (cellShape left) (cellShape right)

def width (left right : Operand) : Nat := (rowShape left right).prod

/-- Direct left-region then right-region execution, at original buffer offsets. -/
def nativeRow (left right : Operand) (x y : Nat → α) (fill : α) (frame : Nat) :=
  appended (cellShape left) (cellShape right)
    (view left x frame) (view right y frame) fill

/-- Independent finite-cell extraction followed by the padded-take construction. -/
def rankedCell (left right : Operand) (x y : Nat → α) (fill : α) (frame : Nat) :=
  joined (cellShape left) (cellShape right)
    (readCell left x fill frame) (readCell right y fill frame) fill

theorem rankedCell_eq_nativeRow (left right : Operand) (x y : Nat → α) (fill : α)
    (frame : Nat) : rankedCell left right x y fill frame = nativeRow left right x y fill frame := by
  unfold rankedCell nativeRow
  rw [joined_eq]
  exact appended_congr _ _ _ _ _ _ _
    (fun j hj => readCell_agrees left x fill frame j hj)
    (fun j hj => readCell_agrees right y fill frame j hj)

theorem nativeRow_length (left right : Operand) (x y : Nat → α) (fill : α)
    (frame : Nat) : (nativeRow left right x y fill frame).length = width left right := by
  rw [← rankedCell_eq_nativeRow]
  exact joined_length _ _ _ _ _

theorem rankedCell_length (left right : Operand) (x y : Nat → α) (fill : α)
    (frame : Nat) : (rankedCell left right x y fill frame).length = width left right := by
  rw [rankedCell_eq_nativeRow, nativeRow_length]

/-- Native mutable-output loop modeled by its ordered accumulator effect. -/
def nativeLoop (row : Nat → List α) : Nat → Nat → List α → List α
  | 0, _, output => output
  | count + 1, frame, output => nativeLoop row count (frame + 1) (output ++ row frame)

theorem nativeLoop_eq (row : Nat → List α) (count start : Nat) (output : List α) :
    nativeLoop row count start output = output ++ (List.range' start count).flatMap row := by
  induction count generalizing start output with
  | zero => simp [nativeLoop]
  | succ count ih =>
    rw [nativeLoop, ih, List.range'_succ]
    simp only [Nat.add_one, List.flatMap_cons, List.append_assoc]

theorem uniform_length (row : Nat → List α) (w : Nat)
    (uniform : ∀ i, (row i).length = w) (count start : Nat) :
    ((List.range' start count).flatMap row).length = count * w := by
  induction count generalizing start with
  | zero => simp
  | succ count ih =>
    simp only [List.range'_succ, List.flatMap_cons, List.length_append, uniform, ih]
    rw [Nat.add_mul, Nat.one_mul]
    omega

/-- Assembly's equal-shape path preserves both frame order and local order. -/
theorem uniform_at (row : Nat → List α) (w : Nat)
    (uniform : ∀ i, (row i).length = w) (count start frame offset : Nat)
    (hf : frame < count) (ho : offset < w) :
    ((List.range' start count).flatMap row)[w * frame + offset]? =
      (row (start + frame))[offset]? := by
  induction count generalizing start frame with
  | zero => omega
  | succ count ih =>
    rw [List.range'_succ, List.flatMap_cons]
    cases frame with
    | zero =>
      simpa using List.getElem?_append_left (l₁ := row start)
        (l₂ := (List.range' (start + 1) count).flatMap row) (by simpa [uniform] using ho)
    | succ frame =>
      rw [List.getElem?_append_right (by rw [uniform, Nat.mul_succ]; omega), uniform]
      have sub : w * (frame + 1) + offset - w = w * frame + offset := by
        rw [Nat.mul_succ]
        omega
      rw [sub, ih (start + 1) frame (by omega)]
      congr 2
      omega

def scalarPair (left right : Operand) : Bool :=
  match left, right with
  | .atom, .atom => true
  | _, _ => false

def frameCount (left right : Operand) (count : Nat) : Nat :=
  if scalarPair left right then 1 else count

def nativeShape (left right : Operand) (count : Nat) : List Nat :=
  if scalarPair left right then rowShape left right else count :: rowShape left right

def frameShape (left right : Operand) (count : Nat) : List Nat :=
  if scalarPair left right then [] else [count]

/-- Empty-frame assembly obtains the same cell shape from its prototype append. -/
def rankedShape (left right : Operand) (count : Nat) : List Nat :=
  frameShape left right count ++ rowShape left right

theorem shapes_agree (left right : Operand) (count : Nat) :
    nativeShape left right count = rankedShape left right count := by
  unfold nativeShape rankedShape frameShape
  cases scalarPair left right <;> simp

theorem shape_product (left right : Operand) (count : Nat) :
    (nativeShape left right count).prod = frameCount left right count * width left right := by
  unfold nativeShape frameCount width
  cases scalarPair left right <;> simp

def rankedData (left right : Operand) (x y : Nat → α) (fill : α) (count : Nat) :=
  (List.range' 0 (frameCount left right count)).flatMap (rankedCell left right x y fill)

/-- Includes `_stitch`'s zero-size early return, before either source loop. -/
def nativeData (left right : Operand) (x y : Nat → α) (fill : α) (count : Nat) :=
  if frameCount left right count * width left right = 0 then []
  else nativeLoop (nativeRow left right x y fill) (frameCount left right count) 0 []

theorem nativeData_eq_rankedData (left right : Operand) (x y : Nat → α) (fill : α)
    (count : Nat) : nativeData left right x y fill count = rankedData left right x y fill count := by
  have length := uniform_length (rankedCell left right x y fill) (width left right)
    (rankedCell_length left right x y fill) (frameCount left right count) 0
  unfold nativeData rankedData
  split
  · rename_i empty
    exact (List.length_eq_zero_iff.mp (length.trans empty)).symm
  · simp only [nativeLoop_eq, List.nil_append]
    congr 1
    funext i
    exact (rankedCell_eq_nativeRow left right x y fill i).symm

theorem data_length (left right : Operand) (x y : Nat → α) (fill : α) (count : Nat) :
    (nativeData left right x y fill count).length = frameCount left right count * width left right := by
  rw [nativeData_eq_rankedData]
  exact uniform_length _ _ (rankedCell_length left right x y fill) _ _

theorem valid_result (left right : Operand) (x y : Nat → α) (fill : α) (count : Nat) :
    (nativeData left right x y fill count).length = (nativeShape left right count).prod := by
  rw [data_length, shape_product]

/-- Equality of both observables, without assuming data equality or cell order. -/
theorem dyadic_stitch_eq_ranked_append (left right : Operand) (x y : Nat → α)
    (fill : α) (count : Nat) :
    (nativeShape left right count, nativeData left right x y fill count) =
      (rankedShape left right count, rankedData left right x y fill count) := by
  rw [shapes_agree, nativeData_eq_rankedData]

/-- The global output position keeps its frame and local cell offset. -/
theorem nativeData_at_cell (left right : Operand) (x y : Nat → α) (fill : α)
    (count frame offset : Nat) (hf : frame < frameCount left right count)
    (ho : offset < width left right) :
    (nativeData left right x y fill count)[width left right * frame + offset]? =
      (rankedCell left right x y fill frame)[offset]? := by
  rw [nativeData_eq_rankedData]
  simpa [rankedData] using uniform_at (rankedCell left right x y fill) (width left right)
    (rankedCell_length left right x y fill) (frameCount left right count) 0 frame offset hf ho

/-- Flat-index partition: the direct loop selects the same cell and cell atom. -/
theorem nativeData_at_flat (left right : Operand) (x y : Nat → α) (fill : α)
    (count flat : Nat) (inside : flat < frameCount left right count * width left right) :
    (nativeData left right x y fill count)[flat]? =
      (nativeRow left right x y fill (flat / width left right))[flat % width left right]? := by
  have positive : 0 < width left right := by
    by_cases zero : width left right = 0
    · simp [zero] at inside
    · omega
  have hf : flat / width left right < frameCount left right count :=
    (Nat.div_lt_iff_lt_mul positive).mpr inside
  have ho := Nat.mod_lt flat positive
  have h := nativeData_at_cell left right x y fill count _ _ hf ho
  rw [rankedCell_eq_nativeRow] at h
  simpa only [Nat.div_add_mod] using h

theorem empty_frame (left right : Operand) (x y : Nat → α) (fill : α)
    (framed : scalarPair left right = false) :
    nativeData left right x y fill 0 = [] ∧
      rankedData left right x y fill 0 = [] ∧
      nativeShape left right 0 = 0 :: rowShape left right ∧
      rankedShape left right 0 = 0 :: rowShape left right := by
  simp [nativeData, rankedData, nativeShape, rankedShape, frameShape, frameCount, framed]

-- Discriminating executable instances, checked by Lean's kernel.
-- Neither scalar has a frame, even if the unused count argument is zero.
example : nativeShape .atom .atom 0 = [2] := by decide
example : nativeData .atom .atom (fun _ => 7) (fun _ => 8) 0 0 = [7, 8] := by decide

-- Vector inputs have scalar cells: advancing the frame advances both sources.
example : nativeShape (.framed []) (.framed []) 3 = [3, 2] := by decide
example : nativeData (.framed []) (.framed []) (fun i => 10 + i) (fun i => 20 + i) 0 3 =
    [10, 20, 11, 21, 12, 22] := by decide

-- A whole-noun scalar repeats both within each item and across the frame.
example : nativeShape .atom (.framed [2, 3]) 2 = [2, 3, 3] := by decide
example : nativeData .atom (.framed [2, 3]) (fun i => 100 + i) id 0 2 =
    [100, 100, 100, 0, 1, 2, 3, 4, 5, 100, 100, 100, 6, 7, 8, 9, 10, 11] := by decide

-- Scalar cells expand inside their own item, but use different frame atoms.
example : nativeData (.framed []) (.framed [2, 3]) (fun i => 100 + i) id 0 2 =
    [100, 100, 100, 0, 1, 2, 3, 4, 5, 101, 101, 101, 6, 7, 8, 9, 10, 11] := by decide

-- A singleton vector CELL is an array, so it pads instead of scalar-expanding.
example : nativeData (.framed [1]) (.framed [2, 3]) (fun i => 100 + i) id 0 1 =
    [100, 0, 0, 0, 1, 2, 3, 4, 5] := by decide

-- Missing axes prepend singleton dimensions; short trailing axes use fill.
example : nativeData (.framed [2]) (.framed [2, 3]) (fun i => 10 + i) id 0 1 =
    [10, 11, 0, 0, 1, 2, 3, 4, 5] := by decide

-- Empty frames retain the appended prototype shape and contain no atoms.
example : nativeShape (.framed [2, 3]) (.framed [4, 2]) 0 = [0, 6, 3] := by decide
example : rankedShape (.framed [2, 3]) (.framed [4, 2]) 0 = [0, 6, 3] := by decide
example : nativeData (.framed [2, 3]) (.framed [4, 2]) id id 0 0 = [] := by decide

-- Nonempty frames of empty output cells also take native's early return.
example : nativeShape (.framed [1, 0]) (.framed [2, 0]) 3 = [3, 3, 0] := by decide
example : nativeData (.framed [1, 0]) (.framed [2, 0]) id id 0 3 = [] := by decide

end DyadicStitch

#print axioms DyadicStitch.region_index_bound
#print axioms DyadicStitch.cell_address_bound
#print axioms DyadicStitch.rankedCell_eq_nativeRow
#print axioms DyadicStitch.shapes_agree
#print axioms DyadicStitch.nativeData_eq_rankedData
#print axioms DyadicStitch.data_length
#print axioms DyadicStitch.valid_result
#print axioms DyadicStitch.dyadic_stitch_eq_ranked_append
#print axioms DyadicStitch.nativeData_at_cell
#print axioms DyadicStitch.nativeData_at_flat
#print axioms DyadicStitch.empty_frame
