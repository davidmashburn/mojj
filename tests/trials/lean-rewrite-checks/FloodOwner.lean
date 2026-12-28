import FloodQueue

/-!
# The owner retained by the concrete row queue

`Owns` means that the executable queue model actually accepts an arrival for a
cell at a particular layer, carrying a particular seed position. It does not
define ownership by the desired distance rule. `owns_iff_scan` proves that
this relation selects exactly the seed and distance computed by the two
scans, for every in-bounds cell and nonempty finite marker set.

The intermediate invariant strengthens unlabelled completeness: every
potential wave arrival is represented by an accepted arrival at an earlier
layer, or at the same layer from an equally early or earlier seed. A rejected
intermediate arrival therefore cannot hide a better origin. Soundness and
the no-repeat property then identify every accepted arrival with
`FloodWaves.FirstArrival` and hence `FloodRow.NearestLeftmost`.

Boundary: this proves origin selection for the functional equal-priority
layer queue in `FloodQueue`, not its refinement to individual mutable native
queue operations. Label arithmetic, Mojo/Mojj evaluation, general priorities,
Int64 behavior, shape, storage, allocation, and errors remain outside the model.
-/

namespace FloodOwner

open FloodRow FloodWaves FloodQueue

private theorem mem_cells (arrivals : List Arrival) (cell : Nat) :
    cell ∈ arrivals.map (fun arrival => arrival.cell) ↔ HasCell arrivals cell := by
  simp [HasCell]

private theorem initial_mem (n : Nat) (marked : Nat → Bool) (seed : Nat)
    (hseed : site n marked seed) : (⟨seed, seed⟩ : Arrival) ∈ initial n marked := by
  exact List.mem_map.mpr
    ⟨seed, List.mem_filter.mpr ⟨List.mem_range.mpr hseed.1, hseed.2⟩, rfl⟩

private theorem initial_sound (n : Nat) (marked : Nat → Bool) (arrival : Arrival)
    (hmem : arrival ∈ initial n marked) :
    site n marked arrival.seed ∧ arrival.cell = arrival.seed := by
  rcases List.mem_map.mp hmem with ⟨seed, hs, rfl⟩
  have hseed := List.mem_filter.mp hs
  exact ⟨⟨List.mem_range.mp hseed.1, hseed.2⟩, rfl⟩

private theorem child_seed (n : Nat) (parent child : Arrival)
    (hchild : child ∈ children n parent) : child.seed = parent.seed := by
  simp only [children, List.mem_append] at hchild
  rcases hchild with hchild | hchild
  · split at hchild <;> simp_all
  · split at hchild <;> simp_all

/-- Each queued origin is a genuine seed reaching its cell within the queue layer. -/
theorem accepted_sound (n : Nat) (marked : Nat → Bool) (depth : Nat)
    (arrival : Arrival) (hmem : arrival ∈ (layers n marked depth).pending) :
    site n marked arrival.seed ∧ Within n arrival.seed depth arrival.cell := by
  induction depth generalizing arrival with
  | zero =>
      have hseed := initial_sound n marked arrival hmem
      exact ⟨hseed.1, by have := hseed.1.1; omega, hseed.2⟩
  | succ depth ih =>
      have hc := (rejectVisited_sublist
        (layers n marked depth).visited
        ((layers n marked depth).pending.flatMap (children n))).subset hmem
      rcases List.mem_flatMap.mp hc with ⟨parent, hp, hchild⟩
      have hparent := ih parent hp
      have hbound := ((within_iff_distance n parent.seed hparent.1.1 depth parent.cell).mp
        hparent.2).1
      have hedge := (children_hasCell n parent arrival.cell hbound).mp
        ⟨arrival, hchild, rfl⟩
      have hseed := child_seed n parent arrival hchild
      rw [hseed]
      refine ⟨hparent.1, hedge.1, ?_⟩
      rcases hedge.2 with hleft | hright
      · right; right
        simpa [hleft] using hparent.2
      · right; left
        refine ⟨by omega, ?_⟩
        have heq : arrival.cell - 1 = parent.cell := by omega
        simpa [heq] using hparent.2

