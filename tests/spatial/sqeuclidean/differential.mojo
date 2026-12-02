"""Read equal-length vectors as signed Float64 words for the live differential."""

from std.collections import List
from std.memory import bitcast

from mojj import scipy_spatial_distance_sqeuclidean
from mojj._accelerate import open_ddot_library
from mojj.spatial_distance import _sqeuclidean


def vector(row: String) raises -> List[Float64]:
    var values = List[Float64]()
    if row != "":
        for word in row.split(" "):
            values.append(bitcast[DType.float64](Int64(Int(word))))
    return values^


def main() raises:
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    print(Bool(open_ddot_library()))
    for row in source.strip().split("\n"):
        var pair = row.split("|")
        var x = vector(String(pair[0]))
        var y = vector(String(pair[1]))
        var public = scipy_spatial_distance_sqeuclidean(x, y)
        var fallback = _sqeuclidean(x, y, "/missing-mojj-sqeuclidean-library")
        print(bitcast[DType.uint64](public), bitcast[DType.uint64](fallback))
