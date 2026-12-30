import JoinShape
import StructuralBodies

/-!
Companion law for the dyadic phrase
`append bind ((((reshape bind 1) of (0 bind less) of tally of shape) append shape) reshape ravel)`.

In arrays.mojo, _as_item copies a scalar and calls _itemize on an array.
In the phrase, 0 < rank gives the length of a new vector. Reshaping
the scalar 1 to this length yields [] or [1]. The outer reshapeExact
models the modulo-index copy, including an empty result.

JoinShape connects padded takes to the native append index decoder.
This proof assumes valid arrays with natural-number axes and a shared
atom type and fill. It leaves parsing, evaluation in Mojo, dtype promotion,
storage, machine limits and exceptions outside the model.
-/
namespace DyadicLaminate
open FlipAll

variable {α : Type}

-- The shape vector always has rank one, including when it is empty.
def hasAxes (shape : List Nat) : Bool := decide (0 < shape.length)

-- Each output index selects the sole input atom (index modulo one).
def leadingAxis (shape : List Nat) : List Nat :=
  List.ofFn fun _ : Fin (hasAxes shape).toNat => 1

def phraseShape (shape : List Nat) : List Nat := leadingAxis shape ++ shape

theorem leadingAxis_eq (shape : List Nat) :
    leadingAxis shape = if shape.isEmpty then [] else [1] := by
  cases shape <;> rfl

theorem phraseShape_eq (shape : List Nat) :
    phraseShape shape = if shape.isEmpty then shape else 1 :: shape := by
  cases shape <;> simp [phraseShape, leadingAxis_eq]

theorem phraseShape_product (shape : List Nat) : (phraseShape shape).prod = shape.prod := by
  rw [phraseShape_eq]
  cases shape <;> simp

-- This is the actual native branch: scalar extension is deferred to append.
def nativeItem (y : FlipAll.Array α) : FlipAll.Array α :=
  if y.shape.isEmpty then y else StructuralBodies.nativeLaminate y

-- The reference still performs the ravel and exact-size modulo reshape.
def phraseItem (y : FlipAll.Array α) : FlipAll.Array α :=
  let flat := StructuralBodies.ravel y
  reshapeExact (phraseShape y.shape ++ flat.shape.tail) flat.data
    (by simpa [flat, StructuralBodies.ravel, phraseShape_product] using y.valid)

theorem phraseItem_shape (y : FlipAll.Array α) : (phraseItem y).shape = phraseShape y.shape := by
  simp [phraseItem, reshapeExact, StructuralBodies.ravel]

theorem phraseItem_data (y : FlipAll.Array α) : (phraseItem y).data = y.data := by
  simp only [phraseItem, reshapeExact_data, StructuralBodies.ravel]

-- The modulo copies preserve the data and conditional shape.
theorem item_preparation (y : FlipAll.Array α) : nativeItem y = phraseItem y := by
  apply FlipAll.Array.ext
  · rw [phraseItem_shape, phraseShape_eq]
    unfold nativeItem
    split
    · rfl
    · rfl
  · rw [phraseItem_data]
    unfold nativeItem
    split <;> rfl

@[simp] theorem nativeItem_shape (y : FlipAll.Array α) :
    (nativeItem y).shape = if y.shape.isEmpty then y.shape else 1 :: y.shape := by
  rw [item_preparation, phraseItem_shape, phraseShape_eq]

@[simp] theorem nativeItem_data (y : FlipAll.Array α) : (nativeItem y).data = y.data := by
  rw [item_preparation, phraseItem_data]

-- An arbitrary fallback makes reads total; the source arrays remain valid.
def atom (fill : α) (y : FlipAll.Array α) (i : Nat) : α := y.data[i]?.getD fill

-- The native append index loop, applied after native item preparation.
def nativeData (fill : α) (x y : FlipAll.Array α) : List α :=
  let l := nativeItem x
  let r := nativeItem y
  JoinShape.appended l.shape r.shape (atom fill l) (atom fill r) fill

