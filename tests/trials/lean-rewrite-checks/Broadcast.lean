import Extrema

/-!
Logical trailing-axis broadcasting for dense arrays. Shapes are written in
ordinary order at the boundary. Internally we peel the fastest axis first,
so a remainder selects a coordinate and a quotient selects the next slab.
The scalar case has an empty shape and one atom. All extents are natural
numbers. Zero extents are allowed, and an empty result performs no reads.

This model checks the index and value laws independently of physical buffer
allocation, machine integer limits, the optimized run iterator and the
implementation of the parser or its guards.
-/

namespace Broadcast

abbrev Axis := Nat × Nat

/-- Align the reversed dimensions, giving a missing dimension extent one. -/
def align : List Nat → List Nat → List Axis
  | [], ys => ys.map (fun y => (1, y))
  | x :: xs, [] => (x, 1) :: xs.map (fun a => (a, 1))
  | x :: xs, y :: ys => (x, y) :: align xs ys

def extent (p : Axis) := if p.1 = 1 then p.2 else p.1

def compatible (p : Axis) : Bool :=
  p.1 == p.2 || p.2 == 1 || p.1 == 1

/-- The kernel's branch order also covers (1,0), (0,1), and (0,0). -/
theorem choose_extent (l r : Nat) :
    (if l = r ∨ r = 1 then some l else if l = 1 then some r else none) =
    (if compatible (l, r) then some (extent (l, r)) else none) := by
  simp [compatible, extent]
  split <;> split <;> simp_all <;> omega

theorem aligned_rank (xs ys : List Nat) :
    (align xs ys).length = max xs.length ys.length := by
  induction xs generalizing ys with
  | nil => simp [align]
  | cons x xs ih =>
    cases ys with
    | nil => simp [align]
    | cons y ys => simp [align, ih]

/-- Padding with ones does not change the storage required by either input. -/
theorem aligned_sizes (xs ys : List Nat) :
    ((align xs ys).map Prod.fst).prod = xs.prod ∧
    ((align xs ys).map Prod.snd).prod = ys.prod := by
  have ones (zs : List Nat) : (zs.map (fun _ => 1 : Nat → Nat)).prod = 1 := by
    induction zs <;> simp_all
  induction xs generalizing ys with
  | nil => simp [align, Function.comp_def, ones]
  | cons x xs ih =>
    cases ys with
    | nil => simp [align, Function.comp_def, ones]
    | cons y ys => simp [align, (ih ys).1, (ih ys).2]

/-- Return the flat input index selected by a flat output index. -/
def offset (side : Axis → Nat) : List Axis → Nat → Nat
  | [], _ => 0
  | p :: ps, i =>
    (if side p = 1 then 0 else i % extent p) +
    side p * offset side ps (i / extent p)

theorem offset_lt (side : Axis → Nat) (ps : List Axis)
    (fits : ∀ p ∈ ps, side p = 1 ∨ side p = extent p)
    (i : Nat) (hi : i < (ps.map extent).prod) :
    offset side ps i < (ps.map side).prod := by
  induction ps generalizing i with
  | nil => simp [offset]
  | cons p ps ih =>
    simp only [List.map_cons, List.prod_cons] at hi ⊢
    have pos : 0 < extent p := Nat.pos_of_ne_zero (by
      intro h; simp [h] at hi)
    have outer := ih (fun q h => fits q (by simp [h])) (i / extent p)
      ((Nat.div_lt_iff_lt_mul pos).mpr (by rwa [Nat.mul_comm]))
    have within : (if side p = 1 then 0 else i % extent p) < side p := by
      rcases fits p (by simp) with h | h
      · simp [h]
      · rw [h]; split
        · exact pos
        · exact Nat.mod_lt _ pos
    have bound := Nat.mul_le_mul_left (side p) outer
    change side p * (offset side ps (i / extent p) + 1) ≤ _ at bound
    rw [Nat.mul_succ] at bound
    rw [offset]
    omega

