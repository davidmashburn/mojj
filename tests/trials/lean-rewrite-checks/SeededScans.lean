import Std
import Init.Data.List.Scan.Lemmas

/-!
Pure lane model of the four integer definitions in
`primitive-basis/scan-reductions.mojj`:

  integerAtoms   = (plus bind 0) of ravel
  integerSum     = (numpy.add insert) of (append bind 0) of integerAtoms
  integerProduct = (numpy.multiply insert) of (append bind 1) of integerAtoms
  integerCumsum  = (integerSum prefix) of ravel
  integerCumprod = (integerProduct prefix) of ravel

The input list is the valid noun's atoms in flattened C order, including a
singleton for a scalar. `Word` models every Int64 bit pattern. Bool input is
first mapped through `boolWord`; the checked addition of zero in integerAtoms
preserves each Int64 atom and widens each Bool atom. Therefore numpy.add and
numpy.multiply act on integers here, rather than their Bool OR/AND kernels.

BindRight supplies the identity on the RIGHT of append. `insert` models the
nonempty right reduction in Insert.monad, with `none` solely as a sentinel for
the empty case. Appending the explicit seed makes that sentinel unreachable;
the native whole-array reduction is a separate left fold starting at 0 or 1.
`nonemptyPrefixes` supplies lengths 1 through n, and `leftScan` models the native
scan's first atom followed by an ascending left scan, without an output seed.

All equalities hold for arbitrary finite lanes, with no length or no-overflow
precondition. Arithmetic is modulo 2^64; signed interpretations use bmod.
Natural lengths omit runtime Int bounds and allocation failures. This proves a
pure model, not Mojo execution: parser/bind/atop dispatch, ravel order, dtype and
shape restoration, malformed storage, Prefix's empty prototype evaluation,
optimizer modes, compiler/UInt64 behavior, and memory safety remain separate
implementation obligations. Only whole-array reductions and flattened scans
on Int64 or widened Bool are covered; floats and axis overloads are outside it.
-/
namespace SeededScans

abbrev Word := BitVec 64

variable {α : Type}

def insert (op : α → α → α) : List α → Option α
  | [] => none
  | [x] => some x
  | x :: y :: xs => (insert op (y :: xs)).map (op x)

def seededRight (op : α → α → α) (seed : α) (xs : List α) : Option α :=
  insert op (xs ++ [seed])

-- No operation law is needed to connect the appended seed to foldr.
theorem insert_append_seed (op : α → α → α) (seed : α) (xs : List α) :
    seededRight op seed xs = some (xs.foldr op seed) := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    cases xs with
    | nil => rfl
    | cons y ys =>
      simpa only [seededRight, List.cons_append, insert, Option.map_some,
        List.foldr_cons] using congrArg (Option.map (op x)) ih

theorem foldl_eq_acc_foldr (op : α → α → α) (seed : α)
    (assoc : ∀ a b c, op (op a b) c = op a (op b c))
    (rightIdentity : ∀ a, op a seed = a) (xs : List α) (acc : α) :
    xs.foldl op acc = op acc (xs.foldr op seed) := by
  induction xs generalizing acc with
  | nil => exact (rightIdentity acc).symm
  | cons x xs ih =>
    simpa only [List.foldl_cons, List.foldr_cons, assoc] using ih (op acc x)

theorem seededRight_eq_foldl (op : α → α → α) (seed : α)
    (assoc : ∀ a b c, op (op a b) c = op a (op b c))
    (leftIdentity : ∀ a, op seed a = a)
    (rightIdentity : ∀ a, op a seed = a) (xs : List α) :
    seededRight op seed xs = some (xs.foldl op seed) := by
  rw [insert_append_seed, foldl_eq_acc_foldr op seed assoc rightIdentity,
    leftIdentity]

def nonemptyPrefixes (xs : List α) : List (List α) :=
  (List.range xs.length).map fun i => xs.take (i + 1)

def prefixReductions (op : α → α → α) (seed : α) (xs : List α) :
    List (Option α) :=
  (nonemptyPrefixes xs).map (seededRight op seed)

-- The implementation initializes its accumulator from the first input atom.
def leftScan (op : α → α → α) : List α → List α
  | [] => []
  | x :: xs => xs.scanl op x

theorem nonemptyPrefixes_length (xs : List α) :
    (nonemptyPrefixes xs).length = xs.length := by
  simp [nonemptyPrefixes]

theorem nonemptyPrefixes_get (xs : List α) (i : Nat) (within : i < xs.length) :
    (nonemptyPrefixes xs)[i]'(by simpa [nonemptyPrefixes_length] using within) =
      xs.take (i + 1) := by
  simp [nonemptyPrefixes]

