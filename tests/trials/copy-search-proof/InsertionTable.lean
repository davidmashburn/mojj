import Insertion

/-!
The Int64 phrase `(plus insert) of (plus bind 0) of (less insert)`.

`Frame` represents validated dense storage: the dimensions are nonnegative,
and there is exactly one atom for every flat position in their product.
The empty dimension list represents a scalar (one atom); any zero dimension
represents an empty frame. The left argument is a vector of signed Int64s.
The outer table has shape `x.length :: keys.shape` and row-major storage.

The right fold below follows Insert.monad, including its zero-row identity
and its one-row return without an addition. Promotion happens before either
case, so even a singleton result has Int64 atoms. The binary loop uses signed
Int64 bounds and midpoint arithmetic. Its finite fuel is justified by the
existing partition proof, rather than assumed termination.

This is a mathematical model, not a verification of the Mojo translation,
parser, compiler, allocator, byte limits, or physical List implementation.
`InputGuard` records the representable lengths and the product/adjacent-order
checks of strings.mojo:_insertion_input. No subtraction of input values is
used. Native dimensions must additionally be representable as Int; the
theorems do not need an extra bound on individual dimensions.
-/
namespace InsertionTable

abbrev limit : Nat := 2^63
abbrev word := Int64.ofNat

structure Frame (α : Type) where
  shape : List Nat
  data : Fin shape.prod → α

abbrev Frame.size (a : Frame α) : Nat := a.shape.prod

/-- A total extension for writing loops; proofs only observe valid reads. -/
def Frame.read (a : Frame α) (fallback : α) (i : Nat) : α :=
  if h : i < a.size then a.data ⟨i, h⟩ else fallback

theorem Frame.read_valid (a : Frame α) (fallback : α) (i : Nat) (hi : i < a.size) :
    a.read fallback i = a.data ⟨i, hi⟩ := by
  simp only [Frame.read, hi, dite_eq_left]

def Frame.map (f : α → β) (a : Frame α) : Frame β :=
  ⟨a.shape, fun i => f (a.data i)⟩

def vectorAt (x : List Int64) (i : Nat) : Int64 := x[i]?.getD 0

theorem vectorAt_valid (x : List Int64) (i : Nat) (hi : i < x.length) :
    vectorAt x i = x[i] := by
  simp only [vectorAt, List.getElem?_eq_getElem hi, Option.getD_some]

def less64 (a b : Int64) : Bool := decide (a < b)

theorem less64_eq (a b : Int64) :
    less64 a b = Insertion.intLess a.toInt b.toInt := by
  simp only [less64, Insertion.intLess, Int64.lt_iff_toInt_lt]

def outerLess (x : List Int64) (keys : Frame Int64) : Frame Bool :=
  ⟨x.length :: keys.shape, fun p =>
    less64 (vectorAt x (p.val / keys.size)) (keys.read 0 (p.val % keys.size))⟩

/-- Adding the literal zero is Int64 promotion, independently of row count. -/
def bindZero (a : Frame Bool) : Frame Int64 :=
  a.map (fun b => word b.toNat + 0)

theorem bindZero_at (a : Frame Bool) (i : Fin a.size) :
    (bindZero a).data i = word (a.data i).toNat := by
  simp [bindZero, Frame.map]

theorem offset_lt {rows width i j : Nat} (hi : i < rows) (hj : j < width) :
    i * width + j < rows * width := by
  have first := Nat.add_lt_add_left hj (i * width)
  have last := Nat.mul_le_mul_right width (Nat.succ_le_of_lt hi)
  rw [Nat.succ_mul] at last
  omega

theorem offset_coordinates {rows width p : Nat} (hp : p < rows * width) :
    p / width < rows ∧ p % width < width := by
  have nonzero : width ≠ 0 := by
    intro h
    simp [h] at hp
  have positive : 0 < width := Nat.pos_of_ne_zero nonzero
  exact ⟨(Nat.div_lt_iff_lt_mul positive).mpr hp, Nat.mod_lt _ positive⟩

/-- The total extensions in outerLess never supply fallback atoms. -/
theorem outer_reads_valid (x : List Int64) (keys : Frame Int64)
    (p : Fin (x.length * keys.size)) :
    p.val / keys.size < x.length ∧ p.val % keys.size < keys.size := by
  exact offset_coordinates p.isLt

