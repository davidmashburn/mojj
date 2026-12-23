"""Count aligned allocations made while mapping and reducing one vector."""
from std.benchmark import keep
from std.memory import bitcast
from std.testing import assert_equal

from mojj import Noun
from measure import allocate_and_release, begin, end
from replay import uncounted
from timing import eager


def compare[mean: Bool](y: Noun, scenario: String, scratch: Bool) raises:
    var expected = bitcast[DType.uint64](eager[mean](y))
    assert_equal(bitcast[DType.uint64](uncounted[mean](y)), expected)
    for block in range(3):
        keep(y.float_values.unsafe_ptr())
        begin(True)
        var original = eager[mean](y)
        var baseline = end()
        keep(y.float_values.unsafe_ptr())
        begin(True)
        var result = uncounted[mean](y)
        var candidate = end()
        assert_equal(bitcast[DType.uint64](original), expected)
        assert_equal(bitcast[DType.uint64](result), expected)
        assert_equal(baseline[2], UInt64(0))
        assert_equal(candidate[2], UInt64(0))
        var payload = UInt64(8 * y.length())
        assert_equal(baseline[0], UInt64(1))
        assert_equal(baseline[1], payload)
        assert_equal(candidate[0], UInt64(1 if scratch else 0))
        assert_equal(candidate[1], payload if scratch else UInt64(0))
        print(Int(mean), scenario, y.length(), block, baseline[0], baseline[1],
              candidate[0], candidate[1], sep=",")


def both(y: Noun, scenario: String, scratch: Bool) raises:
    compare[False](y, scenario, scratch)
    compare[True](y, scenario, scratch)


def main() raises:
    begin(False)
    allocate_and_release(64)
    var disabled = end()
    assert_equal(disabled[0], UInt64(0))
    begin(True)
    var empty = end()
    assert_equal(empty[0], UInt64(0))
    begin(True)
    allocate_and_release(64)
    var control = end()
    assert_equal(control[0], UInt64(1))
    assert_equal(control[1], UInt64(512))
    assert_equal(control[2], UInt64(0))
    print("mean,case,length,block,eager_calls,eager_bytes,replay_calls,replay_bytes")
    for n in [128, 8192, 65536]:
        var x = List[Float64](capacity=n)
        for i in range(n):
            x.append(Float64((i * 37) % 257 - 128) / 16.)
        both(Noun(x), "finite", False)
        var first = bitcast[DType.float64](UInt64(0x7ff0000000000001))
        var second = bitcast[DType.float64](UInt64(0x7ff0000007654321))
        var early = x.copy()
        early[0] = first
        both(Noun(early), "single", False)
        early[1] = first
        both(Noun(early), "identical", True)
        early[1] = second
        both(Noun(early), "early", True)
        x[n - 2] = first
        x[n - 1] = second
        both(Noun(x), "late", True)
