import LambdaNumerals

/-!
Two closed lambda programs take Church inputs and return Scott observations.
The arithmetic is unbounded natural arithmetic. These theorems use the existing
call-by-name Eval relation and bracket abstraction. They place no bound on reduction steps.
-/
namespace LambdaArithmetic
open Bracket Bracket.Term Lambda Observations LambdaNumerals

/-- λm.λn.m NEXT (n NEXT ZERO). -/
def addition := Expr.lam "m" (.lam "n"
  (.ap (.ap (.var "m") next) (.ap (.ap (.var "n") next) zero)))

/-- λm.λn.m (λacc.n NEXT acc) ZERO. -/
def multiplication := Expr.lam "m" (.lam "n"
  (.ap (.ap (.var "m")
    (.lam "acc" (.ap (.ap (.var "n") next) (.var "acc")))) zero))

private def iterationScope (step : Expr) (stepScope : Context)
    (start : Expr) (startScope : Context) :=
  Context.extend "start" start startScope (.extend "step" step stepScope .empty)

/-- A Church iterator can start with any delayed Scott computation. -/
theorem iterate_next (n : Nat) (h : Scott start caller value) (stepScope : Context) :
    Scott (repeatStep n) (iterationScope next stepScope start caller) (n + value) := by
  induction n with
  | zero =>
    rw [Nat.zero_add]
    exact h.map_eval (fun p => .var (a := start) (caller := caller) rfl p)
  | succ n ih =>
    rw [Nat.succ_add]
    refine .succ (.ap (.var (a := next) (caller := stepScope) rfl .lam) .lam)
      (by decide) (by decide) ?_
    exact ih.map_eval (fun p => .var (a := repeatStep n)
      (caller := iterationScope next stepScope start caller) rfl p)

/-- Apply a Church input to NEXT and an arbitrary Scott seed. -/
theorem church_next
    (input : Eval t e "step" (.lam "start" (repeatStep n)) .empty)
    (initial : Scott start e value) :
    Scott (.ap (.ap t next) start) e (n + value) := by
  exact (iterate_next n initial e).map_eval (fun p => .ap (.ap input .lam) p)

/-- Two Church inputs give a Scott sum. -/
theorem addition_source (m n : Nat) :
    LambdaNumerals.Answers (.ap (.ap addition (numeral m)) (numeral n)) (m + n) := by
  let e := Context.extend "n" (numeral n) .empty
    (.extend "m" (numeral m) .empty .empty)
  have hm : Eval (.var "m") e "step" (.lam "start" (repeatStep m)) .empty :=
    .var (a := numeral m) (caller := .empty) rfl .lam
  have hn : Eval (.var "n") e "step" (.lam "start" (repeatStep n)) .empty :=
    .var (a := numeral n) (caller := .empty) rfl .lam
  have initial : Scott zero e 0 := .zero .lam
  have seed : Scott (.ap (.ap (.var "n") next) zero) e n := by
    simpa only [Nat.add_zero] using church_next hn initial
  exact (church_next hm seed).map_eval (fun p => .ap (.ap .lam .lam) p)

private def addBlock := Expr.lam "acc" (.ap (.ap (.var "n") next) (.var "acc"))

