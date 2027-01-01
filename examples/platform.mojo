"""Compare eight and 32 sweeps per tick over ten seconds of play."""

from std.time import perf_counter_ns
from mojj.platform import PlatformScene
from mojj.world import ContactEvent, World2D


comptime _REPEATS = 7


@fieldwise_init
struct _Schedule(ImplicitlyCopyable):
    var substeps: Int
    var sweeps: Int
    var warm: Bool


@fieldwise_init
struct _Trial(Movable):
    var schedule: _Schedule
    var strike_tick: Int
    var impulse: Float64
    var top_x: Float64
    var impacts: Int
    var begins: Int
    var quiet_ticks: Int
    var peak: Float64
    var drift: Float64
    var matches: Int
    var pairs: Int
    var visits: List[Int]
    var elapsed: List[Int]
    var p95_ns: Int


def trial(schedule: _Schedule) raises -> _Trial:
    var world = World2D(sweeps=schedule.sweeps, substeps=schedule.substeps)
    world.warm_start = schedule.warm
    var scene = PlatformScene.build(world)
    var elapsed = List[Int]()
    var visits = List[Int]()
    var times = List[Int]()
    var total = 0
    var rows = 0
    var matches = 0
    var pairs = 0
    var peak: Float64 = 0
    var drift: Float64 = 0
    var impacts = 0
    var strike_tick = -1
    var impulse: Float64 = 0
    var begins = 0
    var quiet = 0
    var longest = 0
    for tick in range(PlatformScene.TICKS):
        var seen = len(world.events)
        var start = perf_counter_ns()
        world.step()
        var ns = Int(perf_counter_ns() - start)
        total += ns
        elapsed.append(total)
        times.append(ns)
        rows += world.row_visits
        visits.append(rows)
        pairs += world.tested_pairs
        matches += world.matched
        peak = max(peak, world.peak_depth)
        drift = max(drift, scene.drift(world))
        for i in range(seen, len(world.events)):
            var event = world.events[i]
            if event.kind == ContactEvent.BEGIN:
                begins += 1
            if event.kind == ContactEvent.IMPACT:
                impacts += 1
            if strike_tick < 0 and scene.struck(event):
                strike_tick = tick
                impulse = event.impulse
        if strike_tick >= 0:
            quiet = quiet + 1 if scene.quiet(world) else 0
            longest = max(longest, quiet)
    if world.overflow:
        raise Error("incomplete platform event log")
    # Sort after timing. Nearest-rank p95 for this run's completed ticks.
    var ordered = List[Int]()
    for t in times:
        var pos = len(ordered)
        while pos > 0 and ordered[pos - 1] > t:
            pos -= 1
        ordered.insert(pos, t)
    return _Trial(
        schedule, strike_tick, impulse, world.body(scene.crates[1]).position.x,
        impacts, begins, longest, peak, drift, matches, pairs, visits^, elapsed^,
        ordered[95 * len(times) // 100 - 1],
    )


def completed(cost: List[Int], budget: Int) -> Int:
    for i in range(len(cost)):
        if cost[i] > budget:
            return i
    return len(cost)


def main() raises:
    # Rotate the running order and discard the first pass through all variants.
    var schedules: List[_Schedule] = [
        _Schedule(1, 8, True), _Schedule(4, 2, True), _Schedule(8, 1, True),
        _Schedule(1, 8, False), _Schedule(8, 4, True),
    ]
    var runs = List[_Trial]()
    for repeat in range(_REPEATS + 1):
        for j in range(len(schedules)):
            var i = (j + repeat) % len(schedules)
            var run = trial(schedules[i])
            if repeat > 0:
                runs.append(run^)

    var last = PlatformScene.TICKS - 1
    var budget_ns = 0
    var budget_rows = 0
    var fastest = List[Int]()
    var slowest = List[Int]()
    var medians = List[Int]()
    print("600 ticks at 60 Hz. Settling requires 60 consecutive quiet ticks after the strike.")
    print("8 x 4 spends 32 sweeps per tick and targets overlap below 0.02.")
    print("substeps sweeps warm hit impulse top_x impacts begins quiet_ticks overlap hinge_error")
    for i in range(len(schedules)):
        var order = List[Int]()
        for j in range(len(runs)):
            var s = runs[j].schedule
            if (
                s.substeps != schedules[i].substeps or s.sweeps != schedules[i].sweeps
                or s.warm != schedules[i].warm
            ):
                continue
            var pos = len(order)
            while pos > 0 and runs[order[pos - 1]].elapsed[last] > runs[j].elapsed[last]:
                pos -= 1
            order.insert(pos, j)
        var index = order[_REPEATS // 2]
        medians.append(index)
        ref r = runs[index]
        fastest.append(runs[order[0]].elapsed[last])
        slowest.append(runs[order[_REPEATS - 1]].elapsed[last])
        budget_ns = r.elapsed[last] if i == 0 else min(budget_ns, r.elapsed[last])
        budget_rows = r.visits[last] if i == 0 else min(budget_rows, r.visits[last])
        print(
            r.schedule.substeps, r.schedule.sweeps, r.schedule.warm,
            r.strike_tick, r.impulse, r.top_x,
            r.impacts, r.begins, r.quiet_ticks, r.peak, r.drift,
        )

    print("Matched caps in velocity-row visits and ns", budget_rows, budget_ns)
    print(
        "substeps sweeps warm pairs matches visits min_ms median_ms max_ms",
        "p95_us ticks_by_rows ticks_by_time",
    )
    for i in range(len(medians)):
        ref r = runs[medians[i]]
        print(
            r.schedule.substeps, r.schedule.sweeps, r.schedule.warm,
            r.pairs, r.matches, r.visits[last],
            Float64(fastest[i]) / 1e6, Float64(r.elapsed[last]) / 1e6,
            Float64(slowest[i]) / 1e6, Float64(r.p95_ns) / 1e3,
            completed(r.visits, budget_rows), completed(r.elapsed, budget_ns),
        )
