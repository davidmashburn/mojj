import StableSort

/-!
A list model of first-extremum selection. The accumulator starts with the
head of a nonempty input and changes only when the next key strictly precedes
its key. Rows carry arbitrary payloads, so retaining a tied row retains its
payload as well. No equality operation on keys or payloads is required.

The NaN model classifies keys with a Boolean predicate. All classified NaNs
precede numbers and tie with one another for both minimum and maximum. The
early-exit model returns the first such row without inspecting the tail.

These theorems verify the pure list models. They do not verify Mojo execution,
the S/K encoding, array/index layout, binary64 comparison or NaN classification,
quieting/signaling behavior, exception flags, or correspondence to native code.
-/
namespace FirstExtremum

open Insertion (StrictWeakOrder)

/-- Replace the entire tagged row only for a strict improvement. -/
def choose {Key Payload : Type} (before : Key → Key → Bool)
    (current next : Key × Payload) : Key × Payload :=
  if before next.1 current.1 then next else current

/-- The nonempty reduction: the head seeds a left fold over the tail. -/
def winner {Key Payload : Type} (before : Key → Key → Bool)
    (head : Key × Payload) (tail : List (Key × Payload)) : Key × Payload :=
  tail.foldl (choose before) head

/-- An optional wrapper specifies empty input without inventing a seed. -/
def reduce {Key Payload : Type} (before : Key → Key → Bool) :
    List (Key × Payload) → Option (Key × Payload)
  | [] => none
  | head :: tail => some (winner before head tail)

/-- An exact occurrence of the selected row: it strictly beats every earlier
row, and no later row strictly beats it. In a strict weak order this is the
first member of the optimal comparator-equivalence class. -/
def FirstOptimal {Key Payload : Type} (before : Key → Key → Bool)
    (selected : Key × Payload) (rows : List (Key × Payload)) : Prop :=
  ∃ priorRows suffix, rows = priorRows ++ selected :: suffix ∧
    (∀ row ∈ priorRows, before selected.1 row.1) ∧
    (∀ row ∈ suffix, ¬before row.1 selected.1)

theorem irreflexive {Key : Type} (before : Key → Key → Bool)
    (order : StrictWeakOrder before) (key : Key) : ¬before key key :=
  fun prior => order.asymmetric key key prior prior

theorem FirstOptimal.optimal {Key Payload : Type} (before : Key → Key → Bool)
    (order : StrictWeakOrder before) (selected : Key × Payload)
    (rows : List (Key × Payload)) (first : FirstOptimal before selected rows) :
    ∀ row ∈ rows, ¬before row.1 selected.1 := by
  obtain ⟨priorRows, suffix, rfl, earlier, later⟩ := first
  intro row member
  rcases List.mem_append.mp member with left | right
  · exact order.asymmetric selected.1 row.1 (earlier row left)
  · rcases List.mem_cons.mp right with same | rest
    · subst row
      exact irreflexive before order selected.1
    · exact later row rest

/-- Appending a row preserves the specification, including which tied payload
is first. Negative transitivity handles replacement of the old winner. -/
theorem FirstOptimal.append {Key Payload : Type} (before : Key → Key → Bool)
    (order : StrictWeakOrder before) (current next : Key × Payload)
    (rows : List (Key × Payload)) (first : FirstOptimal before current rows) :
    FirstOptimal before (choose before current next) (rows ++ [next]) := by
  by_cases better : before next.1 current.1
  · have optimal := FirstOptimal.optimal before order current rows first
    refine ⟨rows, [], ?_, ?_, ?_⟩
    · simp [choose, better]
    · intro row member
      by_cases improvement : before next.1 row.1
      · simpa [choose, better] using improvement
      · exact False.elim (order.negative_transitive next.1 row.1 current.1
          improvement (optimal row member) better)
    · simp
  · obtain ⟨priorRows, suffix, split, earlier, later⟩ := first
    refine ⟨priorRows, suffix ++ [next], ?_, ?_, ?_⟩
    · simp [choose, better, split, List.append_assoc]
    · simpa [choose, better] using earlier
    · intro row member
      rcases List.mem_append.mp member with old | added
      · simpa [choose, better] using later row old
      · have same : row = next := by simpa using added
        subst row
        simp [choose, better]

