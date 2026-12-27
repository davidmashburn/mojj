import MappedFold
import PairwiseReplay

/-! Materialize a written map tree on the entire input, or run its ordered
rounded stages only as the pairwise kernel requests each input index. The
reduction tree and its seeds must be identical on the two paths. -/
namespace ComposedPairwise

open MappedFoldTrial PairwiseReplay

variable {α β R : Type}

def eager (maps : MapTree α β) (xs : List α) (i : Fin xs.length) : β :=
  (maps.materialize xs)[i.val]'(by
    rw [MapTree.materialize_eq_stages_map, List.length_map]
    exact i.isLt)

def lazyAt (maps : MapTree α β) (xs : List α) (i : Fin xs.length) : β :=
  maps.stages.apply xs[i]

theorem same_inputs (maps : MapTree α β) (xs : List α) :
    eager maps xs = lazyAt maps xs := by
  funext i
  simp [eager, lazyAt, MapTree.materialize_eq_stages_map]

-- Check every array index for a conflicting quieted NaN. The kernel may
-- visit the same indices in a different order or use extra zero seeds.
def passes {n : Nat} (readBits : Fin n → UInt64) : Value UInt64 UInt64 → Bool
  | .number _ => true
  | .nan bits => singlePayloadRaw ((List.finRange n).map readBits) bits

theorem scan_suffices {n : Nat} (readBits : Fin n → UInt64)
    (tree : Tree (Fin n) UInt64) (result : Value UInt64 UInt64)
    (h : passes readBits result = true) :
    Accepted (decodeBits ∘ readBits) tree result := by
  cases result with
  | number => trivial
  | nan bits =>
    exact noConflict_of_raw_scan readBits tree (List.finRange n) bits (by simp) h

-- The scan checks the finished sum or mean. An outer verb may discard
-- information, so it runs only after acceptance or replay.
theorem composed_replay {roundedAdd : UInt64 → UInt64 → UInt64}
    (maps : MapTree α UInt64) (xs : List α) (tree : Tree (Fin xs.length) UInt64)
    (mode : Mode) (divide : Nat → UInt64 → UInt64) (emptyNaN : UInt64)
    (outer : Value UInt64 UInt64 → R) {fast reference : Value UInt64 UInt64}
    (hf : Eval roundedAdd (decodeBits ∘ lazyAt maps xs) tree fast)
    (hr : Eval roundedAdd id (tree.map (decodeBits ∘ eager maps xs)) reference) :
    outer (if passes (lazyAt maps xs) (finish mode xs.length divide emptyNaN fast)
      then finish mode xs.length divide emptyNaN fast
      else finish mode xs.length divide emptyNaN reference) =
    outer (finish mode xs.length divide emptyNaN reference) := by
  rw [same_inputs] at hr
  split
  · rename_i guard
    exact congrArg outer (eager_lazy_guarded _ tree mode xs.length divide emptyNaN hf hr
      (scan_suffices _ tree _ guard))
  · rfl

end ComposedPairwise

#print axioms ComposedPairwise.same_inputs
#print axioms ComposedPairwise.scan_suffices
#print axioms ComposedPairwise.composed_replay
