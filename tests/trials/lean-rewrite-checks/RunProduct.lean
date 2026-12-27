import Init

/-!
Arithmetic model of `constructive/arrays.sk`'s run-boundary `wrapMultiply`.
The list is least-significant-bit first. A 0 → 1 transition subtracts the
current weight, a 1 → 0 transition adds it, and each step doubles the weight.
The empty tail returns the total without adding a closing high-bit term.

The same definitions run over mathematical integers and wrapping bit vectors.
The proof does not verify Scott lists, SK evaluation, serializers, shapes,
dtypes, or allocation/evaluation cost. In the SK representation, prepending
`false` models doubling modulo the output width; that representation link is
outside this proof.
-/
namespace RunProduct

def transition {α : Type} [Add α] [Sub α]
    (shifted total : α) (previous bit : Bool) : α :=
  if previous ^^ bit then
    if bit then total - shifted else total + shifted
  else total

def run {α : Type} [Add α] [Sub α]
    (shifted total : α) (previous : Bool) : List Bool → α
  | [] => total
  | bit :: bits =>
      run (shifted + shifted) (transition shifted total previous bit) bit bits

def bitValue : Bool → Int
  | false => 0
  | true => 1

-- Independent positional interpretation: b₀ + 2 * (b₁ + 2 * (...)).
def value : List Bool → Int
  | [] => 0
  | bit :: bits => bitValue bit + (value bits + value bits)

def lastBit (previous : Bool) : List Bool → Bool
  | [] => previous
  | bit :: bits => lastBit bit bits

def finalWeight (shifted : Int) : List Bool → Int
  | [] => shifted
  | _ :: bits => finalWeight (shifted + shifted) bits

-- Telescoping invariant, including both an initial bit and an unclosed run.
theorem run_balance (bits : List Bool) (shifted total : Int) (previous : Bool) :
    run shifted total previous bits +
        finalWeight shifted bits * bitValue (lastBit previous bits) =
      total + shifted * value bits + shifted * bitValue previous := by
  induction bits generalizing shifted total previous with
  | nil => simp [run, finalWeight, lastBit, value]
  | cons bit bits ih =>
      simp only [run, finalWeight, lastBit, value]
      rw [ih]
      cases previous <;> cases bit <;>
        simp [transition, bitValue, Int.add_mul, Int.mul_add] <;> omega

theorem finalWeight_pow (bits : List Bool) (shifted : Int) :
    finalWeight shifted bits = shifted * (2 : Int) ^ bits.length := by
  induction bits generalizing shifted with
  | nil => simp [finalWeight]
  | cons bit bits ih =>
      simp only [finalWeight, ih, List.length_cons, Int.pow_succ, Int.add_mul,
        ← Int.mul_assoc]
      omega

theorem run_exact (bits : List Bool) (shifted total : Int) (previous : Bool) :
    run shifted total previous bits =
      total + shifted * value bits + shifted * bitValue previous -
        finalWeight shifted bits * bitValue (lastBit previous bits) := by
  have balance := run_balance bits shifted total previous
  omega

theorem ofInt_run (width : Nat) (bits : List Bool)
    (shifted total : Int) (previous : Bool) :
    BitVec.ofInt width (run shifted total previous bits) =
      run (BitVec.ofInt width shifted) (BitVec.ofInt width total) previous bits := by
  induction bits generalizing shifted total previous with
  | nil => rfl
  | cons bit bits ih =>
      simp only [run, ih, BitVec.ofInt_add]
      congr 2
      cases previous <;> cases bit <;>
        simp [transition, Int.sub_eq_add_neg, BitVec.sub_eq_add_neg,
          BitVec.ofInt_add, BitVec.ofInt_neg]

def decode (width : Nat) (bits : List Bool) : BitVec width :=
  BitVec.ofInt width (value bits)

def wrapMultiply (x : BitVec width) (bits : List Bool) : BitVec width :=
  run x 0 false bits

theorem ofInt_modulus (width : Nat) :
    BitVec.ofInt width ((2 : Int) ^ width) = 0 := by
  apply BitVec.eq_of_toNat_eq
  simp [BitVec.toNat_ofInt, Int.natCast_pow]

-- The unclosed top run contributes a multiple of 2^width, hence zero.
theorem wrapMultiply_ofInt (width : Nat) (bits : List Bool)
    (length_eq : bits.length = width) (x : Int) :
    wrapMultiply (BitVec.ofInt width x) bits =
      BitVec.ofInt width (x * value bits) := by
  calc
    wrapMultiply (BitVec.ofInt width x) bits =
        BitVec.ofInt width (run x 0 false bits) := by
          simpa [wrapMultiply] using (ofInt_run width bits x 0 false).symm
    _ = BitVec.ofInt width (x * value bits) := by
      rw [run_exact, finalWeight_pow, length_eq]
      simp [bitValue, Int.sub_eq_add_neg, BitVec.ofInt_add, BitVec.ofInt_neg,
        BitVec.ofInt_mul, ofInt_modulus]

theorem wrapMultiply_eq_mul (x : BitVec width) (bits : List Bool)
    (length_eq : bits.length = width) :
    wrapMultiply x bits = x * decode width bits := by
  simpa [decode, BitVec.ofInt_mul] using
    wrapMultiply_ofInt width bits length_eq x.toInt

theorem wrapMultiply_int64 (x : BitVec 64) (bits : List Bool)
    (length_eq : bits.length = 64) :
    wrapMultiply x bits = x * decode 64 bits :=
  wrapMultiply_eq_mul x bits length_eq

theorem wrapMultiply_int64_signed (x : BitVec 64) (bits : List Bool)
    (length_eq : bits.length = 64) :
    (wrapMultiply x bits).toInt =
      (x.toInt * (decode 64 bits).toInt).bmod (2 ^ 64) := by
  rw [wrapMultiply_int64 x bits length_eq, BitVec.toInt_mul]

theorem wrapMultiply_int64_min (bits : List Bool)
    (length_eq : bits.length = 64) :
    wrapMultiply (BitVec.ofInt 64 (-(2 ^ 63))) bits =
      BitVec.ofInt 64 (-(2 ^ 63) * value bits) :=
  wrapMultiply_ofInt 64 bits length_eq (-(2 ^ 63))

end RunProduct

#print axioms RunProduct.run_balance
#print axioms RunProduct.run_exact
#print axioms RunProduct.ofInt_run
#print axioms RunProduct.wrapMultiply_eq_mul
#print axioms RunProduct.wrapMultiply_int64
#print axioms RunProduct.wrapMultiply_int64_signed
#print axioms RunProduct.wrapMultiply_int64_min
