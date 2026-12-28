/-!
Correctness of the bracket abstraction in constructive/sk.py, before
linking. Every environment fixes S and K but may substitute arbitrary
terms for earlier names. We reason about compatible reduction of trees,
not the evaluation order, resource bounds or memoization of the reducer.
-/

namespace Bracket

inductive Term where
  | atom (name : String)
  | app (function argument : Term)
  deriving DecidableEq, Repr

open Term
infixl:70 " ·ₐ " => Term.app

def S := atom "S"
def K := atom "K"

inductive Reduces : Term → Term → Prop where
  | refl (t) : Reduces t t
  | trans {a b c} : Reduces a b → Reduces b c → Reduces a c
  | app {a b c d} : Reduces a b → Reduces c d → Reduces (a ·ₐ c) (b ·ₐ d)
  | k (a b) : Reduces (K ·ₐ a ·ₐ b) a
  | s (f g a) : Reduces (S ·ₐ f ·ₐ g ·ₐ a) (f ·ₐ a ·ₐ (g ·ₐ a))

infix:40 " ↠ " => Reduces

def occurs (x : String) : Term → Bool
  | atom y => y == x
  | app f a => occurs x f || occurs x a

def bracket (x : String) : Term → Term
  | atom y => if y == x then S ·ₐ K ·ₐ K else K ·ₐ atom y
  | app f a =>
    if !(occurs x f || occurs x a) then K ·ₐ (f ·ₐ a)
    else if a = atom x ∧ occurs x f = false then f
    else S ·ₐ bracket x f ·ₐ bracket x a

abbrev Env := String → Term
def Fixed (e : Env) := e "S" = S ∧ e "K" = K
def bind (e : Env) (x : String) (a : Term) : Env :=
  fun y => if y == x then a else e y

theorem fixed_bind (e : Env) (he : Fixed e) (x : String) (t : Term)
    (fresh : x ≠ "S" ∧ x ≠ "K") : Fixed (bind e x t) := by
  simp [Fixed, bind, Ne.symm fresh.1, Ne.symm fresh.2, he.1, he.2]

def instantiate (e : Env) : Term → Term
  | atom y => e y
  | app f a => instantiate e f ·ₐ instantiate e a

theorem absent (e : Env) (x : String) (a t : Term) (h : occurs x t = false) :
    instantiate (bind e x a) t = instantiate e t := by
  induction t with
  | atom y => simp [instantiate, bind, show (y == x) = false from h]
  | app f b ihf ihb =>
    simp only [occurs, Bool.or_eq_false_iff] at h
    rw [instantiate, instantiate, ihf h.1, ihb h.2]

theorem apply_bracket (e : Env) (he : Fixed e) (x : String) (a t : Term) :
    instantiate e (bracket x t) ·ₐ a ↠ instantiate (bind e x a) t := by
  have hs : instantiate e S = S := he.1
  have hk : instantiate e K = K := he.2
  induction t with
  | atom y =>
    by_cases h : y = x
    · subst y
      simp only [bracket, beq_self_eq_true, ite_true, instantiate, hs, hk, bind]
      exact .trans (.s K K a) (.k a (K ·ₐ a))
    · simp [bracket, instantiate, h, bind, hk]
      exact .k _ _
  | app f b ihf ihb =>
    rw [bracket]
    split
    · rename_i h
      have hn : occurs x (f ·ₐ b) = false := by simpa [occurs] using h
      rw [absent e x a _ hn, instantiate, hk]
      exact .k _ _
    · split
      · rename_i h
        rw [instantiate, absent e x a f h.2, h.1]
        simp [instantiate, bind, Reduces.refl]
      · rw [instantiate, instantiate, hs, instantiate]
        exact .trans (.s _ _ a) (.app ihf ihb)

def compile (xs : List String) (t : Term) := xs.foldr bracket t
def supply (t : Term) (args : List Term) := args.foldl app t

def assign (e : Env) (xs : List String) (args : List Term) : Env :=
  (xs.zip args).foldl (fun acc pair => bind acc pair.1 pair.2) e

theorem supply_reduces {t u : Term} (h : t ↠ u) (args : List Term) :
    supply t args ↠ supply u args := by
  induction args generalizing t u with
  | nil => exact h
  | cons a args ih => exact ih (.app h (.refl a))

theorem compile_correct (e : Env) (he : Fixed e) (xs : List String) (t : Term)
    (args : List Term) (arity : xs.length = args.length)
    (fresh : ∀ x ∈ xs, x ≠ "S" ∧ x ≠ "K") :
    supply (instantiate e (compile xs t)) args ↠ instantiate (assign e xs args) t := by
  induction xs generalizing e args with
  | nil =>
    cases args with
    | nil => exact .refl _
    | cons => simp at arity
  | cons x xs ih =>
    cases args with
    | nil => simp at arity
    | cons a args =>
      simp only [List.length_cons, Nat.succ.injEq] at arity
      simp only [List.forall_mem_cons] at fresh
      have fixed := fixed_bind e he x a fresh.1
      exact .trans (supply_reduces (apply_bracket e he x a (compile xs t)) args)
        (ih _ fixed args arity fresh.2)

#print axioms apply_bracket
#print axioms compile_correct
end Bracket