-- The phrase's two prepared operands, joined by independent padding.
-- JoinShape.joined_eq is the existing implementation connection for append.
def phraseData (fill : α) (x y : FlipAll.Array α) : List α :=
  let l := phraseItem x
  let r := phraseItem y
  JoinShape.joined l.shape r.shape (atom fill l) (atom fill r) fill

-- Arbitrary shapes/data; there is no positive-axis or positive-size premise.
theorem laminate_data_eq (fill : α) (x y : FlipAll.Array α) :
    nativeData fill x y = phraseData fill x y := by
  simp only [nativeData, phraseData, item_preparation]
  exact (JoinShape.joined_eq _ _ _ _ _).symm

theorem laminate_shape_eq (x y : FlipAll.Array α) :
    JoinShape.shape (nativeItem x).shape (nativeItem y).shape =
      JoinShape.shape (phraseItem x).shape (phraseItem y).shape := by
  rw [item_preparation, item_preparation]

theorem laminate_valid (fill : α) (x y : FlipAll.Array α) :
    (nativeData fill x y).length =
      (JoinShape.shape (nativeItem x).shape (nativeItem y).shape).prod := by
  rw [laminate_data_eq, laminate_shape_eq]
  exact JoinShape.joined_length _ _ _ _ _

-- Nonvacuous boundaries and the reason the scalar branch is necessary.
theorem scalar_preparation (a : α) : nativeItem (scalar a) = scalar a := rfl

theorem scalar_scalar (a b fill : α) :
    nativeData fill (scalar a) (scalar b) = [a, b] := rfl

theorem scalar_scalar_shape (a b : α) :
    JoinShape.shape (nativeItem (scalar a)).shape (nativeItem (scalar b)).shape = [2] := rfl

def matrix : FlipAll.Array Nat := ⟨[2, 2], [1, 2, 3, 4], rfl⟩

theorem scalar_matrix : nativeData 0 (scalar 7) matrix =
    [7, 7, 7, 7, 1, 2, 3, 4] := rfl

-- Unconditionally adding the axis turns the scalar into an ordinary source:
-- its missing cells fill, whereas `_as_item` must extend the scalar atom.
theorem unconditional_itemize_fills :
    JoinShape.appended [1] [1, 2, 2]
      (atom 0 (StructuralBodies.nativeLaminate (scalar 7))) (atom 0 matrix) 0 =
        [7, 0, 0, 0, 1, 2, 3, 4] := rfl

theorem unconditional_itemize_differs :
    nativeData 0 (scalar 7) matrix ≠
      JoinShape.appended [1] [1, 2, 2]
        (atom 0 (StructuralBodies.nativeLaminate (scalar 7))) (atom 0 matrix) 0 := by
  decide

theorem zero_axis :
    nativeData 0 (scalar 9) (⟨[2, 0, 3], [], rfl⟩ : FlipAll.Array Nat) = [] := rfl

theorem zero_axis_shape :
    JoinShape.shape (nativeItem (scalar 9)).shape
      (nativeItem (⟨[2, 0, 3], [], rfl⟩ : FlipAll.Array Nat)).shape = [2, 2, 0, 3] := rfl

end DyadicLaminate

#print axioms DyadicLaminate.leadingAxis_eq
#print axioms DyadicLaminate.phraseShape_eq
#print axioms DyadicLaminate.phraseShape_product
#print axioms DyadicLaminate.phraseItem_shape
#print axioms DyadicLaminate.phraseItem_data
#print axioms DyadicLaminate.item_preparation
#print axioms DyadicLaminate.laminate_data_eq
#print axioms DyadicLaminate.laminate_shape_eq
#print axioms DyadicLaminate.laminate_valid
#print axioms DyadicLaminate.scalar_preparation
#print axioms DyadicLaminate.scalar_scalar
#print axioms DyadicLaminate.scalar_scalar_shape
#print axioms DyadicLaminate.scalar_matrix
#print axioms DyadicLaminate.unconditional_itemize_fills
#print axioms DyadicLaminate.unconditional_itemize_differs
#print axioms DyadicLaminate.zero_axis
#print axioms DyadicLaminate.zero_axis_shape
