import InfinityLaw
import ComparisonBodies
import TypedNegation

/-!
A partial, bottom-up recognizer for a small classifier-expression language.

`named` means one of the five specified classifier leaves, not an arbitrary
scientific name. `equal` and `unequal` retain operand order and distinguish an
input from a literal or explicit negation. Recognition accepts only right-bound
positive/negative infinity literals, a single negation of the positive-infinity
literal, input unequal reflex, positive OR negative, and infinity NOR NaN.
Children can independently be named leaves or recognized expansions.

Negation is interpreted by TypedNegation.floatNegReference. Its existing
float_neg_body theorem identifies this with a sign-bit flip for every binary64
encoding. The recognizer accepts `negate _` and rejects other negations.
Refinement of this model to native Mojj negate remains outside the proof.

Gated nodes and unknown expressions have an arbitrary interpretation supplied
by the caller. Recognition always rejects them; no behavior for these nodes is
assumed in the soundness theorem. Other comparisons and other Boolean operand
orders have ordinary modeled semantics but are also rejected.

All Float64 bit patterns and every Nat -> Nat comparison lower bound are
quantified. This is a proof about this explicit syntax, not Mojj AST parsing,
node metadata, arithmetic, dtype/shape checks, compiler lowering, or hardware
floating-point exceptions. The list results assume plain elementwise mapping.
-/
namespace MaskRecognition

abbrev Bits := BitVec 64

inductive Classifier where
  | infinite | positive | negative | nan | finite
  deriving DecidableEq, Repr

def classify : Classifier -> Bits -> Bool
  | .infinite => InfinityLaw.nativeInfinite
  | .positive => InfinityLaw.nativePositive
  | .negative => InfinityLaw.nativeNegative
  | .nan => ComparisonBodies.isNaN
  | .finite => InfinityLaw.nativeFinite

inductive Operand where
  | input
  | literal (bits : Bits)
  | negate (operand : Operand)
  deriving DecidableEq, Repr

def operandValue (x : Bits) : Operand -> Bits
  | .input => x
  | .literal bits => bits
  | .negate operand => TypedNegation.floatNegReference (operandValue x operand)

inductive Expr where
  | named (kind : Classifier)
  | equal (left right : Operand)
  | unequal (left right : Operand)
  | disjoin (left right : Expr)
  | nor (left right : Expr)
  | gated (body : Expr)
  | other (tag : Nat)
  deriving DecidableEq, Repr

/-- Interpretation of nodes whose semantics this model deliberately leaves open. -/
abbrev Opaque := Expr -> Bits -> Bool

def evaluate (interpret : Opaque) (bound : Nat -> Nat) (x : Bits) : Expr -> Bool
  | .named kind => classify kind x
  | .equal left right =>
      (InfinityLaw.sourceCompare bound (operandValue x left) (operandValue x right)).equalBit
  | .unequal left right =>
      (InfinityLaw.sourceCompare bound (operandValue x left) (operandValue x right)).unequalBit
  | .disjoin left right => evaluate interpret bound x left || evaluate interpret bound x right
  | .nor left right => !(evaluate interpret bound x left || evaluate interpret bound x right)
  | .gated body => interpret (.gated body) x
  | .other tag => interpret (.other tag) x

def recognizeEquality : Operand -> Operand -> Option Classifier
  | .input, .literal bits =>
      if bits = InfinityLaw.positiveInfinity then some .positive
      else if bits = InfinityLaw.negativeInfinity then some .negative
      else none
  | .input, .negate (.literal bits) =>
      if bits = InfinityLaw.positiveInfinity then some .negative else none
  | _, _ => none

def recognizeUnequal : Operand -> Operand -> Option Classifier
  | .input, .input => some .nan
  | _, _ => none

def recognizeDisjoin : Option Classifier -> Option Classifier -> Option Classifier
  | some .positive, some .negative => some .infinite
  | _, _ => none

