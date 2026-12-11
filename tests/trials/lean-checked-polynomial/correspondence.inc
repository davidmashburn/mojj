-- Appended after the existing mathematical model and this trial's checked model.
-- exportedTree and exportedCoefficients below come from the real exporter.
open PolynomialPilot CheckedPolynomialTrial

def evalCheckedTree (x : Int) : Tree → Except Failure Int
  | .variable => .ok x
  | .integer n => .ok n
  | .add a b => do
      let left ← evalCheckedTree x a
      let right ← evalCheckedTree x b
      checked .add (left + right)
  | .subtract a b => do
      let left ← evalCheckedTree x a
      let right ← evalCheckedTree x b
      checked .subtract (left - right)
  | .multiply a b => do
      let left ← evalCheckedTree x a
      let right ← evalCheckedTree x b
      checked .multiply (left * right)
  | .square a => do
      let value ← evalCheckedTree x a
      checked .multiply (value * value)

-- Explicit leading coefficient, then descending tail: no extra zero*x or
-- multiplication by x after the constant. Empty/canonical checks stay native.
def evalCheckedHorner (x acc : Int) : List Int → Except Failure Int
  | [] => .ok acc
  | c :: cs => do
      let product ← checked .multiply (acc * x)
      let value ← checked .add (product + c)
      evalCheckedHorner x value cs

-- bind associativity follows by cases on the first result; no semantic premise.
theorem checked_bind_assoc (a : Except Failure Int)
    (f g : Int → Except Failure Int) :
    Except.bind (Except.bind a f) g = Except.bind a (fun x => Except.bind (f x) g) := by
  cases a <;> rfl
#print axioms checked_bind_assoc

theorem checked_ok_bind (x : Int) (f : Int → Except Failure Int) :
    Except.bind (.ok x) f = f x := by rfl
#print axioms checked_ok_bind

theorem checked_bind_ok (a : Except Failure Int) :
    Except.bind a Except.ok = a := by cases a <;> rfl
#print axioms checked_bind_ok
