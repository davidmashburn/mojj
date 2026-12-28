import FloodRow

/-!
# Distance-layer and stable-origin facts for constant-priority row flooding

`Within` is a cumulative wave model: a seed is reached at layer zero, and
each round retains reached cells and propagates to their in-bounds left
and right neighbors. Induction proves that its layers are exactly the
closed row-distance balls. `FirstArrival` chooses the first nonempty layer
at a cell and the earliest seed in that layer. It is proved equivalent to
`FloodRow.NearestLeftmost`, then related to the actual two-scan arithmetic
model in `FloodRow`.

The list results check a useful FIFO invariant independently: a frontier
ordered by seed position remains so after parent-by-parent child expansion
and any order-preserving rejection of candidates. Thus the first candidate
for a cell in such a layer has the smallest seed position in that layer.
The continuation lemma also shows that an earlier arrival at the same cell
can follow any continuation of a later arrival without arriving later.

Native correspondence boundary: this is not a complete proof of the mutable
`SeededFlood`/`ByteFrontier` implementation. The native code enqueues seeds
in row-major order, appends equal priorities FIFO, and marks cells before
enqueue. Connecting its successive queue states to distance layers, and
proving the global completeness invariant after rejecting visited cells,
remain unproved. The stable-order and local continuation lemmas address
parts of that argument; they do not silently assume the whole refinement.
No general-priority flood, Mojo/Mojj evaluation, Int64 behavior, storage,
shape, allocation, or error behavior is verified here.
-/

namespace FloodWaves

open FloodRow

/-- Reached within `depth` one-row neighbor steps, including the starting cell. -/
def Within (n seed : Nat) : Nat → Nat → Prop
  | 0, i => i < n ∧ i = seed
  | depth + 1, i => i < n ∧
      (Within n seed depth i ∨
       (0 < i ∧ Within n seed depth (i - 1)) ∨
       Within n seed depth (i + 1))

/-- The distance characterization follows from the propagation recurrence. -/
theorem within_iff_distance (n seed : Nat) (hseed : seed < n) (depth i : Nat) :
    Within n seed depth i ↔ i < n ∧ distance i seed ≤ depth := by
  induction depth generalizing i with
  | zero =>
      simp only [Within, distance]
      omega
  | succ depth ih =>
      constructor
      · rintro ⟨hi, hstay | ⟨hpos, hleft⟩ | hright⟩
        · have hdist := (ih i).mp hstay
          exact ⟨hi, by omega⟩
        · have hdist := (ih (i - 1)).mp hleft
          refine ⟨hi, ?_⟩
          dsimp [distance] at hdist ⊢
          omega
        · have hdist := (ih (i + 1)).mp hright
          refine ⟨hi, ?_⟩
          dsimp [distance] at hdist ⊢
          omega
      · rintro ⟨hi, hdist⟩
        refine ⟨hi, ?_⟩
        by_cases hprior : distance i seed ≤ depth
        · exact Or.inl ((ih i).mpr ⟨hi, hprior⟩)
        · by_cases hside : seed < i
          · right; left
            have hpos : 0 < i := by omega
            refine ⟨hpos, (ih (i - 1)).mpr ⟨by omega, ?_⟩⟩
            dsimp [distance] at hdist hprior ⊢
            omega
          · right; right
            have hbound : i + 1 < n := by
              dsimp [distance] at hdist hprior
              omega
            refine (ih (i + 1)).mpr ⟨hbound, ?_⟩
            dsimp [distance] at hdist hprior ⊢
            omega

/-- First layer, then earliest seed position; labels do not enter this rule. -/
def FirstArrival (n : Nat) (marked : Nat → Bool) (i depth seed : Nat) : Prop :=
  site n marked seed ∧ Within n seed depth i ∧
    (∀ earlier, earlier < depth → ∀ s, site n marked s → ¬ Within n s earlier i) ∧
    (∀ s, site n marked s → Within n s depth i → seed ≤ s)