private theorem visited_history (n : Nat) (marked : Nat → Bool) (depth cell : Nat) :
    cell ∈ (layers n marked depth).visited ↔
      ∃ earlier, earlier ≤ depth ∧ HasCell (layers n marked earlier).pending cell := by
  induction depth with
  | zero =>
      change cell ∈ (initial n marked).map (fun arrival => arrival.cell) ↔ _
      rw [mem_cells]
      constructor
      · intro h; exact ⟨0, Nat.le_refl _, h⟩
      · rintro ⟨earlier, hbound, h⟩
        have heq : earlier = 0 := by omega
        simpa [heq, layers, initialState] using h
  | succ depth ih =>
      change cell ∈ (layers n marked depth).visited ++
          (layers n marked (depth + 1)).pending.map (fun arrival => arrival.cell) ↔ _
      rw [List.mem_append, mem_cells, ih]
      constructor
      · rintro (⟨earlier, hbound, h⟩ | h)
        · exact ⟨earlier, by omega, h⟩
        · exact ⟨depth + 1, Nat.le_refl _, h⟩
      · rintro ⟨earlier, hbound, h⟩
        by_cases hprior : earlier ≤ depth
        · exact Or.inl ⟨earlier, hprior, h⟩
        · have heq : earlier = depth + 1 := by omega
          exact Or.inr (by simpa [heq] using h)

private theorem pending_fresh (n : Nat) (marked : Nat → Bool) (depth : Nat)
    (arrival : Arrival) (hmem : arrival ∈ (layers n marked (depth + 1)).pending) :
    arrival.cell ∉ (layers n marked depth).visited := by
  exact ((rejectVisited_hasCell (layers n marked depth).visited
    ((layers n marked depth).pending.flatMap (children n)) arrival.cell).mp
      ⟨arrival, hmem, rfl⟩).1

private theorem rejected_unique (visited : List Nat) (candidates : List Arrival)
    (a b : Arrival) (ha : a ∈ rejectVisited visited candidates)
    (hb : b ∈ rejectVisited visited candidates) (hcell : a.cell = b.cell) : a = b := by
  induction candidates generalizing visited with
  | nil => simp [rejectVisited] at ha
  | cons first rest ih =>
      by_cases hseen : first.cell ∈ visited
      · simp only [rejectVisited, ite_eq_left hseen] at ha hb
        exact ih visited ha hb
      · simp only [rejectVisited, ite_eq_right hseen] at ha hb
        rcases List.mem_cons.mp ha with rfl | ha
        · rcases List.mem_cons.mp hb with rfl | hb
          · rfl
          · have hfresh := ((rejectVisited_hasCell (a.cell :: visited) rest b.cell).mp
              ⟨b, hb, rfl⟩).1
            exact False.elim (hfresh (by simp [← hcell]))
        · rcases List.mem_cons.mp hb with rfl | hb
          · have hfresh := ((rejectVisited_hasCell (b.cell :: visited) rest a.cell).mp
              ⟨a, ha, rfl⟩).1
            exact False.elim (hfresh (by simp [hcell]))
          · exact ih (first.cell :: visited) ha hb

private theorem same_layer_unique (n : Nat) (marked : Nat → Bool) (depth : Nat)
    (a b : Arrival) (ha : a ∈ (layers n marked depth).pending)
    (hb : b ∈ (layers n marked depth).pending) (hcell : a.cell = b.cell) : a = b := by
  cases depth with
  | zero =>
      have hsa := (initial_sound n marked a ha).2
      have hsb := (initial_sound n marked b hb).2
      cases a
      cases b
      simp_all
  | succ depth => exact rejected_unique _ _ a b ha hb hcell

private theorem not_accepted_before (n : Nat) (marked : Nat → Bool) (depth earlier : Nat)
    (a b : Arrival) (ha : a ∈ (layers n marked depth).pending)
    (hb : b ∈ (layers n marked earlier).pending) (hcell : a.cell = b.cell) :
    ¬ earlier < depth := by
  cases depth with
  | zero => omega
  | succ depth =>
      intro hlt
      have hseen : b.cell ∈ (layers n marked depth).visited :=
        (visited_history n marked depth b.cell).mpr ⟨earlier, by omega, b, hb, rfl⟩
      exact pending_fresh n marked depth a ha (by simpa [hcell] using hseen)

/-- No cell is accepted twice, either within a layer or across layers. -/
theorem accepted_unique (n : Nat) (marked : Nat → Bool) (depth otherDepth : Nat)
    (a b : Arrival) (ha : a ∈ (layers n marked depth).pending)
    (hb : b ∈ (layers n marked otherDepth).pending) (hcell : a.cell = b.cell) :
    depth = otherDepth ∧ a = b := by
  have hforward := not_accepted_before n marked depth otherDepth a b ha hb hcell
  have hbackward := not_accepted_before n marked otherDepth depth b a hb ha hcell.symm
  have heq : depth = otherDepth := by omega
  subst otherDepth
  exact ⟨rfl, same_layer_unique n marked depth a b ha hb hcell⟩

