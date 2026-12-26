import Init

/-! A fixed reduction tree with backend freedom only at NaN/NaN merges.
`N` represents non-NaN values closed under `roundedAdd`; for squared Float64
inputs and zero seeds these are nonnegative finite values, both zeros, and +inf.
`P` is the FULL quieted NaN bit pattern, including sign and payload.
This is an abstract arithmetic model, not a formalization of IEEE binary64.
-/
namespace PairwiseReplay

universe u v w
variable {I : Type u} {N : Type v} {P : Type w}

inductive Value (N : Type v) (P : Type w) where
  | number : N → Value N P
  | nan : P → Value N P
  deriving DecidableEq

-- `roundedAdd` may be nonassociative, noncommutative, and nonidentity at zero.
-- Its non-NaN closure excludes newly generated NaNs such as +inf + -inf.
inductive Adds (roundedAdd : N → N → N) : Value N P → Value N P → Value N P → Prop
  | numbers (a b : N) : Adds roundedAdd (.number a) (.number b) (.number (roundedAdd a b))
  | nanLeft (p : P) (b : Value N P) : Adds roundedAdd (.nan p) b (.nan p)
  | nanRight (a : Value N P) (p : P) : Adds roundedAdd a (.nan p) (.nan p)

-- Seeds model the actual -0/+0 additions. Nodes retain every rounding boundary.
-- Neither path may change this tree, even if a different grouping looks equal.
inductive Tree (I : Type u) (N : Type v) where
  | input : I → Tree I N
  | seed : N → Tree I N
  | add : Tree I N → Tree I N → Tree I N

def Tree.inputs : Tree I N → List I
  | .input i => [i]
  | .seed _ => []
  | .add left right => left.inputs ++ right.inputs

def Tree.map (source : I → Value N P) : Tree I N → Tree (Value N P) N
  | .input i => .input (source i)
  | .seed n => .seed n
  | .add left right => .add (left.map source) (right.map source)

inductive Eval (roundedAdd : N → N → N) (source : I → Value N P) :
    Tree I N → Value N P → Prop
  | input (i : I) : Eval roundedAdd source (.input i) (source i)
  | seed (n : N) : Eval roundedAdd source (.seed n) (.number n)
  | add {left right : Tree I N} {a b result : Value N P} :
      Eval roundedAdd source left a → Eval roundedAdd source right b →
      Adds roundedAdd a b result → Eval roundedAdd source (.add left right) result

-- Erasing the NaN identity leaves a completely deterministic evaluation.
def Value.numeric : Value N P → Option N
  | .number n => some n
  | .nan _ => none

def numericAdd (roundedAdd : N → N → N) : Option N → Option N → Option N
  | none, _ => none
  | some _, none => none
  | some a, some b => some (roundedAdd a b)

def Tree.numeric (roundedAdd : N → N → N) (source : I → Value N P) : Tree I N → Option N
  | .input i => (source i).numeric
  | .seed n => some n
  | .add left right => numericAdd roundedAdd (left.numeric roundedAdd source) (right.numeric roundedAdd source)

theorem Adds.numeric_eq {roundedAdd : N → N → N} {a b result : Value N P}
    (h : Adds roundedAdd a b result) :
    result.numeric = numericAdd roundedAdd a.numeric b.numeric := by
  cases h with
  | numbers a b => rfl
  | nanLeft p b => rfl
  | nanRight a p => cases a <;> rfl

theorem Eval.numeric_eq {roundedAdd : N → N → N} {source : I → Value N P}
    {tree : Tree I N} {result : Value N P} (h : Eval roundedAdd source tree result) :
    result.numeric = tree.numeric roundedAdd source := by
  induction h with
  | input i => rfl
  | seed n => rfl
  | add left right added ihLeft ihRight =>
      simpa only [Tree.numeric, ihLeft, ihRight] using added.numeric_eq

def PayloadOK (expected : P) : Value N P → Prop
  | .number _ => True
  | .nan p => p = expected

