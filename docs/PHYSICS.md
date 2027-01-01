# Measuring a collision with Mojj

Run `pixi run physics-demo` to collide two unit disks at three speeds.
The [example](../examples/impacts.mojo) measures how fast the disks
approach and separate. It uses the [Mojo velocity solver](../src/mojj/physics.mojo)
for each impact and a Mojj phrase to estimate restitution from all three.

```text
approach 1 rebound 0.5 impulse 0.75
approach 2 rebound 1.0 impulse 1.5
approach 3 rebound 1.5 impulse 2.25
estimated restitution 0.5
offset control through origin 0.5428571428571429
free slope 0.5 intercept 0.10000000000000009
```

Each column of the sample matrix represents one collision. The first
row holds the approach speeds and the last holds the rebound speeds.
The fit assumes zero rebound at zero approach speed. It needs at least
one nonzero approach speed.

<pre data-mojj="mojo"><code>var x = jj.Noun(approaches)
var y = jj.Noun(rebounds)
var samples = jj.Expr["<strong>laminate</strong>"].dyad(x, y)
comptime Bounce = jj.Expr["(<strong>head</strong> <strong>dot</strong> <strong>tail</strong>) <strong>divide</strong> (<strong>head</strong> <strong>dot</strong> <strong>head</strong>)"]
var estimate = Bounce.monad(samples).as_float()</code></pre>

What if a sensor always reads 0.1 too high? The example adds that offset
to a copy of the rebound speeds. Forcing the line through zero now
overestimates restitution. Applying `identity minus mean` to each row
before the same fit recovers the slope of 0.5. The difference between
the mean rebound and the slope times the mean approach reveals the
sensor offset.

Only isolated, frictionless, central hits enter this example. On a
rotating body, measure velocity at the contact point. Another simultaneous
constraint on the same moving body can change the measured rebound.

## Solve a contact

```mojo
from mojj.physics import Body2D, ImpulseRow, Vec2, add_disk_contact, solve_impulses


def main() raises:
    var bodies: List[Body2D] = [
        Body2D(Vec2(-1, 0), Vec2(1, 0), 1, 2, 0),
        Body2D(Vec2(1, 0), Vec2(-1, 0), 1, 2, 0),
    ]
    var rows = List[ImpulseRow]()
    add_disk_contact(rows, bodies, 0, 1, 1, 1, restitution=0.5)
    var impulses = solve_impulses(bodies, rows)
    print(impulses[0], bodies[0].velocity.x, bodies[1].velocity.x)
```

This prints `1.5 -0.5 0.5`. Body arguments are center position,
linear velocity, inverse mass, inverse moment of inertia and angular
velocity in radians per unit time. Zero inverse values prevent impulses
from changing the corresponding velocity. A stationary floor also needs
zero linear and angular velocities.

* `add_disk_contact` takes two index/radius pairs. A gap adds no row.
  Coincident centers have no unique normal and raise an error.
* `add_plane_contact` takes a plane index, normal, disk index and radius.
  The plane passes through its body's center. The normal points toward
  free space. Both contact helpers use positive radii.
* `ImpulseRow.contact(bodies, a, b, point, normal, restitution)` accepts world
  coordinates and normalizes the direction from A to B. The normal
  impulse pushes the bodies apart. A separating pair receives no
  additional impulse when solved alone. Restitution defaults to zero
  and must lie in [0, 1].
* `ImpulseRow.distance(bodies, a, b)` constrains the relative velocity
  along the line joining the centers. It can pull or push. It does
  not restore a prescribed length after drift.

## Ordering and limits

`solve_impulses(bodies, rows, sweeps=1, bounce_threshold=0.0)` changes
velocities at fixed poses. Rebuild rows when geometry or body indices
change. For a closing speed strictly above the threshold the solver
computes the rebound target once, before any row changes either body's
velocity. Subsequent rows see updated velocities. Repeating a sweep
inside one solve preserves the target and the running impulse totals.
Calling the solver again starts a new solve with new initial speeds.

For a custom row, supply both indices, a unit axis, both signed lever
arms, target relative speed, lower and upper impulse bounds containing
zero, and restitution. Each lever arm is the cross product of the offset
from that body's center to the contact point with the axis. A central
impact has zero lever arms. Use zero restitution for a driven row.
Each sweep projects the accumulated impulse into the bounds and applies
only the difference.
The result contains one signed total per input row, including zero for
immovable pairs. Invalid input or a nonfinite update raises an error
without changing the caller's bodies.

For a pure angular row, use axis (0, 0) and both arms equal to one.
Its speed is the difference in angular velocities. The effective mass
calculation then uses only inverse inertias.

For warm starting and friction, call `solve_rows` with a list of `RowSeed`
values. Use `RowSeed(initial, -1, 0)` for independent rows. A tangent
references an earlier normal on the same two bodies and supplies μ.
The solver projects its total against ±μ times the current normal
impulse, intersected with the tangent’s own bounds. It samples approach speeds before applying any initial guesses.
The residual is the largest absolute projected impulse change one more
row visit would make in the final state.

These functions operate on velocities. The [world](WORLD.md) handles
pair selection, pose integration, overlap correction and contact caching.
Run `pixi run test-physics` for analytic impact, rotation,
joint, error handling and three-body ordering checks.
