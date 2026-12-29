import LambdaNumerals

/-!
A bounded executable observer for the tree model in Bracket. Each descent
through an application or contraction of S/K consumes one unit of head fuel.
Success returns an inert head and its unevaluated arguments. An underapplied
S/K, exhausted fuel, or malformed Scott constructor returns none.

Scott decoding has a separate constructor bound and reuses the same head-fuel
bound for each probe. Neither failure nor a fixed fuel bound decides divergence.
This is a tree observer; it does not model graph sharing or reducer costs.
-/
namespace Observe
open Bracket Bracket.Term

/-- One bounded spine search, starting with an optional argument stack. -/
def spine : Nat → Term → List Term → Option (String × List Term)
  | 0, _, _ => none
  | fuel + 1, app f a, args => spine fuel f (a :: args)
  | fuel + 1, atom name, args =>
      if name = "K" then
        match args with
        | a :: _ :: rest => spine fuel a rest
        | _ => none
      else if name = "S" then
        match args with
        | f :: g :: a :: rest => spine fuel (f ·ₐ a ·ₐ (g ·ₐ a)) rest
        | _ => none
      else some (name, args)

/-- Observe only the head spine, leaving all returned arguments untouched. -/
def head (fuel : Nat) (t : Term) := spine fuel t []

theorem spine_sound {fuel : Nat} {t : Term} {args : List Term}
    {name : String} {values : List Term}
    (h : spine fuel t args = some (name, values)) :
    supply t args ↠ supply (atom name) values ∧
      name ≠ "S" ∧ name ≠ "K" := by
  induction fuel generalizing t args with
  | zero => simp [spine] at h
  | succ fuel ih =>
    cases t with
    | app f a =>
      exact ih (t := f) (args := a :: args) h
    | atom x =>
      by_cases hk : x = "K"
      · subst x
        cases args with
        | nil => simp [spine] at h
        | cons a args =>
          cases args with
          | nil => simp [spine] at h
          | cons b rest =>
            have r := ih (t := a) (args := rest) (by simpa [spine] using h)
            exact ⟨.trans (supply_reduces (.k a b) rest) r.1, r.2⟩
      · by_cases hs : x = "S"
        · subst x
          cases args with
          | nil => simp [spine] at h
          | cons f args =>
            cases args with
            | nil => simp [spine] at h
            | cons g args =>
              cases args with
              | nil => simp [spine] at h
              | cons a rest =>
                have r := ih (t := f ·ₐ a ·ₐ (g ·ₐ a)) (args := rest)
                  (by simpa [spine] using h)
                exact ⟨.trans (supply_reduces (.s f g a) rest) r.1, r.2⟩
        · simp only [spine, hk, hs, ↓reduceIte, Option.some.injEq,
            Prod.mk.injEq] at h
          rcases h with ⟨rfl, rfl⟩
          exact ⟨.refl _, hs, hk⟩

/-- Every reported head is inert and is reached by compatible SK reduction. -/
theorem head_sound {fuel : Nat} {t : Term} {name : String} {args : List Term}
    (h : head fuel t = some (name, args)) :
    t ↠ supply (atom name) args ∧ Confluence.inert (atom name) := by
  have r := spine_sound h
  exact ⟨r.1, r.2⟩

def zeroName : String := "zero"
def succName : String := "succ"

/-- Decode at most `depth` constructors; each probe gets `fuel` spine steps. -/
def scott : Nat → Nat → Term → Option Nat
  | 0, _, _ => none
  | depth + 1, fuel, t =>
      match head fuel (t ·ₐ atom zeroName ·ₐ atom succName) with
      | none => none
      | some (name, args) =>
          if name = zeroName then
            match args with
            | [] => some 0
            | _ => none
          else if name = succName then
            match args with
            | [tail] => (scott depth fuel tail).map Nat.succ
            | _ => none
          else none