-- Literal UInt64 mirror of `_conflicting_nan`, before any IEEE arithmetic.
def rawIsNaN (bits : UInt64) : Bool :=
  decide ((bits &&& 0x7fffffffffffffff) > 0x7ff0000000000000)

def quietBits (bits : UInt64) : UInt64 := bits ||| 0x0008000000000000

def conflictingRaw (bits result : UInt64) : Bool :=
  rawIsNaN bits && decide (quietBits bits ≠ result)

def decodeBits (bits : UInt64) : Value UInt64 UInt64 :=
  if rawIsNaN bits then .nan (quietBits bits) else .number bits

theorem conflictingRaw_false_iff (bits result : UInt64) :
    conflictingRaw bits result = false ↔ PayloadOK result (decodeBits bits) := by
  unfold conflictingRaw decodeBits
  cases rawIsNaN bits <;> simp [PayloadOK]

def singlePayloadRaw (sourceBits : List UInt64) (result : UInt64) : Bool :=
  sourceBits.all (fun bits => !conflictingRaw bits result)

theorem singlePayloadRaw_true_iff (sourceBits : List UInt64) (result : UInt64) :
    singlePayloadRaw sourceBits result = true ↔
      ∀ bits ∈ sourceBits, PayloadOK result (decodeBits bits) := by
  simp only [singlePayloadRaw, List.all_eq_true, Bool.not_eq_true',
    conflictingRaw_false_iff]

def NoConflict (source : I → Value N P) : Tree I N → P → Prop
  | .input i, expected => PayloadOK expected (source i)
  | .seed _, _ => True
  | .add left right, expected => NoConflict source left expected ∧ NoConflict source right expected

-- The same condition as the source scan: each source NaN quiets to the
-- observed result bits. Both NaN sign and payload are part of `expected`.
theorem noConflict_iff_scan (source : I → Value N P) (tree : Tree I N) (expected : P) :
    NoConflict source tree expected ↔
      ∀ i ∈ tree.inputs, PayloadOK expected (source i) := by
  induction tree with
  | input i => simp [NoConflict, Tree.inputs]
  | seed n => simp [NoConflict, Tree.inputs]
  | add left right ihLeft ihRight =>
      simp [NoConflict, Tree.inputs, ihLeft, ihRight, List.mem_append, or_imp,
        forall_and]

-- A scan may include more indices than the reduction tree. Requiring every
-- referenced index to be covered is enough. Scan order and duplicates do not matter.
theorem noConflict_of_raw_scan (sourceBits : I → UInt64) (tree : Tree I UInt64)
    (scanned : List I) (expected : UInt64)
    (covers : ∀ i ∈ tree.inputs, i ∈ scanned)
    (guard : singlePayloadRaw (scanned.map sourceBits) expected = true) :
    NoConflict (fun i => decodeBits (sourceBits i)) tree expected := by
  apply (noConflict_iff_scan _ tree expected).mpr
  intro i hi
  apply (singlePayloadRaw_true_iff _ expected).mp guard (sourceBits i)
  exact List.mem_map.mpr ⟨i, covers i hi, rfl⟩

theorem Adds.payload_ok {roundedAdd : N → N → N} {a b result : Value N P} {p : P}
    (h : Adds roundedAdd a b result) (ha : PayloadOK p a) (hb : PayloadOK p b) :
    PayloadOK p result := by
  cases h with
  | numbers a b => trivial
  | nanLeft q b => exact ha
  | nanRight a q => exact hb

theorem Eval.payload_ok {roundedAdd : N → N → N} {source : I → Value N P}
    {tree : Tree I N} {result : Value N P} (h : Eval roundedAdd source tree result)
    {p : P} (guard : NoConflict source tree p) : PayloadOK p result := by
  induction h with
  | input i => exact guard
  | seed n => trivial
  | add left right added ihLeft ihRight =>
      exact added.payload_ok (ihLeft guard.1) (ihRight guard.2)

-- Exactly the branch condition of the optimization: a non-NaN needs no scan.
def Accepted (source : I → Value N P) (tree : Tree I N) : Value N P → Prop
  | .number _ => True
  | .nan p => NoConflict source tree p

