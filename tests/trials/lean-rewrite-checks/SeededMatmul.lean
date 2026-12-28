import Std

/-!
Order-preserving model of `primitive-basis/matmul-seeded.mojo`:

  sumFromLeft = (plus reflex insert) of reverse of (0.0 bind append)
  pairedSum   = sumFromLeft of times
  candidate   = ((pairedSum rank 1) table) transpose

The carrier and both rounded operations are arbitrary total, pure functions.
Equality can mean equality of Float64 *bits*, the seed can be the positive-zero bit
pattern, and no associativity, commutativity, or zero-identity law is used.
Multiplication and addition remain separate calls; this is the uncontracted
native algorithm, not a fused multiply-add or a provider reduction.

`Matrix` stores a sized, row-major vector, excluding malformed storage by type.
Transpose materializes the reversed coordinates, `row` extracts rank-one cells,
`products` materializes pairwise products, and `table` supplies independent row
and column frames. `insert` is the nonempty right reduction used by Insert.monad:
it does not apply an implicit identity to a nonempty list. Its `none` sentinel
does not model Mojj's empty-insert identity/error policy; the explicit seed
proves that case unreachable in the candidate.

This verifies the model, not Mojo execution. Correspondence with the Expr
parser, hook/atop/bind/rank/table implementation, optimizer modes, transpose copy
loop, prototype evaluation for empty frames, tiled/SIMD memory effects, compiler
and binary64 operation semantics remains manual. Natural dimensions omit Int
overflow, allocation, dtype/rank guards, failure order, FP flags/traps, and
platform NaN-payload behavior. The native source's per-output ascending-k order
is modeled explicitly. Provider dispatch, compiler contraction, runtime
mutation and performance are outside this model. See the neighboring native trial and its .md for that
separate executable validation boundary.
-/
namespace SeededMatmul

variable {α β γ : Type} {m k n : Nat}

theorem rowMajor_bound {rows cols : Nat} (r : Fin rows) (c : Fin cols) :
    r.val * cols + c.val < rows * cols := by
  calc
    r.val * cols + c.val < r.val * cols + cols := Nat.add_lt_add_left c.isLt _
    _ = (r.val + 1) * cols := by simp [Nat.add_mul]
    _ ≤ rows * cols := Nat.mul_le_mul_right cols r.isLt

def flat {rows cols : Nat} (r : Fin rows) (c : Fin cols) : Fin (rows * cols) :=
  ⟨r.val * cols + c.val, rowMajor_bound r c⟩

theorem positive_columns {rows cols : Nat} (q : Fin (rows * cols)) : 0 < cols := by
  have valid := q.isLt
  cases cols with
  | zero => simp at valid
  | succ cols => omega

def siteRow {rows cols : Nat} (q : Fin (rows * cols)) : Fin rows :=
  ⟨q.val / cols, (Nat.div_lt_iff_lt_mul (positive_columns q)).2 q.isLt⟩

def siteCol {rows cols : Nat} (q : Fin (rows * cols)) : Fin cols :=
  ⟨q.val % cols, Nat.mod_lt _ (positive_columns q)⟩

theorem split_coordinates {rows cols : Nat} (r : Fin rows) (c : Fin cols) :
    siteRow (flat r c) = r ∧ siteCol (flat r c) = c := by
  have positive : 0 < cols := Nat.lt_of_le_of_lt (Nat.zero_le c.val) c.isLt
  constructor
  · apply Fin.ext
    simp [siteRow, flat, Nat.add_comm (r.val * cols),
      Nat.add_mul_div_right, positive, Nat.div_eq_of_lt c.isLt]
  · apply Fin.ext
    simp [siteCol, flat, Nat.mod_eq_of_lt c.isLt]

@[simp] theorem flat_split {rows cols : Nat} (q : Fin (rows * cols)) :
    flat (siteRow q) (siteCol q) = q := by
  apply Fin.ext
  simpa [flat, siteRow, siteCol, Nat.mul_comm, Nat.add_comm] using
    Nat.mod_add_div q.val cols

