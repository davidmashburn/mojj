import Init

/-!
Pure model of LSB-first unsigned-magnitude reduction and the signed rotate
coordinate in `src/mojj/arrays.mojo:_rotate`. A right fold consumes the high
bits first. Each step doubles a bounded residue, adds one bit, and subtracts
the positive extent at most once. Negative direction complements a nonzero
residue. `nativeShift` models truncating signed remainder plus the native
negative-remainder correction; `wrap` models its coordinate threshold branch.

These are mathematical integers/naturals. The unsigned word bridge includes
all Int64 bit patterns. Scott/SK encodings, Mojo compilation, shape validation,
empty/scalar and monadic-reverse cases, row-major traversal, allocations and actual machine
execution are outside this proof. Source/model correspondence is inspected.
-/
namespace RotateBits

def value : List Bool → Nat
  | [] => 0
  | bit :: bits => 2 * value bits + bit.toNat

def subtractOnce (n x : Nat) : Nat := if n ≤ x then x - n else x

theorem subtractOnce_spec {n x : Nat} (_hn : 0 < n) (hx : x < 2 * n) :
    subtractOnce n x = x % n ∧ subtractOnce n x < n := by
  unfold subtractOnce
  split
  · rename_i h
    have hsub : x - n < n := by omega
    rw [Nat.mod_eq_sub_mod h, Nat.mod_eq_of_lt hsub]
    exact ⟨rfl, hsub⟩
  · rename_i h
    have hlt : x < n := by omega
    rw [Nat.mod_eq_of_lt hlt]
    exact ⟨rfl, hlt⟩

def step (n r : Nat) (bit : Bool) : Nat :=
  subtractOnce n (2 * r + bit.toNat)

theorem step_spec {n r : Nat} (hn : 0 < n) (hr : r < n) (bit : Bool) :
    step n r bit = (2 * r + bit.toNat) % n ∧ step n r bit < n := by
  apply subtractOnce_spec hn
  cases bit <;> simp <;> omega

def reduce (n : Nat) : List Bool → Nat
  | [] => 0
  | bit :: bits => step n (reduce n bits) bit

theorem reduce_spec (n : Nat) (hn : 0 < n) (bits : List Bool) :
    reduce n bits = value bits % n ∧ reduce n bits < n := by
  induction bits with
  | nil => simp [reduce, value, hn]
  | cons bit bits ih =>
    have hs := step_spec hn ih.2 bit
    constructor
    · rw [reduce, hs.1, ih.1, value, Nat.add_mod]
      rw [Nat.mul_mod_mod, ← Nat.add_mod]
    · exact hs.2

def directed (n : Nat) (negative : Bool) (r : Nat) : Nat :=
  if negative && r != 0 then n - r else r

def nativeShift (n : Nat) (count : Int) : Nat :=
  let r := count.tmod (n : Int)
  (if r < 0 then r + (n : Int) else r).toNat

theorem nativeShift_eq_emod (n : Nat) (hn : 0 < n) (count : Int) :
    nativeShift n count = (count % (n : Int)).toNat := by
  have hlo := Int.emod_nonneg count (by omega : (n : Int) ≠ 0)
  have hhi := Int.emod_lt_of_pos count (by omega : (0 : Int) < n)
  unfold nativeShift
  rw [Int.tmod_eq_emod]
  simp only [Int.natAbs_natCast]
  split <;> split <;> omega

theorem nativeShift_lt (n : Nat) (hn : 0 < n) (count : Int) :
    nativeShift n count < n := by
  rw [nativeShift_eq_emod n hn count]
  have := Int.emod_nonneg count (by omega : (n : Int) ≠ 0)
  have := Int.emod_lt_of_pos count (by omega : (0 : Int) < n)
  omega

