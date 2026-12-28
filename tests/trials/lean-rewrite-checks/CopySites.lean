import CopyItems

/-!
The inclusive prefix/comparison construction from copy-gather.mojj.
Natural counts model the already validated nonnegative copy counts.
`ends` includes each row's endpoint, including repeated endpoints for zero
counts.  At output site `j`, `itemAt` counts endpoints at most `j`.
`repeatedFrom` independently enumerates each row and repeats its index.
This is a list/Nat model, not a proof of the Mojo runtime or integer bounds.
-/

namespace CopySites

def ends : List Nat → List Nat
  | [] => []
  | count :: counts => count :: (ends counts).map (count + ·)

def itemAt (counts : List Nat) (site : Nat) : Nat :=
  (ends counts).countP (fun endpoint => decide (endpoint ≤ site))

def itemIndices (counts : List Nat) : List Nat :=
  (List.range counts.sum).map (itemAt counts)

def repeatedFrom (first : Nat) (counts : List Nat) : List Nat :=
  (counts.zipIdx first).flatMap fun row => List.replicate row.1 row.2

def repeated (counts : List Nat) : List Nat :=
  repeatedFrom 0 counts

theorem repeatedFrom_cons (first count : Nat) (counts : List Nat) :
    repeatedFrom first (count :: counts) =
      List.replicate count first ++ repeatedFrom (first + 1) counts := by
  simp [repeatedFrom]

theorem itemAt_before (count : Nat) (counts : List Nat) (site : Nat)
    (before : site < count) : itemAt (count :: counts) site = 0 := by
  have head : ¬count ≤ site := by omega
  simp only [itemAt, ends, List.countP_cons, List.countP_map]
  simp only [head, decide_false, Bool.false_eq_true, ↓reduceIte, Nat.add_zero]
  apply List.countP_eq_zero.mpr
  intro endpoint _
  simp only [Function.comp_apply, Bool.not_eq_true, decide_eq_false_iff_not]
  omega

theorem itemAt_after (count : Nat) (counts : List Nat) (site : Nat) :
    itemAt (count :: counts) (count + site) = itemAt counts site + 1 := by
  simp [itemAt, ends, Function.comp_def]

theorem itemAt_eq_sum_comparisons (counts : List Nat) (site : Nat) :
    itemAt counts site =
      ((ends counts).map fun endpoint => if endpoint ≤ site then 1 else 0).sum := by
  unfold itemAt
  generalize ends counts = endpoints
  induction endpoints with
  | nil => rfl
  | cons endpoint endpoints ih =>
    simp only [List.countP_cons, List.map_cons, List.sum_cons, ih]
    by_cases passed : endpoint ≤ site <;> simp [passed, Nat.add_comm]

theorem itemAt_lt_length (counts : List Nat) (site : Nat)
    (valid : site < counts.sum) : itemAt counts site < counts.length := by
  induction counts generalizing site with
  | nil => simp at valid
  | cons count counts ih =>
    by_cases before : site < count
    · rw [itemAt_before count counts site before]
      simp
    · have splitSite : site = count + (site - count) := by omega
      have tailValid : site - count < counts.sum := by
        simp only [List.sum_cons] at valid
        omega
      rw [splitSite, itemAt_after]
      have tailBound := ih (site - count) tailValid
      simp only [List.length_cons]
      omega

theorem sites_eq_repeatedFrom (counts : List Nat) (first : Nat) :
    (List.range counts.sum).map (fun site => first + itemAt counts site) =
      repeatedFrom first counts := by
  induction counts generalizing first with
  | nil => simp [repeatedFrom]
  | cons count counts ih =>
    rw [List.sum_cons, List.range_add, List.map_append, List.map_map,
      repeatedFrom_cons]
    have initial :
        (List.range count).map (fun site => first + itemAt (count :: counts) site) =
          List.replicate count first := by
      calc
        _ = (List.range count).map (fun _ => first) := by
          apply List.map_congr_left
          intro site hsite
          rw [itemAt_before count counts site (List.mem_range.mp hsite), Nat.add_zero]
        _ = _ := by rw [List.map_const', List.length_range]
    rw [initial]
    congr 1
    calc
      _ = (List.range counts.sum).map (fun site => first + 1 + itemAt counts site) := by
        apply List.map_congr_left
        intro site _
        simp only [Function.comp_apply, itemAt_after]
        omega
      _ = _ := ih (first + 1)

theorem itemIndices_eq_repeated (counts : List Nat) :
    itemIndices counts = repeated counts := by
  simpa [itemIndices, repeated] using sites_eq_repeatedFrom counts 0

theorem repeatedFrom_range (items first : Nat) (count : Nat → Nat) :
    repeatedFrom first ((List.range items).map count) =
      (List.range items).flatMap (fun i => List.replicate (count i) (first + i)) := by
  induction items generalizing first count with
  | zero => simp [repeatedFrom]
  | succ items ih =>
    simp only [List.range_succ_eq_map, List.map_cons, List.map_map,
      repeatedFrom_cons, List.flatMap_cons, List.flatMap_map]
    rw [ih]
    simp only [Function.comp_apply, Nat.add_zero]
    congr 1
    congr 1
    funext i
    congr 1
    omega

theorem itemIndices_eq_positions (items : Nat) (count : Nat → Nat) :
    itemIndices ((List.range items).map count) =
      (List.range items).flatMap (fun i => List.replicate (count i) i) := by
  rw [itemIndices_eq_repeated]
  simpa [repeated] using repeatedFrom_range items 0 count

/-- An inclusive scan, comparison table, column sums and gather emit
    the same atoms as copying consecutive rows, including zero-width rows. -/
theorem gather_eq_copy {α : Type} (read : Nat → α) (items width : Nat)
    (count : Nat → Nat) :
    Gather.gather ((List.range (items * width)).map read) items width
      ((itemIndices ((List.range items).map count)).map Int.ofNat) =
    some (CopyItems.loop read width items id count) := by
  rw [itemIndices_eq_positions]
  exact CopyItems.copy_eq read items width items id count (fun _ hi => hi)

end CopySites

#print axioms CopySites.repeatedFrom_cons
#print axioms CopySites.itemAt_before
#print axioms CopySites.itemAt_after
#print axioms CopySites.itemAt_eq_sum_comparisons
#print axioms CopySites.itemAt_lt_length
#print axioms CopySites.sites_eq_repeatedFrom
#print axioms CopySites.itemIndices_eq_repeated
#print axioms CopySites.repeatedFrom_range
#print axioms CopySites.itemIndices_eq_positions

#print axioms CopySites.gather_eq_copy
