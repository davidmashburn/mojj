import SliceRows

/-!
The coordinate construction in arrays.sk. A finite prefix of padding
suffices because the requested magnitude bounds the observed list.
Indices inside a list are optional: none is a fill coordinate.
-/
namespace SliceChoices
open SliceRows

def padded (n : Nat) (xs : List (Option Nat)) :=
  (xs ++ List.replicate n none).take n

theorem padded_length (n : Nat) (xs : List (Option Nat)) :
    (padded n xs).length = n := by
  simp only [padded, List.length_take, List.length_append, List.length_replicate]
  omega

theorem padded_at (n j : Nat) (xs : List (Option Nat)) (hj : j < n) :
    (padded n xs)[j]? = some (xs[j]?.join) := by
  rw [padded, List.getElem?_take, ite_eq_left hj, List.getElem?_append]
  split
  · rename_i h
    rw [List.getElem?_eq_getElem h]
    rfl
  · rename_i h
    rw [List.getElem?_replicate, ite_eq_left (by omega),
      List.getElem?_eq_none (by omega)]
    rfl

def choices (width : Nat) (count : Int) : List (Option Nat) :=
  let xs := (List.range width).map some
  if count < 0 then (padded count.natAbs xs.reverse).reverse
  else padded count.natAbs xs

theorem choices_length (width : Nat) (count : Int) :
    (choices width count).length = count.natAbs := by
  unfold choices
  split <;> simp [padded_length]

theorem choices_at (width : Nat) (count : Int) (j : Nat) (hj : j < count.natAbs) :
    (choices width count)[j]? = some (shift (takeAxis width count) j) := by
  simp only [choices, shift, takeAxis]
  split
  · rw [List.getElem?_reverse (by rw [padded_length]; omega),
      padded_length, padded_at _ _ _ (by omega)]
    by_cases h : count.natAbs - 1 - j < width
    · rw [List.getElem?_reverse (by simpa using h), List.length_map,
        List.length_range, List.getElem?_map, List.getElem?_range (by omega),
        ite_eq_left (by omega)]
      simp
      omega
    · rw [List.getElem?_eq_none (by simp; omega), ite_eq_right (by omega)]
      rfl
  · rw [padded_at _ _ _ hj, List.getElem?_map]
    by_cases h : j < width
    · rw [List.getElem?_range h, ite_eq_left (by omega)]
      simp
    · rw [List.getElem?_eq_none (by simp; omega), ite_eq_right (by omega)]
      rfl

theorem drop_choices (width : Nat) (count : Int) (j : Nat)
    (hj : j < (DropTake.retained count width).natAbs) :
    (choices width (DropTake.retained count width))[j]? =
      some (some (j + count.toNat)) := by
  rw [choices_at _ _ _ hj, drop_inside width count j hj]

end SliceChoices

#print axioms SliceChoices.padded_length
#print axioms SliceChoices.padded_at
#print axioms SliceChoices.choices_length
#print axioms SliceChoices.choices_at
#print axioms SliceChoices.drop_choices