theorem both_offsets_lt (xs ys : List Nat)
    (ok : (align xs.reverse ys.reverse).all compatible)
    (i : Nat) (hi : i < ((align xs.reverse ys.reverse).map extent).prod) :
    offset Prod.fst (align xs.reverse ys.reverse) i < xs.prod ∧
    offset Prod.snd (align xs.reverse ys.reverse) i < ys.prod := by
  have sizes := aligned_sizes xs.reverse ys.reverse
  simp only [List.prod_reverse] at sizes
  rw [← sizes.1, ← sizes.2]
  constructor
  · apply offset_lt _ _ _ _ hi
    intro p _
    simp [extent]; omega
  · apply offset_lt _ _ _ _ hi
    intro p hp
    have h := List.all_eq_true.mp ok p hp
    simp [compatible] at h
    simp [extent]
    omega

/-- Only legal flat indices can be passed to a reader. -/
structure Dense (α : Type) where
  shape : List Nat
  read : Fin shape.prod → α

def Dense.map {α β : Type} (f : α → β) (x : Dense α) : Dense β :=
  ⟨x.shape, fun i => f (x.read i)⟩

def combine {α β γ : Type} (op : α → β → γ) (x : Dense α) (y : Dense β) :
    Option (Dense γ) :=
  let ps := align x.shape.reverse y.shape.reverse
  if ok : ps.all compatible then
    some ⟨(ps.map extent).reverse, fun i =>
      have hi : i.val < (ps.map extent).prod := by
        simpa only [List.prod_reverse] using i.isLt
      have bounds := both_offsets_lt x.shape y.shape ok i.val hi
      op (x.read ⟨offset Prod.fst ps i.val, bounds.1⟩)
         (y.read ⟨offset Prod.snd ps i.val, bounds.2⟩)⟩
  else none

theorem combine_none {α β γ : Type} (op : α → β → γ) (x : Dense α) (y : Dense β) :
    combine op x y = none ↔
      ∃ p ∈ align x.shape.reverse y.shape.reverse, p.1 ≠ p.2 ∧ p.2 ≠ 1 ∧ p.1 ≠ 1 := by
  simp only [combine]
  have bad : ¬ (align x.shape.reverse y.shape.reverse).all compatible = true ↔
      ∃ p ∈ align x.shape.reverse y.shape.reverse, p.1 ≠ p.2 ∧ p.2 ≠ 1 ∧ p.1 ≠ 1 := by
    simp [List.all_eq_true, compatible, not_or, and_assoc]
  rw [← bad]
  split <;> simp_all

theorem result_shape {α β γ : Type} (op : α → β → γ)
    (x : Dense α) (y : Dense β) (z : Dense γ) (h : combine op x y = some z) :
    z.shape = ((align x.shape.reverse y.shape.reverse).map extent).reverse ∧
    z.shape.length = max x.shape.length y.shape.length := by
  simp only [combine] at h
  split at h
  · cases h
    simp [aligned_rank]
  · contradiction

/-- Lift a scalar identity through the two input maps, broadcast and result map.
    This includes incompatible shapes, for which both sides reject the pair. -/
theorem lift_identity {α β γ δ ε ζ : Type}
    (left : α → δ) (right : β → ε) (finish : ζ → γ)
    (outer : α → β → γ) (inner : δ → ε → ζ)
    (law : ∀ a b, outer a b = finish (inner (left a) (right b)))
    (x : Dense α) (y : Dense β) :
    combine outer x y =
      (combine inner (x.map left) (y.map right)).map (Dense.map finish) := by
  have e : outer = fun a b => finish (inner (left a) (right b)) := funext fun a => funext (law a)
  rw [e]
  by_cases h : (align x.shape.reverse y.shape.reverse).all compatible = true
  · simp only [combine, Dense.map, h, ↓reduceDIte, Option.map_some]
  · simp [combine, Dense.map, h]

open Extrema in
theorem maximum_from_broadcast_minimum (x y : Dense Bits) :
    combine maximumBits x y =
      (combine minimumBits (x.map flip) (y.map flip)).map (Dense.map flip) :=
  lift_identity flip flip flip maximumBits minimumBits maximum_from_minimum x y

end Broadcast

#print axioms Broadcast.choose_extent
#print axioms Broadcast.aligned_rank
#print axioms Broadcast.aligned_sizes
#print axioms Broadcast.offset_lt
#print axioms Broadcast.both_offsets_lt
#print axioms Broadcast.combine_none
#print axioms Broadcast.result_shape
#print axioms Broadcast.lift_identity
#print axioms Broadcast.maximum_from_broadcast_minimum