-- No premise assumes agreement of the two evaluations. They may choose
-- different operands independently at EVERY NaN/NaN merge.
theorem guarded_agreement {roundedAdd : N → N → N} {source : I → Value N P}
    {tree : Tree I N} {fast reference : Value N P}
    (hf : Eval roundedAdd source tree fast) (hr : Eval roundedAdd source tree reference)
    (guard : Accepted source tree fast) : fast = reference := by
  have sameNumeric : fast.numeric = reference.numeric := hf.numeric_eq.trans hr.numeric_eq.symm
  cases fast with
  | number n =>
      cases reference with
      | number m =>
          exact congrArg Value.number (Option.some.inj sameNumeric)
      | nan p => contradiction
  | nan p =>
      have payload := hr.payload_ok guard
      cases reference with
      | number n => contradiction
      | nan q =>
          exact congrArg Value.nan (show p = q from payload.symm)

-- Eager mapping evaluates the already mapped leaves with `id`; lazy mapping
-- computes `source i` when visiting each leaf. Pure rounded source values agree.
theorem eval_map_iff {roundedAdd : N → N → N} (source : I → Value N P)
    (tree : Tree I N) (result : Value N P) :
    Eval roundedAdd id (tree.map source) result ↔ Eval roundedAdd source tree result := by
  induction tree generalizing result with
  | input i =>
      constructor
      · intro h; cases h; exact .input i
      · intro h; cases h; exact .input (source i)
  | seed n => constructor <;> intro h <;> cases h <;> exact .seed n
  | add left right ihLeft ihRight =>
      constructor
      · intro h
        cases h with
        | add hl hr ha => exact .add (ihLeft _ |>.mp hl) (ihRight _ |>.mp hr) ha
      · intro h
        cases h with
        | add hl hr ha => exact .add (ihLeft _ |>.mpr hl) (ihRight _ |>.mpr hr) ha

inductive Mode where
  | sum
  | mean

-- Explicit postcondition required of mean: deterministic numeric division;
-- nonempty division preserves the quieted NaN bits; count=0 uses a shared NaN.
def finish (mode : Mode) (count : Nat) (divide : Nat → N → N) (emptyNaN : P)
    (total : Value N P) : Value N P :=
  match mode with
  | .sum => total
  | .mean => if count = 0 then .nan emptyNaN else
      match total with
      | .number n => .number (divide count n)
      | .nan p => .nan p

theorem finalized_guarded_agreement {roundedAdd : N → N → N} {source : I → Value N P}
    {tree : Tree I N} {fast reference : Value N P}
    (mode : Mode) (count : Nat) (divide : Nat → N → N) (emptyNaN : P)
    (hf : Eval roundedAdd source tree fast) (hr : Eval roundedAdd source tree reference)
    (guard : Accepted source tree (finish mode count divide emptyNaN fast)) :
    finish mode count divide emptyNaN fast = finish mode count divide emptyNaN reference := by
  cases mode with
  | sum => exact guarded_agreement hf hr guard
  | mean =>
      by_cases hcount : count = 0
      · simp [finish, hcount]
      · have rawGuard : Accepted source tree fast := by
          cases fast with
          | number n => trivial
          | nan p => simpa [finish, hcount, Accepted] using guard
        rw [guarded_agreement hf hr rawGuard]

-- Main eager/lazy result, with guard inspected AFTER sum/mean finishing.
theorem eager_lazy_guarded {roundedAdd : N → N → N} (source : I → Value N P)
    (tree : Tree I N) {fast reference : Value N P}
    (mode : Mode) (count : Nat) (divide : Nat → N → N) (emptyNaN : P)
    (hf : Eval roundedAdd source tree fast)
    (hr : Eval roundedAdd id (tree.map source) reference)
    (guard : Accepted source tree (finish mode count divide emptyNaN fast)) :
    finish mode count divide emptyNaN fast = finish mode count divide emptyNaN reference := by
  exact finalized_guarded_agreement mode count divide emptyNaN hf
    ((eval_map_iff source tree reference).mp hr) guard

