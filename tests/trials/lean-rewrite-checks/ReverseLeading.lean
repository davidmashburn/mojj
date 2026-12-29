import FlipAll

/-!
Leading-axis reversal by the exact point-free phrase
  shape reshape ((ravel of iota of
    ((negate of tally) append (behead of shape))) gather ravel).

The signed iota model decodes and possibly reflects every row-major digit.
The independent reverse specification changes the leading row number and
keeps the offset inside that row. Gathering is an in-bounds atom lookup;
the saved-shape reshape uses FlipAll.reshapeExact's modulo-copy model.

The domain is every valid mathematical shape/data array, including scalar
shape [] and all shapes of product zero. The arbitrary element type makes
the result insensitive to Bool/Int64/Float64 payloads. Correspondence with
arrays.mojo assumes validated representable axes/products, supported rank,
successful allocation and ordinary non-aliasing noun storage. This checks
the index/shape model, not native imperative loops, parser or evaluator,
machine overflow/validation, ownership, dtype conversion or performance.
-/
namespace ReverseLeading
open FlipAll

variable {α : Type}

def signedShape (controls : List Int) : List Nat := controls.map Int.natAbs

-- Each step consumes a leading row-major digit. Signs apply per axis;
-- unsigned trailing coordinates are not assumed flat or elided here.
def signedIndex : List Int → Nat → Nat
  | [], _ => 0
  | c :: cs, i =>
      let p := (signedShape cs).prod
      p * (if c < 0 then c.natAbs - 1 - i / p else i / p) +
        signedIndex cs (i % p)

theorem row_bound (d p row col : Nat) (hr : row < d) (hc : col < p) :
    p * row + col < d * p := by
  have bound := Nat.mul_le_mul_left p (show row + 1 ≤ d from hr)
  rw [Nat.mul_add, Nat.mul_one, Nat.mul_comm p d] at bound
  omega

theorem tail_positive (d p i : Nat) (inside : i < d * p) : 0 < p := by
  by_cases zero : p = 0
  · simp [zero] at inside
  · omega

theorem reflect_lt (d q : Nat) (inside : q < d) : d - 1 - q < d := by omega

theorem reflect_involution (d q : Nat) (inside : q < d) :
    d - 1 - (d - 1 - q) = q := by omega

theorem signedIndex_bound (cs : List Int) (i : Nat)
    (inside : i < (signedShape cs).prod) :
    signedIndex cs i < (signedShape cs).prod := by
  induction cs generalizing i with
  | nil => simp [signedShape, signedIndex]
  | cons c cs ih =>
    have hp : 0 < (signedShape cs).prod :=
      tail_positive c.natAbs _ i (by simpa [signedShape] using inside)
    have hd : i / (signedShape cs).prod < c.natAbs :=
      (Nat.div_lt_iff_lt_mul hp).mpr (by simpa [signedShape] using inside)
    have hm := ih _ (Nat.mod_lt i hp)
    simp only [signedShape, List.map_cons, List.prod_cons] at inside ⊢
    change (signedShape cs).prod *
      (if c < 0 then c.natAbs - 1 - i / (signedShape cs).prod
        else i / (signedShape cs).prod) +
        signedIndex cs (i % (signedShape cs).prod) < _
    split
    · exact row_bound c.natAbs _ _ _ (reflect_lt _ _ hd) hm
    · exact row_bound c.natAbs _ _ _ hd hm

@[simp] theorem signedShape_forward (ds : List Nat) :
    signedShape (ds.map Int.ofNat) = ds := by
  induction ds <;> simp_all [signedShape]

theorem signedIndex_forward (ds : List Nat) (i : Nat) (inside : i < ds.prod) :
    signedIndex (ds.map Int.ofNat) i = i := by
  induction ds generalizing i with
  | nil => simp [signedIndex] at *; omega
  | cons d ds ih =>
    have hp : 0 < ds.prod := tail_positive d _ i (by simpa using inside)
    have hm := ih _ (Nat.mod_lt i hp)
    simp only [List.map_cons, signedIndex, signedShape_forward]
    rw [hm]
    exact (Nat.add_comm _ _).trans (Nat.mod_add_div i ds.prod)

-- Independent leading-row permutation. A scalar is copied directly;
-- a nonscalar changes its row and preserves the remainder within its row.
def rowIndex : List Nat → Nat → Nat
  | [], i => i
  | d :: ds, i => ds.prod * (d - 1 - i / ds.prod) + i % ds.prod

theorem rowIndex_bound (ds : List Nat) (i : Nat) (inside : i < ds.prod) :
    rowIndex ds i < ds.prod := by
  cases ds with
  | nil => exact inside
  | cons d ds =>
    have hp : 0 < ds.prod := tail_positive d _ i (by simpa using inside)
    have hd : i / ds.prod < d :=
      (Nat.div_lt_iff_lt_mul hp).mpr (by simpa using inside)
    exact row_bound d ds.prod _ _ (reflect_lt _ _ hd) (Nat.mod_lt i hp)