theorem prefix_length (xs : List α) (i : Nat) (within : i < xs.length) :
    ((nonemptyPrefixes xs)[i]'(by simpa [nonemptyPrefixes_length] using within)).length =
      i + 1 := by
  rw [nonemptyPrefixes_get xs i within]
  simp only [List.length_take]
  omega

theorem prefixReductions_length (op : α → α → α) (seed : α) (xs : List α) :
    (prefixReductions op seed xs).length = xs.length := by
  simp [prefixReductions, nonemptyPrefixes_length]

theorem leftScan_length (op : α → α → α) (xs : List α) :
    (leftScan op xs).length = xs.length := by
  cases xs <;> simp [leftScan]

theorem leftScan_eq_scanl_tail (op : α → α → α) (seed : α)
    (leftIdentity : ∀ a, op seed a = a) (xs : List α) :
    leftScan op xs = (xs.scanl op seed).tail := by
  cases xs <;> simp [leftScan, leftIdentity]

theorem leftScan_get (op : α → α → α) (seed : α)
    (leftIdentity : ∀ a, op seed a = a)
    (xs : List α) (i : Nat) (within : i < xs.length) :
    (leftScan op xs)[i]'(by simpa [leftScan_length] using within) =
      (xs.take (i + 1)).foldl op seed := by
  simpa only [leftScan_eq_scanl_tail op seed leftIdentity, List.getElem_tail] using
    (List.getElem_scanl (f := op) (a := seed) (l := xs) (i := i + 1) (by
      simp only [List.length_scanl]
      omega))

theorem prefixReductions_eq_leftScan (op : α → α → α) (seed : α)
    (assoc : ∀ a b c, op (op a b) c = op a (op b c))
    (leftIdentity : ∀ a, op seed a = a)
    (rightIdentity : ∀ a, op a seed = a) (xs : List α) :
    prefixReductions op seed xs = (leftScan op xs).map some := by
  apply List.ext_getElem
  · simp [prefixReductions_length, leftScan_length]
  · intro i before after
    have within : i < xs.length := by
      simpa only [prefixReductions_length] using before
    simp only [prefixReductions, nonemptyPrefixes, List.map_map,
      List.getElem_map, List.getElem_range, Function.comp_apply]
    rw [seededRight_eq_foldl op seed assoc leftIdentity rightIdentity]
    congr 1
    exact (leftScan_get op seed leftIdentity xs i within).symm

def boolWord (b : Bool) : Word := BitVec.ofNat 64 b.toNat

def integerAtoms (xs : List Word) : List Word := xs.map (· + 0)

theorem integerAtoms_eq (xs : List Word) : integerAtoms xs = xs := by
  simp [integerAtoms]

theorem boolWord_values (b : Bool) :
    boolWord b = (if b then (1 : Word) else 0) ∧
      (boolWord b).toInt = (b.toNat : Int) := by
  cases b <;> decide

theorem widened_bool_atoms (xs : List Bool) :
    integerAtoms (xs.map boolWord) = xs.map (fun b => if b then 1 else 0) := by
  rw [integerAtoms_eq]
  apply List.map_congr_left
  intro b _
  exact (boolWord_values b).1

def integerSum (xs : List Word) : Option Word :=
  seededRight (· + ·) 0 (integerAtoms xs)

def integerProduct (xs : List Word) : Option Word :=
  seededRight (· * ·) 1 (integerAtoms xs)

def integerCumsum (xs : List Word) : List (Option Word) :=
  (nonemptyPrefixes xs).map integerSum

def integerCumprod (xs : List Word) : List (Option Word) :=
  (nonemptyPrefixes xs).map integerProduct

def numpySum (xs : List Word) : Word := xs.foldl (· + ·) 0

def numpyProduct (xs : List Word) : Word := xs.foldl (· * ·) 1

def numpyCumsum (xs : List Word) : List Word := leftScan (· + ·) xs

def numpyCumprod (xs : List Word) : List Word := leftScan (· * ·) xs

theorem integerSum_eq_numpySum (xs : List Word) :
    integerSum xs = some (numpySum xs) := by
  simpa only [integerSum, integerAtoms_eq, numpySum] using
    seededRight_eq_foldl (fun a b : Word => a + b) 0
      BitVec.add_assoc BitVec.zero_add BitVec.add_zero xs

theorem integerProduct_eq_numpyProduct (xs : List Word) :
    integerProduct xs = some (numpyProduct xs) := by
  simpa only [integerProduct, integerAtoms_eq, numpyProduct] using
    seededRight_eq_foldl (fun a b : Word => a * b) 1
      BitVec.mul_assoc BitVec.one_mul BitVec.mul_one xs

theorem integerCumsum_eq_numpyCumsum (xs : List Word) :
    integerCumsum xs = (numpyCumsum xs).map some := by
  have atoms : integerSum = seededRight (fun a b : Word => a + b) 0 := by
    funext ys
    simp only [integerSum, integerAtoms_eq]
  simpa only [integerCumsum, atoms, prefixReductions, numpyCumsum] using
    prefixReductions_eq_leftScan (fun a b : Word => a + b) 0
      BitVec.add_assoc BitVec.zero_add BitVec.add_zero xs

theorem integerCumprod_eq_numpyCumprod (xs : List Word) :
    integerCumprod xs = (numpyCumprod xs).map some := by
  have atoms : integerProduct = seededRight (fun a b : Word => a * b) 1 := by
    funext ys
    simp only [integerProduct, integerAtoms_eq]
  simpa only [integerCumprod, atoms, prefixReductions, numpyCumprod] using
    prefixReductions_eq_leftScan (fun a b : Word => a * b) 1
      BitVec.mul_assoc BitVec.one_mul BitVec.mul_one xs

theorem cumulative_lengths (xs : List Word) :
    (integerCumsum xs).length = xs.length ∧
    (integerCumprod xs).length = xs.length ∧
    (numpyCumsum xs).length = xs.length ∧
    (numpyCumprod xs).length = xs.length := by
  simp [integerCumsum, integerCumprod, nonemptyPrefixes_length,
    numpyCumsum, numpyCumprod, leftScan_length]

theorem empty_identities :
    integerSum [] = some 0 ∧ integerProduct [] = some 1 ∧
    integerCumsum [] = [] ∧ integerCumprod [] = [] ∧
    numpySum [] = 0 ∧ numpyProduct [] = 1 ∧
    numpyCumsum [] = [] ∧ numpyCumprod [] = [] := by
  decide

theorem singleton_identities (x : Word) :
    integerSum [x] = some x ∧ integerProduct [x] = some x ∧
    integerCumsum [x] = [some x] ∧ integerCumprod [x] = [some x] := by
  simp [integerSum_eq_numpySum, integerProduct_eq_numpyProduct,
    integerCumsum_eq_numpyCumsum, integerCumprod_eq_numpyCumprod,
    numpySum, numpyProduct, numpyCumsum, numpyCumprod, leftScan]

-- Bool lanes are widened before all four integer operations, including empty
-- Bool lanes. No bound is required for these modular/native equalities.
theorem widened_bool_reductions (xs : List Bool) :
    integerSum (xs.map boolWord) = some (numpySum (xs.map boolWord)) ∧
    integerProduct (xs.map boolWord) = some (numpyProduct (xs.map boolWord)) ∧
    integerCumsum (xs.map boolWord) = (numpyCumsum (xs.map boolWord)).map some ∧
    integerCumprod (xs.map boolWord) = (numpyCumprod (xs.map boolWord)).map some :=
  ⟨integerSum_eq_numpySum _, integerProduct_eq_numpyProduct _,
    integerCumsum_eq_numpyCumsum _, integerCumprod_eq_numpyCumprod _⟩

theorem foldl_add_spec (xs : List Word) (acc : Word) :
    xs.foldl (· + ·) acc =
      BitVec.ofInt 64 (acc.toInt + (xs.map BitVec.toInt).sum) := by
  induction xs generalizing acc with
  | nil => simp
  | cons x xs ih =>
    simp only [List.foldl_cons, List.map_cons, List.sum_cons]
    rw [ih]
    simp only [BitVec.ofInt_add, BitVec.ofInt_toInt, BitVec.add_assoc]

theorem foldl_multiply_spec (xs : List Word) (acc : Word) :
    xs.foldl (· * ·) acc =
      BitVec.ofInt 64 (acc.toInt * (xs.map BitVec.toInt).prod) := by
  induction xs generalizing acc with
  | nil => simp
  | cons x xs ih =>
    simp only [List.foldl_cons, List.map_cons, List.prod_cons]
    rw [ih]
    simp only [BitVec.ofInt_mul, BitVec.ofInt_toInt, BitVec.mul_assoc]

theorem native_signed_reductions (xs : List Word) :
    (numpySum xs).toInt = ((xs.map BitVec.toInt).sum).bmod (2^64) ∧
    (numpyProduct xs).toInt = ((xs.map BitVec.toInt).prod).bmod (2^64) := by
  constructor
  · simp [numpySum, foldl_add_spec, BitVec.toInt_ofInt]
  · simp [numpyProduct, foldl_multiply_spec, BitVec.toInt_ofInt]

end SeededScans

#print axioms SeededScans.insert_append_seed
#print axioms SeededScans.seededRight_eq_foldl
#print axioms SeededScans.prefix_length
#print axioms SeededScans.leftScan_get
#print axioms SeededScans.prefixReductions_eq_leftScan
#print axioms SeededScans.integerAtoms_eq
#print axioms SeededScans.boolWord_values
#print axioms SeededScans.widened_bool_atoms
#print axioms SeededScans.integerSum_eq_numpySum
#print axioms SeededScans.integerProduct_eq_numpyProduct
#print axioms SeededScans.integerCumsum_eq_numpyCumsum
#print axioms SeededScans.integerCumprod_eq_numpyCumprod
#print axioms SeededScans.cumulative_lengths
#print axioms SeededScans.empty_identities
#print axioms SeededScans.singleton_identities
#print axioms SeededScans.widened_bool_reductions
#print axioms SeededScans.native_signed_reductions
