"""Trial only. Maintain both extrema over one materialized rank-one Int array."""
from std.sys import size_of


struct Bounds(ImplicitlyCopyable):
    # The inverted interval is the identity for union, including at Int.MIN.
    var low: Int
    var high: Int

    def __init__(out self):
        self.low = Int.MAX
        self.high = Int.MIN

    def include(mut self, item: Self):
        self.low = min(self.low, item.low)
        self.high = max(self.high, item.high)


def scan(values: List[Int], first: Int, end: Int) -> Bounds:
    var result = Bounds()
    for i in range(first, end):
        result.low = min(result.low, values[i])
        result.high = max(result.high, values[i])
    return result


struct Completion(ImplicitlyCopyable):
    var dataset_version: Int
    var revision: Int
    var formula_version: Int
    var count: Int
    var bounds: Bounds

    def __init__(out self, dataset_version: Int, formula_version: Int):
        self.dataset_version = dataset_version
        self.formula_version = formula_version
        self.revision = -1
        self.count = 0
        self.bounds = Bounds()

    def matches(self, *, dataset_version: Int, revision: Int, formula_version: Int) -> Bool:
        return (
            self.revision >= 0 and self.revision == revision
            and self.dataset_version == dataset_version
            and self.formula_version == formula_version
        )


struct BlockRange[width: Int](Movable):
    var result: Completion
    var rebuilds: Int
    var _blocks: List[Bounds]

    def __init__(out self, *, dataset_version: Int = 0, formula_version: Int = 0):
        comptime assert Self.width > 0, "expected a positive block width"
        self.result = Completion(dataset_version, formula_version)
        self.rebuilds = 0
        self._blocks = List[Bounds]()

    def retained_bytes(self) -> Int:
        return size_of[Self]() + self._blocks.capacity() * size_of[Bounds]()

    @staticmethod
    def _scan_block(values: List[Int], block: Int) -> Bounds:
        var first = block * Self.width
        return scan(values, first, first + min(Self.width, len(values) - first))

    def _publish(mut self, revision: Int, count: Int) -> Completion:
        var total = Bounds()
        for item in self._blocks:
            total.include(item)
        self.result.count = count
        self.result.bounds = total
        self.result.revision = revision
        return self.result

    def update(mut self, revision: Int, values: List[Int]) raises -> Completion:
        if revision < 0:
            raise Error("negative input revision")
        if revision <= self.result.revision:
            return self.result
        var n = 0 if len(values) == 0 else 1 + (len(values) - 1) // Self.width
        self._blocks = List[Bounds](capacity=n)
        for block in range(n):
            self._blocks.append(Self._scan_block(values, block))
        self.rebuilds += 1
        return self._publish(revision, len(values))

    def _adjacent(self, base: Int, revision: Int, count: Int) -> Bool:
        return (
            self.result.revision >= 0 and self.result.revision == base
            and revision - 1 == base and count == self.result.count
        )

    def update_changed(
        mut self, base: Int, revision: Int, values: List[Int], indices: List[Int]
    ) raises -> Completion:
        """The producer supplies every changed position in strictly increasing order."""
        if revision < 0:
            raise Error("negative input revision")
        if revision <= self.result.revision:
            return self.result
        if not self._adjacent(base, revision, len(values)):
            return self.update(revision, values)
        var previous = -1
        for i in indices:
            if i <= previous or i >= len(values):
                return self.update(revision, values)
            previous = i
        var last = -1
        for i in indices:
            var block = i // Self.width
            if block != last:
                self._blocks[block] = Self._scan_block(values, block)
                last = block
        return self._publish(revision, len(values))

    def update_touched(
        mut self, base: Int, revision: Int, values: List[Int], indices: List[Int]
    ) raises -> Completion:
        """All writes to the final vector, in any order, including repeats."""
        if revision < 0:
            raise Error("negative input revision")
        if revision <= self.result.revision:
            return self.result
        if not self._adjacent(base, revision, len(values)):
            return self.update(revision, values)
        for i in indices:
            if i < 0 or i >= len(values):
                return self.update(revision, values)

        # Every stored block is nonempty. Mark dirty blocks with the empty
        # interval so repeated writes need neither sorting nor a second list.
        for i in indices:
            self._blocks[i // Self.width] = Bounds()
        for block in range(len(self._blocks)):
            if self._blocks[block].low > self._blocks[block].high:
                self._blocks[block] = Self._scan_block(values, block)
        return self._publish(revision, len(values))

    def update_between(
        mut self, base: Int, revision: Int, before: List[Int], values: List[Int]
    ) raises -> Completion:
        """Compare with the exact prior materialization when no edits are supplied."""
        if revision < 0:
            raise Error("negative input revision")
        if revision <= self.result.revision:
            return self.result
        if not self._adjacent(base, revision, len(values)) or len(before) != len(values):
            return self.update(revision, values)
        for block in range(len(self._blocks)):
            var first = block * Self.width
            for i in range(first, first + min(Self.width, len(values) - first)):
                if before[i] != values[i]:
                    self._blocks[block] = Self._scan_block(values, block)
                    break
        return self._publish(revision, len(values))