def native (y : FlipAll.Array α) : FlipAll.Array α :=
  ⟨y.shape, List.ofFn (fun i : Fin y.data.length =>
    y.data[rowIndex y.shape i.val]'(by
      have hi : i.val < y.shape.prod := by simpa only [← y.valid] using i.isLt
      simpa only [← y.valid] using rowIndex_bound _ _ hi)), by
    simpa using y.valid⟩

-- tally is headD 1, behead of the shape vector is tail, and scalar
-- append prepends the negated tally to that vector (including -0 = 0).
def controls (ds : List Nat) : List Int :=
  -(ds.headD 1 : Int) :: ds.tail.map Int.ofNat

theorem controls_product (ds : List Nat) :
    (signedShape (controls ds)).prod = ds.prod := by
  cases ds with
  | nil => rfl
  | cons d ds =>
    change (-(d : Int)).natAbs * (signedShape (ds.map Int.ofNat)).prod = d * ds.prod
    rw [Int.natAbs_neg, Int.natAbs_natCast, signedShape_forward]

theorem controls_index (ds : List Nat) (i : Nat) (inside : i < ds.prod) :
    signedIndex (controls ds) i = rowIndex ds i := by
  cases ds with
  | nil =>
    have hi : i = 0 := by simpa using inside
    subst i
    decide
  | cons d ds =>
    have hp : 0 < ds.prod := tail_positive d _ i (by simpa using inside)
    have hd : 0 < d := by
      by_cases zero : d = 0
      · simp [zero] at inside
      · omega
    have sign : -(d : Int) < 0 := by omega
    simp only [controls, List.headD_cons, List.tail_cons, signedIndex,
      signedShape_forward, sign, ↓reduceIte, Int.natAbs_neg, Int.natAbs_natCast]
    rw [signedIndex_forward _ _ (Nat.mod_lt i hp)]
    rfl

-- Full multidimensional signed iota, rather than a precomputed reverse
-- list. Negative zero has magnitude zero and instantiates no atom index.
def signedIota (cs : List Int) : FlipAll.Array Nat :=
  ⟨signedShape cs, List.ofFn (fun i : Fin (signedShape cs).prod =>
    signedIndex cs i.val), by simp⟩

def ravel (y : FlipAll.Array α) : FlipAll.Array α :=
  ⟨[y.data.length], y.data, by simp⟩

-- Restricted only to a ravel on the right, exactly as in the phrase.
-- Each gathered item has width one, and the appended item shape is [].
def gatherRavel (indices : FlipAll.Array Nat) (y : FlipAll.Array α)
    (safe : ∀ i (inside : i < indices.data.length),
      indices.data[i] < y.data.length) : FlipAll.Array α :=
  let flat := ravel y
  ⟨indices.shape ++ flat.shape.tail,
    List.ofFn (fun i : Fin indices.data.length =>
      flat.data[indices.data[i.val]]'(by
        simpa only [flat, ravel] using safe i.val i.isLt)), by
      simpa [flat, ravel] using indices.valid⟩

def indexRavel (ds : List Nat) : FlipAll.Array Nat :=
  ravel (signedIota (controls ds))

@[simp] theorem indexRavel_length (ds : List Nat) :
    (indexRavel ds).data.length = ds.prod := by
  simp [indexRavel, ravel, signedIota, controls_product]

theorem indexRavel_at (ds : List Nat) (i : Nat)
    (inside : i < (indexRavel ds).data.length) :
    (indexRavel ds).data[i] = rowIndex ds i := by
  have hi : i < ds.prod := by simpa using inside
  simp only [indexRavel, ravel, signedIota, List.getElem_ofFn]
  exact controls_index ds i hi

theorem indexRavel_safe (y : FlipAll.Array α) (i : Nat)
    (inside : i < (indexRavel y.shape).data.length) :
    (indexRavel y.shape).data[i] < y.data.length := by
  rw [indexRavel_at]
  have hi : i < y.shape.prod := by simpa using inside
  simpa only [y.valid] using rowIndex_bound _ _ hi

def selected (y : FlipAll.Array α) : FlipAll.Array α :=
  gatherRavel (indexRavel y.shape) y (indexRavel_safe y)

@[simp] theorem selected_shape (y : FlipAll.Array α) :
    (selected y).shape = [y.data.length] := by
  simp [selected, gatherRavel, indexRavel, ravel, signedIota,
    controls_product, y.valid]

@[simp] theorem selected_length (y : FlipAll.Array α) :
    (selected y).data.length = y.shape.prod := by
  simp [selected, gatherRavel]

-- The selected data are a ravel: no trailing item axes are appended by
-- _reshape, and equality of sizes removes its modulo cycling exactly.
def derived (y : FlipAll.Array α) : FlipAll.Array α :=
  reshapeExact (y.shape ++ (selected y).shape.tail) (selected y).data
    (by simp)

@[simp] theorem derived_shape (y : FlipAll.Array α) :
    (derived y).shape = y.shape := by
  simp [derived, reshapeExact]

