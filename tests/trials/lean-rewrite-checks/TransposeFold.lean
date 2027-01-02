import Init

/-!
The point-free address calculation for transpose uses two verbs.

  step      = (iota of left) (plus table) times
  addresses = (step insert) of (append bind 0) of reverse of shape

`insert` with the appended scalar 0 is modeled as a right fold. A table
prepends the iota axis and preserves the prior grid's axes. Thus each step
has shape w :: g.shape and reads d + w * g[s]. The model assumes these
semantics. Parsing, evaluation and allocation require separate checks.
-/
namespace TransposeFold

/-- The coordinate list has exactly one in-range digit per axis. -/
inductive Valid : List Nat → List Nat → Prop
  | nil : Valid [] []
  | cons {w d : Nat} {ws ds : List Nat} :
      d < w → Valid ws ds → Valid (w :: ws) (d :: ds)

theorem valid_append {ws ds vs es : List Nat}
    (h : Valid ws ds) (k : Valid vs es) : Valid (ws ++ vs) (ds ++ es) := by
  induction h with
  | nil => exact k
  | cons bound _ ih => exact .cons bound ih

theorem valid_reverse {ws ds : List Nat} (h : Valid ws ds) :
    Valid ws.reverse ds.reverse := by
  induction h with
  | nil => exact .nil
  | cons bound _ ih =>
      simpa only [List.reverse_cons] using valid_append ih (.cons bound .nil)

/-- Independent source specification. Each leading digit uses the tail stride. -/
def rowMajor : List Nat → List Nat → Nat
  | [], [] => 0
  | _ :: ws, d :: ds => d * ws.prod + rowMajor ws ds
  | _, _ => 0

theorem rowMajor_append {ws ds : List Nat} (h : Valid ws ds)
    (vs es : List Nat) :
    rowMajor (ws ++ vs) (ds ++ es) =
      rowMajor ws ds * vs.prod + rowMajor vs es := by
  induction h with
  | nil => simp [rowMajor]
  | cons bound valid ih =>
      simp only [List.cons_append, rowMajor, List.prod_append, ih]
      simp only [Nat.add_mul, Nat.mul_assoc, Nat.add_assoc]

theorem rowMajor_bound {ws ds : List Nat} (h : Valid ws ds) :
    rowMajor ws ds < ws.prod := by
  induction h with
  | nil => decide
  | @cons w d ws ds bound valid ih =>
      change d * ws.prod + rowMajor ws ds < w * ws.prod
      calc
        d * ws.prod + rowMajor ws ds < d * ws.prod + ws.prod :=
          Nat.add_lt_add_left ih _
        _ = (d + 1) * ws.prod := (Nat.succ_mul d ws.prod).symm
        _ ≤ w * ws.prod := Nat.mul_le_mul_right ws.prod (by omega)

/-- The function is observed only at `Valid shape` coordinates. -/
structure Grid where
  shape : List Nat
  read : List Nat → Nat

def scalarZero : Grid := ⟨[], fun _ => 0⟩

def step (w : Nat) (g : Grid) : Grid :=
  ⟨w :: g.shape, fun ds => match ds with
    | [] => 0
    | d :: rest => d + w * g.read rest⟩

def fold (ws : List Nat) : Grid := ws.foldr step scalarZero

def addresses (sourceShape : List Nat) : Grid := fold sourceShape.reverse

theorem fold_shape (ws : List Nat) : (fold ws).shape = ws := by
  induction ws with
  | nil => rfl
  | cons w ws ih => simpa [fold, step] using congrArg (w :: ·) ih

/-- This is the equation supplied by iota, multiplication, then plus-table. -/
theorem step_equation (w d : Nat) (g : Grid) (s : List Nat) :
    (step w g).shape = w :: g.shape ∧
    (step w g).read (d :: s) = d + w * g.read s := ⟨rfl, rfl⟩

/-- Fold digits are least significant first relative to the source axes. -/
theorem fold_equation {ws ds : List Nat} (h : Valid ws ds) :
    (fold ws).read ds = rowMajor ws.reverse ds.reverse := by
  induction h with
  | nil => rfl
  | @cons w d ws ds bound valid ih =>
      change d + w * (fold ws).read ds = _
      rw [ih, List.reverse_cons, List.reverse_cons,
        rowMajor_append (valid_reverse valid)]
      simp [rowMajor, Nat.mul_comm, Nat.add_comm]