theorem fold_preserves_first {Key Payload : Type} (before : Key → Key → Bool)
    (order : StrictWeakOrder before) (remaining : List (Key × Payload))
    (processed : List (Key × Payload)) (current : Key × Payload)
    (first : FirstOptimal before current processed) :
    FirstOptimal before (winner before current remaining) (processed ++ remaining) := by
  induction remaining generalizing processed current with
  | nil => simpa [winner] using first
  | cons next remaining ih =>
    have step := FirstOptimal.append before order current next processed first
    have rest := ih (processed ++ [next]) (choose before current next) step
    simpa [winner, List.foldl_cons, List.append_assoc] using rest

/-- The head-seeded strict-improvement left fold returns the first optimal
input row, preserving its payload and distinguishing tied stored keys. -/
theorem winner_first_optimal {Key Payload : Type} (before : Key → Key → Bool)
    (order : StrictWeakOrder before) (head : Key × Payload)
    (tail : List (Key × Payload)) :
    FirstOptimal before (winner before head tail) (head :: tail) := by
  have first : FirstOptimal before head [head] := by
    exact ⟨[], [], rfl, by simp, by simp⟩
  exact fold_preserves_first before order tail [head] head first

theorem winner_optimal {Key Payload : Type} (before : Key → Key → Bool)
    (order : StrictWeakOrder before) (head : Key × Payload)
    (tail : List (Key × Payload)) :
    ∀ row ∈ head :: tail, ¬before row.1 (winner before head tail).1 := by
  exact FirstOptimal.optimal before order _ _ (winner_first_optimal before order head tail)

/-- Filtering the input to the winning equivalence class starts with the
exact selected row, including its payload. Distinct equivalent keys need
not be equal; this covers signed-zero and NaN representation ties. -/
theorem winner_first_equivalent {Key Payload : Type} (before : Key → Key → Bool)
    (order : StrictWeakOrder before) (head : Key × Payload)
    (tail : List (Key × Payload)) :
    ∃ rest, (head :: tail).filter (fun row =>
      StableSort.equivalent before (winner before head tail).1 row.1) =
        winner before head tail :: rest := by
  obtain ⟨priorRows, suffix, split, earlier, _⟩ := winner_first_optimal before order head tail
  have noPrefix : priorRows.filter (fun row =>
      StableSort.equivalent before (winner before head tail).1 row.1) = [] := by
    apply List.filter_eq_nil_iff.mpr
    intro row member tied
    have notBefore := (of_decide_eq_true tied).1
    exact notBefore (earlier row member)
  have self : StableSort.equivalent before (winner before head tail).1
      (winner before head tail).1 := by
    simp [StableSort.equivalent, irreflexive before order]
  refine ⟨suffix.filter (fun row =>
    StableSort.equivalent before (winner before head tail).1 row.1), ?_⟩
  rw [split, List.filter_append, noPrefix]
  simp only [List.filter_cons, self, ↓reduceIte, List.nil_append]

theorem reverse_strict_weak_order {Key : Type} (before : Key → Key → Bool)
    (order : StrictWeakOrder before) :
    StrictWeakOrder (fun a b => before b a) := by
  constructor
  · intro a b
    exact order.asymmetric b a
  · intro a b c ab bc
    exact order.negative_transitive c b a bc ab

/-- All classified NaNs precede all other keys and tie with each other. -/
def nanFirst {Key : Type} (isNaN : Key → Bool) (before : Key → Key → Bool)
    (a b : Key) : Bool :=
  if isNaN a then !isNaN b else if isNaN b then false else before a b

def minimumBefore {Key : Type} (isNaN : Key → Bool) (before : Key → Key → Bool) :=
  nanFirst isNaN before

def maximumBefore {Key : Type} (isNaN : Key → Bool) (before : Key → Key → Bool) :=
  nanFirst isNaN (fun a b => before b a)

