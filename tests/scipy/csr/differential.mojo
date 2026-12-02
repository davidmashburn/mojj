"""Evaluate encoded CSR layouts from the SciPy and structural oracles."""

from std.collections import List
from std.memory import bitcast

from mojj.sparse_csr import scipy_sparse_csr_matvec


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
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    for line in source.splitlines():
        var fields = line.split("|")
        try:
            var output = scipy_sparse_csr_matvec(
                floats(fields[2]), ints(fields[3]), ints(fields[4]), floats(fields[5]),
                rows=Int(fields[0]), cols=Int(fields[1]),
            )
            var bits = List[String](capacity=len(output))
            for value in output:
                bits.append(String(bitcast[DType.uint64](value)))
            print("ok", " ".join(bits), sep="|")
        except e:
            print("error", e, sep="|")
