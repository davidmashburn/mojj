from std.benchmark import keep
from std.collections import List
from std.sys import argv
from std.time import perf_counter_ns

from mojj import Expr, Noun


def phrase(signal: Noun, kernel: Noun) raises -> Noun:
    return Expr["((# @ [) ]\\ ]) (+/ . *) (|. @ [)"].dyad(kernel, signal)


def direct(signal: Noun, kernel: Noun) raises -> Noun:
    var width = kernel.length()
    var count = max(0, signal.length() - width + 1)
    var values = List[Float64](capacity=count)
    for i in range(count):
        var total: Float64 = 0
        for j in range(width):
            total += signal.float_values[i + j] * kernel.float_values[width - 1 - j]
        values.append(total)
    return Noun.from_owned_float64(values^)


def run[use_phrase: Bool](signal: Noun, kernel: Noun) raises -> Noun:
    comptime if use_phrase:
        return phrase(signal, kernel)
    else:
        return direct(signal, kernel)


def measure[use_phrase: Bool](mut signal: Noun, kernel: Noun, reps: Int) raises:
    var out = run[use_phrase](signal, kernel)
    var original = signal.float_values[0]
    var start = perf_counter_ns()
    var checksum: Float64 = 0
    for i in range(reps):
        signal.float_values[0] = original + Float64(i % 7)
        out = run[use_phrase](signal, kernel)
        checksum += out.float_values[0]
        keep(out.float_values.unsafe_ptr())
    print(perf_counter_ns() - start, checksum, sep=",")


def main() raises:
    var args = argv()
    var n = Int(args[2])
    var k = Int(args[3])
    if n < 0 or k < 1:
        raise Error("expected nonnegative signal length and positive kernel length")
    var data = List[Float64](capacity=n)
    var weights = List[Float64](capacity=k)
    for i in range(n):
        data.append(Float64((i * 7 + 3) % 31 - 15) / 8)
    for i in range(k):
        weights.append(Float64((i * 5 + 2) % 17 - 7) / 4)
    var signal = Noun.from_owned_float64(data^)
    var kernel = Noun.from_owned_float64(weights^)
    if args[1] == "check":
        for out in [phrase(signal, kernel), direct(signal, kernel)]:
            print(out.rank, out.length())
            for i in range(out.length()):
                print(out.float_values[i])
    elif args[1] == "phrase":
        measure[True](signal, kernel, Int(args[4]))
    elif args[1] == "direct":
        measure[False](signal, kernel, Int(args[4]))
    else:
        raise Error("expected check, phrase, or direct")
