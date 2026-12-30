import ComparisonBodies
import Selection

/-!
Scalar infinity laws for Mojj comparisons with `_` and `__`.

The comparison path retains predicates.mojo's NaN, exact-bit, and zero guards,
then imports the existing comparison model for `_nonzero_order`. That model
permits an arbitrary nonnegative rounded tolerance lower bound. Infinities
are explicitly excluded from the tolerance fallback, as in the source.
An independent IEEE reference decodes exponent/fraction/sign through Selection.
All Float64 encodings are admitted, including signaling NaNs and negative zero.

This proof covers the mathematical model.
It does not establish compiler/bitcast fidelity, exception flags, coercion,
shape validation, dtype/rank metadata, allocation, or evaluation-order behavior.
The list theorem assumes the source's elementwise map and common shape.
-/
namespace InfinityLaw

abbrev Bits := BitVec 64
abbrev Relation := ComparisonBodies.Relation

def positiveInfinity : Bits := 0x7ff0000000000000
def negativeInfinity : Bits := 0xfff0000000000000

def nativeInfinite (x : Bits) : Bool := ComparisonBodies.isInfinite x
def nativePositive (x : Bits) : Bool := nativeInfinite x && !ComparisonBodies.signBit x
def nativeNegative (x : Bits) : Bool := nativeInfinite x && ComparisonBodies.signBit x
def nativeFinite (x : Bits) : Bool := !(nativeInfinite x || ComparisonBodies.isNaN x)

-- Independent decoded specification: exponent all ones, fraction zero.
def decodedInfinite (x : Bits) : Bool :=
  decide (Selection.exponent x = 2047 ∧ Selection.fraction x = 0)
def decodedPositive (x : Bits) : Bool := decodedInfinite x && !Selection.negative x
def decodedNegative (x : Bits) : Bool := decodedInfinite x && Selection.negative x
def decodedFinite (x : Bits) : Bool := decide (Selection.exponent x < 2047)

theorem infinite_decoded (x : Bits) : nativeInfinite x = decodedInfinite x := by
  have he : Selection.exponent x < 2048 := Nat.mod_lt _ (by decide)
  have hf : Selection.fraction x < 4503599627370496 := Nat.mod_lt _ (by decide)
  have hm := Selection.magnitudeRank_eq x
  simp only [Selection.magnitudeRank, Selection.magnitude] at hm
  apply Bool.eq_iff_iff.mpr
  simp only [nativeInfinite, ComparisonBodies.isInfinite, decodedInfinite, decide_eq_true_eq]
  change (x &&& 0x7fffffffffffffff).toNat = 9218868437227405312 ↔ _
  omega

theorem sign_decoded (x : Bits) : ComparisonBodies.signBit x = Selection.negative x := by
  rw [Selection.negative_eq_msb, BitVec.msb_eq_getLsbD_last]
  rfl

theorem finite_decoded (x : Bits) : nativeFinite x = decodedFinite x := by
  have he : Selection.exponent x < 2048 := Nat.mod_lt _ (by decide)
  have hf : Selection.fraction x < 4503599627370496 := Nat.mod_lt _ (by decide)
  have hm := Selection.magnitudeRank_eq x
  simp only [Selection.magnitudeRank, Selection.magnitude] at hm
  apply Bool.eq_iff_iff.mpr
  simp only [nativeFinite, nativeInfinite, ComparisonBodies.isInfinite,
    ComparisonBodies.isNaN, decodedFinite,
    Bool.not_eq_true', Bool.or_eq_false_iff, decide_eq_false_iff_not,
    decide_eq_true_eq]
  change ((x &&& 0x7fffffffffffffff).toNat ≠ 9218868437227405312 ∧
    ¬9218868437227405312 < (x &&& 0x7fffffffffffffff).toNat) ↔ _
  omega