/-- Each outer iteration adds the second Church input to the delayed seed. -/
theorem iterate_block (k n : Nat)
    (input : Eval (.var "n") e "step" (.lam "start" (repeatStep n)) .empty)
    (initial : Scott start caller value) :
    Scott (repeatStep k) (iterationScope addBlock e start caller) (k * n + value) := by
  induction k with
  | zero =>
    rw [Nat.zero_mul, Nat.zero_add]
    exact initial.map_eval (fun p => .var (a := start) (caller := caller) rfl p)
  | succ k ih =>
    let scope := iterationScope addBlock e start caller
    let accScope := Context.extend "acc" (repeatStep k) scope e
    have input' : Eval (.var "n") accScope "step" (.lam "start" (repeatStep n)) .empty := by
      cases input with
      | var found p =>
        exact .var (by simpa only [accScope, lookup, String.reduceEq, ↓reduceIte] using found) p
    have accumulator : Scott (.var "acc") accScope (k * n + value) :=
      ih.map_eval (fun p => .var (a := repeatStep k) (caller := scope) rfl p)
    have result : Scott (.ap (.var "step") (repeatStep k)) scope (n + (k * n + value)) :=
      (church_next input' accumulator).map_eval
        (fun p => .ap (.var (a := addBlock) (caller := e) rfl .lam) p)
    simpa only [repeatStep, scope, Nat.succ_mul, Nat.add_assoc, Nat.add_left_comm] using result

/-- Every pair of Church inputs has a finite Scott product. -/
theorem multiplication_source (m n : Nat) :
    LambdaNumerals.Answers (.ap (.ap multiplication (numeral m)) (numeral n)) (m * n) := by
  let e := Context.extend "n" (numeral n) .empty
    (.extend "m" (numeral m) .empty .empty)
  have hm : Eval (.var "m") e "step" (.lam "start" (repeatStep m)) .empty :=
    .var (a := numeral m) (caller := .empty) rfl .lam
  have hn : Eval (.var "n") e "step" (.lam "start" (repeatStep n)) .empty :=
    .var (a := numeral n) (caller := .empty) rfl .lam
  have initial : Scott zero e 0 := .zero .lam
  have result : Scott (repeatStep m) (iterationScope addBlock e zero e) (m * n) := by
    simpa only [Nat.add_zero] using iterate_block m n hn initial
  exact result.map_eval (fun p => .ap (.ap .lam .lam) (.ap (.ap hm .lam) p))

/-- Transfer two-argument source computations using the existing unique Scott reading. -/
theorem transfer_binary {f : Nat → Nat → Nat} (closed : ∀ x, ¬ free x program)
    (computes : ∀ m n, LambdaNumerals.Answers
      (.ap (.ap program (numeral m)) (numeral n)) (f m n)) :
    Pure (translate program) ∧ ∀ m n value,
      ReadsScott (translate program ·ₐ translate (numeral m) ·ₐ translate (numeral n)) value ↔
        value = f m n := by
  refine ⟨fun _ h => only_sk closed h, ?_⟩
  intro m n value
  have correct := LambdaNumerals.read_answer (computes m n)
  constructor
  · intro h
    exact unique_scott (.same _) h correct
  · rintro rfl
    exact correct

theorem addition_closed : ∀ x, ¬ free x addition := by
  intro x
  simp [addition, next, zero, free]
  grind

theorem multiplication_closed : ∀ x, ¬ free x multiplication := by
  intro x
  simp [multiplication, next, zero, free]
  grind

/-- The closed SK translation answers every pair, with no other finite answer. -/
theorem addition_sk : Pure (translate addition) ∧ ∀ m n value,
    ReadsScott (translate addition ·ₐ translate (numeral m) ·ₐ translate (numeral n)) value ↔
      value = m + n :=
  transfer_binary addition_closed addition_source

/-- The closed SK translation answers every pair, with no other finite answer. -/
theorem multiplication_sk : Pure (translate multiplication) ∧ ∀ m n value,
    ReadsScott (translate multiplication ·ₐ translate (numeral m) ·ₐ translate (numeral n)) value ↔
      value = m * n :=
  transfer_binary multiplication_closed multiplication_source

end LambdaArithmetic

#print axioms LambdaArithmetic.iterate_next
#print axioms LambdaArithmetic.church_next
#print axioms LambdaArithmetic.addition_source
#print axioms LambdaArithmetic.iterate_block
#print axioms LambdaArithmetic.multiplication_source
#print axioms LambdaArithmetic.transfer_binary
#print axioms LambdaArithmetic.addition_closed
#print axioms LambdaArithmetic.multiplication_closed
#print axioms LambdaArithmetic.addition_sk
#print axioms LambdaArithmetic.multiplication_sk
