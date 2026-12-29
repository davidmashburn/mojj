import LambdaPredicates

/-!
Transfer natural-number results from source closures to SK observations.
Inputs are Church numerals, as in LambdaPredicates; results are Scott numerals.
The restriction is on the exposed constructor, not on its complete normal form:
the source must expose λzero.λsucc.zero or λzero.λsucc.succ tail, and tail
must not mention those two binders. A tail may compute in a captured environment.
This is a conditional transfer theorem, not a proof that every total computable
function has such a source program, nor that a particular reducer terminates.
-/
namespace LambdaNumerals
open Bracket Bracket.Term Lambda Observations

inductive ReadsScott : Term → Nat → Prop where
  | zero {t} : t ·ₐ atom "zero" ·ₐ atom "succ" ↠ atom "zero" → ReadsScott t 0
  | succ {t tail n} :
      t ·ₐ atom "zero" ·ₐ atom "succ" ↠ atom "succ" ·ₐ tail →
      ReadsScott tail n → ReadsScott t (n+1)

/-- Successful finite observations agree, including when their tails differ. -/
theorem unique_scott : Unique ReadsScott := by
  intro x y a b p r s
  have iz : Confluence.inert (atom "zero") := by simp [Confluence.inert, Confluence.head]
  have is : Confluence.inert (atom "succ") := by simp [Confluence.inert, Confluence.head]
  induction r generalizing y b with
  | zero r =>
    cases s with
    | zero => rfl
    | succ u _ =>
      exact absurd (((p.apply _).apply _).after r u |>.same_head iz is)
        (show "zero" ≠ "succ" by decide)
  | succ r _ ih =>
    cases s with
    | zero u =>
      exact absurd (((p.apply _).apply _).after r u |>.same_head is iz)
        (show "succ" ≠ "zero" by decide)
    | succ u v =>
      exact congrArg (· + 1) (ih ((((p.apply _).apply _).after r u).parts is is).2 v)

/-- The two constructor binders cannot capture a delayed successor argument. -/
inductive Scott : Expr → Context → Nat → Prop where
  | zero {t e captured} :
      Eval t e "zero" (.lam "succ" (.var "zero")) captured → Scott t e 0
  | succ {t e captured tail n} :
      Eval t e "zero" (.lam "succ" (.ap (.var "succ") tail)) captured →
      occurs (key "zero") (translate tail) = false →
      occurs (key "succ") (translate tail) = false →
      Scott tail captured n → Scott t e (n+1)

/-- Change only the computation that exposes the first constructor. -/
theorem Scott.map_eval (h : Scott t e n)
    (lift : ∀ {x body captured}, Eval t e x body captured → Eval u scope x body captured) :
    Scott u scope n := by
  cases h with
  | zero p => exact .zero (lift p)
  | succ p hz hs tail => exact .succ (lift p) hz hs tail

theorem read_scott (h : Scott t e n) : ReadsScott (code t e) n := by
  induction h with
  | @zero t e captured p =>
    have outer := apply_bracket _ (fixed captured) (key "zero")
      (atom "zero") (translate (.lam "succ" (.var "zero")))
    have inner := apply_bracket _
      (fixed_bind _ (fixed captured) _ (atom "zero") (fresh "zero"))
      (key "succ") (atom "succ") (translate (.var "zero"))
    exact .zero (.trans (.app (.trans (.app (simulate p) (.refl _)) outer) (.refl _)) inner)
  | @succ t e captured tail n p hz hs _ ih =>
    have outer := apply_bracket _ (fixed captured) (key "zero")
      (atom "zero") (translate (.lam "succ" (.ap (.var "succ") tail)))
    have inner := apply_bracket _
      (fixed_bind _ (fixed captured) _ (atom "zero") (fresh "zero"))
      (key "succ") (atom "succ") (translate (.ap (.var "succ") tail))
    have path := Reduces.trans
      (.app (.trans (.app (simulate p) (.refl _)) outer) (.refl _)) inner
    have removeSucc := absent (bind (env captured) (key "zero") (atom "zero"))
      (key "succ") (atom "succ") (translate tail) hs
    have removeZero := absent (env captured) (key "zero") (atom "zero") (translate tail) hz
    have target : instantiate
        (bind (bind (env captured) (key "zero") (atom "zero")) (key "succ") (atom "succ"))
        (translate (.ap (.var "succ") tail)) = atom "succ" ·ₐ code tail captured := by
      simp only [translate, instantiate, Bracket.bind, beq_self_eq_true, ite_true]
      exact congrArg (atom "succ" ·ₐ ·) (removeSucc.trans removeZero)
    rw [target] at path
    exact .succ path ih

