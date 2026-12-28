import Init

/-! A flat range is the concatenation of its rows, including empty rows. -/
namespace RowMajor

theorem chunks (width count : Nat) :
    List.range (width * count) =
    (List.range count).flatMap (fun i => (List.range width).map (fun j => width * i + j)) := by
  induction count with
  | zero => simp
  | succ count ih =>
    rw [Nat.mul_succ, List.range_add, ih, List.range_succ, List.flatMap_append]
    simp

end RowMajor

#print axioms RowMajor.chunks
