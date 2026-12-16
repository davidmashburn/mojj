"""A native-verb counterexample to substituting lane-first for cell-first fold."""

from std.collections import List
from std.testing import assert_equal

from mojj.nouns import Noun
from mojj.real_verbs import Logarithm
from mojj.verbs import Insert
from models import list_definition, coordinate_definition


def list_error(source: Noun) -> String:
    try:
        _ = list_definition[Logarithm](source)
    except err:
        return String(err)
    return ""


def coordinate_error(source: Noun) -> String:
    try:
        _ = coordinate_definition[Logarithm](source)
    except err:
        return String(err)
    return ""


def native_error(source: Noun) -> String:
    try:
        _ = Insert[Logarithm].monad(source)
    except err:
        return String(err)
    return ""


def main() raises:
    # Native: first combine rows [2,0] and [4,0]. Column one raises.
    # Both models: finish column zero first, reaching its invalid base -1.
    var source = Noun(List[Int]([-1, 2, 2, 0, 4, 0])).with_shape([3, 2])
    var native = native_error(source)
    var listed = list_error(source)
    var tabulated = coordinate_error(source)
    assert_equal(native, "Logarithm is undefined for two infinite logarithms")
    assert_equal(listed, "Logarithm requires Complex for a negative argument")
    assert_equal(tabulated, listed)
    print("native:", native)
    print("list and coordinate:", listed)
    print("passed native Logarithm cross-lane error-order counterexample")
