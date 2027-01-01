"""End-to-end assertions for a hinged deck at two solver budgets."""

from std.testing import assert_equal, assert_true
from mojj.platform import PlatformScene
from mojj.world import ContactEvent, World2D


def run_scene(
    substeps: Int, sweeps: Int, warm: Bool, three_crates: Bool = False,
) raises:
    var world = World2D(sweeps=sweeps, substeps=substeps)
    world.warm_start = warm
    var scene = PlatformScene.build(world, three_crates)
    var quiet = 0
    var longest = 0
    var top = scene.crates[len(scene.crates) - 1]
    var target = scene.crates[0] if three_crates else top
    var struck = False
    var landed = False
    var seen = 0
    var matched = 0
    var visits = 0
    var peak: Float64 = 0
    var drift: Float64 = 0
    for tick in range(PlatformScene.TICKS):
        world.step()
        matched += world.matched
        visits += world.row_visits
        peak = max(peak, world.peak_depth)
        drift = max(drift, scene.drift(world))
        if tick == PlatformScene.LAUNCH - 1:
            # The stop supports the loaded deck until the queued launch.
            assert_equal(scene.fallen(world), 0)
            assert_true(world.load(scene.hinge).y > 0)
            assert_true(abs(world.angle(scene.platform)) < 0.02)
            assert_true(scene.crate_speed(world) < 0.25)
            for i in range(len(scene.crates)):
                var p = world.body(scene.crates[i]).position
                assert_true(abs(p.x - 1.5) < 0.1)
                assert_true(abs(p.y - (2.15 + scene.width * (0.5 + Float64(i)))) < 0.1)
        if tick == PlatformScene.LAUNCH:
            assert_true(world.body(scene.ball).velocity.x > 10)
        for i in range(seen, len(world.events)):
            var event = world.events[i]
            if scene.struck(event) and not struck:
                assert_true(PlatformScene.LAUNCH < tick < PlatformScene.LAUNCH + 30)
                assert_true(event.a.slot == target.slot or event.b.slot == target.slot)
                assert_true(event.impulse > 1)
                struck = True
            if event.kind == ContactEvent.IMPACT and event.a.slot == scene.floor.slot:
                for crate in scene.crates:
                    if event.b.slot == crate.slot:
                        assert_true(struck)
                        landed = True
        seen = len(world.events)
        if struck:
            quiet = quiet + 1 if scene.quiet(world) else 0
            longest = max(longest, quiet)

    assert_equal(world.tick, PlatformScene.TICKS)
    assert_true(not world.overflow)
    assert_equal(world.breaks, 0)
    assert_equal(world.stale_commands, 0)
    assert_equal(matched > 0, warm)
    assert_true(visits > 0)
    assert_true(peak > 0 and peak < 0.2)
    assert_true(drift < 0.01)
    assert_true(struck and landed)
    assert_true(scene.fallen(world) >= 1)
    assert_true(abs(world.body(top).position.x - 1.5) > 0.5)
    if substeps == 1 and warm and not three_crates:
        assert_true(longest >= 60)
    if substeps == 8 and sweeps == 4:
        assert_true(peak < 0.02)
        assert_true(longest >= 60)


def main() raises:
    for steps in [1, 4, 8]:
        run_scene(steps, 8 // steps, True)
    run_scene(1, 8, False)
    run_scene(1, 8, True, three_crates=True)
    run_scene(8, 4, True)
    print("PASS hinged platform")
