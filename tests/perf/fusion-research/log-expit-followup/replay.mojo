"""Single input traversal with position-preserving NaN replay. No timings."""

from std.math import inf, isnan, nan
from std.memory import bitcast
from std.testing import assert_equal

from mojj import Noun, numpy_mean, numpy_sum, scipy_special_log_expit
from mojj._float64 import _rounded_intermediate
from mojj._pairwise_sum import _Float64Source, _pairwise_sum
from mojj.scipy_special import LogExpit


struct Trace:
    var reads: Int
    var maps: Int
    var ordered: Bool
    var first: Int
    var payload: Float64
    var replay: List[Float64]

    def __init__(out self):
        self.reads = 0
        self.maps = 0
        self.ordered = True
        self.first = -1
        self.payload = 0.
        self.replay = List[Float64]()


@fieldwise_init
struct Reader[a: Origin[mut=False], b: Origin[mut=True]](_Float64Source):
    var values: Pointer[List[Float64], Self.a]
    var trace: Pointer[Trace, Self.b]

    def at(self, i: Int) -> Float64:
        ref t = self.trace[]
        t.ordered &= i == t.reads
        t.reads += 1
        var x = self.values[][i]
        if t.first >= 0 and not isnan(x):
            return 0.
        t.maps += 1
        var mapped = _rounded_intermediate(LogExpit.apply(x))
        if isnan(mapped):
            if t.first < 0:
                t.first = i
                t.payload = mapped
            else:
                if not len(t.replay):
                    t.replay = List[Float64](length=len(self.values[]), fill=0.)
                    t.replay[t.first] = t.payload
                t.replay[i] = mapped
        return mapped


def prefix[S: _Float64Source](reader: S, start: Int, count: Int) -> Float64:
    # Stop at the first contaminated leaf. Keep the exact finite grouping.
    if count <= 128:
        return _pairwise_sum(reader, start, count)
    var split = count // 2
    split -= split % 8
    var left = prefix(reader, start, split)
    if isnan(left):
        return left
    return left + prefix(reader, start + split, count - split)


@no_inline
def reduce[mean: Bool](y: Noun) raises -> Float64:
    comptime if mean:
        return numpy_mean(y).as_float()
    else:
        return numpy_sum(y).as_float()


def candidate[mean: Bool](y: Noun, mut trace: Trace) raises -> Float64:
    var n = y.length()
    var reader = Reader[origin_of(y.float_values), origin_of(trace)](
        Pointer(to=y.float_values), Pointer(to=trace)
    )
    var total = 0. + prefix(reader, 0, n)
    # Later non-NaNs cannot change a NaN result. Keep every mapped NaN in
    # its original slot so conflicting payloads encounter the eager reducer.
    for i in range(reader.trace[].reads, n):
        _ = reader.at(i)
    if len(trace.replay):
        var replay = trace.replay^
        trace.replay = List[Float64]()
        return reduce[mean](Noun.from_owned_float64(replay^))
    comptime if mean:
        return total / Float64(n) if n else nan[DType.float64]()
    else:
        return total


def check(y: Noun) raises:
    var eager = scipy_special_log_expit(y)
    var expected_maps = 0
    var seen = False
    for x in y.float_values:
        expected_maps += Int(not seen or isnan(x))
        seen |= isnan(x)
    comptime for mode in range(2):
        comptime mean = Bool(mode)
        var trace = Trace()
        var result = candidate[mean](y, trace)
        assert_equal(trace.reads, y.length())
        assert_equal(trace.ordered, True)
        assert_equal(trace.maps, expected_maps)
        assert_equal(
            bitcast[DType.uint64](result), bitcast[DType.uint64](reduce[mean](eager))
        )


def main() raises:
    var payloads: List[UInt64] = [
        0x7ff0000000000001, 0x7ff0000007654321,
        0xfff8000000000001, 0x7ff800000000abcd,
    ]
    var special: List[Float64] = [
        0., -0., 5e-324, -5e-324, 1.e308, -1.e308,
        inf[DType.float64](), -inf[DType.float64](),
    ]
    # Reproduce the eight-element x86 direct-reader witness from 5753bc7.
    var witness = List[Float64](length=8, fill=0.375)
    witness[0] = bitcast[DType.float64](payloads[0])
    witness[1] = bitcast[DType.float64](payloads[1])
    check(Noun(witness))
    var cases = 1
    for n in [0, 1, 2, 7, 8, 9, 16, 127, 128, 129, 255, 256, 257, 8192, 65536]:
        var data = List[Float64](length=n, fill=0.375)
        check(Noun(data))
        for i in range(n):
            data[i] = Float64(i % 23 - 13) / 7.
        check(Noun(data))
        for i in range(n):
            data[i] = special[i % len(special)]
        check(Noun(data))
        cases += 3
        var positions = List[Int]()
        for p in [0, 1, 7, 8, 63, 64, 127, 128, n // 2, n - 1]:
            if p >= 0 and p < n and p not in positions:
                positions.append(p)
        for p in positions:
            for a in payloads:
                data[p] = bitcast[DType.float64](a)
                check(Noun(data))
                cases += 1
                for q in positions:
                    if q <= p:
                        continue
                    for b in payloads:
                        data[q] = bitcast[DType.float64](b)
                        check(Noun(data))
                        cases += 1
                    data[q] = special[q % len(special)]
                data[p] = special[p % len(special)]
        for step in [0, 1]:
            for i in range(n):
                data[i] = bitcast[DType.float64](payloads[(i * step) % len(payloads)])
            if n > 2:
                check(Noun(data))
                cases += 1
    print(cases, "vectors matched for sum and mean, including input and map counts")
