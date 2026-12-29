import ReverseLeading

/-!
`reverse rank _1` on every valid shape `rows :: cols :: tail`.

`ranked` extracts each contiguous `cols :: tail` cell, applies the existing
leading-axis reverse model, and reassembles in frame order. `axisOne` is
independent: signed row-major coordinates keep axis 0, reflect axis 1, and
keep every trailing coordinate. The equality includes zero-product shapes.

The fixed output shape specializes same-shape rank assembly: leading reverse
preserves every cell shape. An empty frame has no cell payload
to retain. Its output shape still ends in `cols :: tail`.

Boundary: pure shape/index/value semantics, arbitrary atom type. This does not
verify Mojo loops, machine limits, allocation, parser/evaluator, dtype/storage
or ownership. Rank < 2 is excluded: numpy_fliplr rejects it, while the rank
phrase itself is defined there. No equality of those validation paths is claimed.
-/
namespace RankFlip
open FlipAll ReverseLeading

variable {α : Type}

/-- `_rank_operand(-1, rank)` leaves exactly the trailing cell rank. -/
theorem relative_rank (rows cols : Nat) (tail : List Nat) :
    max (0 : Int) (((rows :: cols :: tail).length : Int) - 1) =
      ((cols :: tail).length : Int) := by
  simp only [List.length_cons]
  omega

/-- Contiguous extraction at a frame position, before the verb is applied. -/
def cell (y : FlipAll.Array α) {rows : Nat} {cs : List Nat}
    (shape : y.shape = rows :: cs) (frame : Fin rows) : FlipAll.Array α :=
  ⟨cs, List.ofFn (fun j : Fin cs.prod =>
    y.data[cs.prod * frame.val + j.val]'(by
      rw [y.valid, shape, List.prod_cons]
      exact row_bound rows cs.prod _ _ frame.isLt j.isLt)), by simp⟩

/-- One frame axis: apply leading reverse to each extracted cell and retain order. -/
def ranked (y : FlipAll.Array α) {rows : Nat} {cs : List Nat}
    (shape : y.shape = rows :: cs) : FlipAll.Array α :=
  ⟨y.shape, List.ofFn (fun i : Fin y.data.length =>
    let inside : i.val < rows * cs.prod := by
      simpa only [y.valid, shape, List.prod_cons] using i.isLt
    let positive := tail_positive rows cs.prod i.val inside
    let frame : Fin rows := ⟨i.val / cs.prod,
      (Nat.div_lt_iff_lt_mul positive).mpr inside⟩
    let reversed := ReverseLeading.derived (cell y shape frame)
    reversed.data[i.val % cs.prod]'(by
      rw [reversed.valid]
      unfold reversed
      rw [ReverseLeading.derived_shape]
      exact Nat.mod_lt i.val positive)), by simpa using y.valid⟩

/-- Positive first axis, negative second axis, positive remaining axes. -/
def axisControls (rows cols : Nat) (tail : List Nat) : List Int :=
  (rows : Int) :: -(cols : Int) :: tail.map Int.ofNat

@[simp] theorem axisControls_shape (rows cols : Nat) (tail : List Nat) :
    signedShape (axisControls rows cols tail) = rows :: cols :: tail := by
  change (rows : Int).natAbs :: (-(cols : Int)).natAbs ::
    signedShape (tail.map Int.ofNat) = _
  rw [Int.natAbs_natCast, Int.natAbs_neg, Int.natAbs_natCast, signedShape_forward]

theorem axisOne_index (rows cols : Nat) (tail : List Nat) (i : Nat)
    (inside : i < (rows :: cols :: tail).prod) :
    signedIndex (axisControls rows cols tail) i =
      (cols :: tail).prod * (i / (cols :: tail).prod) +
        rowIndex (cols :: tail) (i % (cols :: tail).prod) := by
  have positive := tail_positive rows (cols :: tail).prod i
    (by simpa using inside)
  change signedIndex ((rows : Int) :: controls (cols :: tail)) i = _
  have sign : ¬(rows : Int) < 0 := by omega
  simp only [signedIndex, controls_product, sign, ↓reduceIte]
  rw [controls_index _ _ (Nat.mod_lt i positive)]

theorem axisOne_bound (rows cols : Nat) (tail : List Nat) (i : Nat)
    (inside : i < (rows :: cols :: tail).prod) :
    signedIndex (axisControls rows cols tail) i < (rows :: cols :: tail).prod := by
  simpa only [axisControls_shape] using
    signedIndex_bound (axisControls rows cols tail) i
      (by simpa only [axisControls_shape] using inside)

/-- Independent atom lookup by reflecting just the second row-major digit. -/
def axisOne (y : FlipAll.Array α) {rows cols : Nat} {tail : List Nat}
    (shape : y.shape = rows :: cols :: tail) : FlipAll.Array α :=
  ⟨y.shape, List.ofFn (fun i : Fin y.data.length =>
    y.data[signedIndex (axisControls rows cols tail) i.val]'(by
      simpa only [y.valid, shape] using axisOne_bound rows cols tail i.val
        (by simpa only [y.valid, shape] using i.isLt))), by simpa using y.valid⟩

