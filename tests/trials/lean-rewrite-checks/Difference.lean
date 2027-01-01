import Init

/-!
Default-axis forward difference as `(behead op curtail) rank 1`.

The last-axis shape and index laws hold for any operation. Input storage
is a total reader, with separate bounds showing every used source position
lies in a flattened `rows × width` buffer. The native model follows
`numpy_arrays.mojo:_difference_values` with trailing product `inner = 1`.
The ranked model independently extracts each lane, removes its first/last
item, zips the results and concatenates the lanes in frame order.

For Int64 inputs the name retries with wrapping subtraction if any checked
difference overflows. The model assumes valid storage and representable
indices. It leaves allocation, diagnostics, floating point and compilation
to the implementation tests.
-/
namespace Difference

variable {α β : Type}

def behead (xs : List α) : List α := xs.tail

def curtail (xs : List α) : List α := xs.dropLast

theorem behead_eq_drop (xs : List α) : behead xs = xs.drop 1 := List.drop_one.symm

theorem curtail_eq_take (xs : List α) : curtail xs = xs.take (xs.length - 1) :=
  List.dropLast_eq_take

def adjacent (op : α → α → β) (xs : List α) : List β :=
  List.zipWith op (behead xs) (curtail xs)

@[simp] theorem adjacent_length (op : α → α → β) (xs : List α) :
    (adjacent op xs).length = xs.length - 1 := by
  simp [adjacent, behead, curtail]

/-- The operand order is next atom first, previous atom second. -/
theorem adjacent_at (op : α → α → β) (xs : List α) (i : Nat)
    (inside : i < xs.length - 1) :
    (adjacent op xs)[i]'(by simpa using inside) =
      op (xs[i + 1]'(by omega)) (xs[i]'(by omega)) := by
  simp [adjacent, behead, curtail, List.getElem_zipWith, List.getElem_tail,
    List.getElem_dropLast]

/-- One rank-1 cell, extracted from a flattened row-major buffer. -/
def lane (width row : Nat) (read : Nat → α) : List α :=
  (List.range width).map (fun col => read (width * row + col))

theorem lane_adjacent (op : α → α → β) (width row : Nat) (read : Nat → α) :
    adjacent op (lane width row read) =
      (List.range (width - 1)).map (fun col =>
        op (read (width * row + col + 1)) (read (width * row + col))) := by
  apply List.ext_getElem
  · simp [lane]
  · intro i hi hj
    have inside : i < (lane width row read).length - 1 := by simpa using hi
    rw [adjacent_at op _ _ inside]
    simp [lane, Nat.add_assoc]

/-- Apply `(behead op curtail)` to each last-axis cell, retaining frame order. -/
def ranked (op : α → α → β) (rows width : Nat) (read : Nat → α) : List β :=
  (List.range rows).flatMap (fun row => adjacent op (lane width row read))

/-- `_difference_values`: inner = 1, output_block = width - 1. -/
def source (width flat : Nat) : Nat :=
  flat + flat / (width - 1)

def native (op : α → α → β) (rows width : Nat) (read : Nat → α) : List β :=
  (List.range (rows * (width - 1))).map (fun flat =>
    op (read (source width flat + 1)) (read (source width flat)))

/-- This coordinate form requires only a valid output column, hence width ≥ 2. -/
theorem source_row (width row col : Nat) (column : col < width - 1) :
    source width ((width - 1) * row + col) = width * row + col := by
  have positive : 0 < width - 1 := by omega
  have width_eq : width = (width - 1) + 1 := by omega
  simp only [source, Nat.mul_add_div positive, Nat.div_eq_of_lt column, Nat.add_zero]
  have width_mul : width * row = (width - 1) * row + row := by
    calc
      width * row = ((width - 1) + 1) * row := congrArg (fun w => w * row) width_eq
      _ = (width - 1) * row + row := by rw [Nat.add_mul, Nat.one_mul]
  rw [width_mul]
  omega