structure Matrix (α : Type) (rows cols : Nat) where
  data : Vector α (rows * cols)

namespace Matrix

def get (a : Matrix α m n) (r : Fin m) (c : Fin n) : α :=
  a.data[(flat r c).val]

def ofFn (f : Fin m → Fin n → α) : Matrix α m n :=
  ⟨Vector.ofFn fun q => f (siteRow q) (siteCol q)⟩

@[simp] theorem get_ofFn (f : Fin m → Fin n → α) (r : Fin m) (c : Fin n) :
    (ofFn f).get r c = f r c := by
  simp only [get, ofFn, Vector.getElem_ofFn]
  rw [(split_coordinates r c).1, (split_coordinates r c).2]

@[ext] theorem ext {a b : Matrix α m n}
    (same : ∀ r c, a.get r c = b.get r c) : a = b := by
  cases a with
  | mk a =>
    cases b with
    | mk b =>
      congr
      apply Vector.ext
      intro i hi
      have point := same (siteRow ⟨i, hi⟩) (siteCol ⟨i, hi⟩)
      simpa only [get, flat_split] using point

def map (f : α → β) (a : Matrix α m n) : Matrix β m n :=
  ofFn fun i j => f (a.get i j)

@[simp] theorem get_map (f : α → β) (a : Matrix α m n) (i : Fin m) (j : Fin n) :
    (a.map f).get i j = f (a.get i j) := by simp [map]

def shape (_a : Matrix α m n) : List Nat := [m, n]

theorem storage_length (a : Matrix α m n) : a.data.toList.length = m * n := by
  simp

end Matrix

def transpose (b : Matrix α k n) : Matrix α n k :=
  Matrix.ofFn fun j t => b.get t j

@[simp] theorem transpose_get (b : Matrix α k n) (j : Fin n) (t : Fin k) :
    (transpose b).get j t = b.get t j := by simp [transpose]

-- Concrete row-major destination site q reads source offset (q % k)*n + q/k.
theorem transpose_storage (b : Matrix α k n) (q : Fin (n * k)) :
    (transpose b).data[q.val] = b.get (siteCol q) (siteRow q) := by
  simp [transpose, Matrix.ofFn]

theorem transpose_source_bound (q : Fin (n * k)) :
    (q.val % k) * n + q.val / k < k * n :=
  rowMajor_bound (siteCol q) (siteRow q)

theorem transpose_shape (b : Matrix α k n) : (transpose b).shape = [n, k] := rfl

def row (a : Matrix α m k) (i : Fin m) : Vector α k :=
  Vector.ofFn fun t => a.get i t

@[simp] theorem row_get (a : Matrix α m k) (i : Fin m) (t : Fin k) :
    (row a i)[t.val] = a.get i t := by simp [row]

def products (multiply : α → β → γ) (a : Vector α k) (b : Vector β k) : List γ :=
  (a.zipWith multiply b).toList

theorem products_length (multiply : α → β → γ) (a : Vector α k) (b : Vector β k) :
    (products multiply a b).length = k := by simp [products]

theorem products_ofFn (multiply : α → β → γ) (a : Vector α k) (b : Vector β k) :
    products multiply a b = (List.finRange k).map (fun t => multiply a[t.val] b[t.val]) := by
  change (a.zipWith multiply b).toList = _
  rw [List.finRange, List.map_ofFn, ← Vector.toList_ofFn]
  congr 1
  apply Vector.ext
  intro t ht
  simp

def swapped (add : α → α → α) (x y : α) : α := add y x

def insert (op : α → α → α) : List α → Option α
  | [] => none
  | x :: xs =>
    match insert op xs with
    | none => some x
    | some y => some (op x y)

theorem insert_append_seed (op : α → α → α) (seed : α) (xs : List α) :
    insert op (xs ++ [seed]) = some (xs.foldr op seed) := by
  induction xs with
  | nil => rfl
  | cons x xs ih => simp only [List.cons_append, insert, ih, List.foldr_cons]

def seededSum (add : α → α → α) (seed : α) (xs : List α) : Option α :=
  insert (swapped add) (seed :: xs).reverse