theorem directed_eq_nativeShift (n : Nat) (hn : 0 < n) (count : Int) :
    directed n (decide (count < 0)) (count.natAbs % n) = nativeShift n count := by
  have hr := Nat.mod_lt count.natAbs hn
  by_cases neg : count < 0
  · have hc : count = -(count.natAbs : Int) :=
      Int.eq_neg_natAbs_of_nonpos (by omega)
    have rem : count.tmod (n : Int) = -((count.natAbs % n : Nat) : Int) := by
      calc
        count.tmod (n : Int) = (-(count.natAbs : Int)).tmod (n : Int) :=
          congrArg (fun z : Int => z.tmod (n : Int)) hc
        _ = _ := by rw [Int.neg_tmod, ← Int.ofNat_tmod]
    unfold nativeShift directed
    rw [rem]
    simp only [neg, decide_true, Bool.true_and, bne_iff_ne, ne_eq]
    split <;> split <;> omega
  · have hc : count = (count.natAbs : Int) :=
      Int.eq_natAbs_of_nonneg (by omega)
    have rem : count.tmod (n : Int) = ((count.natAbs % n : Nat) : Int) := by
      calc
        count.tmod (n : Int) = (count.natAbs : Int).tmod (n : Int) :=
          congrArg (fun z : Int => z.tmod (n : Int)) hc
        _ = _ := by rw [← Int.ofNat_tmod]
    unfold nativeShift directed
    rw [rem]
    simp only [neg, decide_false, Bool.false_and, Bool.false_eq_true, ↓reduceIte]
    split <;> omega

def shiftBits (n : Nat) (negative : Bool) (bits : List Bool) : Nat :=
  directed n negative (reduce n bits)

theorem shiftBits_eq_nativeShift (n : Nat) (hn : 0 < n) (count : Int)
    (bits : List Bool) (magnitude : value bits = count.natAbs) :
    shiftBits n (decide (count < 0)) bits = nativeShift n count := by
  rw [shiftBits, (reduce_spec n hn bits).1, magnitude]
  exact directed_eq_nativeShift n hn count

-- 2*r+bit fits unsigned 64 bits when a native positive Int64 extent is used.
theorem step_unsigned64_bound {n r : Nat} (fits : n ≤ 2^63 - 1)
    (hr : r < n) (bit : Bool) : 2 * r + bit.toNat < 2^64 := by
  cases bit <;> simp <;> omega

abbrev Word := BitVec 64

def lowBits (word : Word) : List Bool :=
  List.ofFn (fun i : Fin 64 => word.getLsbD i)

theorem ofBoolListLE_value (bits : List Bool) :
    (BitVec.ofBoolListLE bits).toNat = value bits := by
  induction bits with
  | nil => rfl
  | cons bit bits ih =>
    simp [BitVec.ofBoolListLE, BitVec.toNat_concat, value, ih, Nat.mul_comm,
      Nat.add_comm]

theorem lowBits_value (word : Word) : value (lowBits word) = word.toNat := by
  have word_eq : (BitVec.ofBoolListLE (lowBits word)).setWidth 64 = word := by
    apply BitVec.eq_of_getLsbD_eq_iff.mpr
    intro i hi
    simp only [BitVec.getLsbD_setWidth, BitVec.getLsbD_ofBoolListLE,
      lowBits, List.getD_eq_getElem?_getD, List.getElem?_ofFn,
      hi, decide_true, Bool.true_and, ↓reduceDIte, Option.getD_some]
  have bound : value (lowBits word) < 2^64 := by
    rw [← ofBoolListLE_value]
    simpa [lowBits] using (BitVec.ofBoolListLE (lowBits word)).isLt
  have h := congrArg BitVec.toNat word_eq
  simpa only [BitVec.toNat_setWidth, ofBoolListLE_value,
    Nat.mod_eq_of_lt bound] using h

-- Wrapping negation is read UNSIGNED, so 0x8000...000 represents magnitude 2^63.
def magnitudeWord (word : Word) : Word := if word.msb then -word else word

