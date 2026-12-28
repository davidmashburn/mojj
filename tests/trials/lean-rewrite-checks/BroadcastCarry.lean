import BroadcastTrace

/-!
Model of the final `_broadcast_arrays` odometer. Axes and digits are fastest
first, as in the native axes list; the innermost run is handled separately.
`carry` follows the increment/break and subtract/reset branches literally.
Offsets use mathematical naturals: under the proved invariant every subtraction
is exact. The full-trace theorem uses the product of outer extents as its run
count. `nativeCountVisits_eq_trace` also states the exact count/inner-width
precondition needed to use the native loop's output element count.

Machine overflow, Mojo range/Int semantics, shape validation, plan construction,
source bounds, scalar fast paths, and specialized inner-run branches are outside
this model. The inner run is the independent strided `trace [inner]` specification.
No executable Mojo refinement is claimed.
-/
namespace BroadcastCarry

open BroadcastRuns (Axis Offset trace)

structure Digit where
  axis : Axis
  coordinate : Nat
  deriving DecidableEq, Repr

structure State where
  digits : List Digit
  left : Nat
  right : Nat
  deriving DecidableEq, Repr

/-- Increment the fastest remaining coordinate, resetting each exhausted axis. -/
def carry : List Digit → Nat → Nat → State
  | [], left, right => ⟨[], left, right⟩
  | d :: ds, left, right =>
    if d.coordinate + 1 < d.axis.extent then
      ⟨⟨d.axis, d.coordinate + 1⟩ :: ds, left + d.axis.left, right + d.axis.right⟩
    else
      let next := carry ds (left - d.coordinate * d.axis.left)
        (right - d.coordinate * d.axis.right)
      ⟨⟨d.axis, 0⟩ :: next.digits, next.left, next.right⟩

def next (s : State) : State := carry s.digits s.left s.right

def size (axes : List Axis) : Nat := (axes.map Axis.extent).prod

def digits : List Axis → Nat → List Digit
  | [], _ => []
  | a :: axes, k => ⟨a, k % a.extent⟩ :: digits axes (k / a.extent)

def address (side : Axis → Nat) : List Axis → Nat → Nat
  | [], _ => 0
  | a :: axes, k => k % a.extent * side a + address side axes (k / a.extent)

def stateAt (axes : List Axis) (k left right : Nat) : State :=
  ⟨digits axes k, left + address Axis.left axes k, right + address Axis.right axes k⟩

theorem mixed_radix_step (k e : Nat) (positive : 0 < e) :
    (if k % e + 1 < e then
      ((k + 1) % e = k % e + 1 ∧ (k + 1) / e = k / e)
    else ((k + 1) % e = 0 ∧ (k + 1) / e = k / e + 1)) := by
  have bound := Nat.mod_lt k positive
  have hk : k + 1 = e * (k / e) + (k % e + 1) := by
    have := Nat.mod_add_div k e
    omega
  rw [hk, Nat.mul_add_mod, Nat.mul_add_div positive]
  split
  · rename_i h
    rw [Nat.mod_eq_of_lt h, Nat.div_eq_of_lt h]
    simp
  · rename_i h
    have wrap : k % e + 1 = e := by omega
    simp [wrap, Nat.div_self positive]

theorem carry_at (axes : List Axis)
    (positive : ∀ a ∈ axes, 0 < a.extent) (k left right : Nat) :
    next (stateAt axes k left right) = stateAt axes (k + 1) left right := by
  induction axes generalizing k left right with
  | nil => simp [next, stateAt, digits, address, carry]
  | cons a axes ih =>
    have hp : 0 < a.extent := positive a (by simp)
    have ht : ∀ b ∈ axes, 0 < b.extent :=
      fun b hb => positive b (List.mem_cons_of_mem a hb)
    have hs := mixed_radix_step k a.extent hp
    by_cases hn : k % a.extent + 1 < a.extent
    · simp only [hn, ite_true] at hs
      rcases hs with ⟨hm, hd⟩
      simp only [next, stateAt, digits, address, carry, hn, ite_true, hm, hd]
      simp only [Nat.add_mul, Nat.one_mul]
      congr 1 <;> omega
    · simp only [hn, ite_false] at hs
      rcases hs with ⟨hm, hd⟩
      have hl : left + (k % a.extent * a.left + address Axis.left axes (k / a.extent)) -
          k % a.extent * a.left = left + address Axis.left axes (k / a.extent) := by omega
      have hr : right + (k % a.extent * a.right + address Axis.right axes (k / a.extent)) -
          k % a.extent * a.right = right + address Axis.right axes (k / a.extent) := by omega
      have hi := ih ht (k / a.extent) left right
      simp only [next, stateAt] at hi
      simp only [next, stateAt, digits, address, carry, hn, ite_false, hm, hd,
        Nat.zero_mul, Nat.zero_add, hl, hr]
      rw [hi]

