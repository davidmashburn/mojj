"""Motion experiments at a friction threshold, a tile seam and a thin wall."""

from std.math import atan
from std.testing import assert_true, assert_equal
from mojj.collisions import Shape2D
from mojj.joints import rotate
from mojj.physics import Body2D, Vec2
from mojj.world import ContactEvent, World2D


def fixed(p: Vec2) -> Body2D:
    return Body2D(p, Vec2(0, 0), 0, 0, 0)


comptime _MU = 0.5
comptime _RAMP_TICKS = 120
comptime _PHASES = 64


def ramp(slope: Float64, spin: Bool) raises:
    var angle = atan(slope)
    var up = Vec2(-slope, 1).unit()
    var downhill = Vec2(-up.y, up.x)
    var w = World2D()
    _ = w.add(fixed(Vec2(0, 0)), Shape2D.plane(up), friction=_MU)
    var origin = up * 0.25
    var inertia: Float64 = 3.0 / (1 + 0.25 * 0.25) if spin else 0
    var id = w.add(
        Body2D(origin, Vec2(0, 0), 1, inertia, 0), Shape2D.box(1, 0.25),
        angle=angle, friction=_MU,
    )
    for _ in range(_RAMP_TICKS):
        w.step()
    var b = w.body(id)
    var travel = (b.position - origin).dot(downhill)
    var speed = b.velocity.dot(downhill)
    # After the friction cone saturates, a = g (sin(theta) - mu cos(theta)).
    var acceleration = 9.81 * max(0.0, slope - _MU) * up.y
    var duration = Float64(_RAMP_TICKS) * w.dt
    var expected = acceleration * duration * (duration + w.dt) / 2
    assert_true(abs(speed - acceleration * duration) < 1e-10)
    assert_true(abs(w.angle(id) - angle) < 1e-5)
    if not spin:
        # With tipping locked the discrete semi-implicit trajectory is exact.
        assert_true(abs(travel - expected) < 1e-10)
    elif slope < _MU:
        assert_true(abs(travel) < 1e-6)
    else:
        # The freely rotating box can creep during the first solve.
        assert_true(abs(travel - expected) < 0.003)
    if slope > _MU:
        assert_true(speed > 0 and travel > 0)
    assert_true(not w.overflow)
    print("ramp", slope, spin, travel, speed)


def _find(active: List[ContactEvent], e: ContactEvent) -> Int:
    # Slots never recycle during this trial. Each floor tile has its own
    # feature namespace, even when the two boxes have identical dimensions.
    for i in range(len(active)):
        var prior = active[i]
        if prior.a.slot == e.a.slot and prior.b.slot == e.b.slot and prior.feature == e.feature:
            return i
    return -1


def seam(split: Bool, spin: Bool, phase: Float64) raises:
    var w = World2D()
    if split:
        for x in [-2, 2]:
            _ = w.add(fixed(Vec2(Float64(x), -0.5)), Shape2D.box(2, 0.5))
    else:
        _ = w.add(fixed(Vec2(0, -0.5)), Shape2D.box(4, 0.5))
    var id = w.add(
        Body2D(Vec2(-2 + phase, 0.5), Vec2(1, 0), 1, Float64(6 if spin else 0), 0),
        Shape2D.box(0.5, 0.5), friction=0,
    )
    var active = List[ContactEvent]()
    var begins = 0
    var ends = 0
    var matches = 0
    var peak: Float64 = 0
    for _ in range(240):
        w.step()
        peak = max(peak, w.peak_depth)
        matches += w.matched
        for e in w.events:
            var prior = _find(active, e)
            if e.kind == ContactEvent.BEGIN:
                assert_equal(prior, -1)
                active.append(e)
                begins += 1
            elif e.kind == ContactEvent.END:
                assert_true(prior >= 0)
                active[prior] = active[len(active) - 1].copy()
                _ = active.pop()
                ends += 1
            else:
                assert_true(prior >= 0)
        assert_true(not w.overflow)
        w.events.clear()
    var b = w.body(id)
    assert_equal(begins - ends, len(active))
    print("seam", split, spin, phase, b.position.x, b.velocity.x, begins, ends, matches, peak)
    if not split:
        assert_equal(begins, 2)
        assert_equal(ends, 0)
        assert_equal(matches, 478)
    else:
        assert_true(begins > 2 and ends >= 2)
    assert_true(abs(b.position.x - (2 + phase)) < 0.02)
    assert_true(abs(b.velocity.x - 1) < 0.01)
    assert_true(abs(b.position.y - 0.5) < 0.005)
    assert_true(peak < 0.005)


