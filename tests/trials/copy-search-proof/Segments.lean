import CopyLookup

/-!
List model of `primitive-basis/suffix.mojj` and `outfix.mojj`.

An element is one leading-axis item, so it may itself be an arbitrary row.
`u` is an arbitrary total operand: the proofs do not assume associativity,
commutativity, or any law about its result type. Prefixes and suffixes exclude
the empty segment. Outfix masks are columns of the unequal-index matrix,
conjoined over the selected rows and promoted to natural copy counts.

These are exact list identities, not a proof of Mojo execution, rank dispatch,
window parsing, machine-integer bounds, result padding/assembly, or empty-frame
prototype evaluation. In particular, an empty outer list records no operand
results even if the implementation evaluates an operand to obtain a prototype.
-/
namespace Segments

/-- Increasing nonempty prefixes, as used by monadic `prefix`. -/
def prefixApply (u : List α → β) (xs : List α) : List β :=
  (List.range xs.length).map (fun i => u (xs.take (i + 1)))

/-- Suffixes in source order, from the complete input to its final item. -/
def suffixApply (u : List α → β) (xs : List α) : List β :=
  (List.range xs.length).map (fun i => u (xs.drop i))

/-- `reverse of ((u of reverse) prefix) of reverse`. -/
def suffixByPrefix (u : List α → β) (xs : List α) : List β :=
  (prefixApply (fun ys => u ys.reverse) xs.reverse).reverse

theorem suffix_by_prefix (u : List α → β) (xs : List α) :
    suffixByPrefix u xs = suffixApply u xs := by
  unfold suffixByPrefix prefixApply suffixApply
  rw [List.length_reverse, ← List.map_reverse]
  conv => lhs; arg 2; rw [List.range_eq_range', List.reverse_range']
  rw [List.map_map]
  apply List.map_congr_left
  intro i hi
  have bound : i < xs.length := List.mem_range.mp hi
  have index : xs.length - 1 - i + 1 = xs.length - i := by omega
  simp only [Function.comp_apply, Nat.zero_add, index]
  rw [List.take_reverse, List.reverse_reverse]
  congr 2
  omega

/-- A column of `unequal insert reflex` on source indices, then `and insert`.
The empty conjunction is true, matching a width-zero outfix. -/
def unequalColumn (rows : List Nat) (column : Nat) : Bool :=
  rows.all (fun row => decide (row ≠ column))

theorem unequalColumn_true_iff (rows : List Nat) (column : Nat) :
    unequalColumn rows column = true ↔ column ∉ rows := by
  rw [unequalColumn, List.all_eq_true]
  constructor
  · intro h member
    exact (of_decide_eq_true (h column member)) rfl
  · intro absent row member
    apply decide_eq_true
    intro eq
    subst row
    exact absent member

/-- The independent interval specification for a kept source index. -/
def outside (start width column : Nat) : Bool :=
  decide (column < start ∨ start + width ≤ column)