private theorem rejection_dominates (visited : List Nat) (candidates : List Arrival)
    (hordered : SeedOrdered candidates) (candidate : Arrival) (hmem : candidate ∈ candidates)
    (hfresh : candidate.cell ∉ visited) :
    ∃ kept ∈ rejectVisited visited candidates,
      kept.cell = candidate.cell ∧ kept.seed ≤ candidate.seed := by
  induction candidates generalizing visited with
  | nil => simp at hmem
  | cons first rest ih =>
      have hpair := List.pairwise_cons.mp hordered
      rcases List.mem_cons.mp hmem with rfl | hmem
      · exact ⟨candidate, by simp [rejectVisited, hfresh], rfl, Nat.le_refl _⟩
      · by_cases hseen : first.cell ∈ visited
        · simp only [rejectVisited, ite_eq_left hseen]
          exact ih visited hpair.2 hmem hfresh
        · simp only [rejectVisited, ite_eq_right hseen]
          by_cases hcell : first.cell = candidate.cell
          · exact ⟨first, by simp, hcell, hpair.1 candidate hmem⟩
          · have hfresh' : candidate.cell ∉ first.cell :: visited := by
              simp [List.mem_cons, Ne.symm hcell, hfresh]
            rcases ih (first.cell :: visited) hpair.2 hmem hfresh' with
              ⟨kept, hk, hkc, hks⟩
            exact ⟨kept, List.mem_cons_of_mem first hk, hkc, hks⟩

/-- Some accepted arrival dominates this potential arrival's layer/seed rank. -/
def RepresentedNoLater (n : Nat) (marked : Nat → Bool) (depth cell seed : Nat) : Prop :=
  ∃ earlier arrival, arrival ∈ (layers n marked earlier).pending ∧
    arrival.cell = cell ∧ ArrivalLE earlier arrival.seed depth seed

private theorem seen_represented_earlier (n : Nat) (marked : Nat → Bool)
    (depth limit cell seed : Nat) (hseen : cell ∈ (layers n marked depth).visited)
    (hlt : depth < limit) : RepresentedNoLater n marked limit cell seed := by
  rcases (visited_history n marked depth cell).mp hseen with ⟨earlier, hbound, a, ha, hcell⟩
  exact ⟨earlier, a, ha, hcell, Or.inl (by omega)⟩

private theorem represented_neighbor (n : Nat) (marked : Nat → Bool)
    (depth cell near seed : Nat) (hedge : Adjacent n cell near)
    (hrep : RepresentedNoLater n marked depth cell seed) :
    RepresentedNoLater n marked (depth + 1) near seed := by
  rcases hrep with ⟨earlier, parent, hp, hpc, hpriority⟩
  have hpseen : parent.cell ∈ (layers n marked earlier).visited :=
    List.mem_append_right _ ((mem_cells _ _).mpr ⟨parent, hp, rfl⟩)
  have hbound := layers_inbounds n marked earlier parent.cell hpseen
  rcases hpriority with hbefore | ⟨heq, hseed⟩
  · have hseen := discovered_neighbors n _ (layers_closed n marked earlier) cell near
      (by simpa [hpc] using hpseen) (by omega) hedge
    exact seen_represented_earlier n marked (earlier + 1) (depth + 1) near seed
      hseen (by omega)
  · subst earlier
    by_cases hseen : near ∈ (layers n marked depth).visited
    · exact seen_represented_earlier n marked depth (depth + 1) near seed hseen (by omega)
    · have hchildren := (children_hasCell n parent near hbound).mpr
        (by simpa [hpc] using hedge)
      rcases hchildren with ⟨child, hc, hcc⟩
      have hcs := child_seed n parent child hc
      have hcandidate : child ∈ (layers n marked depth).pending.flatMap (children n) :=
        List.mem_flatMap.mpr ⟨parent, hp, hc⟩
      have hordered := next_ordered n (layers n marked depth).pending
        ((layers n marked depth).pending.flatMap (children n))
        (every_layer_seed_ordered n marked depth) (.refl _)
      rcases rejection_dominates (layers n marked depth).visited _ hordered child hcandidate
        (by simpa [hcc] using hseen) with ⟨kept, hk, hkc, hks⟩
      exact ⟨depth + 1, kept, hk, by omega, Or.inr ⟨rfl, by omega⟩⟩

