import Confluence
import LinkedSum
import LinkedShape

/-!
Read a finite answer one constructor at a time. The arguments delivered by a
probe can still contain redexes. Two paths can therefore expose different
terms for the same tail. They need only admit a common reduct.
-/
namespace Observations
open Bracket Bracket.Term Confluence

variable {x y z f g : Term}

def Common (x y : Term) := ∃ z, x ↠ z ∧ y ↠ z

theorem Common.same (x : Term) : Common x x := ⟨x, .refl _, .refl _⟩

theorem Common.apply (p : Common x y) (a : Term) : Common (x ·ₐ a) (y ·ₐ a) := by
  obtain ⟨z, u, v⟩ := p
  exact ⟨z ·ₐ a, .app u (.refl _), .app v (.refl _)⟩

theorem Common.after (p : Common x y) (a : x ↠ f) (b : y ↠ g) : Common f g := by
  obtain ⟨_, u, v⟩ := p
  obtain ⟨_, r, s⟩ := join a u
  obtain ⟨_, t, d⟩ := join b (.trans v s)
  exact ⟨_, .trans r d, t⟩

theorem Common.same_head (p : Common x y) (hx : inert x) (hy : inert y) :
    head x = head y := by
  obtain ⟨_, a, b⟩ := p
  exact (keeps_head a hx).symm.trans (keeps_head b hy)

theorem parallel_parts (p : f ·ₐ x ⇉ z) (h : inert f) :
    ∃ g y, z = g ·ₐ y ∧ f ⇉ g ∧ x ⇉ y := by
  cases p with
  | app a b => exact ⟨_, _, rfl, a, b⟩
  | k => exact False.elim (h.2 rfl)
  | s => exact False.elim (h.1 rfl)

theorem split_steps (p : Steps y z) :
    ∀ f x, y = f ·ₐ x → inert f → ∃ g a, z = g ·ₐ a ∧ f ↠ g ∧ x ↠ a := by
  induction p with
  | nil => exact fun f x e _ => ⟨f, x, e, .refl _, .refl _⟩
  | cons h _ ih =>
    intro f x e hf
    rw [e] at h
    obtain ⟨g, a, eq, pf, px⟩ := parallel_parts h hf
    have hg : inert g := by unfold inert; rw [parallel_head pf hf]; exact hf
    obtain ⟨_, _, r, u, v⟩ := ih g a eq hg
    exact ⟨_, _, r, .trans (sound pf) u, .trans (sound px) v⟩

theorem Common.parts (p : Common (f ·ₐ x) (g ·ₐ y)) (hf : inert f) (hg : inert g) :
    Common f g ∧ Common x y := by
  obtain ⟨_, a, b⟩ := p
  obtain ⟨u, v, rfl, r, s⟩ := split_steps (steps a) _ _ rfl hf
  obtain ⟨_, _, e, t, d⟩ := split_steps (steps b) _ _ rfl hg
  injection e with eq1 eq2
  subst_vars
  exact ⟨⟨_, r, t⟩, ⟨_, s, d⟩⟩

variable {α : Type}

def Unique (read : Term → α → Prop) :=
  ∀ {x y a b}, Common x y → read x a → read y b → a = b

def ReadsBit (t : Term) (b : Bool) :=
  t ·ₐ atom "yes" ·ₐ atom "no" ↠ if b then atom "yes" else atom "no"

inductive ReadsList (read : Term → α → Prop) : Term → List α → Prop where
  | nil {t} : t ·ₐ atom "empty" ·ₐ atom "step" ↠ atom "empty" → ReadsList read t []
  | cons {t a as x xs} : t ·ₐ atom "empty" ·ₐ atom "step" ↠ atom "step" ·ₐ x ·ₐ xs →
      read x a → ReadsList read xs as → ReadsList read t (a :: as)

theorem unique_bit : Unique ReadsBit := by
  intro x y a b p r s
  have q := ((p.apply _).apply _).after r s
  cases a <;> cases b <;> try rfl
  all_goals
    have e := q.same_head (by simp [inert, head]) (by simp [inert, head])
    simp [head] at e

