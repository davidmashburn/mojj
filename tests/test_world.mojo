from std.testing import assert_true, assert_equal, assert_raises
from mojj.physics import Body2D, Vec2
from mojj.world import World2D, ContactEvent, TickClock
from mojj.contact_log import contact_table
from mojj.collisions import Shape2D
from mojj.platform import PlatformScene


def body(x: Float64, y: Float64, mass: Float64 = 1.0) -> Body2D:
    return Body2D(Vec2(x, y), Vec2(0, 0), mass, mass * 2, 0)


def test_rest() raises:
    var w = World2D()
    _ = w.add(body(0, 0, 0), Shape2D.plane(Vec2(0, 1)))
    var b = w.add(body(0, 1), Shape2D.disk(1))
    w = w.copy()
    for _ in range(100):
        w.step()
    assert_equal(w.body(b).position.y, 1.0)
    print("PASS resting body")
    assert_equal(w.matched, 1)
    assert_equal(w.events[1].reason, ContactEvent.BELOW_CUTOFF)
    # Bias removal never changes kinetic energy or logged approach speeds.
    var split = World2D(gravity=Vec2(0, 0))
    _ = split.add(body(0, 0, 0), Shape2D.plane(Vec2(0, 1)))
    var disk = split.add(body(0, 0.9), Shape2D.disk(1))
    split.step()
    assert_true(split.body(disk).position.y > 0.9)
    assert_equal(split.body(disk).velocity.y, 0.0)
    assert_equal(len(split.events), 1)


def check_same(a: World2D, b: World2D) raises:
    assert_equal(a.tick, b.tick)
    assert_equal(len(a.events), len(b.events))
    for i in range(len(a.events)):
        var x = a.events[i]
        var y = b.events[i]
        assert_equal(x.tick, y.tick)
        assert_equal(x.run, y.run)
        assert_equal(x.a.generation, y.a.generation)
        assert_equal(x.b.generation, y.b.generation)
        assert_equal(x.material_a, y.material_a)
        assert_equal(x.material_b, y.material_b)
        assert_equal(x.local_a.x, y.local_a.x)
        assert_equal(x.local_a.y, y.local_a.y)
        assert_equal(x.local_b.x, y.local_b.x)
        assert_equal(x.local_b.y, y.local_b.y)
        assert_equal(x.cutoff, y.cutoff)
        assert_equal(x.fresh, y.fresh)
        assert_equal(x.friction, y.friction)
        assert_equal(x.coupled, y.coupled)
        assert_equal(x.reason, y.reason)
        assert_equal(x.residual, y.residual)
        assert_equal(x.normal.x, y.normal.x)
        assert_equal(x.normal.y, y.normal.y)
        assert_equal(x.substep, y.substep)
        assert_equal(x.kind, y.kind)
        assert_equal(x.a.slot, y.a.slot)
        assert_equal(x.b.slot, y.b.slot)
        assert_equal(x.feature, y.feature)
        assert_equal(x.impulse, y.impulse)
        assert_equal(x.before, y.before)
        assert_equal(x.after, y.after)
    for i in range(len(a._bodies)):
        assert_equal(a._bodies[i].position.x, b._bodies[i].position.x)
        assert_equal(a._bodies[i].position.y, b._bodies[i].position.y)
        assert_equal(a._bodies[i].velocity.x, b._bodies[i].velocity.x)
        assert_equal(a._bodies[i].velocity.y, b._bodies[i].velocity.y)
        assert_equal(a._angles[i], b._angles[i])
        assert_equal(a._bodies[i].angular_velocity, b._bodies[i].angular_velocity)


def replay(hz: Int, pruning: Bool) raises -> World2D:
    var w = World2D(substeps=2)
    w.pruning = pruning
    _ = w.add(body(0, 0, 0), Shape2D.plane(Vec2(0, 1)), friction=0)
    var b = w.add(body(0, 2), Shape2D.disk(0.5), restitution=0.5)
    _ = w.add(body(100, 2), Shape2D.box(0.5, 0.5))
    w.impulse(b, Vec2(1, 0), 3)
    w.force(b, Vec2(6, 0), 5, 10)
    var clock = TickClock(w.dt)
    for frame in range(hz * 2):
        if frame >= 2 and frame < 8:
            continue
        var elapsed = Float64(7 if frame == 8 else 1) / Float64(hz)
        for _ in range(clock.due(elapsed)):
            w.step()
    assert_equal(w.tick, 120)
    assert_true(abs(w.body(b).velocity.x - 2) < 1e-12)
    assert_true(len(w.events) > 3)
    return w^


