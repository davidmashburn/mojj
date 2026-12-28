import GateBasis

/-!
Exact single-gate classifications for the four-row Boolean model used by
`primitive-basis/boolean.py`. A code's binary digits are ordered `00,01,10,11`,
so `8` is NOR and `14` is NAND. Constants are extra inputs wired to fixed values.

Each mask below is an inductive invariant: bit `t` admits truth-table code `t`.
The kernel checks that the initial tables belong and composition preserves the
mask. Structural induction therefore covers expressions of every finite depth;
the certificates are not a search-depth cutoff. Explicit terms establish all
positive cases. No claim about Mojo execution or performance follows here.
-/
namespace GateClassification
open GateBasis
abbrev Table := Fin 16

def gateOfTable (t : Table) (x y : Bool) : Bool :=
  t.val / (if x then if y then 1 else 2 else if y then 4 else 8) % 2 == 1

def tableOfGate (g : Gate) : Table :=
  ⟨8 * (g false false).toNat + 4 * (g false true).toNat +
    2 * (g true false).toNat + (g true true).toNat, by
    cases h₀ : g false false <;> cases h₁ : g false true <;>
      cases h₂ : g true false <;> cases h₃ : g true true <;> decide⟩

def compose (g a b : Table) : Table :=
  tableOfGate fun x y => gateOfTable g (gateOfTable a x y) (gateOfTable b x y)

-- The 32 invariant certificates: 16 gates, with and without fixed inputs.
def closureMask (constants : Bool) (g : Table) : Nat :=
  match constants, g.val with
  | false, 0 => 41
  | false, 1 => 42
  | false, 2 => 63
  | false, 3 => 40
  | false, 4 => 63
  | false, 5 => 40
  | false, 6 => 105
  | false, 7 => 168
  | false, 8 => 65535
  | false, 9 => 33320
  | false, 10 => 5160
  | false, 11 => 43176
  | false, 12 => 5160
  | false, 13 => 43176
  | false, 14 => 65535
  | false, 15 => 32808
  | true, 0 => 32809
  | true, 1 => 32811
  | true, 2 => 65535
  | true, 3 => 32809
  | true, 4 => 65535
  | true, 5 => 32809
  | true, 6 => 38505
  | true, 7 => 32937
  | true, 8 => 65535
  | true, 9 => 38505
  | true, 10 => 37929
  | true, 11 => 65535
  | true, 12 => 37929
  | true, 13 => 65535
  | true, 14 => 65535
  | true, 15 => 32809
  | _, _ => 0

def allowed (constants : Bool) (g t : Table) : Bool :=
  (closureMask constants g).testBit t.val

set_option maxRecDepth 4096
set_option maxHeartbeats 8000000

theorem projections_allowed : ∀ c : Bool, ∀ g : Table,
    allowed c g 3 = true ∧ allowed c g 5 = true := by decide

theorem compose_allowed : ∀ c : Bool, ∀ g a b : Table,
    allowed c g a = true → allowed c g b = true →
    allowed c g (compose g a b) = true := by decide

theorem gateOfTable_tableOfGate (g : Gate) (x y : Bool) :
    gateOfTable (tableOfGate g) x y = g x y := by
  cases x <;> cases y <;>
    cases h₀ : g false false <;> cases h₁ : g false true <;>
    cases h₂ : g true false <;> cases h₃ : g true true <;>
      simp [gateOfTable, tableOfGate, h₀, h₁, h₂, h₃] <;> decide

theorem tableOfGate_compose (g : Table) (a b : Gate) :
    tableOfGate (fun x y => gateOfTable g (a x y) (b x y)) =
      compose g (tableOfGate a) (tableOfGate b) := by
  simp [compose, gateOfTable_tableOfGate]

theorem eval_allowed {ι : Type} (c : Bool) (g : Table) (inputs : ι → Gate)
    (h : ∀ i, allowed c g (tableOfGate (inputs i)) = true) (e : Expr ι) :
    allowed c g (tableOfGate (fun x y =>
      eval (gateOfTable g) (fun i => inputs i x y) e)) = true := by
  induction e with
  | input i => exact h i
  | gate a b ha hb =>
    change allowed c g (tableOfGate (fun x y => gateOfTable g
      (eval (gateOfTable g) (fun i => inputs i x y) a)
      (eval (gateOfTable g) (fun i => inputs i x y) b))) = true
    rw [tableOfGate_compose]
    exact compose_allowed c g _ _ ha hb

def wireInputs (i : Bool) (x y : Bool) : Bool := if i then y else x

def constantInputs (i : Fin 4) (x y : Bool) : Bool :=
  match i.val with
  | 0 => x
  | 1 => y
  | 2 => false
  | _ => true

def ExpressesNand {ι : Type} (g : Table) (inputs : ι → Gate) : Prop :=
  ∃ e : Expr ι, ∀ x y,
    eval (gateOfTable g) (fun i => inputs i x y) e = nand x y

theorem wires_allowed (g : Table) (i : Bool) :
    allowed false g (tableOfGate (wireInputs i)) = true := by
  cases i
  · exact (projections_allowed false g).1
  · exact (projections_allowed false g).2

