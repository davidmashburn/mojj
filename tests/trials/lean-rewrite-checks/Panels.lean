import Difference

/-!
Unit-spaced trapezoids on Float64 vectors and last-axis rows. The carrier may be raw bits.
All operations include their own rounding. Only adjacent input samples have
to be finite. A panel or a running sum may overflow or become NaN.
-/
namespace Panels

universe u

structure Ops (F : Type u) where
  finite : F → Prop
  add : F → F → F
  halve : F → F
  scaleByOne : F → F
  divideByTwo : F → F

variable {F : Type u} (ops : Ops F)

-- The written fork adds the next sample to the previous one, in that order.
def written (xs : List F) : List F :=
  (List.zipWith ops.add xs.tail xs.dropLast).map ops.halve

-- The total and the prefix kernel use different final operations.
def totalPanel (right left : F) : F :=
  ops.divideByTwo (ops.scaleByOne (ops.add right left))

def prefixPanel (right left : F) : F :=
  ops.halve (ops.scaleByOne (ops.add right left))

structure Laws : Prop where
  unit : ∀ r l, ops.finite r → ops.finite l →
    ops.scaleByOne (ops.add r l) = ops.add r l
  half : ∀ r l, ops.finite r → ops.finite l →
    ops.divideByTwo (ops.add r l) = ops.halve (ops.add r l)

-- Materialize the sequence offered to the shared contiguous summation routine.
def adjacent (panel : F → F → F) (left : F) : List F → List F
  | [] => []
  | right :: rest => panel right left :: adjacent panel right rest

theorem adjacent_eq (panel : F → F → F)
    (agree : ∀ r l, ops.finite r → ops.finite l → panel r l = ops.halve (ops.add r l))
    (left : F) (rest : List F) (valid : ∀ x ∈ left :: rest, ops.finite x) :
    adjacent panel left rest = written ops (left :: rest) := by
  induction rest generalizing left with
  | nil => rfl
  | cons right rest ih =>
    have tail : ∀ x ∈ right :: rest, ops.finite x := fun x hx =>
      valid x (List.mem_cons_of_mem _ hx)
    rw [adjacent, agree right left (tail _ (by simp)) (valid _ (by simp)), ih right tail]
    cases rest <;> rfl

-- The consumer includes the final +0 and the empty result. No associativity
-- assumption permits changing the pairwise tree or replacing it with a scan.
theorem total_eq (laws : Laws ops) (pairwise : List F → F) (xs : List F)
    (valid : ∀ x ∈ xs, ops.finite x) :
    pairwise (match xs with
      | [] => []
      | left :: rest => adjacent (totalPanel ops) left rest) = pairwise (written ops xs) := by
  cases xs with
  | nil => rfl
  | cons left rest =>
    exact congrArg pairwise (adjacent_eq ops (totalPanel ops)
      (fun r l hr hl => by rw [totalPanel, laws.unit r l hr hl, laws.half r l hr hl])
      left rest valid)

-- Start at the first panel. Seeding with +0 would lose a first -0.
def step (prior : Option F) (panel : F) : F :=
  match prior with
  | none => panel
  | some acc => ops.add acc panel

def scan (prior : Option F) : List F → List F
  | [] => []
  | p :: ps => let next := step ops prior p
               next :: scan (some next) ps

def fused (prior : Option F) (left : F) : List F → List F
  | [] => []
  | right :: rest => let next := step ops prior (prefixPanel ops right left)
                     next :: fused (some next) right rest

theorem fused_scan (prior : Option F) (left : F) (rest : List F) :
    fused ops prior left rest = scan ops prior (adjacent (prefixPanel ops) left rest) := by
  induction rest generalizing prior left with
  | nil => rfl
  | cons right rest ih => rw [fused, adjacent, scan, ih]

-- Nonempty by construction. A singleton produces an empty prefix vector.
theorem prefix_eq (laws : Laws ops) (left : F) (rest : List F)
    (valid : ∀ x ∈ left :: rest, ops.finite x) :
    fused ops none left rest = scan ops none (written ops (left :: rest)) := by
  rw [fused_scan, adjacent_eq ops (prefixPanel ops) _ left rest valid]
  intro r l hr hl
  rw [prefixPanel, laws.unit r l hr hl]

section Rows

variable {G : Type} (arith : Ops G)

/-- The kernel presents one panel stream per contiguous row to its consumer. -/
def rowTotals (consume : List G → G) (rows width : Nat) (read : Nat → G) : List G :=
  (List.range rows).map fun row =>
    consume ((List.range (width - 1)).map fun col =>
      totalPanel arith (read (width * row + col + 1)) (read (width * row + col)))

/-- Rank one extracts each row before applying the written area phrase. -/
def rankedTotals (consume : List G → G) (rows width : Nat) (read : Nat → G) : List G :=
  (List.range rows).map fun row =>
    consume (written arith (Difference.lane width row read))

theorem row_bounds {rows width row col : Nat} (hr : row < rows) (hc : col < width - 1) :
    width * row + col + 1 < width * (row + 1) ∧ width * (row + 1) ≤ rows * width := by
  constructor
  · rw [Nat.mul_succ]
    omega
  · rw [Nat.mul_comm rows]
    exact Nat.mul_le_mul_left width hr

-- The same consumer sees exactly the same panel sequence, including
-- overflowed panels, without bringing a sample from the next row into play.
theorem row_totals_eq (laws : Laws arith) (consume : List G → G)
    (rows width : Nat) (read : Nat → G)
    (valid : ∀ i, i < rows * width → arith.finite (read i)) :
    rowTotals arith consume rows width read = rankedTotals arith consume rows width read := by
  unfold rowTotals rankedTotals
  apply List.map_congr_left
  intro row hr
  apply congrArg consume
  change _ = (Difference.adjacent arith.add (Difference.lane width row read)).map arith.halve
  rw [Difference.lane_adjacent, List.map_map]
  apply List.map_congr_left
  intro col hc
  have bounds := row_bounds (List.mem_range.mp hr) (List.mem_range.mp hc)
  have right := valid _ (Nat.lt_of_lt_of_le bounds.1 bounds.2)
  have left := valid (width * row + col) (by omega)
  simp only [Function.comp_apply, totalPanel, laws.unit _ _ right left, laws.half _ _ right left]

theorem frame_length (consume : List G → G) (rows width : Nat) (read : Nat → G) :
    (rankedTotals arith consume rows width read).length = rows := by
  simp [rankedTotals]

end Rows

#print axioms row_bounds
#print axioms row_totals_eq
#print axioms frame_length
#print axioms total_eq
#print axioms prefix_eq

end Panels