def test_replay() raises:
    var w = replay(60, True)
    check_same(w, replay(30, True))
    check_same(w, replay(144, True))
    check_same(w, replay(60, False))
    var id = w.add(body(-2, 3), Shape2D.disk(0.25))
    w.impulse(id, Vec2(-1, 0), w.tick + 2)
    var snapshot = w.copy()
    for _ in range(20):
        snapshot.step()
        w.step()
        check_same(snapshot, w)


def test_platform_replay() raises:
    var seed = World2D()
    var scene = PlatformScene.build(seed)
    for hz in [30, 60, 144]:
        var display = TickClock(seed.dt)
        var scheduled = seed.copy()
        var direct = seed.copy()
        for frame in range(10 * hz):
            if 3 <= frame < 9:
                continue
            var elapsed = Float64(7 if frame == 9 else 1) / Float64(hz)
            for _ in range(display.due(elapsed)):
                scheduled.step()
                direct.step()
                check_same(scheduled, direct)
                if scheduled.tick == PlatformScene.LAUNCH + 5:
                    # Clone mid-flight with live contacts on the deck.
                    scheduled = scheduled.copy()
        assert_equal(scheduled.tick, PlatformScene.TICKS)
        assert_true(not scheduled.overflow)
        assert_true(scene.drift(scheduled) < 0.01)


def test_events() raises:
    comptime RUN = 9007199254740993  # Would lose precision in a float column.
    var w = World2D(gravity=Vec2(0, 0), run=RUN)
    _ = w.add(body(0, 0, 0), Shape2D.plane(Vec2(0, 1)), friction=0, material=7)
    var a = w.add(body(-2, 1), Shape2D.disk(1), restitution=0.5, material=9)
    var b = w.add(body(2, 1), Shape2D.disk(1), restitution=0.5, material=9)
    w.impulse(a, Vec2(0, -2), 0)
    w.impulse(b, Vec2(0, -3), 0)
    var small = w.copy()
    small.event_limit = 1
    w.step()
    small.step()
    assert_equal(len(small.events), 1)
    assert_true(small.overflow)
    assert_equal(w.body(a).velocity.y, small.body(a).velocity.y)
    assert_equal(w.body(b).velocity.y, small.body(b).velocity.y)
    with assert_raises(contains="overflow"):
        _ = small.calibration(7, 9)
    with assert_raises(contains="overflow"):
        _ = contact_table(small)
    var log = contact_table(w)
    assert_equal(log.column("run").as_noun().as_ints()[0], RUN)
    assert_equal(log.column("b_generation").as_noun().as_ints()[1], a.generation)
    assert_equal(log.column("impulse").as_noun().as_floats()[1], 3.0)
    assert_true(not log.column("coupled").as_noun().as_bools()[1])
    var sample = w.calibration(9, 7)
    assert_equal(len(sample.approaches), 2)
    assert_equal(sample.approaches[0], 2.0)
    assert_equal(sample.rebounds[1], 1.5)
    assert_equal(w.calibration(2, 3).other_material, 2)
    assert_equal(w.events[0].run, RUN)
    w.step()
    assert_equal(w.events[4].kind, ContactEvent.END)
    assert_equal(w.events[4].impulse, 0.0)
    assert_equal(w.events[4].before, 0.0)
    assert_true(not w.events[4].fresh)
    var block = w.add(body(5, 0.5), Shape2D.box(0.5, 0.5))
    w.impulse(block, Vec2(0, -2), w.tick)
    w.step()
    assert_equal(w.calibration(0, 7).rejected[ContactEvent.COUPLED], 2)
    var support = w.add(body(10, 3, 0), Shape2D.disk(0.1))
    var ball = w.add(body(10, 1), Shape2D.disk(1))
    _ = w.distance(support, ball, 2)
    w.impulse(ball, Vec2(0, -2), w.tick)
    w.step()
    assert_equal(w.calibration(0, 7).rejected[ContactEvent.COUPLED], 3)

    # Friction and continued contact both disqualify a measured impulse.
    var rough = World2D(gravity=Vec2(0, 0))
    _ = rough.add(body(0, 0, 0), Shape2D.plane(Vec2(0, 1)))
    var load = rough.add(body(0, 1), Shape2D.disk(1))
    for _ in range(2):
        rough.impulse(load, Vec2(0, -2), rough.tick)
        rough.step()
    var rejected = rough.calibration(0, 0)
    assert_equal(len(rejected.approaches), 0)
    assert_equal(rejected.rejected[ContactEvent.FRICTION], 1)
    assert_equal(rejected.rejected[ContactEvent.PERSISTENT], 1)