/-- Rejection cannot hide a potential arrival with an earlier layer or seed rank. -/
theorem potential_represented (n : Nat) (marked : Nat → Bool) (seed depth cell : Nat)
    (hseed : site n marked seed) (hreach : Within n seed depth cell) :
    RepresentedNoLater n marked depth cell seed := by
  induction depth generalizing cell with
  | zero =>
      have heq : cell = seed := hreach.2
      subst cell
      exact ⟨0, ⟨seed, seed⟩, initial_mem n marked seed hseed, rfl,
        Or.inr ⟨rfl, Nat.le_refl _⟩⟩
  | succ depth ih =>
      rcases hreach with ⟨hi, hstay | ⟨hpos, hleft⟩ | hright⟩
      · rcases ih cell hstay with ⟨earlier, a, ha, hcell, hrank⟩
        refine ⟨earlier, a, ha, hcell, Or.inl ?_⟩
        dsimp [ArrivalLE] at hrank
        omega
      · exact represented_neighbor n marked depth (cell - 1) cell seed
          ⟨hi, by omega⟩ (ih (cell - 1) hleft)
      · exact represented_neighbor n marked depth (cell + 1) cell seed
          ⟨hi, by omega⟩ (ih (cell + 1) hright)

/-- Every accepted queue arrival is globally first by layer, then seed position. -/
theorem accepted_firstArrival (n : Nat) (marked : Nat → Bool) (depth : Nat)
    (arrival : Arrival) (hmem : arrival ∈ (layers n marked depth).pending) :
    FirstArrival n marked arrival.cell depth arrival.seed := by
  have hsound := accepted_sound n marked depth arrival hmem
  refine ⟨hsound.1, hsound.2, ?_, ?_⟩
  · intro earlier hbefore seed hseed hreach
    rcases potential_represented n marked seed earlier arrival.cell hseed hreach with
      ⟨acceptedDepth, other, ho, hcell, hrank⟩
    have hunique := accepted_unique n marked depth acceptedDepth arrival other hmem ho hcell.symm
    dsimp [ArrivalLE] at hrank
    omega
  · intro seed hseed hreach
    rcases potential_represented n marked seed depth arrival.cell hseed hreach with
      ⟨acceptedDepth, other, ho, hcell, hrank⟩
    have hunique := accepted_unique n marked depth acceptedDepth arrival other hmem ho hcell.symm
    rcases hunique with ⟨rfl, rfl⟩
    dsimp [ArrivalLE] at hrank
    omega

/-- The queue's accepted origin is nearest, with ties resolved by seed position. -/
theorem accepted_nearestLeftmost (n : Nat) (marked : Nat → Bool) (depth : Nat)
    (arrival : Arrival) (hmem : arrival ∈ (layers n marked depth).pending) :
    NearestLeftmost n marked arrival.cell arrival.seed ∧
      depth = distance arrival.cell arrival.seed := by
  have hsound := accepted_sound n marked depth arrival hmem
  have hbound := ((within_iff_distance n arrival.seed hsound.1.1 depth arrival.cell).mp
    hsound.2).1
  exact (firstArrival_iff_nearest n marked arrival.cell depth arrival.seed hbound).mp
    (accepted_firstArrival n marked depth arrival hmem)

/-- Ownership records actual acceptance by the executable layer queue. -/
def Owns (n : Nat) (marked : Nat → Bool) (depth cell seed : Nat) : Prop :=
  ∃ arrival ∈ (layers n marked depth).pending,
    arrival.cell = cell ∧ arrival.seed = seed

/-- The queue and the two scans select exactly the same cell owners and depths. -/
theorem owns_iff_scan (n : Nat) (marked : Nat → Bool)
    (nonempty : ∃ seed, site n marked seed) (depth cell seed : Nat) (hcell : cell < n) :
    Owns n marked depth cell seed ↔
      seed = winner n marked cell ∧
        depth = min (leftDistance n marked cell) (rightDistance n marked cell) := by
  constructor
  · rintro ⟨arrival, ha, hloc, hseed⟩
    have hfirst := accepted_firstArrival n marked depth arrival ha
    have hscan := (firstArrival_iff_scan n marked nonempty cell depth seed hcell).mp
      (by simpa [hloc, hseed] using hfirst)
    exact hscan
  · rintro ⟨hseed, hdepth⟩
    have hseen := all_cells_discovered n marked nonempty cell hcell
    rcases (visited_history n marked (n - 1) cell).mp hseen with
      ⟨acceptedDepth, _, arrival, ha, hloc⟩
    have hfirst := accepted_firstArrival n marked acceptedDepth arrival ha
    have hscan := (firstArrival_iff_scan n marked nonempty cell acceptedDepth arrival.seed hcell).mp
      (by simpa [hloc] using hfirst)
    have hdeq : acceptedDepth = depth := by omega
    have hseq : arrival.seed = seed := by omega
    subst acceptedDepth
    exact ⟨arrival, ha, hloc, hseq⟩

end FloodOwner

#print axioms FloodOwner.accepted_sound
#print axioms FloodOwner.accepted_unique
#print axioms FloodOwner.potential_represented
#print axioms FloodOwner.accepted_firstArrival
#print axioms FloodOwner.accepted_nearestLeftmost
#print axioms FloodOwner.owns_iff_scan