theorem firstArrival_iff_nearest (n : Nat) (marked : Nat → Bool)
    (i depth seed : Nat) (hi : i < n) :
    FirstArrival n marked i depth seed ↔
      NearestLeftmost n marked i seed ∧ depth = distance i seed := by
  constructor
  · rintro ⟨hseed, hreach, hearlier, hfirst⟩
    have hball := (within_iff_distance n seed hseed.1 depth i).mp hreach
    have hexact : depth = distance i seed := by
      by_cases heq : depth = distance i seed
      · exact heq
      · have hsmall : distance i seed < depth := by omega
        have hself := (within_iff_distance n seed hseed.1 (distance i seed) i).mpr
          ⟨hball.1, Nat.le_refl _⟩
        exact False.elim (hearlier _ hsmall seed hseed hself)
    refine ⟨⟨hseed, ?_⟩, hexact⟩
    intro s hs
    have hnear : distance i seed ≤ distance i s := by
      by_cases hle : distance i seed ≤ distance i s
      · exact hle
      · have hsmall : distance i s < depth := by omega
        have hself := (within_iff_distance n s hs.1 (distance i s) i).mpr
          ⟨hball.1, Nat.le_refl _⟩
        exact False.elim (hearlier _ hsmall s hs hself)
    refine ⟨hnear, ?_⟩
    intro htie
    apply hfirst s hs
    exact (within_iff_distance n s hs.1 depth i).mpr ⟨hball.1, by omega⟩
  · rintro ⟨⟨hseed, hnearest⟩, hexact⟩
    refine ⟨hseed, ?_, ?_, ?_⟩
    · exact (within_iff_distance n seed hseed.1 depth i).mpr ⟨hi, by omega⟩
    · intro earlier hearlier s hs hreach
      have hball := (within_iff_distance n s hs.1 earlier i).mp hreach
      have hnear := (hnearest s hs).1
      omega
    · intro s hs hreach
      have hball := (within_iff_distance n s hs.1 depth i).mp hreach
      have hnear := hnearest s hs
      exact hnear.2 (by omega)

/-- Distance layers compose: an arrival can follow the same remaining route. -/
theorem within_continue (n seed cell target depth more : Nat) (hseed : seed < n)
    (hfirst : Within n seed depth cell) (hrest : Within n cell more target) :
    Within n seed (depth + more) target := by
  have hfirstDist := (within_iff_distance n seed hseed depth cell).mp hfirst
  have hrestDist := (within_iff_distance n cell hfirstDist.1 more target).mp hrest
  apply (within_iff_distance n seed hseed (depth + more) target).mpr
  refine ⟨hrestDist.1, ?_⟩
  dsimp [distance] at hfirstDist hrestDist ⊢
  omega

/-- Lexicographic arrival precedence: distance layer, then initial seed order. -/
def ArrivalLE (depth seed otherDepth otherSeed : Nat) : Prop :=
  depth < otherDepth ∨ (depth = otherDepth ∧ seed ≤ otherSeed)

/-- A locally dominated arrival cannot become earlier along a shared route. -/
theorem continuation_dominates (n seed otherSeed cell target depth otherDepth more : Nat)
    (hseed : seed < n) (hfirst : Within n seed depth cell)
    (hrest : Within n cell more target)
    (hearlier : ArrivalLE depth seed otherDepth otherSeed) :
    Within n seed (depth + more) target ∧
      ArrivalLE (depth + more) seed (otherDepth + more) otherSeed := by
  refine ⟨within_continue n seed cell target depth more hseed hfirst hrest, ?_⟩
  dsimp [ArrivalLE] at hearlier ⊢
  omega

structure Arrival where
  cell : Nat
  seed : Nat

def SeedOrdered (frontier : List Arrival) : Prop :=
  frontier.Pairwise (fun a b => a.seed ≤ b.seed)

/-- The initial row-major queue, independent of the numeric labels. -/
def initial (n : Nat) (marked : Nat → Bool) : List Arrival :=
  ((List.range n).filter marked).map (fun seed => ⟨seed, seed⟩)

theorem initial_ordered (n : Nat) (marked : Nat → Bool) :
    SeedOrdered (initial n marked) := by
  simp only [SeedOrdered, initial, List.pairwise_map]
  exact List.pairwise_le_range.filter marked

/-- Up/down are clipped on one row; native order leaves left before right. -/
def children (n : Nat) (parent : Arrival) : List Arrival :=
  (if 0 < parent.cell then [⟨parent.cell - 1, parent.seed⟩] else []) ++
    (if parent.cell + 1 < n then [⟨parent.cell + 1, parent.seed⟩] else [])

private theorem child_seed (n : Nat) (parent child : Arrival)
    (hchild : child ∈ children n parent) : child.seed = parent.seed := by
  simp only [children, List.mem_append] at hchild
  rcases hchild with hchild | hchild
  · split at hchild <;> simp_all
  · split at hchild <;> simp_all

