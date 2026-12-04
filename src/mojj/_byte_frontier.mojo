"""Stable FIFO min-priority queue for UInt8 costs and Int sites.

Uses four UInt64 occupancy masks (256 priority levels) and per-level intrusive
FIFO lists indexed by site. Each site may enter the queue at most once until it
is popped; a repeat push is ignored.
"""

from std.bit import count_trailing_zeros
from std.collections import List

comptime _WORDS = 4
comptime _LEVELS = 256
comptime _EMPTY = -1


struct ByteFrontier(Movable):
    var capacity: Int
    var count: Int
    var nonempty: List[UInt64]
    var bucket_head: List[Int]
    var bucket_tail: List[Int]
    var next_site: List[Int]
    var in_queue: List[Bool]

    def __init__(out self, capacity: Int) raises:
        if capacity < 0:
            raise Error("ByteFrontier capacity must be nonnegative")
        self.capacity = capacity
        self.count = 0
        self.nonempty = List[UInt64](length=_WORDS, fill=UInt64(0))
        self.bucket_head = List[Int](length=_LEVELS, fill=_EMPTY)
        self.bucket_tail = List[Int](length=_LEVELS, fill=_EMPTY)
        self.next_site = List[Int](length=capacity, fill=_EMPTY)
        self.in_queue = List[Bool](length=capacity, fill=False)

    def has_items(self) -> Bool:
        return self.count > 0

    def push(mut self, site: Int, priority: UInt8) raises:
        if site < 0 or site >= self.capacity:
            raise Error("site out of range for ByteFrontier capacity")
        if self.in_queue[site]:
            return
        var level = Int(priority)
        self.in_queue[site] = True
        self.next_site[site] = _EMPTY
        if self.bucket_head[level] == _EMPTY:
            self.bucket_head[level] = site
            self.bucket_tail[level] = site
        else:
            self.next_site[self.bucket_tail[level]] = site
            self.bucket_tail[level] = site
        var word = level >> 6
        var bit = level & 63
        self.nonempty[word] |= UInt64(1) << UInt64(bit)
        self.count += 1

    def pop(mut self) raises -> Int:
        if self.count == 0:
            raise Error("pop on empty ByteFrontier")
        var level = self._min_level()
        var site = self.bucket_head[level]
        self.bucket_head[level] = self.next_site[site]
        if self.bucket_head[level] == _EMPTY:
            self.bucket_tail[level] = _EMPTY
            var word = level >> 6
            var bit = level & 63
            self.nonempty[word] &= ~(UInt64(1) << UInt64(bit))
        self.next_site[site] = _EMPTY
        self.in_queue[site] = False
        self.count -= 1
        return site

    def _min_level(self) raises -> Int:
        for word in range(_WORDS):
            var mask = self.nonempty[word]
            if mask != 0:
                return (word << 6) + Int(count_trailing_zeros(mask))
        raise Error("empty ByteFrontier has no minimum level")
