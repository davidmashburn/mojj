import CheckedProduct

/-!
Reference law for numpy.multiply on pairs supplied in broadcast order.

For two Int64 inputs the first overflow restarts the entire product with
wrapping arithmetic. A mixed mask and integer pair needs no retry. Two
masks use the less-than definition of AND. The Float64 paths share an
arbitrary atom operation, so their equality only checks dispatch.

The signed range test also agrees with CheckedProduct's widened recurrence.
These laws assume valid inputs and a common sequence of pairs. Broadcast
offsets, validation, Mojo and SK execution, floating-point behavior and
resource limits are outside the model.
-/
namespace WrapProduct

abbrev Bits := BitVec 64

def signedRange (n : Int) : Prop := -(2 ^ 63) ≤ n ∧ n < 2 ^ 63

instance (n : Int) : Decidable (signedRange n) :=
  inferInstanceAs (Decidable (-(2 ^ 63) ≤ n ∧ n < 2 ^ 63))

/-- Ordinary exact checked integer times; overflow is represented by none. -/
def checkedTimes (x y : Bits) : Option Int :=
  let product := x.toInt * y.toInt
  if signedRange product then some product else none

/-- Int64 native multiplication, independently specified as modular words. -/
def nativeTimes (x y : Bits) : Int := (x * y).toInt

/-- Exact successful results are proved from the checked operation's body. -/
theorem checkedTimes_success_exact (x y : Bits) (n : Int)
    (success : checkedTimes x y = some n) : n = x.toInt * y.toInt := by
  change (if signedRange (x.toInt * y.toInt) then some (x.toInt * y.toInt) else none) = some n at success
  split at success
  next => exact (Option.some.inj success).symm
  next => contradiction

/-- Every representable mathematical product is accepted, and only those are. -/
theorem checkedTimes_none_iff (x y : Bits) :
    checkedTimes x y = none ↔ ¬ signedRange (x.toInt * y.toInt) := by
  simp [checkedTimes]

/-- An independent checked implementation realizes this checked-times contract. -/
theorem checkedTimes_eq_checkedMultiply (x : Bits) (bits : List Bool)
    (length_eq : bits.length = 64) :
    checkedTimes x (RunProduct.decode 64 bits) =
      (CheckedProduct.checkedMultiply x bits).map BitVec.toInt := by
  cases result : CheckedProduct.checkedMultiply x bits with
  | none =>
    have overflow := (CheckedProduct.checkedMultiply_none_iff x bits length_eq).mp result
    have outside : ¬ signedRange (x.toInt * (RunProduct.decode 64 bits).toInt) := by
      unfold signedRange
      omega
    simp [checkedTimes, outside]
  | some word =>
    have exact_product :=
      CheckedProduct.checkedMultiply_success_exact x word bits length_eq result
    have inside : signedRange (x.toInt * (RunProduct.decode 64 bits).toInt) := by
      rw [← exact_product]
      exact ⟨BitVec.le_toInt word, BitVec.toInt_lt⟩
    simp only [checkedTimes, ite_eq_left inside, Option.map_some]
    exact congrArg some exact_product.symm

/-- No mathematical overflow implies exact equality to native modular times. -/
theorem nativeTimes_exact (x y : Bits)
    (inside : signedRange (x.toInt * y.toInt)) :
    nativeTimes x y = x.toInt * y.toInt := by
  have encoded : BitVec.ofInt 64 (x.toInt * y.toInt) = x * y := by
    rw [BitVec.ofInt_mul, BitVec.ofInt_toInt, BitVec.ofInt_toInt]
  unfold nativeTimes
  rw [← encoded]
  exact BitVec.toInt_ofInt_eq_self (by decide) inside.1 inside.2

theorem checkedTimes_agrees_iff (x y : Bits) :
    checkedTimes x y = some (nativeTimes x y) ↔
      signedRange (x.toInt * y.toInt) := by
  by_cases inside : signedRange (x.toInt * y.toInt)
  · simp [checkedTimes, inside, nativeTimes_exact x y inside]
  · simp [checkedTimes, inside]

/-- Sequencing preserves no partial result after a checked failure. -/
def collect : List (Option Int) → Option (List Int)
  | [] => some []
  | none :: _ => none
  | some head :: rest => (collect rest).map (List.cons head)

def checkedPass (pairs : List (Bits × Bits)) : Option (List Int) :=
  collect (pairs.map (fun p => checkedTimes p.1 p.2))

def nativeProduct (pairs : List (Bits × Bits)) : List Int :=
  pairs.map (fun p => nativeTimes p.1 p.2)

/-- The fallback receives the whole original stream, never a remaining suffix. -/
def referenceProduct (pairs : List (Bits × Bits)) : List Int :=
  (checkedPass pairs).getD (nativeProduct pairs)