theorem magnitudeWord_natAbs (word : Word) :
    (magnitudeWord word).toNat = word.toInt.natAbs := by
  unfold magnitudeWord
  cases hs : word.msb
  · simp only [Bool.false_eq_true, ↓reduceIte]
    rw [BitVec.toInt_eq_toNat_of_msb hs]
    rfl
  · simp only [↓reduceIte]
    rw [BitVec.toInt_eq_neg_toNat_neg_of_msb_true hs]
    simp only [Int.natAbs_neg, Int.natAbs_natCast]

def magnitudeBits (word : Word) : List Bool := lowBits (magnitudeWord word)

theorem magnitudeBits_value (word : Word) :
    value (magnitudeBits word) = word.toInt.natAbs := by
  rw [magnitudeBits, lowBits_value, magnitudeWord_natAbs]

theorem shiftBits_word (n : Nat) (hn : 0 < n) (word : Word) :
    shiftBits n word.msb (magnitudeBits word) = nativeShift n word.toInt := by
  rw [BitVec.msb_eq_toInt]
  exact shiftBits_eq_nativeShift n hn word.toInt _ (magnitudeBits_value word)

theorem shiftBits_ofInt (n : Nat) (hn : 0 < n) (count : Int)
    (lo : -(2^63) ≤ count) (hi : count < 2^63) :
    shiftBits n (decide (count < 0)) (magnitudeBits (BitVec.ofInt 64 count)) =
      nativeShift n count := by
  have h := shiftBits_word n hn (BitVec.ofInt 64 count)
  have exactCount : (BitVec.ofInt 64 count).toInt = count :=
    BitVec.toInt_ofInt_eq_self (by decide) lo hi
  simpa only [BitVec.msb_eq_toInt, exactCount] using h

theorem intMin_magnitude :
    value (magnitudeBits (BitVec.ofInt 64 (-(2^63)))) = 2^63 := by
  rw [magnitudeBits_value]
  decide

theorem intMin_shift (n : Nat) (hn : 0 < n) :
    shiftBits n true (magnitudeBits (BitVec.ofInt 64 (-(2^63)))) =
      nativeShift n (-(2^63)) := by
  exact shiftBits_ofInt n hn (-(2^63)) (by omega) (by omega)

-- Literal arithmetic branches of the native coordinate loop.
def wrap (n shift coord : Nat) : Nat :=
  if n - shift ≤ coord then coord - (n - shift) else coord + shift

theorem wrap_spec {n shift coord : Nat} (hs : shift < n) (hc : coord < n) :
    wrap n shift coord = (coord + shift) % n ∧ wrap n shift coord < n := by
  have hn : 0 < n := by omega
  have ht : coord + shift < 2 * n := by omega
  have h := subtractOnce_spec hn ht
  have eq : wrap n shift coord = subtractOnce n (coord + shift) := by
    unfold wrap subtractOnce
    split <;> split <;> omega
  rw [eq]
  exact h

theorem coordinate_eq_emod {n coord : Nat} (hn : 0 < n) (hc : coord < n)
    (count : Int) :
    (wrap n (nativeShift n count) coord : Int) =
      ((coord : Int) + count) % (n : Int) := by
  have hnonneg := Int.emod_nonneg count (by omega : (n : Int) ≠ 0)
  have hs : (nativeShift n count : Int) = count % (n : Int) := by
    rw [nativeShift_eq_emod n hn count, Int.toNat_of_nonneg hnonneg]
  rw [(wrap_spec (nativeShift_lt n hn count) hc).1,
    Int.natCast_emod, Int.natCast_add, hs, Int.add_emod_emod]

theorem bits_coordinate_eq_native {n coord : Nat} (hn : 0 < n) (hc : coord < n)
    (count : Int) (bits : List Bool) (magnitude : value bits = count.natAbs) :
    (wrap n (shiftBits n (decide (count < 0)) bits) coord : Int) =
      ((coord : Int) + count) % (n : Int) := by
  rw [shiftBits_eq_nativeShift n hn count bits magnitude]
  exact coordinate_eq_emod hn hc count