theorem seededSum_eq_foldl (add : α → α → α) (seed : α) (xs : List α) :
    seededSum add seed xs = some (xs.foldl add seed) := by
  simp [seededSum, List.reverse_cons, insert_append_seed, swapped]

theorem seededSum_empty (add : α → α → α) (seed : α) :
    seededSum add seed [] = some seed := rfl

def pairedSum (add multiply : α → α → α) (seed : α)
    (a b : Vector α k) : Option α := seededSum add seed (products multiply a b)

-- Independent frames, unlike zip/rank agreement between the two row lists.
def table (f : Vector α k → Vector β k → γ)
    (a : Matrix α m k) (b : Matrix β n k) : Matrix γ m n :=
  Matrix.ofFn fun i j => f (row a i) (row b j)

@[simp] theorem table_get (f : Vector α k → Vector β k → γ)
    (a : Matrix α m k) (b : Matrix β n k) (i : Fin m) (j : Fin n) :
    (table f a b).get i j = f (row a i) (row b j) := by simp [table]

def candidate (add multiply : α → α → α) (positiveZero : α)
    (a : Matrix α m k) (b : Matrix α k n) : Matrix (Option α) m n :=
  table (pairedSum add multiply positiveZero) a (transpose b)

-- A direct ascending finite loop, with separately rounded multiply and add.
-- For k=0 it returns the initialized output atom without reading either input.
def nativeCell (add multiply : α → α → α) (positiveZero : α)
    (a : Matrix α m k) (b : Matrix α k n) (i : Fin m) (j : Fin n) : α :=
  Fin.foldl k (fun total t => add total (multiply (a.get i t) (b.get t j))) positiveZero

def native (add multiply : α → α → α) (positiveZero : α)
    (a : Matrix α m k) (b : Matrix α k n) : Matrix α m n :=
  Matrix.ofFn fun i j => nativeCell add multiply positiveZero a b i j

theorem candidate_cell (add multiply : α → α → α) (positiveZero : α)
    (a : Matrix α m k) (b : Matrix α k n) (i : Fin m) (j : Fin n) :
    (candidate add multiply positiveZero a b).get i j =
      some (nativeCell add multiply positiveZero a b i j) := by
  simp only [candidate, table_get, pairedSum, seededSum_eq_foldl, products_ofFn,
    List.foldl_map, nativeCell, Fin.foldl_eq_finRange_foldl]
  congr 1
  apply congrArg (fun f => (List.finRange k).foldl f positiveZero)
  funext total t
  simp

-- Whole shaped storage equality includes every dimension, including zero.
-- The some on the right also proves every candidate reduction succeeds.
theorem candidate_eq_native (add multiply : α → α → α) (positiveZero : α)
    (a : Matrix α m k) (b : Matrix α k n) :
    candidate add multiply positiveZero a b = (native add multiply positiveZero a b).map some := by
  apply Matrix.ext
  intro i j
  simpa [native] using candidate_cell add multiply positiveZero a b i j

-- One output lane of the general kernel visits consecutive half-open tiles.
-- Starting at zero with width 32 models kk and t; row/column tiling interleaves
-- independent output lanes. This is an index schedule, not a memory model.
def blocks (width : Nat) (positive : 0 < width) (start remaining : Nat) : List (List Nat) :=
  if remaining = 0 then []
  else
    let count := min width remaining
    List.range' start count :: blocks width positive (start + count) (remaining - count)
termination_by remaining
decreasing_by omega

