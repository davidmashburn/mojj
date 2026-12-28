import RunProduct

/-!
Checked signed Int64 multiplication, using `RunProduct.run` unchanged.
The multiplicand is sign extended to 128 bits. The multiplier contributes
exactly its original 64 digits, least significant first; it is not extended.
The initial total and preceding bit are zero and false. An unclosed high run
subtracts `2^64 * x`, which is exactly the signed multiplier's correction.

The guard accepts precisely when the widened word is the sign extension of
its low 64 bits. `Option` models the source's [] failure / [bits] success.

This proves an arithmetic model, not execution of `constructive/arrays.sk`.
The source-to-model correspondence, Scott lists, SK compilation/evaluation,
list widths, ripple arithmetic, sign-extension and guard implementations,
serialization, shape/dtype validation, Mojo code, and resource bounds still
require their own verification. The list-length hypothesis excludes malformed
multiplier atoms; no theorem assumes that the product already fits Int64.
-/
namespace CheckedProduct

open RunProduct

-- Relate the independent positional interpretation to Lean's digit encoding.
theorem digits_value (bits : List Bool) :
    ((BitVec.ofBoolListLE bits).toNat : Int) = value bits := by
  induction bits with
  | nil => rfl
  | cons bit bits ih =>
      simp only [BitVec.ofBoolListLE, BitVec.toNat_concat, Int.natCast_add,
        Int.natCast_mul, ih, value]
      cases bit <;> simp [bitValue] <;> omega

theorem digits_msb (bits : List Bool) :
    (BitVec.ofBoolListLE bits).msb = lastBit false bits := by
  induction bits with
  | nil => rfl
  | cons bit bits ih =>
      rw [BitVec.ofBoolListLE, BitVec.msb_concat]
      cases bits with
      | nil => simp [lastBit]
      | cons next rest =>
          simp only [List.length_cons, Nat.zero_lt_succ, ↓reduceIte]
          rw [ih]
          rfl

theorem decode_digits (bits : List Bool) :
    decode bits.length bits = BitVec.ofBoolListLE bits := by
  unfold decode
  rw [← digits_value, BitVec.ofInt_natCast]
  simp

theorem decode_signed (bits : List Bool) :
    (decode bits.length bits).toInt =
      value bits - (2 : Int) ^ bits.length * bitValue (lastBit false bits) := by
  rw [decode_digits, BitVec.toInt_eq_msb_cond, digits_msb]
  rw [digits_value]
  cases lastBit false bits <;> simp [bitValue, Int.natCast_pow]

theorem decode_int64_msb (bits : List Bool) (length_eq : bits.length = 64) :
    (decode 64 bits).msb = lastBit false bits := by
  rw [← length_eq, decode_digits, digits_msb]

-- The omitted closing transition is zero for nonnegative y, and -2^64*x
-- for negative y. No absolute value or negation in Int64 is needed.
theorem run_int64_correction (bits : List Bool) (length_eq : bits.length = 64)
    (x : Int) :
    run x 0 false bits = x * value bits -
      (if (decode 64 bits).msb then (2 : Int) ^ 64 * x else 0) := by
  rw [run_exact, finalWeight_pow, length_eq, decode_int64_msb bits length_eq]
  cases lastBit false bits <;> simp [bitValue, Int.mul_comm]

theorem run_int64_signed (bits : List Bool) (length_eq : bits.length = 64)
    (x : Int) :
    run x 0 false bits = x * (decode 64 bits).toInt := by
  have signed := decode_signed bits
  rw [length_eq] at signed
  rw [signed, run_exact, finalWeight_pow, length_eq]
  simp [bitValue, Int.mul_sub, Int.mul_assoc]

def widenedProduct (x : BitVec 64) (bits : List Bool) : BitVec 128 :=
  run (x.signExtend 128) 0 false bits

theorem widenedProduct_eq_ofInt (x : BitVec 64) (bits : List Bool)
    (length_eq : bits.length = 64) :
    widenedProduct x bits = BitVec.ofInt 128 (x.toInt * (decode 64 bits).toInt) := by
  calc
    widenedProduct x bits = BitVec.ofInt 128 (run x.toInt 0 false bits) := by
      simpa [widenedProduct, BitVec.signExtend] using
        (ofInt_run 128 bits x.toInt 0 false).symm
    _ = _ := by rw [run_int64_signed bits length_eq]

-- A product of two signed 64-bit words fits signed 128 bits, including MIN².
theorem widenedProduct_exact (x : BitVec 64) (bits : List Bool)
    (length_eq : bits.length = 64) :
    (widenedProduct x bits).toInt = x.toInt * (decode 64 bits).toInt := by
  rw [widenedProduct_eq_ofInt x bits length_eq]
  apply BitVec.toInt_ofInt_eq_self (by decide)
  · have bound := BitVec.le_toInt_mul_toInt (x := x) (y := decode 64 bits)
    omega
  · have bound := BitVec.toInt_mul_toInt_le (x := x) (y := decode 64 bits)
    omega

def low64 (wide : BitVec 128) : BitVec 64 := wide.setWidth 64

def accepts (wide : BitVec 128) : Bool :=
  decide ((low64 wide).signExtend 128 = wide)

theorem low64_eq_ofInt (wide : BitVec 128) :
    low64 wide = BitVec.ofInt 64 wide.toInt := by
  simpa only [low64, BitVec.signExtend] using
    (BitVec.signExtend_eq_setWidth_of_le wide (by decide : 64 ≤ 128)).symm

