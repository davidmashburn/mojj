import CheckedAddition

/-!
Arithmetic and ordinary-list model of `constructive/arrays.sk`'s signed,
unpadded binary text. The source's `fold` is a right fold; its input words
and output ASCII bytes store their bits least-significant first.

`wrapSubtract` below follows the source's Boolean ripple equations. Its
length-64 decoder theorem connects it to CheckedAddition's circuit, including
the unchecked negation of Int64's minimum. Trimming, reversal, zero
normalization, and the exact ASCII bytes are modeled literally.

The result concerns this pure model. Scott encodings, SK evaluation and
translation, dtype/shape gates (`textOf`), noun traversal (`binaryRepr`), and
the Mojo implementation are outside the proof. Source/model correspondence
is manually inspected. Only Lean's bundled libraries are used.
-/

namespace BinaryText

abbrev Word := BitVec 64

def value : List Bool → Nat
  | [] => 0
  | bit :: bits => bit.toNat + 2 * value bits

def decode (bits : List Bool) : Word := (BitVec.ofBoolListLE bits).setWidth 64

def sign (bits : List Bool) : Bool := bits.getLastD false

def zeros : List Bool := List.replicate 64 false

def lowBits (word : Word) : List Bool := List.ofFn (fun i : Fin 64 => word.getLsbD i)

theorem lowBits_length (word : Word) : (lowBits word).length = 64 := by
  simp [lowBits]

theorem decode_lowBits (word : Word) : decode (lowBits word) = word := by
  apply BitVec.eq_of_getLsbD_eq_iff.mpr
  intro i hi
  simp only [decode, BitVec.getLsbD_setWidth, BitVec.getLsbD_ofBoolListLE]
  simp only [lowBits, List.getD_eq_getElem?_getD, List.getElem?_ofFn,
    hi, decide_true, Bool.true_and, ↓reduceDIte, Option.getD_some]

theorem ofBoolListLE_value (bits : List Bool) :
    (BitVec.ofBoolListLE bits).toNat = value bits := by
  induction bits with
  | nil => rfl
  | cons bit bits ih =>
    simp [BitVec.ofBoolListLE, BitVec.toNat_concat, value, ih, Nat.mul_comm,
      Nat.add_comm]

theorem value_lt (bits : List Bool) : value bits < 2 ^ bits.length := by
  simpa only [ofBoolListLE_value] using (BitVec.ofBoolListLE bits).isLt

theorem decode_value (bits : List Bool) (length_eq : bits.length = 64) :
    (decode bits).toNat = value bits := by
  simp only [decode, BitVec.toNat_setWidth, ofBoolListLE_value]
  exact Nat.mod_eq_of_lt (by simpa only [length_eq] using value_lt bits)

theorem sign_correct (bits : List Bool) (length_eq : bits.length = 64) :
    sign bits = (decode bits).msb := by
  simp only [sign, List.getLastD_eq_getLast?, List.getLast?_eq_getElem?, length_eq,
    BitVec.msb_eq_getLsbD_last, decode, BitVec.getLsbD_setWidth,
    BitVec.getLsbD_ofBoolListLE, List.getD_eq_getElem?_getD]
  rfl

theorem zeros_value : value zeros = 0 := by decide

theorem zeros_decode : decode zeros = (0 : Word) := by
  apply BitVec.eq_of_toNat_eq
  rw [decode_value zeros (by simp [zeros]), zeros_value]
  rfl

-- The final carry is retained only to state the induction invariant. The
-- source's ripple and wrapSubtract discard it.
def rippleCarry : List Bool → List Bool → Bool → Bool × List Bool
  | [], _, carry => (carry, [])
  | _ :: _, [], carry => (carry, [])
  | a :: xs, b :: ys, carry =>
    let more := rippleCarry xs ys (CheckedAddition.carryBit a b carry)
    (more.fst, CheckedAddition.sumBit a b carry :: more.snd)

def ripple (xs ys : List Bool) (carry : Bool) : List Bool :=
  (rippleCarry xs ys carry).snd

