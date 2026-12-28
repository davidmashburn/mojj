import BroadcastCarry

/-!
For a nontrivial compatible output, the fastest axis has strides (0,1),
(1,0) or (1,1). This explains why the three inner loops need no stride
multiplications. The full result uses the output count and the outer
odometer. As in BroadcastTrace, offsets are natural numbers.
-/
namespace BroadcastLoop

open BroadcastRuns (Axis Offset trace greedy merged pushOuter)
open BroadcastTrace (axes step visits)
open BroadcastCarry (walk initial size nativeCountVisits)

def UnitRun (a : Axis) : Prop :=
  (a.left = 0 ∧ a.right = 1) ∨ (a.left = 1 ∧ a.right = 0) ∨
    (a.left = 1 ∧ a.right = 1)

def Fastest : List Axis → Prop
  | [] => False
  | [a] => UnitRun a
  | _ :: b :: rest => Fastest (b :: rest)

theorem preserve (a : Axis) (xs : List Axis) (h : Fastest xs) :
    Fastest (pushOuter a xs) := by
  cases xs with
  | nil => exact False.elim h
  | cons x xs =>
    rw [pushOuter]
    split
    · split
      · cases xs <;> exact h
      · exact h
    · exact h

theorem preserve_more (xs ys : List Axis) (h : Fastest (greedy ys)) :
    Fastest (greedy (xs ++ ys)) := by
  induction xs with
  | nil => exact h
  | cons a xs ih => exact preserve a _ ih

theorem skip (xs : List Axis) (a : Axis) (h : a.extent = 1) :
    greedy (xs ++ [a]) = greedy xs := by
  induction xs with
  | nil => simp [greedy, pushOuter, h]
  | cons x xs ih => simp only [List.cons_append, greedy, ih]

theorem inner_strides (ps : List Broadcast.Axis)
    (large : 1 < (ps.map Broadcast.extent).prod) :
    Fastest (greedy (axes ps 1 1)) := by
  induction ps with
  | nil => simp at large
  | cons p ps ih =>
    simp only [List.map_cons, List.prod_cons] at large
    rw [axes]
    by_cases singleton : Broadcast.extent p = 1
    · have ones : p.1 = 1 ∧ p.2 = 1 := by
        simp [Broadcast.extent] at singleton
        split at singleton <;> omega
      rw [skip _ _ singleton, ones.1, ones.2, Nat.mul_one]
      rw [singleton, Nat.one_mul] at large
      exact ih large
    · have wide : 1 < Broadcast.extent p := by
        have hn : Broadcast.extent p ≠ 0 := fun h => by simp [h] at large
        omega
      apply preserve_more
      simp [greedy, pushOuter, wide, Fastest, UnitRun, step]
      by_cases hx : p.1 = 1 <;> by_cases hy : p.2 = 1 <;> simp_all [Broadcast.extent]

theorem fastest_last (a : Axis) (xs : List Axis) (h : Fastest (xs ++ [a])) :
    UnitRun a := by
  induction xs with
  | nil => exact h
  | cons x xs ih =>
    cases xs with
    | nil => exact ih h
    | cons => exact ih h

def block (a : Axis) (l r : Nat) : List Offset :=
  if a.left = 0 then (List.range a.extent).map (fun j => (l, r + j))
  else if a.right = 0 then (List.range a.extent).map (fun j => (l + j, r))
  else (List.range a.extent).map (fun j => (l + j, r + j))

theorem block_eq_trace (a : Axis) (l r : Nat) (h : UnitRun a) :
    block a l r = trace [a] l r := by
  cases a with
  | mk n x y =>
    rw [BroadcastTrace.trace_inner]
    simp only [UnitRun] at h
    rcases h with ⟨rfl,rfl⟩ | ⟨rfl,rfl⟩ | ⟨rfl,rfl⟩ <;> simp [block]

def loop (count : Nat) : List Axis → List Offset
  | [] => []
  | a :: rest =>
    (walk (count / a.extent) (initial rest 0 0)).flatMap
      (fun p => block a p.1 p.2)

theorem positive (xs : List Axis) (h : 0 < size xs) :
    ∀ x ∈ xs, 0 < x.extent := by
  induction xs with
  | nil => simp
  | cons a xs ih =>
    have hp : 0 < a.extent ∧ 0 < size xs := by
      constructor
      · exact Nat.pos_of_ne_zero fun hz => by simp [size, hz] at h
      · exact Nat.pos_of_ne_zero fun hz => by simp [size] at hz; simp [size, hz] at h
    intro x hx
    rcases List.mem_cons.mp hx with rfl | hx
    · exact hp.1
    · exact ih hp.2 x hx

theorem execute (count : Nat) (as : List Axis)
    (fast : Fastest as.reverse) (length : (trace as.reverse 0 0).length = count)
    (large : 1 < count) :
    loop count as = trace as.reverse 0 0 := by
  have exactCount : size as = count := by
    simpa [BroadcastCarry.trace_addresses] using length
  cases as with
  | nil => exact False.elim fast
  | cons a rest =>
    rw [List.reverse_cons] at fast
    have unit := fastest_last a _ fast
    have hp := positive (a :: rest) (by omega)
    have ha := hp a (by simp)
    have hr : ∀ b ∈ rest, 0 < b.extent := fun b hb => hp b (by simp [hb])
    rw [← BroadcastCarry.nativeCountVisits_eq_trace count a rest ha hr exactCount.symm]
    simp only [loop, nativeCountVisits, block_eq_trace a _ _ unit]

def planned (ps : List Broadcast.Axis) : List Offset :=
  loop (ps.map Broadcast.extent).prod (greedy (axes ps 1 1)).reverse

theorem planned_eq_visits (ps : List Broadcast.Axis)
    (large : 1 < (ps.map Broadcast.extent).prod) :
    planned ps = visits ps := by
  have hn : (ps.map Broadcast.extent).prod ≠ 0 := by omega
  have h := BroadcastTrace.visit_count ps
  simp only [visits, ite_eq_right hn] at h ⊢
  unfold planned
  simpa only [List.reverse_reverse] using
    execute _ (greedy (axes ps 1 1)).reverse (by simpa using inner_strides ps large)
      (by simpa using h) large

end BroadcastLoop

#print axioms BroadcastLoop.preserve
#print axioms BroadcastLoop.preserve_more
#print axioms BroadcastLoop.skip
#print axioms BroadcastLoop.inner_strides
#print axioms BroadcastLoop.fastest_last
#print axioms BroadcastLoop.block_eq_trace
#print axioms BroadcastLoop.positive
#print axioms BroadcastLoop.execute
#print axioms BroadcastLoop.planned_eq_visits
