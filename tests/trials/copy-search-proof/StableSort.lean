import Insertion

/-!
A list model of the constructive stable insertion sort. Each row contains a
comparison key and an arbitrary payload. The right fold processes the input
from right to left, inserting each row before the first existing row that is
not strictly below its key. Consequently earlier tied rows stay earlier.

This proves the pure list algorithm, not its S/K encoding, Mojo execution,
array layout, allocation, or floating-point comparator implementation.
-/
namespace StableSort

/-- Scan the rows strictly below the new key, then insert before the
first remaining row. The key and payload always move together. -/
def insert {Key Payload : Type} (before : Key → Key → Bool)
    (key : Key × Payload) : List (Key × Payload) → List (Key × Payload)
  | [] => [key]
  | row :: rows =>
      if before row.1 key.1 then row :: insert before key rows
      else key :: row :: rows

/-- The fold direction and the insertion tie rule jointly determine stability. -/
def sort {Key Payload : Type} (before : Key → Key → Bool)
    (rows : List (Key × Payload)) : List (Key × Payload) :=
  rows.foldr (insert before) []

/-- Every earlier row is no greater than every later row. This is stronger
than checking only adjacent rows. -/
def Sorted {Key Payload : Type} (before : Key → Key → Bool)
    (rows : List (Key × Payload)) : Prop :=
  rows.Pairwise (fun earlier later => ¬before later.1 earlier.1)

/-- Comparator equivalence permits distinct stored keys, such as signed zeros
or NaN representations, to belong to the same stable subsequence. -/
def equivalent {Key : Type} (before : Key → Key → Bool) (a b : Key) : Bool :=
  decide (¬before a b ∧ ¬before b a)

def boolLess (a b : Bool) : Bool := !a && b

theorem bool_strict_order : Insertion.StrictWeakOrder boolLess := by
  constructor
  · intro a b
    cases a <;> cases b <;> decide
  · intro a b c
    cases a <;> cases b <;> cases c <;> decide

theorem insert_perm {Key Payload : Type} (before : Key → Key → Bool)
    (key : Key × Payload) (rows : List (Key × Payload)) :
    (insert before key rows).Perm (key :: rows) := by
  induction rows with
  | nil => exact .refl _
  | cons row rows ih =>
    by_cases prior : before row.1 key.1
    · simp only [insert, ite_eq_left prior]
      exact (ih.cons row).trans (.swap key row rows)
    · simp only [insert, ite_eq_right prior]
      exact .refl _

theorem insert_sorted {Key Payload : Type} (before : Key → Key → Bool)
    (order : Insertion.StrictWeakOrder before) (key : Key × Payload)
    (rows : List (Key × Payload)) (sorted : Sorted before rows) :
    Sorted before (insert before key rows) := by
  induction rows with
  | nil => simp [insert, Sorted]
  | cons row rows ih =>
    obtain ⟨head, tail⟩ := List.pairwise_cons.mp sorted
    by_cases prior : before row.1 key.1
    · simp only [insert, ite_eq_left prior]
      apply List.Pairwise.cons
      · intro later inside
        have member := (insert_perm before key rows).mem_iff.mp inside
        rcases List.mem_cons.mp member with first | rest
        · subst later
          exact order.asymmetric row.1 key.1 prior
        · exact head later rest
      · exact ih tail
    · simp only [insert, ite_eq_right prior]
      apply List.Pairwise.cons
      · intro later inside
        rcases List.mem_cons.mp inside with first | rest
        · subst later
          exact prior
        · exact order.negative_transitive later.1 row.1 key.1 (head later rest) prior
      · exact sorted

/-- Insertion preserves every row, with its payload and its multiplicity. -/
theorem sort_perm {Key Payload : Type} (before : Key → Key → Bool)
    (rows : List (Key × Payload)) : (sort before rows).Perm rows := by
  induction rows with
  | nil => exact .refl _
  | cons row rows ih =>
    change (insert before row (sort before rows)).Perm (row :: rows)
    exact (insert_perm before row (sort before rows)).trans (ih.cons row)

/-- Strict weak order laws suffice; no total order or equality of tied keys
is assumed. -/
theorem sort_sorted {Key Payload : Type} (before : Key → Key → Bool)
    (order : Insertion.StrictWeakOrder before) (rows : List (Key × Payload)) :
    Sorted before (sort before rows) := by
  induction rows with
  | nil => exact .nil
  | cons row rows ih =>
    exact insert_sorted before order row (sort before rows) ih