theorem ripple_length (xs ys : List Bool) (carry : Bool)
    (same_length : xs.length = ys.length) :
    (ripple xs ys carry).length = xs.length := by
  induction xs generalizing ys carry with
  | nil => simp [ripple, rippleCarry]
  | cons a xs ih =>
    cases ys with
    | nil => simp at same_length
    | cons b ys =>
      simp only [List.length_cons, Nat.add_right_cancel_iff] at same_length
      simpa [ripple, rippleCarry] using
        congrArg Nat.succ (ih ys (CheckedAddition.carryBit a b carry) same_length)

theorem ripple_value_carry (xs ys : List Bool) (carry : Bool)
    (same_length : xs.length = ys.length) :
    value (ripple xs ys carry) +
        2 ^ xs.length * (rippleCarry xs ys carry).fst.toNat =
      value xs + value ys + carry.toNat := by
  induction xs generalizing ys carry with
  | nil =>
    have : ys = [] := List.eq_nil_of_length_eq_zero (by simpa using same_length.symm)
    subst ys
    simp [ripple, rippleCarry, value]
  | cons a xs ih =>
    cases ys with
    | nil => simp at same_length
    | cons b ys =>
      have same : xs.length = ys.length := by simpa using same_length
      have tail := ih ys (CheckedAddition.carryBit a b carry) same
      have twice := congrArg (fun n => 2 * n) tail
      have head := CheckedAddition.full_adder a b carry
      simp only [ripple, rippleCarry, value, List.length_cons, Nat.pow_succ',
        Nat.mul_add, Nat.mul_assoc] at twice ⊢
      omega

theorem ripple_mod (xs ys : List Bool) (carry : Bool)
    (same_length : xs.length = ys.length) :
    value (ripple xs ys carry) =
      (value xs + value ys + carry.toNat) % 2 ^ xs.length := by
  have exact_sum := ripple_value_carry xs ys carry same_length
  have bound := value_lt (ripple xs ys carry)
  rw [ripple_length xs ys carry same_length] at bound
  rw [← exact_sum, Nat.add_mul_mod_self_left, Nat.mod_eq_of_lt bound]

theorem ripple_correct (xs ys : List Bool) (carry : Bool)
    (hx : xs.length = 64) (hy : ys.length = 64) :
    decode (ripple xs ys carry) =
      (CheckedAddition.rippleWithCarry (decode xs) (decode ys) carry).snd := by
  apply BitVec.eq_of_toNat_eq
  rw [decode_value _ (by rw [ripple_length xs ys carry (hx.trans hy.symm), hx]),
    ripple_mod xs ys carry (hx.trans hy.symm), hx,
    CheckedAddition.rippleWithCarry_spec]
  cases carry <;>
    simp [BitVec.toNat_add, decode_value xs hx, decode_value ys hy]

theorem complement_value (bits : List Bool) :
    value (bits.map Bool.not) + value bits + 1 = 2 ^ bits.length := by
  induction bits with
  | nil => rfl
  | cons bit bits ih => cases bit <;> simp [value, Nat.pow_succ] <;> omega

theorem complement_correct (bits : List Bool) (length_eq : bits.length = 64) :
    decode (bits.map Bool.not) = ~~~decode bits := by
  apply BitVec.eq_of_toNat_eq
  rw [decode_value _ (by simpa using length_eq), BitVec.toNat_not,
    decode_value bits length_eq]
  have complement := complement_value bits
  rw [length_eq] at complement
  omega

def wrapSubtract (xs ys : List Bool) : List Bool := ripple xs (ys.map Bool.not) true

theorem wrapSubtract_length (xs ys : List Bool) (hx : xs.length = 64)
    (hy : ys.length = 64) : (wrapSubtract xs ys).length = 64 := by
  rw [wrapSubtract, ripple_length xs (ys.map Bool.not) true (by simp [hx, hy]), hx]

theorem wrapSubtract_correct (xs ys : List Bool) (hx : xs.length = 64)
    (hy : ys.length = 64) :
    decode (wrapSubtract xs ys) = CheckedAddition.difference (decode xs) (decode ys) := by
  rw [wrapSubtract, ripple_correct xs (ys.map Bool.not) true hx (by simpa using hy),
    complement_correct ys hy]
  rfl

def unsignedMagnitude (bits : List Bool) : List Bool :=
  if sign bits then wrapSubtract zeros bits else bits

