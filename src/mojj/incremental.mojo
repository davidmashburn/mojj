"""Opt-in state for one materialized vector and one expression, mean of square."""

from std.math import isfinite, nan
from .strings import Expr


# Squares are at most 2**32. Every partial sum of at most 2**21
# squares fits both Int64 and the exact integer range of Float64 (2**53).
comptime MAX_MAGNITUDE = 1 << 16
comptime MAX_COUNT = 1 << 21
comptime _Batch = Expr["mean of square"]


def _eligible(x: Float64) -> Bool:
    return (
        isfinite(x) and x >= -Float64(MAX_MAGNITUDE) and x <= Float64(MAX_MAGNITUDE)
        and Float64(Int64(x)) == x
    )


def _square(x: Float64) -> Int64:
    var wide = Int64(x)
    return wide * wide


struct SquareMeanResult(ImplicitlyCopyable):
    """Copy this snapshot when handing a completion to another consumer."""
    var revision: Int
    var dataset_version: Int
    var value: Float64
    var formula_version: Int
    comptime evaluator_version = 1
    comptime numerical_settings = "Float64 mean of square, exact bounded integers or Expr"

    def __init__(
        out self, revision: Int, dataset_version: Int, value: Float64, formula_version: Int = 0
    ):
        self.revision = revision
        self.dataset_version = dataset_version
        self.value = value
        self.formula_version = formula_version

    def matches(self, *, dataset_version: Int, revision: Int, formula_version: Int) -> Bool:
        """Compare a local completion with the active materialization and formula."""
        return (
            self.revision >= 0 and self.revision == revision
            and self.dataset_version == dataset_version
            and self.formula_version == formula_version
        )


struct SquareMean(Movable):
    """One instance per dataset and formula. Revisions start at any nonnegative integer."""
    var revision: Int
    var dataset_version: Int
    var formula_version: Int
    var count: Int
    var sum_squares: Int64
    var value: Float64
    var exact: Bool
    var rebuilds: Int
    var _previous: List[Float64]

    def __init__(out self, dataset_version: Int = 0, formula_version: Int = 0):
        self.dataset_version = dataset_version
        self.formula_version = formula_version
        self.revision = -1
        self.count = 0
        self.sum_squares = 0
        self.value = nan[DType.float64]()
        self.exact = False
        self.rebuilds = 0
        self._previous = List[Float64]()

    def result(self) -> SquareMeanResult:
        return SquareMeanResult(self.revision, self.dataset_version, self.value, self.formula_version)

    def describe(self) -> String:
        """Inspect the expression and the current materialization's eligibility."""
        var phrase = _Batch.describe()
        if self.revision < 0:
            return phrase + " (no input)"
        if self.exact:
            return phrase + " (exact integer accumulator)"
        if self.count > MAX_COUNT:
            return phrase + " (batch, length exceeds " + String(MAX_COUNT) + ")"
        return phrase + " (batch, requires finite integers of magnitude <= " + String(MAX_MAGNITUDE) + ")"

    def _publish(mut self, revision: Int, total: Int64) -> Float64:
        self.revision = revision
        self.count = len(self._previous)
        self.sum_squares = total
        self.exact = True
        # Match _optimizer._reduce_map, including 0 / 0 for empty input.
        self.value = Float64(total) / Float64(self.count)
        return self.value

    def _batch(mut self, revision: Int, values: List[Float64]) raises -> Float64:
        var value = _Batch.reduce(values)
        self._previous = List[Float64]()
        self.revision = revision
        self.count = len(values)
        self.sum_squares = 0  # Only meaningful when exact.
        self.exact = False
        self.value = value
        return value

    def _rebuild(mut self, revision: Int, values: List[Float64]) raises -> Float64:
        if len(values) > MAX_COUNT:
            return self._batch(revision, values)
        var total = Int64(0)
        for x in values:
            if not _eligible(x):
                return self._batch(revision, values)
            total += _square(x)
        self._previous = values.copy()
        self.rebuilds += 1
        return self._publish(revision, total)

    def update(mut self, revision: Int, values: List[Float64]) raises -> Float64:
        """Diff materializations. Ignore redelivery, rebuild on a revision gap."""
        if revision < 0:
            raise Error("negative input revision")
        if revision <= self.revision:
            return self.value
        if not self.exact or revision - 1 != self.revision or len(values) > MAX_COUNT:
            return self._rebuild(revision, values)

        # Remove and add only the changed interval, even for an insertion
        # that shifts an otherwise identical suffix. Never publish half an edit.
        var start = 0
        var old_end = self.count
        var new_end = len(values)
        while start < old_end and start < new_end and self._previous[start] == values[start]:
            start += 1
        while old_end > start and new_end > start and self._previous[old_end - 1] == values[new_end - 1]:
            old_end -= 1
            new_end -= 1
        var total = self.sum_squares
        for i in range(start, old_end):
            total -= _square(self._previous[i])
        for i in range(start, new_end):
            if not _eligible(values[i]):
                return self._batch(revision, values)
            total += _square(values[i])
        if len(values) != self.count:
            self._previous = values.copy()
        else:
            for i in range(start, new_end):
                self._previous[i] = values[i]
        return self._publish(revision, total)

    def update_changed(
        mut self, base_revision: Int, revision: Int, values: List[Float64], indices: List[Int]
    ) raises -> Float64:
        """O(k) replacements from a trusted materializer.

        Indices must cover ALL changed positions, in increasing order.
        Completeness cannot be checked in O(k). Use update for untrusted input.
        A structural edit, invalid index list or uncertain base forces a rebuild.
        """
        if revision < 0:
            raise Error("negative input revision")
        if revision <= self.revision:
            return self.value
        if (
            not self.exact or base_revision != self.revision
            or revision - 1 != self.revision or len(values) != self.count
        ):
            return self._rebuild(revision, values)
        var previous_index = -1
        var total = self.sum_squares
        for i in indices:
            if i <= previous_index or i >= self.count:
                return self._rebuild(revision, values)
            if not _eligible(values[i]):
                return self._batch(revision, values)
            # Each position is replaced once. Each intermediate is the
            # total for a vector of at most count eligible elements.
            total -= _square(self._previous[i])
            total += _square(values[i])
            previous_index = i
        for i in indices:
            self._previous[i] = values[i]
        return self._publish(revision, total)
