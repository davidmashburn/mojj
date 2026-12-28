import PermuteAxes

/-!
Relate the ordered digit sums to the strided copy loop in arrays.mojo.
An inner run reads start + j * step. The shared odometer subtracts the
last digit's contribution when it wraps, then carries into the next axis.
-/
namespace TransposeLoop
open BroadcastRuns BroadcastCarry PermuteAxes

theorem trace_eq (axes : List Axis) (l r : Nat) :
    (trace axes l r).map Prod.fst = (offsets axes).map (l + ·) := by
  induction axes generalizing l r with
  | nil => simp [trace, offsets]
  | cons a axes ih =>
    cases a with
    | mk n s t =>
      rw [show (⟨n, s, t⟩ : Axis) :: axes = [⟨n, s, t⟩] ++ axes from rfl,
        BroadcastTrace.trace_append, BroadcastTrace.trace_inner]
      simp only [List.singleton_append, offsets, List.flatMap_map, List.map_flatMap, ih,
        List.map_map, Function.comp_def, Nat.add_assoc]

theorem offset_count (axes : List Axis) : (offsets axes.reverse).length = size axes := by
  have h := congrArg List.length (trace_eq axes.reverse 0 0)
  simpa [trace_addresses] using h.symm

def copyRuns (count : Nat) (a : Axis) (outer : List Axis) : List Nat :=
  (walk (count / a.extent) (initial outer 0 0)).flatMap fun p =>
    (List.range a.extent).map (fun j => p.1 + j * a.left)

theorem copy_eq (a : Axis) (outer : List Axis) (count : Nat)
    (positive : 0 < count) (exactCount : count = size (a :: outer)) :
    copyRuns count a outer = offsets (a :: outer).reverse := by
  have ha := BroadcastLoop.positive (a :: outer) (by omega)
  have h := nativeCountVisits_eq_trace count a outer (ha a (by simp))
    (fun b hb => ha b (by simp [hb])) exactCount 0 0
  have ordered := (congrArg (List.map Prod.fst) h).trans (trace_eq _ _ _)
  cases a
  simpa [copyRuns, nativeCountVisits, BroadcastTrace.trace_inner, List.map_flatMap,
    List.map_map, Function.comp_def, Nat.mul_comm] using ordered

def dispatch (count : Nat) (axes : List Axis) : List Nat :=
  if count = 0 then [] else
  match axes.reverse with
  | [] => [0]
  | a :: outer => copyRuns count a outer

theorem dispatch_eq {axes : List Axis} {ds : List Nat} (p : axes.Perm (dense ds)) :
    dispatch ds.prod axes = offsets axes := by
  have count := (all_positions p).length_eq
  rw [List.length_range] at count
  unfold dispatch
  split
  · exact (List.length_eq_zero_iff.mp (by omega)).symm
  · have h := offset_count axes.reverse
    rw [List.reverse_reverse] at h
    cases e : axes.reverse with
    | nil =>
      have eq := congrArg List.reverse e
      simp only [List.reverse_reverse, List.reverse_nil] at eq
      rw [eq]; rfl
    | cons a outer =>
      rw [e] at h
      change copyRuns ds.prod a outer = _
      rw [copy_eq a outer ds.prod (by omega) (by omega), ← e, List.reverse_reverse]

theorem identity (ds : List Nat) :
    dispatch ds.prod (dense ds) = List.range ds.prod := by
  rw [dispatch_eq (.refl (dense ds)), original]

end TransposeLoop

#print axioms TransposeLoop.trace_eq
#print axioms TransposeLoop.offset_count
#print axioms TransposeLoop.copy_eq
#print axioms TransposeLoop.dispatch_eq
#print axioms TransposeLoop.identity