-- The exact source dispatch before `_nonzero_order` (predicates.mojo:54-89).
def sourceCompare (bound : Nat → Nat) (x y : Bits) : Relation :=
  if ComparisonBodies.isNaN x || ComparisonBodies.isNaN y then .unordered
  else if x == y || (ComparisonBodies.magnitude x == 0 && ComparisonBodies.magnitude y == 0)
    then .equal
  else if ComparisonBodies.magnitude x == 0 then
    if ComparisonBodies.signBit y then .greater else .less
  else if ComparisonBodies.magnitude y == 0 then
    if ComparisonBodies.signBit x then .less else .greater
  else ComparisonBodies.compareFloat bound x y

def candidatePositive (bound : Nat → Nat) (x : Bits) : Bool :=
  (sourceCompare bound x positiveInfinity).equalBit
def candidateNegative (bound : Nat → Nat) (x : Bits) : Bool :=
  (sourceCompare bound x negativeInfinity).equalBit
def candidateInfinite (bound : Nat → Nat) (x : Bits) : Bool :=
  candidatePositive bound x || candidateNegative bound x
def candidateFinite (bound : Nat → Nat) (x : Bits) : Bool :=
  !(candidateInfinite bound x || ComparisonBodies.isNaN x)

@[simp] theorem magnitude_positive :
    ComparisonBodies.magnitude positiveInfinity = ComparisonBodies.infinityMagnitude := by decide
@[simp] theorem magnitude_negative :
    ComparisonBodies.magnitude negativeInfinity = ComparisonBodies.infinityMagnitude := by decide
@[simp] theorem nan_positive : ComparisonBodies.isNaN positiveInfinity = false := by decide
@[simp] theorem nan_negative : ComparisonBodies.isNaN negativeInfinity = false := by decide
@[simp] theorem sign_positive : ComparisonBodies.signBit positiveInfinity = false := by decide
@[simp] theorem sign_negative : ComparisonBodies.signBit negativeInfinity = true := by decide
@[simp] theorem key_positive :
    ComparisonBodies.orderKey positiveInfinity = Int.ofNat ComparisonBodies.infinityMagnitude := by decide
@[simp] theorem key_negative :
    ComparisonBodies.orderKey negativeInfinity = -Int.ofNat ComparisonBodies.infinityMagnitude := by decide

theorem exact_positive (x : Bits) :
    ComparisonBodies.exactEqual x positiveInfinity = nativePositive x := by
  apply Bool.eq_iff_iff.mpr
  simp only [ComparisonBodies.exactEqual, nativePositive, nativeInfinite,
    ComparisonBodies.isInfinite, Bool.and_eq_true, Bool.not_eq_true',
    decide_eq_true_eq, nan_positive, key_positive]
  simp only [ComparisonBodies.isNaN, decide_eq_false_iff_not]
  cases hs : ComparisonBodies.signBit x
  · simp only [ComparisonBodies.orderKey, hs, Bool.false_eq_true, ite_false,
      Int.ofNat_eq_natCast, Int.ofNat_inj, true_and, and_true]
    constructor
    · exact And.right
    · intro h
      exact ⟨by rw [h]; exact Nat.lt_irrefl _, h⟩
  · simp only [ComparisonBodies.orderKey, hs, ite_true,
      Int.ofNat_eq_natCast, true_and, Bool.true_eq_false, and_false]
    constructor
    · rintro ⟨_, h⟩
      have hp : (0 : Int) < (ComparisonBodies.infinityMagnitude : Int) := by decide
      have hz : (ComparisonBodies.infinityMagnitude : Int) ≤ 0 := by
        rw [← h]
        exact Int.neg_nonpos_of_nonneg (Int.natCast_nonneg _)
      exact Int.not_lt_of_ge hz hp
    · exact False.elim

