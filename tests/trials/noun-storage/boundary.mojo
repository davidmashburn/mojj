"""Route Python-owned buffers through the binding's actual Mojo conversion."""

from std.python import Python
from std.testing import assert_equal, assert_raises
from array_runtime import (
    ArrayStep, ArrayView, _array_data, _array_storage,
    _STORAGE_INT64, _STORAGE_FLOAT64, _STORAGE_BOOL,
)
from mojj.nouns import Noun
from storage import pack


def main() raises:
    var array = Python.import_module("array")
    var ctypes = Python.import_module("ctypes")
    comptime Data = Pointer[Float64, MutUntrackedOrigin]

    var source = array.array("q")
    source.append(9007199254740993)
    assert_equal(Int(py=source.itemsize), 8)
    var address = Int(py=source.buffer_info()[0])
    var view = ArrayView(Data(unsafe_from_address=address), 1, 0, 0, 0)
    var scalar = pack(view.noun(ArrayStep.NAME_INT64)).unpack()
    source.pop()
    assert_equal(scalar.rank, 0)
    assert_equal(_array_storage(scalar), _STORAGE_INT64)
    var integer = ctypes.c_int64.from_address(Int(_array_data(scalar)))
    assert_equal(Int(py=integer.value), 9007199254740993)
    assert_equal(scalar.as_int(), 9007199254740993)

    var floats = array.array("d")
    floats.append(-0.0)
    floats.append(2.5)
    assert_equal(Int(py=floats.itemsize), 8)
    address = Int(py=floats.buffer_info()[0])
    view = ArrayView(Data(unsafe_from_address=address), 2, 2, 1, 2)
    var matrix = pack(view.noun()).unpack()
    floats.pop()
    assert_equal(matrix.dims(), [1, 2])
    assert_equal(_array_storage(matrix), _STORAGE_FLOAT64)
    var first = ctypes.c_int64.from_address(Int(_array_data(matrix)))
    assert_equal(Int(py=first.value), Int.MIN)
    assert_equal(matrix.float_values[1], 2.5)

    var empty = ArrayView(None, 0, 2, 2, 0)
    assert_equal(pack(empty.noun()).unpack().dims(), [2, 0])
    var invalid = ArrayView(None, 1, 1, 1, 0)
    with assert_raises(contains="null scientific input buffer"):
        _ = pack(invalid.noun())

    # Bool is output-only at the scientific Python boundary.
    var mask = pack(Noun(List[Bool]([True, False]))).unpack()
    assert_equal(_array_storage(mask), _STORAGE_BOOL)
    var flag = ctypes.c_uint8.from_address(Int(_array_data(mask)))
    assert_equal(Int(py=flag.value), 1)
    assert_equal(mask.as_bools(), [True, False])
    print("Python buffer conversions passed")
