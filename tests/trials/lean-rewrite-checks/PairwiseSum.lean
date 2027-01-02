import Init

/-!
Model the contiguous Float64 tree in `_pairwise_sum.mojo`. The three
branches use a negative-zero seed below 8, eight interleaved lanes through
128 and a recursive split at a multiple of eight. `_source_axis_sum` adds
positive zero at the root. Keep every grouping and both signs of zero.

For any pointwise transformation, pulling values through the source
reader gives the same tree as reading a materialized array. Separate
bounds prove that neither reader needs an out-of-bounds value.
-/
namespace PairwiseSum

inductive Zero where
  | positive
  | negative
  deriving DecidableEq

inductive Tree (I : Type) where
  | input : I → Tree I
  | seed : Zero → Tree I
  | add : Tree I → Tree I → Tree I
  deriving DecidableEq

def Tree.map (f : I → J) : Tree I → Tree J
  | .input i => .input (f i)
  | .seed z => .seed z
  | .add left right => .add (left.map f) (right.map f)

def Tree.eval (add : A → A → A) (zero : Zero → A) (source : I → A) : Tree I → A
  | .input i => source i
  | .seed z => zero z
  | .add left right => add (left.eval add zero source) (right.eval add zero source)

theorem Tree.eval_map (add : A → A → A) (zero : Zero → A)
    (source : I → J) (values : J → A) (tree : Tree I) :
    (tree.map source).eval add zero values =
      tree.eval add zero (fun i => values (source i)) := by
  induction tree with
  | input i => rfl
  | seed z => rfl
  | add left right hl hr => simp only [Tree.map, Tree.eval, hl, hr]

def appendInputs (start count : Nat) (initial : Tree Nat) : Tree Nat :=
  (List.range count).foldl (fun total i => .add total (.input (start + i))) initial

def laneTree (start blocks lane : Nat) : Tree Nat :=
  (List.range (blocks - 1)).foldl
    (fun total block => .add total (.input (start + 8 * (block + 1) + lane)))
    (.input (start + lane))

def groupEight (lane : Nat → Tree Nat) : Tree Nat :=
  .add (.add (.add (lane 0) (lane 1)) (.add (lane 2) (lane 3)))
    (.add (.add (lane 4) (lane 5)) (.add (lane 6) (lane 7)))

def pairwiseTree (start count : Nat) : Tree Nat :=
  if count < 8 then
    appendInputs start count (.seed .negative)
  else if count ≤ 128 then
    let blockEnd := count - count % 8
    appendInputs (start + blockEnd) (count % 8)
      (groupEight (laneTree start (count / 8)))
  else
    let split := count / 2 - (count / 2) % 8
    .add (pairwiseTree start split) (pairwiseTree (start + split) (count - split))
termination_by count
decreasing_by all_goals omega

def wholeTree (count : Nat) : Tree Nat :=
  .add (.seed .positive) (pairwiseTree 0 count)

def read (xs : List A) (fallback : A) (i : Nat) : A :=
  xs[i]?.getD fallback

def AllInputs (p : Nat → Prop) : Tree Nat → Prop
  | .input i => p i
  | .seed _ => True
  | .add left right => AllInputs p left ∧ AllInputs p right

def leaves : Tree Nat → List Nat
  | .input i => [i]
  | .seed _ => []
  | .add left right => leaves left ++ leaves right

theorem allInputs_iff (p : Nat → Prop) (tree : Tree Nat) :
    AllInputs p tree ↔ ∀ i ∈ leaves tree, p i := by
  induction tree with
  | input i => simp [AllInputs, leaves]
  | seed z => simp [AllInputs, leaves]
  | add left right hl hr =>
    simp only [AllInputs, leaves, List.mem_append, or_imp, forall_and, ← hl, ← hr]

theorem allInputs_mono (tree : Tree Nat) {p q : Nat → Prop}
    (h : AllInputs p tree) (implies : ∀ i, p i → q i) : AllInputs q tree := by
  revert h
  induction tree with
  | input i => exact implies i
  | seed z => intro _; trivial
  | add left right hl hr => intro h; exact ⟨hl h.1, hr h.2⟩

theorem fold_inputs (indices : List Nat) (index : Nat → Nat) (tree : Tree Nat)
    (p : Nat → Prop) : AllInputs p tree → (∀ i ∈ indices, p (index i)) →
    AllInputs p (indices.foldl (fun total i => .add total (.input (index i))) tree) := by
  induction indices generalizing tree with
  | nil => intro h _; exact h
  | cons i rest ih =>
    intro htree hindices
    apply ih
    · exact ⟨htree, hindices i (by simp)⟩
    · intro j hj
      exact hindices j (by simp [hj])

theorem append_inputs (start count : Nat) (tree : Tree Nat) (p : Nat → Prop)
    (htree : AllInputs p tree) (hindices : ∀ i < count, p (start + i)) :
    AllInputs p (appendInputs start count tree) := by
  apply fold_inputs _ _ _ _ htree
  intro i hi
  exact hindices i (List.mem_range.mp hi)