-- A separate range characterization ensures the round-trip guard is exact.
theorem accepts_iff_range (wide : BitVec 128) :
    accepts wide = true ↔ -(2 ^ 63) ≤ wide.toInt ∧ wide.toInt < 2 ^ 63 := by
  simp only [accepts, decide_eq_true_eq]
  constructor
  · intro same
    have decoded := congrArg BitVec.toInt same
    rw [BitVec.toInt_signExtend_of_le (by decide)] at decoded
    constructor
    · rw [← decoded]
      exact BitVec.le_toInt (low64 wide)
    · rw [← decoded]
      exact BitVec.toInt_lt
  · rintro ⟨lower, upper⟩
    apply BitVec.eq_of_toInt_eq
    rw [BitVec.toInt_signExtend_of_le (by decide), low64_eq_ofInt]
    exact BitVec.toInt_ofInt_eq_self (by decide) lower upper

def checkedMultiply (x : BitVec 64) (bits : List Bool) : Option (BitVec 64) :=
  let wide := widenedProduct x bits
  if accepts wide then some (low64 wide) else none

theorem checkedMultiply_accepts_iff (x : BitVec 64) (bits : List Bool)
    (length_eq : bits.length = 64) :
    accepts (widenedProduct x bits) = true ↔
      -(2 ^ 63) ≤ x.toInt * (decode 64 bits).toInt ∧
      x.toInt * (decode 64 bits).toInt < 2 ^ 63 := by
  rw [accepts_iff_range, widenedProduct_exact x bits length_eq]

theorem checkedMultiply_none_iff (x : BitVec 64) (bits : List Bool)
    (length_eq : bits.length = 64) :
    checkedMultiply x bits = none ↔
      x.toInt * (decode 64 bits).toInt < -(2 ^ 63) ∨
      2 ^ 63 ≤ x.toInt * (decode 64 bits).toInt := by
  simp only [checkedMultiply]
  rw [ite_eq_right_iff]
  simp only [Option.some_ne_none, imp_false]
  rw [checkedMultiply_accepts_iff x bits length_eq]
  omega

theorem checkedMultiply_success_exact (x result : BitVec 64) (bits : List Bool)
    (length_eq : bits.length = 64)
    (success : checkedMultiply x bits = some result) :
    result.toInt = x.toInt * (decode 64 bits).toInt := by
  change (if accepts (widenedProduct x bits) then
    some (low64 (widenedProduct x bits)) else none) = some result at success
  split at success
  next accepted =>
    have result_eq := Option.some.inj success
    rw [← result_eq]
    have same : (low64 (widenedProduct x bits)).signExtend 128 =
        widenedProduct x bits := by
      simpa only [accepts, decide_eq_true_eq] using accepted
    have decoded := congrArg BitVec.toInt same
    rw [BitVec.toInt_signExtend_of_le (by decide),
      widenedProduct_exact x bits length_eq] at decoded
    exact decoded
  next => contradiction

-- Conversely, every representable mathematical result is returned. This
-- characterizes both the guard and the returned low word without a premise
-- that checked multiplication succeeds.
theorem checkedMultiply_some_iff (x result : BitVec 64) (bits : List Bool)
    (length_eq : bits.length = 64) :
    checkedMultiply x bits = some result ↔
      result.toInt = x.toInt * (decode 64 bits).toInt := by
  constructor
  · exact checkedMultiply_success_exact x result bits length_eq
  · intro exact_result
    have accepted : accepts (widenedProduct x bits) = true := by
      rw [checkedMultiply_accepts_iff x bits length_eq, ← exact_result]
      exact ⟨BitVec.le_toInt result, BitVec.toInt_lt⟩
    have low_eq : low64 (widenedProduct x bits) = result := by
      rw [low64_eq_ofInt, widenedProduct_exact x bits length_eq,
        ← exact_result, BitVec.ofInt_toInt]
    simp [checkedMultiply, accepted, low_eq]

-- In particular, MIN itself is a valid operand/result, but MIN * -1 is not.
theorem checkedMultiply_min_one (bits : List Bool)
    (length_eq : bits.length = 64)
    (one : decode 64 bits = BitVec.ofInt 64 1) :
    checkedMultiply (BitVec.ofInt 64 (-(2 ^ 63))) bits =
      some (BitVec.ofInt 64 (-(2 ^ 63))) := by
  rw [checkedMultiply_some_iff _ _ bits length_eq, one]
  decide

theorem checkedMultiply_min_neg_one (bits : List Bool)
    (length_eq : bits.length = 64)
    (neg_one : decode 64 bits = BitVec.ofInt 64 (-1)) :
    checkedMultiply (BitVec.ofInt 64 (-(2 ^ 63))) bits = none := by
  rw [checkedMultiply_none_iff _ bits length_eq, neg_one]
  decide

end CheckedProduct

#print axioms CheckedProduct.decode_signed
#print axioms CheckedProduct.run_int64_correction
#print axioms CheckedProduct.run_int64_signed
#print axioms CheckedProduct.widenedProduct_eq_ofInt
#print axioms CheckedProduct.widenedProduct_exact
#print axioms CheckedProduct.accepts_iff_range
#print axioms CheckedProduct.checkedMultiply_accepts_iff
#print axioms CheckedProduct.checkedMultiply_none_iff
#print axioms CheckedProduct.checkedMultiply_success_exact
#print axioms CheckedProduct.checkedMultiply_some_iff
#print axioms CheckedProduct.checkedMultiply_min_one
#print axioms CheckedProduct.checkedMultiply_min_neg_one
