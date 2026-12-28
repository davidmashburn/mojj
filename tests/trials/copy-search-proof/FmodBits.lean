import FmodPack
import CheckedAddition

/-!
Fixed-width circuit model of the finite remainder path in `constructive/arrays.sk`.
Bit indices run least significant first. `wrapSubtract` reuses the same Boolean
ripple equations as `CheckedAddition`; `shiftIn` inserts a low bit and discards
the high bit. The 55-bit sign test is proved correct under the bounds established
by `Fmod`, rather than assumed to detect unsigned underflow at arbitrary inputs.

Equal widths are enforced by `BitVec`. The source-to-model connection is a manual
translation of the named operations, not a proof of Scott-list/SK evaluation,
source compilation, input validation, or the native Float64 bitcast/runtime.
The recorded intermediate states are projected away. Initial atom-field
extraction, the magnitude-comparison dispatch, and `highFirst` wiring are not
formalized here; recurrence theorems state their numeric preconditions explicitly.
-/
namespace FmodBits

abbrev Work := BitVec 55
abbrev Exponent := BitVec 11

/-- `ripple x (map not y) true`, dropping the outgoing carry. -/
def wrapSubtract (x y : BitVec width) : BitVec width :=
  (CheckedAddition.rippleWithCarry x (~~~y) true).snd

theorem wrapSubtract_eq_sub (x y : BitVec width) : wrapSubtract x y = x - y :=
  CheckedAddition.difference_eq_sub x y

/-- A carry bit keeps propagating through ones; later source bits are unchanged
after the first zero. This is `inc` expressed as a low-to-high finite circuit. -/
def incCell (bit carry : Bool) : Bool × Bool := (bit && carry, bit ^^ carry)

theorem incCell_eq_adder (bit carry : Bool) :
    incCell bit carry =
      (CheckedAddition.carryBit bit false carry,
       CheckedAddition.sumBit bit false carry) := by
  cases bit <;> cases carry <;> rfl

def inc (bits : BitVec width) : BitVec width :=
  (BitVec.iunfoldr (fun (i : Fin width) carry =>
    incCell (bits.getLsbD i) carry) true).snd

