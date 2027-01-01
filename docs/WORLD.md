# A fixed-tick 2D game world

Run `pixi run game-rules-demo`. A mass hangs from a hinge. An extra
downward force on tick 1 raises the measured load from 10 to 30. The
[host](../examples/game_rules.mojo) evaluates a prepared Poem verb after
each physics tick.

<pre data-mojj="mojj"><code><em>overload</em> <em>is</em> (<strong>sqrt</strong> <ins>of</ins> (<strong>identity</strong> <strong>dot</strong> <strong>identity</strong>)) <strong>greater</strong> <strong>20:</strong></code></pre>

Pass it the two components of the reaction force. If it returns true,
queue the break immediately. The joint disappears at the start of tick 2,
even when a single display frame covers all three ticks.

For a more demanding scene, run `pixi run platform-demo`. A ball hits
the top of a stack on a hinged platform. The [measured tradeoffs](PLATFORM.md)
between penetration and settling depend on the number of substeps and
solver sweeps. Run `pixi run test-dynamics` for the regression checks.

## Drive the clock

```mojo
from mojj.collisions import Shape2D
from mojj.physics import Body2D, Vec2
from mojj.world import TickClock, World2D


def main() raises:
    var w = World2D()
    var zero = Vec2(0, 0)
    _ = w.add(Body2D(zero, zero, 0, 0, 0), Shape2D.plane(Vec2(0, 1)))
    var ball = w.add(
        Body2D(Vec2(0, 1), zero, 1, 2, 0), Shape2D.disk(1),
        restitution=0.5,
    )
    w.impulse(ball, Vec2(0, 3), 0)
    var clock = TickClock(w.dt)
    for _ in range(30):
        for _ in range(clock.due(1.0 / 30)):
            w.step()
    print(w.tick, w.body(ball).position.y)
```

The host owns elapsed time, input and rendering. `due` retains fractional
time. Consume every tick it returns. At 60 ticks per second, the example
takes 60 steps in 30 frames. The clock imposes no catch-up cap. Keep
`dt` fixed for replay. Copy the whole world for a checkpoint, including
its pending commands, event history and warmed constraints. Preserve
the host clock and any game-rule state separately. The tests compare
poses, velocities and ordered events on the same build at 30, 60 and
144 Hz, including a stall. Cross-platform bitwise replay is untested.

`Body2D` takes a center position, linear velocity, inverse mass, inverse
inertia and angular velocity. Use consistent length and mass units, seconds
and radians. Zero inverse mass and inertia give an immovable support at
rest. Prescribed velocities move a locked support. Each body carries one
[disk, box or plane](COLLISIONS.md). Box dimensions are half extents.
Use `world.angle(id)` for the unwrapped orientation. `body(id)` returns a
copy. Body and joint IDs belong to their issuing world and its snapshots.

* `impulse(id, vector, tick)` acts once at the center. `force(id, vector,
  tick, duration)` acts for that many whole ticks. Both are applied in
  enqueue order at their scheduled tick, with forces integrated per substep.
* `distance(a, b, length)` joins centers. Choose a positive length and
  distinct centers. `hinge(a, b, anchor)` takes a world point. Optional
  `lower` and `upper` limit the unwrapped angle of B minus A. Each stop
  limits relative speed to the angle remaining in the substep. Coupled
  rows and position repair can still leave some drift. A positive
  `max_torque` enables the `motor_speed` target. Linked bodies skip mutual
  contact. Use `anchor_error` to measure drift.
* `load` returns the linear impulse on B summed across substeps and divided
  by the completed tick duration. `torque` uses the signed motor and stop
  impulses. Both exclude position repair. Read them before detaching.
* `queue_break` targets the next step. `detach` and `remove` act immediately.
  Removing a body ends its contacts and detaches its joints. Generation
  checks reject stale handles. Queued commands for retired generations
  increment `stale_commands` when consumed.

## How each substep works