/-- Decode the flat native source as row and column in the original buffer. -/
theorem source_coordinate (rows width flat : Nat)
    (inside : flat < rows * (width - 1)) :
    source width flat = width * (flat / (width - 1)) + flat % (width - 1) := by
  have positive : 0 < width - 1 := by
    by_cases h : width - 1 = 0
    · simp [h] at inside
    · omega
  have column := Nat.mod_lt flat positive
  have decomposition : (width - 1) * (flat / (width - 1)) + flat % (width - 1) = flat :=
    Nat.div_add_mod flat (width - 1)
  simpa only [decomposition] using source_row width (flat / (width - 1))
    (flat % (width - 1)) column

/-- Both reads are inside the input; neither crosses a lane boundary. -/
theorem source_bounds (rows width flat : Nat)
    (inside : flat < rows * (width - 1)) :
    source width flat < rows * width ∧ source width flat + 1 < rows * width := by
  have positive : 0 < width - 1 := by
    by_cases h : width - 1 = 0
    · simp [h] at inside
    · omega
  have row : flat / (width - 1) < rows :=
    (Nat.div_lt_iff_lt_mul positive).mpr (by simpa only [Nat.mul_comm] using inside)
  have column := Nat.mod_lt flat positive
  have row_bound := Nat.mul_le_mul_left width (show flat / (width - 1) + 1 ≤ rows by omega)
  rw [Nat.mul_add, Nat.mul_one, Nat.mul_comm width rows] at row_bound
  rw [source_coordinate rows width flat inside]
  omega

/-- Row-major flattening, including zero rows and zero-width lanes. -/
theorem chunks (width rows : Nat) :
    List.range (width * rows) =
      (List.range rows).flatMap (fun row =>
        (List.range width).map (fun col => width * row + col)) := by
  induction rows with
  | zero => simp
  | succ rows ih =>
    rw [Nat.mul_succ, List.range_add, ih, List.range_succ, List.flatMap_append]
    simp

/-- No algebraic law on op is required: the ordered operand pairs coincide. -/
theorem ranked_eq_native (op : α → α → β) (rows width : Nat) (read : Nat → α) :
    ranked op rows width read = native op rows width read := by
  unfold ranked native
  rw [Nat.mul_comm rows (width - 1), chunks]
  simp only [List.map_flatMap, List.map_map, Function.comp_def]
  apply congrArg (fun f : Nat → List β => (List.range rows).flatMap f)
  funext row
  rw [lane_adjacent]
  apply List.map_congr_left
  intro col column
  rw [source_row width row col (List.mem_range.mp column)]

theorem native_at (op : α → α → β) (rows width : Nat) (read : Nat → α)
    (flat : Nat) (inside : flat < rows * (width - 1)) :
    (native op rows width read)[flat]? =
      some (op (read (source width flat + 1)) (read (source width flat))) := by
  simp [native, inside]

theorem ranked_coordinate (op : α → α → β) (rows width : Nat) (read : Nat → α)
    (row col : Nat) (frame : row < rows) (column : col < width - 1) :
    (ranked op rows width read)[(width - 1) * row + col]? =
      some (op (read (width * row + col + 1)) (read (width * row + col))) := by
  have bound := Nat.mul_le_mul_left (width - 1) (show row + 1 ≤ rows by omega)
  rw [Nat.mul_succ, Nat.mul_comm (width - 1) rows] at bound
  rw [ranked_eq_native, native_at _ _ _ _ _ (by omega), source_row width row col column]

def listRead (xs : List α) (fill : α) (i : Nat) : α := (xs[i]?).getD fill

