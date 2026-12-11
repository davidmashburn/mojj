import Std

/-! Mathematical integers only. This model does not claim equivalence of
Int64 overflow, Float64 rounding, or ordinary Mojj evaluation failures. -/
namespace PolynomialPilot

inductive Tree where
  | variable
  | integer (value : Int)
  | add (left right : Tree)
  | subtract (left right : Tree)
  | multiply (left right : Tree)
  | square (argument : Tree)
  deriving Repr

def evalTree (x : Int) : Tree → Int
  | .variable => x
  | .integer n => n
  | .add a b => evalTree x a + evalTree x b
  | .subtract a b => evalTree x a - evalTree x b
  | .multiply a b => evalTree x a * evalTree x b
  | .square a => evalTree x a * evalTree x a

-- Ascending coefficients, interpreted independently of tree extraction.
def evalCoefficients (x : Int) : List Int → Int
  | [] => 0
  | c :: cs => c + x * evalCoefficients x cs

end PolynomialPilot
