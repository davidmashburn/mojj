import SliceOffsets

/-!
One region of an append, after rank alignment. The two sides have a
common padded item shape. The native index loop uses the *combined*
leading extent even while copying just one side from local position zero.
The construction instead pads each side separately before concatenation.
Axes are fastest first, as in SliceOffsets.
-/
namespace JoinRegion
open SliceRows SliceOffsets

-- The native decoder stops at the first digit outside the input.
-- Otherwise accumulate the source address with the *input* strides.
structure Dim where
  input : Nat
  output : Nat

def request (d : Dim) : Request := ⟨d.input, d.output⟩

def sourceIndex : List Dim → Nat → Nat → Nat → Option Nat
  | [], _, _, start => some start
  | d :: ds, flat, stride, start =>
    let j := flat % d.output
    if d.input ≤ j then none
    else sourceIndex ds (flat / d.output) (stride * d.input) (start + stride * j)

theorem shift_zero (d : Dim) (j : Nat) :
    shift (axis (request d)) j = if d.input ≤ j then none else some j := by
  have hn : ¬(d.output : Int) < 0 := by omega
  simp [axis, request, takeAxis, shift, hn]
  split <;> split <;> first | rfl | omega

theorem sourceIndex_eq (ds : List Dim) (flat stride start : Nat) :
    sourceIndex ds flat stride start =
    loop ((ds.map request).map axis) flat stride start := by
  induction ds generalizing flat stride start with
  | nil => rfl
  | cons d ds ih =>
    rw [sourceIndex, List.map_cons, List.map_cons, loop]
    rw [shift_zero]
    change (if d.input ≤ flat % d.output then _ else _) =
      ((if d.input ≤ flat % d.output then none else some (flat % d.output)) : Option Nat).bind _
    split
    · rfl
    · exact ih _ _ _

def cells (ds : List Dim) := (ds.map Dim.output).prod

-- The leading output radix is immaterial within the local region.
theorem leading_radix (ds : List Dim) (rows total flat stride start : Nat)
    (fits : rows ≤ total) (valid : flat < cells ds * rows) :
    sourceIndex (ds ++ [Dim.mk rows total]) flat stride start =
    sourceIndex (ds ++ [Dim.mk rows rows]) flat stride start := by
  induction ds generalizing flat stride start with
  | nil =>
    have h : flat < rows := by simpa [cells] using valid
    simp [sourceIndex, Nat.mod_eq_of_lt h, Nat.mod_eq_of_lt (Nat.lt_of_lt_of_le h fits)]
  | cons d ds ih =>
    change flat < (d.output * cells ds) * rows at valid
    rw [Nat.mul_assoc, Nat.mul_comm d.output] at valid
    have pos : 0 < d.output := by
      by_cases hz : d.output = 0
      · simp [hz] at valid
      · omega
    rw [List.cons_append, List.cons_append, sourceIndex, sourceIndex]
    split
    · rfl
    · exact ih _ _ _ ((Nat.div_lt_iff_lt_mul pos).mpr valid)

variable {α : Type}

-- A scalar supplies the same atom to the entire region. Otherwise
-- take the local row count and the shared, padded item dimensions.
def padded (source : Nat → α) (fill : α) (scalar : Bool)
    (ds : List Dim) (rows : Nat) : List α :=
  if scalar then List.replicate (cells ds * rows) (source 0)
  else select source fill ((ds ++ [Dim.mk rows rows]).map request)

def native (source : Nat → α) (fill : α) (scalar : Bool)
    (ds : List Dim) (rows total : Nat) : List α :=
  (List.range (cells ds * rows)).map fun flat =>
    if scalar then source 0
    else ((sourceIndex (ds ++ [Dim.mk rows total]) flat 1 0).map source).getD fill

theorem output_shape (ds : List Dim) :
    ((ds.map request).map axis).map Axis.output = ds.map Dim.output := by
  simp [List.map_map, Function.comp_def, axis, request, takeAxis]

theorem padded_eq (source : Nat → α) (fill : α) (scalar : Bool)
    (ds : List Dim) (rows total : Nat) (fits : rows ≤ total) :
    padded source fill scalar ds rows = native source fill scalar ds rows total := by
  cases scalar with
  | true => simp [padded, native, List.map_const']
  | false =>
    simp only [padded, native, Bool.false_eq_true, ↓reduceIte, select, offsets_eq, output_shape]
    simp only [
      List.map_append, List.map_cons, List.map_nil, List.prod_append,
      List.prod_cons, List.prod_nil, Nat.mul_one, List.map_map, Function.comp_def, cells]
    apply List.map_congr_left
    intro flat h
    rw [leading_radix ds rows total flat 1 0 fits (List.mem_range.mp h), sourceIndex_eq,
        loop_eq]
    simp [Function.comp_def]

theorem padded_length (source : Nat → α) (fill : α) (scalar : Bool)
    (ds : List Dim) (rows : Nat) :
    (padded source fill scalar ds rows).length = cells ds * rows := by
  rw [padded_eq source fill scalar ds rows rows (Nat.le_refl _)]
  simp [native]

end JoinRegion

#print axioms JoinRegion.shift_zero
#print axioms JoinRegion.sourceIndex_eq
#print axioms JoinRegion.leading_radix
#print axioms JoinRegion.output_shape
#print axioms JoinRegion.padded_eq
#print axioms JoinRegion.padded_length