theorem lane_bounds (start count lane : Nat) (nontrivial : 8 ≤ count) (hlane : lane < 8) :
    AllInputs (fun i => start ≤ i ∧ i < start + count)
      (laneTree start (count / 8) lane) := by
  apply fold_inputs
  · constructor <;> omega
  · intro block hblock
    have hb : block < count / 8 - 1 := List.mem_range.mp hblock
    constructor <;> omega

theorem group_eight (lanes : Nat → Tree Nat) (p : Nat → Prop)
    (h : ∀ lane < 8, AllInputs p (lanes lane)) : AllInputs p (groupEight lanes) := by
  exact ⟨⟨⟨h 0 (by decide), h 1 (by decide)⟩,
    ⟨h 2 (by decide), h 3 (by decide)⟩⟩,
    ⟨⟨h 4 (by decide), h 5 (by decide)⟩, ⟨h 6 (by decide), h 7 (by decide)⟩⟩⟩

theorem pairwise_bounds (start count : Nat) :
    AllInputs (fun i => start ≤ i ∧ i < start + count) (pairwiseTree start count) := by
  induction count using Nat.strongRecOn generalizing start with
  | ind count ih =>
    rw [pairwiseTree]
    split
    · apply append_inputs
      · trivial
      · intro i hi; constructor <;> omega
    · rename_i notSmall
      split
      · apply append_inputs
        · apply group_eight
          intro lane hlane
          exact lane_bounds start count lane (by omega) hlane
        · intro i hi; constructor <;> omega
      · rename_i notMedium
        dsimp only
        constructor
        · apply allInputs_mono _ (ih _ (by omega) start)
          intro i hi; constructor <;> omega
        · apply allInputs_mono _ (ih _ (by omega) (start + (count / 2 - count / 2 % 8)))
          intro i hi; constructor <;> omega

theorem pairwise_leaf_bounds (start count i : Nat)
    (member : i ∈ leaves (pairwiseTree start count)) :
    start ≤ i ∧ i < start + count :=
  (allInputs_iff _ _).mp (pairwise_bounds start count) i member

theorem whole_bounds (count : Nat) : AllInputs (fun i => i < count) (wholeTree count) := by
  constructor
  · trivial
  · apply allInputs_mono _ (pairwise_bounds 0 count)
    intro i hi
    omega

theorem map_congr_on (tree : Tree Nat) (p : Nat → Prop) (f g : Nat → A)
    (agree : ∀ i, p i → f i = g i) (bound : AllInputs p tree) :
    tree.map f = tree.map g := by
  revert bound
  induction tree with
  | input i => intro h; exact congrArg Tree.input (agree i h)
  | seed z => intro _; rfl
  | add left right hl hr =>
    intro h
    simp only [Tree.map, hl h.1, hr h.2]

theorem materialized_tree (f : A → B) (xs : List A) (source : A) (material : B) :
    (wholeTree xs.length).map (fun i => f (read xs source i)) =
      (wholeTree (xs.map f).length).map (read (xs.map f) material) := by
  rw [List.length_map]
  apply map_congr_on _ (fun i => i < xs.length) _ _ _ (whole_bounds xs.length)
  intro i hi
  simp [read, List.getElem?_map, List.getElem?_eq_getElem hi]

theorem materialized_sum {A B : Type} (add : B → B → B) (zero : Zero → B)
    (f : A → B) (xs : List A) (source : A) (material : B) :
    (wholeTree (xs.map f).length).eval add zero (read (xs.map f) material) =
      (wholeTree xs.length).eval add zero (fun i => f (read xs source i)) := by
  simpa only [Tree.eval_map] using
    congrArg (fun tree : Tree B => tree.eval add zero (fun x : B => x))
      (materialized_tree f xs source material).symm

-- Explicit branch/split witnesses: no evaluation output enters the axiom report.
example : pairwiseTree 0 0 = .seed .negative := by
  rw [pairwiseTree]
  rfl
example : pairwiseTree 0 7 = appendInputs 0 7 (.seed .negative) := by
  rw [pairwiseTree]
  rfl
example : pairwiseTree 0 8 = groupEight (laneTree 0 1) := by
  rw [pairwiseTree]
  rfl
example : pairwiseTree 0 129 = .add (pairwiseTree 0 64) (pairwiseTree 64 65) := by
  conv => lhs; rw [pairwiseTree]
  rfl
example : pairwiseTree 0 256 = .add (pairwiseTree 0 128) (pairwiseTree 128 128) := by
  conv => lhs; rw [pairwiseTree]
  rfl

end PairwiseSum

#print axioms PairwiseSum.Tree.eval_map
#print axioms PairwiseSum.allInputs_iff
#print axioms PairwiseSum.fold_inputs
#print axioms PairwiseSum.lane_bounds
#print axioms PairwiseSum.pairwise_bounds
#print axioms PairwiseSum.pairwise_leaf_bounds
#print axioms PairwiseSum.whole_bounds
#print axioms PairwiseSum.map_congr_on
#print axioms PairwiseSum.materialized_tree
#print axioms PairwiseSum.materialized_sum
