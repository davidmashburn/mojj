import Std

/-!
Less-and-one Boolean gates, lifted over already agreed atom pairs.

`src/mojj/predicates.mojo` converts a scalar's left input before its right
input. `_atomic.mojo::atomic_dyad` processes agreed atom pairs in index order.
The scalar gates below use natural-number `<` and the single constant one;
the independent specification uses Lean's Boolean operations.

Boundary: `convert` is an arbitrary pure fallible function standing for
`boolean_value`, including numeric 0/1 acceptance and floating tolerance.
This file does not prove that conversion, Mojo execution, or its errors.
`agreement` is supplied: an error stands for failed shape agreement, while
success supplies the complete finite ordered list of pairs that `agreed_atom`
would visit (including scalar extension). Shape calculation, scalar/scalar
dispatch, dtype selection, storage, allocation, and output shape are outside
the model. The Boolean dtype choice and append of a Boolean cannot introduce
additional errors here. No eager validation of unvisited cells is assumed.

The result equality is unconditional for every supplied conversion and
agreement result; matching those two inputs to native behavior is the external
obligation. Nothing here equates a whole-array composition of fallible verbs
with this per-pair composition: that can change validation and error order.
-/
namespace PairedGates

def less (a b : Nat) : Bool := decide (a < b)
def one : Nat := 1

-- flip = less bind 1; and = (flip of left) less right.
def flip (x : Bool) : Bool := less x.toNat one
def andGate (x y : Bool) : Bool := less (flip x).toNat y.toNat
def nandGate (x y : Bool) : Bool := flip (andGate x y)
-- `nand bind flip` applies flip to both inputs before NAND.
def orGate (x y : Bool) : Bool := nandGate (flip x) (flip y)
def norGate (x y : Bool) : Bool := flip (orGate x y)

theorem flip_table (x : Bool) : flip x = !x := by
  cases x <;> decide

theorem and_table (x y : Bool) : andGate x y = (x && y) := by
  cases x <;> cases y <;> decide

theorem nand_table (x y : Bool) : nandGate x y = !(x && y) := by
  cases x <;> cases y <;> decide

theorem or_table (x y : Bool) : orGate x y = (x || y) := by
  cases x <;> cases y <;> decide

theorem nor_table (x y : Bool) : norGate x y = !(x || y) := by
  cases x <;> cases y <;> decide

inductive Gate where
  | conjunction | nand | disjunction | nor

def derivedBits : Gate → Bool → Bool → Bool
  | .conjunction => andGate
  | .nand => nandGate
  | .disjunction => orGate
  | .nor => norGate

def nativeBits : Gate → Bool → Bool → Bool
  | .conjunction => fun x y => x && y
  | .nand => fun x y => !(x && y)
  | .disjunction => fun x y => x || y
  | .nor => fun x y => !(x || y)

theorem gate_tables (g : Gate) (x y : Bool) :
    derivedBits g x y = nativeBits g x y := by
  cases g
  · exact and_table x y
  · exact nand_table x y
  · exact or_table x y
  · exact nor_table x y

variable {α β ε : Type}

/-- Both conversions precede the gate, even when Boolean logic could short circuit. -/
def cell (bitGate : Bool → Bool → Bool) (convert : α → Except ε Bool)
    (p : α × α) : Except ε Bool :=
  match convert p.1 with
  | .error e => .error e
  | .ok left =>
    match convert p.2 with
    | .error e => .error e
    | .ok right => .ok (bitGate left right)

/-- Stop at the first failing pair; an empty list performs no conversions. -/
def cells (f : α → Except ε β) : List α → Except ε (List β)
  | [] => .ok []
  | p :: ps =>
    match f p with
    | .error e => .error e
    | .ok b =>
      match cells f ps with
      | .error e => .error e
      | .ok bs => .ok (b :: bs)

def lifted (bitGate : Bool → Bool → Bool) (convert : α → Except ε Bool) :
    Except ε (List (α × α)) → Except ε (List Bool)
  | .error e => .error e
  | .ok pairs => cells (cell bitGate convert) pairs

theorem cell_equivalence (g : Gate) (convert : α → Except ε Bool) (p : α × α) :
    cell (derivedBits g) convert p = cell (nativeBits g) convert p := by
  unfold cell
  cases convert p.1 with
  | error => rfl
  | ok left =>
    cases convert p.2 with
    | error => rfl
    | ok right => exact congrArg Except.ok (gate_tables g left right)

