import Std

/-!
# A checked model of the two-sided row scan

This models the staged `leftMarkers`, `leftDistance`, `rightDistance`,
`nearerSites`, and label gathering in `../primitive-basis/flood-row.mojj`.
A row has `n` cells, with an arbitrary Boolean marker predicate on their
zero-based indices. `prefixMax` is the inclusive maximum scan of one-based
marker positions (zero at unmarked cells). `rightDistance` applies the same
scan to the reversed row. `nearerSites` uses the trial's integer arithmetic
and its **strict** right-distance comparison, including a possibly negative
intermediate left index before the absent-side penalty is cancelled.

The principal result covers every in-bounds cell and every nonempty finite
marker set: the selected index is a marker, minimizes row distance, and is
the leftmost minimizer. The smaller scan distance is that exact distance.
The label corollary interprets gather and addition over mathematical Int.

Boundary: these are mathematical models, not imported Mojo/Mojj code. The
proof does not establish parser/evaluator equivalence, Int64 arithmetic or
allocation safety, shape/storage/error behavior, or the native priority
queue's BFS/FIFO and seed-order behavior. Identifying this nearest-leftmost
specification with native constant-priority flood needs that separate BFS
argument or native equivalence proof. In particular no general flood,
variable-priority policy, or general child-label verb is verified here.
-/

namespace FloodRow

/-- One-based positions make zero an unambiguous absent-marker sentinel. -/
def encodedMarker (marked : Nat → Bool) (i : Nat) : Nat :=
  if marked i then i + 1 else 0

/-- The final value of the inclusive prefix-maximum scan on `count` cells. -/
def prefixMax (marked : Nat → Bool) : Nat → Nat
  | 0 => 0
  | count + 1 => max (prefixMax marked count) (encodedMarker marked count)

structure PrefixFacts (marked : Nat → Bool) (count p : Nat) : Prop where
  bounded : p ≤ count
  present : p ≠ 0 → marked (p - 1) = true
  dominates : ∀ j, j < count → marked j = true → j + 1 ≤ p

theorem prefixMax_facts (marked : Nat → Bool) (count : Nat) :
    PrefixFacts marked count (prefixMax marked count) := by
  induction count with
  | zero =>
      refine ⟨by simp [prefixMax], ?_, ?_⟩
      · simp [prefixMax]
      · intro j hj
        omega
  | succ count ih =>
      cases hmark : marked count with
      | false =>
          simp only [prefixMax, encodedMarker, hmark, Bool.false_eq_true,
            ↓reduceIte, Nat.max_zero]
          refine ⟨by have := ih.bounded; omega, ih.present, ?_⟩
          intro j hj hm
          have hne : j ≠ count := by intro heq; simp [heq, hmark] at hm
          exact ih.dominates j (by omega) hm
      | true =>
          have hp : prefixMax marked count ≤ count + 1 := by
            have := ih.bounded
            omega
          simp only [prefixMax, encodedMarker, hmark, ↓reduceIte,
            Nat.max_eq_right hp]
          refine ⟨by omega, ?_, ?_⟩
          · intro _
            simpa using hmark
          · intro j hj _
            omega

def reverseMarked (n : Nat) (marked : Nat → Bool) (j : Nat) : Bool :=
  marked (n - (j + 1))

def leftDistance (n : Nat) (marked : Nat → Bool) (i : Nat) : Nat :=
  let p := prefixMax marked (i + 1)
  (i + 1 - p) + if p = 0 then n else 0

/-- Reverse, run the same left scan, and reverse the resulting distances. -/
def rightDistance (n : Nat) (marked : Nat → Bool) (i : Nat) : Nat :=
  let p := prefixMax (reverseMarked n marked) (n - i)
  (n - i - p) + if p = 0 then n else 0

theorem rightDistance_is_reversed_left (n : Nat) (marked : Nat → Bool)
    (i : Nat) (hi : i < n) :
    rightDistance n marked i =
      leftDistance n (reverseMarked n marked) (n - (i + 1)) := by
  have hcount : n - (i + 1) + 1 = n - i := by omega
  simp only [rightDistance, leftDistance, hcount]

/-- The trial's subtraction and corrective addition use signed integers. -/
def nearerSites (i left right : Nat) : Int :=
  (i : Int) - (left : Int) +
    if right < left then (left : Int) + (right : Int) else 0

def site (n : Nat) (marked : Nat → Bool) (j : Nat) : Prop :=
  j < n ∧ marked j = true

def distance (i j : Nat) : Nat := (i - j) + (j - i)

