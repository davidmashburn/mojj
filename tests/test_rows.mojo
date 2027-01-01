from std.math import inf
from std.testing import assert_equal, assert_true, assert_raises
from mojj.physics import Body2D, ImpulseRow, Vec2, RowSeed, solve_rows, solve_impulses
from mojj.joints import Joint2D


def main() raises:
    var zero = Vec2(0, 0)
    var ground = Body2D(zero, zero, 0, 0, 0)
    var disk = Body2D(Vec2(0, 1), Vec2(3, -2), 1, 2, 0)
    var bodies: List[Body2D] = [ground, disk]
    var rows: List[ImpulseRow] = [
        ImpulseRow.contact(bodies, 0, 1, zero, Vec2(0, 1), 0.5),
        ImpulseRow.contact(bodies, 0, 1, zero, Vec2(1, 0)),
    ]
    rows[1].lower = -inf[DType.float64]()
    var bounded = bodies.copy()
    var seeds: List[RowSeed] = [RowSeed(17, -1, 0), RowSeed(-12, 0, 0.2)]
    var solved = solve_rows(bodies, rows, seeds, 4)
    # Warm impulses must not change the measured incoming speed.
    assert_equal(solved.totals[0], 3.0)
    assert_true(abs(solved.totals[1] + 0.6) < 1e-12)
    assert_equal(bodies[1].velocity.y, 1.0)
    assert_true(abs(bodies[1].angular_velocity + 1.2) < 1e-12)
    assert_equal(solved.residual, 0.0)
    rows[1].lower = -0.2
    assert_equal(solve_rows(bounded, rows, seeds, 4).totals[1], -0.2)
    seeds[1].normal = 1
    with assert_raises(contains="friction"):
        _ = solve_rows(bodies, rows, seeds)
    assert_equal(bodies[1].velocity.y, 1.0)

    var angles: List[Float64] = [0.0, 0.0]
    var correction = List[ImpulseRow]()
    rows.clear()
    bodies[1] = disk
    var joint = Joint2D.hinge(0, 1, disk.position, zero, -1, 1, -4, 10)
    joint.append_rows(bodies, angles, 0.01, rows, correction)
    var motor = solve_rows(bodies, rows, List[RowSeed](), 4)
    assert_equal(motor.totals[2], -0.1)
    assert_equal(motor.residual, 0.0)
    assert_equal(bodies[1].angular_velocity, -0.2)
    assert_equal(bodies[1].velocity.x, 0.0)
    rows.clear()
    correction.clear()
    angles[1] = -1.1
    joint.append_rows(bodies, angles, 0.01, rows, correction)
    _ = solve_impulses(bodies, rows, 4)
    assert_equal(bodies[1].angular_velocity, 0.0)
    assert_true(correction[2].target_speed > 0)
    rows.clear()
    correction.clear()
    Joint2D.distance(0, 1, 0.5).append_rows(bodies, angles, 0.01, rows, correction)
    assert_equal(correction[0].target_speed, -2.0)
    print("PASS warm starts, friction, angular limits and capped motor")