-- Native signed correction has no overflow for positive Int64 extents.
theorem native_correction_safe {n : Nat} (hn : 0 < n) (fits : n ≤ 2^63 - 1)
    (count : Int) :
    let r := count.tmod (n : Int);
    -(2^63) ≤ r ∧ r < 2^63 ∧
      (r < 0 → 0 ≤ r + (n : Int) ∧ r + (n : Int) < 2^63) := by
  have lo := Int.lt_tmod_of_pos count (by omega : (0 : Int) < n)
  have hi := Int.tmod_lt_of_pos count (by omega : (0 : Int) < n)
  dsimp
  omega

-- The native coordinate branch never forms coord+shift when it would wrap.
theorem coordinate_add_safe {n shift coord : Nat} (fits : n ≤ 2^63 - 1)
    (hs : shift < n) (_hc : coord < n) (branch : coord < n - shift) :
    coord + shift < n ∧ coord + shift < 2^63 := by omega

def undo (n shift coord : Nat) : Nat :=
  if coord < shift then coord + (n - shift) else coord - shift

theorem undo_lt {n shift coord : Nat} (hs : shift < n) (hc : coord < n) :
    undo n shift coord < n := by
  unfold undo
  split <;> omega

theorem undo_wrap {n shift coord : Nat} (hs : shift < n) (hc : coord < n) :
    undo n shift (wrap n shift coord) = coord := by
  unfold undo wrap
  split <;> split <;> omega

theorem wrap_undo {n shift coord : Nat} (hs : shift < n) (hc : coord < n) :
    wrap n shift (undo n shift coord) = coord := by
  unfold undo wrap
  split <;> split <;> omega

-- Every axis coordinate is reached exactly once; each axis may have its own count.
def rotateAxis {n : Nat} (hn : 0 < n) (count : Int) (coord : Fin n) : Fin n :=
  ⟨wrap n (nativeShift n count) coord.val,
    (wrap_spec (nativeShift_lt n hn count) coord.isLt).2⟩

theorem rotateAxis_permutation {n : Nat} (hn : 0 < n) (count : Int) :
    (∀ a b, rotateAxis hn count a = rotateAxis hn count b → a = b) ∧
    (∀ b, ∃ a, rotateAxis hn count a = b) := by
  have hs := nativeShift_lt n hn count
  constructor
  · intro a b h
    have hv := congrArg Fin.val h
    change wrap n (nativeShift n count) a.val =
      wrap n (nativeShift n count) b.val at hv
    have hu := congrArg (undo n (nativeShift n count)) hv
    rw [undo_wrap hs a.isLt, undo_wrap hs b.isLt] at hu
    exact Fin.eq_of_val_eq hu
  · intro b
    refine ⟨⟨undo n (nativeShift n count) b.val, undo_lt hs b.isLt⟩, ?_⟩
    apply Fin.eq_of_val_eq
    exact wrap_undo hs b.isLt

end RotateBits

#print axioms RotateBits.subtractOnce_spec
#print axioms RotateBits.step_spec
#print axioms RotateBits.reduce_spec
#print axioms RotateBits.nativeShift_eq_emod
#print axioms RotateBits.nativeShift_lt
#print axioms RotateBits.directed_eq_nativeShift
#print axioms RotateBits.shiftBits_eq_nativeShift
#print axioms RotateBits.step_unsigned64_bound
#print axioms RotateBits.ofBoolListLE_value
#print axioms RotateBits.lowBits_value
#print axioms RotateBits.magnitudeWord_natAbs
#print axioms RotateBits.magnitudeBits_value
#print axioms RotateBits.shiftBits_word
#print axioms RotateBits.shiftBits_ofInt
#print axioms RotateBits.intMin_magnitude
#print axioms RotateBits.intMin_shift
#print axioms RotateBits.wrap_spec
#print axioms RotateBits.coordinate_eq_emod
#print axioms RotateBits.bits_coordinate_eq_native
#print axioms RotateBits.native_correction_safe
#print axioms RotateBits.coordinate_add_safe
#print axioms RotateBits.undo_lt
#print axioms RotateBits.undo_wrap
#print axioms RotateBits.wrap_undo
#print axioms RotateBits.rotateAxis_permutation
