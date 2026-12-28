import FloodWaves

/-!
# Completeness despite rejecting visited row cells

This is a functional, constant-priority queue model for one finite row.
`rejectVisited` scans candidates in order and marks each accepted cell before
scanning the rest. A round processes the entire current FIFO layer, appending
only the first candidate for each previously unseen cell. The seeds are the
row-major `FloodWaves.initial` list. Thus rejection is executable rather than
an assumed completeness condition on an arbitrary sublist.

`reachable_discovered` proves that every cumulative wave arrival is discovered
by its layer, including paths whose intermediate arrivals were rejected.
The key invariant is that every processed cell has all its row neighbors
already discovered. `all_cells_discovered` gives coverage by layer `n - 1`
for any nonempty marker set, and `queue_empty_by_row_length` proves that the
next layer is empty. Accepted candidates preserve order, so the earlier
seed-order theorem also applies to every constructed layer.

Boundary: rounds group the equal-priority FIFO operations of the native
`SeededFlood` algorithm; this file does not refine individual mutable
`ByteFrontier` operations. Completeness and stable layer order alone do not
prove that each accepted cell carries the globally nearest-leftmost origin.
No label arithmetic, Mojo/Mojj evaluation, general priorities, Int64 behavior,
shape, storage, allocation, or error behavior is verified here.
-/

namespace FloodQueue

open FloodRow FloodWaves

/-- A cell is represented by some arrival in this list. -/
def HasCell (arrivals : List Arrival) (cell : Nat) : Prop :=
  ∃ arrival ∈ arrivals, arrival.cell = cell

private theorem hasCell_cons (arrival : Arrival) (rest : List Arrival) (cell : Nat) :
    HasCell (arrival :: rest) cell ↔ arrival.cell = cell ∨ HasCell rest cell := by
  simp [HasCell, or_and_right, exists_or]

private theorem mem_cells (arrivals : List Arrival) (cell : Nat) :
    cell ∈ arrivals.map (fun arrival => arrival.cell) ↔ HasCell arrivals cell := by
  simp [HasCell]

/-- Mark before continuing; duplicates later in this batch are rejected too. -/
def rejectVisited (visited : List Nat) : List Arrival → List Arrival
  | [] => []
  | arrival :: rest =>
      if arrival.cell ∈ visited then rejectVisited visited rest
      else arrival :: rejectVisited (arrival.cell :: visited) rest

/-- Every previously unseen candidate cell is represented after rejection. -/
theorem rejectVisited_hasCell (visited : List Nat) (candidates : List Arrival)
    (cell : Nat) :
    HasCell (rejectVisited visited candidates) cell ↔
      cell ∉ visited ∧ HasCell candidates cell := by
  induction candidates generalizing visited with
  | nil => simp [rejectVisited, HasCell]
  | cons arrival rest ih =>
      by_cases hseen : arrival.cell ∈ visited <;>
        by_cases hcell : arrival.cell = cell <;>
        simp_all [rejectVisited, hasCell_cons] <;> omega

/-- Sequential marking removes candidates without rearranging those accepted. -/
theorem rejectVisited_sublist (visited : List Nat) (candidates : List Arrival) :
    (rejectVisited visited candidates).Sublist candidates := by
  induction candidates generalizing visited with
  | nil => exact .refl []
  | cons arrival rest ih =>
      by_cases hseen : arrival.cell ∈ visited
      · simp only [rejectVisited, ite_eq_left hseen]
        exact (ih visited).cons arrival
      · simp only [rejectVisited, ite_eq_right hseen]
        exact (ih (arrival.cell :: visited)).cons_cons arrival

private theorem rejectVisited_eq_nil (visited : List Nat) (candidates : List Arrival)
    (hseen : ∀ arrival ∈ candidates, arrival.cell ∈ visited) :
    rejectVisited visited candidates = [] := by
  induction candidates with
  | nil => rfl
  | cons arrival rest ih =>
      have hhead := hseen arrival (by simp)
      simp only [rejectVisited, ite_eq_left hhead]
      exact ih (fun a ha => hseen a (by simp [ha]))

/-- An in-bounds row edge. -/
def Adjacent (n cell near : Nat) : Prop :=
  near < n ∧ (cell = near + 1 ∨ near = cell + 1)

/-- The ordered child list contains exactly the in-bounds adjacent row cells. -/
theorem children_hasCell (n : Nat) (parent : Arrival) (near : Nat)
    (hparent : parent.cell < n) :
    HasCell (children n parent) near ↔ Adjacent n parent.cell near := by
  simp only [HasCell, children, List.mem_append]
  split <;> split <;> simp_all [Adjacent, or_and_right, exists_or] <;> omega