-- Rejected candidates replay the supplied eager reference, exactly as the
-- native caller does. The accepted branch uses the derived theorem above.
theorem replay_eq_reference {roundedAdd : N → N → N} (source : I → Value N P)
    (tree : Tree I N) {fast reference : Value N P}
    (mode : Mode) (count : Nat) (divide : Nat → N → N) (emptyNaN : P)
    (hf : Eval roundedAdd source tree fast)
    (hr : Eval roundedAdd id (tree.map source) reference)
    [Decidable (Accepted source tree (finish mode count divide emptyNaN fast))] :
    (if Accepted source tree (finish mode count divide emptyNaN fast)
      then finish mode count divide emptyNaN fast
      else finish mode count divide emptyNaN reference) =
      finish mode count divide emptyNaN reference := by
  split
  · rename_i guard
    exact eager_lazy_guarded source tree mode count divide emptyNaN hf hr guard
  · rfl

-- Two legal executions choose different quiet NaNs. Dropping the guard is
-- unsound for the count=2 kernel shape: +0 + ((-0 + first) + second).
-- Numeric labels 0/1 stand for the distinct +0/-0 seed bit patterns here;
-- numeric arithmetic is never needed along these NaN-only derivations.
private def payloadA : Nat := 0x7ff8000000001111
private def payloadB : Nat := 0xfff8000000001111
private def twoNaNs : Tree (Value Nat Nat) Nat :=
  .add (.seed 0) (.add (.add (.seed 1) (.input (.nan payloadA))) (.input (.nan payloadB)))

example : Eval Nat.add id twoNaNs (.nan payloadA) :=
  .add (.seed _)
    (.add (.add (.seed _) (.input _) (.nanRight _ _)) (.input _) (.nanLeft _ _))
    (.nanRight _ _)

example : Eval Nat.add id twoNaNs (.nan payloadB) :=
  .add (.seed _)
    (.add (.add (.seed _) (.input _) (.nanRight _ _)) (.input _) (.nanRight _ _))
    (.nanRight _ _)

example : (Value.nan payloadA : Value Nat Nat) ≠ .nan payloadB := by decide

example : ¬ Accepted id twoNaNs (.nan payloadA) := by
  simp [Accepted, twoNaNs, NoConflict, PayloadOK, payloadA, payloadB]

-- Repeated identical NaNs can pass the scan.
example : Accepted id
    (Tree.add (.seed 0) (.add (.input (Value.nan payloadA : Value Nat Nat)) (.input (.nan payloadA))))
    (.nan payloadA) := by
  simp [Accepted, NoConflict, PayloadOK]

-- A payload change alone triggers replay. Quieting preserves the sign.
example : conflictingRaw 0xfff8000000001235 0xfff8000000001234 = true := by decide
example : decodeBits 0xfff0000000001234 = .nan 0xfff8000000001234 := by decide
example : conflictingRaw 0xfff0000000001234 0x7ff8000000001234 = true := by decide
example : singlePayloadRaw [0x3ff0000000000000, 0xfff0000000001234]
    0xfff8000000001234 = true := by decide

-- Empty mean bypasses the total and uses the same explicit NaN identity.
example (a b : Value Nat Nat) : finish .mean 0 Nat.div 99 a = finish .mean 0 Nat.div 99 b := rfl

end PairwiseReplay

#print axioms PairwiseReplay.Adds.numeric_eq
#print axioms PairwiseReplay.Eval.numeric_eq
#print axioms PairwiseReplay.conflictingRaw_false_iff
#print axioms PairwiseReplay.singlePayloadRaw_true_iff
#print axioms PairwiseReplay.noConflict_iff_scan
#print axioms PairwiseReplay.noConflict_of_raw_scan
#print axioms PairwiseReplay.Adds.payload_ok
#print axioms PairwiseReplay.Eval.payload_ok
#print axioms PairwiseReplay.guarded_agreement
#print axioms PairwiseReplay.eval_map_iff
#print axioms PairwiseReplay.finalized_guarded_agreement
#print axioms PairwiseReplay.eager_lazy_guarded
#print axioms PairwiseReplay.replay_eq_reference