/-- FIFO parent batches preserve seed order; any stable rejection preserves it too. -/
theorem next_ordered (n : Nat) (frontier next : List Arrival)
    (hordered : SeedOrdered frontier)
    (hkept : next.Sublist (frontier.flatMap (children n))) : SeedOrdered next := by
  apply List.Pairwise.sublist hkept
  apply List.pairwise_flatMap.mpr
  constructor
  · intro parent _
    apply List.pairwise_of_forall_mem_list
    intro a ha b hb
    rw [child_seed n parent a ha, child_seed n parent b hb]
    exact Nat.le_refl _
  · exact hordered.imp (fun {a b} hab x hx y hy => by
      rw [child_seed n a x hx, child_seed n b y hy]
      exact hab)

/-- The invariant holds through arbitrarily many such frontier rounds. -/
theorem every_layer_ordered (n : Nat) (marked : Nat → Bool)
    (frontiers : Nat → List Arrival) (hzero : frontiers 0 = initial n marked)
    (hstep : ∀ depth, (frontiers (depth + 1)).Sublist
      ((frontiers depth).flatMap (children n))) (depth : Nat) :
    SeedOrdered (frontiers depth) := by
  induction depth with
  | zero => rw [hzero]; exact initial_ordered n marked
  | succ depth ih => exact next_ordered n _ _ ih (hstep depth)

/-- At a fixed layer, first-writer ownership follows initial seed position. -/
theorem first_has_smallest_seed (before after : List Arrival) (first : Arrival)
    (hordered : SeedOrdered (before ++ first :: after))
    (hnotEarlier : ∀ candidate ∈ before, candidate.cell ≠ first.cell)
    (candidate : Arrival) (hmem : candidate ∈ before ++ first :: after)
    (hcell : candidate.cell = first.cell) : first.seed ≤ candidate.seed := by
  have htail := (List.pairwise_append.mp hordered).2.1
  have hafter := (List.pairwise_cons.mp htail).1
  simp only [List.mem_append, List.mem_cons] at hmem
  rcases hmem with hprefix | rfl | hsuffix
  · exact False.elim (hnotEarlier candidate hprefix hcell)
  · exact Nat.le_refl _
  · exact hafter candidate hsuffix

/-- The two scans give the first potential wave arrival and its exact layer. -/
theorem scan_is_firstArrival (n : Nat) (marked : Nat → Bool)
    (nonempty : ∃ j, site n marked j) (i : Nat) (hi : i < n) :
    FirstArrival n marked i
      (min (leftDistance n marked i) (rightDistance n marked i)) (winner n marked i) := by
  have hscan := scan_correct n marked nonempty i hi
  exact (firstArrival_iff_nearest n marked i _ _ hi).mpr ⟨hscan.1, hscan.2.2.symm⟩

/-- Conversely, every first potential wave arrival agrees with the scan. -/
theorem firstArrival_iff_scan (n : Nat) (marked : Nat → Bool)
    (nonempty : ∃ j, site n marked j) (i depth seed : Nat) (hi : i < n) :
    FirstArrival n marked i depth seed ↔
      seed = winner n marked i ∧
        depth = min (leftDistance n marked i) (rightDistance n marked i) := by
  constructor
  · intro hfirst
    have hspec := (firstArrival_iff_nearest n marked i depth seed hi).mp hfirst
    have hscan := scan_correct n marked nonempty i hi
    have hfirstNear := hspec.1.2 _ hscan.1.1
    have hscanNear := hscan.1.2 _ hspec.1.1
    have heq : distance i seed = distance i (winner n marked i) := by omega
    have hle := hfirstNear.2 heq
    have hge := hscanNear.2 heq.symm
    constructor
    · omega
    · have hscanDist := hscan.2.2
      omega
  · rintro ⟨rfl, rfl⟩
    exact scan_is_firstArrival n marked nonempty i hi

end FloodWaves

#print axioms FloodWaves.within_iff_distance
#print axioms FloodWaves.firstArrival_iff_nearest
#print axioms FloodWaves.continuation_dominates
#print axioms FloodWaves.initial_ordered
#print axioms FloodWaves.next_ordered
#print axioms FloodWaves.every_layer_ordered
#print axioms FloodWaves.first_has_smallest_seed
#print axioms FloodWaves.scan_is_firstArrival
#print axioms FloodWaves.firstArrival_iff_scan
