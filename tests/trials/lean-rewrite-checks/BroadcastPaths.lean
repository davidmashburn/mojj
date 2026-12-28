import BroadcastLoop

/-!
The scalar, equal-shape, single-element and empty branches of the dense
broadcast kernel. Shapes are fastest axis first inside this file. Each
branch returns the ordered pairs of source indices it would read, after
validation and before the pointwise operation.
-/
namespace BroadcastPaths

open Broadcast (Axis align extent offset compatible)
open BroadcastRuns (Offset)
open BroadcastTrace (visits)
open BroadcastLoop (planned)

theorem repeated (side : Axis → Nat) (ps : List Axis)
    (same : ∀ p ∈ ps, side p = 1) (i : Nat) : offset side ps i = 0 := by
  induction ps generalizing i with
  | nil => rfl
  | cons p ps ih =>
    rw [offset, same p (by simp), ih (fun q h => same q (by simp [h]))]
    simp

theorem contiguous (side : Axis → Nat) (ps : List Axis)
    (same : ∀ p ∈ ps, side p = extent p) (i : Nat)
    (hi : i < (ps.map extent).prod) : offset side ps i = i := by
  induction ps generalizing i with
  | nil => simp [offset] at *; omega
  | cons p ps ih =>
    simp only [List.map_cons, List.prod_cons] at hi
    have pos : 0 < extent p := Nat.pos_of_ne_zero (fun h => by simp [h] at hi)
    have hq := ih (fun q h => same q (by simp [h])) (i / extent p)
      ((Nat.div_lt_iff_lt_mul pos).mpr (by rwa [Nat.mul_comm]))
    rw [offset, same p (by simp), hq]
    split
    · rename_i h; simp [h]
    · exact Nat.mod_add_div i _

theorem zero (side : Axis → Nat) (ps : List Axis) : offset side ps 0 = 0 := by
  induction ps <;> simp_all [offset]

theorem identical (xs : List Nat) (p : Axis) (hp : p ∈ align xs xs) :
    p.1 = extent p ∧ p.2 = extent p := by
  induction xs with
  | nil => simp [align] at hp
  | cons x xs ih =>
    rw [align] at hp
    rcases List.mem_cons.mp hp with rfl | rest
    · simp [extent]
    · exact ih rest

def dispatch (xs ys : List Nat) : List Offset :=
  let ps := align xs ys
  let n := (ps.map extent).prod
  if n = 0 then []
  else if xs = [] then (List.range n).map (fun i => (0, i))
  else if ys = [] then (List.range n).map (fun i => (i, 0))
  else if xs = ys then (List.range n).map (fun i => (i, i))
  else if n = 1 then [(0, 0)]
  else planned ps

theorem dispatch_eq_visits (xs ys : List Nat) :
    dispatch xs ys = visits (align xs ys) := by
  unfold dispatch
  dsimp only
  split
  · rename_i h; simp [BroadcastTrace.visits_eq_offsets, h]
  split
  · rename_i h; subst xs
    rw [BroadcastTrace.visits_eq_offsets]
    apply List.map_congr_left
    intro i hi
    rw [repeated Prod.fst _ (by simp [align]), contiguous Prod.snd _ (by simp [align, extent]) i
      (List.mem_range.mp hi)]
  split
  · rename_i h; subst ys
    have hs : ∀ p ∈ align xs [], p.2 = 1 := by cases xs <;> simp [align]
    have hc : ∀ p ∈ align xs [], p.1 = extent p := by
      intro p hp
      simp [extent, hs p hp]
    rw [BroadcastTrace.visits_eq_offsets]
    apply List.map_congr_left
    intro i hi
    rw [repeated Prod.snd _ hs, contiguous Prod.fst _ hc i (List.mem_range.mp hi)]
  split
  · rename_i h; subst ys
    rw [BroadcastTrace.visits_eq_offsets]
    apply List.map_congr_left
    intro i hi
    rw [contiguous Prod.fst _ (fun p hp => (identical xs p hp).1) i (List.mem_range.mp hi),
        contiguous Prod.snd _ (fun p hp => (identical xs p hp).2) i (List.mem_range.mp hi)]
  split
  · rename_i h; simp [BroadcastTrace.visits_eq_offsets, h, zero]
  · exact BroadcastLoop.planned_eq_visits _ (by omega)

/-- With valid shapes, the implementation plan can only read existing atoms. -/
theorem dispatch_in_bounds (xs ys : List Nat)
    (ok : (align xs.reverse ys.reverse).all compatible)
    (p : Offset) (hp : p ∈ dispatch xs.reverse ys.reverse) :
    p.1 < xs.prod ∧ p.2 < ys.prod := by
  rw [dispatch_eq_visits] at hp
  exact BroadcastTrace.visits_in_bounds xs ys ok p hp

/- Compare the specialized visit order to the written expression evaluated
    at logical positions. The pointwise bit identity is independent of the
    choice of traversal, including negative zeros and NaNs. -/
open Extrema in
theorem maximum_by_position (xs ys : List Nat) (x y : Nat → Bits) :
    (dispatch xs ys).map (fun p => maximumBits (x p.1) (y p.2)) =
      let ps := align xs ys
      (List.range (ps.map extent).prod).map (fun i =>
        flip (minimumBits (flip (x (offset Prod.fst ps i))) (flip (y (offset Prod.snd ps i))))) := by
  simp only [dispatch_eq_visits, BroadcastTrace.visits_eq_offsets, List.map_map,
    Function.comp_def, maximum_from_minimum]

end BroadcastPaths

#print axioms BroadcastPaths.repeated
#print axioms BroadcastPaths.contiguous
#print axioms BroadcastPaths.zero
#print axioms BroadcastPaths.identical
#print axioms BroadcastPaths.dispatch_eq_visits
#print axioms BroadcastPaths.dispatch_in_bounds
#print axioms BroadcastPaths.maximum_by_position
