import Std

/-!
Only wires and a single binary gate. There are no constants in the
syntax. An expression can branch by reusing an input any number of times.
-/
namespace GateBasis

abbrev Gate := Bool → Bool → Bool
def nand (x y : Bool) := !(x && y)

inductive Expr (ι : Type) where
  | input (i : ι)
  | gate (x y : Expr ι)

variable {ι : Type}

def eval (g : Gate) (env : ι → Bool) : Expr ι → Bool
  | .input i => env i
  | .gate x y => g (eval g env x) (eval g env y)

/-- Select one of two answers using only NAND. -/
def mux (p yes no : Expr ι) : Expr ι :=
  .gate (.gate p yes) (.gate (.gate p p) no)

theorem eval_mux (env : ι → Bool) (p yes no : Expr ι) :
    eval nand env (mux p yes no) =
      if eval nand env p then eval nand env yes else eval nand env no := by
  cases h : eval nand env p <;> simp [mux, eval, h, nand]

/-- A wire and its negation cannot both be true. -/
def constant (seed : ι) (b : Bool) : Expr ι :=
  let x := Expr.input seed
  let one := Expr.gate x (.gate x x)
  if b then one else .gate one one

theorem eval_constant (env : ι → Bool) (seed : ι) (b : Bool) :
    eval nand env (constant seed b) = b := by
  cases b <;> cases h : env seed <;> simp [constant, eval, nand, h]

def push {n : Nat} (b : Bool) (xs : Fin n → Bool) : Fin (n+1) → Bool := Fin.cases b xs

/-- Split the truth table on its first input until each branch has one answer.
    Keep the original wire names and one seed wire for constant leaves. -/
def build (seed : ι) : (n : Nat) → (Fin n → ι) → ((Fin n → Bool) → Bool) → Expr ι
  | 0, _, f => constant seed (f Fin.elim0)
  | n+1, pins, f =>
    mux (.input (pins 0))
      (build seed n (fun i => pins i.succ) (fun xs => f (push true xs)))
      (build seed n (fun i => pins i.succ) (fun xs => f (push false xs)))

theorem builds (env : ι → Bool) (seed : ι) (n : Nat) (pins : Fin n → ι)
    (f : (Fin n → Bool) → Bool) :
    eval nand env (build seed n pins f) = f (fun i => env (pins i)) := by
  induction n with
  | zero =>
    rw [build, eval_constant]
    exact congrArg f (funext fun i => Fin.elim0 i)
  | succ n ih =>
    rw [build, eval_mux, eval, ih, ih]
    cases h : env (pins 0) <;> simp only [Bool.false_eq_true, ↓reduceIte] <;>
      apply congrArg f <;> funext i <;> cases i using Fin.cases <;> simp [push, h]

def synthesize {n : Nat} (f : (Fin (n+1) → Bool) → Bool) : Expr (Fin (n+1)) :=
  build 0 (n+1) id f

theorem complete {n : Nat} (f : (Fin (n+1) → Bool) → Bool) (env : Fin (n+1) → Bool) :
    eval nand env (synthesize f) = f env :=
  builds env 0 (n+1) id f

theorem no_nullary (e : Expr (Fin 0)) : False := by
  induction e with
  | input i => exact Fin.elim0 i
  | gate _ _ ih _ => exact ih

end GateBasis

#print axioms GateBasis.complete
#print axioms GateBasis.no_nullary