theorem constants_allowed : ∀ (g : Table) (i : Fin 4),
    allowed true g (tableOfGate (constantInputs i)) = true := by decide

theorem nand_allowed_wires : ∀ g : Table,
    allowed false g 14 = true ↔ g = 8 ∨ g = 14 := by decide

theorem nand_allowed_constants : ∀ g : Table,
    allowed true g 14 = true ↔
      g = 2 ∨ g = 4 ∨ g = 8 ∨ g = 11 ∨ g = 13 ∨ g = 14 := by decide

theorem expressesNand_allowed {ι : Type} (c : Bool) (g : Table) (inputs : ι → Gate)
    (hi : ∀ i, allowed c g (tableOfGate (inputs i)) = true)
    (h : ExpressesNand g inputs) : allowed c g 14 = true := by
  obtain ⟨e, he⟩ := h
  have hm := eval_allowed c g inputs hi e
  have ht : (fun x y => eval (gateOfTable g) (fun i => inputs i x y) e) = nand :=
    funext fun x => funext fun y => he x y
  rw [ht] at hm
  exact hm

-- Positive witnesses use only the specified single gate and wired inputs.
theorem nand_wires_8 : ExpressesNand 8 wireInputs := by
  -- NOR gives negation by tying the inputs together. Negate AND once more.
  let neg (x : Expr Bool) := Expr.gate x x
  refine ⟨neg (.gate (neg (.input false)) (neg (.input true))), ?_⟩
  intro x y
  cases x <;> cases y <;> decide +revert

theorem nand_wires_14 : ExpressesNand 14 wireInputs := by
  refine ⟨.gate (.input false) (.input true), ?_⟩
  intro x y
  cases x <;> cases y <;> decide +revert

theorem nand_constants_2 : ExpressesNand 2 constantInputs := by
  refine ⟨.gate (.input 3) (.gate (.input 0) (.gate (.input 0) (.input 1))), ?_⟩
  intro x y
  cases x <;> cases y <;> decide +revert

theorem nand_constants_4 : ExpressesNand 4 constantInputs := by
  refine ⟨.gate (.gate (.gate (.input 0) (.input 3)) (.input 1)) (.input 3), ?_⟩
  intro x y
  cases x <;> cases y <;> decide +revert

theorem nand_constants_8 : ExpressesNand 8 constantInputs := by
  let neg (x : Expr (Fin 4)) := Expr.gate x x
  refine ⟨neg (.gate (neg (.input 0)) (neg (.input 1))), ?_⟩
  intro x y
  cases x <;> cases y <;> decide +revert

theorem nand_constants_11 : ExpressesNand 11 constantInputs := by
  refine ⟨.gate (.gate (.input 2) (.input 0)) (.input 1), ?_⟩
  intro x y
  cases x <;> cases y <;> decide +revert

theorem nand_constants_13 : ExpressesNand 13 constantInputs := by
  refine ⟨.gate (.input 0) (.gate (.input 1) (.input 2)), ?_⟩
  intro x y
  cases x <;> cases y <;> decide +revert

theorem nand_constants_14 : ExpressesNand 14 constantInputs := by
  refine ⟨.gate (.input 0) (.input 1), ?_⟩
  intro x y
  cases x <;> cases y <;> decide +revert

theorem classify_wires (g : Table) :
    ExpressesNand g wireInputs ↔ g = 8 ∨ g = 14 := by
  constructor
  · intro h
    exact (nand_allowed_wires g).mp
      (expressesNand_allowed false g wireInputs (wires_allowed g) h)
  · intro h
    rcases h with rfl | rfl
    · exact nand_wires_8
    · exact nand_wires_14

theorem classify_constants (g : Table) :
    ExpressesNand g constantInputs ↔
      g = 2 ∨ g = 4 ∨ g = 8 ∨ g = 11 ∨ g = 13 ∨ g = 14 := by
  constructor
  · intro h
    exact (nand_allowed_constants g).mp
      (expressesNand_allowed true g constantInputs (constants_allowed g) h)
  · intro h
    rcases h with rfl | rfl | rfl | rfl | rfl | rfl
    · exact nand_constants_2
    · exact nand_constants_4
    · exact nand_constants_8
    · exact nand_constants_11
    · exact nand_constants_13
    · exact nand_constants_14

def trueInputs (i : Fin 3) (x y : Bool) : Bool :=
  match i.val with
  | 0 => x
  | 1 => y
  | _ => true

-- Code 0100 is strict Boolean less-than: (¬x) ∧ y.
theorem less_with_true : ExpressesNand 4 trueInputs := by
  refine ⟨.gate (.gate (.gate (.input 0) (.input 2)) (.input 1)) (.input 2), ?_⟩
  intro x y
  cases x <;> cases y <;> decide +revert

theorem less_without_constants_false (e : Expr Bool) :
    eval (gateOfTable 4) (fun i => wireInputs i false false) e = false := by
  induction e with
  | input i => cases i <;> rfl
  | gate a b ha hb =>
    simp only [eval, ha, hb]
    decide

#print axioms less_with_true
#print axioms less_without_constants_false
#print axioms classify_wires
#print axioms classify_constants

end GateClassification