def recognizeNor : Option Classifier -> Option Classifier -> Option Classifier
  | some .infinite, some .nan => some .finite
  | _, _ => none

def recognize : Expr -> Option Classifier
  | .named kind => some kind
  | .equal left right => recognizeEquality left right
  | .unequal left right => recognizeUnequal left right
  | .disjoin left right => recognizeDisjoin (recognize left) (recognize right)
  | .nor left right => recognizeNor (recognize left) (recognize right)
  | .gated _ => none
  | .other _ => none

/-- The existing binary64 negation law specializes to the bound in `negate _`. -/
theorem negate_positive_infinity :
    TypedNegation.floatNegReference InfinityLaw.positiveInfinity =
      InfinityLaw.negativeInfinity := by
  rw [← TypedNegation.float_neg_body]
  decide

theorem sourceCompare_self (bound : Nat -> Nat) (x : Bits) :
    InfinityLaw.sourceCompare bound x x = ComparisonBodies.compareFloat bound x x := by
  rw [ComparisonBodies.compareFloat_self]
  cases hn : ComparisonBodies.isNaN x <;>
    simp [InfinityLaw.sourceCompare, hn]

theorem unequal_reflex_law (bound : Nat -> Nat) (x : Bits) :
    (InfinityLaw.sourceCompare bound x x).unequalBit = classify .nan x := by
  rw [sourceCompare_self]
  exact (ComparisonBodies.float_isnan bound x).symm

theorem disjoin_law (bound : Nat -> Nat) (x : Bits) :
    (classify .positive x || classify .negative x) = classify .infinite x := by
  simpa only [InfinityLaw.candidateInfinite, InfinityLaw.positive_law,
    InfinityLaw.negative_law, classify] using InfinityLaw.infinite_law bound x

theorem nor_law (x : Bits) :
    (!(classify .infinite x || classify .nan x)) = classify .finite x := rfl

/-- Successful recognition agrees for arbitrary input, bound, and excluded-node interpretation. -/
theorem recognize_sound (e : Expr) (kind : Classifier)
    (success : recognize e = some kind) (interpret : Opaque) (bound : Nat -> Nat) (x : Bits) :
    evaluate interpret bound x e = classify kind x := by
  induction e generalizing kind with
  | named leaf =>
      simp only [recognize, Option.some.injEq] at success
      cases success
      rfl
  | equal left right =>
      cases left with
      | literal bits => simp [recognize, recognizeEquality] at success
      | negate operand => simp [recognize, recognizeEquality] at success
      | input =>
          cases right with
          | input => simp [recognize, recognizeEquality] at success
          | literal bits =>
              by_cases hp : bits = InfinityLaw.positiveInfinity
              · subst bits
                simp [recognize, recognizeEquality] at success
                cases success
                exact InfinityLaw.positive_law bound x
              · by_cases hn : bits = InfinityLaw.negativeInfinity
                · subst bits
                  simp [recognize, recognizeEquality, hp] at success
                  cases success
                  exact InfinityLaw.negative_law bound x
                · simp [recognize, recognizeEquality, hp, hn] at success
          | negate operand =>
              cases operand with
              | input => simp [recognize, recognizeEquality] at success
              | negate operand => simp [recognize, recognizeEquality] at success
              | literal bits =>
                  by_cases hp : bits = InfinityLaw.positiveInfinity
                  · subst bits
                    simp [recognize, recognizeEquality] at success
                    cases success
                    simp only [evaluate, operandValue, negate_positive_infinity]
                    exact InfinityLaw.negative_law bound x
                  · simp [recognize, recognizeEquality, hp] at success
  | unequal left right =>
      cases left <;> cases right <;> simp [recognize, recognizeUnequal] at success
      cases success
      exact unequal_reflex_law bound x
  | disjoin left right ihLeft ihRight =>
      cases hl : recognize left with
      | none => simp [recognize, recognizeDisjoin, hl] at success
      | some leftKind =>
          cases hr : recognize right with
          | none => cases leftKind <;> simp [recognize, recognizeDisjoin, hl, hr] at success
          | some rightKind =>
              cases leftKind <;> cases rightKind <;>
                simp [recognize, recognizeDisjoin, hl, hr] at success
              cases success
              simp only [evaluate, ihLeft .positive hl, ihRight .negative hr]
              exact disjoin_law bound x
  | nor left right ihLeft ihRight =>
      cases hl : recognize left with
      | none => simp [recognize, recognizeNor, hl] at success
      | some leftKind =>
          cases hr : recognize right with
          | none => cases leftKind <;> simp [recognize, recognizeNor, hl, hr] at success
          | some rightKind =>
              cases leftKind <;> cases rightKind <;>
                simp [recognize, recognizeNor, hl, hr] at success
              cases success
              simp only [evaluate, ihLeft .infinite hl, ihRight .nan hr]
              exact nor_law x
  | gated body ih => simp [recognize] at success
  | other tag => simp [recognize] at success

