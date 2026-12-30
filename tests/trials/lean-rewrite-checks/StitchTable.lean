import Init

/-!
Model of monadic stitch/table and the authored phrase
  (tally append ((times insert) of behead of shape)) reshape ravel

Source correspondence
* src/mojj/arrays.mojo:570-582: shape returns dims, ravel changes shape to
  [length], and stitch returns [1,1] for a scalar, otherwise
  [dims[0], shape_size(tail(dims))], retaining the atom buffer.
* arrays.mojo:85-95: reshape appends its right argument's trailing shape
  and copies atoms at flat % length. A ravel has an empty trailing shape.
* arrays.mojo:601-602: tally is one for a scalar, otherwise dims[0].
* src/mojj/nouns.mojo:336-354: shape_size first rejects negative axes,
  then returns zero if ANY axis is zero, before multiplying other axes.
* src/mojj/verbs.mojo:661-707: insertion is a right fold, with identity
  only on an empty list. Times' integer identity is one (328-333).
* src/mojj/_verb_base.mojo:118-122: integer multiplication rejects
  mathematical products outside the signed 64-bit range.

The first part proves shape and exact atom-order equality for a pure
natural-number shape model with data.length = shape.prod. It includes
scalars, vectors and all zero-product shapes. It does not verify Mojo
storage, mutable loops, parsing, dtype, allocation, rank limits, or the
translation from source code to this model.

The second part explicitly models the checked right fold. The condition
that every nonempty trailing suffix product fits Int64 is sufficient for
the phrase to compute the native table shape. For positive trailing axes,
a representable total trailing product implies that condition.
The valid empty shape [1,0,2^62,2] violates that condition. Native
shape_size returns zero for the trailing axes. The phrase overflows on
2^62 * 2 before reaching zero. Reusing the native check for empty inputs
restores agreement for every shape with a representable atom count.
-/
namespace StitchTable

structure Array (α : Type) where
  shape : List Nat
  data : List α
  valid : data.length = shape.prod

variable {α : Type}

def tally (shape : List Nat) : Nat := shape.headD 1

def tableShape : List Nat → List Nat
  | [] => [1, 1]
  | d :: ds => [d, ds.prod]

def phraseShape (shape : List Nat) : List Nat :=
  [tally shape] ++ [shape.tail.prod]

theorem phraseShape_eq_tableShape (shape : List Nat) :
    phraseShape shape = tableShape shape := by
  cases shape <;> simp [phraseShape, tableShape, tally]

theorem tableShape_prod (shape : List Nat) :
    (tableShape shape).prod = shape.prod := by
  cases shape <;> simp [tableShape]

def native (y : Array α) : Array α :=
  ⟨tableShape y.shape, y.data, by rw [tableShape_prod]; exact y.valid⟩

-- _reshape's exact-size flat % length copy. Empty results perform no
-- indexing: there is no Fin 0 value, so no division by zero is needed.
def reshapeExact (shape : List Nat) (xs : List α)
    (same : xs.length = shape.prod) : Array α :=
  ⟨shape, List.ofFn (fun i : Fin shape.prod =>
    xs[i.val % xs.length]'(by
      have inside : i.val < xs.length := by omega
      exact Nat.mod_lt _ (by omega))), by simp⟩

theorem reshapeExact_data (shape : List Nat) (xs : List α)
    (same : xs.length = shape.prod) :
    (reshapeExact shape xs same).data = xs := by
  apply List.ext_getElem
  · simp [reshapeExact, same]
  · intro i _ hj
    simp only [reshapeExact, List.getElem_ofFn, Nat.mod_eq_of_lt hj]

def derived (y : Array α) : Array α :=
  reshapeExact (phraseShape y.shape ++ [y.data.length].tail) y.data (by
    simpa [phraseShape_eq_tableShape, tableShape_prod] using y.valid)

theorem derived_shape (y : Array α) : (derived y).shape = (native y).shape := by
  simp [derived, native, reshapeExact, phraseShape_eq_tableShape]

theorem derived_data (y : Array α) : (derived y).data = (native y).data := by
  exact reshapeExact_data _ _ _

theorem derived_eq_native (y : Array α) : derived y = native y := by
  have hs := derived_shape y
  have hd := derived_data y
  cases heq : derived y with
  | mk sh xs hv =>
    cases hne : native y with
    | mk sh' xs' hv' =>
      simp only [heq, hne] at hs hd
      cases hs
      cases hd
      rfl

-- Checked nonnegative multiplication has the same result/range guard as
-- Int64 multiplication on validated, nonnegative dimension values.
def checkedMul (cap x y : Nat) : Option Nat :=
  if x * y ≤ cap then some (x * y) else none

-- The singleton branch mirrors Insert: it does not multiply by identity.
def checkedInsert (cap : Nat) : List Nat → Option Nat
  | [] => some 1
  | [x] => some x
  | x :: y :: ys => (checkedInsert cap (y :: ys)).bind (checkedMul cap x)

def suffixSafe (cap : Nat) : List Nat → Prop
  | [] => True
  | x :: xs => (x :: xs).prod ≤ cap ∧ suffixSafe cap xs

theorem checkedInsert_eq_prod_of_suffixSafe (cap : Nat) (xs : List Nat)
    (safe : suffixSafe cap xs) : checkedInsert cap xs = some xs.prod := by
  induction xs with
  | nil => simp [checkedInsert]
  | cons x xs ih =>
    cases xs with
    | nil => simp [checkedInsert]
    | cons y ys =>
      have tail := ih safe.2
      have bound : x * (y :: ys).prod ≤ cap := safe.1
      change (checkedInsert cap (y :: ys)).bind (checkedMul cap x) = _
      rw [tail]
      simpa [checkedMul] using bound

