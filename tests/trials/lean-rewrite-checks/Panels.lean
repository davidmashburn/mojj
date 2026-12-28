import Init

/-!
Unit-spaced trapezoids on one Float64 vector. The carrier may be raw bits.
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

#print axioms total_eq
#print axioms prefix_eq

end Panels