/-- Finite-buffer observation: the total-reader fallback is never used. -/
theorem native_list_at (op : α → α → β) (rows width : Nat) (xs : List α) (fill : α)
    (valid : xs.length = rows * width) (flat : Nat)
    (inside : flat < rows * (width - 1)) :
    (native op rows width (listRead xs fill))[flat]? = some
      (op (xs[source width flat + 1]'(by rw [valid]; exact (source_bounds _ _ _ inside).2))
        (xs[source width flat]'(by rw [valid]; exact (source_bounds _ _ _ inside).1))) := by
  rw [native_at _ _ _ _ _ inside]
  have bounds := source_bounds rows width flat inside
  have first : source width flat < xs.length := by omega
  have second : source width flat + 1 < xs.length := by omega
  simp [listRead, first, second]

def inputShape (frame : List Nat) (width : Nat) : List Nat := frame ++ [width]

def outputShape (frame : List Nat) (width : Nat) : List Nat := frame ++ [width - 1]

@[simp] theorem input_size (frame : List Nat) (width : Nat) :
    (inputShape frame width).prod = frame.prod * width := by
  simp [inputShape]

@[simp] theorem output_size (frame : List Nat) (width : Nat) :
    (outputShape frame width).prod = frame.prod * (width - 1) := by
  simp [outputShape]

theorem ranked_shape_size (op : α → α → β) (frame : List Nat)
    (width : Nat) (read : Nat → α) :
    (ranked op frame.prod width read).length = (outputShape frame width).prod := by
  rw [ranked_eq_native]
  simp [native]

theorem shape_source_bounds (frame : List Nat) (width flat : Nat)
    (inside : flat < (outputShape frame width).prod) :
    source width flat < (inputShape frame width).prod ∧
    source width flat + 1 < (inputShape frame width).prod := by
  simpa only [input_size] using source_bounds frame.prod width flat (by simpa using inside)

theorem empty_output (op : α → α → β) (rows width : Nat) (read : Nat → α)
    (empty : rows = 0 ∨ width ≤ 1) :
    ranked op rows width read = [] ∧ native op rows width read = [] := by
  have count : rows * (width - 1) = 0 := by rcases empty with h | h <;> simp_all
  rw [ranked_eq_native]
  simp [native, count]

/-- Boolean change is the same traversal with unequal in place of subtraction. -/
theorem boolean_change (rows width : Nat) (read : Nat → Bool) :
    ranked (fun next previous => next != previous) rows width read =
      native (fun next previous => next != previous) rows width read :=
  ranked_eq_native _ _ _ _

example : ranked (fun a b : Int => a - b) 2 3
    (fun i => ([1, 3, 6, 10, 15, 21][i]?).getD 0) = [2, 3, 5, 6] := by decide

example : ranked (fun a b : Bool => a != b) 2 3
    (fun i => ([false, true, true, true, false, true][i]?).getD false) =
      [true, false, true, true] := by decide

example : ranked (fun a b : Int => a - b) 3 0 (fun _ => 0) = [] := by decide
example : ranked (fun a b : Int => a - b) 3 1 (fun _ => 0) = [] := by decide

def checkedSub (left right : Int) : Option Int :=
  let result := left - right
  if -(2^63) ≤ result ∧ result < 2^63 then some result else none

def wrappingSub (left right : Int) : Int :=
  (BitVec.ofInt 64 left - BitVec.ofInt 64 right).toInt

def signedRange (value : Int) : Prop := -(2^63) ≤ value ∧ value < 2^63

instance (value : Int) : Decidable (signedRange value) :=
  inferInstanceAs (Decidable (-(2^63) ≤ value ∧ value < 2^63))

/-- On representable Int64 operands and difference, wrapping retains the exact result. -/
theorem wrapping_exact (left right : Int) (left_ok : signedRange left)
    (right_ok : signedRange right) (difference_ok : signedRange (left - right)) :
    wrappingSub left right = left - right := by
  unfold wrappingSub
  rw [BitVec.toInt_sub,
    BitVec.toInt_ofInt_eq_self (w := 64) (by decide) left_ok.1 left_ok.2,
    BitVec.toInt_ofInt_eq_self (w := 64) (by decide) right_ok.1 right_ok.2]
  simpa only [BitVec.toInt_ofInt] using
    (BitVec.toInt_ofInt_eq_self (w := 64) (n := left - right) (by decide)
      difference_ok.1 difference_ok.2)

/-- Exact condition for the checked and wrapping contracts to agree. -/
theorem checked_agrees_iff (left right : Int) (left_ok : signedRange left)
    (right_ok : signedRange right) :
    checkedSub left right = some (wrappingSub left right) ↔ signedRange (left - right) := by
  change (if signedRange (left - right) then some (left - right) else none) =
    some (wrappingSub left right) ↔ signedRange (left - right)
  by_cases difference_ok : signedRange (left - right)
  · simp [difference_ok, wrapping_exact left right left_ok right_ok difference_ok]
  · simp [difference_ok]

def collect : List (Option Int) → Option (List Int)
  | [] => some []
  | head :: rest => return (← head) :: (← collect rest)

/-- A checked pass either fails or returns exactly the wrapping results. -/
theorem collect_exact (pairs : List (Int × Int))
    (valid : ∀ pair ∈ pairs, signedRange pair.1 ∧ signedRange pair.2) :
    collect (pairs.map (fun p => checkedSub p.1 p.2)) = none ∨
    collect (pairs.map (fun p => checkedSub p.1 p.2)) =
      some (pairs.map (fun p => wrappingSub p.1 p.2)) := by
  induction pairs with
  | nil => exact Or.inr rfl
  | cons p ps ih =>
    have ok := valid p (by simp)
    by_cases fits : signedRange (p.1 - p.2)
    · have h := (checked_agrees_iff _ _ ok.1 ok.2).mpr fits
      rcases ih (fun q hq => valid q (by simp [hq])) with failed | exactTail
      · left
        simp [collect, h, failed]
      · right
        simp [collect, h, exactTail]
    · left
      have h : checkedSub p.1 p.2 = none := ite_eq_right fits
      simp [collect, h]

/-- An overflow anywhere causes a retry of the entire array. -/
theorem retry_exact (rows width : Nat) (read : Nat → Int)
    (valid : ∀ i < rows * width, signedRange (read i)) :
    (collect (ranked checkedSub rows width read)).getD (native wrappingSub rows width read) =
      native wrappingSub rows width read := by
  rw [ranked_eq_native]
  let pair := fun i => (read (source width i + 1), read (source width i))
  have pass := collect_exact ((List.range (rows * (width - 1))).map pair) (by
    intro p hp
    obtain ⟨i, hi, rfl⟩ := List.mem_map.mp hp
    have bounds := source_bounds rows width i (List.mem_range.mp hi)
    exact ⟨valid _ bounds.2, valid _ bounds.1⟩)
  simp only [List.map_map, Function.comp_def, pair] at pass
  unfold native
  rcases pass with failed | success
  · rw [failed]; rfl
  · rw [success]; rfl

theorem underflow :
    checkedSub (-9223372036854775808) 1 = none ∧
      wrappingSub (-9223372036854775808) 1 = 9223372036854775807 := by decide

theorem overflow :
    checkedSub 9223372036854775807 (-1) = none ∧
      wrappingSub 9223372036854775807 (-1) = -9223372036854775808 := by decide

end Difference

#print axioms Difference.adjacent_at
#print axioms Difference.behead_eq_drop
#print axioms Difference.curtail_eq_take
#print axioms Difference.adjacent_length
#print axioms Difference.lane_adjacent
#print axioms Difference.source_row
#print axioms Difference.source_coordinate
#print axioms Difference.source_bounds
#print axioms Difference.chunks
#print axioms Difference.ranked_eq_native
#print axioms Difference.native_at
#print axioms Difference.ranked_coordinate
#print axioms Difference.native_list_at
#print axioms Difference.input_size
#print axioms Difference.output_size
#print axioms Difference.ranked_shape_size
#print axioms Difference.shape_source_bounds
#print axioms Difference.empty_output
#print axioms Difference.boolean_change

#print axioms Difference.underflow
#print axioms Difference.overflow
#print axioms Difference.wrapping_exact
#print axioms Difference.checked_agrees_iff
#print axioms Difference.retry_exact