def checkedPhraseShape (cap : Nat) (shape : List Nat) : Option (List Nat) :=
  (checkedInsert cap shape.tail).map (fun width => [tally shape, width])

theorem checkedPhraseShape_eq_of_suffixSafe (cap : Nat) (shape : List Nat)
    (safe : suffixSafe cap shape.tail) :
    checkedPhraseShape cap shape = some (tableShape shape) := by
  simp [checkedPhraseShape, checkedInsert_eq_prod_of_suffixSafe cap _ safe,
    ← phraseShape_eq_tableShape, phraseShape]

theorem suffixSafe_of_positive_product (cap : Nat) (xs : List Nat)
    (positive : ∀ x ∈ xs, 0 < x) (bound : xs.prod ≤ cap) :
    suffixSafe cap xs := by
  induction xs with
  | nil => trivial
  | cons x xs ih =>
    constructor
    · exact bound
    · apply ih (fun y hy => positive y (by simp [hy]))
      have hx : 1 ≤ x := positive x (by simp)
      have le := Nat.mul_le_mul_right xs.prod hx
      have tailBound : xs.prod ≤ x * xs.prod := by simpa using le
      exact Nat.le_trans tailBound bound

-- A mathematical model of shape_size's zero prepass and checked product.
-- On nonnegative dimensions a nonzero product fits iff its positive
-- prefixes fit; zero dimensions bypass the multiplication loop entirely.
def shapeSize (cap : Nat) (shape : List Nat) : Option Nat :=
  if 0 ∈ shape then some 0
  else if shape.prod ≤ cap then some shape.prod else none

def nativeCheckedShape (cap : Nat) : List Nat → Option (List Nat)
  | [] => some [1, 1]
  | d :: ds => (shapeSize cap ds).map (fun width => [d, width])

theorem positive_axes (shape : List Nat) (nonempty : shape.prod ≠ 0) :
    ∀ x ∈ shape, 0 < x := by
  induction shape with
  | nil => simp
  | cons d ds ih =>
    simp only [ne_eq, List.prod_cons, Nat.mul_eq_zero, not_or] at nonempty
    intro x hx
    rcases List.mem_cons.mp hx with h | h
    · exact h.symm ▸ Nat.pos_of_ne_zero nonempty.1
    · exact ih nonempty.2 x h

-- Empty nouns reuse the native zero-aware width check. In particular,
-- [0, cap, 2] must still report overflow when the row count is zero.
def guarded (cap : Nat) (shape : List Nat) : Option (List Nat) :=
  if shape.prod = 0 then nativeCheckedShape cap shape
  else checkedPhraseShape cap shape

theorem guarded_eq_native (cap : Nat) (shape : List Nat) (fits : shape.prod ≤ cap) :
    guarded cap shape = nativeCheckedShape cap shape := by
  unfold guarded
  split
  · rfl
  next nonempty =>
    rw [checkedPhraseShape_eq_of_suffixSafe]
    · cases shape with
      | nil => rfl
      | cons d ds =>
        have positive := positive_axes (d :: ds) nonempty
        have noZero : 0 ∉ ds := fun h => Nat.lt_irrefl 0 (positive 0 (by simp [h]))
        have hd : 1 ≤ d := positive d (by simp)
        have bound : ds.prod ≤ cap :=
          Nat.le_trans (by simpa using Nat.mul_le_mul_right ds.prod hd : ds.prod ≤ d * ds.prod) fits
        simp [nativeCheckedShape, shapeSize, noZero, bound, tableShape]
    · have safe := suffixSafe_of_positive_product cap shape (positive_axes shape nonempty) fits
      cases shape with
      | nil => trivial
      | cons d ds => exact safe.2

def int64Max : Nat := 2 ^ 63 - 1
def overflowShape : List Nat := [1, 0, 2 ^ 62, 2]

theorem overflowShape_axes_fit :
    ∀ d ∈ overflowShape, d ≤ int64Max := by
  simp [overflowShape, int64Max]

theorem overflowShape_empty : overflowShape.prod = 0 := by
  decide

theorem native_zero_width :
    shapeSize int64Max overflowShape.tail = some 0 := by
  decide

theorem native_table_zero_shape : tableShape overflowShape = [1, 0] := by
  decide

theorem checked_phrase_overflows :
    checkedPhraseShape int64Max overflowShape = none := by
  decide

theorem zero_axis_does_not_erase_checked_overflow :
    nativeCheckedShape int64Max overflowShape = some [1, 0] ∧
    checkedPhraseShape int64Max overflowShape = none := by
  constructor
  · decide
  · exact checked_phrase_overflows

end StitchTable

#print axioms StitchTable.phraseShape_eq_tableShape
#print axioms StitchTable.tableShape_prod
#print axioms StitchTable.reshapeExact_data
#print axioms StitchTable.derived_shape
#print axioms StitchTable.derived_data
#print axioms StitchTable.derived_eq_native
#print axioms StitchTable.checkedInsert_eq_prod_of_suffixSafe
#print axioms StitchTable.checkedPhraseShape_eq_of_suffixSafe
#print axioms StitchTable.suffixSafe_of_positive_product
#print axioms StitchTable.positive_axes
#print axioms StitchTable.guarded_eq_native
#print axioms StitchTable.overflowShape_axes_fit
#print axioms StitchTable.overflowShape_empty
#print axioms StitchTable.native_zero_width
#print axioms StitchTable.native_table_zero_shape
#print axioms StitchTable.checked_phrase_overflows
#print axioms StitchTable.zero_axis_does_not_erase_checked_overflow
