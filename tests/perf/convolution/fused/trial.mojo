from std.benchmark import keep
from std.collections import List
from std.sys import argv
from std.time import perf_counter_ns

from mojj import Expr, Noun
from mojj.array_modifiers import Dot, Prefix
from mojj.arrays import ReverseRotate
from mojj.verbs import Atop, Fork, Insert, Left, Plus, Right, Tally, Times

comptime PUBLIC = 0
comptime EAGER = 1
comptime DIRECT = 2

comptime Eager = Fork[
    Fork[Atop[Tally, Left], Prefix[Right], Right],
    Dot[Insert[Plus], Times], Atop[ReverseRotate, Left],
]


def phrase(signal: Noun, kernel: Noun) raises -> Noun:
    return Expr["((# @ [) ]\\ ]) (+/ . *) (|. @ [)"].dyad(kernel, signal)


def direct(signal: Noun, kernel: Noun) raises -> Noun:
    var width = kernel.length()
    var count = max(0, signal.length() - width + 1)
    var values = List[Float64](capacity=count)
    for i in range(count):
        var total = signal.float_values[i + width - 1] * kernel.float_values[0]
        for j in range(width - 2, -1, -1):
            total = signal.float_values[i + j] * kernel.float_values[width - 1 - j] + total
        values.append(total)
    return Noun.from_owned_float64(values^)


def run[implementation: Int](signal: Noun, kernel: Noun) raises -> Noun:
    comptime if implementation == PUBLIC:
        return phrase(signal, kernel)
    elif implementation == EAGER:
        return Eager.dyad(kernel, signal)
    else:
        return direct(signal, kernel)


def measure[implementation: Int](mut signal: Noun, kernel: Noun, reps: Int) raises:
    if signal.length() < kernel.length() or reps < 1:
        raise Error("timing requires a nonempty output and positive repetition count")
    var out = run[implementation](signal, kernel)
    var original = signal.float_values[0]
    var start = perf_counter_ns()
    var checksum: Float64 = 0
    for i in range(reps):
        signal.float_values[0] = original + Float64(i % 7)
        out = run[implementation](signal, kernel)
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
        for out in [phrase(signal, kernel), Eager.dyad(kernel, signal), direct(signal, kernel)]:
            print(out.rank, out.length())
            for i in range(out.length()):
                print(out.float_values[i])
    elif args[1] == "phrase":
        measure[PUBLIC](signal, kernel, Int(args[4]))
    elif args[1] == "eager":
        measure[EAGER](signal, kernel, Int(args[4]))
    elif args[1] == "direct":
        measure[DIRECT](signal, kernel, Int(args[4]))
    else:
        raise Error("expected check, phrase, eager, or direct")
