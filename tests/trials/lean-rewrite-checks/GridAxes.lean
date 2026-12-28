import RotateBits
import RowMajor

/-!
For signed iota and rotation, compare the ordered Cartesian sum of
stride contributions with decoding a row-major position. Axes are in
outermost-first order. Extents and shifts have already been validated.
-/

namespace GridAxes
open RotateBits

inductive Action where
  | forward
  | mirror
  | turn (word : Word)

structure Axis where
  extent : Nat
  action : Action

def size : List Axis → Nat
  | [] => 1
  | a :: rest => size rest * a.extent

def contributions (a : Axis) (stride : Nat) : List Nat :=
  let xs := (List.range a.extent).map (stride * ·)
  match a.action with
  | .forward => xs
  | .mirror => xs.reverse
  | .turn w =>
    let shift := shiftBits a.extent w.msb (magnitudeBits w)
    xs.drop shift ++ xs.take shift

def coordinate (a : Axis) (i : Nat) : Nat :=
  match a.action with
  | .forward => i
  | .mirror => a.extent - 1 - i
  | .turn w => wrap a.extent (nativeShift a.extent w.toInt) i

theorem rotated_at (xs : List Nat) (s j : Nat) (hs : s < xs.length) (hj : j < xs.length) :
    (xs.drop s ++ xs.take s)[j]? = xs[wrap xs.length s j]? := by
  rw [List.getElem?_append, List.length_drop, wrap]
  split
  · rename_i h
    rw [ite_eq_right (by omega), List.getElem?_drop, Nat.add_comm]
  · rw [ite_eq_left (by omega), List.getElem?_take, ite_eq_left (by omega)]

theorem contributions_length (a : Axis) (stride : Nat) :
    (contributions a stride).length = a.extent := by
  unfold contributions
  split <;> simp <;> omega

theorem contributions_at (a : Axis) (stride j : Nat) (hj : j < a.extent) :
    (contributions a stride)[j]? = some (stride * coordinate a j) := by
  simp only [contributions, coordinate]
  cases a.action with
  | forward => rw [List.getElem?_map, List.getElem?_range hj]; rfl
  | mirror =>
    rw [List.getElem?_reverse (by simpa), List.length_map, List.length_range,
        List.getElem?_map, List.getElem?_range (by omega)]
    rfl
  | turn w =>
    dsimp only
    have hn : 0 < a.extent := by omega
    have hs := nativeShift_lt a.extent hn w.toInt
    rw [shiftBits_word _ hn, rotated_at _ _ _ (by simpa) (by simpa),
      List.length_map, List.length_range, List.getElem?_map,
      List.getElem?_range (wrap_spec hs hj).2]
    rfl

theorem contributions_eq (a : Axis) (stride : Nat) :
    contributions a stride = (List.range a.extent).map (fun i => stride * coordinate a i) := by
  apply List.ext_getElem?
  intro i
  by_cases h : i < a.extent
  · rw [contributions_at a stride i h, List.getElem?_map, List.getElem?_range h]
    rfl
  · rw [List.getElem?_eq_none (by rw [contributions_length]; omega),
        List.getElem?_eq_none (by simp; omega)]

theorem contributions_perm (a : Axis) (stride : Nat) :
    (contributions a stride).Perm ((List.range a.extent).map (stride * ·)) := by
  unfold contributions
  split
  · exact List.Perm.refl _
  · exact List.reverse_perm _
  · exact List.perm_append_comm.trans (List.Perm.of_eq (List.take_append_drop _ _))

def offsets : List Axis → List Nat
  | [] => [0]
  | a :: rest =>
    (contributions a (size rest)).flatMap (fun base => (offsets rest).map (base + ·))

def address : List Axis → Nat → Nat
  | [], _ => 0
  | a :: rest, flat =>
    size rest * coordinate a (flat / size rest) + address rest (flat % size rest)

theorem offsets_eq (axes : List Axis) :
    offsets axes = (List.range (size axes)).map (address axes) := by
  induction axes with
  | nil => rfl
  | cons a rest ih =>
    rw [offsets, contributions_eq, ih, size, RowMajor.chunks, List.map_flatMap,
        List.flatMap_map, List.flatMap_def, List.flatMap_def]
    apply congrArg List.flatten
    apply List.map_congr_left
    intro i _
    rw [List.map_map, List.map_map]
    apply List.map_congr_left
    intro j hj
    have h := List.mem_range.mp hj
    have pos : 0 < size rest := by omega
    simp only [Function.comp_apply, address, Nat.mul_add_mod, Nat.mul_add_div pos,
      Nat.div_eq_of_lt h, Nat.mod_eq_of_lt h, Nat.add_zero]

theorem map_rows (rows : List Nat) (xs ys : List Nat) (p : xs.Perm ys) :
    (rows.flatMap fun base => xs.map (base + ·)).Perm
      (rows.flatMap fun base => ys.map (base + ·)) := by
  induction rows with
  | nil => exact List.Perm.refl _
  | cons head tail ih =>
    rw [List.flatMap_cons, List.flatMap_cons]
    exact (p.map _).append ih

