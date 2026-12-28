import CopySites

/-!
The integer guards of `_copy_input` after storage and leading-axis validation.
Counts arrive signed. The loop rejects a negative count before converting it
and checks the remaining space before adding. Division avoids materializing
a potentially overflowing product. The model excludes allocation failures,
the final destination size check and the implementation of Mojo integers.
-/
namespace CopyCapacity
open CopySites

def scan (capacity : Nat) : Nat → List Int → Option Nat
  | total, [] => some total
  | total, x :: xs =>
    if x < 0 ∨ capacity - total < x.toNat then none
    else scan capacity (total + x.toNat) xs

theorem scan_spec (cap start : Nat) (xs : List Int) (total : Nat) (hs : start ≤ cap) :
    scan cap start xs = some total ↔
      (∀ x ∈ xs, 0 ≤ x) ∧ total = start + (xs.map Int.toNat).sum ∧ total ≤ cap := by
  induction xs generalizing start with
  | nil => simp [scan, eq_comm]; omega
  | cons x xs ih =>
    rw [scan]
    simp only [List.forall_mem_cons, List.map_cons, List.sum_cons]
    split
    · simp only [reduceCtorEq, false_iff]; omega
    · rw [ih _ (by omega)]
      grind

def accepts (cap : Nat) (xs : List Int) : Prop :=
  ∃ total, scan cap 0 xs = some total ∧ (total = 0 ∨ xs.length ≤ cap / total)

theorem accepts_iff (cap : Nat) (xs : List Int) :
    accepts cap xs ↔
      (∀ x ∈ xs, 0 ≤ x) ∧ (xs.map Int.toNat).sum ≤ cap ∧
      xs.length * (xs.map Int.toNat).sum ≤ cap := by
  have table (t : Nat) : (t = 0 ∨ xs.length ≤ cap / t) ↔ xs.length * t ≤ cap := by
    by_cases h : t = 0
    · simp [h]
    · simp [h, Nat.le_div_iff_mul_le (Nat.pos_of_ne_zero h)]
  simp only [accepts, scan_spec _ _ _ _ (Nat.zero_le _), Nat.zero_add, table]
  constructor
  · rintro ⟨_, ⟨h, rfl, ht⟩, hp⟩
    exact ⟨h, ht, hp⟩
  · rintro ⟨h, ht, hp⟩
    exact ⟨_, ⟨h, rfl, ht⟩, hp⟩

/-- Every intermediate sum in a right fold over a prefix is a contiguous
    segment. Nonnegativity lets the final size bound cover every segment. -/
theorem segment {cap : Nat} (pre middle post : List Int)
    (h : accepts cap (pre ++ middle ++ post)) :
    0 ≤ middle.sum ∧ middle.sum ≤ (cap : Int) := by
  have ok := (accepts_iff _ _).mp h
  have signed (xs : List Int) (hx : ∀ x ∈ xs, 0 ≤ x) :
      xs.sum = ((xs.map Int.toNat).sum : Int) := by
    induction xs with
    | nil => simp
    | cons x xs ih =>
      rw [List.forall_mem_cons] at hx
      simp [ih hx.2, Int.toNat_of_nonneg hx.1]
  rw [signed middle (fun x hx => ok.1 x (by simp [hx]))]
  have bound := ok.2.1
  simp only [List.map_append, List.sum_append] at bound
  omega

theorem endpoints (xs : List Nat) : ∀ e ∈ ends xs, e ≤ xs.sum := by
  induction xs with
  | nil => simp [ends]
  | cons x xs ih =>
    simp only [ends, List.forall_mem_cons, List.forall_mem_map, List.sum_cons]
    exact ⟨Nat.le_add_right _ _, fun y hy => Nat.add_le_add_left (ih y hy) x⟩

/-- Eight-byte sites and table cells each fit the signed 64-bit byte limit.
    An actual selected row must also be representable, even when runs are empty. -/
theorem sizes (xs : List Int) (h : accepts ((2^63 - 1) / 8) xs) :
    let counts := xs.map Int.toNat
    counts.sum * 8 ≤ 2^63 - 1 ∧
    counts.length * counts.sum * 8 ≤ 2^63 - 1 ∧
    (∀ e ∈ ends counts, e ≤ 2^63 - 1) ∧
    (∀ j < counts.sum, itemAt counts j < 2^63 - 1) := by
  have ok := (accepts_iff _ _).mp h
  intro counts
  have sites : counts.sum ≤ (2^63 - 1) / 8 := ok.2.1
  have cells : counts.length * counts.sum ≤ (2^63 - 1) / 8 := by
    simpa only [counts, List.length_map] using ok.2.2
  refine ⟨by omega, by omega, fun e he => ?_, fun j hj => ?_⟩
  · have := endpoints counts e he
    omega
  · have lt := itemAt_lt_length counts j hj
    have le := Nat.mul_le_mul_left counts.length (show 1 ≤ counts.sum by omega)
    rw [Nat.mul_one] at le
    omega

end CopyCapacity

#print axioms CopyCapacity.scan_spec
#print axioms CopyCapacity.accepts_iff
#print axioms CopyCapacity.segment
#print axioms CopyCapacity.endpoints
#print axioms CopyCapacity.sizes
