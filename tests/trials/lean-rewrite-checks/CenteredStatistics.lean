import PairwiseSum

/-!
Whole-input mean and population variance for nonempty arrays.
The carrier can include every Float64 bit pattern. Arithmetic is
deterministic and may round at every operation. Equal trees preserve
dependencies without prescribing when a source reader visits each atom.

The model assumes the same ordered input, full atom count, and separately
rounded square in both paths. It does not check Mojo code generation,
exception flags, NaN handling, or the implementation of noun operations.
-/
namespace CenteredStatistics

open PairwiseSum

structure Arithmetic (A : Type) where
  add : A → A → A
  zero : Zero → A
  subtract : A → A → A
  roundedProduct : A → A → A
  materialSquare : A → A
  divide : A → A → A
  encodeCount : Nat → A
  emptyMean : A

def sumValues (ar : Arithmetic A) (xs : List A) (fallback : A) : A :=
  (wholeTree xs.length).eval ar.add ar.zero (read xs fallback)

-- `tally of ravel` gives the full C-order atom count.
def ratioMean (ar : Arithmetic A) (xs : List A) (fallback : A) : A :=
  ar.divide (sumValues ar xs fallback) (ar.encodeCount xs.length)

def nativeMean (ar : Arithmetic A) (xs : List A) (fallback : A) : A :=
  if xs.length = 0 then ar.emptyMean else ratioMean ar xs fallback

theorem nonempty_mean (ar : Arithmetic A) (xs : List A) (fallback : A)
    (nonempty : 0 < xs.length) :
    nativeMean ar xs fallback = ratioMean ar xs fallback := by
  simp only [nativeMean, Nat.ne_of_gt nonempty, ↓reduceIte]

def centered (ar : Arithmetic A) (mean x : A) : A :=
  let deviation := ar.subtract x mean
  ar.roundedProduct deviation deviation

def materializedCentered (ar : Arithmetic A) (mean : A) (xs : List A) : List A :=
  (xs.map (fun x => ar.subtract x mean)).map ar.materialSquare

theorem materialized_centered (ar : Arithmetic A)
    (squareCompatible : ∀ d, ar.materialSquare d = ar.roundedProduct d d)
    (mean : A) (xs : List A) :
    materializedCentered ar mean xs = xs.map (centered ar mean) := by
  simp only [materializedCentered, List.map_map, Function.comp_def]
  congr 1
  funext x
  exact squareCompatible (ar.subtract x mean)

theorem centered_same_tree (ar : Arithmetic A)
    (squareCompatible : ∀ d, ar.materialSquare d = ar.roundedProduct d d)
    (mean : A) (xs : List A) (fallback material : A) :
    (wholeTree xs.length).map (fun i => centered ar mean (read xs fallback i)) =
      (wholeTree (materializedCentered ar mean xs).length).map
        (read (materializedCentered ar mean xs) material) := by
  rw [materialized_centered ar squareCompatible]
  exact materialized_tree (centered ar mean) xs fallback material

-- A ddof=0 transcription of `_finish`'s signed-Int guard, before Float64 cast.
def defaultDivisor (maxInt extent : Nat) : Nat :=
  if (0 : Int) < (extent : Int) ∧ (0 : Int) ≥ (extent : Int) - (maxInt : Int)
    then extent else 0

theorem default_divisor (maxInt extent : Nat) (nonempty : 0 < extent)
    (bounded : extent ≤ maxInt) : defaultDivisor maxInt extent = extent := by
  have guard : (0 : Int) < (extent : Int) ∧
      (0 : Int) ≥ (extent : Int) - (maxInt : Int) := by omega
  exact ite_eq_left guard

def nativeVariance (ar : Arithmetic A) (maxInt : Nat)
    (xs : List A) (fallback : A) : A :=
  let mean := ratioMean ar xs fallback
  let squaredSum := (wholeTree xs.length).eval ar.add ar.zero
    (fun i => centered ar mean (read xs fallback i))
  ar.divide squaredSum (ar.encodeCount (defaultDivisor maxInt xs.length))

def phraseVariance (ar : Arithmetic A) (xs : List A) (fallback material : A) : A :=
  let mean := nativeMean ar xs fallback
  let squared := materializedCentered ar mean xs
  nativeMean ar squared material

theorem nonempty_variance (ar : Arithmetic A) (maxInt : Nat)
    (squareCompatible : ∀ d, ar.materialSquare d = ar.roundedProduct d d)
    (xs : List A) (fallback material : A) (nonempty : 0 < xs.length)
    (bounded : xs.length ≤ maxInt) :
    nativeVariance ar maxInt xs fallback = phraseVariance ar xs fallback material := by
  unfold phraseVariance
  rw [nonempty_mean ar xs fallback nonempty]
  dsimp only
  rw [materialized_centered ar squareCompatible]
  have hmapped : 0 < (xs.map (centered ar (ratioMean ar xs fallback))).length := by
    simpa only [List.length_map] using nonempty
  rw [nonempty_mean ar _ _ hmapped]
  unfold ratioMean sumValues
  rw [materialized_sum _ _ _ _ fallback material, List.length_map]
  simp only [nativeVariance, default_divisor maxInt xs.length nonempty bounded, ratioMean, sumValues]

-- The scalar fast path's extra division needs an operation law of its own.
theorem scalar_mean_if_divide_one (ar : Arithmetic A)
    (divideOne : ∀ x, ar.divide x (ar.encodeCount 1) = x) (x : A) :
    ar.add (ar.zero .positive) x =
      ar.divide (ar.add (ar.zero .positive) x) (ar.encodeCount 1) := by
  exact (divideOne _).symm

-- An inhabited, explicitly nonassociative instance checks the theorem's scope.
def nonAssociativeArithmetic : Arithmetic Nat where
  add a b := 2 * a + b + 1
  zero z := match z with | .positive => 0 | .negative => 17
  subtract x mean := x + 2 * mean
  roundedProduct x y := 3 * x + y
  materialSquare x := 3 * x + x
  divide x count := 3 * x + count + 1
  encodeCount n := n
  emptyMean := 99

example : nonAssociativeArithmetic.add (nonAssociativeArithmetic.add 1 2) 3 ≠
    nonAssociativeArithmetic.add 1 (nonAssociativeArithmetic.add 2 3) := by decide

example : nativeVariance nonAssociativeArithmetic 128 [1, 2, 5] 0 =
    phraseVariance nonAssociativeArithmetic [1, 2, 5] 0 17 := by
  apply nonempty_variance
  · intro d; rfl
  · decide
  · decide

-- Unconditional scalar extension would already fail in this abstract model.
example : nonAssociativeArithmetic.add (nonAssociativeArithmetic.zero .positive) 0 ≠
    nonAssociativeArithmetic.divide
      (nonAssociativeArithmetic.add (nonAssociativeArithmetic.zero .positive) 0)
      (nonAssociativeArithmetic.encodeCount 1) := by decide

end CenteredStatistics

#print axioms CenteredStatistics.nonempty_mean
#print axioms CenteredStatistics.materialized_centered
#print axioms CenteredStatistics.centered_same_tree
#print axioms CenteredStatistics.default_divisor
#print axioms CenteredStatistics.nonempty_variance
#print axioms CenteredStatistics.scalar_mean_if_divide_one