/-- The rank-cell composition equals the independent axis-1 reflection. -/
theorem ranked_eq_axisOne (y : FlipAll.Array α) {rows cols : Nat} {tail : List Nat}
    (shape : y.shape = rows :: cols :: tail) : ranked y shape = axisOne y shape := by
  apply FlipAll.Array.ext
  · rfl
  · apply List.ext_getElem
    · simp [ranked, axisOne]
    · intro i hi hj
      have inside : i < (rows :: cols :: tail).prod := by
        simpa only [axisOne, List.length_ofFn, y.valid, shape] using hj
      simp only [ranked, ReverseLeading.derived_eq_native, ReverseLeading.native, cell, axisOne,
        List.getElem_ofFn]
      congr 1
      exact (axisOne_index rows cols tail i inside).symm

theorem axisOne_at (y : FlipAll.Array α) {rows cols : Nat} {tail : List Nat}
    (shape : y.shape = rows :: cols :: tail) (i : Nat) (inside : i < y.data.length) :
    (axisOne y shape).data[i]? =
      y.data[signedIndex (axisControls rows cols tail) i]? := by
  simp only [axisOne, List.getElem?_ofFn, inside, ↓reduceDIte]
  exact (List.getElem?_eq_getElem (by
    rw [y.valid, shape]
    exact axisOne_bound rows cols tail i
      (by simpa only [y.valid, shape] using inside))).symm

/-- Reflect the column while preserving the frame row and trailing offset. -/
theorem ranked_coordinate (y : FlipAll.Array α) {rows cols : Nat} {tail : List Nat}
    (shape : y.shape = rows :: cols :: tail) (frame col offset : Nat)
    (hf : frame < rows) (hc : col < cols) (ho : offset < tail.prod) :
    (ranked y shape).data[(cols * tail.prod) * frame + tail.prod * col + offset]? =
      y.data[(cols * tail.prod) * frame + tail.prod * (cols - 1 - col) + offset]? := by
  have inner := row_bound cols tail.prod col offset hc ho
  have total := row_bound rows (cols * tail.prod) frame
    (tail.prod * col + offset) hf inner
  have p : 0 < tail.prod := by omega
  have width : 0 < cols * tail.prod := by omega
  have inside : (cols * tail.prod) * frame + tail.prod * col + offset < y.data.length := by
    rw [y.valid, shape, List.prod_cons, List.prod_cons]
    omega
  rw [ranked_eq_axisOne, axisOne_at y shape _ inside,
    axisOne_index rows cols tail _ (by simpa only [y.valid, shape] using inside)]
  simp only [List.prod_cons, Nat.add_assoc, Nat.mul_add_div width,
    Nat.div_eq_of_lt inner, Nat.add_zero, Nat.mul_add_mod, Nat.mod_eq_of_lt inner,
    rowIndex, Nat.mul_add_div p, Nat.div_eq_of_lt ho, Nat.mod_eq_of_lt ho]

/-- Includes a zero frame, zero second axis, or any zero trailing dimension. -/
theorem empty_preserved (y : FlipAll.Array α) {rows cols : Nat} {tail : List Nat}
    (shape : y.shape = rows :: cols :: tail) (empty : y.shape.prod = 0) :
    ranked y shape = y := by
  apply FlipAll.Array.ext
  · rfl
  · have size : y.data.length = 0 := y.valid.trans empty
    have source : y.data = [] := List.length_eq_zero_iff.mp size
    have output : (ranked y shape).data = [] := List.length_eq_zero_iff.mp
      (by simpa only [ranked, List.length_ofFn] using size)
    exact output.trans source.symm

example : (ranked (⟨[2, 3], [0, 1, 2, 3, 4, 5], rfl⟩ : FlipAll.Array Nat)
    rfl).data = [2, 1, 0, 5, 4, 3] := by decide

example : (ranked (⟨[2, 2, 2], List.range 8, rfl⟩ : FlipAll.Array Nat)
    rfl).data = [2, 3, 0, 1, 6, 7, 4, 5] := by decide

example : (ranked (⟨[0, 2, 3], [], rfl⟩ : FlipAll.Array Nat) rfl).shape = [0, 2, 3] := rfl
example : (ranked (⟨[2, 0, 3], [], rfl⟩ : FlipAll.Array Nat) rfl).data = [] := by decide
example : (ranked (⟨[2, 3, 0], [], rfl⟩ : FlipAll.Array Nat) rfl).data = [] := by decide

end RankFlip

#print axioms RankFlip.relative_rank
#print axioms RankFlip.axisControls_shape
#print axioms RankFlip.axisOne_index
#print axioms RankFlip.axisOne_bound
#print axioms RankFlip.ranked_eq_axisOne
#print axioms RankFlip.axisOne_at
#print axioms RankFlip.ranked_coordinate
#print axioms RankFlip.empty_preserved