def test_loads_and_handles() raises:
    for n in range(1, 5):
        var w = World2D(gravity=Vec2(0, -10), substeps=n)
        var d = Shape2D.disk(0.1)
        var a = w.add(body(0, 2, 0), d)
        var b = w.add(body(0, 0, 0.5), d)
        var joint = w.distance(a, b, 2)
        for _ in range(5):
            w.step()
            assert_true(abs(w.load(joint).y - 20) < 1e-12)
            assert_equal(w.anchor_error(joint), 0.0)
        w.queue_break(joint)
        w.detach(joint)
        var hinge = w.hinge(a, b, Vec2(0, 0))
        w.step()
        assert_equal(w.stale_commands, 1)
        assert_true(abs(w.load(hinge).y - 20) < 1e-12)
        w.impulse(b, Vec2(5, 0), w.tick)
        w.remove(b)
        var other = w.add(body(2, 0), d)
        assert_equal(other.slot, b.slot)
        w.step()
        assert_equal(w.stale_commands, 2)
        assert_equal(w.body(other).velocity.x, 0.0)
        with assert_raises(contains="stale body"):
            _ = w.body(b)
        with assert_raises(contains="stale joint"):
            _ = w.load(hinge)


def test_joint_cache() raises:
    var w = World2D(gravity=Vec2(0, -10), substeps=4)
    var d = Shape2D.disk(0.1)
    var pin = w.add(body(0, 2, 0), d)
    var mass = w.add(body(0, 0), d)
    var joint = w.distance(pin, mass, 2)
    w.force(mass, Vec2(0, -30), 1, 1)
    for n in [4, 4, 1, 8]:
        w.substeps = n
        w.step()
        var expected = Float64(40 if w.tick == 2 else 10)
        assert_true(abs(w.load(joint).y - expected) < 1e-12)
    w.detach(joint)
    var replacement = w.distance(pin, mass, 2)
    assert_equal(joint.slot, replacement.slot)
    assert_equal(w.load(replacement).y, 0.0)
    w.gravity = Vec2(0, 0)
    w.step()
    assert_equal(w.load(replacement).y, 0.0)
    assert_equal(w.body(mass).velocity.y, 0.0)


def test_sleep() raises:
    var w = World2D(gravity=Vec2(0, 0))
    w.allow_sleep = True
    var d = Shape2D.disk(1)
    var a = w.add(body(0, 0), d)
    var b = w.add(body(2, 0), d)
    var c = w.add(body(5, 0), d)
    var isolated = w.add(body(-4, 0), d)
    _ = w.distance(b, c, 3)
    for _ in range(40):
        w.step()
    assert_true(w.sleeping(a) and w.sleeping(b) and w.sleeping(c))
    w.impulse(a, Vec2(3, 0), w.tick)
    w.step()
    assert_true(not w.sleeping(a) and not w.sleeping(b) and not w.sleeping(c))
    assert_true(w.sleeping(isolated))
    assert_true(w.body(c).velocity.x > 0)


def test_sleep_during_correction() raises:
    for substeps in [1, 4]:
        var w = World2D(gravity=Vec2(0, 0), substeps=substeps)
        w.allow_sleep = True
        var shape = Shape2D.disk(0.1)
        var pin = w.add(body(0, 0, 0), shape)
        var bob = w.add(body(4, 0), shape)
        var joint = w.distance(pin, bob, 1)
        # The cap on correction speed makes this take more than half a second.
        for _ in range(40):
            w.step()
        assert_equal(w.body(bob).velocity.x, 0.0)
        assert_true(not w.sleeping(bob))
        for _ in range(200):
            w.step()
        assert_true(w.sleeping(bob))
        assert_true(w.anchor_error(joint) < 1e-6)