def Answers (t : Expr) (n : Nat) := Scott t .empty n

theorem read_answer (h : Answers t n) : ReadsScott (translate t) n := by
  have identity (u : Term) : instantiate (env .empty) u = u := by
    induction u with
    | atom => rfl
    | app f a ihf iha => rw [instantiate, ihf, iha]
  simpa only [code, identity] using read_scott h

/-- One closed program, all Church inputs, and every successful Scott reading. -/
theorem transfer {f : Nat → Nat} (closed : ∀ x, ¬ free x program)
    (computes : ∀ n, Answers (.ap program (numeral n)) (f n)) :
    Pure (translate program) ∧
      ∀ n m, ReadsScott (translate program ·ₐ translate (numeral n)) m ↔ m = f n := by
  refine ⟨fun _ h => only_sk closed h, ?_⟩
  intro n m
  have correct := read_answer (computes n)
  constructor
  · intro h
    exact unique_scott (.same _) h correct
  · rintro rfl
    exact correct

def zero := Expr.lam "zero" (.lam "succ" (.var "zero"))
def next := Expr.lam "tail"
  (.lam "zero" (.lam "succ" (.ap (.var "succ") (.var "tail"))))

/-- Church iteration constructs Scott cells; its delayed tails still compute. -/
def churchToScott := Expr.lam "n" (.ap (.ap (.var "n") next) zero)

private def iterationContext (caller : Context) :=
  Context.extend "start" zero caller (.extend "step" next caller .empty)

theorem iteration (n : Nat) (caller : Context) :
    Scott (repeatStep n) (iterationContext caller) n := by
  induction n with
  | zero => exact .zero (.var (a := zero) (caller := caller) rfl .lam)
  | succ n ih =>
    refine .succ (.ap (.var (a := next) (caller := caller) rfl .lam) .lam)
      (by decide) (by decide) ?_
    exact ih.map_eval (fun p => .var (a := repeatStep n)
      (caller := iterationContext caller) rfl p)

theorem church_to_scott_in
    (input : Eval t e "step" (.lam "start" (repeatStep n)) .empty) :
    Scott (.ap churchToScott t) e n := by
  let caller := Context.extend "n" t e e
  have arg : Eval (.var "n") caller "step" (.lam "start" (repeatStep n)) .empty :=
    .var (a := t) (caller := e) rfl input
  exact (iteration n caller).map_eval (fun p => .ap .lam (.ap (.ap arg .lam) p))

theorem church_to_scott_source (n : Nat) : Answers (.ap churchToScott (numeral n)) n :=
  church_to_scott_in .lam

theorem church_to_scott_sk : Pure (translate churchToScott) ∧
    ∀ n m, ReadsScott (translate churchToScott ·ₐ translate (numeral n)) m ↔ m = n := by
  apply transfer (f := id) _ church_to_scott_source
  intro x
  simp [churchToScott, next, zero, free]
  grind

/-- The successor argument is a conversion computation, not a numeral body. -/
def successor := Expr.lam "n" (.lam "zero" (.lam "succ"
  (.ap (.var "succ") (.ap churchToScott (.var "n")))))

theorem successor_source (n : Nat) : Answers (.ap successor (numeral n)) (n+1) := by
  refine .succ (.ap .lam .lam) (by decide) (by decide) ?_
  apply church_to_scott_in
  exact .var (a := numeral n) (caller := .empty) rfl .lam

theorem successor_sk : Pure (translate successor) ∧
    ∀ n m, ReadsScott (translate successor ·ₐ translate (numeral n)) m ↔ m = n+1 := by
  apply transfer (f := fun n => n+1) _ successor_source
  intro x
  simp [successor, churchToScott, next, zero, free]
  grind

end LambdaNumerals

#print axioms LambdaNumerals.unique_scott
#print axioms LambdaNumerals.Scott.map_eval
#print axioms LambdaNumerals.read_scott
#print axioms LambdaNumerals.read_answer
#print axioms LambdaNumerals.transfer
#print axioms LambdaNumerals.iteration
#print axioms LambdaNumerals.church_to_scott_in
#print axioms LambdaNumerals.church_to_scott_source
#print axioms LambdaNumerals.church_to_scott_sk
#print axioms LambdaNumerals.successor_source
#print axioms LambdaNumerals.successor_sk
