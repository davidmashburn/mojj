"""S4 trial: train source features through a fixed weighted directed graph."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal

from mojj import scipy_sparse_csr_matvec
# Reuse the forward trial's private transport and bit-preservation checks.
from aggregate import floats, ints, same_bits


def check_features(
    values: List[Float64], *, feature_rows: Int, expected_rows: Int, channels: Int,
) raises:
    if feature_rows < 0 or expected_rows < 0 or channels < 0:
        raise Error("feature dimensions must be nonnegative")
    if feature_rows != expected_rows:
        raise Error("feature rows must match the operator input")
    if channels == 0:
        if len(values) != 0:
            raise Error("feature storage must match shape")
    elif len(values) % channels != 0 or len(values) // channels != feature_rows:
        raise Error("feature storage must match shape")


def apply_columns(
    data: List[Float64], indices: List[Int], indptr: List[Int],
    features: List[Float64], *, rows: Int, cols: Int, feature_rows: Int, channels: Int,
) raises -> List[Float64]:
    """Row-major dense features; one shipped CSR matvec per column."""
    if rows < 0 or cols < 0:
        raise Error("CSR dimensions must be nonnegative")
    check_features(features, feature_rows=feature_rows, expected_rows=cols, channels=channels)
    if channels > 0 and rows > Int.MAX // channels:
        raise Error("output shape exceeds addressable storage")
    var out = List[Float64]()
    for _ in range(rows * channels):
        out.append(0.)
    if channels == 0:
        var zero = List[Float64]()
        for _ in range(cols):
            zero.append(0.)
        _ = scipy_sparse_csr_matvec(data, indices, indptr, zero, rows=rows, cols=cols)
    for channel in range(channels):
        var rhs = List[Float64]()
        for row in range(cols):
            rhs.append(features[row * channels + channel])
        var column = scipy_sparse_csr_matvec(data, indices, indptr, rhs, rows=rows, cols=cols)
        for row in range(rows):
            out[row * channels + channel] = column[row]
    return out^


struct OwnedTranspose:
    """Trial-local CSR(A.T) snapshot; never borrows original CSR buffers.

    Counting plus stable scatter retains every logical entry, including
    duplicates and explicit zeros. No public sparse type or transpose API.
    """

    var data: List[Float64]
    var indices: List[Int]
    var indptr: List[Int]
    var rows: Int
    var cols: Int

    def __init__(
        out self, data: List[Float64], indices: List[Int], indptr: List[Int],
        *, targets: Int, sources: Int,
    ) raises:
        if targets < 0 or sources < 0:
            raise Error("CSR dimensions must be nonnegative")
        # Validate with the shipped kernel before indexing descriptor arrays.
        # Logical nnz = indptr[targets]; trailing data/indices are not edges.
        var zero = List[Float64]()
        for _ in range(sources):
            zero.append(0.)
        _ = scipy_sparse_csr_matvec(data, indices, indptr, zero, rows=targets, cols=sources)
        var stored = indptr[targets]
        self.rows = sources
        self.cols = targets
        self.indptr = List[Int]()
        for _ in range(sources + 1):
            self.indptr.append(0)
        for entry in range(stored):
            self.indptr[indices[entry] + 1] += 1
        for source in range(sources):
            self.indptr[source + 1] += self.indptr[source]
        var cursor = self.indptr.copy()
        self.data = List[Float64]()
        self.indices = List[Int]()
        for _ in range(stored):
            self.data.append(0.)
            self.indices.append(0)
        for target in range(targets):
            for entry in range(indptr[target], indptr[target + 1]):
                var source = indices[entry]
                var dest = cursor[source]
                self.data[dest] = data[entry]
                self.indices[dest] = target
                cursor[source] += 1

    def pullback(
        self, seed: List[Float64], *, seed_rows: Int, channels: Int,
    ) raises -> List[Float64]:
        return apply_columns(
            self.data, self.indices, self.indptr, seed,
            rows=self.rows, cols=self.cols, feature_rows=seed_rows, channels=channels,
        )


def feature_training_step(
    transpose: OwnedTranspose, features: List[Float64], prediction: List[Float64],
    target: List[Float64], *, channels: Int,
) raises -> List[Float64]:
    """One SGD step on X for L = 1/2 sum((A X - target)^2), fixed A.

    The downstream loss supplies dL/dY = prediction - target. Updating X
    requires A.T applied to that cotangent; X itself is not the RHS.
    """
    check_features(features, feature_rows=transpose.rows, expected_rows=transpose.rows, channels=channels)
    check_features(prediction, feature_rows=transpose.cols, expected_rows=transpose.cols, channels=channels)
    check_features(target, feature_rows=transpose.cols, expected_rows=transpose.cols, channels=channels)
    var residual = List[Float64]()
    for i in range(len(prediction)):
        residual.append(prediction[i] - target[i])
    var gradient = transpose.pullback(residual, seed_rows=transpose.cols, channels=channels)
    var updated = List[Float64]()
    for i in range(len(features)):
        updated.append(features[i] - Float64(1. / 64.) * gradient[i])
    return updated^


def float_words(values: List[Float64]) -> String:
    var words = List[String]()
    for value in values:
        words.append(String(bitcast[DType.uint64](value)))
    return " ".join(words)


def int_words(values: List[Int]) -> String:
    var words = List[String]()
    for value in values:
        words.append(String(value))
    return " ".join(words)


def main() raises:
    # Private text transport, copied across a subprocess boundary:
    # targets|sources|feature_rows|seed_rows|channels|data bits|indices|indptr|
    # feature bits|seed bits|training target bits
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var fields = line.split("|")
        try:
            var targets = Int(fields[0])
            var sources = Int(fields[1])
            var feature_rows = Int(fields[2])
            var seed_rows = Int(fields[3])
            var channels = Int(fields[4])
            var data = floats(fields[5])
            var indices = ints(fields[6])
            var indptr = ints(fields[7])
            var features = floats(fields[8])
            var seed = floats(fields[9])
            var target = floats(fields[10])
            var saved_data = data.copy()
            var saved_indices = indices.copy()
            var saved_indptr = indptr.copy()
            var saved_features = features.copy()
            var saved_seed = seed.copy()
            var saved_target = target.copy()

            var transpose = OwnedTranspose(data, indices, indptr, targets=targets, sources=sources)
            var prediction = apply_columns(
                data, indices, indptr, features,
                rows=targets, cols=sources, feature_rows=feature_rows, channels=channels,
            )
            var gradient = transpose.pullback(seed, seed_rows=seed_rows, channels=channels)
            var updated = feature_training_step(transpose, features, prediction, target, channels=channels)
            var updated_prediction = apply_columns(
                data, indices, indptr, updated,
                rows=targets, cols=sources, feature_rows=sources, channels=channels,
            )

            var saved_prediction = prediction.copy()
            var saved_gradient = gradient.copy()
            var saved_updated = updated.copy()
            var td = transpose.data.copy()
            var ti = transpose.indices.copy()
            var tp = transpose.indptr.copy()
            var second_gradient = transpose.pullback(seed, seed_rows=seed_rows, channels=channels)
            var second_updated = feature_training_step(transpose, features, prediction, target, channels=channels)
            same_bits(second_gradient, gradient)
            same_bits(second_updated, updated)
            if len(gradient):
                gradient[0] = 123456.
            if len(updated):
                updated[0] = -123456.
            # Mutating one result cannot affect inputs, transpose, or next call.
            same_bits(transpose.pullback(seed, seed_rows=seed_rows, channels=channels), saved_gradient)
            same_bits(feature_training_step(transpose, features, prediction, target, channels=channels), saved_updated)
            same_bits(data, saved_data)
            assert_equal(indices, saved_indices)
            assert_equal(indptr, saved_indptr)
            same_bits(features, saved_features)
            same_bits(seed, saved_seed)
            same_bits(target, saved_target)
            same_bits(transpose.data, td)
            assert_equal(transpose.indices, ti)
            assert_equal(transpose.indptr, tp)

            # The snapshot survives mutations to all three original CSR arrays.
            if len(data):
                data[0] = -99999.
                indices[0] = -1
            indptr[0] = -1
            same_bits(transpose.pullback(seed, seed_rows=seed_rows, channels=channels), saved_gradient)
            same_bits(transpose.data, td)
            assert_equal(transpose.indices, ti)
            assert_equal(transpose.indptr, tp)
            if len(data):
                data[0] = saved_data[0]
                indices[0] = saved_indices[0]
            indptr[0] = saved_indptr[0]
            # Past results survive subsequent feature/seed/target mutations.
            if len(features):
                features[0] = 77777.
            if len(seed):
                seed[0] = -77777.
                target[0] = 55555.
            same_bits(prediction, saved_prediction)
            same_bits(second_gradient, saved_gradient)
            same_bits(second_updated, saved_updated)
            same_bits(saved_gradient, transpose.pullback(saved_seed, seed_rows=seed_rows, channels=channels))
            same_bits(saved_updated, feature_training_step(
                transpose, saved_features, saved_prediction, saved_target, channels=channels,
            ))
            print(
                "ok", targets, sources, channels, float_words(saved_prediction),
                float_words(saved_gradient), float_words(saved_updated), float_words(updated_prediction),
                float_words(td), int_words(ti), int_words(tp), sep="|",
            )
        except e:
            print("error", e, sep="|")