theorem checkedPass_none_iff (pairs : List (Bits × Bits)) :
    checkedPass pairs = none ↔
      ∃ p ∈ pairs, ¬ signedRange (p.1.toInt * p.2.toInt) := by
  induction pairs with
  | nil => simp [checkedPass, collect]
  | cons p ps ih =>
    by_cases inside : signedRange (p.1.toInt * p.2.toInt)
    · simpa [checkedPass, collect, checkedTimes, inside] using ih
    · simp [checkedPass, collect, checkedTimes, inside]

theorem checkedPass_exact (pairs : List (Bits × Bits)) :
    checkedPass pairs = none ∨ checkedPass pairs = some (nativeProduct pairs) := by
  induction pairs with
  | nil => exact Or.inr rfl
  | cons p ps ih =>
    by_cases inside : signedRange (p.1.toInt * p.2.toInt)
    · have head := (checkedTimes_agrees_iff p.1 p.2).mpr inside
      rcases ih with failed | exactTail
      · left
        simpa only [checkedPass, List.map_cons, collect, head, Option.map_none] using
          congrArg (fun tail => tail.map (List.cons (nativeTimes p.1 p.2))) failed
      · right
        simpa only [checkedPass, List.map_cons, collect, nativeProduct, Option.map_some, head] using
          congrArg (fun tail => tail.map (List.cons (nativeTimes p.1 p.2))) exactTail
    · left
      simp [checkedPass, collect, checkedTimes, inside]

/-- Arbitrary finite pair sequences, including empty streams and overflows. -/
theorem referenceProduct_eq_native (pairs : List (Bits × Bits)) :
    referenceProduct pairs = nativeProduct pairs := by
  rcases checkedPass_exact pairs with failed | exactPass
  · simp [referenceProduct, failed]
  · simp [referenceProduct, exactPass]

/-- A checked overflow at any position restarts the entire stream. -/
theorem overflow_restarts_entire_stream
    (before after : List (Bits × Bits)) (x y : Bits)
    (overflow : ¬ signedRange (x.toInt * y.toInt)) :
    checkedPass (before ++ (x, y) :: after) = none ∧
    referenceProduct (before ++ (x, y) :: after) =
      nativeProduct (before ++ (x, y) :: after) := by
  constructor
  · rw [checkedPass_none_iff]
    exact ⟨(x, y), by simp, overflow⟩
  · exact referenceProduct_eq_native _

/-- Masks enter numeric times only through the ordinary 0/1 embedding. -/
def maskWord (b : Bool) : Bits := if b then 1 else 0

def maskInt (b : Bool) : Int := if b then 1 else 0

@[simp] theorem maskWord_toInt (b : Bool) : (maskWord b).toInt = maskInt b := by
  cases b <;> decide

theorem mask_left_in_range (b : Bool) (x : Bits) :
    signedRange ((maskWord b).toInt * x.toInt) := by
  cases b
  · simp [maskWord, signedRange]
  · simpa [maskWord, signedRange] using And.intro (BitVec.le_toInt x) (BitVec.toInt_lt (x := x))

theorem mask_right_in_range (b : Bool) (x : Bits) :
    signedRange (x.toInt * (maskWord b).toInt) := by
  rw [Int.mul_comm]
  exact mask_left_in_range b x

/-- Both mask positions are safe for all 2^64 integer encodings. -/
theorem masks_cannot_overflow (b : Bool) (x : Bits) :
    checkedTimes (maskWord b) x = some (if b then x.toInt else 0) ∧
    checkedTimes x (maskWord b) = some (if b then x.toInt else 0) := by
  have leftSafe := mask_left_in_range b x
  have rightSafe := mask_right_in_range b x
  constructor
  · simp only [checkedTimes, ite_eq_left leftSafe]
    cases b <;> simp [maskWord]
  · simp only [checkedTimes, ite_eq_left rightSafe]
    cases b <;> simp [maskWord]

/-- In particular multiplying Int64.MIN by either mask never overflows. -/
theorem masks_include_min (b : Bool) :
    checkedTimes (maskWord b) (BitVec.intMin 64) =
      some (if b then -(2 ^ 63) else 0) ∧
    checkedTimes (BitVec.intMin 64) (maskWord b) =
      some (if b then -(2 ^ 63) else 0) := by
  simpa only [BitVec.toInt_intMin_of_pos (by decide : 0 < 64)] using
    masks_cannot_overflow b (BitVec.intMin 64)

/-- A genuine overflow remains covered by the unrestricted retry law. -/
theorem min_neg_one_overflows :
    checkedTimes (BitVec.intMin 64) (-1) = none ∧
    nativeTimes (BitVec.intMin 64) (-1) = -(2 ^ 63) := by decide

/-- The mask conjunction recipe uses only its less-than guard. -/
def belowOne (b : Bool) : Bool := decide (maskInt b < 1)