def wall(sweep: Bool, angle: Float64, speed: Float64, offset: Float64) raises:
    var misses = 0
    var impacts = 0
    var crossed = 0
    var center = Vec2(offset, offset)
    for phase in range(_PHASES):
        var w = World2D(gravity=Vec2(0, 0))
        w.sweep_disks = sweep
        _ = w.add(fixed(center), Shape2D.box(0.01, 2), angle=angle)
        var distance = (Float64(phase) + 0.5) / Float64(_PHASES) * speed * w.dt
        var pos = center + rotate(Vec2(-0.11 - distance, 0), angle)
        var v = rotate(Vec2(speed, 12), angle)
        var id = w.add(Body2D(pos, v, 1, 200, 0), Shape2D.disk(0.1), friction=0)
        w.step()
        if sweep:
            var stop = rotate(w.body(id).position - center, -angle)
            assert_true(abs(stop.x + 0.11) < 1e-11)
        # The clamp discards the rest of tick zero. Tick one must resolve
        # the impact, even if a rounded endpoint was just shy of the wall.
        w.step()
        assert_true(not w.overflow)
        if len(w.events) == 0:
            misses += 1
        for event in w.events:
            if event.kind == ContactEvent.IMPACT:
                impacts += 1
                assert_equal(event.tick, 1)
                assert_true(abs(event.impulse - speed) < 1e-8)
        var b = w.body(id)
        if rotate(b.position - center, -angle).x > 0:
            crossed += 1
        if sweep:
            var velocity = rotate(b.velocity, -angle)
            assert_true(abs(velocity.x) < 1e-8 and abs(velocity.y - 12) < 1e-8)
    print("wall", sweep, angle, speed, offset, misses, impacts, crossed)
    if sweep:
        assert_equal(misses, 0)
        assert_equal(impacts, _PHASES)
        assert_equal(crossed, 0)
    else:
        # The final phase ends inside the wall's contact region.
        assert_equal(misses, _PHASES - 1)
        assert_equal(impacts, 1)
        assert_equal(crossed, _PHASES - 1)


def test_exposed_edges() raises:
    # A genuine raised step blocks a crate even with another tile beside it.
    var w = World2D()
    var tile = Shape2D.box(2, 0.5)
    _ = w.add(fixed(Vec2(-2, -0.5)), tile)
    _ = w.add(fixed(Vec2(2, -0.25)), tile)
    var crate = w.add(
        Body2D(Vec2(-1, 0.5), Vec2(1, 0), 1, 0, 0), Shape2D.box(0.5, 0.5), friction=0,
    )
    for _ in range(60):
        w.step()
    assert_true(abs(w.body(crate).position.x + 0.5) < 1e-10)
    assert_true(abs(w.body(crate).velocity.x) < 1e-10)

    # A small box moving inside a real gap must hit the exposed side.
    var gap = World2D(gravity=Vec2(0, 0))
    var block = gap.add(
        Body2D(Vec2(0, -0.5), Vec2(1, 0), 1, 0, 0), Shape2D.box(0.05, 0.05),
    )
    _ = gap.add(fixed(Vec2(-2.15, -0.5)), tile)
    _ = gap.add(fixed(Vec2(2.15, -0.5)), tile)
    for _ in range(10):
        gap.step()
    assert_true(abs(gap.body(block).position.x - 0.1) < 1e-10)
    assert_true(abs(gap.body(block).velocity.x) < 1e-10)


def main() raises:
    print("ramp slope free_rotation displacement final_speed")
    for spin in [False, True]:
        for slope in [0.4, 0.49, 0.499, 0.5, 0.501, 0.51, 0.6]:
            ramp(slope, spin)
    print("wall sweep angle speed offset misses impacts crossings")
    for angle in [0.0, 0.37]:
        wall(False, angle, 600, 0)
        wall(True, angle, 600, 0)
        wall(True, angle, 6000, 0)
        wall(True, angle, 600, 1000)
    print("seam split free_rotation phase x vx begins ends matches peak_depth")
    for spin in [False, True]:
        seam(False, spin, 0)
        seam(True, spin, 0.005)
        seam(True, spin, 0)
    test_exposed_edges()
    print("PASS ramp, seam and wall motion")