theorem nanFirst_strict_weak_order {Key : Type} (isNaN : Key → Bool)
    (before : Key → Key → Bool) (order : StrictWeakOrder before) :
    StrictWeakOrder (nanFirst isNaN before) := by
  constructor
  · intro a b
    cases ha : isNaN a <;> cases hb : isNaN b <;>
      simp [nanFirst, ha, hb]
    simpa using order.asymmetric a b
  · intro a b c
    cases ha : isNaN a <;> cases hb : isNaN b <;> cases hc : isNaN c <;>
      simp [nanFirst, ha, hb, hc]
    simpa using order.negative_transitive a b c

/-- Both min and max use a strict weak order when the numeric relation does.
Reversing only the numeric relation keeps NaNs first in both directions. -/
theorem min_max_strict_weak_order {Key : Type} (isNaN : Key → Bool)
    (before : Key → Key → Bool) (order : StrictWeakOrder before) :
    StrictWeakOrder (minimumBefore isNaN before) ∧
      StrictWeakOrder (maximumBefore isNaN before) := by
  exact ⟨nanFirst_strict_weak_order isNaN before order,
    nanFirst_strict_weak_order isNaN _ (reverse_strict_weak_order before order)⟩

/-- A NaN accumulator cannot be replaced, even by a different NaN payload. -/
theorem nan_absorbs {Key Payload : Type} (isNaN : Key → Bool)
    (before : Key → Key → Bool) (current : Key × Payload)
    (tail : List (Key × Payload)) (nan : isNaN current.1) :
    winner (nanFirst isNaN before) current tail = current := by
  induction tail with
  | nil => rfl
  | cons next tail ih =>
    have keep : choose (nanFirst isNaN before) current next = current := by
      cases hn : isNaN next.1 <;> simp [choose, nanFirst, nan, hn]
    simpa [winner, List.foldl_cons, keep] using ih

/-- A native-style scan can return immediately on its current NaN or the
next NaN. On two numeric keys it uses the ordinary strict comparison. -/
def earlyExit {Key Payload : Type} (isNaN : Key → Bool)
    (before : Key → Key → Bool) (current : Key × Payload) :
    List (Key × Payload) → Key × Payload
  | [] => current
  | next :: tail =>
      if isNaN current.1 then current
      else if isNaN next.1 then next
      else earlyExit isNaN before (choose before current next) tail

/-- Early exit and the full NaN-first left fold return the same complete
tagged row. This part needs no ordering laws for numeric comparisons. -/
theorem earlyExit_eq_winner {Key Payload : Type} (isNaN : Key → Bool)
    (before : Key → Key → Bool) (current : Key × Payload)
    (tail : List (Key × Payload)) :
    earlyExit isNaN before current tail = winner (nanFirst isNaN before) current tail := by
  induction tail generalizing current with
  | nil => rfl
  | cons next tail ih =>
    by_cases hc : isNaN current.1
    · simp [earlyExit, hc, nan_absorbs isNaN before current (next :: tail) hc]
    · by_cases hn : isNaN next.1
      · have replace : choose (nanFirst isNaN before) current next = next := by
          simp [choose, nanFirst, hc, hn]
        simp only [earlyExit, ite_eq_right hc, ite_eq_left hn]
        change next = winner (nanFirst isNaN before)
          (choose (nanFirst isNaN before) current next) tail
        rw [replace, nan_absorbs isNaN before next tail hn]
      · have numeric : choose (nanFirst isNaN before) current next =
            choose before current next := by
          simp [choose, nanFirst, hc, hn]
        simpa [earlyExit, hc, hn, winner, List.foldl_cons, numeric] using
          ih (choose before current next)

/-- Reversing the numeric comparison gives the maximum scan; its NaN
early exit still agrees with the NaN-first fold, just as for minimum. -/
theorem min_max_earlyExit_eq_winner {Key Payload : Type} (isNaN : Key → Bool)
    (before : Key → Key → Bool) (head : Key × Payload)
    (tail : List (Key × Payload)) :
    earlyExit isNaN before head tail = winner (minimumBefore isNaN before) head tail ∧
      earlyExit isNaN (fun a b => before b a) head tail =
        winner (maximumBefore isNaN before) head tail := by
  exact ⟨earlyExit_eq_winner isNaN before head tail,
    earlyExit_eq_winner isNaN _ head tail⟩

