"""Stable four-neighbor flooding with user-defined priority and label verbs."""

from ._byte_frontier import ByteFrontier
from ._footprint_flood import _SparseFootprint, _flood_priorities, _initial_labels
from ._verb_base import Verb, WHOLE_NOUN_RANK
from .nouns import Noun


def _enqueue[Priority: Verb](mut queue: ByteFrontier, site: Int, height: Int) raises:
    var priority = Priority.monad(Noun(height)).as_int()
    if priority < 0 or priority > 255:
        raise Error("flood priority must be an integer from 0 to 255")
    queue.push(site, UInt8(priority))


struct SeededFlood[Priority: Verb, ChildLabel: Verb](Verb):
    """Flood a byte-height matrix from positive seed labels in row-major order."""

    @staticmethod
    def monad(y: Noun) raises -> Noun:
        raise Error("flood requires two arguments: a surface and seed labels")

    @staticmethod
    def dyad(surface: Noun, seeds: Noun) raises -> Noun:
        var heights = _flood_priorities(surface, seeds)
        var size = surface.length()
        var rows = surface.axis_length(0)
        var width = surface.axis_length(1)
        var offsets = _SparseFootprint()
        var labels = _initial_labels(seeds)
        var queue = ByteFrontier(size)
        for site in range(size):
            if labels.int_values[site] != 0:
                _enqueue[Self.Priority](queue, site, Int(heights[site]))

        while queue.has_items():
            var site = queue.pop()
            var row = site // width
            var col = site % width
            # Visit up, left, right, down. FIFO order breaks ties on priority.
            for offset in range(len(offsets.row_offsets)):
                var near = offsets.neighbor(row, col, offset, rows, width)
                if near >= 0 and labels.int_values[near] == 0:
                    var child = Self.ChildLabel.monad(Noun(labels.int_values[site])).as_int()
                    if child <= 0:
                        raise Error("flood child label must be a positive integer")
                    labels.int_values[near] = child
                    _enqueue[Self.Priority](queue, near, Int(heights[near]))
        return labels^

    @staticmethod
    def describe() -> String:
        return String("flood(") + Self.Priority.describe() + ", " + Self.ChildLabel.describe() + ")"

    @staticmethod
    def monad_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def left_rank() -> Int:
        return WHOLE_NOUN_RANK

    @staticmethod
    def right_rank() -> Int:
        return WHOLE_NOUN_RANK