theorem unequalColumn_window (start width column : Nat) :
    unequalColumn (List.range' start width) column = outside start width column := by
  apply Bool.eq_iff_iff.mpr
  rw [unequalColumn_true_iff]
  simp only [outside, decide_eq_true_eq, List.mem_range'_1]
  omega

/-- Counted copy of items, retaining order and whole leading-axis cells.
Only masks of the same length as the source are used below. -/
def copyCounts : List Nat → List α → List α
  | [], _ => []
  | _, [] => []
  | count :: counts, x :: xs => List.replicate count x ++ copyCounts counts xs

/-- Select by a Boolean source-index predicate, independently of counted copy. -/
def selectFrom (keep : Nat → Bool) (offset : Nat) : List α → List α
  | [] => []
  | x :: xs =>
      if keep offset then x :: selectFrom keep (offset + 1) xs
      else selectFrom keep (offset + 1) xs

theorem copy_boolean (keep : Nat → Bool) (xs : List α) (offset : Nat) :
    copyCounts ((List.range' offset xs.length).map (fun i => (keep i).toNat)) xs =
      selectFrom keep offset xs := by
  induction xs generalizing offset with
  | nil => rfl
  | cons x xs ih =>
    cases h : keep offset <;>
      simp [List.range'_succ, copyCounts, selectFrom, h, ih]

/-- The interval proof permits arbitrary offsets, including starts past the end. -/
theorem select_outside (xs : List α) (offset start width : Nat) :
    selectFrom (outside start width) offset xs =
      xs.take (start - offset) ++ xs.drop (start + width - offset) := by
  induction xs generalizing offset with
  | nil => simp [selectFrom]
  | cons x xs ih =>
    by_cases before : offset < start
    · have left : start - offset = (start - (offset + 1)) + 1 := by omega
      have right : start + width - offset =
          (start + width - (offset + 1)) + 1 := by omega
      simp only [selectFrom, outside, before, true_or, decide_true, ↓reduceIte,
        left, right, List.take_succ_cons, List.drop_succ_cons, List.cons_append]
      exact congrArg (List.cons x) (ih (offset + 1))
    · by_cases after : start + width ≤ offset
      · have left : start - offset = 0 := by omega
        have right : start + width - offset = 0 := by omega
        have left' : start - (offset + 1) = 0 := by omega
        have right' : start + width - (offset + 1) = 0 := by omega
        simp [selectFrom, outside, before, after, ih, left, right, left', right']
      · have left : start - offset = 0 := by omega
        have left' : start - (offset + 1) = 0 := by omega
        have right : start + width - offset =
            (start + width - (offset + 1)) + 1 := by omega
        simp [selectFrom, outside, before, after, ih, left, left', right]

/-- One copy count per source column, obtained from the selected matrix rows. -/
def windowCounts (items start width : Nat) : List Nat :=
  (List.range items).map
    (fun column => (unequalColumn (List.range' start width) column).toNat)

/-- Matrix column conjunction followed by copy removes exactly the window.
No bound on start or width is needed; take/drop supply clipping. -/
theorem matrix_copy_eq_outfix (xs : List α) (start width : Nat) :
    copyCounts (windowCounts xs.length start width) xs =
      xs.take start ++ xs.drop (start + width) := by
  simp only [windowCounts, unequalColumn_window, List.range_eq_range']
  rw [copy_boolean, select_outside]
  simp

theorem matrix_copy_zero_width (xs : List α) (start : Nat) :
    copyCounts (windowCounts xs.length start 0) xs = xs := by
  rw [matrix_copy_eq_outfix]
  simp

theorem drop_clipped (xs : List α) (start width : Nat) :
    xs.drop (start + min width (xs.length - start)) = xs.drop (start + width) := by
  by_cases fits : width ≤ xs.length - start
  · rw [Nat.min_eq_left fits]
  · rw [Nat.min_eq_right (by omega)]
    rw [List.drop_eq_nil_of_le (by omega), List.drop_eq_nil_of_le (by omega)]

/-- The implementation clips each actual window, especially the last chunk. -/
theorem matrix_copy_clipped (xs : List α) (start width : Nat) :
    copyCounts (windowCounts xs.length start (min width (xs.length - start))) xs =
      xs.take start ++ xs.drop (start + width) := by
  rw [matrix_copy_eq_outfix, drop_clipped]

/-- Apply any operand to each independently clipped matrix/copy result. -/
def matrixOutfixes (u : List α → β) (xs : List α) (starts : List Nat)
    (width : Nat) : List β :=
  starts.map (fun start =>
    u (copyCounts (windowCounts xs.length start (min width (xs.length - start))) xs))

theorem matrix_outfixes (u : List α → β) (xs : List α) (starts : List Nat)
    (width : Nat) :
    matrixOutfixes u xs starts width =
      starts.map (fun start => u (xs.take start ++ xs.drop (start + width))) := by
  simp only [matrixOutfixes, matrix_copy_clipped]

/-- Nonnegative widths: all full sliding windows, including n+1 empty windows. -/
def windowStarts (items width : Nat) : List Nat :=
  List.range (if width ≤ items then items - width + 1 else 0)

/-- Negative widths use positive magnitudes and disjoint chunks. At magnitude
zero this definition returns no starts; that case has no negative-width meaning. -/
def chunkStarts (items width : Nat) : List Nat :=
  (List.range ((items + width - 1) / width)).map (fun i => i * width)

theorem sliding_outfixes (u : List α → β) (xs : List α) (width : Nat) :
    matrixOutfixes u xs (windowStarts xs.length width) width =
      (windowStarts xs.length width).map
        (fun start => u (xs.take start ++ xs.drop (start + width))) :=
  matrix_outfixes u xs _ width

theorem chunk_outfixes (u : List α → β) (xs : List α) (width : Nat) :
    matrixOutfixes u xs (chunkStarts xs.length width) width =
      (chunkStarts xs.length width).map
        (fun start => u (xs.take start ++ xs.drop (start + width))) :=
  matrix_outfixes u xs _ width

/-- Connect Boolean copy counts to the existing expanded source-index model. -/
theorem expand_boolean (keep : Nat → Bool) (offset items : Nat) :
    CopyInterval.expandFrom offset
        ((List.range' offset items).map (fun i => (keep i).toNat)) =
      (List.range' offset items).filter keep := by
  induction items generalizing offset with
  | zero => rfl
  | succ items ih =>
    cases h : keep offset <;>
      simp [List.range'_succ, CopyInterval.expandFrom, h, ih]

/-- Therefore the existing proven copy search returns exactly the ordered kept
source indices, including `none` for empty masks and queries past the output. -/
theorem matrix_copy_lookup (items start width query : Nat) :
    CopyLookup.binaryLookup (windowCounts items start width) query =
      ((List.range items).filter (outside start width))[query]? := by
  rw [CopyLookup.search_eq_expansion]
  simp only [windowCounts, unequalColumn_window, List.range_eq_range', CopyInterval.expand]
  rw [expand_boolean]

-- Empty inputs, width zero, clipped terminal chunks, and starts past the input.
example : suffixByPrefix List.reverse ([] : List Nat) = [] := by decide
example : suffixByPrefix List.reverse [1, 2, 3] = [[3, 2, 1], [3, 2], [3]] := by decide
example : matrixOutfixes id [1, 2, 3] (windowStarts 3 0) 0 =
    [[1, 2, 3], [1, 2, 3], [1, 2, 3], [1, 2, 3]] := by decide
example : matrixOutfixes id [1, 2, 3] (windowStarts 3 4) 4 = [] := by decide
example : matrixOutfixes id [1, 2, 3, 4, 5] (chunkStarts 5 2) 2 =
    [[3, 4, 5], [1, 2, 5], [1, 2, 3, 4]] := by decide
example : matrixOutfixes id ([] : List Nat) (windowStarts 0 0) 0 = [[]] := by decide
example : matrixOutfixes id ([] : List Nat) (chunkStarts 0 2) 2 = [] := by decide
example : copyCounts (windowCounts 3 7 9) [1, 2, 3] = [1, 2, 3] := by decide

end Segments

#print axioms Segments.suffix_by_prefix
#print axioms Segments.unequalColumn_window
#print axioms Segments.matrix_copy_eq_outfix
#print axioms Segments.matrix_copy_zero_width
#print axioms Segments.matrix_copy_clipped
#print axioms Segments.sliding_outfixes
#print axioms Segments.chunk_outfixes
#print axioms Segments.matrix_copy_lookup
