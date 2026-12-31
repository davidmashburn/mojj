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

-- Move the count one width toward the other end. Only a change of
-- sign leaves anything to take. This also works when c is Int.MIN.
def direction (c : Int) : Int :=
  2 * (if c < 0 then 1 else 0) - 1

def shifted (c n : Int) : Int :=
  c + direction c * n

def phrase (c n : Int) : Int :=
  let k := shifted c n
  k * (if (c < 0) ↔ (k < 0) then 0 else 1)

theorem shifted_eq (c n : Int) :
    shifted c n = if c < 0 then c + n else c - n := by
  by_cases h : c < 0 <;> simp [shifted, direction, h] <;> omega

theorem signed_fits (c n : Int) (lo : -(2^63) ≤ c) (hi : c ≤ limit)
    (width : 0 ≤ n) (fits : n ≤ limit) :
    -limit ≤ direction c * n ∧ direction c * n ≤ limit ∧
    -(2^63) ≤ shifted c n ∧ shifted c n ≤ limit ∧
    -(2^63) ≤ phrase c n ∧ phrase c n ≤ limit := by
  unfold phrase
  rw [shifted_eq]
  unfold direction limit at *
  by_cases h : c < 0 <;> simp [h] <;> split <;> omega

theorem phrase_eq_retained (c n : Int) :
    phrase c n = retained c n := by
  unfold phrase
  rw [shifted_eq]
  by_cases h : c < 0 <;> simp [retained, h] <;> split <;> omega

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

#print axioms DropTake.shifted_eq
#print axioms DropTake.signed_fits
#print axioms DropTake.phrase_eq_retained
#print axioms DropTake.arithmetic_fits
#print axioms DropTake.same_slice