/-- Every observed cell is the comparison of the intended row and key. -/
theorem outerLess_at (x : List Int64) (keys : Frame Int64)
    (i j : Nat) (hi : i < x.length) (hj : j < keys.size) :
    (outerLess x keys).read false (i * keys.size + j) =
      less64 (vectorAt x i) (keys.read 0 j) := by
  have hp := offset_lt hi hj
  have positive : 0 < keys.size := by omega
  have quotient : (i * keys.size + j) / keys.size = i := by
    rw [Nat.add_comm, Nat.add_mul_div_right _ _ positive, Nat.div_eq_of_lt hj]
    omega
  have remainder : (i * keys.size + j) % keys.size = j := by
    simp [Nat.add_mod, Nat.mod_eq_of_lt hj]
  simp only [Frame.read, outerLess, Frame.size, List.prod_cons] at hp ⊢
  simp only [hp, dite_eq_left, quotient, remainder]

theorem promoted_at (x : List Int64) (keys : Frame Int64)
    (i j : Nat) (hi : i < x.length) (hj : j < keys.size) :
    (bindZero (outerLess x keys)).read 0 (i * keys.size + j) =
      word (less64 (vectorAt x i) (keys.read 0 j)).toNat := by
  have hp := offset_lt hi hj
  have cell := outerLess_at x keys i j hi hj
  simp only [Frame.read, outerLess, Frame.size, List.prod_cons] at cell
  simp only [Frame.read, bindZero, Frame.map, outerLess, Frame.size, List.prod_cons]
  simp only [hp, dite_eq_left] at cell ⊢
  rw [cell]
  simp

/-- The implementation's right fold, with a separate singleton case. -/
def rightSum (flat : Nat → Int64) (width column start : Nat) : Nat → Int64
  | 0 => 0
  | n + 1 =>
    if n = 0 then flat (start * width + column)
    else flat (start * width + column) + rightSum flat width column (start + 1) n

def recipe (x : List Int64) (keys : Frame Int64) : Frame Int64 :=
  ⟨keys.shape, fun j =>
    rightSum (bindZero (outerLess x keys) |>.read 0) keys.size j.val 0 x.length⟩

private theorem exact_word {n : Nat} (h : n < 2^63) :
    (word n).toInt = (n : Int) := Int64.toInt_ofNat_of_lt h

private theorem exact_add {a b : Nat} (h : a + b < limit) :
    word a + word b = word (a + b) := by
  change a + b < 2^63 at h
  apply Int64.toInt_inj.mp
  rw [Int64.toInt_add, exact_word (n := a) (by omega), exact_word (n := b) (by omega),
      exact_word h, Int.bmod_eq_of_le (by omega) (by omega)]
  omega

/-- Every intermediate fold is an exact sum bounded by its suffix length. -/
theorem rightSum_exact (before : Nat → Bool) (flat : Nat → Int64)
    (width column start n : Nat) (bound : n < limit)
    (cells : ∀ i, start ≤ i → i < start + n →
      flat (i * width + column) = word (before i).toNat) :
    rightSum flat width column start n = word (Insertion.count before start n) := by
  induction n generalizing start with
  | zero => rfl
  | succ n ih =>
    rw [rightSum]
    by_cases last : n = 0
    · subst n
      simp only [↓reduceIte, cells start (by omega) (by omega), Insertion.count,
        Nat.add_zero]
    · rw [ite_eq_right last, cells start (by omega) (by omega)]
      rw [ih (start + 1) (by omega) (fun i lo hi => cells i (by omega) (by omega))]
      have fits := Nat.lt_of_le_of_lt (Insertion.count_le before start (n + 1)) bound
      rw [Insertion.count] at fits ⊢
      exact exact_add fits

theorem recipe_suffix_exact (x : List Int64) (keys : Frame Int64)
    (j start n : Nat) (hj : j < keys.size) (inside : start + n ≤ x.length)
    (size : x.length < limit) :
    let before := fun i => less64 (vectorAt x i) (keys.read 0 j)
    let result := rightSum (bindZero (outerLess x keys) |>.read 0) keys.size j start n
    result.toInt = (Insertion.count before start n : Int) ∧
      0 ≤ result.toInt ∧ result.toInt ≤ (n : Int) := by
  dsimp
  rw [rightSum_exact _ _ _ _ _ _ (by omega)
    (fun i lo hi => promoted_at x keys i j (by omega) hj)]
  have count_bound := Insertion.count_le
    (fun i => less64 (vectorAt x i) (keys.read 0 j)) start n
  have count_fits :
      Insertion.count (fun i => less64 (vectorAt x i) (keys.read 0 j)) start n < limit :=
    by omega
  rw [exact_word count_fits]
  omega