theorem scott_sound {depth fuel : Nat} {t : Term} {n : Nat}
    (h : scott depth fuel t = some n) : LambdaNumerals.ReadsScott t n := by
  induction depth generalizing t n with
  | zero => simp [scott] at h
  | succ depth ih =>
    cases ho : head fuel (t ·ₐ atom zeroName ·ₐ atom succName) with
    | none => simp [scott, ho] at h
    | some result =>
      rcases result with ⟨name, args⟩
      have r := (head_sound ho).1
      by_cases hz : name = zeroName
      · subst name
        cases args with
        | nil =>
          have hn : n = 0 := by simpa [scott, ho] using h.symm
          subst n
          exact .zero r
        | cons => simp [scott, ho] at h
      · by_cases hs : name = succName
        · subst name
          cases args with
          | nil => simp [scott, ho, hz] at h
          | cons tail args =>
            cases args with
            | cons => simp [scott, ho, hz] at h
            | nil =>
              cases ht : scott depth fuel tail with
              | none => simp [scott, ho, hz, ht] at h
              | some m =>
                have hn : m + 1 = n := by simpa [scott, ho, hz, ht] using h
                subst n
                exact .succ r (ih ht)
        · simp [scott, ho, hz, hs] at h

/-- Bounds can change whether decoding succeeds, but not its successful value. -/
theorem scott_unique {depth₁ fuel₁ depth₂ fuel₂ : Nat} {t : Term} {m n : Nat}
    (hm : scott depth₁ fuel₁ t = some m) (hn : scott depth₂ fuel₂ t = some n) :
    m = n :=
  LambdaNumerals.unique_scott (.same t) (scott_sound hm) (scott_sound hn)

/-- A successful reading agrees with every declarative reading of the term. -/
theorem scott_agrees {depth fuel : Nat} {t : Term} {m n : Nat}
    (hm : scott depth fuel t = some m) (hn : LambdaNumerals.ReadsScott t n) :
    m = n :=
  LambdaNumerals.unique_scott (.same t) (scott_sound hm) hn

example (t : Term) : head 0 t = none := rfl
example (fuel : Nat) (t : Term) : scott 0 fuel t = none := rfl

-- Fuel exhaustion and underapplied combinators are explicit failures.
example : head 1 (K ·ₐ atom "answer" ·ₐ atom "unused") = none := rfl
example : head 20 (K ·ₐ atom "answer") = none := by decide
example : head 20 (S ·ₐ K ·ₐ K) = none := by decide

-- A returned argument need not be reduced, or even have an inert head.
example : head 20 (K ·ₐ (atom "answer" ·ₐ (S ·ₐ K)) ·ₐ atom "unused") =
    some ("answer", [S ·ₐ K]) := by decide

-- K encodes Scott zero; bracket abstraction constructs one and two successors.
def numeral : Nat → Term
  | 0 => K
  | n + 1 => compile [zeroName, succName] (atom succName ·ₐ numeral n)

example : scott 1 20 (numeral 0) = some 0 := by decide
example : scott 2 80 (numeral 1) = some 1 := by decide
example : scott 3 80 (numeral 2) = some 2 := by decide
example : scott 2 80 (numeral 2) = none := by decide
example : scott 3 0 (numeral 2) = none := by decide

-- Wrong tags and wrong zero/successor arities do not decode.
example : scott 3 80 (compile [zeroName, succName] (atom "other")) = none := by decide
example : scott 3 80
    (compile [zeroName, succName] (atom zeroName ·ₐ K)) = none := by decide
example : scott 3 80 (compile [zeroName, succName] (atom succName)) = none := by decide
example : scott 3 80
    (compile [zeroName, succName] (atom succName ·ₐ K ·ₐ K)) = none := by decide

end Observe

#print axioms Observe.spine_sound
#print axioms Observe.head_sound
#print axioms Observe.scott_sound
#print axioms Observe.scott_unique
#print axioms Observe.scott_agrees
