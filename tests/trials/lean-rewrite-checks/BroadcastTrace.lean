import Broadcast
import BroadcastRuns

/-!
Connect the logical offsets of a broadcast to the visits of the coalesced
axis plan. The proof is about the sequence specified by nested loops, not
machine overflow, scheduling or the imperative carry implementation.
-/

namespace BroadcastTrace

open BroadcastRuns (runs trace greedy Offset)
open Broadcast (Axis extent offset align compatible)

/-- Strides start at one on the fastest axis and accumulate the product of
    the actual input extents. A length-one input repeats one coordinate. -/
def step (n stride : Nat) := if n = 1 then 0 else stride

def axes : List Axis → Nat → Nat → List BroadcastRuns.Axis
  | [], _, _ => []
  | p :: ps, a, b =>
    axes ps (a * p.1) (b * p.2) ++ [⟨extent p, step p.1 a, step p.2 b⟩]

theorem runs_flatMap (n l r a b : Nat) (emit f : Nat → Nat → List Offset) :
    (runs n l r a b emit).flatMap (fun p => f p.1 p.2) =
    runs n l r a b (fun i j => (emit i j).flatMap (fun p => f p.1 p.2)) := by
  induction n generalizing l r with
  | zero => rfl
  | succ n ih => simp only [runs, List.flatMap_append, ih]

theorem trace_append (xs ys : List BroadcastRuns.Axis) (l r : Nat) :
    trace (xs ++ ys) l r =
    (trace xs l r).flatMap (fun p => trace ys p.1 p.2) := by
  induction xs generalizing l r with
  | nil => simp [trace]
  | cons x xs ih =>
    simp only [List.cons_append, trace, runs_flatMap]
    apply BroadcastRuns.runs_congr
    exact ih

theorem trace_inner (n l r a b : Nat) :
    trace [⟨n, a, b⟩] l r =
    (List.range n).map (fun j => (l + a * j, r + b * j)) := by
  induction n generalizing l r with
  | zero => rfl
  | succ n ih =>
    rw [List.range_succ_eq_map, List.map_cons, List.map_map]
    rw [trace, runs]
    change [(l, r)] ++ trace [⟨n, a, b⟩] (l + a) (r + b) = _
    rw [ih]
    simp [Function.comp_def, Nat.mul_succ, Nat.add_assoc, Nat.add_comm, Nat.add_left_comm]

theorem chunks (width count : Nat) :
    List.range (width * count) =
    (List.range count).flatMap (fun i => (List.range width).map (fun j => width * i + j)) := by
  induction count with
  | zero => simp
  | succ count ih =>
    rw [Nat.mul_succ, List.range_add, ih, List.range_succ, List.flatMap_append]
    simp

theorem scaled_offset (side : Axis → Nat) (p : Axis) (ps : List Axis)
    (base stride i j : Nat) (hj : j < extent p) :
    base + stride * offset side (p :: ps) (extent p * i + j) =
    base + stride * side p * offset side ps i + step (side p) stride * j := by
  have pos : 0 < extent p := by omega
  rw [offset, Nat.mul_add_mod, Nat.mul_add_div pos, Nat.mod_eq_of_lt hj,
      Nat.div_eq_of_lt hj, Nat.add_zero]
  by_cases h : side p = 1
  · simp [h, step]
  · simp [h, step, Nat.mul_add, Nat.mul_assoc, Nat.add_comm, Nat.add_left_comm]

theorem trace_offsets (ps : List Axis) (a b l r : Nat) :
    trace (axes ps a b) l r =
    (List.range (ps.map extent).prod).map (fun i =>
      (l + a * offset Prod.fst ps i, r + b * offset Prod.snd ps i)) := by
  induction ps generalizing a b with
  | nil => simp [axes, trace, offset]
  | cons p ps ih =>
    rw [axes, trace_append, ih, List.flatMap_map, List.map_cons, List.prod_cons,
        chunks, List.map_flatMap]
    apply congrArg (fun f => (List.range (ps.map extent).prod).flatMap f)
    funext i
    simp only [trace_inner, List.map_map, Function.comp_def]
    apply List.map_congr_left
    intro j hj
    rw [List.mem_range] at hj
    rw [scaled_offset _ _ _ _ _ _ _ hj, scaled_offset _ _ _ _ _ _ _ hj]

theorem positive_axes (ps : List Axis) (a b : Nat) (h : (ps.map extent).prod ≠ 0) :
    ∀ axis ∈ axes ps a b, 0 < axis.extent := by
  induction ps generalizing a b with
  | nil => simp [axes]
  | cons p ps ih =>
    have hp : extent p ≠ 0 := fun he => h (by simp [he])
    have hr : (ps.map extent).prod ≠ 0 := fun he => h (by simp [he])
    intro axis ha
    rw [axes, List.mem_append] at ha
    rcases ha with ha | ha
    · exact ih _ _ hr axis ha
    · rw [List.mem_singleton] at ha
      rw [ha]
      exact Nat.pos_of_ne_zero hp

/-- Native empty results bypass stride construction. -/
def visits (ps : List Axis) : List Offset :=
  if (ps.map extent).prod = 0 then [] else trace (greedy (axes ps 1 1)) 0 0

theorem visits_eq_offsets (ps : List Axis) :
    visits ps = (List.range (ps.map extent).prod).map
      (fun i => (offset Prod.fst ps i, offset Prod.snd ps i)) := by
  unfold visits
  split
  · rename_i h; simp [h]
  · rename_i h
    rw [BroadcastRuns.greedy_preserves_visits _ (positive_axes ps 1 1 h), trace_offsets]
    simp

theorem visit_count (ps : List Axis) :
    (visits ps).length = (ps.map extent).prod := by simp [visits_eq_offsets]

theorem visits_in_bounds (xs ys : List Nat)
    (ok : (align xs.reverse ys.reverse).all compatible)
    (p : Offset) (hp : p ∈ visits (align xs.reverse ys.reverse)) :
    p.1 < xs.prod ∧ p.2 < ys.prod := by
  rw [visits_eq_offsets, List.mem_map] at hp
  obtain ⟨i, hi, rfl⟩ := hp
  exact Broadcast.both_offsets_lt xs ys ok i (List.mem_range.mp hi)

end BroadcastTrace

#print axioms BroadcastTrace.trace_append
#print axioms BroadcastTrace.trace_inner
#print axioms BroadcastTrace.chunks
#print axioms BroadcastTrace.scaled_offset
#print axioms BroadcastTrace.trace_offsets
#print axioms BroadcastTrace.positive_axes
#print axioms BroadcastTrace.visits_eq_offsets
#print axioms BroadcastTrace.visit_count
#print axioms BroadcastTrace.visits_in_bounds