structure InputGuard (x : List Int64) (keys : Frame Int64) : Prop where
  rows_fit : x.length < limit
  keys_fit : keys.size < limit
  table_shape : keys.size = 0 ∨ x.length ≤ (limit - 1) / keys.size
  ascending : ∀ i, i + 1 < x.length → ¬vectorAt x (i + 1) < vectorAt x i

theorem table_size_fits (x : List Int64) (keys : Frame Int64)
    (guard : InputGuard x keys) : x.length * keys.size < limit := by
  rcases guard.table_shape with empty | fits
  · simp [empty, limit]
  · have : x.length * keys.size ≤ limit - 1 := Nat.mul_le_of_le_div _ _ _ fits
    have : 0 < limit := by decide
    omega

/-- Even a row start one past the final row is representable. -/
theorem offsets_fit (x : List Int64) (keys : Frame Int64)
    (guard : InputGuard x keys) (i : Nat) (hi : i ≤ x.length) :
    (word (i * keys.size)).toInt = (i * keys.size : Nat) := by
  apply exact_word
  exact Nat.lt_of_le_of_lt (Nat.mul_le_mul_right _ hi) (table_size_fits x keys guard)

theorem cell_offset_fits (x : List Int64) (keys : Frame Int64)
    (guard : InputGuard x keys) (i j : Nat) (hi : i < x.length) (hj : j < keys.size) :
    (word (i * keys.size + j)).toInt = (i * keys.size + j : Nat) := by
  exact exact_word (Nat.lt_trans (offset_lt hi hj) (table_size_fits x keys guard))

/-- The LEFT branch of numpy_searchsorted._bound, with structural fuel. -/
def lowerBoundI64 (before : Nat → Bool) : Nat → Int64 → Int64 → Int64
  | 0, lower, _ => lower
  | fuel + 1, lower, upper =>
    if lower < upper then
      let middle := lower + (upper - lower) / 2
      if before middle.toInt.toNat then lowerBoundI64 before fuel (middle + 1) upper
      else lowerBoundI64 before fuel lower middle
    else lower

private theorem exact_sub {a b : Nat} (h : b ≤ a) (bound : a < limit) :
    word a - word b = word (a - b) := by
  change a < 2^63 at bound
  apply Int64.toInt_inj.mp
  rw [Int64.toInt_sub, exact_word bound, exact_word (n := b) (by omega),
      exact_word (n := a - b) (by omega), Int.bmod_eq_of_le (by omega) (by omega)]
  omega

private theorem exact_half {n : Nat} (h : n < limit) : word n / 2 = word (n / 2) := by
  change n < 2^63 at h
  apply Int64.toInt_inj.mp
  rw [Int64.toInt_div, exact_word h, exact_word (n := n / 2) (by omega)]
  change ((n : Int).tdiv (↑(2 : Nat))).bmod (2^64) = _
  rw [← Int.ofNat_tdiv, Int.bmod_eq_of_le (by omega) (by omega)]

private theorem exact_lt {a b : Nat} (ha : a < limit) (hb : b < limit) :
    word a < word b ↔ a < b := by
  rw [Int64.lt_iff_toInt_lt, exact_word ha, exact_word hb]
  omega