theorem exact_negative (x : Bits) :
    ComparisonBodies.exactEqual x negativeInfinity = nativeNegative x := by
  apply Bool.eq_iff_iff.mpr
  simp only [ComparisonBodies.exactEqual, nativeNegative, nativeInfinite,
    ComparisonBodies.isInfinite, Bool.and_eq_true, decide_eq_true_eq,
    nan_negative, key_negative]
  simp only [ComparisonBodies.isNaN, decide_eq_false_iff_not]
  cases hs : ComparisonBodies.signBit x
  · simp only [ComparisonBodies.orderKey, hs, Bool.false_eq_true, ite_false,
      Int.ofNat_eq_natCast, true_and, and_false]
    constructor
    · rintro ⟨_, h⟩
      have hp : (0 : Int) < (ComparisonBodies.infinityMagnitude : Int) := by decide
      have hn : -(ComparisonBodies.infinityMagnitude : Int) < 0 := Int.neg_neg_of_pos hp
      rw [← h] at hn
      exact Int.not_lt_of_ge (Int.natCast_nonneg _) hn
    · exact False.elim
  · simp only [ComparisonBodies.orderKey, hs, ite_true,
      Int.ofNat_eq_natCast, true_and, and_true, Int.neg_inj, Int.ofNat_inj]
    constructor
    · exact And.right
    · intro h
      exact ⟨by rw [h]; exact Nat.lt_irrefl _, h⟩

theorem tolerant_positive (bound : Nat → Nat) (x : Bits) :
    ComparisonBodies.tolerantEqual bound x positiveInfinity = nativePositive x := by
  have hi : ComparisonBodies.isInfinite positiveInfinity = true := by decide
  simp [ComparisonBodies.tolerantEqual, hi, exact_positive]

theorem tolerant_negative (bound : Nat → Nat) (x : Bits) :
    ComparisonBodies.tolerantEqual bound x negativeInfinity = nativeNegative x := by
  have hi : ComparisonBodies.isInfinite negativeInfinity = true := by decide
  simp [ComparisonBodies.tolerantEqual, hi, exact_negative]