theorem mapped_sound (e : Expr) (kind : Classifier) (success : recognize e = some kind)
    (interpret : Opaque) (bound : Nat -> Nat) (xs : List Bits) :
    xs.map (fun x => evaluate interpret bound x e) = xs.map (classify kind) := by
  exact congrArg (fun f => xs.map f) (funext (recognize_sound e kind success interpret bound))

theorem any_sound (e : Expr) (kind : Classifier) (success : recognize e = some kind)
    (interpret : Opaque) (bound : Nat -> Nat) (xs : List Bits) :
    xs.any (fun x => evaluate interpret bound x e) = xs.any (classify kind) := by
  exact congrArg (fun f => xs.any f) (funext (recognize_sound e kind success interpret bound))

theorem all_sound (e : Expr) (kind : Classifier) (success : recognize e = some kind)
    (interpret : Opaque) (bound : Nat -> Nat) (xs : List Bits) :
    xs.all (fun x => evaluate interpret bound x e) = xs.all (classify kind) := by
  exact congrArg (fun f => xs.all f) (funext (recognize_sound e kind success interpret bound))

theorem count_sound (e : Expr) (kind : Classifier) (success : recognize e = some kind)
    (interpret : Opaque) (bound : Nat -> Nat) (xs : List Bits) :
    xs.countP (fun x => evaluate interpret bound x e) = xs.countP (classify kind) := by
  exact congrArg (fun f => xs.countP f) (funext (recognize_sound e kind success interpret bound))

-- Checked acceptance examples include both partially expanded infinity branches,
-- either partially expanded finite branch, and the fully expanded finite form.
def expandedPositive : Expr := .equal .input (.literal InfinityLaw.positiveInfinity)
def expandedNegative : Expr := .equal .input (.literal InfinityLaw.negativeInfinity)
def negatedInfinityNegative : Expr :=
  .equal .input (.negate (.literal InfinityLaw.positiveInfinity))
def expandedNaN : Expr := .unequal .input .input
def mixedInfiniteLeft : Expr := .disjoin (.named .positive) expandedNegative
def mixedInfiniteRight : Expr := .disjoin expandedPositive (.named .negative)
def mixedFiniteLeft : Expr := .nor mixedInfiniteLeft (.named .nan)
def mixedFiniteRight : Expr := .nor (.named .infinite) expandedNaN
def expandedFinite : Expr := .nor (.disjoin expandedPositive expandedNegative) expandedNaN
def negatedInfinityFinite : Expr :=
  .nor (.disjoin expandedPositive negatedInfinityNegative) expandedNaN

theorem acceptance_examples :
    recognize negatedInfinityNegative = some .negative ∧
    recognize negatedInfinityFinite = some .finite ∧
    recognize mixedInfiniteLeft = some .infinite ∧
    recognize mixedInfiniteRight = some .infinite ∧
    recognize mixedFiniteLeft = some .finite ∧
    recognize mixedFiniteRight = some .finite ∧
    recognize expandedFinite = some .finite := by decide

