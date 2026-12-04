"""Sparse centered neighborhoods and stable byte-priority seeded flooding.

Active mask entries are directed offsets from the mask's center. Their
row-major order determines enqueue order, and equal priorities remain FIFO.
"""

from std.collections import List

from ._byte_frontier import ByteFrontier
from ._noun_storage import _validate_bool, _validate_int64
from ._numpy_layout import _owned_array
from .nouns import Noun


def _validate_matrix(noun: Noun) raises:
    if noun.rank != 2 or not (noun.is_int() or noun.is_bool()):
        raise Error("flood requires Int or Bool matrices")
    if noun.is_bool():
        _validate_bool(noun)
    else:
        _validate_int64(noun)


def _value_at(noun: Noun, site: Int) -> Int:
    if noun.is_bool():
        return Int(noun.bool_values[site])
    return noun.int_values[site]


def _initial_labels(seeds: Noun) raises -> Noun:
    if seeds.is_int():
        return seeds.copy()
    var values = List[Int](capacity=len(seeds.bool_values))
    for mark in seeds.bool_values:
        values.append(Int(mark))
    return _owned_array(values^, seeds._dimensions)


def _flood_priorities[highest_first: Bool = False](
    surface: Noun, seeds: Noun
) raises -> List[UInt8]:
    """Validate inputs and lower surface heights to unboxed queue priorities."""
    _validate_matrix(surface)
    _validate_matrix(seeds)
    if not surface.same_shape(seeds):
        raise Error("flood surface and seed labels must have the same shape")
    var size = surface.length()
    if size == 0:
        raise Error("flood requires a nonempty surface")
    var seeded = False
    var priorities = List[UInt8](capacity=size)
    for site in range(size):
        var height = _value_at(surface, site)
        var seed = _value_at(seeds, site)
        if height < 0 or height > 255:
            raise Error("flood heights must be integers from 0 to 255")
        if seed < 0:
            raise Error("flood seed labels must be nonnegative")
        seeded = seeded or seed != 0
        comptime if highest_first:
            priorities.append(UInt8(255 - height))
        else:
            priorities.append(UInt8(height))
    if not seeded:
        raise Error("flood requires at least one positive seed label")
    return priorities^


struct _SparseFootprint(Movable):
    """Only the active directed offsets, retained in mask row-major order."""

    var row_offsets: List[Int]
    var col_offsets: List[Int]

    def __init__(out self):
        """The four-neighbor cross, in up/left/right/down order."""
        self.row_offsets = [-1, 0, 0, 1]
        self.col_offsets = [0, -1, 1, 0]

    def __init__(out self, footprint: Noun) raises:
        _validate_matrix(footprint)
        var rows = footprint.axis_length(0)
        var width = footprint.axis_length(1)
        if rows <= 0 or width <= 0 or rows % 2 == 0 or width % 2 == 0:
            raise Error("flood footprint axes must be positive and odd")
        self.row_offsets = List[Int]()
        self.col_offsets = List[Int]()
        for cell in range(footprint.length()):
            var active = _value_at(footprint, cell)
            if active != 0 and active != 1:
                raise Error("flood footprint entries must be zero or one")
            if active != 0:
                self.row_offsets.append(cell // width - rows // 2)
                self.col_offsets.append(cell % width - width // 2)

    def neighbor(self, row: Int, col: Int, offset: Int, rows: Int, width: Int) -> Int:
        """Return an in-bounds flat index, or -1 for a clipped offset."""
        var dr = self.row_offsets[offset]
        var dc = self.col_offsets[offset]
        # Test before addition so even large masks cannot overflow coordinates.
        if dr < -row or dr >= rows - row or dc < -col or dc >= width - col:
            return -1
        return (row + dr) * width + col + dc


def footprint_neighbors(site: Noun, labels: Noun, footprint: Noun) raises -> Noun:
    """Return unmarked neighbors as flat Int indices in mask row-major order."""
    _validate_matrix(labels)
    var offsets = _SparseFootprint(footprint)
    if not site.is_scalar() or not (site.is_int() or site.is_bool()):
        raise Error("flood neighbor site must be an Int or Bool scalar")
    if site.is_int():
        _validate_int64(site)
    else:
        _validate_bool(site)
    var index = site.int_value if site.is_int() else Int(site.bool_value)
    if index < 0 or index >= labels.length():
        raise Error("flood neighbor site out of range")
    var rows = labels.axis_length(0)
    var width = labels.axis_length(1)
    var row = index // width
    var col = index % width
    var neighbors = List[Int](capacity=len(offsets.row_offsets))
    for offset in range(len(offsets.row_offsets)):
        var near = offsets.neighbor(row, col, offset, rows, width)
        if near >= 0 and _value_at(labels, near) == 0:
            neighbors.append(near)
    var count = len(neighbors)
    return _owned_array(neighbors^, [count])


def footprint_flood[highest_first: Bool = False](
    surface: Noun, seeds: Noun, footprint: Noun
) raises -> Noun:
    """Propagate seed labels through a sparse centered mask using byte costs.

    Seed sites enter in row-major order. Sites are marked at enqueue, so the
    first arriving label owns each site and unreachable sites remain zero.
    Highest-first mode reverses the priority order while preserving FIFO ties.
    """
    var priorities = _flood_priorities[highest_first](surface, seeds)
    var offsets = _SparseFootprint(footprint)
    var rows = surface.axis_length(0)
    var width = surface.axis_length(1)
    var size = surface.length()
    var labels = _initial_labels(seeds)
    var queue = ByteFrontier(size)
    for site in range(size):
        if labels.int_values[site] != 0:
            queue.push(site, priorities[site])
    while queue.has_items():
        var site = queue.pop()
        var row = site // width
        var col = site % width
        var label = labels.int_values[site]
        for offset in range(len(offsets.row_offsets)):
            var near = offsets.neighbor(row, col, offset, rows, width)
            if near >= 0 and labels.int_values[near] == 0:
                labels.int_values[near] = label
                queue.push(near, priorities[near])
    return labels^
