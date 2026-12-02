"""Float64 matrix–vector multiplication from compressed sparse row storage."""

from std.collections import List
from std.math import fma
from std.sys import size_of


def scipy_sparse_csr_matvec(
    data: List[Float64], indices: List[Int], indptr: List[Int], x: List[Float64],
    *, rows: Int, cols: Int,
) raises -> List[Float64]:
    """Multiply a two-dimensional CSR matrix by a length-cols dense vector.

    Each stored entry contributes one Float64 FMA in row storage order.
    Unsorted columns, duplicates and explicit zeros are retained. The last
    row offset is the logical entry count. Extra trailing capacity in data and
    indices is ignored, as in SciPy's three-array CSR constructor.
    """
    comptime assert size_of[Int]() == size_of[Int64](), "CSR indices require a 64-bit Int"
    if rows < 0 or cols < 0:
        raise Error("CSR dimensions must be nonnegative")
    # Compare by subtraction so even rows == Int.MAX cannot wrap.
    if rows != len(indptr) - 1:
        raise Error("CSR indptr length must equal rows + 1")
    if cols != len(x):
        raise Error("CSR vector length must equal the number of columns")
    if len(data) != len(indices):
        raise Error("CSR data and indices must have equal length")
    if indptr[0] != 0:
        raise Error("CSR row offsets must start at zero")
    var stored = indptr[rows]
    if stored < 0 or stored > len(data):
        raise Error("CSR final row offset exceeds storage or is negative")

    var out = List[Float64](capacity=rows)
    var start = 0
    for row in range(rows):
        var end = indptr[row + 1]
        if end < start or end > stored:
            raise Error("CSR row offsets must be nondecreasing and within storage")
        var total = Float64(0.)
        for j in range(start, end):
            var col = indices[j]
            if col < 0 or col >= cols:
                raise Error("CSR column index out of range")
            total = fma(data[j], x[col], total)
        out.append(total)
        start = end
    return out^
