# Finding contact points

Use [`mojj.collisions`](../src/mojj/collisions.mojo) to query two poses
without changing either body. Each pose consists of a `Body2D`, a shape
and a counterclockwise angle in radians. The body's position is the
shape's local origin.

* `Shape2D.disk(radius)` and `Shape2D.box(half_width, half_height)` take
  positive finite dimensions. A box with half extents 2 and 1 is 4 by 2.
* `Shape2D.plane(normal)` normalizes the local direction pointing into free
  space. The plane passes through the body position. Its other side is solid.

`contacts(a, shape_a, angle_a, b, shape_b, angle_b)` returns zero, one
or two contacts, including tangencies. Each contact has a world-space
`point` halfway between the two surface witnesses, a unit `normal`
oriented so positive impulse pushes B away from A, and a nonnegative
penetration `depth`. Pass the point and normal to
[`ImpulseRow.contact`](PHYSICS.md) in the same body order.

A disk centered inside a box exits through the nearest face. Coincident
disks use a deterministic world +x normal in this query. The older
`add_disk_contact` solver helper raises for coincident centers. Two
planes generate no contacts.

## Matching a contact on the next tick

Use the ordered body and shape identities together with `feature`.
For two boxes, the least overlap among the four face axes determines a
reference face. Clipping the opposing edge against its sides gives at
most two points. A surviving endpoint identifies the incident vertex
and reference face. A new endpoint identifies the incident face and
reference vertex. The integer thus tracks geometry as the boxes slide.
It can change when the supporting features change. Avoid matching by
list position, and invalidate cached impulses when replacing a shape.

`may_overlap` takes the same arguments as `contacts`. It compares
axis-aligned bounds for finite shapes and retains every plane pair for
the narrow phase. The test can admit separated shapes. The exhaustive
[grid test](../tests/test_collisions.mojo) checks that no contacting
pair is discarded. It also checks box intersection with an independent
edge-crossing and containment test.

## Sweeping a disk

`disk_toi(disk_body, disk, wall_body, wall_shape, wall_angle, dt)`
returns the earliest contact time in seconds in the closed interval
from zero to `dt`, or positive infinity for a miss. Initial touch or
overlap returns zero even if the disk is moving away. The caller handles
the response and any remaining time. The disk moves with constant linear
velocity and the plane or box must have zero linear and angular velocity.

A box sweep intersects the center ray with offset face segments and
corner circles. Testing only an expanded rectangular bound would report
early hits near corners. Like the discrete queries, this uses Float64
arithmetic. Gaps within approximately `8e-15` times the largest finite
half extent count as touching. A corner sweep treats distances within
`2e-15` times the largest absolute component of the local corner offset
from tangency as grazing. Keep scene coordinates and travel distances
small enough to resolve the features that matter.