def andFromLess (x y : Bool) : Bool := decide (maskInt (belowOne x) < maskInt y)

theorem andFromLess_eq_and (x y : Bool) : andFromLess x y = (x && y) := by
  cases x <;> cases y <;> decide

/-- Already broadcast pairs for exactly the supported input dtype pairs. -/
inductive Batch where
  | integers (pairs : List (Bits × Bits))
  | maskIntegers (pairs : List (Bool × Bits))
  | integerMasks (pairs : List (Bits × Bool))
  | masks (pairs : List (Bool × Bool))
  | floats (pairs : List (Bits × Bits))

inductive Result where
  | integers (values : List Int)
  | masks (values : List Bool)
  | floats (values : List Bits)

/-- Checked mixed pairs cannot fail, so their caller needs no wrapping retry. -/
theorem checkedPass_of_fits (pairs : List (Bits × Bits))
    (fits : ∀ p ∈ pairs, signedRange (p.1.toInt * p.2.toInt)) :
    checkedPass pairs = some (nativeProduct pairs) := by
  rcases checkedPass_exact pairs with failed | success
  · obtain ⟨p, mem, overflow⟩ := (checkedPass_none_iff pairs).mp failed
    exact (overflow (fits p mem)).elim
  · exact success

def typedReference (floatTimes : Bits → Bits → Bits) : Batch → Option Result
  | .integers pairs => some (.integers (referenceProduct pairs))
  | .maskIntegers pairs =>
      (checkedPass (pairs.map (fun p => (maskWord p.1, p.2)))).map Result.integers
  | .integerMasks pairs =>
      (checkedPass (pairs.map (fun p => (p.1, maskWord p.2)))).map Result.integers
  | .masks pairs => some (.masks (pairs.map (fun p => andFromLess p.1 p.2)))
  | .floats pairs => some (.floats (pairs.map (fun p => floatTimes p.1 p.2)))

/-- Native numeric times is always modular; mask/mask retains Boolean dtype. -/
def typedNative (floatTimes : Bits → Bits → Bits) : Batch → Result
  | .integers pairs => .integers (pairs.map (fun p => nativeTimes p.1 p.2))
  | .maskIntegers pairs =>
      .integers (pairs.map (fun p => nativeTimes (maskWord p.1) p.2))
  | .integerMasks pairs =>
      .integers (pairs.map (fun p => nativeTimes p.1 (maskWord p.2)))
  | .masks pairs => .masks (pairs.map (fun p => p.1 && p.2))
  | .floats pairs => .floats (pairs.map (fun p => floatTimes p.1 p.2))

/-- Typed reference/native equality for arbitrary broadcast pair sequences. -/
theorem typed_reference_eq_native (floatTimes : Bits → Bits → Bits) (batch : Batch) :
    typedReference floatTimes batch = some (typedNative floatTimes batch) := by
  cases batch with
  | integers pairs => simp only [typedReference, typedNative, referenceProduct_eq_native, nativeProduct]
  | maskIntegers pairs =>
    simp only [typedReference, typedNative]
    rw [checkedPass_of_fits]
    · simp only [Option.map_some, nativeProduct, List.map_map, Function.comp_def]
    · intro pair mem
      obtain ⟨p, _, rfl⟩ := List.mem_map.mp mem
      exact mask_left_in_range p.1 p.2
  | integerMasks pairs =>
    simp only [typedReference, typedNative]
    rw [checkedPass_of_fits]
    · simp only [Option.map_some, nativeProduct, List.map_map, Function.comp_def]
    · intro pair mem
      obtain ⟨p, _, rfl⟩ := List.mem_map.mp mem
      exact mask_right_in_range p.2 p.1
  | masks pairs => simp only [typedReference, typedNative, andFromLess_eq_and]
  | floats pairs => rfl

end WrapProduct

#print axioms WrapProduct.checkedTimes_success_exact
#print axioms WrapProduct.checkedTimes_none_iff
#print axioms WrapProduct.checkedTimes_eq_checkedMultiply
#print axioms WrapProduct.nativeTimes_exact
#print axioms WrapProduct.checkedTimes_agrees_iff
#print axioms WrapProduct.checkedPass_none_iff
#print axioms WrapProduct.checkedPass_exact
#print axioms WrapProduct.referenceProduct_eq_native
#print axioms WrapProduct.overflow_restarts_entire_stream
#print axioms WrapProduct.maskWord_toInt
#print axioms WrapProduct.mask_left_in_range
#print axioms WrapProduct.mask_right_in_range
#print axioms WrapProduct.masks_cannot_overflow
#print axioms WrapProduct.masks_include_min
#print axioms WrapProduct.min_neg_one_overflows
#print axioms WrapProduct.andFromLess_eq_and
#print axioms WrapProduct.checkedPass_of_fits
#print axioms WrapProduct.typed_reference_eq_native
