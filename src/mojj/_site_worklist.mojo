"""Stable worklist over site IDs with fixed, byte-valued priorities."""

from ._byte_frontier import ByteFrontier
from ._noun_storage import _validate_bool, _validate_int64
from .nouns import Noun


def _validate_integers(noun: Noun) raises:
    if noun.is_int():
        _validate_int64(noun)
    elif noun.is_bool():
        _validate_bool(noun)
    else:
        raise Error("worklist requires Int or Bool values")


def _integer_at(noun: Noun, index: Int) -> Int:
    if noun.is_scalar():
        return noun.int_value if noun.is_int() else Int(noun.bool_value)
    return noun.int_values[index] if noun.is_int() else Int(noun.bool_values[index])


struct SiteWorklist(Movable):
    var _priorities: List[UInt8]
    var _frontier: ByteFrontier

    def __init__(out self, priorities: Noun) raises:
        if not priorities.is_vector():
            raise Error("worklist priorities must be a vector")
        _validate_integers(priorities)
        var size = priorities.length()
        var bytes = List[UInt8](capacity=size)
        for i in range(size):
            var value = _integer_at(priorities, i)
            if value < 0 or value > 255:
                raise Error("worklist priorities must be integers from 0 to 255")
            bytes.append(UInt8(value))
        self._priorities = bytes^
        self._frontier = ByteFrontier(size)

    def enqueue(mut self, sites: Noun) raises:
        if not (sites.is_scalar() or sites.is_vector()):
            raise Error("worklist sites must be a scalar or vector")
        _validate_integers(sites)
        # Reject the whole batch before changing queue membership or FIFO order.
        for i in range(sites.length()):
            var site = _integer_at(sites, i)
            if site < 0 or site >= len(self._priorities):
                raise Error("worklist site out of range")
        for i in range(sites.length()):
            var site = _integer_at(sites, i)
            self._frontier.push(site, self._priorities[site])

    def has_items(self) -> Bool:
        return self._frontier.has_items()

    def pop(mut self) raises -> Int:
        return self._frontier.pop()


def frontier_choice[highest_first: Bool](waiting: Noun, priorities: Noun) raises -> Noun:
    """Pick a waiting site, retaining arrival order across ties."""
    from .numpy_argextrema import numpy_argmax, numpy_argmin

    if not waiting.is_vector() or not priorities.is_vector():
        raise Error("expected vectors of waiting sites and priorities")
    _validate_integers(waiting)
    _validate_integers(priorities)
    if waiting.length() == 0:
        raise Error("cannot choose from an empty frontier")
    for i in range(priorities.length()):
        var level = _integer_at(priorities, i)
        if level < 0 or level > 255:
            raise Error("worklist priorities must be integers from 0 to 255")
    var levels = List[Int](capacity=waiting.length())
    for i in range(waiting.length()):
        var site = _integer_at(waiting, i)
        if site < 0 or site >= priorities.length():
            raise Error("worklist site out of range")
        levels.append(_integer_at(priorities, site))
    comptime if highest_first:
        var first = numpy_argmax(Noun(levels^))
        return Noun(_integer_at(waiting, first.as_int()))
    else:
        var first = numpy_argmin(Noun(levels^))
        return Noun(_integer_at(waiting, first.as_int()))