/-- Signed subtraction, division, midpoint and increment cannot wrap. -/
theorem lowerBoundI64_exact (before : Nat → Bool) (fuel lower upper : Nat)
    (ordered : lower ≤ upper) (fits : upper < limit) :
    lowerBoundI64 before fuel (word lower) (word upper) =
      word (CopySearch.search (fun i => (!before i).toNat) 0 fuel lower upper) := by
  induction fuel generalizing lower upper with
  | zero => rfl
  | succ fuel ih =>
    simp only [lowerBoundI64, CopySearch.search,
      exact_lt (a := lower) (b := upper) (by omega) fits]
    by_cases active : lower < upper
    · rw [ite_eq_left active, ite_eq_left active]
      let middle := lower + (upper - lower) / 2
      have left : lower ≤ middle := by dsimp [middle]; omega
      have right : middle < upper := by dsimp [middle]; omega
      have bound : middle < limit := by omega
      rw [exact_sub ordered fits, exact_half (by omega), exact_add bound,
        exact_word bound, Int.toNat_natCast]
      change (if before middle then
        lowerBoundI64 before fuel (word middle + 1) (word upper)
        else lowerBoundI64 before fuel (word lower) (word middle)) =
        word (if (!before middle).toNat ≤ 0 then
          CopySearch.search (fun i => (!before i).toNat) 0 fuel (middle + 1) upper
          else CopySearch.search (fun i => (!before i).toNat) 0 fuel lower middle)
      have increment : word middle + 1 = word (middle + 1) := by
        change word middle + word 1 = word (middle + 1)
        exact exact_add (by omega)
      cases before middle <;> simp only [Bool.not_false, Bool.not_true,
        Bool.toNat_false, Bool.toNat_true, Nat.le_refl, Nat.reduceLeDiff,
        Bool.false_eq_true, ↓reduceIte]
      · exact ih lower middle left (by omega)
      · rw [increment]
        exact ih (middle + 1) upper (by omega) fits
    · simp only [ite_eq_right active]

def nativeLeft (x : List Int64) (keys : Frame Int64) : Frame Int64 :=
  ⟨keys.shape, fun j =>
    lowerBoundI64 (fun i => less64 (vectorAt x i) (keys.data j)) x.length 0 (word x.length)⟩

theorem recipe_eq_nativeLeft (x : List Int64) (keys : Frame Int64)
    (guard : InputGuard x keys) : recipe x keys = nativeLeft x keys := by
  change Frame.mk keys.shape _ = Frame.mk keys.shape _
  apply congrArg (Frame.mk keys.shape)
  funext j
  have key_read : keys.read 0 j.val = keys.data j := by simp [Frame.read, j.isLt]
  rw [rightSum_exact _ _ _ _ _ _ guard.rows_fit
    (fun i _ hi => promoted_at x keys i j.val (by omega) j.isLt)]
  have binary := lowerBoundI64_exact
    (fun i => less64 (vectorAt x i) (keys.data j)) x.length 0 x.length
    (by omega) guard.rows_fit
  change lowerBoundI64 _ _ 0 _ = _ at binary
  rw [binary]
  have sorted : Insertion.Ascending Insertion.intLess
      (fun i => (vectorAt x i).toInt) x.length := by
    intro i hi
    simpa only [Insertion.intLess, decide_eq_true_eq, ← Int64.lt_iff_toInt_lt]
      using guard.ascending i hi
  simp only [key_read, less64_eq]
  exact congrArg word (Insertion.int_search_eq_count
    (fun i => (vectorAt x i).toInt) x.length sorted (keys.data j).toInt).symm

theorem empty_rows (keys : Frame Int64) :
    recipe [] keys = keys.map (fun _ => (0 : Int64)) := by
  rfl

theorem singleton_row (value : Int64) (keys : Frame Int64) :
    recipe [value] keys = keys.map (fun key => word (less64 value key).toNat) := by
  change Frame.mk keys.shape _ = Frame.mk keys.shape _
  apply congrArg (Frame.mk keys.shape)
  funext j
  change rightSum _ _ _ _ 1 = _
  simp only [rightSum, ↓reduceIte, Nat.zero_mul, Nat.zero_add]
  simpa only [Nat.zero_mul, Nat.zero_add, vectorAt, List.getElem?_cons_zero,
    Option.getD_some, Frame.read, j.isLt, dite_eq_left] using
    promoted_at [value] keys 0 j.val (by simp) j.isLt

/-- Zero key atoms means zero result atoms, independently of sortedness. -/
theorem empty_keys (x : List Int64) (keys : Frame Int64) (empty : keys.size = 0) :
    recipe x keys = nativeLeft x keys := by
  change Frame.mk keys.shape _ = Frame.mk keys.shape _
  apply congrArg (Frame.mk keys.shape)
  funext j
  have := j.isLt
  change j.val < keys.size at this
  omega

#print axioms outerLess_at
#print axioms outer_reads_valid
#print axioms promoted_at
#print axioms rightSum_exact
#print axioms recipe_suffix_exact
#print axioms table_size_fits
#print axioms offsets_fit
#print axioms cell_offset_fits
#print axioms lowerBoundI64_exact
#print axioms recipe_eq_nativeLeft
#print axioms empty_rows
#print axioms singleton_row
#print axioms empty_keys

end InsertionTable
