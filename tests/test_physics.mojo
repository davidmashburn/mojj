"""Analytic and order-sensitive fixtures for the velocity solver."""

from std.math import inf, nan
from std.testing import assert_equal, assert_raises, assert_true
from mojj.physics import (
    Body2D, ImpulseRow, Vec2, add_disk_contact, add_plane_contact, solve_impulses,
)


def body(x: Float64, vx: Float64) -> Body2D:
    return Body2D(Vec2(x, 0), Vec2(vx, 0), 1, 2, 0)


def close(actual: Float64, expected: Float64) raises:
    assert_true(abs(actual - expected) <= 1e-12 * (1 + abs(expected)))


def test_disks() raises:
    var bodies: List[Body2D] = [body(-1, 1), body(1, -1)]
    var rows = List[ImpulseRow]()
    add_disk_contact(rows, bodies, 0, 0.9, 1, 1)
    assert_equal(len(rows), 0)
    add_disk_contact(rows, bodies, 0, 1, 1, 1, 0.5)
    assert_equal(len(rows), 1)
    var impulse = solve_impulses(bodies, rows, sweeps=4)
    assert_equal(impulse[0], 1.5)
    assert_equal(bodies[0].velocity.x, -0.5)
    assert_equal(bodies[1].velocity.x, 0.5)
    assert_equal(bodies[0].angular_velocity, 0.0)
    # Still touching but separating, so a fresh solve cannot attract them.
    assert_equal(solve_impulses(bodies, rows)[0], 0.0)
    assert_equal(bodies[0].velocity.x, -0.5)

    # Different masses, oblique elastic impact. Preserve tangential speed.
    bodies[0] = body(-1, 3)
    bodies[1] = body(1, 0)
    bodies[0].velocity.y = 2
    bodies[1].inverse_mass = 0.5
    rows.clear()
    add_disk_contact(rows, bodies, 1, 1, 0, 1, 1)
    assert_equal(solve_impulses(bodies, rows)[0], 4.0)
    assert_equal(bodies[0].velocity.x, -1.0)
    assert_equal(bodies[0].velocity.y, 2.0)
    assert_equal(bodies[1].velocity.x, 2.0)


def test_diagonal_contact() raises:
    # A 9-12-15 triangle touches exactly. Neither translation nor the
    # radius split should affect a central impulse or introduce torque.
    for i in range(2):
        var origin = Float64(i) * 1e15
        var bodies: List[Body2D] = [
            Body2D(Vec2(origin, origin), Vec2(3, 4), 1, 2, 0),
            Body2D(Vec2(origin + 9, origin + 12), Vec2(0, 0), 1, 2, 0),
        ]
        var rows = List[ImpulseRow]()
        add_disk_contact(rows, bodies, 0, 7, 1, 8, 1)
        assert_equal(len(rows), 1)
        close(solve_impulses(bodies, rows)[0], 5)
        close(bodies[1].velocity.x, 3)
        close(bodies[1].velocity.y, 4)
        assert_equal(bodies[0].angular_velocity, 0.0)
        assert_equal(bodies[1].angular_velocity, 0.0)


def test_plane() raises:
    var floor = Body2D(Vec2(0, 0), Vec2(0, 0), 0, 0, 0)
    var disk = Body2D(Vec2(0, 1), Vec2(2, -3), 1, 2, 0)
    var bodies: List[Body2D] = [floor, disk]
    var rows = List[ImpulseRow]()
    add_plane_contact(rows, bodies, 0, Vec2(0, 2), 1, 0.5)
    assert_equal(len(rows), 0)
    add_plane_contact(rows, bodies, 0, Vec2(0, 2), 1, 1, 0.5)
    assert_equal(solve_impulses(bodies, rows)[0], 4.5)
    assert_equal(bodies[0].velocity.y, 0.0)
    assert_equal(bodies[1].velocity.x, 2.0)
    assert_equal(bodies[1].velocity.y, 1.5)
    bodies[1] = disk
    _ = solve_impulses(bodies, rows, bounce_threshold=3.0)
    assert_equal(bodies[1].velocity.y, 0.0)
    bodies[1] = floor
    assert_equal(solve_impulses(bodies, rows)[0], 0.0)


def test_rotation() raises:
    # The moving body's contact point is one unit above its center.
    # Its initial normal speed is -2 - 1 = -3. Effective inverse mass is 3.
    var bodies: List[Body2D] = [body(0, 0), body(1, -2)]
    bodies[0].inverse_mass = 0
    bodies[0].inverse_inertia = 0
    bodies[1].angular_velocity = 1
    var rows: List[ImpulseRow] = [
        ImpulseRow.contact(bodies, 0, 1, Vec2(0, 1), Vec2(1, 0))
    ]
    assert_equal(solve_impulses(bodies, rows)[0], 1.0)
    assert_equal(bodies[1].velocity.x, -1.0)
    assert_equal(bodies[1].angular_velocity, -1.0)
    assert_equal(bodies[1].velocity.x - bodies[1].angular_velocity, 0.0)


def test_angular_momentum() raises:
    # An eccentric collision of two free bodies must conserve angular
    # momentum about the origin, including orbital and spin contributions.
    var bodies: List[Body2D] = [body(-1, 2), body(1, -1)]
    bodies[0].position.y = -1
    bodies[1].position.y = 1
    var rows: List[ImpulseRow] = [
        ImpulseRow.contact(bodies, 0, 1, Vec2(0, 0), Vec2(1, 0), 1)
    ]
    assert_equal(solve_impulses(bodies, rows)[0], 1.0)
    close(bodies[0].velocity.x + bodies[1].velocity.x, 1.0)
    var momentum: Float64 = 0
    var energy: Float64 = 0
    for item in bodies:
        momentum += item.position.cross(item.velocity) + item.angular_velocity / 2
        energy += item.velocity.dot(item.velocity) / 2
        energy += item.angular_velocity * item.angular_velocity / 4
    close(momentum, 3.0)
    close(energy, 2.5)


