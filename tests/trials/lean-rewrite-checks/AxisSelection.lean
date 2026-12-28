import AxisOrder
import NormalizeIndex
import TransposeLoop

/-!
Dyadic transpose on signed scalar or vector axis controls. A successful
plan returns the output dimensions and the entire list of input offsets.
Rejection here records no error string. This compares pure models with
valid dense shapes. It assumes representable lengths and addresses.
-/
namespace AxisSelection
open AxisOrder NormalizeIndex BroadcastRuns PermuteAxes TransposeLoop

theorem normalized {n : Nat} (xs : List Int) {js : List Nat}
    (ok : xs.mapM (normalize n) = some js) : ∀ j ∈ js, j < n := by
  induction xs generalizing js with
  | nil => have e : [] = js := Option.some.inj ok; rw [← e]; simp
  | cons x xs ih =>
    rw [List.mapM_cons] at ok
    cases h : normalize n x with
    | none => simp [h] at ok
    | some i =>
      cases ht : xs.mapM (normalize n) with
      | none => simp [h, ht] at ok
      | some is =>
        simp [h, ht] at ok
        rw [← ok, List.forall_mem_cons]
        exact ⟨normalize_lt h, ih ht⟩

def lookup (ds : List Nat) (j : Nat) : Axis :=
  (dense ds)[j]?.getD ⟨0, 0, 0⟩

theorem source (ds : List Nat) : (List.range ds.length).map (lookup ds) = dense ds := by
  have h : (dense ds).length = ds.length := by
    induction ds <;> simp_all [dense]
  apply List.ext_getElem?
  intro j
  by_cases hj : j < ds.length
  · rw [List.getElem?_map, List.getElem?_range hj, Option.map_some, lookup,
      List.getElem?_eq_getElem (show j < (dense ds).length by omega)]
    rfl
  · rw [List.getElem?_eq_none (by simp; omega), List.getElem?_eq_none (by omega)]

def program (ds : List Nat) (xs : List Int) : Option (List Nat × List Nat) := do
  let selected ← xs.mapM (normalize ds.length)
  let js := order ds.length selected
  if js.length = ds.length then
    let axes := js.map (lookup ds)
    some (axes.map Axis.extent, offsets axes)
  else none

def native (ds : List Nat) (xs : List Int) : Option (List Nat × List Nat) := do
  let selected ← xs.mapM (normalize ds.length)
  if selected.Nodup then
    let axes := (order ds.length selected).map (lookup ds)
    some (axes.map Axis.extent, dispatch ds.prod axes)
  else none

theorem same (ds : List Nat) (xs : List Int) : program ds xs = native ds xs := by
  unfold program native
  cases h : xs.mapM (normalize ds.length) with
  | none => rfl
  | some js =>
    have valid := normalized xs h
    simp only [Option.bind_eq_bind, Option.bind, length_eq_iff_nodup valid]
    split
    · next distinct =>
      have perm := (order_perm valid distinct).map (lookup ds)
      rw [source] at perm
      rw [dispatch_eq perm]
    · rfl

theorem visits_once (ds : List Nat) (xs : List Int) {shape positions : List Nat}
    (ok : program ds xs = some (shape, positions)) :
    positions.Perm (List.range ds.prod) := by
  unfold program at ok
  cases h : xs.mapM (normalize ds.length) with
  | none => simp [h] at ok
  | some js =>
    have valid := normalized xs h
    by_cases distinct : js.Nodup
    · simp [h, length_eq_iff_nodup valid, distinct] at ok
      have perm := (order_perm valid distinct).map (lookup ds)
      rw [source] at perm
      rw [← ok.2]
      exact all_positions perm
    · simp [h, length_eq_iff_nodup valid, distinct] at ok

end AxisSelection

#print axioms AxisSelection.normalized
#print axioms AxisSelection.source
#print axioms AxisSelection.same
#print axioms AxisSelection.visits_once