theorem finite_choose {Key Payload : Type} (isNaN : Key → Bool)
    (before : Key → Key → Bool) (current next : Key × Payload)
    (hc : ¬isNaN current.1) (hn : ¬isNaN next.1) :
    ¬isNaN (choose before current next).1 := by
  by_cases better : before next.1 current.1 <;> simp [choose, better, hc, hn]

theorem finite_prefix_first_nan {Key Payload : Type} (isNaN : Key → Bool)
    (before : Key → Key → Bool) (priorRows : List (Key × Payload))
    (current firstNaN : Key × Payload) (tail : List (Key × Payload))
    (hc : ¬isNaN current.1) (finite : ∀ row ∈ priorRows, ¬isNaN row.1)
    (nan : isNaN firstNaN.1) :
    winner (nanFirst isNaN before) current (priorRows ++ firstNaN :: tail) = firstNaN := by
  induction priorRows generalizing current with
  | nil =>
    have replace : choose (nanFirst isNaN before) current firstNaN = firstNaN := by
      simp [choose, nanFirst, hc, nan]
    change winner (nanFirst isNaN before)
      (choose (nanFirst isNaN before) current firstNaN) tail = firstNaN
    rw [replace, nan_absorbs isNaN before firstNaN tail nan]
  | cons next priorRows ih =>
    have hn := finite next (by simp)
    have numeric : choose (nanFirst isNaN before) current next =
        choose before current next := by
      simp [choose, nanFirst, hc, hn]
    have selectedFinite := finite_choose isNaN before current next hc hn
    have rest := ih (choose before current next) selectedFinite
      (fun row member => finite row (by simp [member]))
    simpa [winner, List.foldl_cons, numeric] using rest

/-- Any non-NaN prefix followed by a first NaN and an arbitrary tail selects
that exact NaN row. The arbitrary tail may contain further NaNs. -/
theorem reduce_first_nan {Key Payload : Type} (isNaN : Key → Bool)
    (before : Key → Key → Bool) (priorRows : List (Key × Payload))
    (firstNaN : Key × Payload) (tail : List (Key × Payload))
    (finite : ∀ row ∈ priorRows, ¬isNaN row.1) (nan : isNaN firstNaN.1) :
    reduce (nanFirst isNaN before) (priorRows ++ firstNaN :: tail) = some firstNaN := by
  cases priorRows with
  | nil => simp [reduce, nan_absorbs isNaN before firstNaN tail nan]
  | cons head priorRows =>
    have selected := finite_prefix_first_nan isNaN before priorRows head firstNaN tail
      (finite head (by simp)) (fun row member => finite row (by simp [member])) nan
    simpa [reduce] using congrArg some selected

/-- The same first-NaN result holds for both minimum and maximum precedence,
irrespective of numeric order in the non-NaN prefix. -/
theorem min_max_first_nan {Key Payload : Type} (isNaN : Key → Bool)
    (before : Key → Key → Bool) (priorRows : List (Key × Payload))
    (firstNaN : Key × Payload) (tail : List (Key × Payload))
    (finite : ∀ row ∈ priorRows, ¬isNaN row.1) (nan : isNaN firstNaN.1) :
    reduce (minimumBefore isNaN before) (priorRows ++ firstNaN :: tail) = some firstNaN ∧
      reduce (maximumBefore isNaN before) (priorRows ++ firstNaN :: tail) = some firstNaN := by
  exact ⟨reduce_first_nan isNaN before priorRows firstNaN tail finite nan,
    reduce_first_nan isNaN _ priorRows firstNaN tail finite nan⟩

-- Equal best keys keep their first payload for either direction.
example : winner Insertion.intLess (3, "seed")
    [(1, "first min"), (1, "second min"), (2, "last")] = (1, "first min") := by decide

example : winner (fun a b => Insertion.intLess b a) (1, "seed")
    [(3, "first max"), (3, "second max"), (2, "last")] = (3, "first max") := by decide

#print axioms winner_first_optimal
#print axioms winner_optimal
#print axioms winner_first_equivalent
#print axioms min_max_strict_weak_order
#print axioms earlyExit_eq_winner
#print axioms min_max_earlyExit_eq_winner
#print axioms min_max_first_nan

end FirstExtremum
