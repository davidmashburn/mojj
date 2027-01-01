"""Reproducible small World2D workloads. See docs/WORKLOADS.md."""

from std.ffi import external_call
from std.math import hypot, isfinite
from std.sys import argv
from std.sys.info import CompilationTarget
from std.time import perf_counter_ns
from mojj.collisions import Shape2D
from mojj.physics import Body2D, Vec2
from mojj.world import BodyID, ContactEvent, JointID, StepTimes, World2D


comptime TICKS = 180
comptime REPEATS = 5
comptime LINKS = 10
comptime REST_TICKS = 60


def now_ns() -> Int:
    # As in tests/perf/incremental.mojo, use a finer clock on Darwin.
    comptime if CompilationTarget.is_macos():
        comptime CLOCK_MONOTONIC_RAW = 4
        return Int(external_call["clock_gettime_nsec_np", UInt64](Int32(CLOCK_MONOTONIC_RAW)))
    else:
        return Int(perf_counter_ns())


@fieldwise_init
struct Scene(ImplicitlyCopyable):
    var boxes: Int
    var ratio: Int
    var warm: Bool

    def build(
        self, mut world: World2D, mut bodies: List[BodyID], mut joints: List[JointID],
    ) raises:
        var zero = Vec2(0, 0)
        var fixed = Body2D(zero, zero, 0, 0, 0)
        if self.boxes:
            _ = world.add(fixed, Shape2D.plane(Vec2(0, 1)))
            for i in range(self.boxes):
                var box = Body2D(Vec2(0, 0.5 + Float64(i)), zero, 1, 6, 0)
                bodies.append(world.add(box, Shape2D.box(0.5, 0.5)))
        else:
            var disk = Shape2D.disk(0.1)
            var last = world.add(fixed, disk)
            for i in range(1, LINKS + 1):
                var inv = 1. / Float64(self.ratio if i == LINKS else 1)
                var bob = Body2D(Vec2(0, -Float64(i)), zero, inv, 200 * inv, 0)
                var next = world.add(bob, disk)
                joints.append(world.distance(last, next, 1))
                bodies.append(next)
                last = next


@fieldwise_init
struct Metrics(ImplicitlyCopyable):
    var stretch: Float64
    var depth: Float64
    var speed: Float64
    var spin: Float64
    var end_y: Float64
    var begins: Int
    var ends: Int
    var matches: Int
    var pairs: Int
    var visits: Int


def simulate(
    scene: Scene, substeps: Int, sweeps: Int, mut times: List[Int],
    mut phases: StepTimes, profile: Bool = False,
) raises -> Metrics:
    var world = World2D(substeps=substeps, sweeps=sweeps, event_limit=100000)
    world.profile = profile
    world.warm_joints = scene.warm and scene.boxes == 0
    world.warm_start = scene.warm and scene.boxes != 0
    var bodies = List[BodyID]()
    var joints = List[JointID]()
    scene.build(world, bodies, joints)
    var stats = Metrics(0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    for tick in range(TICKS):
        var start = now_ns()
        world.step()
        times.append(now_ns() - start)
        if profile:
            phases.broad += world.times.broad
            phases.narrow += world.times.narrow
            phases.prepare += world.times.prepare
            phases.solve += world.times.solve
            phases.integrate += world.times.integrate
        stats.depth = max(stats.depth, world.peak_depth)
        stats.matches += world.matched
        stats.visits += world.row_visits
        stats.pairs += world.tested_pairs
        for joint in joints:
            var error = world.anchor_error(joint)
            if not isfinite(error):
                raise Error("nonfinite joint error")
            stats.stretch = max(stats.stretch, error)
        if tick >= TICKS - REST_TICKS:
            for handle in bodies:
                var b = world.body(handle)
                stats.speed = max(stats.speed, hypot(b.velocity.x, b.velocity.y))
                stats.spin = max(stats.spin, abs(b.angular_velocity))
    stats.end_y = world.body(bodies[len(bodies) - 1]).position.y
    if world.overflow or not isfinite(stats.end_y):
        raise Error("event overflow or invalid final height")
    for event in world.events:
        if event.kind == ContactEvent.BEGIN:
            stats.begins += 1
        elif event.kind == ContactEvent.END:
            stats.ends += 1
    if not scene.boxes and (stats.visits != TICKS * LINKS * substeps * sweeps or stats.begins):
        raise Error("unexpected chain contact or row count")
    if scene.boxes and (stats.begins < 2 * scene.boxes or stats.ends > stats.begins):
        raise Error("unexpected stack contact count")
    return stats


def measure(scene: Scene, substeps: Int, sweeps: Int) raises:
    var times = List[Int](capacity=TICKS * REPEATS)
    var phases = StepTimes(0, 0, 0, 0, 0)
    var instrumented = List[Int](capacity=TICKS)
    var stats = simulate(scene, substeps, sweeps, instrumented, phases, profile=True)
    var totals = List[Int]()
    for run in range(REPEATS):
        var replay = simulate(scene, substeps, sweeps, times, phases)
        var total = 0
        for tick in range(run * TICKS, (run + 1) * TICKS):
            total += times[tick]
        totals.append(total)
        if (
            replay.stretch != stats.stretch or replay.depth != stats.depth
            or replay.speed != stats.speed or replay.spin != stats.spin
            or replay.end_y != stats.end_y or replay.begins != stats.begins
            or replay.ends != stats.ends or replay.matches != stats.matches
            or replay.visits != stats.visits or replay.pairs != stats.pairs
        ):
            raise Error("workload replay mismatch")
    sort(totals)
    sort(times)
    var scale = 1. / (1000 * Float64(TICKS))
    var p95 = times[(95 * len(times) + 99) // 100 - 1]
    print(
        scene.boxes, scene.ratio, substeps, sweeps,
        Float64(totals[REPEATS // 2]) * scale, Float64(p95) / 1000,
        stats.stretch, stats.depth, stats.speed, stats.spin, stats.end_y,
        stats.begins, stats.ends, stats.matches, stats.pairs, stats.visits,
        Float64(phases.broad) * scale, Float64(phases.narrow) * scale,
        Float64(phases.prepare) * scale, Float64(phases.solve) * scale,
        Float64(phases.integrate) * scale, Int(scene.warm),
    )


def main() raises:
    var args = argv()
    var scan = len(args) == 2 and args[1] == "--scan"
    if len(args) > 1 and not scan:
        raise Error("expected --scan or no arguments")
    print(
        "boxes ratio substeps sweeps median_mean_us p95_us stretch depth speed spin end_y"
        " begins ends matches pairs visits broad_us narrow_us prepare_us solve_us integrate_us warm"
    )
    for warm in [False, True]:
        for scene in [
            Scene(0, 1, warm), Scene(0, 10, warm), Scene(0, 100, warm),
            Scene(0, 1000, warm), Scene(1, 0, warm), Scene(10, 0, warm),
        ]:
            measure(scene, 1, 8)
            measure(scene, 4, 2)
            measure(scene, 8, 1)
            if scan and (not scene.boxes or (scene.boxes == 10 and warm)):
                for sweeps in [80, 100, 120, 140, 160]:
                    measure(scene, 1, sweeps)
                for sweeps in [10, 12, 14, 16, 18, 20, 22, 24]:
                    measure(scene, 4, sweeps)
