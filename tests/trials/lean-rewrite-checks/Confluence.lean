import Bracket

/-!
Uniqueness of observations does not require choosing an evaluation order.
One parallel step contracts any set of redexes, including nested ones.
Completing all the redexes of the starting term joins any two such steps.
-/
namespace Confluence
open Bracket Bracket.Term

inductive Parallel : Term → Term → Prop where
  | atom (x) : Parallel (.atom x) (.atom x)
  | app {f f' x x'} : Parallel f f' → Parallel x x' → Parallel (f ·ₐ x) (f' ·ₐ x')
  | k {x x' y y'} : Parallel x x' → Parallel y y' → Parallel (K ·ₐ x ·ₐ y) x'
  | s {f f' g g' x x'} : Parallel f f' → Parallel g g' → Parallel x x' →
      Parallel (S ·ₐ f ·ₐ g ·ₐ x) (f' ·ₐ x' ·ₐ (g' ·ₐ x'))

infix:40 " ⇉ " => Parallel

variable {x y z : Term}

theorem same (x : Term) : x ⇉ x := by
  induction x with
  | atom n => exact .atom n
  | app _ _ f a => exact .app f a

theorem sound (p : x ⇉ y) : x ↠ y := by
  induction p with
  | atom _ => exact .refl _
  | app _ _ f a => exact .app f a
  | k _ _ a _ => exact .trans (.k _ _) a
  | s _ _ _ f g a => exact .trans (.s _ _ _) (.app (.app f a) (.app g a))

def develop : Term → Term
  | .app (.app (.atom "K") x) _ => develop x
  | .app (.app (.app (.atom "S") f) g) x =>
    develop f ·ₐ develop x ·ₐ (develop g ·ₐ develop x)
  | .app f x => develop f ·ₐ develop x
  | .atom a => .atom a

-- Two arguments cannot contract an S at the head.
theorem partial_s {c : String} {a b t : Term} (h : c ≠ "K")
    (p : atom c ·ₐ a ·ₐ b ⇉ t) :
    ∃ u v, t = atom c ·ₐ u ·ₐ v ∧ a ⇉ u ∧ b ⇉ v := by
  cases p with
  | app q r =>
    cases q with
    | app head arg =>
      cases head
      exact ⟨_, _, rfl, arg, r⟩
  | k _ _ => contradiction

theorem complete (p : x ⇉ y) : y ⇉ develop x := by
  induction p with
  | atom n => exact .atom n
  | k _ _ a _ => exact a
  | s _ _ _ f g a => exact .app (.app f a) (.app g a)
  | @app f f' x x' pf _ ihf ihx =>
    by_cases hk : ∃ a, f = K ·ₐ a
    · obtain ⟨a, rfl⟩ := hk
      change f' ⇉ K ·ₐ develop a at ihf
      cases pf with
      | app pk _ =>
        cases pk
        cases ihf with
        | app _ px => exact .k px ihx
    by_cases hs : ∃ a b, f = S ·ₐ a ·ₐ b
    · obtain ⟨a, b, rfl⟩ := hs
      change f' ⇉ S ·ₐ develop a ·ₐ develop b at ihf
      obtain ⟨u, v, rfl, _, _⟩ := partial_s (by decide) pf
      obtain ⟨a', b', he, pa, pb⟩ := partial_s (by decide) ihf
      injection he with he hb
      injection he with _ ha
      subst a' b'
      exact .s pa pb ihx
    rw [develop]
    · exact .app ihf ihx
    all_goals grind [K, S]

inductive Steps : Term → Term → Prop where
  | nil (x : Term) : Steps x x
  | cons {x y z : Term} : x ⇉ y → Steps y z → Steps x z

theorem Steps.trans (p : Steps x y) (q : Steps y z) : Steps x z := by
  induction p with
  | nil => exact q
  | cons h _ ih => exact .cons h (ih q)

theorem Steps.left (p : Steps x y) (a : Term) : Steps (x ·ₐ a) (y ·ₐ a) := by
  induction p with
  | nil => exact .nil _
  | cons h _ ih => exact .cons (.app h (same a)) ih

theorem Steps.right (f : Term) (p : Steps x y) : Steps (f ·ₐ x) (f ·ₐ y) := by
  induction p with
  | nil => exact .nil _
  | cons h _ ih => exact .cons (.app (same f) h) ih

theorem steps (p : x ↠ y) : Steps x y := by
  induction p with
  | refl => exact .nil _
  | trans _ _ a b => exact a.trans b
  | app _ _ f a => exact (f.left _).trans (a.right _)
  | k a b => exact .cons (.k (same a) (same b)) (.nil _)
  | s f g a => exact .cons (.s (same f) (same g) (same a)) (.nil _)

theorem Steps.sound (p : Steps x y) : x ↠ y := by
  induction p with
  | nil => exact .refl _
  | cons h _ ih => exact .trans (Confluence.sound h) ih

-- Move a parallel step past a path of arbitrary length.
theorem strip (p : Steps x y) (q : x ⇉ z) : ∃ u, y ⇉ u ∧ Steps z u := by
  induction p generalizing z with
  | nil => exact ⟨_, q, .nil _⟩
  | cons h _ ih =>
    obtain ⟨u, r, t⟩ := ih (complete h)
    exact ⟨u, r, .cons (complete q) t⟩

theorem diamond (p : Steps x y) (q : Steps x z) : ∃ u, Steps y u ∧ Steps z u := by
  induction p generalizing z with
  | nil => exact ⟨_, q, .nil _⟩
  | cons h _ ih =>
    obtain ⟨_, r, t⟩ := strip q h
    obtain ⟨u, a, b⟩ := ih t
    exact ⟨u, a, .cons r b⟩

theorem join (p : x ↠ y) (q : x ↠ z) : ∃ u, y ↠ u ∧ z ↠ u := by
  obtain ⟨u, a, b⟩ := diamond (steps p) (steps q)
  exact ⟨u, a.sound, b.sound⟩

-- An observer supplies inert symbols, such as the two Boolean alternatives.
-- Only the arguments of a probe-headed result can change after it appears.
def head : Term → String
  | atom a => a
  | app f _ => head f

def inert (x : Term) := head x ≠ "S" ∧ head x ≠ "K"

theorem parallel_head (p : x ⇉ y) (h : inert x) : head y = head x := by
  induction p with
  | atom => rfl
  | app _ _ f _ => exact f h
  | k => exact False.elim (h.2 rfl)
  | s => exact False.elim (h.1 rfl)

theorem keeps_head (p : x ↠ y) (h : inert x) : head y = head x := by
  have path := steps p
  clear p
  induction path with
  | nil => rfl
  | cons r _ ih =>
    have e := parallel_head r h
    exact (ih (by unfold inert; rw [e]; exact h)).trans e

theorem unique_probe (p : x ↠ y) (q : x ↠ z) (hy : inert y) (hz : inert z) :
    head y = head z := by
  obtain ⟨_, a, b⟩ := join p q
  exact (keeps_head a hy).symm.trans (keeps_head b hz)

end Confluence

#print axioms Confluence.sound
#print axioms Confluence.complete
#print axioms Confluence.join
#print axioms Confluence.keeps_head
#print axioms Confluence.unique_probe