theorem unique_list {read : Term → α → Prop} (h : Unique read) :
    Unique (ReadsList read) := by
  intro x y a b p r s
  have i : inert (atom "step") := by simp [inert, head]
  have j : inert (atom "empty") := by simp [inert, head]
  induction r generalizing y b with
  | nil r =>
    cases s with
    | nil => rfl
    | cons u _ _ =>
      exact absurd (((p.apply _).apply _).after r u |>.same_head j i)
        (show "empty" ≠ "step" by decide)
  | cons r x _ ih =>
    cases s with
    | nil u =>
      exact absurd (((p.apply _).apply _).after r u |>.same_head i j)
        (show "step" ≠ "empty" by decide)
    | cons u y ys =>
      obtain ⟨front, tail⟩ := (((p.apply _).apply _).after r u).parts i i
      rw [h (front.parts i i).2 x y, ih tail ys]

def ReadsNat (t : Term) (n : Nat) := ReadsList ReadsBit t (List.replicate n true)

theorem unique_nat : Unique ReadsNat := by
  intro _ _ a b p r s
  simpa using congrArg List.length (unique_list unique_bit p r s)

structure Payload where
  tag : Nat
  dims : List Nat
  atoms : List (List Bool)

def ReadsNoun (t : Term) (n : Payload) :=
  ∃ a b c, t ·ₐ atom "use" ↠ atom "use" ·ₐ a ·ₐ b ·ₐ c ∧
    ReadsNat a n.tag ∧ ReadsList ReadsNat b n.dims ∧ ReadsList (ReadsList ReadsBit) c n.atoms

theorem unique_noun : Unique ReadsNoun := by
  rintro _ _ ⟨_, _, _⟩ ⟨_, _, _⟩ p ⟨_, _, _, r, a, b, c⟩ ⟨_, _, _, s, d, e, f⟩
  have i : inert (atom "use") := by simp [inert, head]
  obtain ⟨front, atoms⟩ := ((p.apply _).after r s).parts i i
  obtain ⟨start, dims⟩ := front.parts i i
  have ht := unique_nat (start.parts i i).2 a d
  have hd := unique_list unique_nat dims b e
  have ha := unique_list (unique_list unique_bit) atoms c f
  simp only at ht hd ha
  rw [ht, hd, ha]

open LinkedLists LinkedBits LinkedArithmetic LinkedAdder
variable {w : Env} (l : LinkedLists.Laws w) (b : LinkedBits.Laws w)

include l in
theorem read_list {read : Term → α → Prop} {enc : α → Term}
    (h : ∀ a, read (enc a) a) (xs : List α) : ReadsList read (encode w (xs.map enc)) xs := by
  induction xs with
  | nil => exact .nil (l.r_nil _ _)
  | cons a as ih => exact .cons (l.r_cons _ _ _ _) (h a) ih

include b in
theorem read_bit (x : Bool) : ReadsBit (bit w x) x := select_bit b x _ _

include l b in
theorem read_nat (n : Nat) : ReadsNat (unary w n) n := by
  have h := read_list l (read_bit b) (List.replicate n true)
  rw [List.map_replicate] at h
  exact h

def pack (w : Env) (n : Payload) :=
  noun w (unary w n.tag) n.dims (n.atoms.map (encodeBits w))

include l b in
theorem read_noun (n : Payload) : ReadsNoun (pack w n) n :=
  ⟨_, _, _, l.r_noun _ _ _ _, read_nat l b _, read_list l (read_nat l b) _,
    read_list l (read_list l (read_bit b)) _⟩

/-- Structural operations retain the dtype and every atom bit verbatim. -/
def Payload.ravel (n : Payload) : Payload := ⟨n.tag, [n.atoms.length], n.atoms⟩

def Payload.itemize (n : Payload) : Payload := ⟨n.tag, 1 :: n.dims, n.atoms⟩

/-- Dimensions are converted to the same low 64 bits as the linked word encoder. -/
def Payload.shape (n : Payload) : Payload :=
  ⟨0, [n.dims.length], n.dims.map (fun d => bits (BitVec.ofNat 64 d))⟩

def Payload.tally (n : Payload) : Payload :=
  ⟨0, [], [bits (BitVec.ofNat 64 (n.dims.headD 1))]⟩

-- A noun answer exists, and every successful observation agrees with it.
theorem read_noun_after {t z : Term} {n : Payload} (p : t ↠ z)
    (h : ReadsNoun z n) (answer : Payload) : ReadsNoun t answer ↔ answer = n := by
  constructor
  · intro observed
    exact unique_noun ⟨_, p, .refl _⟩ observed h
  · rintro rfl
    obtain ⟨a, b, c, observed, tag, dims, atoms⟩ := h
    exact ⟨a, b, c, .trans (.app p (.refl _)) observed, tag, dims, atoms⟩

