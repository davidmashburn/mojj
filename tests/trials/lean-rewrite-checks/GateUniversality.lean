import GateClassification

/-!
Turn a two-input witness into arbitrary circuits by replacing each NAND.
The additional pins in a circuit are indexed by C. Empty supplies no
constants, Unit supplies one, and Bool supplies both.
-/
namespace GateUniversality
open GateBasis GateClassification

variable {ι κ C : Type} {g : Table} {val : C → Bool}

def wire (pins : ι → Expr κ) : Expr ι → Expr κ
  | .input i => pins i
  | .gate x y => .gate (wire pins x) (wire pins y)

theorem eval_wire (gate : Gate) (env : κ → Bool) (pins : ι → Expr κ) (e : Expr ι) :
    eval gate env (wire pins e) = eval gate (fun i => eval gate env (pins i)) e := by
  induction e <;> simp [wire, eval, *]

def Realizes (g : Table) (val : C → Bool) {n : Nat} (f : (Fin n → Bool) → Bool) :=
  ∃ e : Expr (Fin n ⊕ C), ∀ xs, eval (gateOfTable g) (Sum.elim xs val) e = f xs

def Universal (g : Table) (val : C → Bool) :=
  ∀ n : Nat, ∀ f : (Fin (n+1) → Bool) → Bool, Realizes g val f

def target (xs : Fin 2 → Bool) := nand (xs 0) (xs 1)

def replace (cell : Expr (Fin 2 ⊕ C)) : Expr ι → Expr (ι ⊕ C)
  | .input i => .input (.inl i)
  | .gate x y => wire (Sum.elim
      (fun i => if i = 0 then replace cell x else replace cell y)
      (fun c => .input (.inr c))) cell

theorem eval_replace (cell : Expr (Fin 2 ⊕ C))
    (h : ∀ xs, eval (gateOfTable g) (Sum.elim xs val) cell = target xs)
    (env : ι → Bool) (e : Expr ι) :
    eval (gateOfTable g) (Sum.elim env val) (replace cell e) = eval nand env e := by
  induction e with
  | input i => rfl
  | gate x y hx hy =>
    rw [replace, eval_wire]
    let pair := fun i : Fin 2 => if i = 0 then eval nand env x else eval nand env y
    refine Eq.trans ?_ (h pair)
    apply congrArg (fun pins => eval (gateOfTable g) pins cell)
    funext i
    cases i with
    | inl k => by_cases hk : k = 0 <;> simp [hk, hx, hy, pair]
    | inr c => rfl

theorem universal_iff : Universal g val ↔ Realizes g val target := by
  constructor
  · exact fun h => h 1 target
  · rintro ⟨cell, h⟩ n f
    exact ⟨replace cell (synthesize f), fun xs =>
      (eval_replace cell h xs _).trans (complete f xs)⟩

/-- A two-way change of pin names preserves exactly the available circuits. -/
theorem rename_iff (pins : ι → Gate) (toCell : ι → Fin 2 ⊕ C) (fromCell : Fin 2 ⊕ C → ι)
    (forward : ∀ i xs, Sum.elim xs val (toCell i) = pins i (xs 0) (xs 1))
    (back : ∀ i xs, pins (fromCell i) (xs 0) (xs 1) = Sum.elim xs val i) :
    Universal g val ↔ ExpressesNand g pins := by
  rw [universal_iff]
  constructor
  · rintro ⟨cell, h⟩
    refine ⟨wire (fun i => .input (fromCell i)) cell, fun x y => ?_⟩
    let xs := fun i : Fin 2 => if i = 0 then x else y
    rw [eval_wire]
    refine Eq.trans ?_ (h xs)
    exact congrArg (fun env => eval (gateOfTable g) env cell) (funext fun i => back i xs)
  · rintro ⟨e, h⟩
    refine ⟨wire (fun i => .input (toCell i)) e, fun xs => ?_⟩
    rw [eval_wire]
    refine Eq.trans ?_ (h (xs 0) (xs 1))
    exact congrArg (fun env => eval (gateOfTable g) env e) (funext fun i => forward i xs)

theorem wires (g : Table) : Universal g (Empty.elim : Empty → Bool) ↔
    g = 8 ∨ g = 14 := by
  rw [← classify_wires]
  apply rename_iff wireInputs (fun i => .inl (if i then 1 else 0))
    (Sum.elim (fun i => i == 1) Empty.elim)
  · intro i xs; cases i <;> rfl
  · rintro (⟨i, hi⟩ | c) xs
    · have : i = 0 ∨ i = 1 := by omega
      rcases this with rfl | rfl <;> rfl
    · cases c

theorem constants (g : Table) : Universal g (id : Bool → Bool) ↔
    g = 2 ∨ g = 4 ∨ g = 8 ∨ g = 11 ∨ g = 13 ∨ g = 14 := by
  rw [← classify_constants]
  apply rename_iff constantInputs
    (fun i => match i.val with
      | 0 => .inl 0 | 1 => .inl 1 | 2 => .inr false | _ => .inr true)
    (Sum.elim (fun i => if i = 0 then 0 else 1) (fun b => if b then 3 else 2))
  · rintro ⟨i, hi⟩ xs
    have : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 := by omega
    rcases this with rfl | rfl | rfl | rfl <;> rfl
  · rintro (⟨i, hi⟩ | b) xs
    · have : i = 0 ∨ i = 1 := by omega
      rcases this with rfl | rfl <;> rfl
    · cases b <;> rfl

theorem less_one : Universal 4 (fun _ : Unit => true) := by
  apply universal_iff.mpr
  obtain ⟨e, h⟩ := less_with_true
  let pins : Fin 3 → Fin 2 ⊕ Unit := fun i => match i.val with
    | 0 => .inl 0 | 1 => .inl 1 | _ => .inr ()
  refine ⟨wire (fun i => .input (pins i)) e, fun xs => ?_⟩
  rw [eval_wire]
  refine Eq.trans ?_ (h (xs 0) (xs 1))
  apply congrArg (fun env => eval (gateOfTable 4) env e)
  funext k
  obtain ⟨i, hi⟩ := k
  have : i = 0 ∨ i = 1 ∨ i = 2 := by omega
  rcases this with rfl | rfl | rfl <;> rfl

/-- With no gate a circuit can only return one wire or a supplied constant.
    Tying both inputs together asks that single pin to negate its own value. -/
theorem no_gate (val : C → Bool) :
    ¬ ∃ i : Fin 2 ⊕ C, ∀ xs, Sum.elim xs val i = target xs := by
  rintro ⟨i, h⟩
  have off := h (fun _ => false)
  have onState := h (fun _ => true)
  cases i with
  | inl i => contradiction
  | inr c => exact Bool.noConfusion (off.symm.trans onState)

theorem less_is_order (x y : Bool) :
    gateOfTable 4 x y = decide (x.toNat < y.toNat) := by
  cases x <;> cases y <;> decide

end GateUniversality

#print axioms GateUniversality.universal_iff
#print axioms GateUniversality.wires
#print axioms GateUniversality.constants
#print axioms GateUniversality.less_one
#print axioms GateUniversality.no_gate
#print axioms GateUniversality.less_is_order
