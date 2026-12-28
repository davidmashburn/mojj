import Init

/-!
Pure index-normalization model for `arrays.mojo:_gather`, the RAISE
branch of `numpy_take.mojo`, and a 64-bit S/K selector. `none` models an
index error. The natural extent is assumed to fit a nonnegative Int64
only when connecting to bits. Controls include every 64-bit pattern.

The bit model uses signed comparison, wrapped addition only for negative
indices, then rejects negative and out-of-range results. It does not
verify Scott-list encodings, S/K evaluation, Mojo code generation,
allocation, shape validation, or the NumPy implementation itself.
-/
namespace NormalizeIndex

-- Native gather: add the extent once for negative controls, then check.
def normalize (extent : Nat) (i : Int) : Option Nat :=
  let k := if i < 0 then i + (extent : Int) else i
  if k < 0 then none
  else if (extent : Int) ≤ k then none
  else some k.toNat

theorem normalize_lt {extent : Nat} {i : Int} {j : Nat}
    (success : normalize extent i = some j) : j < extent := by
  dsimp only [normalize] at success
  repeat' split at success <;> try contradiction
  all_goals
    cases Option.some.inj success
    omega

-- NumPy take(mode=RAISE): reject before adding the extent.
def numpyRaise (extent : Nat) (i : Int) : Option Nat :=
  if i < -(extent : Int) ∨ (extent : Int) ≤ i then none
  else some ((if i < 0 then (extent : Int) + i else i).toNat)

theorem numpyRaise_eq_normalize (extent : Nat) (i : Int) :
    numpyRaise extent i = normalize extent i := by
  dsimp only [numpyRaise, normalize]
  simp only [Int.add_comm (extent : Int) i]
  repeat' first | split | (first | rfl | omega)

-- Raw 64-bit selector; both tests are signed, not unsigned.
def normalizeBits (extent i : BitVec 64) : Option Nat :=
  let k := if i.slt 0 then i + extent else i
  if k.slt 0 then none
  else if k.slt extent then some k.toNat else none

-- Opposite-sign addition cannot overflow, even when i is Int.MIN.
theorem negative_add_exact (extent i : BitVec 64)
    (extent_nonneg : 0 ≤ extent.toInt) (negative : i.toInt < 0) :
    (i + extent).toInt = i.toInt + extent.toInt := by
  apply BitVec.toInt_add_of_not_saddOverflow
  have lo := BitVec.le_toInt i
  have hi := BitVec.toInt_lt (x := extent)
  simp only [BitVec.saddOverflow, Nat.add_one_sub_one,
    Bool.or_eq_true, decide_eq_true_eq, ge_iff_le]
  omega

theorem extent_bits_exact (extent : Nat) (fits : extent ≤ 2^63 - 1) :
    (BitVec.ofNat 64 extent).toInt = (extent : Int) := by
  change (BitVec.ofInt 64 (extent : Int)).toInt = _
  apply BitVec.toInt_ofInt_eq_self (by decide)
  · omega
  · omega

theorem normalizeBits_eq_normalize (extent : Nat)
    (fits : extent ≤ 2^63 - 1) (i : BitVec 64) :
    normalizeBits (BitVec.ofNat 64 extent) i = normalize extent i.toInt := by
  have extent_eq := extent_bits_exact extent fits
  have adjust :
      (if i.slt 0 then i + BitVec.ofNat 64 extent else i).toInt =
        (if i.toInt < 0 then i.toInt + (extent : Int) else i.toInt) := by
    by_cases negative : i.toInt < 0
    · change (if decide (i.toInt < 0) then i + BitVec.ofNat 64 extent else i).toInt = _
      simp only [negative, decide_true, ↓reduceIte]
      rw [negative_add_exact _ _ (by rw [extent_eq]; omega) negative, extent_eq]
    · change (if decide (i.toInt < 0) then i + BitVec.ofNat 64 extent else i).toInt = _
      simp [negative]
  dsimp only [normalizeBits, normalize]
  generalize hk : (if i.slt 0 then i + BitVec.ofNat 64 extent else i) = k at *
  change (if decide (k.toInt < 0) then none
    else if decide (k.toInt < (BitVec.ofNat 64 extent).toInt) then some k.toNat else none) = _
  rw [extent_eq, ← adjust]
  by_cases negative : k.toInt < 0
  · simp [negative]
  · have nonneg : k.msb = false := by
      simp only [BitVec.msb_eq_toInt, negative, decide_false]
    simp only [negative, decide_false, Bool.false_eq_true, ↓reduceIte]
    by_cases inside : k.toInt < (extent : Int)
    · simp [inside, BitVec.toNat_toInt_of_msb k nonneg]
    · simp [inside]


-- Equivalence for an ordinary signed integer supplied through its bits.
theorem normalizeBits_ofInt_eq_normalize (extent : Nat)
    (fits : extent ≤ 2^63 - 1) (i : Int)
    (lo : -(2^63) ≤ i) (hi : i < 2^63) :
    normalizeBits (BitVec.ofNat 64 extent) (BitVec.ofInt 64 i) =
      normalize extent i := by
  rw [normalizeBits_eq_normalize extent fits,
    BitVec.toInt_ofInt_eq_self (by decide) lo hi]

theorem normalizeBits_eq_numpyRaise (extent : Nat)
    (fits : extent ≤ 2^63 - 1) (i : BitVec 64) :
    normalizeBits (BitVec.ofNat 64 extent) i = numpyRaise extent i.toInt := by
  rw [normalizeBits_eq_normalize extent fits, numpyRaise_eq_normalize]

-- These boundary cases also follow from the universal equivalences.
theorem zero_extent (i : Int) : normalize 0 i = none := by
  rw [← numpyRaise_eq_normalize]
  dsimp only [numpyRaise]
  split <;> first | rfl | omega

theorem intMin_rejected (extent : Nat) (fits : extent ≤ 2^63 - 1) :
    normalize extent (-(2^63)) = none := by
  rw [← numpyRaise_eq_normalize]
  have below : (-(2^63) : Int) < -(extent : Int) := by omega
  exact ite_eq_left (Or.inl below)

end NormalizeIndex

#print axioms NormalizeIndex.normalize_lt
#print axioms NormalizeIndex.numpyRaise_eq_normalize
#print axioms NormalizeIndex.negative_add_exact
#print axioms NormalizeIndex.extent_bits_exact
#print axioms NormalizeIndex.normalizeBits_eq_normalize
#print axioms NormalizeIndex.normalizeBits_ofInt_eq_normalize
#print axioms NormalizeIndex.normalizeBits_eq_numpyRaise
#print axioms NormalizeIndex.zero_extent
#print axioms NormalizeIndex.intMin_rejected