theorem bit_positive (x : Bits) : (x == positiveInfinity) = nativePositive x := by
  apply Bool.eq_iff_iff.mpr
  simp only [beq_iff_eq, nativePositive, nativeInfinite, ComparisonBodies.isInfinite,
    Bool.and_eq_true, Bool.not_eq_true', decide_eq_true_eq]
  constructor
  · rintro rfl
    decide
  · rintro ⟨hm, hs⟩
    apply BitVec.eq_of_toNat_eq
    have hmod : x.toNat % 9223372036854775808 = 9218868437227405312 := by
      rw [← Selection.magnitude_nat x]
      exact hm
    have hneg : Selection.negative x = false := by rw [← sign_decoded]; exact hs
    have hsign : ¬9223372036854775808 ≤ x.toNat := of_decide_eq_false hneg
    change x.toNat = 9218868437227405312
    omega

theorem bit_negative (x : Bits) : (x == negativeInfinity) = nativeNegative x := by
  apply Bool.eq_iff_iff.mpr
  simp only [beq_iff_eq, nativeNegative, nativeInfinite, ComparisonBodies.isInfinite,
    Bool.and_eq_true, decide_eq_true_eq]
  constructor
  · rintro rfl
    decide
  · rintro ⟨hm, hs⟩
    apply BitVec.eq_of_toNat_eq
    have hmod : x.toNat % 9223372036854775808 = 9218868437227405312 := by
      rw [← Selection.magnitude_nat x]
      exact hm
    have hneg : Selection.negative x = true := by rw [← sign_decoded]; exact hs
    have hsign : 9223372036854775808 ≤ x.toNat := of_decide_eq_true hneg
    have hbound := x.isLt
    change x.toNat = 18442240474082181120
    omega

theorem nan_not_infinite (x : Bits) (hn : ComparisonBodies.isNaN x = true) :
    nativeInfinite x = false := by
  have hlt : ComparisonBodies.infinityMagnitude < ComparisonBodies.magnitude x :=
    of_decide_eq_true hn
  have hne : ComparisonBodies.magnitude x ≠ ComparisonBodies.infinityMagnitude := by omega
  simp [nativeInfinite, ComparisonBodies.isInfinite, hne]

theorem positive_law (bound : Nat → Nat) (x : Bits) :
    candidatePositive bound x = nativePositive x := by
  have hiz : (ComparisonBodies.infinityMagnitude == 0) = false := by decide
  unfold candidatePositive sourceCompare
  simp only [nan_positive, Bool.or_false, magnitude_positive, hiz,
    Bool.and_false, Bool.or_false, bit_positive]
  cases hn : ComparisonBodies.isNaN x
  · cases hp : nativePositive x <;>
      cases hz : (ComparisonBodies.magnitude x == 0) <;>
      simp [hp, ComparisonBodies.compareFloat, sign_positive,
        ComparisonBodies.relationOf_equal, tolerant_positive] <;> rfl
  · have hp : nativePositive x = false := by
      simp [nativePositive, nan_not_infinite x hn]
    simp [hp, ComparisonBodies.Relation.equalBit]

theorem negative_law (bound : Nat → Nat) (x : Bits) :
    candidateNegative bound x = nativeNegative x := by
  have hiz : (ComparisonBodies.infinityMagnitude == 0) = false := by decide
  unfold candidateNegative sourceCompare
  simp only [nan_negative, Bool.or_false, magnitude_negative, hiz,
    Bool.and_false, Bool.or_false, bit_negative]
  cases hn : ComparisonBodies.isNaN x
  · cases hp : nativeNegative x <;>
      cases hz : (ComparisonBodies.magnitude x == 0) <;>
      simp [hp, ComparisonBodies.compareFloat, sign_negative,
        ComparisonBodies.relationOf_equal, tolerant_negative] <;> rfl
  · have hp : nativeNegative x = false := by
      simp [nativeNegative, nan_not_infinite x hn]
    simp [hp, ComparisonBodies.Relation.equalBit]

theorem infinite_law (bound : Nat → Nat) (x : Bits) :
    candidateInfinite bound x = nativeInfinite x := by
  rw [candidateInfinite, positive_law, negative_law]
  cases hi : nativeInfinite x <;> cases ComparisonBodies.signBit x <;>
    simp [nativePositive, nativeNegative, hi]

theorem finite_law (bound : Nat → Nat) (x : Bits) :
    candidateFinite bound x = nativeFinite x := by
  simp only [candidateFinite, nativeFinite, infinite_law]

theorem decoded_paths (bound : Nat → Nat) (x : Bits) :
    candidatePositive bound x = decodedPositive x ∧
    candidateNegative bound x = decodedNegative x ∧
    candidateInfinite bound x = decodedInfinite x ∧
    candidateFinite bound x = decodedFinite x := by
  simp only [positive_law, negative_law, infinite_law, finite_law,
    nativePositive, nativeNegative, infinite_decoded, sign_decoded,
    finite_decoded, decodedPositive, decodedNegative, and_self]

theorem list_law (bound : Nat → Nat) (xs : List Bits) :
    xs.map (candidateFinite bound) = xs.map nativeFinite := by
  exact congrArg (fun f => xs.map f) (funext (finite_law bound))

#print axioms infinite_decoded
#print axioms sign_decoded
#print axioms finite_decoded
#print axioms magnitude_positive
#print axioms magnitude_negative
#print axioms nan_positive
#print axioms nan_negative
#print axioms sign_positive
#print axioms sign_negative
#print axioms key_positive
#print axioms key_negative
#print axioms nan_not_infinite
#print axioms exact_positive
#print axioms exact_negative
#print axioms tolerant_positive
#print axioms tolerant_negative
#print axioms bit_positive
#print axioms bit_negative
#print axioms positive_law
#print axioms negative_law
#print axioms infinite_law
#print axioms finite_law
#print axioms decoded_paths
#print axioms list_law

end InfinityLaw
