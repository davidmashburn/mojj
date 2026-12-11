"""S4 trial-only caller: aggregate dense vertex features through sparse edges."""

from std.collections import List
from std.memory import bitcast
from std.testing import assert_equal

from mojj import scipy_sparse_csr_matvec


def aggregate_features(
    data: List[Float64], indices: List[Int], indptr: List[Int],
    features: List[Float64], *, vertices: Int, feature_rows: Int, channels: Int,
) raises -> List[Float64]:
    """Experimental row-major (vertices, channels) input and fresh output.

    A[target, source] weights source features accumulated at the target.
    The graph remains CSR; only features and the result are dense.
    """
    if vertices < 0 or feature_rows < 0 or channels < 0:
        raise Error("feature dimensions must be nonnegative")
    if feature_rows != vertices:
        raise Error("feature rows must equal graph vertices")
    # Check the flat length without multiplying potentially invalid dimensions.
    if channels == 0:
        if len(features) != 0:
            raise Error("feature storage must match shape")
    elif len(features) % channels != 0 or len(features) // channels != feature_rows:
        raise Error("feature storage must match shape")

    var out = List[Float64](capacity=len(features))
    for _ in range(len(features)):
        out.append(0.)
    if channels == 0:
        # Do not silently accept an invalid CSR descriptor just because there
        # are no channels. Reuse the existing validation via one zero RHS.
        var zero = List[Float64](capacity=vertices)
        for _ in range(vertices):
            zero.append(0.)
        _ = scipy_sparse_csr_matvec(
            data, indices, indptr, zero, rows=vertices, cols=vertices,
        )
    for channel in range(channels):
        var rhs = List[Float64](capacity=vertices)
        for vertex in range(vertices):
            rhs.append(features[vertex * channels + channel])
        var column = scipy_sparse_csr_matvec(
            data, indices, indptr, rhs, rows=vertices, cols=vertices,
        )
        for vertex in range(vertices):
            out[vertex * channels + channel] = column[vertex]
    return out^


def same_bits(actual: List[Float64], expected: List[Float64]) raises:
    assert_equal(len(actual), len(expected))
    for i in range(len(actual)):
        assert_equal(bitcast[DType.uint64](actual[i]), bitcast[DType.uint64](expected[i]))


def ints(field: StringSlice) raises -> List[Int]:
    var values = List[Int]()
    if field.byte_length():
        for token in field.split(" "):
            values.append(Int(token))
    return values^


def floats(field: StringSlice) raises -> List[Float64]:
    var values = List[Float64]()
    for word in ints(field):
        values.append(bitcast[DType.float64](Int64(word)))
    return values^


def main() raises:
    # Private fixture transport, not a Mojj format or a Python sparse binding:
    # vertices|feature_rows|channels|data bits|indices|indptr|feature bits
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var fields = line.split("|")
        try:
            var vertices = Int(fields[0])
            var feature_rows = Int(fields[1])
            var channels = Int(fields[2])
            var data = floats(fields[3])
            var indices = ints(fields[4])
            var indptr = ints(fields[5])
            var features = floats(fields[6])
            var saved_data = data.copy()
            var saved_indices = indices.copy()
            var saved_indptr = indptr.copy()
            var saved_features = features.copy()
            var first = aggregate_features(
                data, indices, indptr, features,
                vertices=vertices, feature_rows=feature_rows, channels=channels,
            )
            var second = aggregate_features(
                data, indices, indptr, features,
                vertices=vertices, feature_rows=feature_rows, channels=channels,
            )
            same_bits(first, second)
            assert_equal(len(second), len(features))
            var saved_result = second.copy()
            if len(first):
                # A changed output must not alias the next call or any input.
                first[0] = 123456.
            same_bits(data, saved_data)
            assert_equal(indices, saved_indices)
            assert_equal(indptr, saved_indptr)
            same_bits(features, saved_features)
            same_bits(second, saved_result)
            if len(features):
                # Conversely, changing an input must not change a past result.
                features[0] = -654321.
                same_bits(second, saved_result)
                features[0] = saved_features[0]
            var bits = List[String](capacity=len(second))
            for value in second:
                bits.append(String(bitcast[DType.uint64](value)))
            print("ok", vertices, channels, " ".join(bits), sep="|")
        except e:
            print("error", e, sep="|")
