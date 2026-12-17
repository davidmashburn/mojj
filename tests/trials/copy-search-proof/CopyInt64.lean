import CopyLookup

/-! Signed 64-bit arithmetic for the nonnegative, admitted vector-count path.
The list, termination fuel and array indexing are still mathematical objects.
-/
namespace CopyInt64
open CopySearch CopyLookup CopyInterval

abbrev word := Int64.ofNat

def prefix64 (counts : List Nat) : Nat → Int64
  | 0 => word (countAt counts 0)
  | i + 1 => prefix64 counts i + word (countAt counts (i + 1))

def search64 (endpoint : Nat → Int64) (query : Int64) : Nat → Int64 → Int64 → Int64
  | 0, lower, _ => lower
  | fuel + 1, lower, upper =>
      if lower < upper then
        let middle := lower + (upper - lower) / 2
        if endpoint middle.toInt.toNat ≤ query then
          search64 endpoint query fuel (middle + 1) upper
        else
          search64 endpoint query fuel lower middle
      else lower

def lookup64 (counts : List Nat) (query : Nat) : Option Nat :=
  let n := counts.length
  let result := search64 (prefix64 counts) (word query) n 0 (word n)
  if result < word n then some result.toInt.toNat else none

private theorem exact_word {n : Nat} (h : n < 2^63) :
    (word n).toInt = (n : Int) := Int64.toInt_ofNat_of_lt h

private theorem exact_add {a b : Nat} (h : a + b < 2^63) :
    word a + word b = word (a + b) := by
  apply Int64.toInt_inj.mp
  rw [Int64.toInt_add, exact_word (n := a) (by omega), exact_word (n := b) (by omega),
      exact_word h, Int.bmod_eq_of_le (by omega) (by omega)]
  omega

private theorem exact_sub {a b : Nat} (h : b ≤ a) (bound : a < 2^63) :
    word a - word b = word (a - b) := by
  apply Int64.toInt_inj.mp
  rw [Int64.toInt_sub, exact_word bound, exact_word (n := b) (by omega),
      exact_word (n := a - b) (by omega), Int.bmod_eq_of_le (by omega) (by omega)]
  omega

private theorem exact_half {n : Nat} (h : n < 2^63) : word n / 2 = word (n / 2) := by
  apply Int64.toInt_inj.mp
  rw [Int64.toInt_div, exact_word h, exact_word (n := n / 2) (by omega)]
  change ((n : Int).tdiv (↑(2 : Nat))).bmod (2^64) = _
  rw [← Int.ofNat_tdiv, Int.bmod_eq_of_le (by omega) (by omega)]

private theorem exact_lt {a b : Nat} (ha : a < 2^63) (hb : b < 2^63) :
    word a < word b ↔ a < b := by
  rw [Int64.lt_iff_toInt_lt, exact_word ha, exact_word hb]
  omega

theorem prefix_bound (counts : List Nat) (i : Nat) (valid : i < counts.length) :
    prefixEndpoint (countAt counts) i ≤ counts.sum := by
  rw [prefix_take counts i valid]
  have split := congrArg List.sum (List.take_append_drop (i + 1) counts)
  rw [List.sum_append] at split
  omega

theorem exact_prefix (counts : List Nat) (total : counts.sum < 2^63)
    (i : Nat) (valid : i < counts.length) :
    prefix64 counts i = word (prefixEndpoint (countAt counts) i) := by
  induction i with
  | zero => rfl
  | succ i ih =>
      rw [prefix64, ih (by omega), prefixEndpoint]
      apply exact_add
      exact Nat.lt_of_le_of_lt (prefix_bound counts (i + 1) valid) total

/-- Each active update reads an in-range endpoint and has an exact signed result. -/
theorem exact_search (counts : List Nat) (query : Nat)
    (total : counts.sum < 2^63) (q : query < 2^63) (size : counts.length < 2^63)
    (fuel lo hi : Nat) (ordered : lo ≤ hi) (valid : hi ≤ counts.length) :
    search64 (prefix64 counts) (word query) fuel (word lo) (word hi) =
      word (search (prefixEndpoint (countAt counts)) query fuel lo hi) := by
  induction fuel generalizing lo hi with
  | zero => rfl
  | succ fuel ih =>
      simp only [search64, search, exact_lt (a := lo) (b := hi) (by omega) (by omega)]
      by_cases active : lo < hi
      · rw [ite_eq_left active, ite_eq_left active]
        let mid := lo + (hi - lo) / 2
        have left : lo ≤ mid := by dsimp [mid]; omega
        have right : mid < hi := by dsimp [mid]; omega
        have index : mid < counts.length := by omega
        have fits : mid < 2^63 := by omega
        have endpoint := Nat.lt_of_le_of_lt (prefix_bound counts mid index) total
        rw [exact_sub ordered (by omega), exact_half (by omega), exact_add fits,
            exact_word fits, Int.toNat_natCast, exact_prefix counts total mid index]
        have condition : word (prefixEndpoint (countAt counts) mid) ≤ word query ↔
            prefixEndpoint (countAt counts) mid ≤ query := by
          rw [Int64.le_iff_toInt_le, exact_word endpoint, exact_word q]
          omega
        simp only [condition]
        split
        · rw [show word mid + 1 = word (mid + 1) from exact_add (a := mid) (b := 1) (by omega)]
          exact ih (mid + 1) hi (by omega) valid
        · exact ih lo mid left (by omega)
      · rw [ite_eq_right active, ite_eq_right active]

/-- The signed loop agrees with independent replication even at the end sentinel. -/
theorem lookup64_eq_expansion (counts : List Nat) (query : Nat)
    (total : counts.sum < 2^63) (q : query < 2^63) (size : counts.length < 2^63) :
    lookup64 counts query = (expand counts)[query]? := by
  rw [← search_eq_expansion]
  unfold lookup64 binaryLookup
  let r := search (prefixEndpoint (countAt counts)) query counts.length 0 counts.length
  have bound : r ≤ counts.length := (prefix_search_correct (countAt counts) query counts.length).1
  have fits : r < 2^63 := by omega
  simp only [show (0 : Int64) = word 0 from rfl,
    exact_search counts query total q size counts.length 0 counts.length (by omega) (by omega)]
  dsimp [r] at fits
  simp only [exact_lt fits size, exact_word fits, Int.toNat_natCast]

-- These queries use only three endpoints, even near the signed maximum.
example : lookup64 [0, 2^63 - 1, 0] (2^63 - 2) = some 1 := by decide
example : lookup64 [0, 2^63 - 1, 0] (2^63 - 1) = none := by decide
example : lookup64 [0, 2, 0, 1, 0] 2 = some 3 := by decide
example : lookup64 [] 0 = none := by decide

-- Outside the premise the first endpoint wraps to a negative signed value.
example : lookup64 [2^63] 0 = none := by decide
example : binaryLookup [2^63] 0 = some 0 := by decide

end CopyInt64

#print axioms CopyInt64.exact_prefix
#print axioms CopyInt64.exact_search
#print axioms CopyInt64.lookup64_eq_expansion
