import GateBasis
import Observations

/-!
Wire a Boolean circuit using only the linked NAND definition and input bits.
The decoder observes the answer by giving it two different probes.
-/
namespace ObservedGate
open Bracket Bracket.Term GateBasis Observations LinkedBits

variable {ι : Type} {w : Env} (laws : LinkedBits.Laws w)

def network (w : Env) (pins : ι → Term) : GateBasis.Expr ι → Term
  | .input i => pins i
  | .gate x y => w "nand" ·ₐ network w pins x ·ₐ network w pins y

include laws in
theorem reduces (inputs : ι → Bool) (e : GateBasis.Expr ι) :
    network w (fun i => bit w (inputs i)) e ↠ bit w (eval nand inputs e) := by
  induction e with
  | input i => exact .refl _
  | gate x y hx hy =>
    exact .trans (.app (.app (.refl _) hx) hy) (nand_reduces laws _ _)

include laws in
theorem complete {n : Nat} (f : (Fin (n+1) → Bool) → Bool)
    (inputs : Fin (n+1) → Bool) (answer : Bool) :
    ReadsBit (network w (fun i => bit w (inputs i)) (synthesize f)) answer ↔
      answer = f inputs := by
  have p := reduces laws inputs (synthesize f)
  rw [GateBasis.complete] at p
  have r := read_bit laws (f inputs)
  constructor
  · exact fun h => unique_bit ⟨_, p, .refl _⟩ h r
  · rintro rfl
    exact .trans (.app (.app p (.refl _)) (.refl _)) r

end ObservedGate

#print axioms ObservedGate.reduces
#print axioms ObservedGate.complete
