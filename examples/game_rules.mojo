"""The game owns the rule. Physics reports loads and accepts tick commands."""

import mojj as jj
from std.testing import assert_equal, assert_true
from mojj.collisions import Shape2D
from mojj.physics import Body2D, Vec2
from mojj.stats import paired_moments, through_origin
from mojj.world import ContactEvent, TickClock, World2D
from mojj.contact_log import contact_table


def break_rule() raises:
    var zero = Vec2(0, 0)
    var world = World2D(gravity=Vec2(0, -10), substeps=4)
    var pin = world.add(Body2D(Vec2(0, 2), zero, 0, 0, 0), Shape2D.disk(0.1))
    var mass = world.add(Body2D(zero, zero, 1, 1, 0), Shape2D.box(0.5, 0.5))
    var hinge = world.hinge(pin, mass, Vec2(0, 2))
    world.force(mass, Vec2(0, -20), 1, 1)
    var clock = TickClock(world.dt)
    # The predicate is compiled once. Compare the magnitude of the
    # measured reaction to 20 force units after each completed tick.
    comptime Overload = jj.Expr["(sqrt of (identity dot identity)) greater 20:"]
    var queued = False
    for _ in range(clock.due(3 * world.dt)):
        world.step()
        if not queued:
            var reaction = world.load(hinge)
            var components: List[Float64] = [reaction.x, reaction.y]
            var should_break = Overload.monad(jj.Noun(components)).as_bool()
            print("tick", world.tick - 1, "vertical load", reaction.y, "break", should_break)
            assert_equal(should_break, world.tick == 2)
            if should_break:
                world.queue_break(hinge)
                queued = True
            assert_equal(world.breaks, 0)
    assert_equal(world.tick, 3)
    assert_equal(world.breaks, 1)
    assert_true(world.body(mass).velocity.y < 0)
    world.step()
    assert_equal(world.breaks, 1)
    print("joint broke once on tick 2")


def calibrate() raises:
    # Three independent disks share only a static plane.
    var zero = Vec2(0, 0)
    var world = World2D(gravity=zero)
    _ = world.add(
        Body2D(zero, zero, 0, 0, 0), Shape2D.plane(Vec2(0, 1)), friction=0, material=1,
    )
    for i in range(1, 4):
        var v = Float64(i)
        var disk = Body2D(Vec2(3 * v, 1), Vec2(0, -v), 1, 2, 0)
        _ = world.add(disk, Shape2D.disk(1), restitution=0.5, material=2)
    assert_equal(contact_table(world).row_count(), 0)
    world.step()
    var events = contact_table(world)
    var impacts = events.rows_where(
        jj.Expr["equal"].dyad(events.column("kind").as_noun(), jj.Noun(ContactEvent.IMPACT))
    )
    assert_equal(impacts.row_count(), 3)
    assert_equal(impacts.column("tick").as_noun().as_ints()[0], 0)
    assert_equal(impacts.column("before").as_noun().as_floats()[2], -3.0)
    assert_true(impacts.column("fresh").as_noun().as_bools()[0])
    var hits = world.calibration(1, 2)
    ref x = hits.approaches
    ref y = hits.rebounds
    var measured = through_origin(x, y)
    var free = paired_moments(x, y).fit()
    var sample = jj.Expr["laminate"].dyad(jj.Noun(x), jj.Noun(y))
    comptime Bounce = jj.Expr["(head dot tail) divide (head dot head)"]
    var estimate = Bounce.monad(sample).as_float()
    assert_equal(len(x), 3)
    assert_equal(estimate, 0.5)
    assert_equal(measured, estimate)
    assert_equal(free.slope, estimate)
    assert_equal(free.intercept, 0.0)
    print("eligible impacts", len(x), "estimated restitution", estimate)


def main() raises:
    break_rule()
    calibrate()