theorem cells_congr (f h : α → Except ε β) (same : ∀ p, f p = h p)
    (pairs : List α) : cells f pairs = cells h pairs := by
  induction pairs with
  | nil => rfl
  | cons p ps ih =>
    rw [cells, cells, ← same p]
    cases f p with
    | error => rfl
    | ok => rw [ih]

/-- All finite agreed inputs, successes and the first error included. -/
theorem native_equivalence (g : Gate) (convert : α → Except ε Bool)
    (agreement : Except ε (List (α × α))) :
    lifted (derivedBits g) convert agreement = lifted (nativeBits g) convert agreement := by
  cases agreement with
  | error => rfl
  | ok pairs => exact cells_congr _ _ (cell_equivalence g convert) pairs

theorem shape_error_passthrough (bitGate : Bool → Bool → Bool)
    (convert : α → Except ε Bool) (e : ε) :
    lifted bitGate convert (.error e) = .error e := rfl

/-- No validity premise on `convert`, even if every atom would be rejected. -/
theorem empty_without_validation (bitGate : Bool → Bool → Bool)
    (convert : α → Except ε Bool) :
    lifted bitGate convert (.ok []) = .ok [] := rfl

theorem cells_append (f : α → Except ε β) (pre post : List α) :
    cells f (pre ++ post) =
      match cells f pre with
      | .error e => .error e
      | .ok before =>
        match cells f post with
        | .error e => .error e
        | .ok after => .ok (before ++ after) := by
  induction pre with
  | nil =>
    simp only [List.nil_append, cells]
    cases cells f post <;> rfl
  | cons p ps ih =>
    simp only [List.cons_append, cells]
    cases hp : f p with
    | error => rfl
    | ok b =>
      rw [ih]
      cases cells f ps <;> cases cells f post <;> rfl

theorem cells_first_error (f : α → Except ε β) (pre : List α)
    (before : List β) (p : α) (post : List α) (e : ε)
    (hpre : cells f pre = .ok before) (hp : f p = .error e) :
    cells f (pre ++ p :: post) = .error e := by
  rw [cells_append, hpre]
  rw [cells, hp]

/-- A failing left conversion wins over its right input and every later pair. -/
theorem first_left_error (g : Gate) (convert : α → Except ε Bool)
    (pre : List (α × α)) (before : List Bool) (left right : α)
    (post : List (α × α)) (e : ε)
    (hpre : cells (cell (derivedBits g) convert) pre = .ok before)
    (hleft : convert left = .error e) :
    lifted (derivedBits g) convert (.ok (pre ++ (left, right) :: post)) = .error e ∧
    lifted (nativeBits g) convert (.ok (pre ++ (left, right) :: post)) = .error e := by
  have result : lifted (derivedBits g) convert
      (.ok (pre ++ (left, right) :: post)) = .error e :=
    cells_first_error _ pre before (left, right) post e hpre (by unfold cell; rw [hleft])
  exact ⟨result, (native_equivalence g convert _).symm.trans result⟩

/-- After a valid left input, a failing right conversion wins over later pairs. -/
theorem first_right_error (g : Gate) (convert : α → Except ε Bool)
    (pre : List (α × α)) (before : List Bool) (left right : α) (leftBit : Bool)
    (post : List (α × α)) (e : ε)
    (hpre : cells (cell (derivedBits g) convert) pre = .ok before)
    (hleft : convert left = .ok leftBit) (hright : convert right = .error e) :
    lifted (derivedBits g) convert (.ok (pre ++ (left, right) :: post)) = .error e ∧
    lifted (nativeBits g) convert (.ok (pre ++ (left, right) :: post)) = .error e := by
  have result : lifted (derivedBits g) convert
      (.ok (pre ++ (left, right) :: post)) = .error e :=
    cells_first_error _ pre before (left, right) post e hpre
      (by unfold cell; rw [hleft, hright])
  exact ⟨result, (native_equivalence g convert _).symm.trans result⟩

end PairedGates

#print axioms PairedGates.flip_table
#print axioms PairedGates.and_table
#print axioms PairedGates.nand_table
#print axioms PairedGates.or_table
#print axioms PairedGates.nor_table
#print axioms PairedGates.gate_tables
#print axioms PairedGates.cell_equivalence
#print axioms PairedGates.cells_congr
#print axioms PairedGates.native_equivalence
#print axioms PairedGates.shape_error_passthrough
#print axioms PairedGates.empty_without_validation
#print axioms PairedGates.cells_append
#print axioms PairedGates.cells_first_error
#print axioms PairedGates.first_left_error
#print axioms PairedGates.first_right_error