The serial solver visits pairs in slot order. Axis-aligned bounds reject
distant pairs before narrow-phase clipping. Set `pruning = False` to run
the exhaustive control. This still enumerates pairs quadratically. The
world suppresses a buried box face when an adjacent stationary box covers
it completely. A single continuous floor avoids feature changes at seams.

Gravity and applied forces change velocities before the
[impulse solve](PHYSICS.md). Friction mixes by geometric mean and bounce
by maximum. For each normal, the incoming speed sets a restitution target
only above the cutoff (default 0.5). A tangent is limited by the current
normal impulse. Matching features reuse impulses only when their normals
and local anchors remain close. `warm_start` controls contacts.
`warm_joints` projects the preceding distance impulse onto the current
axis when the substep duration matches. Hinges start cold.

When a dynamic body has another contact or joint, the solver handles
the two normal impulses of a supporting face together. It checks which
points carry load and falls back to scalar updates if the system is
ill-conditioned. The [ten-box test](../tests/test_blocks.mojo) checks
settling and contact stability. Isolated pairs keep the original
normal and friction order because changing that order increased creep
on a [shallow ramp](MOTION.md). Tangents still update individually.

A separate velocity solve repairs one quarter of overlap beyond 0.001
per substep, capped at 2 length units/s. Its contribution goes into the
pose only. The default is one substep and eight sweeps. Faster bodies
can tunnel. Enable `sweep_disks` for a disk against stationary planes and
boxes. The sweep includes corrective motion in the path, stops at the
first hit and drops the remaining flight time. A disk already touching a
wall can slide or separate. If the contact solver leaves it moving into the
wall, the sweep holds its position for that substep.
The next substep resolves the impulse. Moving targets and box sweeps
need a different treatment. See the [motion checks](MOTION.md).

With `allow_sleep`, connected dynamic bodies can sleep after half a
second below 0.001 in linear and angular speed. This applies to both
physical and corrective motion in every substep. A shared fixed support
does not connect islands. Commands, new or lost contacts, changes of
gravity and moving supports wake participants. Motors and loaded joints
stay active to keep load readings meaningful. Sleeping is off by default.

## Inspect and analyze

Read `events` in write order. Each record contains the run, zero-based
tick and substep, ordered body handles, material IDs and contact feature.
`BEGIN` and `END` describe the lifetime of a contact point. A closing
point with positive impulse emits `IMPACT` when new or above cutoff.
Use only that kind for impact analysis. An end record carries zero
speeds and impulse. The bounded log retains its prefix on overflow and
sets `overflow`. Size `event_limit` before collecting a run.

`mojj.contact_log.contact_table(world)` exports a [typed table](TABLES.md)
with integer IDs, the normal, local anchors, signed before and after
speeds (positive on separation), impulse, friction, coupling, cutoff
and the physical solver residual. The two speeds refer to the same
geometry before warm starting and after the final physical pass.
`world.calibration(first, second)` selects one unordered material pair,
counts other materials and reports one primary rejection reason per hit.
Only fresh, above-cutoff, frictionless hits with no other active
constraints on either moving body qualify. The table and calibration
both reject a truncated log. A replay supplies no new observations.

The [example](../examples/game_rules.mojo) recovers restitution 0.5 from
three eligible hits with a through-origin fit. See [paired statistics](STATS.md)
for the free-intercept control and whole-run resampling.

Per-tick counters include narrow-phase calls (`tested_pairs`), warm
matches, peak overlap, physical row visits and the largest projected
impulse residual. Turn on `profile` to measure the major phases separately
in `times`. Timing adds overhead. The [workloads](WORKLOADS.md) compare
stack stability and chain stretch at several solver budgets. The optional
[Box2D comparison](BOX2D.md) checks disk impacts and measures the motion
that remains in a ten-box stack.

A failed step can have consumed input or changed state. For recoverable
simulation errors, advance a copy and keep it only on success.
