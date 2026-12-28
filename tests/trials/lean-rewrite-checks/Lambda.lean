import Bracket

/-!
A call-by-name interpreter specified independently of combinators.
A closure is a source expression paired with the environment at its
definition. Delayed arguments remember their caller's environment.
-/
namespace Lambda
open Bracket

inductive Expr where
  | var (x : String)
  | lam (x : String) (body : Expr)
  | ap (f a : Expr)

inductive Context where
  | empty
  | extend (x : String) (a : Expr) (caller rest : Context)

def lookup (x : String) : Context → Option (Expr × Context)
  | .empty => none
  | .extend y a caller rest => if x = y then some (a, caller) else lookup x rest

/-- Evaluate to a function without going under the lambda. -/
inductive Eval : Expr → Context → String → Expr → Context → Prop where
  | lam : Eval (.lam x body) e x body e
  | var : lookup x e = some (a, caller) → Eval a caller y body captured →
      Eval (.var x) e y body captured
  | ap : Eval f e x body captured → Eval body (.extend x a e captured) y result final →
      Eval (.ap f a) e y result final

-- Give even source variables named S and K a separate namespace.
def key (x : String) := "v" ++ x

theorem fresh (x : String) : key x ≠ "S" ∧ key x ≠ "K" := by
  have h : (key x).toList = 'v' :: x.toList := by simp [key]
  constructor <;> intro eq <;> rw [eq] at h
  · change ['S'] = _ at h
    simp at h
  · change ['K'] = _ at h
    simp at h

def translate : Expr → Term
  | .var x => .atom (key x)
  | .lam x body => bracket (key x) (translate body)
  | .ap f a => translate f ·ₐ translate a

def env : Context → Env
  | .empty => Term.atom
  | .extend x a caller rest =>
      bind (env rest) (key x) (instantiate (env caller) (translate a))

def code (t : Expr) (e : Context) := instantiate (env e) (translate t)

theorem fixed (e : Context) : Fixed (env e) := by
  induction e with
  | empty => exact ⟨rfl, rfl⟩
  | extend x _ _ _ _ ih => exact fixed_bind _ ih _ _ (fresh x)

theorem lookup_code (h : lookup x e = some (a, caller)) :
    code (.var x) e = code a caller := by
  induction e with
  | empty => simp [lookup] at h
  | extend y b scope rest _ ih =>
    by_cases eq : x = y
    · subst y
      simp [lookup] at h
      obtain ⟨rfl, rfl⟩ := h
      simp [code, translate, instantiate, env, Bracket.bind]
    · simp [lookup, eq] at h
      simpa [code, translate, instantiate, env, Bracket.bind, key, eq] using ih h

theorem simulate (h : Eval t e x body captured) :
    code t e ↠ code (.lam x body) captured := by
  induction h with
  | lam => exact .refl _
  | var found _ ih => rw [lookup_code found]; exact ih
  | @ap f e y b scope a x result final _ _ ihf ihb =>
    exact .trans (.app ihf (.refl (code a e)))
      (.trans (apply_bracket _ (fixed scope) (key y) (code a e) (translate b)) ihb)

/-- No new names other than S and K, and the binder disappears. -/
theorem bracket_names (hz : z ≠ "S" ∧ z ≠ "K")
    (h : occurs z (bracket x t) = true) : z ≠ x ∧ occurs z t = true := by
  have ns : occurs z S = false := by simp [occurs, S, Ne.symm hz.1]
  have nk : occurs z K = false := by simp [occurs, K, Ne.symm hz.2]
  induction t with
  | atom y =>
    by_cases eq : y = x
    · simp [bracket, eq, occurs, ns, nk] at h
    · simp [bracket, eq, occurs, nk] at h
      subst y
      exact ⟨eq, by simp [occurs]⟩
  | app f a ihf iha =>
    rw [bracket] at h
    split at h
    · rename_i absent
      simp only [occurs, nk, Bool.false_or] at h
      refine ⟨?_, h⟩
      rintro rfl
      simp [h] at absent
    · split at h
      · rename_i eta
        refine ⟨?_, by simp [occurs, h]⟩
        rintro rfl
        simp [h] at eta
      · simp only [occurs, ns, Bool.false_or, Bool.or_eq_true] at h
        rcases h with hf | ha
        · exact ⟨(ihf hf).1, by simp [occurs, (ihf hf).2]⟩
        · exact ⟨(iha ha).1, by simp [occurs, (iha ha).2]⟩

def free (x : String) : Expr → Prop
  | .var y => y = x
  | .lam y body => y ≠ x ∧ free x body
  | .ap f a => free x f ∨ free x a

theorem names (hz : z ≠ "S" ∧ z ≠ "K") (h : occurs z (translate t) = true) :
    ∃ x, z = key x ∧ free x t := by
  induction t with
  | var y => exact ⟨y, by simpa [translate, occurs] using Eq.symm (beq_iff_eq.mp h), rfl⟩
  | lam y body ih =>
    obtain ⟨hne, hb⟩ := bracket_names hz h
    obtain ⟨x, rfl, hx⟩ := ih hb
    exact ⟨x, rfl, fun eq => hne (congrArg key eq.symm), hx⟩
  | ap f a ihf iha =>
    simp only [translate, occurs, Bool.or_eq_true] at h
    rcases h with hf | ha
    · obtain ⟨x, eq, hx⟩ := ihf hf
      exact ⟨x, eq, Or.inl hx⟩
    · obtain ⟨x, eq, hx⟩ := iha ha
      exact ⟨x, eq, Or.inr hx⟩

theorem only_sk (closed : ∀ x, ¬free x t) (h : occurs z (translate t) = true) :
    z = "S" ∨ z = "K" := by
  by_cases hs : z = "S"
  · exact Or.inl hs
  by_cases hk : z = "K"
  · exact Or.inr hk
  obtain ⟨x, _, hx⟩ := names ⟨hs, hk⟩ h
  exact False.elim (closed x hx)

theorem from_source (h : Eval t .empty x body captured) :
    translate t ↠ code (.lam x body) captured := by
  have identity (u : Term) : instantiate (env .empty) u = u := by
    induction u with
    | atom => rfl
    | app f a ihf iha => rw [instantiate, ihf, iha]
  simpa only [code, identity] using simulate h

#print axioms only_sk
#print axioms simulate
#print axioms from_source
end Lambda
