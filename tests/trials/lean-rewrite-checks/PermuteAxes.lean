import BroadcastLoop

/-!
Source axes carry their original row-major stride even after reordering.
The contribution of digit j is stride * j. Traversing the Cartesian
product of these lists gives exactly the offset order of the transpose.
The second address of the shared odometer is unused here.
-/
namespace PermuteAxes
open BroadcastRuns BroadcastCarry

def dense : List Nat → List Axis
  | [] => []
  | d :: ds => ⟨d, ds.prod, 0⟩ :: dense ds

def offsets : List Axis → List Nat
  | [] => [0]
  | a :: axes =>
    (List.range a.extent).flatMap fun j => (offsets axes).map (a.left * j + ·)

theorem original (ds : List Nat) : offsets (dense ds) = List.range ds.prod := by
  induction ds with
  | nil => rfl
  | cons d ds ih =>
    rw [dense, offsets, ih, List.prod_cons, Nat.mul_comm d, RowMajor.chunks]

-- A column can be pulled out of a list of rows without losing entries.
theorem split_column {α β : Type} (xs : List α) (f g : α → List β) :
    ((xs.flatMap f) ++ (xs.flatMap g)).Perm (xs.flatMap fun x => f x ++ g x) := by
  induction xs with
  | nil => simp
  | cons x xs ih =>
    simp only [List.flatMap_cons, List.append_assoc]
    exact (List.perm_append_comm_assoc _ _ _ |>.trans (ih.append_left _)).append_left _

theorem exchange {α β γ : Type} (xs : List α) (ys : List β) (f : α → β → List γ) :
    (xs.flatMap fun x => ys.flatMap (f x)).Perm
      (ys.flatMap fun y => xs.flatMap (fun x => f x y)) := by
  induction xs with
  | nil => simp
  | cons x xs ih =>
    simp only [List.flatMap_cons]
    exact (ih.append_left _).trans (split_column ys (f x) _)

theorem permuted {xs ys : List Axis} (p : xs.Perm ys) :
    (offsets xs).Perm (offsets ys) := by
  induction p with
  | nil => exact .refl _
  | cons a p ih =>
    rw [offsets, offsets]
    induction List.range a.extent with
    | nil => exact .refl _
    | cons j js rest =>
      rw [List.flatMap_cons, List.flatMap_cons]
      exact (ih.map _).append rest
  | swap a b xs =>
    simp only [offsets, List.map_flatMap, List.map_map, Function.comp_def]
    apply List.Perm.trans (exchange _ _ (fun i j =>
      (offsets xs).map (fun x => b.left * i + (a.left * j + x))))
    simp only [Nat.add_left_comm (b.left * _) (a.left * _)]
    exact .refl _
  | trans _ _ ih jh => exact ih.trans jh

theorem all_positions {axes : List Axis} {ds : List Nat} (p : axes.Perm (dense ds)) :
    (offsets axes).Perm (List.range ds.prod) := original ds ▸ permuted p

end PermuteAxes

#print axioms PermuteAxes.original
#print axioms PermuteAxes.split_column
#print axioms PermuteAxes.exchange
#print axioms PermuteAxes.permuted
#print axioms PermuteAxes.all_positions
