# Rigid bodies for games

Research snapshot, 1 January 2027 · [Proposed experiments](../plans/dynamics-and-statistics.md)

A useful first game test is a ball knocking a stack of boxes off a hinged
platform. It needs contact persistence at rest, transfer of momentum on impact,
angular response, friction and a joint. Start in 2D with a fixed clock and
replayable inputs. A renderer can consume the poses later.

## What sets the bar

| Evidence | What to borrow or test |
| --- | --- |
| [Box2D 3.2 release report](https://box2d.org/posts/2026/10/box2d-3.2/) and [simulation manual](https://box2d.org/documentation/md_simulation.html) | Contact recycling was the largest component in Catto's reported speedup breakdown. Give contact points persistent feature IDs, measure cache churn, and record inputs for replay. The report measures Box2D on its own workloads. |
| [Solver2D experiments](https://box2d.org/posts/2024/02/solver2d/) and [BepuPhysics substepping](https://docs.bepuphysics.com/Substepping.html) | Sequential impulses give a small reference implementation. Compare extra velocity sweeps with smaller integration steps. Reusing local contact anchors saves collision work but may miss new contacts. Test a spinning corner and a fast projectile separately. |
| [XPBD](https://mmacklin.com/xpbd.pdf) | For elastic links, compliance and a running multiplier give a more useful stiffness control than a fixed fraction of position error per pass. Keep this as a comparison for soft joints. Measure rebound separately when correcting positions. |
| [Augmented Vertex Block Descent, SIGGRAPH 2025](https://graphics.cs.utah.edu/research/projects/avbd/) | This method updates bodies in blocks and uses an augmented Lagrangian for hard constraints. Its GPU experiments make it a candidate for stiff assemblies and large mass ratios. Revisit it if the reference solver stretches long chains or needs too many sweeps. |
| [Exact reduced Coulomb friction, SCA 2026](https://www.cs.ubc.ca/research/fbf-friction/) | Splitting the nonlinear friction coupling from an inner cone problem targets static support and stick-slip. Test a slowly tilting ramp and a masonry arch. Measure creep below the slip angle and motion above it. |
| [Lodos-v2, November 2026 preprint](https://arxiv.org/abs/2611.08868) | A sequence of convex relaxations addresses friction artifacts in high-throughput GPU mesh simulation. Its target differs from the latency of one interactive world. Require evidence on that workload before pursuing it. |

These answer different questions. An exact friction law describes the model.
A finite iteration budget still leaves numerical error. No cross-engine
speed ranking follows from these papers.

## Godot and Bevy — who owns the next tick?

**Godot.** [RigidBody2D](https://docs.godotengine.org/en/stable/classes/class_rigidbody2d.html)
gives the simulation ownership of motion. The direct-state callback is
where a game can intervene. Collision signals depend on monitoring and
the reporting limit. [PhysicsDirectBodyState2D](https://docs.godotengine.org/en/stable/classes/class_physicsdirectbodystate2d.html)
exposes velocities at a contact and the contact impulse. These are useful
observations for Poem. The API alone does not supply a matched before/after
pair for fitting restitution. Capture those phases explicitly.

There is a concrete alternative to feature IDs in the
[Godot Physics 2D source, 4.6](https://github.com/godotengine/godot/blob/4.6-stable/modules/godot_physics_2d/godot_body_pair_2d.cpp#L44-L68).
When the two local anchors are close enough to their previous positions,
the solver carries forward the normal, tangent and bias impulses. Compare
this with feature matching on a box sliding across a seam. Count dropped
matches and incorrect transfers of warm impulses to a new point.
[Godot's Jolt integration](https://docs.godotengine.org/en/stable/tutorials/physics/using_jolt_physics.html)
is the 3D reference. It documents unsupported joint settings, a reason
to test each advertised joint parameter against measured behavior.

**Bevy.** [Bevy's fixed-step example](https://bevy.org/examples/movement/physics-in-fixed-timestep/)
separates input collection, fixed simulation ticks and interpolated display
poses. A frame can contain zero or several ticks. Two different integrations
show where to put the state.

* [Avian](https://docs.rs/avian2d/latest/avian2d/) exposes physics through
  Bevy entities and components. Its [solver](https://docs.rs/avian2d/latest/avian2d/dynamics/solver/struct.SolverPlugin.html)
  prepares a compact working set for awake dynamic and kinematic bodies,
  substeps with soft impulses and relaxation, then applies restitution
  and writes back. A public body handle need not be an index into that
  temporary working set.
* [Rapier's Bevy plugin](https://docs.rs/bevy_rapier2d/latest/bevy_rapier2d/plugin/enum.PhysicsSet.html)
  separates synchronization, simulation and writeback. A
  [physics context](https://rapier.rs/docs/user_guides/bevy_plugin/simulation_structures/)
  groups the underlying world state. This is the smaller boundary for a
  standalone Mojo library that might later serve several hosts.

**Proposed contract.** Give each world its own clock, stable body handles
with generation checks, caches and tick-indexed commands. Consume each
one-shot impulse exactly once at its tick. Apply sustained forces for
their specified duration. Publish poses and ordered events after the tick.
Let a display interpolate two snapshots without writing back. A bounded
event buffer must flag truncation so a statistical analysis can reject an
incomplete run. Keep host adapters outside the first implementation.

**Acceptance.** Play identical tick-stamped commands under 30, 60 and 144 Hz
display schedules with a fixed 60 Hz simulation. Include a one-shot hit,
a sustained push and a frame stall. At the same completed tick require
identical state and event sequences on the same build. Ensure that a
deleted body's queued command cannot affect a new body reusing its slot.
Test a reporting limit of one on a two-contact case. The overflow flag
must change, while the physical response stays the same.

## Build the smallest credible reference

1. **Single impact.** Store position, angle, linear and angular velocity,
   inverse mass and inverse inertia per body. Use zero inverse values for
   static bodies. Start with disks and a plane. For an isolated hit let
   n point from A to B and let u be B's contact velocity minus A's, projected
   onto n. Compute each contact velocity as v + ω × r. For u < 0 the impulse is

   `j = −(1 + e) u / (invMassA + invMassB + invIA (rA × n)² + invIB (rB × n)²)`.

   Skip an immovable pair. Apply −jn to A and +jn to B, including their
   torques. Two unit disks approaching at +1 and −1 with e = 0.5 give
   j = 1.5 and leave at −0.5 and +0.5. A separating pair gets no fresh
   impact impulse. Check an off-center box hit against angular momentum
   about a fixed world origin.
2. **Persistent contacts.** Use an exhaustive pair loop as a collision oracle.
   Add disk–box tests in box-local coordinates, including a nearest-face
   fallback for a disk center inside the box. For box pairs use oriented
   separating axes and clipped manifolds with up to two
   points per box pair. Keep local anchors and match by body, shape and
   feature, invalidating stale points. At each fixed tick integrate external
   forces, prepare [constraint rows](constraint-solvers.md), warm start,
   solve and advance poses. Cache a restitution target from the incoming
   speed before warm starting. Suppress bounce below a speed threshold.
   Use a separate, capped overlap correction with a small tolerated gap.
   Emit begin, end and impact events in stable order. Capture the
   [calibration fields](statistical-computing.md) while contact rows and
   pre-solve velocities are available.
3. **Game workload.** Add a distance joint, then a hinge with limits and a
   capped motor. Exercise the platform scene. Add broad-phase pruning and
   compare all candidate sets against the oracle for missed overlaps. Measure
   sleeping and wake propagation on connected bodies. Add swept disk versus
   static wall time of impact before promising projectile support. Substeps
   alone cannot guarantee detection.

## How to choose the next solver

Run at a fixed 1/60 s tick. Compare one step with eight sweeps, four
substeps with two sweeps each and eight substeps with one sweep each.
Record which contacts are refreshed. First compare equal row visits,
then compare at equal elapsed budgets. Count broad phase, narrow phase,
constraint preparation, solve and integration separately. Include the
cost of replay logging consistently. Compare against a pinned Box2D build
on matched scenes and material rules, allowing for differences in contact
models. Publish hardware, precision, compiler, scene sizes and seeds.

| Scene | What would change the design |
| --- | --- |
| A box resting flat, then ten stacked boxes | Record peak overlap, settled speed and contact churn. Try a coupled two-point normal solve if boxes rock despite stable feature matching. |
| A chain with a heavy end weight | Sweep mass ratios from 1 to 1,000. Plot maximum joint stretch against p95 tick time before choosing substeps or a different solver. |
| Box on a ramp | With tipping excluded, compare the onset of sliding against tan θ = μ. Record displacement below threshold separately from kinetic slip. |
| Thin wall, fast disk | Count missed hits over starting phases. A missed hit with no generated contact belongs to collision detection. |
| Replayed platform | Compare ordered events and per-tick state hashes on the same build. Restore caches along with bodies for mid-run replay. Cross-platform equality needs a separate test. |

Start with a serial Mojo reference. Expose pairs, contact geometry and
event columns to Poem as arrays. Keep mutable world ownership, cache
lifetimes and update order explicit. The [three-body example](constraint-solvers.md)
shows exactly where an apparently convenient array formulation changes the answer.