theorem derived_eq_native (y : FlipAll.Array α) : derived y = native y := by
  apply FlipAll.Array.ext
  · exact derived_shape y
  · rw [derived, reshapeExact_data]
    apply List.ext_getElem
    · simp [native, ← y.valid]
    · intro i hi hj
      simp only [selected, gatherRavel, native, List.getElem_ofFn]
      congr 1
      exact indexRavel_at _ _ (by simpa [selected, gatherRavel] using hi)

theorem native_at (y : FlipAll.Array α) (i : Nat) (inside : i < y.data.length) :
    (native y).data[i]? = y.data[rowIndex y.shape i]? := by
  simp only [native, List.getElem?_ofFn, inside, ↓reduceDIte]
  exact (List.getElem?_eq_getElem
    (by simpa only [y.valid] using
      rowIndex_bound y.shape i (by simpa only [y.valid] using inside))).symm

-- Observable row-level specification: reverse rows; retain every column.
theorem derived_row (y : FlipAll.Array α) (d : Nat) (ds : List Nat)
    (shape : y.shape = d :: ds) (row col : Nat)
    (rowInside : row < d) (colInside : col < ds.prod) :
    (derived y).data[ds.prod * row + col]? =
      y.data[ds.prod * (d - 1 - row) + col]? := by
  have hp : 0 < ds.prod := by omega
  have inside : ds.prod * row + col < y.data.length := by
    rw [y.valid, shape, List.prod_cons]
    exact row_bound _ _ _ _ rowInside colInside
  rw [derived_eq_native, native_at y _ inside, shape]
  simp only [rowIndex, Nat.mul_add_div hp, Nat.div_eq_of_lt colInside,
    Nat.add_zero, Nat.mul_add_mod, Nat.mod_eq_of_lt colInside]

theorem rowIndex_involution (ds : List Nat) (i : Nat) (inside : i < ds.prod) :
    rowIndex ds (rowIndex ds i) = i := by
  cases ds with
  | nil => rfl
  | cons d ds =>
    have hp : 0 < ds.prod := tail_positive d _ i (by simpa using inside)
    have hd : i / ds.prod < d :=
      (Nat.div_lt_iff_lt_mul hp).mpr (by simpa using inside)
    have hm := Nat.mod_lt i hp
    have reflection := reflect_involution d (i / ds.prod) hd
    simp only [rowIndex, Nat.mul_add_div hp, Nat.div_eq_of_lt hm,
      Nat.add_zero, Nat.mul_add_mod, Nat.mod_mod, reflection]
    exact (Nat.add_comm _ _).trans (Nat.mod_add_div i ds.prod)

theorem native_involution (y : FlipAll.Array α) : native (native y) = y := by
  apply FlipAll.Array.ext
  · rfl
  · apply List.ext_getElem
    · simp [native]
    · intro i hi hj
      simp only [native, List.getElem_ofFn]
      congr 1
      exact rowIndex_involution _ _ (by simpa only [y.valid] using hj)

theorem derived_involution (y : FlipAll.Array α) : derived (derived y) = y := by
  rw [derived_eq_native, derived_eq_native, native_involution]

theorem scalar_preserved (a : α) : derived (FlipAll.scalar a) = FlipAll.scalar a := by
  rw [derived_eq_native]
  apply FlipAll.Array.ext
  · rfl
  · simp [native, rowIndex, FlipAll.scalar, List.ofFn_succ]

theorem empty_preserved (y : FlipAll.Array α) (empty : y.shape.prod = 0) :
    derived y = y := by
  rw [derived_eq_native]
  apply FlipAll.Array.ext
  · rfl
  · have size : y.data.length = 0 := y.valid.trans empty
    have data : y.data = [] := List.length_eq_zero_iff.mp size
    simp [native, data]

-- Nonvacuous witnesses distinguish leading reversal from flat reversal.
example : (signedIota [2, -2]).data = [1, 0, 3, 2] := by decide

example : (signedIota [-2, -2]).data = [3, 2, 1, 0] := by decide

example : (derived (⟨[2, 2], [0, 1, 2, 3], rfl⟩ : FlipAll.Array Nat)).data =
    [2, 3, 0, 1] := by decide

example : (derived (⟨[2, 0, 3], [], rfl⟩ : FlipAll.Array Nat)).data = [] := by decide

example : (derived (FlipAll.scalar 7)).data = [7] := by decide

end ReverseLeading

#print axioms ReverseLeading.signedIndex_bound
#print axioms ReverseLeading.signedIndex_forward
#print axioms ReverseLeading.rowIndex_bound
#print axioms ReverseLeading.controls_product
#print axioms ReverseLeading.controls_index
#print axioms ReverseLeading.indexRavel_safe
#print axioms ReverseLeading.derived_eq_native
#print axioms ReverseLeading.derived_row
#print axioms ReverseLeading.rowIndex_involution
#print axioms ReverseLeading.native_involution
#print axioms ReverseLeading.derived_involution
#print axioms ReverseLeading.scalar_preserved
#print axioms ReverseLeading.empty_preserved
