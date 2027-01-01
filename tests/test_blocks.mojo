"""Two-point support under rolling, separation, redundant rows and stacking."""

from std.math import hypot, inf
from std.testing import assert_equal, assert_true
from mojj.collisions import Shape2D
from mojj.physics import Body2D, ImpulseRow, RowSeed, Vec2, _solve_blocks
from mojj.world import BodyID, ContactEvent, World2D


def pair(v: Float64, w: Float64, left: Float64, right: Float64) raises:
    var zero = Vec2(0, 0)
    var bodies: List[Body2D] = [
        Body2D(zero, zero, 0, 0, 0), Body2D(zero, Vec2(2, v), 1, 2, w),
    ]
    var rows = List[ImpulseRow]()
    var seeds = List[RowSeed]()
    for x in [-1, 1]:
        var p = Vec2(Float64(x), 0)
        seeds.append(RowSeed(3, -1, 0))
        rows.append(ImpulseRow.contact(bodies, 0, 1, p, Vec2(0, 1)))
        seeds.append(RowSeed(-1, len(rows) - 1, 0.5))
        var tangent = ImpulseRow.contact(bodies, 0, 1, p, Vec2(1, 0))
        tangent.lower = -inf[DType.float64]()
        rows.append(tangent)
    # Normal effective inverse mass [[3,-1],[-1,3]]. Stale impulses
    # must be released for either or both separating endpoints.
    var solved = _solve_blocks(bodies, rows, seeds, 1, 0, [0])
    assert_equal(solved.totals[0], left)
    assert_equal(solved.totals[2], right)
    assert_equal(solved.totals[1], -0.5 * left)
    assert_equal(solved.totals[3], -0.5 * right)
    assert_equal(solved.residual, 0.0)


def singular() raises:
    var zero = Vec2(0, 0)
    var bodies: List[Body2D] = [
        Body2D(zero, zero, 0, 0, 0), Body2D(zero, Vec2(0, -2), 1, 0, 0),
    ]
    var rows = List[ImpulseRow]()
    for x in [-1, 1]:
        rows.append(ImpulseRow.contact(bodies, 0, 1, Vec2(Float64(x), 0), Vec2(0, 1)))
    var solved = _solve_blocks(bodies, rows, List[RowSeed](), 1, 0, [0])
    assert_equal(solved.totals[0], 2.0)
    assert_equal(solved.totals[1], 0.0)
    assert_equal(bodies[1].velocity.y, 0.0)


def stack() raises:
    var world = World2D(substeps=4, sweeps=2, event_limit=100000)
    var zero = Vec2(0, 0)
    _ = world.add(Body2D(zero, zero, 0, 0, 0), Shape2D.plane(Vec2(0, 1)))
    var boxes = List[BodyID]()
    for i in range(10):
        var body = Body2D(Vec2(0, Float64(i) + 0.5), zero, 1, 6, 0)
        boxes.append(world.add(body, Shape2D.box(0.5, 0.5)))
    for tick in range(180):
        world.step()
        assert_true(world.peak_depth < 0.002)
        if tick >= 120:
            for id in boxes:
                var b = world.body(id)
                assert_true(hypot(b.velocity.x, b.velocity.y) < 1e-4)
                assert_true(abs(b.angular_velocity) < 1e-8)
    var begins = 0
    for event in world.events:
        if event.kind == ContactEvent.BEGIN:
            begins += 1
        assert_true(event.kind != ContactEvent.END)
    assert_equal(begins, 20)
    assert_true(not world.overflow)


def main() raises:
    pair(-2, 0, 1, 1)
    pair(0, 3, 1, 0)
    pair(0, -3, 0, 1)
    pair(1, 0, 0, 0)
    singular()
    stack()
    print("PASS two-point active sets, friction limits, singular fallback and stack")
