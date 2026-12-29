import Init

/-!
Bounded value/shape model of the exact phrase
  shape reshape (reverse of ravel)
and `numpy_flip(y)` with its default (all axes) selection.

Source connection, inspected 2026-12-28:
* arrays.mojo:_Array.monad: ravel changes shape to [length]; reverse
  calls _rotate([], y, True), reflecting the first axis only. Thus reverse
  of ravel reflects the entire flat buffer, unlike reverse of y in general.
* arrays.mojo:_reshape appends the right argument's trailing dimensions
  and copies y.at(flat % y.length()). A ravel has no trailing dimensions;
  the saved original shape has exactly the same number of atoms.
* numpy_flip.mojo:_flip selects all axes, copies scalars/length < 2,
  and otherwise takes _flip_swap: _use_gather cannot select an all-axis
  run with inner > 1. _reverse merges every selected axis into one width
  equal to the shape product, inner = 1, and swaps l with width-1-l for
  l < width/2. swapIndex below describes that resulting permutation.

Domain: arbitrary element types and finite lists, with nonnegative axes
and data.length = shape.prod. [] is scalar shape (one atom); a zero
product has no atoms. Models use unbounded naturals. The Mojo connection
requires a valid owned Bool/Int64/Float64 noun, representable axes/products
and the native rank limit, with successful validation/allocation; these
checks and storage ownership
are not verified. No selected-axis, malformed-noun, evaluator/compiler,
loop execution, floating-point conversion, or performance claim is made.
The proof certifies the specified index mapping and exact-size reshape,
not a refinement proof of the Mojo imperative loops.
-/
namespace FlipAll

-- Index permutation of the disjoint symmetric swaps in the all-axis run.
def swapIndex (n i : Nat) : Nat :=
  if i < n / 2 then n - 1 - i
  else if n - 1 - i < n / 2 then n - 1 - i
  else i

theorem swapIndex_eq (n i : Nat) (inside : i < n) :
    swapIndex n i = n - 1 - i := by
  unfold swapIndex
  split
  · rfl
  · split
    · rfl
    · omega

-- Reflect a row-major coordinate independently along every axis.
def axisIndex : List Nat → Nat → Nat
  | [], _ => 0
  | d :: ds, i => ds.prod * (d - 1 - i / ds.prod) + axisIndex ds (i % ds.prod)

theorem reflected_digit (d p i : Nat) (positive : 0 < p) (inside : i < d * p) :
    p * (d - 1 - i / p) + (p - 1 - i % p) = d * p - 1 - i := by
  have digit : i / p < d := (Nat.div_lt_iff_lt_mul positive).mpr inside
  have remainder := Nat.mod_lt i positive
  have decomposition := Nat.mod_add_div i p
  have digits : d - 1 - i / p + (i / p + 1) = d := by omega
  have whole := congrArg (fun k => p * k) digits
  simp only [Nat.mul_add, Nat.mul_one] at whole
  rw [Nat.mul_comm p d] at whole
  omega

theorem axisIndex_eq (ds : List Nat) (i : Nat) (inside : i < ds.prod) :
    axisIndex ds i = ds.prod - 1 - i := by
  induction ds generalizing i with
  | nil => simp [axisIndex] at *
  | cons d ds ih =>
    have positive : 0 < ds.prod := by
      by_cases zero : ds.prod = 0
      · simp [zero] at inside
      · omega
    have rest : i % ds.prod < ds.prod := Nat.mod_lt _ positive
    rw [axisIndex, ih _ rest, List.prod_cons]
    exact reflected_digit d ds.prod i positive (by simpa using inside)

structure Array (α : Type) where
  shape : List Nat
  data : List α
  valid : data.length = shape.prod

variable {α : Type}

-- Native all-axis run, represented by its final source-index permutation.
def nativeData (xs : List α) : List α :=
  List.ofFn fun i : Fin xs.length =>
    xs[swapIndex xs.length i.val]'(by rw [swapIndex_eq _ _ i.isLt]; omega)