structure State where
  processed : List Nat
  pending : List Arrival

/-- All enqueued cells remain marked after they are processed. -/
def State.visited (state : State) : List Nat :=
  state.processed ++ state.pending.map (fun arrival => arrival.cell)

def initialState (n : Nat) (marked : Nat → Bool) : State :=
  ⟨[], initial n marked⟩

/-- Process one complete FIFO layer, using the previous marks for rejection. -/
def step (n : Nat) (state : State) : State :=
  ⟨state.visited, rejectVisited state.visited (state.pending.flatMap (children n))⟩

def layers (n : Nat) (marked : Nat → Bool) : Nat → State
  | 0 => initialState n marked
  | depth + 1 => step n (layers n marked depth)

private theorem initial_visited_iff (n : Nat) (marked : Nat → Bool) (cell : Nat) :
    cell ∈ (initialState n marked).visited ↔ site n marked cell := by
  simp [State.visited, initialState, initial, site, List.mem_map]

/-- No candidate cell disappears: it was marked already or is newly enqueued. -/
theorem step_visited_iff (n : Nat) (state : State) (cell : Nat) :
    cell ∈ (step n state).visited ↔
      cell ∈ state.visited ∨ HasCell (state.pending.flatMap (children n)) cell := by
  change cell ∈ state.visited ++
      (rejectVisited state.visited (state.pending.flatMap (children n))).map
        (fun arrival => arrival.cell) ↔ _
  rw [List.mem_append, mem_cells, rejectVisited_hasCell]
  by_cases hseen : cell ∈ state.visited <;> simp [hseen]

private theorem visited_mono (n : Nat) (state : State) (cell : Nat)
    (hcell : cell ∈ state.visited) : cell ∈ (step n state).visited :=
  (step_visited_iff n state cell).mpr (Or.inl hcell)

/-- All processed cells have already offered their in-bounds neighbors. -/
def Closed (n : Nat) (state : State) : Prop :=
  ∀ cell, cell ∈ state.processed → cell < n →
    ∀ near, Adjacent n cell near → near ∈ state.visited

private theorem pending_neighbor_discovered (n : Nat) (state : State)
    (cell near : Nat) (hpending : HasCell state.pending cell)
    (hcell : cell < n) (hedge : Adjacent n cell near) :
    near ∈ (step n state).visited := by
  rcases hpending with ⟨parent, hp, hpc⟩
  have hchild : HasCell (children n parent) near :=
    (children_hasCell n parent near (by omega)).mpr (by simpa [hpc] using hedge)
  rcases hchild with ⟨child, hc, hcc⟩
  apply (step_visited_iff n state near).mpr
  exact Or.inr ⟨child, List.mem_flatMap.mpr ⟨parent, hp, hc⟩, hcc⟩

/-- Processing the next layer closes the neighbors of every previously seen cell. -/
theorem discovered_neighbors (n : Nat) (state : State) (hclosed : Closed n state)
    (cell near : Nat) (hseen : cell ∈ state.visited) (hcell : cell < n)
    (hedge : Adjacent n cell near) : near ∈ (step n state).visited := by
  rcases List.mem_append.mp hseen with hprocessed | hpending
  · exact visited_mono n state near (hclosed cell hprocessed hcell near hedge)
  · exact pending_neighbor_discovered n state cell near
      ((mem_cells state.pending cell).mp hpending) hcell hedge

private theorem step_closed (n : Nat) (state : State) (hclosed : Closed n state) :
    Closed n (step n state) := by
  intro cell hseen hcell near hedge
  exact discovered_neighbors n state hclosed cell near hseen hcell hedge

theorem layers_closed (n : Nat) (marked : Nat → Bool) (depth : Nat) :
    Closed n (layers n marked depth) := by
  induction depth with
  | zero => simp [layers, Closed, initialState]
  | succ depth ih => exact step_closed n _ ih