theorem inc_eq_add (bits : BitVec width) : inc bits = bits + 1#width := by
  have circuit : inc bits =
      (CheckedAddition.rippleWithCarry bits 0#width true).snd := by
    simp only [inc, CheckedAddition.rippleWithCarry, BitVec.getLsbD_zero,
      incCell_eq_adder]
  rw [circuit, CheckedAddition.rippleWithCarry_spec]
  simp
  apply BitVec.eq_of_toNat_eq
  simp [BitVec.toNat_setWidth]

/-- Literal `map not (inc (map not bits))`. -/
def dec (bits : BitVec width) : BitVec width := ~~~(inc (~~~bits))

theorem dec_eq_sub (bits : BitVec width) : dec bits = bits - 1#width := by
  rw [dec, inc_eq_add, ← BitVec.neg_eq_not_add, BitVec.not_neg]

/-- `take 55 (cons bit bits)` for a 55-bit low-first input. `++` places its
right operand in the low positions, and `setWidth` retains low positions. -/
def shiftIn (bit : Bool) (bits : Work) : Work :=
  (bits ++ BitVec.ofBool bit).setWidth 55

def shiftUp (bits : Work) : Work := shiftIn false bits

theorem shiftIn_mod (bit : Bool) (bits : Work) :
    (shiftIn bit bits).toNat = (2 * bits.toNat + bit.toNat) % 2 ^ 55 := by
  simp only [shiftIn, BitVec.toNat_setWidth, BitVec.toNat_append_eq_mul_add,
    BitVec.toNat_ofBool, Nat.pow_one, Nat.mul_comm bits.toNat 2]

theorem shiftIn_exact (bit : Bool) {bits : Work} (bound : bits.toNat < 2 ^ 54) :
    (shiftIn bit bits).toNat = 2 * bits.toNat + bit.toNat := by
  rw [shiftIn_mod, Nat.mod_eq_of_lt]
  have := bit.toNat_le
  omega

theorem shiftUp_exact {bits : Work} (bound : bits.toNat < 2 ^ 54) :
    (shiftUp bits).toNat = 2 * bits.toNat := by
  simpa only [shiftUp, Bool.toNat_false, Nat.add_zero] using shiftIn_exact false bound

/-- The exact difference is within the signed range; the 55th bit really is
its sign. This is deliberately restricted to unsigned inputs below 2^54. -/
theorem wrapSubtract_signed55 {x y : Work}
    (left : x.toNat < 2 ^ 54) (right : y.toNat < 2 ^ 54) :
    (wrapSubtract x y).toInt = (x.toNat : Int) - (y.toNat : Int) := by
  have hx : x.toInt = (x.toNat : Int) := BitVec.toInt_eq_toNat_of_lt (by omega)
  have hy : y.toInt = (y.toNat : Int) := BitVec.toInt_eq_toNat_of_lt (by omega)
  have safe : ¬ x.ssubOverflow y := by
    simp only [BitVec.ssubOverflow, hx, hy]
    have := Fmod.difference_fits_signed55 left right
    simp only [Bool.or_eq_true, decide_eq_true_eq, not_or, Int.not_lt, Int.not_le]
    omega
  rw [wrapSubtract_eq_sub, BitVec.toInt_sub_of_not_ssubOverflow safe, hx, hy]

theorem wrapSubtract_sign55 {x y : Work}
    (left : x.toNat < 2 ^ 54) (right : y.toNat < 2 ^ 54) :
    (wrapSubtract x y).msb = true ↔ x.toNat < y.toNat := by
  rw [BitVec.msb_eq_toInt, wrapSubtract_signed55 left right]
  simp only [decide_eq_true_eq]
  omega

/-- The source chooses the original input on a negative trial subtraction. -/
def restore (original difference : Work) : Work :=
  if difference.msb then original else difference

def reduceOnce (x y : Work) : Work := restore x (wrapSubtract x y)

theorem reduceOnce_exact {x y : Work}
    (left : x.toNat < 2 ^ 54) (right : y.toNat < 2 ^ 54) :
    (reduceOnce x y).toNat = Fmod.reduce x.toNat y.toNat := by
  unfold reduceOnce restore Fmod.reduce
  by_cases underflow : x.toNat < y.toNat
  · rw [ite_eq_left ((wrapSubtract_sign55 left right).mpr underflow), ite_eq_right (by omega)]
  · have sign : (wrapSubtract x y).msb = false := by
      simpa only [Bool.not_eq_true] using
        mt (wrapSubtract_sign55 left right).mp underflow
    rw [ite_eq_right (by simp [sign]), ite_eq_left (by omega),
      wrapSubtract_eq_sub]
    exact BitVec.toNat_sub_of_le (by simpa only [BitVec.le_def] using Nat.le_of_not_lt underflow)

/-- The exponent gap is unsigned. It need not fit the signed 11-bit interval. -/
theorem exponent_difference {ex ey : Exponent} (ordered : ey.toNat ≤ ex.toNat) :
    (wrapSubtract ex ey).toNat = ex.toNat - ey.toNat := by
  rw [wrapSubtract_eq_sub]
  exact BitVec.toNat_sub_of_le (by simpa only [BitVec.le_def] using ordered)

theorem decrement_exponent {gap : Exponent} (positive : 0 < gap.toNat) :
    (dec gap).toNat = gap.toNat - 1 := by
  rw [dec_eq_sub]
  apply BitVec.toNat_sub_of_le
  simp only [BitVec.le_def, BitVec.toNat_ofNat]
  omega

/-- On the branch entered after the magnitude comparison, normal divisors
use `comparison_gap`; subnormal divisors have effective exponent one. Thus
the initial unsigned 11-bit gap is exact and never exceeds 2045. -/
theorem finite_exponent_difference {x y : Work} {ex ey : Exponent}
    (dividend : x.toNat < 2 ^ 53) (divisor : y.toNat < 2 ^ 53)
    (effectiveX : 1 ≤ ex.toNat) (finiteX : ex.toNat ≤ 2046)
    (effectiveY : 1 ≤ ey.toNat)
    (subnormalY : y.toNat < 2 ^ 52 → ey.toNat = 1)
    (comparison : y.toNat * 2 ^ ey.toNat ≤ x.toNat * 2 ^ ex.toNat) :
    (wrapSubtract ex ey).toNat = ex.toNat - ey.toNat ∧
      (wrapSubtract ex ey).toNat ≤ 2045 := by
  have ordered : ey.toNat ≤ ex.toNat := by
    by_cases subnormal : y.toNat < 2 ^ 52
    · rw [subnormalY subnormal]
      exact effectiveX
    · exact Fmod.comparison_gap dividend ⟨by omega, divisor⟩ comparison
  rw [exponent_difference ordered]
  exact ⟨rfl, by omega⟩

/-- As in the source, decrementing zero wraps; recursive callers must test
nonzero first. This example prevents an accidental saturating interpretation. -/
example : (dec (0#11 : Exponent)).toNat = 2047 := by rw [dec_eq_sub]; decide

/-- The finite-vector form of `fold or false`: at least one bit is set. -/
def anyBit (bits : BitVec width) : Bool := bits != 0#width

theorem anyBit_iff (bits : BitVec width) :
    anyBit bits = true ↔ bits.toNat ≠ 0 := by
  simp [anyBit, ← BitVec.toNat_inj]

/-- The branch test agrees with the source's actual Boolean fold on any
finite low-first bit list, including the empty list. -/
theorem anyBit_ofBoolListLE (bits : List Bool) :
    anyBit (BitVec.ofBoolListLE bits) = bits.foldr (fun a b => a || b) false := by
  induction bits with
  | nil => rfl
  | cons bit rest ih =>
      apply Bool.eq_iff_iff.mpr
      rw [anyBit_iff]
      simp only [BitVec.ofBoolListLE, BitVec.toNat_concat, List.foldr_cons,
        Bool.or_eq_true, ← ih, anyBit_iff]
      cases bit <;> simp <;> omega

/-- `reduceBody`/`reduceNext`, projected to its eventual working remainder.
The 11-bit counter itself drives termination, without a truncating fuel. -/
def reduceGap (y bits : Work) (gap : Exponent) : Work :=
  let remainder := reduceOnce bits y
  if _active : anyBit remainder && anyBit gap then
    reduceGap y (shiftUp remainder) (dec gap)
  else remainder
termination_by gap.toNat
decreasing_by
  have positive : 0 < gap.toNat := by
    simp only [Bool.and_eq_true, anyBit_iff] at _active
    omega
  rw [decrement_exponent positive]
  omega

/-- All modeled bit-level reduction steps agree with the unbounded recurrence.
The induction includes the branch that stops before exhausting the gap at zero. -/
theorem reduceGap_eq_loop {y bits : Work} (positive : 0 < y.toNat)
    (divisor : y.toNat < 2 ^ 53) (bound : bits.toNat < 2 * y.toNat)
    (gap : Exponent) :
    (reduceGap y bits gap).toNat = Fmod.loop y.toNat bits.toNat gap.toNat := by
  generalize counter : gap.toNat = remaining
  induction remaining using Nat.strongRecOn generalizing bits gap with
  | ind remaining ih =>
      have left : bits.toNat < 2 ^ 54 :=
        (Fmod.working_width positive divisor bound).1
      have right : y.toNat < 2 ^ 54 := by omega
      have reduced := reduceOnce_exact left right
      have small := Fmod.reduce_lt positive bound
      have shiftBound : (reduceOnce bits y).toNat < 2 ^ 54 := by omega
      rw [reduceGap]
      split
      · rename_i active
        have conjunction : anyBit (reduceOnce bits y) = true ∧ anyBit gap = true := by
          simpa only [Bool.and_eq_true] using active
        obtain ⟨nonzero, gapNonzero⟩ := conjunction
        have remainingPositive : 0 < gap.toNat := by
          have := (anyBit_iff gap).mp gapNonzero
          omega
        have decrement := decrement_exponent remainingPositive
        have decrease : (dec gap).toNat < remaining := by omega
        have nextBound : (shiftUp (reduceOnce bits y)).toNat < 2 * y.toNat := by
          rw [shiftUp_exact shiftBound, reduced]
          omega
        rw [ih _ decrease nextBound (dec gap) rfl, shiftUp_exact shiftBound, reduced]
        have remainingStep : gap.toNat = (dec gap).toNat + 1 := by omega
        rw [← counter, remainingStep, Fmod.loop]
        have nonzeroRemainder : Fmod.reduce bits.toNat y.toNat ≠ 0 := by
          rw [← reduced]
          exact (anyBit_iff _).mp nonzero
        rw [ite_eq_right nonzeroRemainder]
      · rename_i stopped
        by_cases gapZero : gap.toNat = 0
        · rw [reduced, ← counter, gapZero, Fmod.loop]
        · have zero : (reduceOnce bits y).toNat = 0 := by
            have noGap : anyBit gap = true := (anyBit_iff gap).mpr gapZero
            simp only [noGap, Bool.and_true] at stopped
            have := mt (anyBit_iff (reduceOnce bits y)).mpr stopped
            omega
          have mathematicalZero : Fmod.reduce bits.toNat y.toNat = 0 := by omega
          have remainingStep : gap.toNat = gap.toNat - 1 + 1 := by omega
          rw [zero, ← counter, remainingStep, Fmod.loop, ite_eq_left mathematicalZero]

theorem reduceGap_eq_mod {y bits : Work} (positive : 0 < y.toNat)
    (divisor : y.toNat < 2 ^ 53) (bound : bits.toNat < 2 * y.toNat)
    (gap : Exponent) :
    (reduceGap y bits gap).toNat = (bits.toNat * 2 ^ gap.toNat) % y.toNat := by
  rw [reduceGap_eq_loop positive divisor bound, Fmod.loop_eq_mod positive bound]

/-- The high-first subnormal prefix consumes actual `shiftIn` and restored
55-bit trial subtractions before handing off to the exponent loop. -/
def reducePrefix (y accumulator : Work) : List Bool → Work
  | [] => accumulator
  | bit :: rest => reducePrefix y (reduceOnce (shiftIn bit accumulator) y) rest

theorem reducePrefix_eq_bitPrefix {y accumulator : Work}
    (positive : 0 < y.toNat) (divisor : y.toNat < 2 ^ 53)
    (bound : accumulator.toNat < y.toNat) (incoming : List Bool) :
    (reducePrefix y accumulator incoming).toNat =
      Fmod.bitPrefix y.toNat accumulator.toNat incoming := by
  induction incoming generalizing accumulator with
  | nil => rfl
  | cons bit rest ih =>
      have shiftBound : accumulator.toNat < 2 ^ 54 := by omega
      have shiftExact := shiftIn_exact bit shiftBound
      have bitBound := bit.toNat_le
      have nextBound : (shiftIn bit accumulator).toNat < 2 * y.toNat := by omega
      have working : (shiftIn bit accumulator).toNat < 2 ^ 54 :=
        (Fmod.working_width positive divisor nextBound).1
      have reduced := reduceOnce_exact working (by omega : y.toNat < 2 ^ 54)
      have small : (reduceOnce (shiftIn bit accumulator) y).toNat < y.toNat := by
        rw [reduced]
        exact Fmod.reduce_lt positive nextBound
      change (reducePrefix y (reduceOnce (shiftIn bit accumulator) y) rest).toNat = _
      rw [ih small, reduced, shiftExact]
      rfl

/-- The source concatenates fraction, exponent, then sign in low-first order.
`++` uses the opposite visual order because its right operand contains low bits. -/
def packRemainder (negative : Bool) (exponent : Exponent) (bits : Work) : BitVec 64 :=
  (BitVec.ofBool negative ++ exponent) ++ bits.setWidth 52

/-- Encode the arithmetic packet into the same three fixed-width fields. This
is a pure bit pattern, with no assertion about a native Float64 bitcast. -/
def encodePacket (packet : FmodPack.Packet) : BitVec 64 :=
  (BitVec.ofBool packet.negative ++ BitVec.ofNat 11 packet.exponent) ++
    BitVec.ofNat 52 packet.fraction

/-- Decode the three fields of a raw binary64 bit pattern without evaluating
it as floating-point arithmetic. -/
def decodePacket (bits : BitVec 64) : FmodPack.Packet :=
  ⟨bits.msb, (bits.extractLsb' 52 11).toNat, (bits.setWidth 52).toNat⟩

theorem decode_encode {packet : FmodPack.Packet} (valid : FmodPack.Valid packet) :
    decodePacket (encodePacket packet) = packet := by
  have fraction : packet.fraction < 2 ^ 52 := valid.1
  have exponent : packet.exponent < 2 ^ 11 := by
    have := valid.2
    unfold FmodPack.largestFiniteExponent at this
    omega
  simp only [decodePacket, encodePacket, BitVec.msb_append,
    BitVec.extractLsb'_append_eq_of_le (by decide : 52 ≤ 52), Nat.sub_self,
    BitVec.extractLsb'_append_eq_right, BitVec.setWidth_append_eq_right,
    BitVec.toNat_ofNat, Nat.mod_eq_of_lt fraction, Nat.mod_eq_of_lt exponent]
  simp

theorem packRemainder_eq_encode (negative : Bool) (exponent : Exponent) (bits : Work) :
    packRemainder negative exponent bits =
      encodePacket ⟨negative, exponent.toNat, bits.toNat % FmodPack.hiddenBit⟩ := by
  simp only [packRemainder, encodePacket, BitVec.ofNat_toNat, BitVec.setWidth_eq]
  congr 1
  apply BitVec.eq_of_toNat_eq
  simp only [BitVec.toNat_setWidth, BitVec.toNat_ofNat, FmodPack.hiddenBit,
    FmodPack.fractionWidth, Nat.mod_mod]

theorem hiddenBit_test {bits : Work} (bound : bits.toNat < 2 ^ 53) :
    bits.getLsbD 52 = true ↔ FmodPack.hiddenBit ≤ bits.toNat := by
  rw [BitVec.getLsbD, Nat.testBit_eq_decide_div_mod_eq]
  simp only [decide_eq_true_eq]
  unfold FmodPack.hiddenBit FmodPack.fractionWidth
  omega

/-- `fold or false (tail exponent)`: the low bit is omitted. -/
def tailAny (exponent : Exponent) : Bool :=
  anyBit (exponent.extractLsb' 1 10)

theorem tailAny_iff (exponent : Exponent) :
    tailAny exponent = true ↔ 1 < exponent.toNat := by
  rw [tailAny, anyBit_iff]
  simp only [BitVec.extractLsb'_toNat, Nat.shiftRight_eq_div_pow]
  have := exponent.isLt
  omega

/-- `normalizeStep`, including its actual 55-bit shift and 11-bit decrement.
Only the eventual answer is returned; `recordStep` observations are omitted. -/
def normalize (negative : Bool) (exponent : Exponent) (bits : Work) : BitVec 64 :=
  if bits.getLsbD 52 then packRemainder negative exponent bits
  else if _more : tailAny exponent then
    normalize negative (dec exponent) (shiftUp bits)
  else packRemainder negative 0#11 bits
termination_by exponent.toNat
decreasing_by
  have more := (tailAny_iff exponent).mp _more
  rw [decrement_exponent (by omega)]
  omega

private theorem model_normalize_hidden {remainder : Nat}
    (hidden : FmodPack.hiddenBit ≤ remainder) (extra : Nat) :
    FmodPack.normalize remainder extra = ⟨remainder, extra + 1, 0⟩ := by
  cases extra with
  | zero => rfl
  | succ extra => simp only [FmodPack.normalize, ite_eq_left hidden]

/-- Every normalization shift, counter decision, and final fraction truncation
agrees with the arithmetic packing model. No shift loses a live high bit. -/
theorem normalize_eq_model {bits : Work} (bound : bits.toNat < 2 ^ 53)
    (exponent : Exponent) (effective : 1 ≤ exponent.toNat) (negative : Bool) :
    normalize negative exponent bits = encodePacket
      (FmodPack.pack negative (FmodPack.normalize bits.toNat (exponent.toNat - 1))) := by
  generalize counter : exponent.toNat = remaining
  induction remaining using Nat.strongRecOn generalizing bits exponent with
  | ind remaining ih =>
      rw [← counter]
      rw [normalize]
      split
      · rename_i hidden
        have high := (hiddenBit_test bound).mp hidden
        rw [packRemainder_eq_encode, model_normalize_hidden high]
        simp only [FmodPack.pack, ite_eq_left high]
        congr 1
        congr 1
        omega
      · rename_i noHidden
        have low : ¬FmodPack.hiddenBit ≤ bits.toNat :=
          mt (hiddenBit_test bound).mpr noHidden
        split
        · rename_i more
          have counterMore := (tailAny_iff exponent).mp more
          have decExact := decrement_exponent (by omega : 0 < exponent.toNat)
          have shiftBound : bits.toNat < 2 ^ 54 := by omega
          have shiftExact := shiftUp_exact shiftBound
          have nextBound : (shiftUp bits).toNat < 2 ^ 53 := by
            unfold FmodPack.hiddenBit FmodPack.fractionWidth at low
            omega
          have decEffective : 1 ≤ (dec exponent).toNat := by omega
          have decrease : (dec exponent).toNat < remaining := by omega
          rw [ih _ decrease nextBound (dec exponent) decEffective rfl, shiftExact]
          have nextCounter : exponent.toNat - 1 = (dec exponent).toNat - 1 + 1 := by omega
          rw [nextCounter, FmodPack.normalize, ite_eq_right low]
          rfl
        · rename_i stopped
          have one : exponent.toNat = 1 := by
            have := mt (tailAny_iff exponent).mpr stopped
            omega
          rw [packRemainder_eq_encode]
          simp only [one, Nat.sub_self, FmodPack.normalize, FmodPack.pack,
            ite_eq_right low, BitVec.toNat_ofNat, Nat.zero_mod]

/-- `finishRemainder` handles zero before normalizing and keeps the sign. -/
def finish (negative : Bool) (exponent : Exponent) (bits : Work) : BitVec 64 :=
  if anyBit bits then normalize negative exponent bits
  else packRemainder negative 0#11 0#55

theorem finish_eq_model {bits : Work} (bound : bits.toNat < 2 ^ 53)
    (exponent : Exponent) (effective : 1 ≤ exponent.toNat) (negative : Bool) :
    finish negative exponent bits =
      encodePacket (FmodPack.finish negative bits.toNat exponent.toNat) := by
  unfold finish
  split
  · rename_i nonzero
    have valueNonzero := (anyBit_iff bits).mp nonzero
    rw [normalize_eq_model bound exponent effective, FmodPack.finish,
      ite_eq_right valueNonzero]
  · rename_i zero
    have valueZero : bits.toNat = 0 := by
      have := mt (anyBit_iff bits).mpr zero
      omega
    rw [valueZero, FmodPack.finish_zero, packRemainder_eq_encode]
    rfl

/-- Compose the circuit recurrence with exact arithmetic normal/subnormal
packing. `finish_eq_model` also connects this packet to the bit-level result. -/
theorem finish_reduceGap {y bits : Work} (positive : 0 < y.toNat)
    (divisor : y.toNat < 2 ^ 53) (bound : bits.toNat < 2 * y.toNat)
    {exponent : Exponent} (effective : 1 ≤ exponent.toNat)
    (finite : exponent.toNat ≤ 2046) (gap : Exponent) (negative : Bool) :
    let packet := FmodPack.finish negative (reduceGap y bits gap).toNat exponent.toNat
    FmodPack.Valid packet ∧ packet.negative = negative ∧
      FmodPack.decodedMagnitude packet =
        ((bits.toNat * 2 ^ gap.toNat) % y.toNat) * 2 ^ exponent.toNat ∧
      FmodPack.decodedSigned packet = FmodPack.signedMagnitude negative
        (((bits.toNat * 2 ^ gap.toNat) % y.toNat) * 2 ^ exponent.toNat) := by
  have loopExact := reduceGap_eq_loop positive divisor bound gap
  have small : (reduceGap y bits gap).toNat < y.toNat := by
    rw [loopExact]
    exact Fmod.loop_lt positive bound gap.toNat
  obtain ⟨valid, sign, magnitude, signed, _⟩ :=
    FmodPack.conditional_exact_representability divisor small effective finite negative
  refine ⟨valid, sign, ?_, ?_⟩
  · rw [magnitude, reduceGap_eq_mod positive divisor bound gap]
  · rw [signed, reduceGap_eq_mod positive divisor bound gap]

theorem finish_reduceGap_bits {y bits : Work} (positive : 0 < y.toNat)
    (divisor : y.toNat < 2 ^ 53) (bound : bits.toNat < 2 * y.toNat)
    (exponent : Exponent) (effective : 1 ≤ exponent.toNat) (gap : Exponent)
    (negative : Bool) :
    finish negative exponent (reduceGap y bits gap) = encodePacket
      (FmodPack.finish negative ((bits.toNat * 2 ^ gap.toNat) % y.toNat) exponent.toNat) := by
  have small : (reduceGap y bits gap).toNat < 2 ^ 53 := by
    rw [reduceGap_eq_loop positive divisor bound]
    have := Fmod.loop_lt positive bound gap.toNat
    omega
  rw [finish_eq_model small exponent effective, reduceGap_eq_mod positive divisor bound gap]

/-- Decode the actual fixed-width result: it is finite, retains the dividend
sign (including zero), and has the exact scaled mathematical remainder. -/
theorem finish_reduceGap_decoded {y bits : Work} (positive : 0 < y.toNat)
    (divisor : y.toNat < 2 ^ 53) (bound : bits.toNat < 2 * y.toNat)
    (exponent : Exponent) (effective : 1 ≤ exponent.toNat)
    (finite : exponent.toNat ≤ 2046) (gap : Exponent) (negative : Bool) :
    let packet := decodePacket (finish negative exponent (reduceGap y bits gap))
    FmodPack.Valid packet ∧ packet.negative = negative ∧
      FmodPack.decodedMagnitude packet =
        ((bits.toNat * 2 ^ gap.toNat) % y.toNat) * 2 ^ exponent.toNat ∧
      FmodPack.decodedSigned packet = FmodPack.signedMagnitude negative
        (((bits.toNat * 2 ^ gap.toNat) % y.toNat) * 2 ^ exponent.toNat) := by
  have ⟨valid, sign, magnitude, signed⟩ :=
    finish_reduceGap positive divisor bound effective finite gap negative
  have small : (reduceGap y bits gap).toNat < 2 ^ 53 := by
    rw [reduceGap_eq_loop positive divisor bound]
    have := Fmod.loop_lt positive bound gap.toNat
    omega
  rw [finish_eq_model small exponent effective, decode_encode valid]
  exact ⟨valid, sign, magnitude, signed⟩

end FmodBits

#print axioms FmodBits.wrapSubtract_eq_sub
#print axioms FmodBits.inc_eq_add
#print axioms FmodBits.dec_eq_sub
#print axioms FmodBits.shiftIn_exact
#print axioms FmodBits.wrapSubtract_signed55
#print axioms FmodBits.wrapSubtract_sign55
#print axioms FmodBits.reduceOnce_exact
#print axioms FmodBits.exponent_difference
#print axioms FmodBits.decrement_exponent
#print axioms FmodBits.finite_exponent_difference
#print axioms FmodBits.anyBit_iff
#print axioms FmodBits.anyBit_ofBoolListLE
#print axioms FmodBits.reduceGap_eq_loop
#print axioms FmodBits.reduceGap_eq_mod
#print axioms FmodBits.reducePrefix_eq_bitPrefix
#print axioms FmodBits.decode_encode
#print axioms FmodBits.packRemainder_eq_encode
#print axioms FmodBits.hiddenBit_test
#print axioms FmodBits.tailAny_iff
#print axioms FmodBits.normalize_eq_model
#print axioms FmodBits.finish_eq_model
#print axioms FmodBits.finish_reduceGap
#print axioms FmodBits.finish_reduceGap_bits
#print axioms FmodBits.finish_reduceGap_decoded
