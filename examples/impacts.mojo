"""Run with pixi run physics-demo."""

import mojj as jj
from std.testing import assert_equal, assert_true
from mojj.physics import Body2D, ImpulseRow, Vec2, add_disk_contact, solve_impulses


def main() raises:
    var approaches = List[Float64]()
    var rebounds = List[Float64]()
    for speed in range(1, 4):
        var half = Float64(speed) / 2
        var bodies: List[Body2D] = [
            Body2D(Vec2(-1, 0), Vec2(half, 0), 1, 2, 0),
            Body2D(Vec2(1, 0), Vec2(-half, 0), 1, 2, 0),
        ]
        var rows = List[ImpulseRow]()
        add_disk_contact(rows, bodies, 0, 1, 1, 1, restitution=0.5)
        approaches.append(bodies[0].velocity.x - bodies[1].velocity.x)
        var impulses = solve_impulses(bodies, rows)
        var rebound = bodies[1].velocity.x - bodies[0].velocity.x
        rebounds.append(rebound)
        print("approach", speed, "rebound", rebound, "impulse", impulses[0])

    # Each column is an isolated hit. Fit through the origin using the
    # measured contact speeds, without consulting the rebound target.
    var x = jj.Noun(approaches)
    var y = jj.Noun(rebounds)
    var samples = jj.Expr["laminate"].dyad(x, y)
    comptime Bounce = jj.Expr["(head dot tail) divide (head dot head)"]
    var estimate = Bounce.monad(samples).as_float()
    print("estimated restitution", estimate)
    assert_equal(estimate, 0.5)

    # Simulate a sensor offset in the analysis only. Centering both rows
    # lets the same phrase estimate a slope with a free intercept.
    var shifted = jj.Expr["plus"].dyad(y, jj.Noun(0.1))
    var biased = jj.Expr["laminate"].dyad(x, shifted)
    var forced = Bounce.monad(biased).as_float()
    comptime Center = jj.Expr["identity minus mean"]
    var centered = jj.Expr["laminate"].dyad(Center.monad(x), Center.monad(shifted))
    var slope = Bounce.monad(centered).as_float()
    comptime Mean = jj.Expr["mean"]
    var offset = Mean.monad(shifted).as_float() - slope * Mean.monad(x).as_float()
    print("offset control through origin", forced)
    print("free slope", slope, "intercept", offset)
    assert_true(abs(forced - 7.6 / 14) < 1e-12)
    assert_true(abs(slope - 0.5) < 1e-12)
    assert_true(abs(offset - 0.1) < 1e-12)
