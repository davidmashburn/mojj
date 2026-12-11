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

open PolynomialPilot

def fixture0_tree : Tree := (Tree.subtract (Tree.multiply (Tree.add Tree.variable (Tree.integer (1))) (Tree.add Tree.variable (Tree.integer (1)))) (Tree.multiply Tree.variable Tree.variable))
def fixture0_coefficients : List Int := [1, 2]
theorem fixture0 (x : Int) :
    evalTree x fixture0_tree = evalCoefficients x fixture0_coefficients := by
  simp [fixture0_tree, fixture0_coefficients, evalTree, evalCoefficients] <;> grind
#print axioms fixture0

def fixture1_tree : Tree := (Tree.subtract (Tree.integer (7)) (Tree.multiply (Tree.integer (3)) Tree.variable))
def fixture1_coefficients : List Int := [7, -3]
theorem fixture1 (x : Int) :
    evalTree x fixture1_tree = evalCoefficients x fixture1_coefficients := by
  simp [fixture1_tree, fixture1_coefficients, evalTree, evalCoefficients] <;> grind
#print axioms fixture1

def fixture2_tree : Tree := (Tree.subtract Tree.variable (Tree.integer (7)))
def fixture2_coefficients : List Int := [-7, 1]
theorem fixture2 (x : Int) :
    evalTree x fixture2_tree = evalCoefficients x fixture2_coefficients := by
  simp [fixture2_tree, fixture2_coefficients, evalTree, evalCoefficients] <;> grind
#print axioms fixture2

def fixture3_tree : Tree := (Tree.subtract (Tree.integer (7)) Tree.variable)
def fixture3_coefficients : List Int := [7, -1]
theorem fixture3 (x : Int) :
    evalTree x fixture3_tree = evalCoefficients x fixture3_coefficients := by
  simp [fixture3_tree, fixture3_coefficients, evalTree, evalCoefficients] <;> grind
#print axioms fixture3

def fixture4_tree : Tree := (Tree.square (Tree.add Tree.variable (Tree.integer (1))))
def fixture4_coefficients : List Int := [1, 2, 1]
theorem fixture4 (x : Int) :
    evalTree x fixture4_tree = evalCoefficients x fixture4_coefficients := by
  simp [fixture4_tree, fixture4_coefficients, evalTree, evalCoefficients] <;> grind
#print axioms fixture4

def fixture5_tree : Tree := (Tree.add (Tree.integer (3)) (Tree.add (Tree.multiply (Tree.integer (2)) Tree.variable) (Tree.multiply (Tree.integer (5)) (Tree.multiply Tree.variable Tree.variable))))
def fixture5_coefficients : List Int := [3, 2, 5]
theorem fixture5 (x : Int) :
    evalTree x fixture5_tree = evalCoefficients x fixture5_coefficients := by
  simp [fixture5_tree, fixture5_coefficients, evalTree, evalCoefficients] <;> grind
#print axioms fixture5

def fixture6_tree : Tree := (Tree.subtract Tree.variable Tree.variable)
def fixture6_coefficients : List Int := [0]
theorem fixture6 (x : Int) :
    evalTree x fixture6_tree = evalCoefficients x fixture6_coefficients := by
  simp [fixture6_tree, fixture6_coefficients, evalTree, evalCoefficients] <;> grind
#print axioms fixture6

def fixture7_tree : Tree := (Tree.integer (0))
def fixture7_coefficients : List Int := [0]
theorem fixture7 (x : Int) :
    evalTree x fixture7_tree = evalCoefficients x fixture7_coefficients := by
  simp [fixture7_tree, fixture7_coefficients, evalTree, evalCoefficients] <;> grind
#print axioms fixture7

def fixture8_tree : Tree := (Tree.integer (-7))
def fixture8_coefficients : List Int := [-7]
theorem fixture8 (x : Int) :
    evalTree x fixture8_tree = evalCoefficients x fixture8_coefficients := by
  simp [fixture8_tree, fixture8_coefficients, evalTree, evalCoefficients] <;> grind
#print axioms fixture8

def fixture9_tree : Tree := (Tree.add Tree.variable (Tree.integer (1)))
def fixture9_coefficients : List Int := [1, 1]
theorem fixture9 (x : Int) :
    evalTree x fixture9_tree = evalCoefficients x fixture9_coefficients := by
  simp [fixture9_tree, fixture9_coefficients, evalTree, evalCoefficients] <;> grind
#print axioms fixture9