theorem mixed_expansion_sound (interpret : Opaque) (bound : Nat -> Nat) (x : Bits) :
    evaluate interpret bound x mixedFiniteLeft = classify .finite x ∧
    evaluate interpret bound x mixedFiniteRight = classify .finite x ∧
    evaluate interpret bound x expandedFinite = classify .finite x := by
  exact ⟨recognize_sound _ _ (by decide) interpret bound x,
    recognize_sound _ _ (by decide) interpret bound x,
    recognize_sound _ _ (by decide) interpret bound x⟩

theorem negated_expansion_sound (interpret : Opaque) (bound : Nat -> Nat) (x : Bits) :
    evaluate interpret bound x negatedInfinityNegative = classify .negative x ∧
    evaluate interpret bound x negatedInfinityFinite = classify .finite x := by
  exact ⟨recognize_sound _ _ (by decide) interpret bound x,
    recognize_sound _ _ (by decide) interpret bound x⟩

theorem rejects_left_bound (bits : Bits) :
    recognize (.equal (.literal bits) .input) = none := rfl

theorem rejects_negated_left_bound (operand : Operand) :
    recognize (.equal (.negate operand) .input) = none := rfl

theorem rejects_negated_other_literal (bits : Bits)
    (notPositiveInfinity : bits ≠ InfinityLaw.positiveInfinity) :
    recognize (.equal .input (.negate (.literal bits))) = none := by
  simp [recognize, recognizeEquality, notPositiveInfinity]

theorem rejects_negated_input :
    recognize (.equal .input (.negate .input)) = none := rfl

theorem rejects_nested_negate (operand : Operand) :
    recognize (.equal .input (.negate (.negate operand))) = none := rfl

theorem rejects_negated_literal_controls :
    recognize (.equal .input (.negate (.literal InfinityLaw.negativeInfinity))) = none ∧
    recognize (.equal .input (.negate (.literal 0x0000000000000000))) = none ∧
    recognize (.equal .input (.negate (.literal 0x8000000000000000))) = none ∧
    recognize (.equal .input (.negate (.literal 0x3ff0000000000000))) = none ∧
    recognize (.equal .input (.negate (.literal 0x7ff0000000000001))) = none ∧
    recognize (.equal .input (.negate (.literal 0x7ff80000000000ab))) = none := by decide

theorem rejects_wrong_order :
    recognize (.disjoin (.named .negative) (.named .positive)) = none ∧
    recognize (.nor (.named .nan) (.named .infinite)) = none := by decide

theorem rejects_wrong_combinations :
    recognize (.disjoin (.named .positive) (.named .nan)) = none ∧
    recognize (.disjoin (.named .infinite) (.named .nan)) = none ∧
    recognize (.nor (.named .positive) (.named .negative)) = none ∧
    recognize (.equal .input .input) = none := by decide

theorem rejects_gate (e : Expr) : recognize (.gated e) = none := rfl
theorem rejects_other (tag : Nat) : recognize (.other tag) = none := rfl

#print axioms negate_positive_infinity
#print axioms sourceCompare_self
#print axioms unequal_reflex_law
#print axioms disjoin_law
#print axioms nor_law
#print axioms recognize_sound
#print axioms mapped_sound
#print axioms any_sound
#print axioms all_sound
#print axioms count_sound
#print axioms acceptance_examples
#print axioms mixed_expansion_sound
#print axioms negated_expansion_sound
#print axioms rejects_negated_left_bound
#print axioms rejects_negated_other_literal
#print axioms rejects_negated_input
#print axioms rejects_nested_negate
#print axioms rejects_negated_literal_controls
#print axioms rejects_left_bound
#print axioms rejects_wrong_order
#print axioms rejects_wrong_combinations
#print axioms rejects_gate
#print axioms rejects_other

end MaskRecognition