/-- A minimizer of distance; its numeric marker label is irrelevant. -/
def NearestLeftmost (n : Nat) (marked : Nat → Bool) (i winner : Nat) : Prop :=
  site n marked winner ∧
    ∀ j, site n marked j →
      distance i winner ≤ distance i j ∧
      (distance i winner = distance i j → winner ≤ j)

private theorem left_cases (n : Nat) (marked : Nat → Bool)
    (i : Nat) (hi : i < n) :
    (n < leftDistance n marked i ∧
      ∀ j, j ≤ i → ¬ site n marked j) ∨
    ∃ s, site n marked s ∧ s ≤ i ∧ leftDistance n marked i = i - s ∧
      ∀ j, site n marked j → j ≤ i → j ≤ s := by
  have facts := prefixMax_facts marked (i + 1)
  by_cases hp : prefixMax marked (i + 1) = 0
  · left
    constructor
    · simp [leftDistance, hp]
    · intro j hj hsite
      have := facts.dominates j (by omega) hsite.2
      omega
  · right
    let s := prefixMax marked (i + 1) - 1
    have hs : s ≤ i := by dsimp [s]; have := facts.bounded; omega
    refine ⟨s, ⟨by omega, facts.present hp⟩, hs, ?_, ?_⟩
    · simp only [leftDistance, hp, ↓reduceIte, Nat.add_zero]
      dsimp [s]
      have := facts.bounded
      omega
    · intro j hsite hj
      have := facts.dominates j (by omega) hsite.2
      dsimp [s]
      omega

private theorem right_cases (n : Nat) (marked : Nat → Bool)
    (i : Nat) (hi : i < n) :
    (n < rightDistance n marked i ∧
      ∀ j, i ≤ j → ¬ site n marked j) ∨
    ∃ s, site n marked s ∧ i ≤ s ∧ rightDistance n marked i = s - i ∧
      ∀ j, site n marked j → i ≤ j → s ≤ j := by
  have facts := prefixMax_facts (reverseMarked n marked) (n - i)
  by_cases hp : prefixMax (reverseMarked n marked) (n - i) = 0
  · left
    constructor
    · simp only [rightDistance, hp, Nat.sub_zero, ↓reduceIte]
      omega
    · intro j hj hsite
      have hrev : n - (n - (j + 1) + 1) = j := by have := hsite.1; omega
      have hm : reverseMarked n marked (n - (j + 1)) = true := by
        simpa only [reverseMarked, hrev] using hsite.2
      have := facts.dominates (n - (j + 1)) (by have := hsite.1; omega) hm
      omega
  · right
    let p := prefixMax (reverseMarked n marked) (n - i)
    let s := n - p
    have hb : p ≤ n - i := facts.bounded
    have hn : p ≠ 0 := hp
    have hs : i ≤ s ∧ s < n := by dsimp [s]; omega
    have hm := facts.present hp
    have hindex : n - (p - 1 + 1) = s := by dsimp [s]; omega
    change marked (n - (p - 1 + 1)) = true at hm
    rw [hindex] at hm
    refine ⟨s, ⟨hs.2, hm⟩, hs.1, ?_, ?_⟩
    · simp only [rightDistance, hp, ↓reduceIte, Nat.add_zero]
      change n - i - p = s - i
      dsimp [s]
      omega
    · intro j hsite hj
      have hrev : n - (n - (j + 1) + 1) = j := by have := hsite.1; omega
      have hmarked : reverseMarked n marked (n - (j + 1)) = true := by
        simpa only [reverseMarked, hrev] using hsite.2
      have hdom := facts.dominates (n - (j + 1))
        (by have := hsite.1; omega) hmarked
      change n - (j + 1) + 1 ≤ p at hdom
      dsimp [s]
      have := hsite.1
      omega

