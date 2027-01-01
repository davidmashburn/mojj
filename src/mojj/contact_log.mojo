"""Export completed contact records for ordinary table and array operations."""

from .nouns import Noun
from .tables import Column, Table
from .world import World2D


def contact_table(world: World2D) raises -> Table:
    """One row per event, in replay order. Keep integer identities exact."""
    if world.overflow:
        raise Error("incomplete contact log due to overflow")
    var run = List[Int]()
    var tick = List[Int]()
    var substep = List[Int]()
    var kind = List[Int]()
    var a_slot = List[Int]()
    var a_generation = List[Int]()
    var b_slot = List[Int]()
    var b_generation = List[Int]()
    var material_a = List[Int]()
    var material_b = List[Int]()
    var feature = List[Int]()
    var normal_x = List[Float64]()
    var normal_y = List[Float64]()
    var local_a_x = List[Float64]()
    var local_a_y = List[Float64]()
    var local_b_x = List[Float64]()
    var local_b_y = List[Float64]()
    var before = List[Float64]()
    var after = List[Float64]()
    var cutoff = List[Float64]()
    var impulse = List[Float64]()
    var fresh = List[Bool]()
    var friction = List[Float64]()
    var coupled = List[Bool]()
    var reason = List[Int]()
    var residual = List[Float64]()
    for event in world.events:
        run.append(event.run)
        tick.append(event.tick)
        substep.append(event.substep)
        kind.append(event.kind)
        a_slot.append(event.a.slot)
        a_generation.append(event.a.generation)
        b_slot.append(event.b.slot)
        b_generation.append(event.b.generation)
        material_a.append(event.material_a)
        material_b.append(event.material_b)
        feature.append(event.feature)
        normal_x.append(event.normal.x)
        normal_y.append(event.normal.y)
        local_a_x.append(event.local_a.x)
        local_a_y.append(event.local_a.y)
        local_b_x.append(event.local_b.x)
        local_b_y.append(event.local_b.y)
        before.append(event.before)
        after.append(event.after)
        cutoff.append(event.cutoff)
        impulse.append(event.impulse)
        fresh.append(event.fresh)
        friction.append(event.friction)
        coupled.append(event.coupled)
        reason.append(event.reason)
        residual.append(event.residual)
    var names: List[String] = [
        "run", "tick", "substep", "kind", "a_slot",
        "a_generation", "b_slot", "b_generation", "material_a", "material_b",
        "feature", "normal_x", "normal_y", "local_a_x", "local_a_y",
        "local_b_x", "local_b_y", "before", "after", "cutoff",
        "impulse", "fresh", "friction", "coupled", "reason",
        "residual",
    ]
    var columns: List[Column] = [
        Column(Noun(run)), Column(Noun(tick)),
        Column(Noun(substep)), Column(Noun(kind)),
        Column(Noun(a_slot)), Column(Noun(a_generation)),
        Column(Noun(b_slot)), Column(Noun(b_generation)),
        Column(Noun(material_a)), Column(Noun(material_b)),
        Column(Noun(feature)), Column(Noun(normal_x)),
        Column(Noun(normal_y)), Column(Noun(local_a_x)),
        Column(Noun(local_a_y)), Column(Noun(local_b_x)),
        Column(Noun(local_b_y)), Column(Noun(before)),
        Column(Noun(after)), Column(Noun(cutoff)),
        Column(Noun(impulse)), Column(Noun(fresh)),
        Column(Noun(friction)), Column(Noun(coupled)),
        Column(Noun(reason)), Column(Noun(residual)),
    ]
    return Table(names, columns, len(world.events))