/-- Any seed's potential path is represented in the discovered set by its layer. -/
theorem reachable_discovered (n : Nat) (marked : Nat → Bool) (seed depth cell : Nat)
    (hseed : site n marked seed) (hreach : Within n seed depth cell) :
    cell ∈ (layers n marked depth).visited := by
  induction depth generalizing cell with
  | zero =>
      have heq : cell = seed := hreach.2
      subst cell
      exact (initial_visited_iff n marked seed).mpr hseed
  | succ depth ih =>
      rcases hreach with ⟨hi, hstay | ⟨hpos, hleft⟩ | hright⟩
      · exact visited_mono n _ cell (ih cell hstay)
      · have hbound := ((within_iff_distance n seed hseed.1 depth (cell - 1)).mp hleft).1
        exact discovered_neighbors n _ (layers_closed n marked depth) (cell - 1) cell
          (ih (cell - 1) hleft) hbound ⟨hi, by omega⟩
      · have hbound := ((within_iff_distance n seed hseed.1 depth (cell + 1)).mp hright).1
        exact discovered_neighbors n _ (layers_closed n marked depth) (cell + 1) cell
          (ih (cell + 1) hright) hbound ⟨hi, by omega⟩

/-- A nonempty finite row is entirely discovered by its maximum possible distance. -/
theorem all_cells_discovered (n : Nat) (marked : Nat → Bool)
    (nonempty : ∃ seed, site n marked seed) (cell : Nat) (hcell : cell < n) :
    cell ∈ (layers n marked (n - 1)).visited := by
  rcases nonempty with ⟨seed, hseed⟩
  apply reachable_discovered n marked seed (n - 1) cell hseed
  apply (within_iff_distance n seed hseed.1 (n - 1) cell).mpr
  refine ⟨hcell, ?_⟩
  dsimp [distance]
  have := hseed.1
  omega

/-- Validity is separate from completeness: the model never discovers outside the row. -/
theorem layers_inbounds (n : Nat) (marked : Nat → Bool) (depth cell : Nat)
    (hseen : cell ∈ (layers n marked depth).visited) : cell < n := by
  induction depth generalizing cell with
  | zero => exact ((initial_visited_iff n marked cell).mp hseen).1
  | succ depth ih =>
      rcases (step_visited_iff n (layers n marked depth) cell).mp hseen with hold | hnew
      · exact ih cell hold
      · rcases hnew with ⟨child, hc, hcc⟩
        rcases List.mem_flatMap.mp hc with ⟨parent, hp, hchild⟩
        have hpseen : parent.cell ∈ (layers n marked depth).visited :=
          List.mem_append_right _ ((mem_cells _ _).mpr ⟨parent, hp, rfl⟩)
        have hedge := (children_hasCell n parent child.cell (ih _ hpseen)).mp
          ⟨child, hchild, rfl⟩
        simpa [hcc] using hedge.1

/-- After at most `n` complete FIFO layers there are no pending arrivals. -/
theorem queue_empty_by_row_length (n : Nat) (marked : Nat → Bool)
    (nonempty : ∃ seed, site n marked seed) :
    (layers n marked n).pending = [] := by
  have hnext : (layers n marked ((n - 1) + 1)).pending = [] := by
    change rejectVisited (layers n marked (n - 1)).visited
      ((layers n marked (n - 1)).pending.flatMap (children n)) = []
    apply rejectVisited_eq_nil
    intro child hc
    rcases List.mem_flatMap.mp hc with ⟨parent, hp, hchild⟩
    have hpseen : parent.cell ∈ (layers n marked (n - 1)).visited :=
      List.mem_append_right _ ((mem_cells _ _).mpr ⟨parent, hp, rfl⟩)
    have hbound := (children_hasCell n parent child.cell
      (layers_inbounds n marked (n - 1) parent.cell hpseen)).mp ⟨child, hchild, rfl⟩
    exact all_cells_discovered n marked nonempty child.cell hbound.1
  have hpositive : 1 ≤ n := by
    rcases nonempty with ⟨seed, hseed⟩
    have := hseed.1
    omega
  simpa only [Nat.sub_add_cancel hpositive] using hnext

/-- The explicit rejection policy satisfies the stable-order frontier hypothesis. -/
theorem every_layer_seed_ordered (n : Nat) (marked : Nat → Bool) (depth : Nat) :
    SeedOrdered (layers n marked depth).pending := by
  induction depth with
  | zero => exact initial_ordered n marked
  | succ depth ih =>
      exact next_ordered n _ _ ih (rejectVisited_sublist _ _)

end FloodQueue

#print axioms FloodQueue.rejectVisited_hasCell
#print axioms FloodQueue.rejectVisited_sublist
#print axioms FloodQueue.children_hasCell
#print axioms FloodQueue.step_visited_iff
#print axioms FloodQueue.discovered_neighbors
#print axioms FloodQueue.layers_closed
#print axioms FloodQueue.reachable_discovered
#print axioms FloodQueue.all_cells_discovered
#print axioms FloodQueue.layers_inbounds
#print axioms FloodQueue.queue_empty_by_row_length
#print axioms FloodQueue.every_layer_seed_ordered