private theorem scan_has_correct_index (n : Nat) (marked : Nat → Bool)
    (nonempty : ∃ j, site n marked j) (i : Nat) (hi : i < n) :
    ∃ w, NearestLeftmost n marked i w ∧
      nearerSites i (leftDistance n marked i) (rightDistance n marked i) = (w : Int) ∧
      distance i w = min (leftDistance n marked i) (rightDistance n marked i) := by
  rcases left_cases n marked i hi with ⟨hl, hnoneL⟩ | ⟨s, hs, hsi, hld, hmax⟩
  · rcases right_cases n marked i hi with ⟨hr, hnoneR⟩ | ⟨t, ht, hit, hrd, hmin⟩
    · obtain ⟨j, hj⟩ := nonempty
      by_cases hji : j ≤ i
      · exact False.elim (hnoneL j hji hj)
      · exact False.elim (hnoneR j (by omega) hj)
    · have hcomp : rightDistance n marked i < leftDistance n marked i := by
        have := ht.1
        omega
      refine ⟨t, ⟨ht, ?_⟩, ?_, ?_⟩
      · intro j hj
        have hij : i ≤ j := by
          by_cases hij : i ≤ j
          · exact hij
          · exact False.elim (hnoneL j (by omega) hj)
        have htj := hmin j hj hij
        dsimp [distance]
        omega
      · simp only [nearerSites, hcomp, ↓reduceIte]
        omega
      · rw [Nat.min_eq_right (by omega)]
        dsimp [distance]
        omega
  · rcases right_cases n marked i hi with ⟨hr, hnoneR⟩ | ⟨t, ht, hit, hrd, hmin⟩
    · have hcomp : ¬ rightDistance n marked i < leftDistance n marked i := by
        have := hs.1
        omega
      refine ⟨s, ⟨hs, ?_⟩, ?_, ?_⟩
      · intro j hj
        have hji : j ≤ i := by
          by_cases hji : j ≤ i
          · exact hji
          · exact False.elim (hnoneR j (by omega) hj)
        have hjs := hmax j hj hji
        dsimp [distance]
        omega
      · simp only [nearerSites, hcomp, ↓reduceIte]
        omega
      · rw [Nat.min_eq_left (by omega)]
        dsimp [distance]
        omega
    · by_cases hcomp : rightDistance n marked i < leftDistance n marked i
      · refine ⟨t, ⟨ht, ?_⟩, ?_, ?_⟩
        · intro j hj
          by_cases hji : j ≤ i
          · have hjs := hmax j hj hji
            dsimp [distance]
            omega
          · have htj := hmin j hj (by omega)
            dsimp [distance]
            omega
        · simp only [nearerSites, hcomp, ↓reduceIte]
          omega
        · rw [Nat.min_eq_right (by omega)]
          dsimp [distance]
          omega
      · refine ⟨s, ⟨hs, ?_⟩, ?_, ?_⟩
        · intro j hj
          by_cases hji : j ≤ i
          · have hjs := hmax j hj hji
            dsimp [distance]
            omega
          · have htj := hmin j hj (by omega)
            dsimp [distance]
            omega
        · simp only [nearerSites, hcomp, ↓reduceIte]
          omega
        · rw [Nat.min_eq_left (by omega)]
          dsimp [distance]
          omega

/-- Convert only the final signed index; correctness below proves it is valid. -/
def winner (n : Nat) (marked : Nat → Bool) (i : Nat) : Nat :=
  (nearerSites i (leftDistance n marked i) (rightDistance n marked i)).toNat

/-- Arbitrary nonempty finite marker sets, every cell, exact distance and ties. -/
theorem scan_correct (n : Nat) (marked : Nat → Bool)
    (nonempty : ∃ j, site n marked j) (i : Nat) (hi : i < n) :
    NearestLeftmost n marked i (winner n marked i) ∧
      nearerSites i (leftDistance n marked i) (rightDistance n marked i) =
        (winner n marked i : Int) ∧
      distance i (winner n marked i) =
        min (leftDistance n marked i) (rightDistance n marked i) := by
  obtain ⟨w, hspec, hindex, hdist⟩ := scan_has_correct_index n marked nonempty i hi
  have hw : winner n marked i = w := by simp only [winner, hindex, Int.toNat_natCast]
  simpa only [hw] using And.intro hspec (And.intro hindex hdist)

def gatheredLabel (labels : Nat → Int) (n : Nat) (marked : Nat → Bool)
    (i : Nat) : Int := labels (winner n marked i)

def incrementedLabel (labels : Nat → Int) (n : Nat) (marked : Nat → Bool)
    (i : Nat) : Int :=
  gatheredLabel labels n marked i +
    ((min (leftDistance n marked i) (rightDistance n marked i) : Nat) : Int)

/-- Copy the winning label, or add its exact row distance in mathematical Int. -/
theorem labels_correct (labels : Nat → Int) (n : Nat) (marked : Nat → Bool)
    (nonempty : ∃ j, site n marked j) (i : Nat) (hi : i < n) :
    NearestLeftmost n marked i (winner n marked i) ∧
      gatheredLabel labels n marked i = labels (winner n marked i) ∧
      incrementedLabel labels n marked i =
        labels (winner n marked i) + (distance i (winner n marked i) : Int) := by
  obtain ⟨hspec, _, hdist⟩ := scan_correct n marked nonempty i hi
  exact ⟨hspec, rfl, by simp only [incrementedLabel, gatheredLabel, hdist]⟩

end FloodRow

#print axioms FloodRow.prefixMax_facts
#print axioms FloodRow.rightDistance_is_reversed_left
#print axioms FloodRow.scan_correct
#print axioms FloodRow.labels_correct