theorem blocks_flatten (width : Nat) (positive : 0 < width) (start remaining : Nat) :
    (blocks width positive start remaining).flatten = List.range' start remaining := by
  induction remaining using Nat.strongRecOn generalizing start with
  | ind remaining ih =>
    by_cases empty : remaining = 0
    · simp [blocks, empty]
    · have smaller : remaining - min width remaining < remaining := by omega
      rw [blocks, ite_eq_right empty, List.flatten_cons, ih _ smaller]
      rw [List.range'_append_1]
      congr 1
      omega

theorem blocks_site_bound (width : Nat) (positive : 0 < width) (start remaining : Nat)
    (sites : List Nat) (present : sites ∈ blocks width positive start remaining)
    (t : Nat) (hit : t ∈ sites) : start ≤ t ∧ t < start + remaining := by
  have member : t ∈ (blocks width positive start remaining).flatten :=
    List.mem_flatten.mpr ⟨sites, present, hit⟩
  rw [blocks_flatten] at member
  obtain ⟨offset, within, equal⟩ := List.mem_range'.mp member
  simp only [Nat.one_mul] at equal
  omega

-- The source uses range(kk, min(kk + 32, k)); blocks uses a start and count.
theorem native_tile_endpoint (start count : Nat) (valid : start ≤ count) :
    start + min 32 (count - start) = min (start + 32) count := by omega

theorem finRange_values (count : Nat) :
    (List.finRange count).map Fin.val = List.range count := by
  induction count with
  | zero => rfl
  | succ count ih =>
    simp only [List.finRange_succ, List.range_succ_eq_map, List.map_cons, List.map_map]
    change 0 :: (List.finRange count).map (fun t => t.val + 1) =
      0 :: (List.range count).map Nat.succ
    rw [← ih, List.map_map]
    rfl

-- The out-of-bounds alternative makes the Nat-indexed step total. It is never
-- taken on the schedule, which is exactly range k by blocks_flatten.
def nativeStep (add multiply : α → α → α) (positiveZero : α)
    (a : Matrix α m k) (b : Matrix α k n) (i : Fin m) (j : Fin n)
    (total : α) (t : Nat) : α :=
  if valid : t < k then add total (multiply (a.get i ⟨t, valid⟩) (b.get ⟨t, valid⟩ j))
  else positiveZero

theorem nativeCell_eq_range (add multiply : α → α → α) (positiveZero : α)
    (a : Matrix α m k) (b : Matrix α k n) (i : Fin m) (j : Fin n) :
    nativeCell add multiply positiveZero a b i j =
      (List.range k).foldl (nativeStep add multiply positiveZero a b i j) positiveZero := by
  rw [nativeCell, Fin.foldl_eq_finRange_foldl, ← finRange_values k, List.foldl_map]
  apply congrArg (fun f => (List.finRange k).foldl f positiveZero)
  funext total t
  simp [nativeStep, t.isLt]

def tiledNativeCell (add multiply : α → α → α) (positiveZero : α)
    (a : Matrix α m k) (b : Matrix α k n) (i : Fin m) (j : Fin n) : α :=
  (blocks 32 (by decide) 0 k).foldl
    (fun total sites => sites.foldl (nativeStep add multiply positiveZero a b i j) total)
    positiveZero

theorem tiledNativeCell_eq_nativeCell (add multiply : α → α → α) (positiveZero : α)
    (a : Matrix α m k) (b : Matrix α k n) (i : Fin m) (j : Fin n) :
    tiledNativeCell add multiply positiveZero a b i j =
      nativeCell add multiply positiveZero a b i j := by
  rw [tiledNativeCell, ← List.foldl_flatten, blocks_flatten, nativeCell_eq_range]
  rw [List.range_eq_range']

theorem candidate_cell_eq_tiled (add multiply : α → α → α) (positiveZero : α)
    (a : Matrix α m k) (b : Matrix α k n) (i : Fin m) (j : Fin n) :
    (candidate add multiply positiveZero a b).get i j =
      some (tiledNativeCell add multiply positiveZero a b i j) := by
  rw [tiledNativeCell_eq_nativeCell, candidate_cell]

theorem result_shape_and_storage (add multiply : α → α → α) (positiveZero : α)
    (a : Matrix α m k) (b : Matrix α k n) :
    (candidate add multiply positiveZero a b).shape = [m, n] ∧
      (candidate add multiply positiveZero a b).data.toList.length = m * n := by
  exact ⟨rfl, Matrix.storage_length _⟩

theorem zero_contraction (add multiply : α → α → α) (positiveZero : α)
    (a : Matrix α m 0) (b : Matrix α 0 n) (i : Fin m) (j : Fin n) :
    (candidate add multiply positiveZero a b).get i j = some positiveZero := by
  rw [candidate_cell]
  rfl

theorem empty_rows (add multiply : α → α → α) (positiveZero : α)
    (a : Matrix α 0 k) (b : Matrix α k n) :
    (candidate add multiply positiveZero a b).shape = [0, n] ∧
      (candidate add multiply positiveZero a b).data.toList = [] := by
  exact ⟨rfl, List.eq_nil_of_length_eq_zero (by simp)⟩

theorem empty_columns (add multiply : α → α → α) (positiveZero : α)
    (a : Matrix α m k) (b : Matrix α k 0) :
    (candidate add multiply positiveZero a b).shape = [m, 0] ∧
      (candidate add multiply positiveZero a b).data.toList = [] := by
  exact ⟨rfl, List.eq_nil_of_length_eq_zero (by simp)⟩

-- Free syntax records the exact binary call tree. These witnesses require no
-- numerical model: deleting the seed, reversal, or swap changes that tree.
inductive Call where
  | zero
  | atom (index : Nat)
  | plus (left right : Call)
  deriving DecidableEq

theorem grouping_witness :
    seededSum Call.plus Call.zero [Call.atom 0, Call.atom 1, Call.atom 2] =
      some (.plus (.plus (.plus .zero (.atom 0)) (.atom 1)) (.atom 2)) ∧
    insert Call.plus [Call.atom 0, Call.atom 1, Call.atom 2] =
      some (.plus (.atom 0) (.plus (.atom 1) (.atom 2))) := by
  decide

theorem swapping_is_necessary :
    insert Call.plus (Call.zero :: [Call.atom 0, Call.atom 1]).reverse ≠
      seededSum Call.plus Call.zero [Call.atom 0, Call.atom 1] := by
  decide

theorem reversal_is_necessary :
    insert (swapped Call.plus) (Call.zero :: [Call.atom 0, Call.atom 1]) ≠
      seededSum Call.plus Call.zero [Call.atom 0, Call.atom 1] := by
  decide

-- Signed-zero addition restricted to its two zero encodings, with round to
-- nearest: only -0 + -0 is -0. This is a model of that subcase, not a proof
-- that the installed Mojo/LLVM operations implement IEEE binary64.
inductive ZeroSign where
  | positive
  | negative
  deriving DecidableEq

def zeroAdd : ZeroSign → ZeroSign → ZeroSign
  | .negative, .negative => .negative
  | _, _ => .positive

theorem positive_seed_is_necessary :
    seededSum zeroAdd .positive [.negative, .negative] = some .positive ∧
    insert (swapped zeroAdd) ([ZeroSign.negative, .negative]).reverse = some .negative ∧
    seededSum zeroAdd .positive [.negative, .negative] ≠
      insert (swapped zeroAdd) ([ZeroSign.negative, .negative]).reverse := by
  decide

end SeededMatmul

#print axioms SeededMatmul.transpose_storage
#print axioms SeededMatmul.transpose_source_bound
#print axioms SeededMatmul.seededSum_eq_foldl
#print axioms SeededMatmul.candidate_cell
#print axioms SeededMatmul.candidate_eq_native
#print axioms SeededMatmul.blocks_flatten
#print axioms SeededMatmul.blocks_site_bound
#print axioms SeededMatmul.native_tile_endpoint
#print axioms SeededMatmul.tiledNativeCell_eq_nativeCell
#print axioms SeededMatmul.candidate_cell_eq_tiled
#print axioms SeededMatmul.result_shape_and_storage
#print axioms SeededMatmul.zero_contraction
#print axioms SeededMatmul.empty_rows
#print axioms SeededMatmul.empty_columns
#print axioms SeededMatmul.grouping_witness
#print axioms SeededMatmul.swapping_is_necessary
#print axioms SeededMatmul.reversal_is_necessary
#print axioms SeededMatmul.positive_seed_is_necessary
