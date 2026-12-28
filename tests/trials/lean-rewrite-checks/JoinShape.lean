import JoinRegion

/-!
Same-dtype append. Shapes here are outermost first. A scalar supplies
one whole item. Otherwise insert missing singleton axes at the front.
The two sides agree on the larger extent of each trailing axis.
-/
namespace JoinShape
open JoinRegion

def layout (xs ys : List Nat) : List Nat :=
  if xs.isEmpty then 1 :: ys.tail
  else List.replicate (ys.length - xs.length) 1 ++ xs

theorem layout_rank (xs ys : List Nat) :
    (layout xs ys).length = max 1 (max xs.length ys.length) := by
  cases xs <;> simp [layout] <;> omega

theorem layout_prod (xs ys : List Nat) (h : xs ≠ []) :
    (layout xs ys).prod = xs.prod := by
  cases xs with
  | nil => contradiction
  | cons x xs => simp [layout, List.prod_replicate_nat, Nat.one_pow]

def item (xs ys : List Nat) : List Nat :=
  (layout xs ys).tail.zipWith max (layout ys xs).tail

def rows (xs ys : List Nat) := (layout xs ys).headD 1

def shape (xs ys : List Nat) :=
  (rows xs ys + rows ys xs) :: item xs ys

theorem item_length (xs ys : List Nat) :
    (item xs ys).length = (layout xs ys).tail.length := by
  simp only [item, List.length_zipWith, List.length_tail, layout_rank]
  omega

theorem scalar_item (ys : List Nat) : item [] ys = ys.tail := by
  cases ys with
  | nil => rfl
  | cons y ys =>
    simp [item, layout]

-- Pair each source extent with the size to take. JoinRegion processes
-- the fastest axis first.
def dims (xs ys out : List Nat) :=
  ((layout xs ys).tail.zipWith Dim.mk out).reverse

theorem cells_eq (xs ys out : List Nat) (h : out.length = (layout xs ys).tail.length) :
    cells (dims xs ys out) = out.prod := by
  have keep (l r : List Nat) (hl : r.length = l.length) :
      (l.zipWith Dim.mk r).map Dim.output = r := by
    induction l generalizing r with
    | nil => simpa using hl
    | cons x xs ih =>
      cases r with
      | nil => simp at hl
      | cons y ys => simp [ih _ (by simpa using hl)]
  rw [cells, dims, List.map_reverse, keep _ _ h, List.prod_reverse]

variable {α : Type}

def joined (xs ys : List Nat) (x y : Nat → α) (fill : α) :=
  let out := item xs ys
  padded x fill xs.isEmpty (dims xs ys out) (rows xs ys) ++
  padded y fill ys.isEmpty (dims ys xs out) (rows ys xs)

def appended (xs ys : List Nat) (x y : Nat → α) (fill : α) :=
  let out := item xs ys
  let total := rows xs ys + rows ys xs
  native x fill xs.isEmpty (dims xs ys out) (rows xs ys) total ++
  native y fill ys.isEmpty (dims ys xs out) (rows ys xs) total

theorem joined_eq (xs ys : List Nat) (x y : Nat → α) (fill : α) :
    joined xs ys x y fill = appended xs ys x y fill := by
  unfold joined appended
  dsimp only
  rw [padded_eq _ _ _ _ _ _ (Nat.le_add_right _ (rows ys xs)),
      padded_eq _ _ _ _ _ _ (Nat.le_add_left (rows ys xs) (rows xs ys))]

theorem joined_length (xs ys : List Nat) (x y : Nat → α) (fill : α) :
    (joined xs ys x y fill).length = (shape xs ys).prod := by
  have hr : (item xs ys).length = (layout ys xs).tail.length := by
    rw [item_length, List.length_tail, List.length_tail, layout_rank, layout_rank]
    omega
  unfold joined
  dsimp only
  rw [List.length_append, padded_length, padded_length, cells_eq _ _ _ (item_length xs ys),
      cells_eq _ _ _ hr, shape, List.prod_cons, ← Nat.mul_add, Nat.mul_comm]

end JoinShape

#print axioms JoinShape.layout_rank
#print axioms JoinShape.layout_prod
#print axioms JoinShape.item_length
#print axioms JoinShape.scalar_item
#print axioms JoinShape.cells_eq
#print axioms JoinShape.joined_eq
#print axioms JoinShape.joined_length
