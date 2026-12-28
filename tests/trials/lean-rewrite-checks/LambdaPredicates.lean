import Lambda
import Observations

/-!
A predicate receives a Church numeral and returns a two-way selector.
The source interpreter evaluates only to the outer lambda. The two
selectors have fixed bodies, but may close over arbitrary environments.
-/
namespace Lambda
open Bracket Observations

def repeatStep : Nat → Expr
  | 0 => .var "start"
  | n+1 => .ap (.var "step") (repeatStep n)

def numeral (n : Nat) := Expr.lam "step" (.lam "start" (repeatStep n))

def Pure (t : Term) := ∀ z, occurs z t = true → z = "S" ∨ z = "K"

theorem numeral_pure (n : Nat) : Pure (translate (numeral n)) := by
  suffices closed : ∀ x, ¬ free x (numeral n) from fun _ h => only_sk closed h
  intro x
  simp only [numeral, free]
  rintro ⟨hs, ha, h⟩
  induction n with
  | zero => exact ha h
  | succ n ih => exact Or.elim h hs ih

def branch (b : Bool) := Expr.lam "no" (.var (if b then "yes" else "no"))

def Answers (t : Expr) (b : Bool) := ∃ e, Eval t .empty "yes" (branch b) e

theorem read_answer (h : Answers t b) : ReadsBit (translate t) b := by
  obtain ⟨e, p⟩ := h
  have result := from_source p
  let y := Term.atom "yes"
  let n := Term.atom "no"
  have outer := apply_bracket _ (fixed e) (key "yes") y (translate (branch b))
  have inner := apply_bracket _ (fixed_bind _ (fixed e) _ y (fresh "yes"))
    (key "no") n (translate (.var (if b then "yes" else "no")))
  have r := Reduces.trans (.app (.trans (.app result (.refl y)) outer) (.refl n)) inner
  cases b <;> exact r

/-- One closed program works for every input. The decoder may choose
any compatible reduction path that reaches an answer. -/
theorem transfer {f : Nat → Bool} (closed : ∀ x, ¬ free x program)
    (computes : ∀ n, Answers (.ap program (numeral n)) (f n)) :
    Pure (translate program) ∧
      ∀ n b, ReadsBit (translate program ·ₐ translate (numeral n)) b ↔ b = f n := by
  refine ⟨fun _ h => only_sk closed h, ?_⟩
  intro n b
  have correct := read_answer (computes n)
  constructor
  · intro h
    exact unique_bit (.same _) h correct
  · rintro rfl
    exact correct

/-- Ask the numeral to start at true. Each step ignores its argument
and returns false, so the first step suffices for any positive input. -/
def zeroTest := Expr.lam "n"
  (.ap (.ap (.var "n") (.lam "ignored" (.lam "yes" (branch false))))
    (.lam "yes" (branch true)))

theorem zero_source (n : Nat) : Answers (.ap zeroTest (numeral n)) (n == 0) := by
  let e := Context.extend "n" (numeral n) .empty .empty
  have arg : Eval (.var "n") e "step" (.lam "start" (repeatStep n)) .empty :=
    .var (a := numeral n) (caller := .empty) rfl .lam
  cases n with
  | zero =>
    exact ⟨_, .ap .lam (.ap (.ap arg .lam)
      (.var (a := .lam "yes" (branch true)) (caller := e) rfl .lam))⟩
  | succ n =>
    exact ⟨_, .ap .lam (.ap (.ap arg .lam)
      (.ap (.var (a := .lam "ignored" (.lam "yes" (branch false)))
        (caller := e) rfl .lam) .lam))⟩

theorem zero_sk : Pure (translate zeroTest) ∧
    ∀ n b, ReadsBit (translate zeroTest ·ₐ translate (numeral n)) b ↔ b = (n == 0) := by
  apply transfer (f := fun n => n == 0) _ zero_source
  intro x
  simp [zeroTest, branch, free]
  grind

#print axioms numeral_pure
#print axioms read_answer
#print axioms transfer
#print axioms zero_sk
end Lambda
