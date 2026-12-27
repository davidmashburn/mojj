import Init

/-! The binary64 bit model of NumPy-style elementwise minimum and maximum.
Sign reversal is a single sign-bit flip. For numbers, magnitudes order
positive values and reverse-order negative values. Both zeros compare equal.
NaN selection precedes every numeric comparison. -/
namespace Extrema

abbrev Bits := BitVec 64

def sign (a : Bits) := a.msb
def magnitude (a : Bits) := a &&& 0x7fffffffffffffff
def nan (a : Bits) := decide (magnitude a > 0x7ff0000000000000)
def quiet (a : Bits) := a ||| 0x0008000000000000
def flip (a : Bits) := a ^^^ 0x8000000000000000

def less (a b : Bits) : Bool :=
  if magnitude a == 0 && magnitude b == 0 then false
  else if sign a != sign b then sign a
  else if sign a then decide (magnitude b < magnitude a)
  else decide (magnitude a < magnitude b)

def minimumBits (a b : Bits) :=
  if nan a then quiet a
  else if nan b then quiet b
  else if less a b then a
  else if less b a then b
  else if sign b then b else a

-- The original independent maximum, including its positive-zero tie rule.
def maximumBits (a b : Bits) :=
  if nan a then quiet a
  else if nan b then quiet b
  else if less b a then a
  else if less a b then b
  else if sign b then a else b

theorem flip_twice (a : Bits) : flip (flip a) = a := by
  simp [flip, BitVec.xor_assoc]

theorem sign_flip (a : Bits) : sign (flip a) = !sign a := by
  unfold sign flip
  rw [BitVec.msb_xor]
  change (a.msb ^^ true) = !a.msb
  simp

theorem magnitude_flip (a : Bits) : magnitude (flip a) = magnitude a := by
  change (a ^^^ 0x8000000000000000) &&& ~~~(0x8000000000000000 : Bits) =
    a &&& ~~~(0x8000000000000000 : Bits)
  ext i h
  simp only [BitVec.getElem_and, BitVec.getElem_xor, BitVec.getElem_not]
  cases (0x8000000000000000 : Bits)[i] <;> simp

theorem flip_quiet (a : Bits) : flip (quiet (flip a)) = quiet a := by
  have disjoint : (0x8000000000000000 : Bits) &&& 0x0008000000000000 = 0 := by decide
  ext i h
  have separate := congrArg (fun (x : Bits) => x[i]) disjoint
  simp only [BitVec.getElem_and] at separate
  simp only [flip, quiet, BitVec.getElem_xor, BitVec.getElem_or]
  cases hs : (0x8000000000000000 : Bits)[i] <;>
    cases hq : (0x0008000000000000 : Bits)[i] <;> simp_all

theorem reverse_order (a b : Bits) : less (flip a) (flip b) = less b a := by
  simp only [less, magnitude_flip, sign_flip]
  cases sign a <;> cases sign b <;> simp [Bool.and_comm]

theorem maximum_from_minimum (a b : Bits) :
    maximumBits a b = flip (minimumBits (flip a) (flip b)) := by
  have nan_flip (x : Bits) : nan (flip x) = nan x := by simp [nan, magnitude_flip]
  simp only [maximumBits, minimumBits, nan_flip, reverse_order, sign_flip]
  cases nan a <;> cases nan b <;> simp [flip_quiet]
  cases less b a <;> cases less a b <;> cases sign b <;> simp [flip_twice]

end Extrema

#print axioms Extrema.maximum_from_minimum