def test_serial_contacts() raises:
    var initial: List[Body2D] = [body(0, 1), body(2, 0), body(4, 0)]
    var rows = List[ImpulseRow]()
    add_disk_contact(rows, initial, 0, 1, 1, 1)
    add_disk_contact(rows, initial, 1, 1, 2, 1)
    var bodies = initial.copy()
    _ = solve_impulses(bodies, rows)
    assert_equal(bodies[0].velocity.x, 0.5)
    assert_equal(bodies[1].velocity.x, 0.25)
    assert_equal(bodies[2].velocity.x, 0.25)
    bodies = initial.copy()
    _ = solve_impulses(bodies, rows, sweeps=4)
    assert_equal(bodies[0].velocity.x - bodies[1].velocity.x, 0.00390625)
    bodies = initial.copy()
    _ = solve_impulses(bodies, rows, sweeps=24)
    for item in bodies:
        close(item.velocity.x, 1.0 / 3.0)

    # The second contact had zero closing speed before the first hit.
    bodies = initial.copy()
    rows[0].restitution = 1
    rows[1].restitution = 1
    _ = solve_impulses(bodies, rows)
    assert_equal(bodies[1].velocity.x, 0.5)
    assert_equal(bodies[2].velocity.x, 0.5)

    # A faster moving wall takes over support. Undo the first impulse.
    bodies = initial.copy()
    bodies[2] = body(0, 3)
    bodies[2].inverse_mass = 0
    rows[0].restitution = 0
    rows[1] = ImpulseRow.contact(bodies, 2, 1, Vec2(1, 0), Vec2(1, 0))
    var impulses = solve_impulses(bodies, rows, sweeps=2)
    assert_equal(impulses[0], 0.0)
    assert_equal(impulses[1], 3.0)
    assert_equal(bodies[0].velocity.x, 1.0)


def test_bilateral_and_bounds() raises:
    var bodies: List[Body2D] = [body(0, -1), body(2, 1)]
    var rows: List[ImpulseRow] = [ImpulseRow.distance(bodies, 0, 1)]
    assert_equal(solve_impulses(bodies, rows)[0], -1.0)
    assert_equal(bodies[0].velocity.x, 0.0)
    assert_equal(bodies[1].velocity.x, 0.0)
    rows[0].target_speed = -4
    rows[0].lower = -0.25
    rows[0].upper = 0.25
    assert_equal(solve_impulses(bodies, rows, sweeps=8)[0], -0.25)
    rows[0].target_speed = 4
    assert_equal(solve_impulses(bodies, rows, sweeps=8)[0], 0.25)


def test_invalid() raises:
    var bodies: List[Body2D] = [body(0, 1), body(2, 0)]
    var rows = List[ImpulseRow]()
    with assert_raises(contains="nonzero"):
        add_plane_contact(rows, bodies, 0, Vec2(0, 0), 1, 1)
    with assert_raises(contains="radii"):
        add_disk_contact(rows, bodies, 0, -1, 1, 1)
    with assert_raises(contains="distinct"):
        add_disk_contact(rows, bodies, 0, 1, 0, 1)
    with assert_raises(contains="restitution"):
        add_disk_contact(rows, bodies, 0, 1, 1, 1, 1.1)
    with assert_raises(contains="sweeps"):
        _ = solve_impulses(bodies, rows, sweeps=0)
    add_disk_contact(rows, bodies, 0, 1, 1, 1)
    rows.append(rows[0].copy())
    rows[1].b = 2
    with assert_raises(contains="indices"):
        _ = solve_impulses(bodies, rows)
    assert_equal(bodies[0].velocity.x, 1.0)
    bodies[0].inverse_mass = nan[DType.float64]()
    with assert_raises(contains="finite body"):
        _ = solve_impulses(bodies, rows)
    bodies[0] = body(2, 1)
    with assert_raises(contains="nonzero"):
        add_disk_contact(rows, bodies, 0, 1, 1, 1)
    bodies[0] = body(0, 1)
    bodies[1].inverse_mass = inf[DType.float64]()
    with assert_raises(contains="finite body"):
        _ = solve_impulses(bodies, rows)


def test_atomic_failure() raises:
    var bodies: List[Body2D] = [body(0, 1), body(2, 0), body(4, 0)]
    var rows: List[ImpulseRow] = [
        ImpulseRow.distance(bodies, 0, 1), ImpulseRow.distance(bodies, 1, 2)
    ]
    bodies[1].inverse_mass = 0
    bodies[2].inverse_mass = 1e-300
    rows[1].target_speed = 1e100
    with assert_raises(contains="nonfinite impulse"):
        _ = solve_impulses(bodies, rows)
    # The first row had a valid update before the second row overflowed.
    assert_equal(bodies[0].velocity.x, 1.0)


def main() raises:
    test_disks()
    test_diagonal_contact()
    test_plane()
    test_rotation()
    test_angular_momentum()
    test_serial_contacts()
    test_bilateral_and_bounds()
    test_invalid()
    test_atomic_failure()
    print("PASS 2D impulse checks")
