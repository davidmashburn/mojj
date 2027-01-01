"""Small dense least-squares fits with explicit term rows and rank diagnostics."""

from std.collections import List
from std.math import isfinite
from std.sys import size_of

from ._noun_storage import _validate_float64
from ._qr import _hypot, _pivoted_qr
from .nouns import Noun


def _finite(value: Float64) raises -> Float64:
    if not isfinite(value):
        raise Error("linear fits require finite inputs and intermediates")
    return value


struct LinearFit:
    """Least-squares fit in original term order, with no implicit intercept."""

    var _design: Noun
    var _response: List[Float64]
    var _labels: List[String]
    var _pivots: List[Int]
    var _qr: List[Float64]
    var _basic: List[Float64]
    var rank: Int
    var residual_df: Int
    var tolerance: Float64

    def __init__(
        out self, design: Noun, response: List[Float64], labels: List[String],
        *, tolerance: Float64 = 1.0e-12,
    ) raises:
        """Fit a (terms, observations) Float64 noun and one complete response."""
        _validate_float64(design)
        if design.rank != 2 or not design.axis_length(0) or not design.axis_length(1):
            raise Error("expected a nonempty (terms, observations) matrix")
        var terms = design.axis_length(0)
        var rows = design.axis_length(1)
        if len(response) != rows or len(labels) != terms:
            raise Error("one label per term and one response per observation required")
        if not (0.0 < tolerance < 1.0):
            raise Error("relative rank tolerance must be in (0, 1)")
        if rows > (Int.MAX // size_of[Float64]()) // (terms + 1):
            raise Error("augmented design size overflow")
        var pivots = List[Int](capacity=terms)
        for j in range(terms):
            if labels[j] == "":
                raise Error("term labels must be nonempty")
            for k in range(j):
                if labels[j] == labels[k]:
                    raise Error("duplicate term label: " + labels[j])
            pivots.append(j)

        # Transpose exactly once into the augmented observation-major workspace.
        var width = terms + 1
        var qr = List[Float64](capacity=rows * width)
        for i in range(rows):
            for j in range(terms):
                qr.append(_finite(design.float_values[j * rows + i]))
            qr.append(_finite(response[i]))
        var rank = _pivoted_qr(qr, rows, pivots, tolerance)

        # Solve the independent triangular block. The remaining coefficients
        # are fixed at zero for this particular representative.
        var basic = List[Float64](length=terms, fill=0)
        for i in range(rank - 1, -1, -1):
            var value = qr[i * width + terms]
            for j in range(i + 1, rank):
                value -= qr[i * width + j] * basic[pivots[j]]
            basic[pivots[i]] = _finite(value / qr[i * width + i])
        self._design = design.copy()
        self._response = response.copy()
        self._labels = labels.copy()
        self._pivots = pivots^
        self._qr = qr^
        self._basic = basic^
        self.rank = rank
        self.residual_df = rows - rank
        self.tolerance = tolerance

    def design(self) -> Noun:
        return self._design.copy()

    def labels(self) -> List[String]:
        return self._labels.copy()

    def pivots(self) -> List[Int]:
        """Indices in original term order. Entries after rank are omitted terms."""
        return self._pivots.copy()

    def basic_coefficients(self) -> List[Float64]:
        """One representative in original term order, zeroing omitted terms."""
        return self._basic.copy()

    def is_estimable(self, row: List[Float64]) raises -> Bool:
        """Check whether a new observation or contrast lies in the fitted row space."""
        var terms = len(self._labels)
        if len(row) != terms:
            raise Error("expected one entry per fitted term in design order")
        for value in row:
            _ = _finite(value)
        if self.rank == terms:
            return True

        # With X P = Q [R11 R12], solve R11^T u = row_P[:rank].
        # The remaining entries must equal R12^T u. This checks every
        # dependency without choosing which individual coefficients to trust.
        var width = terms + 1
        var u = List[Float64](capacity=self.rank)
        var u_norm = Float64(0)
        for i in range(self.rank):
            var value = row[self._pivots[i]]
            for j in range(i):
                value -= self._qr[j * width + i] * u[j]
            u.append(_finite(value / self._qr[i * width + i]))
            u_norm = _finite(_hypot(u_norm, u[i]))
        for i in range(self.rank, terms):
            var wanted = row[self._pivots[i]]
            var actual = Float64(0)
            var column_norm = Float64(0)
            for j in range(self.rank):
                var part = _finite(self._qr[j * width + i] * u[j])
                actual += part
                column_norm = _finite(_hypot(column_norm, self._qr[j * width + i]))
            # Allow roundoff even for a theoretically zero cross term.
            var scale = max(abs(wanted), _finite(column_norm * u_norm))
            if abs(_finite(wanted - actual)) > self.tolerance * scale:
                return False
        return True

    def predict(self, row: List[Float64]) raises -> Float64:
        """Predict a supported observation or evaluate an estimable contrast."""
        if not self.is_estimable(row):
            raise Error("row is not estimable from the fitted design")
        var estimate = Float64(0)
        for i in range(len(row)):
            estimate += row[i] * self._basic[i]
        return _finite(estimate)

    def coefficient(self, term: Int) raises -> Float64:
        """Return one identified coefficient, rejecting non-unique estimates."""
        if term < 0 or term >= len(self._labels):
            raise Error("term index out of range")
        var unit = List[Float64](length=len(self._labels), fill=0)
        unit[term] = 1.0
        return self.predict(unit)

    def fitted(self) raises -> List[Float64]:
        """Fitted responses in training order."""
        var rows = len(self._response)
        var result = List[Float64](length=rows, fill=0)
        for j in range(len(self._labels)):
            for i in range(rows):
                result[i] = _finite(result[i] + self._design.float_values[j * rows + i] * self._basic[j])
        return result^

    def residuals(self) raises -> List[Float64]:
        """Observed minus fitted responses in training order."""
        var result = self.fitted()
        for i in range(len(result)):
            result[i] = _finite(self._response[i] - result[i])
        return result^
