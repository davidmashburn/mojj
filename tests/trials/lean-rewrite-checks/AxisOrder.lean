import Init

/-!
The pure axis-order model used by dyadic transpose: leave unselected axes
in their original order, then append the normalized selected axes.

This proves list properties. It does not verify integer normalization,
the Mojo loops, or the array-transposition implementation.
-/

namespace AxisOrder

def order (n : Nat) (selected : List Nat) : List Nat :=
  ((List.range n).filter fun axis => axis ∉ selected) ++ selected

/-- A duplicate-free list filling an equal-length list determines a permutation. -/
theorem perm_of_nodup_subset_length_eq {xs ys : List Nat}
    (distinct : xs.Nodup) (covers : xs ⊆ ys)
    (sameLength : xs.length = ys.length) : xs.Perm ys := by
  induction xs generalizing ys with
  | nil =>
      have empty : ys = [] := List.length_eq_zero_iff.mp sameLength.symm
      subst ys
      exact .nil
  | cons axis xs ih =>
      obtain ⟨fresh, distinct⟩ := List.nodup_cons.mp distinct
      have present : axis ∈ ys := covers (by simp)
      have remaining : xs ⊆ ys.erase axis := by
        intro other member
        apply (List.mem_erase_of_ne ?_).mpr
          (covers (List.mem_cons_of_mem axis member))
        intro equal
        exact fresh (equal ▸ member)
      have shorter : xs.length = (ys.erase axis).length := by
        have := List.length_erase_of_mem present
        simp only [List.length_cons] at sameLength
        omega
      exact ((ih distinct remaining shorter).cons axis).trans
        (List.perm_cons_erase present).symm

/-- Every source axis occurs, even before the duplicate/range checks. -/
theorem range_subset_order (n : Nat) (selected : List Nat) :
    List.range n ⊆ order n selected := by
  intro axis member
  by_cases chosen : axis ∈ selected
  · exact List.mem_append_right _ chosen
  · exact List.mem_append_left _ (List.mem_filter.mpr ⟨member, by simpa⟩)

/-- With normalized in-range inputs, the order contains exactly the source axes. -/
theorem mem_order_iff {n axis : Nat} {selected : List Nat}
    (inRange : ∀ axis ∈ selected, axis < n) :
    axis ∈ order n selected ↔ axis < n := by
  constructor
  · intro member
    rcases List.mem_append.mp member with member | member
    · exact List.mem_range.mp (List.mem_filter.mp member).1
    · exact inRange axis member
  · intro bound
    exact range_subset_order n selected (List.mem_range.mpr bound)

/-- Filtering preserves distinctness; the filtered and selected axes are disjoint. -/
theorem order_nodup {n : Nat} {selected : List Nat}
    (distinct : selected.Nodup) : (order n selected).Nodup := by
  apply List.nodup_append.mpr
  refine ⟨(List.filter_sublist).nodup List.nodup_range, distinct, ?_⟩
  intro axis unselected other chosen equal
  have fresh : axis ∉ selected := by
    simpa using (List.mem_filter.mp unselected).2
  exact fresh (equal ▸ chosen)

/-- A normalized, distinct selection produces a permutation of all source axes. -/
theorem order_perm {n : Nat} {selected : List Nat}
    (inRange : ∀ axis ∈ selected, axis < n)
    (distinct : selected.Nodup) :
    (order n selected).Perm (List.range n) := by
  apply (List.perm_ext_iff_of_nodup (order_nodup distinct) List.nodup_range).mpr
  intro axis
  exact (mem_order_iff inRange).trans List.mem_range.symm

/-- Once normalization has checked bounds, length alone rejects all duplicates. -/
theorem length_eq_iff_nodup {n : Nat} {selected : List Nat}
    (inRange : ∀ axis ∈ selected, axis < n) :
    (order n selected).length = n ↔ selected.Nodup := by
  constructor
  · intro sameLength
    have permutation := perm_of_nodup_subset_length_eq List.nodup_range
      (range_subset_order n selected) (by simpa using sameLength.symm)
    exact (List.nodup_append.mp (permutation.nodup List.nodup_range)).2.1
  · intro distinct
    simpa using (order_perm inRange distinct).length_eq

theorem order_empty (n : Nat) : order n [] = List.range n := by
  simp [order]

/-- Selecting every axis in source order is the identity order. -/
theorem order_all (n : Nat) : order n (List.range n) = List.range n := by
  simp [order]

end AxisOrder

#print axioms AxisOrder.perm_of_nodup_subset_length_eq
#print axioms AxisOrder.range_subset_order
#print axioms AxisOrder.mem_order_iff
#print axioms AxisOrder.order_nodup
#print axioms AxisOrder.order_perm
#print axioms AxisOrder.length_eq_iff_nodup
#print axioms AxisOrder.order_empty
#print axioms AxisOrder.order_all
