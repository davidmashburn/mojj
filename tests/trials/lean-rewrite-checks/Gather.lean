import NormalizeIndex

/-!
Leading-item gather on dense row-major data with immutable controls.
An item is one block of atoms. With no trailing axes the block has width
one. We compare the block construction to a second implementation that
reads one atom directly after applying the NumPy RAISE rule.

The atom type is abstract, so the construction preserves arbitrary raw
patterns. Shapes and buffers are assumed valid and representable. Failure
records no diagnostic. Allocation, dtype dispatch, control conversion and
the native loops themselves are outside the model.
-/

namespace Gather
open NormalizeIndex

variable {α : Type}

def block (xs : List α) (width j : Nat) : List α :=
  (xs.drop (j * width)).take width

def gather (xs : List α) (extent width : Nat) (controls : List Int) : Option (List α) :=
  (controls.mapM (normalize extent)).map (List.flatMap (block xs width))

theorem block_length {xs : List α} {extent width j : Nat}
    (size : xs.length = extent * width) (valid : j < extent) :
    (block xs width j).length = width := by
  have h := Nat.mul_le_mul_right width (show j + 1 ≤ extent from valid)
  rw [Nat.succ_mul] at h
  simp only [block, List.length_take, List.length_drop]
  omega

theorem gather_cons (xs : List α) (extent width : Nat) (i : Int) (is : List Int) :
    gather xs extent width (i :: is) = (do
      let j ← normalize extent i
      let rest ← gather xs extent width is
      pure (block xs width j ++ rest)) := by
  cases h : normalize extent i <;> cases hs : is.mapM (normalize extent) <;>
    simp [gather, List.mapM_cons, h, hs]

-- Even a zero-width item needs a legal position. For an empty control
-- list no positions are required, including when the source is empty.
theorem accepted (xs : List α) (extent width : Nat) (controls : List Int) :
    (gather xs extent width controls).isSome ↔
      ∀ i ∈ controls, -(extent : Int) ≤ i ∧ i < extent := by
  induction controls with
  | nil => simp [gather]
  | cons i is ih =>
    rw [gather_cons, ← numpyRaise_eq_normalize]
    simp only [numpyRaise, List.forall_mem_cons]
    split
    · simp; omega
    · cases h : gather xs extent width is <;> simp [h] at ih ⊢ <;> grind

theorem result_length {xs ys : List α} {extent width : Nat}
    (size : xs.length = extent * width) (controls : List Int)
    (success : gather xs extent width controls = some ys) :
    ys.length = controls.length * width := by
  induction controls generalizing ys with
  | nil => simp [gather] at success; simp [← success]
  | cons i is ih =>
    rw [gather_cons] at success
    cases h : normalize extent i with
    | none => simp [h] at success
    | some j =>
      cases hs : gather xs extent width is with
      | none => simp [h, hs] at success
      | some rest =>
        simp [h, hs] at success
        rw [← success, List.length_append, block_length size (normalize_lt h),
          ih hs, List.length_cons, Nat.succ_mul, Nat.add_comm]

theorem shaped_length {xs ys : List α} {extent : Nat} {trailing indexShape : List Nat}
    {controls : List Int}
    (size : xs.length = (extent :: trailing).prod) (count : controls.length = indexShape.prod)
    (success : gather xs extent trailing.prod controls = some ys) :
    ys.length = (indexShape ++ trailing).prod := by
  rw [List.prod_cons] at size
  rw [result_length size controls success, count, List.prod_append]

def flatTake (xs : List α) (controls : List Int) : Option (List α) :=
  controls.mapM fun i => do
    let j ← numpyRaise xs.length i
    xs[j]?

theorem flat_equivalence (xs : List α) (controls : List Int) :
    gather xs xs.length 1 controls = flatTake xs controls := by
  induction controls with
  | nil => simp [gather, flatTake]
  | cons i is ih =>
    rw [gather_cons, ih]
    unfold flatTake
    rw [List.mapM_cons, numpyRaise_eq_normalize]
    cases h : normalize xs.length i with
    | none => simp
    | some j =>
      have hj := normalize_lt h
      simp [block, List.take_one, List.head?_drop, List.getElem?_eq_getElem hj]

-- S/K sequences a list of optional normalized positions, then concatenates
-- the selected blocks. The sign bit is interpreted only at this boundary.
def gatherBits (xs : List α) (extent width : Nat) (indices : List (BitVec 64)) :
    Option (List α) :=
  (indices.mapM (normalizeBits (BitVec.ofNat 64 extent))).map (List.flatMap (block xs width))

theorem gatherBits_eq (xs : List α) (extent width : Nat)
    (fits : extent ≤ 2^63 - 1) (indices : List (BitVec 64)) :
    gatherBits xs extent width indices = gather xs extent width (indices.map BitVec.toInt) := by
  unfold gatherBits gather
  congr 1
  induction indices with
  | nil => simp
  | cons i is ih =>
    rw [List.map_cons, List.mapM_cons, List.mapM_cons,
      normalizeBits_eq_normalize _ fits, ih]

theorem flat_bits (xs : List α) (fits : xs.length ≤ 2^63 - 1)
    (indices : List (BitVec 64)) :
    gatherBits xs xs.length 1 indices = flatTake xs (indices.map BitVec.toInt) := by
  rw [gatherBits_eq _ _ _ fits, flat_equivalence]

end Gather

#print axioms Gather.block_length
#print axioms Gather.gather_cons
#print axioms Gather.accepted
#print axioms Gather.result_length
#print axioms Gather.shaped_length
#print axioms Gather.flat_equivalence
#print axioms Gather.gatherBits_eq
#print axioms Gather.flat_bits