theorem magnitude_length (bits : List Bool) (length_eq : bits.length = 64) :
    (unsignedMagnitude bits).length = 64 := by
  unfold unsignedMagnitude
  split
  · exact wrapSubtract_length zeros bits (by simp [zeros]) length_eq
  · exact length_eq

-- Unsigned interpretation is essential: no signed-negation precondition
-- excludes minBound, whose magnitude 2^63 is still a valid unsigned word.
theorem magnitude_value (bits : List Bool) (length_eq : bits.length = 64) :
    value (unsignedMagnitude bits) = (decode bits).toInt.natAbs := by
  rw [← decode_value _ (magnitude_length bits length_eq)]
  unfold unsignedMagnitude
  rw [sign_correct bits length_eq]
  cases hs : (decode bits).msb
  · simp only [Bool.false_eq_true, ↓reduceIte]
    rw [BitVec.toInt_eq_toNat_of_msb hs]
    rfl
  · simp only [↓reduceIte]
    rw [wrapSubtract_correct zeros bits (by simp [zeros]) length_eq,
      CheckedAddition.difference_eq_sub, zeros_decode]
    change ((0#64) - decode bits).toNat = _
    rw [BitVec.zero_sub, BitVec.toInt_eq_neg_toNat_neg_of_msb_true hs]
    simp only [Int.natAbs_neg, Int.natAbs_natCast]

def significant (bit : Bool) (more : List Bool) : List Bool :=
  if bit || !more.isEmpty then bit :: more else []

def trim (bits : List Bool) : List Bool := bits.foldr significant []

def digits (bits : List Bool) : List Bool := (trim bits).reverse

def atLeastOne (bits : List Bool) : List Bool := if bits.isEmpty then [false] else bits

def magnitudeDigits (bits : List Bool) : List Bool :=
  atLeastOne (digits (unsignedMagnitude bits))

theorem trim_value (bits : List Bool) : value (trim bits) = value bits := by
  induction bits with
  | nil => rfl
  | cons bit bits ih =>
    simp only [trim, List.foldr_cons] at ih ⊢
    cases bit <;> cases h : bits.foldr significant [] <;>
      simp [significant, value, h] at ih ⊢ <;> omega

theorem trim_last (bits : List Bool) :
    trim bits = [] ∨ (trim bits).getLast? = some true := by
  induction bits with
  | nil => exact Or.inl rfl
  | cons bit bits ih =>
    change significant bit (trim bits) = [] ∨
      (significant bit (trim bits)).getLast? = some true
    cases h : trim bits with
    | nil => cases bit <;> simp [significant]
    | cons b bs =>
      have last : (b :: bs).getLast? = some true := by simpa [h] using ih
      simp [significant, last]

-- Big-endian digits are nonempty, and their only permitted leading zero
-- is the single digit representing zero.
def CanonicalDigits (n : Nat) (bits : List Bool) : Prop :=
  value bits.reverse = n ∧ (bits = [false] ∨ bits.head? = some true)

theorem last_true_value_pos (bits : List Bool) (last : bits.getLast? = some true) :
    0 < value bits := by
  induction bits with
  | nil => simp at last
  | cons bit bits ih =>
    cases bits with
    | nil => cases bit <;> simp_all [value]
    | cons b bs =>
      have tail := ih (by simpa using last)
      simp only [value] at tail ⊢
      omega

-- Low-first representations ending in true have no redundant high zeros.
-- The empty list is their internal representation of zero, before atLeastOne.
def Trimmed (bits : List Bool) : Prop := bits = [] ∨ bits.getLast? = some true

theorem trimmed_tail (bit : Bool) (bits : List Bool) (h : Trimmed (bit :: bits)) :
    Trimmed bits := by
  cases bits with
  | nil => exact Or.inl rfl
  | cons b bs =>
    right
    rcases h with h | h
    · contradiction
    · simpa using h

theorem trimmed_zero (bits : List Bool) (h : Trimmed bits) (zero : value bits = 0) :
    bits = [] := by
  rcases h with h | h
  · exact h
  · have positive := last_true_value_pos bits h
    omega

theorem trimmed_value_injective (xs ys : List Bool) (hx : Trimmed xs) (hy : Trimmed ys)
    (equal_value : value xs = value ys) : xs = ys := by
  induction xs generalizing ys with
  | nil =>
    exact (trimmed_zero ys hy (by simpa only [value] using equal_value.symm)).symm
  | cons a xs ih =>
    cases ys with
    | nil =>
      exact trimmed_zero (a :: xs) hx (by simpa only [value] using equal_value)
    | cons b ys =>
      have heads : a = b := by
        cases a <;> cases b <;>
          simp only [value, Bool.toNat_false, Bool.toNat_true] at equal_value ⊢ <;> omega
      subst b
      have tails : value xs = value ys := by
        simp only [value] at equal_value
        omega
      exact congrArg (a :: ·)
        (ih ys (trimmed_tail a xs hx) (trimmed_tail a ys hy) tails)

theorem CanonicalDigits.nonempty {n : Nat} {bits : List Bool}
    (canonical : CanonicalDigits n bits) : bits ≠ [] := by
  rcases canonical.2 with rfl | head
  · simp
  · rintro rfl
    simp at head

theorem CanonicalDigits.unique {n : Nat} {xs ys : List Bool}
    (hx : CanonicalDigits n xs) (hy : CanonicalDigits n ys) : xs = ys := by
  obtain ⟨vx, hx⟩ := hx
  obtain ⟨vy, hy⟩ := hy
  rcases hx with rfl | hx
  · rcases hy with rfl | hy
    · rfl
    · have positive := last_true_value_pos ys.reverse (by simpa using hy)
      simp only [List.reverse_cons, List.reverse_nil, List.nil_append, value,
        Bool.toNat_false, Nat.mul_zero, Nat.zero_add] at vx
      omega
  · rcases hy with rfl | hy
    · have positive := last_true_value_pos xs.reverse (by simpa using hx)
      simp only [List.reverse_cons, List.reverse_nil, List.nil_append, value,
        Bool.toNat_false, Nat.mul_zero, Nat.zero_add] at vy
      omega
    · have reverse_eq := trimmed_value_injective xs.reverse ys.reverse
        (Or.inr (by simpa using hx)) (Or.inr (by simpa using hy)) (vx.trans vy.symm)
      simpa using congrArg List.reverse reverse_eq

theorem CanonicalDigits.zero_iff {n : Nat} {bits : List Bool}
    (canonical : CanonicalDigits n bits) : bits = [false] ↔ n = 0 := by
  constructor
  · intro h
    simpa [h, value] using canonical.1.symm
  · intro h
    subst n
    exact canonical.unique (by constructor <;> decide : CanonicalDigits 0 [false])

theorem normalized_digits (bits : List Bool) :
    CanonicalDigits (value bits) (atLeastOne (digits bits)) := by
  have last := trim_last bits
  cases h : trim bits with
  | nil =>
    have hv : value bits = 0 := by simpa [h, value] using (trim_value bits).symm
    simp [CanonicalDigits, atLeastOne, digits, h, hv, value]
  | cons b bs =>
    constructor
    · simpa [atLeastOne, digits, h] using trim_value bits
    · right
      have ht : (b :: bs).getLast? = some true := by simpa [h] using last
      simpa only [atLeastOne, digits, h, List.isEmpty_reverse,
        List.isEmpty_cons, Bool.false_eq_true, ↓reduceIte, List.head?_reverse] using ht

theorem magnitudeDigits_canonical (bits : List Bool) (length_eq : bits.length = 64) :
    CanonicalDigits (decode bits).toInt.natAbs (magnitudeDigits bits) := by
  rw [← magnitude_value bits length_eq]
  exact normalized_digits (unsignedMagnitude bits)

def asciiByte (b0 b1 b2 b3 b4 b5 : Bool) : List Bool :=
  [b0, b1, b2, b3, b4, b5, false, false]

def asciiDigit (bit : Bool) : List Bool := asciiByte bit false false false true true

def asciiMinus : List Bool := asciiByte true false true true false true

def signedText (bits : List Bool) : List (List Bool) :=
  let body := (magnitudeDigits bits).map asciiDigit
  if sign bits then asciiMinus :: body else body

theorem asciiDigit_value (bit : Bool) : value (asciiDigit bit) = 48 + bit.toNat := by
  cases bit <;> rfl

theorem asciiMinus_value : value asciiMinus = 45 := rfl

theorem ascii_bytes :
    (∀ bit, (asciiDigit bit).length = 8) ∧ asciiMinus.length = 8 := by
  exact ⟨fun _ => rfl, rfl⟩

-- The byte specification is numerical ASCII, independent of the source's
-- list-of-little-endian-bits byte construction.
def CanonicalText (n : Int) (bytes : List Nat) : Prop :=
  ∃ bits, CanonicalDigits n.natAbs bits ∧
    bytes = (if n < 0 then [45] else []) ++ bits.map (fun bit => 48 + bit.toNat)

theorem CanonicalText.unique {n : Int} {xs ys : List Nat}
    (hx : CanonicalText n xs) (hy : CanonicalText n ys) : xs = ys := by
  obtain ⟨dx, hx, rfl⟩ := hx
  obtain ⟨dy, hy, rfl⟩ := hy
  rw [hx.unique hy]

theorem signedText_canonical (bits : List Bool) (length_eq : bits.length = 64) :
    CanonicalText (decode bits).toInt ((signedText bits).map value) := by
  refine ⟨magnitudeDigits bits, magnitudeDigits_canonical bits length_eq, ?_⟩
  have hs := sign_correct bits length_eq
  cases h : sign bits
  · have nonneg := BitVec.toInt_nonneg_of_msb_false (hs.symm.trans h)
    simp [signedText, h, List.map_map, asciiDigit_value, Int.not_lt.mpr nonneg]
  · have negative := BitVec.toInt_neg_of_msb_true (hs.symm.trans h)
    simp [signedText, h, List.map_map, asciiDigit_value, asciiMinus_value, negative]

theorem signedText_byte_lengths (bits : List Bool) :
    ∀ byte ∈ signedText bits, byte.length = 8 := by
  have body : ∀ byte ∈ (magnitudeDigits bits).map asciiDigit, byte.length = 8 := by
    intro byte member
    obtain ⟨bit, _, rfl⟩ := List.mem_map.mp member
    rfl
  unfold signedText
  split
  · intro byte member
    rcases List.mem_cons.mp member with rfl | member
    · rfl
    · exact body byte member
  · exact body

def int64Text (n : Int64) : List (List Bool) := signedText (lowBits n.toBitVec)

-- All Int64 values have a length-64 input representation, so the main
-- theorem's size precondition does not remove any signed input.
theorem int64Text_canonical (n : Int64) :
    CanonicalText n.toInt ((int64Text n).map value) := by
  simpa only [int64Text, decode_lowBits, Int64.toInt_toBitVec] using
    signedText_canonical (lowBits n.toBitVec) (lowBits_length n.toBitVec)

theorem minBound_magnitude :
    value (unsignedMagnitude (lowBits Int64.minValue.toBitVec)) = 2 ^ 63 := by
  rw [magnitude_value _ (lowBits_length _), decode_lowBits]
  decide

theorem minBound_text :
    (int64Text Int64.minValue).map value = 45 :: 49 :: List.replicate 63 48 := by
  apply (int64Text_canonical Int64.minValue).unique
  refine ⟨true :: List.replicate 63 false, ?_, ?_⟩
  · constructor <;> decide
  · decide

theorem zero_text : (int64Text 0).map value = [48] := by
  apply (int64Text_canonical 0).unique
  exact ⟨[false], by constructor <;> decide, by decide⟩

end BinaryText

#print axioms BinaryText.ripple_correct
#print axioms BinaryText.wrapSubtract_correct
#print axioms BinaryText.magnitude_value
#print axioms BinaryText.normalized_digits
#print axioms BinaryText.CanonicalDigits.unique
#print axioms BinaryText.CanonicalText.unique
#print axioms BinaryText.signedText_canonical
#print axioms BinaryText.signedText_byte_lengths
#print axioms BinaryText.int64Text_canonical
#print axioms BinaryText.minBound_magnitude
#print axioms BinaryText.minBound_text
#print axioms BinaryText.zero_text