def initial (axes : List Axis) (left right : Nat) : State :=
  ⟨axes.map (fun a => ⟨a, 0⟩), left, right⟩

theorem digits_at_zero (axes : List Axis) :
    digits axes 0 = axes.map (fun a => ⟨a, 0⟩) := by
  induction axes with
  | nil => rfl
  | cons a axes ih => simpa [digits] using congrArg (List.cons ⟨a, 0⟩) ih

theorem address_at_zero (side : Axis → Nat) (axes : List Axis) :
    address side axes 0 = 0 := by
  induction axes with
  | nil => rfl
  | cons a axes ih => simpa [address] using ih

theorem stateAt_zero (axes : List Axis) (left right : Nat) :
    stateAt axes 0 left right = initial axes left right := by
  simp [stateAt, initial, digits_at_zero, address_at_zero]

/-- One emitted outer-run base per iteration, followed by the native carry. -/
def walk : Nat → State → List Offset
  | 0, _ => []
  | n + 1, s => (s.left, s.right) :: walk n (next s)

def after : Nat → State → State
  | 0, s => s
  | n + 1, s => after n (next s)

theorem walk_at (axes : List Axis)
    (positive : ∀ a ∈ axes, 0 < a.extent) (n k left right : Nat) :
    walk n (stateAt axes k left right) = (List.range n).map (fun j =>
      (left + address Axis.left axes (k + j), right + address Axis.right axes (k + j))) := by
  induction n generalizing k with
  | zero => rfl
  | succ n ih =>
    rw [walk, carry_at axes positive, ih, List.range_succ_eq_map]
    simp only [List.map_cons, List.map_map, Function.comp_def, Nat.add_zero]
    congr 2
    funext j
    simp only [Nat.add_assoc, Nat.add_comm 1 j]

theorem after_at (axes : List Axis)
    (positive : ∀ a ∈ axes, 0 < a.extent) (n k left right : Nat) :
    after n (stateAt axes k left right) = stateAt axes (k + n) left right := by
  induction n generalizing k with
  | zero => simp [after]
  | succ n ih =>
    rw [after, carry_at axes positive, ih]
    congr 1 <;> omega

/-- Independent nested-loop specification, for arbitrary paired strides. -/
theorem trace_addresses (axes : List Axis) (left right : Nat) :
    trace axes.reverse left right = (List.range (size axes)).map (fun k =>
      (left + address Axis.left axes k, right + address Axis.right axes k)) := by
  induction axes generalizing left right with
  | nil => simp [trace, size, address]
  | cons a axes ih =>
    rw [List.reverse_cons, BroadcastTrace.trace_append, ih]
    simp only [size, List.map_cons, List.prod_cons]
    rw [BroadcastTrace.chunks, List.flatMap_map, List.map_flatMap]
    apply congrArg (fun f => (List.range (axes.map Axis.extent).prod).flatMap f)
    funext i
    simp only [List.map_map, Function.comp_def]
    change trace [⟨a.extent, a.left, a.right⟩]
      (left + address Axis.left axes i) (right + address Axis.right axes i) = _
    rw [BroadcastTrace.trace_inner]
    apply List.map_congr_left
    intro j hj
    rw [List.mem_range] at hj
    have hp : 0 < a.extent := by omega
    simp only [address, Nat.mul_add_mod, Nat.mod_eq_of_lt hj,
      Nat.mul_add_div hp, Nat.div_eq_of_lt hj, Nat.add_zero]
    simp [Nat.mul_comm, Nat.add_comm, Nat.add_left_comm]

