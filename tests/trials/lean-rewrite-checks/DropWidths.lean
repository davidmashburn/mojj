import DropTake

/-!
The `widths` phrase in drop-take.mojj: decrement the shape, take the
nonnegative control tally with zero fill, then increment. `axisWidths`
independently specifies the first k axes, promoting a scalar with ones.
Non-scalars require k ≤ rank; scalar k and empty controls are unrestricted.
List lengths use Nat; representing the tally itself requires k ≤ Int64.MAX.
This proves the list arithmetic, not noun allocation, parsing or copying.
-/
namespace DropWidths

def take0 (k : Nat) (xs : List Int) : List Int :=
  (xs ++ List.replicate k 0).take k

def widths (k : Nat) (shape : List Int) : List Int :=
  (take0 k (shape.map (· - 1))).map (· + 1)

def axisWidths (k : Nat) (shape : List Int) : List Int :=
  if shape = [] then List.replicate k 1 else shape.take k

def int64 (n : Int) : Prop := -(2^63) ≤ n ∧ n ≤ DropTake.limit

-- Unlike a direct take of shape, the missing entries become ones.
theorem widths_eq (k : Nat) (shape : List Int) :
    widths k shape = shape.take k ++ List.replicate (k - shape.length) 1 := by
  simp [widths, take0, List.map_take, List.map_append, List.map_map,
    Function.comp_def, List.take_append, List.take_replicate,
    Nat.min_eq_left (Nat.sub_le k _)]

theorem widths_valid (k : Nat) (shape : List Int)
    (axes : shape = [] ∨ k ≤ shape.length) :
    widths k shape = axisWidths k shape := by
  rw [widths_eq]
  rcases axes with rfl | axes
  · simp [axisWidths]
  · by_cases scalar : shape = []
    · simp [axisWidths, scalar]
    · simp [axisWidths, scalar, Nat.sub_eq_zero_of_le axes]

theorem widths_length (k : Nat) (shape : List Int) :
    (widths k shape).length = k := by
  simp only [widths, take0, List.length_map, List.length_take,
    List.length_append, List.length_replicate]
  omega

theorem empty_controls (shape : List Int) : widths 0 shape = [] := by
  simp [widths, take0]

theorem scalar_widths (k : Nat) : widths k [] = List.replicate k 1 := by
  simp [widths_eq]

theorem tally_fits (k : Nat) (fits : (k : Int) ≤ DropTake.limit) :
    int64 k := by
  unfold int64
  omega

-- Include every decremented shape entry, even one later discarded by take.
theorem widths_stages_fit (k : Nat) (shape : List Int)
    (valid : ∀ n ∈ shape, 0 ≤ n ∧ n ≤ DropTake.limit) :
    (∀ d ∈ shape.map (· - 1), int64 d) ∧
    (∀ d ∈ take0 k (shape.map (· - 1)), int64 d) ∧
    (∀ n ∈ widths k shape, 0 ≤ n ∧ n ≤ DropTake.limit) := by
  have dec : ∀ d ∈ shape.map (· - 1), int64 d := by
    intro d hd
    obtain ⟨n, hn, rfl⟩ := List.mem_map.mp hd
    have := valid n hn
    unfold int64 DropTake.limit at *
    omega
  refine ⟨dec, ?_, ?_⟩
  · intro d hd
    rcases List.mem_append.mp (List.mem_of_mem_take hd) with hd | hd
    · exact dec d hd
    · have hd := (List.mem_replicate.mp hd).2
      subst d
      unfold int64 DropTake.limit
      omega
  · intro n hn
    rw [widths_eq] at hn
    rcases List.mem_append.mp hn with hn | hn
    · exact valid n (List.mem_of_mem_take hn)
    · have hn := (List.mem_replicate.mp hn).2
      subst n
      unfold DropTake.limit
      omega

-- Preserve the actual map/zip stages: direction, shift, sign change, mask.
def signedCounts (cs ns : List Int) : List Int :=
  let directions := cs.map DropTake.direction
  let shifted := List.zipWith (· + ·) cs (List.zipWith (· * ·) directions ns)
  List.zipWith (fun c s => s * (if (c < 0) ↔ (s < 0) then 0 else 1)) cs shifted

theorem signedCounts_eq (cs ns : List Int) :
    signedCounts cs ns = List.zipWith DropTake.retained cs ns := by
  induction cs generalizing ns with
  | nil => rfl
  | cons c cs ih =>
    cases ns with
    | nil => rfl
    | cons n ns =>
      change DropTake.phrase c n :: signedCounts cs ns =
        DropTake.retained c n :: List.zipWith DropTake.retained cs ns
      rw [DropTake.phrase_eq_retained, ih]

theorem dropByTake_counts (cs shape : List Int)
    (axes : shape = [] ∨ cs.length ≤ shape.length) :
    signedCounts cs (widths cs.length shape) =
      List.zipWith DropTake.retained cs (axisWidths cs.length shape) ∧
    (signedCounts cs (widths cs.length shape)).length = cs.length := by
  constructor
  · rw [signedCounts_eq, widths_valid _ _ axes]
  · rw [signedCounts_eq, List.length_zipWith, widths_length, Nat.min_self]

-- These bounds cover every aligned pair, including Int64.MIN controls.
theorem signed_stages_fit (cs shape : List Int)
    (controls : ∀ c ∈ cs, int64 c)
    (valid : ∀ n ∈ shape, 0 ≤ n ∧ n ≤ DropTake.limit)
    (c n : Int) (hc : c ∈ cs) (hn : n ∈ widths cs.length shape) :
    int64 (DropTake.direction c * n) ∧
    int64 (DropTake.shifted c n) ∧ int64 (DropTake.phrase c n) := by
  obtain ⟨lo, hi⟩ := controls c hc
  obtain ⟨nonneg, fits⟩ := (widths_stages_fit _ _ valid).2.2 n hn
  obtain ⟨dl, dh, sl, sh, pl, ph⟩ := DropTake.signed_fits c n lo hi nonneg fits
  refine ⟨⟨?_, dh⟩, ⟨sl, sh⟩, ⟨pl, ph⟩⟩
  unfold DropTake.limit at *
  omega

end DropWidths

#print axioms DropWidths.widths_eq
#print axioms DropWidths.widths_valid
#print axioms DropWidths.widths_length
#print axioms DropWidths.empty_controls
#print axioms DropWidths.scalar_widths
#print axioms DropWidths.tally_fits
#print axioms DropWidths.widths_stages_fit
#print axioms DropWidths.signedCounts_eq
#print axioms DropWidths.dropByTake_counts
#print axioms DropWidths.signed_stages_fit