def test_sleep_inputs() raises:
    var w = World2D(gravity=Vec2(0, 0))
    w.allow_sleep = True
    var d = Shape2D.disk(0.1)
    var pin = w.add(body(0, 2, 0), d)
    var mass = w.add(body(0, 0), d)
    var other = w.add(body(4, 1), d)
    var joint = w.distance(pin, mass, 2)
    for _ in range(40):
        w.step()
    assert_true(w.sleeping(mass) and w.sleeping(other))
    w.gravity = Vec2(0, -10)
    for _ in range(40):
        w.step()
        assert_true(not w.sleeping(mass))
        assert_true(abs(w.load(joint).y - 10) < 1e-12)
    assert_true(w.body(other).position.y < 0)
    w.dt *= 2
    assert_true(abs(w.load(joint).y - 10) < 1e-12)
    w.profile = True
    w.step()
    assert_true(w.times.prepare + w.times.solve + w.times.integrate > 0)
    w.profile = False
    w.step()
    assert_equal(w.times.prepare + w.times.solve + w.times.integrate, 0)


def test_swept() raises:
    var w = World2D(gravity=Vec2(0, 0))
    var wall = w.add(body(0, 0, 0), Shape2D.box(0.05, 2))
    var disk = w.add(body(-2, 0), Shape2D.disk(0.1), restitution=1)
    w.impulse(disk, Vec2(300, 0), 0)
    var control = w.copy()
    w.sweep_disks = True
    w.step()
    control.step()
    assert_true(control.body(disk).position.x > 2.0)
    assert_true(abs(w.body(disk).position.x + 0.15) < 1e-12)
    w.step()
    assert_equal(w.body(disk).velocity.x, -300.0)
    assert_equal(w.body(wall).velocity.x, 0.0)


def test_swept_initial_contact() raises:
    var w = World2D(gravity=Vec2(0, 0))
    w.sweep_disks = True
    var d = Shape2D.disk(0.125)
    _ = w.add(body(0, 0, 0), Shape2D.box(0.125, 1), friction=0)
    var disk = w.add(body(-0.25, 0), d, friction=0)
    for vx in [0, -3]:
        var free = w.copy()
        free.impulse(disk, Vec2(Float64(vx), 3), 0)
        free.step()
        assert_true(abs(free.body(disk).position.x + 0.25 - Float64(vx) / 60) < 1e-12)
        assert_true(abs(free.body(disk).position.y - 0.05) < 1e-12)
    # The last solver sweep still leaves the lighter disk moving into the wall.
    _ = w.add(Body2D(Vec2(-0.5, 0), Vec2(60, 0), 0.01, 1, 0), d)
    w.step()
    assert_equal(w.body(disk).position.x, -0.25)


def test_motor_stops() raises:
    var zero = Vec2(0, 0)
    for direction in [-1, 1]:
        var w = World2D(gravity=zero)
        var pin = w.add(body(0, 0, 0), Shape2D.disk(0.1))
        var box = w.add(Body2D(zero, zero, 1, 1, 0), Shape2D.box(1, 1))
        var sign = Float64(direction)
        _ = w.hinge(pin, box, zero, -0.1, 0.1, sign * 30, 1800)
        for _ in range(3):
            w.step()
            assert_true(abs(w.angle(box) - sign * 0.1) < 1e-12)


def test_swept_during_correction() raises:
    var w = World2D(gravity=Vec2(0, 0))
    w.sweep_disks = True
    _ = w.add(body(0, 0, 0), Shape2D.plane(Vec2(-0.1, 1)), friction=0)
    var wall = w.add(body(1, 0, 0), Shape2D.plane(Vec2(-1, 0)), friction=0)
    var disk = w.add(body(0, 0.09), Shape2D.disk(0.1), friction=0)
    w.impulse(disk, Vec2(120, 12), 0)
    w.step()
    assert_true(abs(w.body(disk).position.x - 0.9) < 1e-12)
    assert_equal(w.body(disk).velocity.x, 120.0)
    w.step()
    var hits = 0
    for event in w.events:
        if event.a.slot == wall.slot and event.kind == ContactEvent.IMPACT:
            hits += 1
            assert_equal(event.tick, 1)
    assert_equal(hits, 1)
    assert_true(abs(w.body(disk).velocity.x) < 1e-8)


def main() raises:
    test_rest()
    test_replay()
    test_platform_replay()
    test_events()
    test_loads_and_handles()
    test_joint_cache()
    test_sleep()
    test_sleep_during_correction()
    test_sleep_inputs()
    test_swept()
    test_motor_stops()
    test_swept_initial_contact()
    test_swept_during_correction()
    print("PASS replay, events, loads, lifetimes, sleep and swept disk")