/-- The actual increment/reset traversal emits the entire ordered planned trace. -/
theorem walk_eq_trace (axes : List Axis)
    (positive : ∀ a ∈ axes, 0 < a.extent) (left right : Nat) :
    walk (size axes) (stateAt axes 0 left right) = trace axes.reverse left right := by
  rw [walk_at axes positive]
  simpa only [Nat.zero_add] using (trace_addresses axes left right).symm

/-- The native loop executes an inner run at each outer odometer position. -/
def nativeVisits (inner : Axis) (outer : List Axis) (left right : Nat) : List Offset :=
  (walk (size outer) (initial outer left right)).flatMap
    (fun p => trace [inner] p.1 p.2)

theorem nativeVisits_eq_trace (inner : Axis) (outer : List Axis)
    (positive : ∀ a ∈ outer, 0 < a.extent) (left right : Nat) :
    nativeVisits inner outer left right = trace (inner :: outer).reverse left right := by
  rw [nativeVisits, ← stateAt_zero, walk_eq_trace outer positive, List.reverse_cons,
    BroadcastTrace.trace_append]

/-- Count-driven form of the final loop, before separately checking its inner body. -/
def nativeCountVisits (count : Nat) (inner : Axis) (outer : List Axis)
    (left right : Nat) : List Offset :=
  (walk (count / inner.extent) (initial outer left right)).flatMap
    (fun p => trace [inner] p.1 p.2)

theorem nativeCountVisits_eq_trace (count : Nat) (inner : Axis) (outer : List Axis)
    (widthPositive : 0 < inner.extent)
    (positive : ∀ a ∈ outer, 0 < a.extent)
    (countExact : count = inner.extent * size outer) (left right : Nat) :
    nativeCountVisits count inner outer left right =
      trace (inner :: outer).reverse left right := by
  unfold nativeCountVisits
  rw [countExact, Nat.mul_div_right _ widthPositive]
  exact nativeVisits_eq_trace inner outer positive left right

theorem origin_at_period (axes : List Axis)
    (positive : ∀ a ∈ axes, 0 < a.extent) :
    digits axes (size axes) = digits axes 0 ∧
      address Axis.left axes (size axes) = 0 ∧
      address Axis.right axes (size axes) = 0 := by
  induction axes with
  | nil => simp [digits, address]
  | cons a axes ih =>
    have hp : 0 < a.extent := positive a (by simp)
    have ht : ∀ b ∈ axes, 0 < b.extent :=
      fun b hb => positive b (List.mem_cons_of_mem a hb)
    have hi := ih ht
    have hs : size (a :: axes) = a.extent * size axes := rfl
    rw [hs]
    simp only [digits, address, Nat.mul_mod_right, Nat.mul_div_right _ hp,
      Nat.zero_mod, Nat.zero_div, Nat.zero_mul, Nat.zero_add]
    simpa using hi

/-- This includes the carry performed after the final emitted run. -/
theorem final_carry_resets (axes : List Axis)
    (positive : ∀ a ∈ axes, 0 < a.extent) (left right : Nat) :
    after (size axes) (initial axes left right) = initial axes left right := by
  rw [← stateAt_zero]
  rw [after_at axes positive]
  have h := origin_at_period axes positive
  simp only [stateAt, Nat.zero_add, h.1, h.2.1, h.2.2,
    address_at_zero, Nat.add_zero]

#print axioms mixed_radix_step
#print axioms carry_at
#print axioms digits_at_zero
#print axioms address_at_zero
#print axioms stateAt_zero
#print axioms walk_at
#print axioms after_at
#print axioms trace_addresses
#print axioms walk_eq_trace
#print axioms nativeVisits_eq_trace
#print axioms nativeCountVisits_eq_trace
#print axioms origin_at_period
#print axioms final_carry_resets

end BroadcastCarry