include l b in
theorem read_packed {t : Term} {n : Payload} (p : t ↠ pack w n) (answer : Payload) :
    ReadsNoun t answer ↔ answer = n :=
  read_noun_after p (read_noun l b n) answer

include l b in
theorem ravel (n answer : Payload) :
    ReadsNoun (w "ravel" ·ₐ pack w n) answer ↔ answer = n.ravel := by
  apply read_packed l b (n := n.ravel) (answer := answer)
  simpa only [pack, Payload.ravel, List.length_map] using
    LinkedLists.ravel l (unary w n.tag) n.dims (n.atoms.map (encodeBits w))

include l b in
theorem itemize (n answer : Payload) :
    ReadsNoun (w "itemize" ·ₐ pack w n) answer ↔ answer = n.itemize := by
  exact read_packed l b (LinkedLists.itemize l (unary w n.tag) n.dims
    (n.atoms.map (encodeBits w))) answer

include l b in
theorem ravel_itemize (n answer : Payload) :
    ReadsNoun (w "ravel" ·ₐ (w "itemize" ·ₐ pack w n)) answer ↔ answer = n.ravel := by
  apply read_packed l b (n := n.ravel) (answer := answer)
  have p := Reduces.trans
    (.app (.refl (w "ravel"))
      (LinkedLists.itemize l (unary w n.tag) n.dims (n.atoms.map (encodeBits w))))
    (LinkedLists.ravel l (unary w n.tag) (1 :: n.dims) (n.atoms.map (encodeBits w)))
  simpa only [pack, Payload.ravel, List.length_map] using p

include l b in
theorem shape (e : LinkedExtent.Laws w) (h : LinkedShape.Laws w) (n answer : Payload) :
    ReadsNoun (w "shape" ·ₐ pack w n) answer ↔ answer = n.shape := by
  apply read_packed l b (n := n.shape) (answer := answer)
  simpa only [pack, Payload.shape, List.map_map, Function.comp_def, word] using
    LinkedShape.shape l b e h (unary w n.tag) n.dims (n.atoms.map (encodeBits w))

include l b in
theorem tally (e : LinkedExtent.Laws w) (v : LinkedScalar.Laws w)
    (h : LinkedShape.Laws w) (n answer : Payload) :
    ReadsNoun (w "tally" ·ₐ pack w n) answer ↔ answer = n.tally := by
  exact read_packed l b
    (LinkedShape.tally l b e v h (unary w n.tag) n.dims (n.atoms.map (encodeBits w))) answer

def output (r : Option (BitVec 64)) : List Payload :=
  r.toList.map (fun x => ⟨0, [], [bits x]⟩)

-- An answer exists, and every successful finite observation agrees with it.
theorem read_after {t z : Term} {xs : List Payload} (p : t ↠ z)
    (h : ReadsList ReadsNoun z xs) (ys : List Payload) : ReadsList ReadsNoun t ys ↔ ys = xs := by
  constructor
  · intro hy
    exact unique_list unique_noun ⟨_, p, .refl _⟩ hy h
  · rintro rfl
    have q := Reduces.app (Reduces.app p (.refl (atom "empty"))) (.refl (atom "step"))
    cases h with
    | nil u => exact .nil (.trans q u)
    | cons u v d => exact .cons (.trans q u) v d

include l b in
theorem read_result {t : Term} {r : Option (BitVec 64)} (p : t ↠ result w r)
    (ys : List Payload) : ReadsList ReadsNoun t ys ↔ ys = output r := by
  have h : ReadsList ReadsNoun (result w r) (output r) := by
    have h := read_list l (read_noun l b) (output r)
    cases r <;> exact h
  exact read_after p h ys

end Observations

#print axioms Observations.unique_bit
#print axioms Observations.unique_list
#print axioms Observations.unique_nat
#print axioms Observations.unique_noun
#print axioms Observations.read_noun
#print axioms Observations.read_noun_after
#print axioms Observations.read_packed
#print axioms Observations.ravel
#print axioms Observations.itemize
#print axioms Observations.ravel_itemize
#print axioms Observations.shape
#print axioms Observations.tally
#print axioms Observations.read_after
#print axioms Observations.read_result