theorem nativeData_eq_reverse (xs : List α) : nativeData xs = xs.reverse := by
  apply List.ext_getElem
  · simp [nativeData]
  · intro i hi hj
    simp only [nativeData, List.getElem_ofFn, swapIndex_eq _ _ (by simpa [nativeData] using hi)]
    exact (List.getElem_reverse hj).symm

def native (y : Array α) : Array α :=
  ⟨y.shape, nativeData y.data, by simpa [nativeData] using y.valid⟩

-- Exact-size restriction of _reshape's flat % length copy. An empty
-- output instantiates no Fin index, so no modulo lookup is performed.
def reshapeExact (shape : List Nat) (xs : List α) (same : xs.length = shape.prod) :
    Array α :=
  ⟨shape, List.ofFn (fun i : Fin shape.prod =>
    xs[i.val % xs.length]'(by
      have hi : i.val < xs.length := by omega
      exact Nat.mod_lt _ (by omega))), by simp⟩

theorem reshapeExact_data (shape : List Nat) (xs : List α)
    (same : xs.length = shape.prod) : (reshapeExact shape xs same).data = xs := by
  apply List.ext_getElem
  · simp [reshapeExact, same]
  · intro i hi hj
    simp only [reshapeExact, List.getElem_ofFn, Nat.mod_eq_of_lt hj]

-- Ravel preserves order; its shape [length] has an empty tail. Applying
-- first-axis reverse therefore supplies xs.reverse to the saved shape.
def derived (y : Array α) : Array α :=
  reshapeExact (y.shape ++ [y.data.length].tail) y.data.reverse (by simpa using y.valid)

theorem derived_shape (y : Array α) : (derived y).shape = y.shape := by
  simp [derived, reshapeExact]

theorem derived_data (y : Array α) : (derived y).data = y.data.reverse := by
  exact reshapeExact_data _ _ _

theorem Array.ext {x y : Array α} (hs : x.shape = y.shape) (hd : x.data = y.data) :
    x = y := by
  cases x
  cases y
  simp_all

theorem derived_eq_native (y : Array α) : derived y = native y := by
  apply Array.ext
  · exact derived_shape y
  · change (derived y).data = nativeData y.data
    rw [derived_data, nativeData_eq_reverse]

-- Elementwise link to independent reflection of every row-major digit.
theorem all_axes_observation (y : Array α) (i : Nat) (inside : i < y.data.length) :
    (derived y).data[i]? = y.data[axisIndex y.shape i]? := by
  rw [derived_data, List.getElem?_reverse inside,
    axisIndex_eq _ _ (by rw [← y.valid]; exact inside), ← y.valid]

theorem shape_and_length (y : Array α) :
    (derived y).shape = y.shape ∧ (derived y).data.length = y.data.length := by
  simp [derived_shape, derived_data]

def scalar (a : α) : Array α := ⟨[], [a], rfl⟩

theorem scalar_preserved (a : α) : derived (scalar a) = scalar a := by
  rw [derived_eq_native]
  simp [native, nativeData_eq_reverse, scalar]

theorem empty_preserved (y : Array α) (emptyShape : y.shape.prod = 0) :
    (derived y).shape = y.shape ∧ (derived y).data = [] := by
  have emptyData : y.data = [] := List.length_eq_zero_iff.mp (y.valid.trans emptyShape)
  simp [derived_shape, derived_data, emptyData]

end FlipAll

#print axioms FlipAll.swapIndex_eq
#print axioms FlipAll.reflected_digit
#print axioms FlipAll.axisIndex_eq
#print axioms FlipAll.nativeData_eq_reverse
#print axioms FlipAll.reshapeExact_data
#print axioms FlipAll.derived_shape
#print axioms FlipAll.derived_data
#print axioms FlipAll.Array.ext
#print axioms FlipAll.derived_eq_native
#print axioms FlipAll.all_axes_observation
#print axioms FlipAll.shape_and_length
#print axioms FlipAll.scalar_preserved
#print axioms FlipAll.empty_preserved
