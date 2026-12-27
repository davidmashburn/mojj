import Init

/-!
One axis of drop and take on an owned noun. A nonnegative take keeps
the prefix, a negative take the suffix. The width of a scalar promoted
along an axis is one. The model assumes valid input shapes and integral
controls. It does not verify allocation, the parser or the slice copier.
-/
namespace DropTake

def limit : Int := 2^63 - 1

-- Native _take_after_drop. Neither branch needs to negate the count.
def retained (c n : Int) : Int :=
  if c < 0 then max 0 (n + c) else min 0 (c - n)

-- drop-take.mojj saturates only the unrepresentable magnitude of Int.MIN.
def phrase (c n : Int) : Int :=
  let removed := max c (-limit)
  let magnitude := if removed < 0 then -removed else removed
  let remaining := max 0 (n - magnitude)
  if c < 0 then remaining else -remaining

theorem phrase_eq_retained (c n : Int) (width : 0 ≤ n) (fits : n ≤ limit) :
    phrase c n = retained c n := by
  simp only [phrase, retained]
  repeat' first | split | omega

theorem arithmetic_fits (c n : Int) (lo : -(2^63) ≤ c) (hi : c ≤ limit)
    (width : 0 ≤ n) (fits : n ≤ limit) :
    let intermediate := if c < 0 then n + c else c - n;
    -(2^63) ≤ intermediate ∧ intermediate ≤ limit ∧
      -n ≤ retained c n ∧ retained c n ≤ n := by
  unfold retained
  unfold limit at *
  split <;> omega

-- Compare the previous clamped drop interval with the interval read by
-- the new take. Empty intervals have no observable start coordinate.
theorem same_slice (c n : Int) (width : 0 ≤ n) :
    let clipped := min n (max (-n) c)
    let removed := if clipped < 0 then -clipped else clipped
    let k := retained c n
    let extent := if k < 0 then -k else k
    extent = n - removed ∧
      (0 < extent → (if k < 0 then n - extent else 0) = max 0 clipped) := by
  simp only [retained]
  repeat' first | split | omega

end DropTake

#print axioms DropTake.phrase_eq_retained
#print axioms DropTake.arithmetic_fits
#print axioms DropTake.same_slice