/-- A selected set whose members never compare strictly preserves its entire
subsequence through one insertion. No sorted-input assumption is needed. -/
theorem filter_insert {Key Payload : Type} (before : Key → Key → Bool)
    (keep : Key × Payload → Bool)
    (neverBefore : ∀ a b, keep a → keep b → ¬before a.1 b.1)
    (key : Key × Payload) (rows : List (Key × Payload)) :
    (insert before key rows).filter keep = (key :: rows).filter keep := by
  induction rows with
  | nil => rfl
  | cons row rows ih =>
    by_cases prior : before row.1 key.1
    · by_cases selected : keep key
      · have excluded : ¬keep row := fun chosen =>
          neverBefore row key chosen selected prior
        simp [insert, prior, ih, selected, excluded]
      · simp [insert, prior, List.filter_cons, ih, selected]
    · simp only [insert, ite_eq_right prior]

/-- Exact list equality, rather than a permutation, records relative order
and preserves payloads even when they have no equality operation. -/
theorem filter_sort {Key Payload : Type} (before : Key → Key → Bool)
    (keep : Key × Payload → Bool)
    (neverBefore : ∀ a b, keep a → keep b → ¬before a.1 b.1)
    (rows : List (Key × Payload)) :
    (sort before rows).filter keep = rows.filter keep := by
  induction rows with
  | nil => rfl
  | cons row rows ih =>
    change (insert before row (sort before rows)).filter keep = (row :: rows).filter keep
    rw [filter_insert before keep neverBefore]
    simp only [List.filter_cons, ih]

theorem equivalent_not_before {Key : Type} (before : Key → Key → Bool)
    (order : Insertion.StrictWeakOrder before) (pivot a b : Key)
    (left : equivalent before pivot a) (right : equivalent before pivot b) :
    ¬before a b := by
  simp only [equivalent, decide_eq_true_eq] at left right
  exact order.negative_transitive a pivot b left.2 right.1

/-- Stability for all comparator-equivalent keys, including keys that are
different stored values. The whole tagged-row subsequence is unchanged. -/
theorem sort_stable {Key Payload : Type} (before : Key → Key → Bool)
    (order : Insertion.StrictWeakOrder before) (pivot : Key)
    (rows : List (Key × Payload)) :
    (sort before rows).filter (fun row => equivalent before pivot row.1) =
      rows.filter (fun row => equivalent before pivot row.1) := by
  apply filter_sort
  intro a b left right
  exact equivalent_not_before before order pivot a.1 b.1 left right

/-- In particular, each literal equal-key subsequence is preserved. Equality
is required only on keys; the payload type remains arbitrary. -/
theorem sort_stable_equal {Key Payload : Type} [DecidableEq Key]
    (before : Key → Key → Bool) (order : Insertion.StrictWeakOrder before)
    (pivot : Key) (rows : List (Key × Payload)) :
    (sort before rows).filter (fun row => decide (row.1 = pivot)) =
      rows.filter (fun row => decide (row.1 = pivot)) := by
  apply filter_sort
  intro a b left right prior
  have leftKey : a.1 = pivot := by simpa using left
  have rightKey : b.1 = pivot := by simpa using right
  rw [leftKey, rightKey] at prior
  exact order.asymmetric pivot pivot prior prior

/-- The complete model contract: sorted output, permutation, and unchanged
subsequences for every comparator-equivalence class. -/
theorem sort_correct {Key Payload : Type} (before : Key → Key → Bool)
    (order : Insertion.StrictWeakOrder before) (rows : List (Key × Payload)) :
    Sorted before (sort before rows) ∧
      (sort before rows).Perm rows ∧
      ∀ pivot, (sort before rows).filter (fun row => equivalent before pivot row.1) =
        rows.filter (fun row => equivalent before pivot row.1) := by
  exact ⟨sort_sorted before order rows, sort_perm before rows,
    fun pivot => sort_stable before order pivot rows⟩

-- This boundary example distinguishes the right fold and before-ties rule
-- from variants that reverse equal-key payloads.
example : sort Insertion.intLess [(2, "a"), (1, "b"), (2, "c"), (1, "d")] =
    [(1, "b"), (1, "d"), (2, "a"), (2, "c")] := by decide

#print axioms insert_sorted
#print axioms sort_perm
#print axioms sort_sorted
#print axioms sort_stable
#print axioms sort_stable_equal
#print axioms sort_correct

end StableSort