theorem visits_once (axes : List Axis) : (offsets axes).Perm (List.range (size axes)) := by
  induction axes with
  | nil => exact List.Perm.refl _
  | cons a rest ih =>
    rw [offsets, size, RowMajor.chunks]
    apply (map_rows _ _ _ ih).trans
    apply ((contributions_perm a (size rest)).flatMap_right _).trans
    rw [List.flatMap_map]

/- The native loops in _iota and _rotate start at the last axis.
   Each step consumes one digit and grows the stride for the next. -/
structure Cursor where
  remaining : Nat
  stride : Nat
  index : Nat

def advance (a : Axis) (c : Cursor) : Cursor :=
  ⟨c.remaining / a.extent, c.stride * a.extent,
   c.index + c.stride * coordinate a (c.remaining % a.extent)⟩

def walk (axes : List Axis) (flat : Nat) : Cursor :=
  axes.foldr advance ⟨flat, 1, 0⟩

theorem walk_spec (axes : List Axis) (flat : Nat) :
    walk axes flat = ⟨flat / size axes, size axes, address axes (flat % size axes)⟩ := by
  induction axes with
  | nil => simp [walk, size, address]
  | cons a rest ih =>
    change advance a (walk rest flat) = _
    rw [ih, size, address, Nat.mod_mul_right_div_self, Nat.mod_mul_right_mod]
    simp only [advance, Nat.div_div_eq_div_mul, Nat.add_comm]

theorem offsets_eq_walk (axes : List Axis) :
    offsets axes = (List.range (size axes)).map (fun flat => (walk axes flat).index) := by
  rw [offsets_eq]
  apply List.map_congr_left
  intro flat h
  rw [walk_spec, Nat.mod_eq_of_lt (List.mem_range.mp h)]

theorem walk_in_bounds (axes : List Axis) {flat : Nat} (h : flat < size axes) :
    (walk axes flat).index < size axes := by
  apply List.mem_range.mp
  apply (visits_once axes).mem_iff.mp
  rw [offsets_eq_walk]
  exact List.mem_map.mpr ⟨flat, List.mem_range.mpr h, rfl⟩

/- Control decoding for signed iota after Bool promotion. Check *all*
   magnitudes even when a zero extent makes the output empty. -/
def encodedAxis (w : Word) : Axis :=
  ⟨value (magnitudeBits w), if w.msb then .mirror else .forward⟩

def signedAxis (x : Int) : Axis :=
  ⟨x.natAbs, if x < 0 then .mirror else .forward⟩

theorem encodedAxis_eq (w : Word) : encodedAxis w = signedAxis w.toInt := by
  simp [encodedAxis, signedAxis, magnitudeBits_value, BitVec.msb_eq_toInt]

theorem magnitude_overflow (w : Word) :
    (magnitudeWord w).msb = true ↔ w.toInt = -(2^63) := by
  rw [BitVec.msb_eq_decide, magnitudeWord_natAbs, decide_eq_true_eq]
  have lo : -(2^63) ≤ w.toInt := BitVec.le_toInt w
  have hi : w.toInt < 2^63 := BitVec.toInt_lt
  change 2^63 ≤ w.toInt.natAbs ↔ _
  omega

def iotaGrid (ws : List Word) : Option (List Nat) :=
  if ws.any (fun w => (magnitudeWord w).msb) then none else some (offsets (ws.map encodedAxis))

def nativeGrid (xs : List Int) : Option (List Nat) :=
  let axes := xs.map signedAxis
  if -(2^63) ∈ xs then none
  else some ((List.range (size axes)).map (fun flat => (walk axes flat).index))

theorem iotaGrid_eq (ws : List Word) : iotaGrid ws = nativeGrid (ws.map BitVec.toInt) := by
  simp only [iotaGrid, nativeGrid, List.any_eq_true, magnitude_overflow, List.mem_map,
    offsets_eq_walk, List.map_map]
  have h : encodedAxis = signedAxis ∘ BitVec.toInt := funext encodedAxis_eq
  rw [h]

end GridAxes

#print axioms GridAxes.rotated_at
#print axioms GridAxes.contributions_length
#print axioms GridAxes.contributions_at
#print axioms GridAxes.contributions_eq
#print axioms GridAxes.contributions_perm
#print axioms GridAxes.offsets_eq
#print axioms GridAxes.map_rows
#print axioms GridAxes.visits_once
#print axioms GridAxes.walk_spec
#print axioms GridAxes.offsets_eq_walk
#print axioms GridAxes.walk_in_bounds
#print axioms GridAxes.encodedAxis_eq
#print axioms GridAxes.magnitude_overflow
#print axioms GridAxes.iotaGrid_eq