/-- The main law gives the reversed shape, reversed source coordinate, and source bounds. -/
theorem transpose_law (sourceShape : List Nat) {digits : List Nat}
    (h : Valid sourceShape.reverse digits) :
    (addresses sourceShape).shape = sourceShape.reverse ∧
    Valid sourceShape digits.reverse ∧
    (addresses sourceShape).read digits = rowMajor sourceShape digits.reverse ∧
    (addresses sourceShape).read digits < sourceShape.prod := by
  have sourceValid : Valid sourceShape digits.reverse := by
    simpa only [List.reverse_reverse] using valid_reverse h
  have equation : (addresses sourceShape).read digits =
      rowMajor sourceShape digits.reverse := by
    simpa only [addresses, List.reverse_reverse] using fold_equation h
  exact ⟨fold_shape _, sourceValid, equation, equation ▸ rowMajor_bound sourceValid⟩

theorem scalar_case :
    (addresses []).shape = [] ∧ (addresses []).read [] = 0 ∧
    Valid [] [] ∧ ([] : List Nat).prod = 1 := ⟨rfl, rfl, .nil, rfl⟩

theorem valid_excludes_zero {ws ds : List Nat} (h : Valid ws ds) : 0 ∉ ws := by
  induction h with
  | nil => simp
  | cons bound _ ih => simp only [List.mem_cons, not_or]; exact ⟨by omega, ih⟩

/-- A zero-sized source has the correct reversed shape and no destination sites. -/
theorem zero_extent_case (sourceShape : List Nat) (zero : 0 ∈ sourceShape) :
    (addresses sourceShape).shape = sourceShape.reverse ∧
    ∀ digits, ¬ Valid (addresses sourceShape).shape digits := by
  refine ⟨fold_shape _, ?_⟩
  intro digits h
  have reversed : 0 ∈ sourceShape.reverse := List.mem_reverse.mpr zero
  exact valid_excludes_zero h (by simpa [addresses, fold_shape] using reversed)

/-- Bounds for the generic fold, used to cover its intermediate expressions. -/
theorem fold_bound {ws ds : List Nat} (h : Valid ws ds) :
    (fold ws).read ds < ws.prod := by
  rw [fold_equation h]
  simpa only [List.prod_reverse] using rowMajor_bound (valid_reverse h)

/-- All arithmetic that actually contributes to this coordinate fits the limit. -/
def ArithmeticFits (limit : Nat) : List Nat → List Nat → Prop
  | [], [] => 0 < limit
  | w :: ws, d :: ds =>
      ArithmeticFits limit ws ds ∧
      w * (fold ws).read ds < limit ∧
      d + w * (fold ws).read ds < limit
  | _, _ => False

/-- Validity supplies positivity along the read path. -/
theorem arithmetic_guard {ws ds : List Nat} (h : Valid ws ds) (limit : Nat)
    (guard : ws.prod ≤ limit) : ArithmeticFits limit ws ds := by
  induction h with
  | nil => simp only [List.prod_nil] at guard; exact Nat.lt_of_lt_of_le (by decide) guard
  | @cons w d ws ds bound valid ih =>
      have tail_le : ws.prod ≤ w * ws.prod := by
        simpa only [Nat.one_mul] using
          Nat.mul_le_mul_right ws.prod (show 1 ≤ w by omega)
      have tail_guard : ws.prod ≤ limit := Nat.le_trans tail_le guard
      have result_bound : d + w * (fold ws).read ds < limit := by
        exact Nat.lt_of_lt_of_le (fold_bound (.cons bound valid)) guard
      exact ⟨ih tail_guard, by omega, result_bound⟩

/-- For a word modulus `limit`, the natural answer is unchanged by wrapping. -/
theorem transpose_guard (sourceShape : List Nat) {digits : List Nat}
    (h : Valid sourceShape.reverse digits) (limit : Nat)
    (guard : sourceShape.prod ≤ limit) :
    ArithmeticFits limit sourceShape.reverse digits ∧
    (addresses sourceShape).read digits % limit =
      (addresses sourceShape).read digits := by
  refine ⟨arithmetic_guard h limit (by simpa using guard), ?_⟩
  exact Nat.mod_eq_of_lt (Nat.lt_of_lt_of_le (transpose_law sourceShape h).2.2.2 guard)

end TransposeFold

#print axioms TransposeFold.transpose_law
#print axioms TransposeFold.step_equation
#print axioms TransposeFold.scalar_case
#print axioms TransposeFold.zero_extent_case
#print axioms TransposeFold.arithmetic_guard
#print axioms TransposeFold.transpose_guard
