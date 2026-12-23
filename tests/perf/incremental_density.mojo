"""Matched batch and delta blocks at intermediate edit densities."""
from std.benchmark import keep
from std.sys import argv
from std.sys import size_of
from std.testing import assert_equal
from incremental import SAMPLES, now
from incremental_materialization import Producer, BORROWED, DELTA, OWNED
from mojj.incremental import SquareMean


def measure[synchronous: Bool](n: Int, divisor: Int, scattered: Bool, trial: Int) raises:
    var k = n // divisor
    var repeats = 16 if n == 4096 else 1
    comptime method = BORROWED if synchronous else OWNED
    var batch = Producer(n)
    var delta = Producer(n)
    _ = delta.state.update(0, delta.source)
    var a = List[Float64](length=repeats, fill=0.)
    var b = a.copy()
    var blocks = List[Tuple[Int, Int, Int]](capacity=SAMPLES)
    for sample in range(SAMPLES):
        var batch_ns: Int
        var delta_ns: Int
        if (sample + trial) % 2 == 0:
            batch_ns = batch.measure[method, synchronous](k, scattered, a)
            delta_ns = delta.measure[DELTA, synchronous](k, scattered, b)
        else:
            delta_ns = delta.measure[DELTA, synchronous](k, scattered, b)
            batch_ns = batch.measure[method, synchronous](k, scattered, a)
        assert_equal(a, b)

        var start = now()
        var cold = SquareMean()
        var value = cold.update(delta.revision, delta.source)
        keep(cold._previous.unsafe_ptr())
        var setup_ns = now() - start
        assert_equal(value, b[repeats - 1])
        blocks.append((batch_ns, delta_ns, setup_ns))

    assert_equal(delta.state.rebuilds, 1)
    assert_equal(delta.state.revision, repeats * SAMPLES)
    assert_equal(batch.source, delta.source)
    var retained = size_of[SquareMean]() + delta.state._previous.capacity() * size_of[Float64]()
    for sample in range(SAMPLES):
        var block = blocks[sample]
        print(
            trial, n, k, Int(scattered), sample, repeats, retained,
            block[0], block[1], block[2], sep=",",
        )


def sweep[synchronous: Bool]() raises:
    comptime if synchronous:
        print("trial,n,k,scattered,sample,repeats,retained_bytes,borrowed_ns,delta_ns,setup_ns")
    else:
        print("trial,n,k,scattered,sample,repeats,retained_bytes,owned_ns,delta_ns,setup_ns")
    for trial in range(2):
        for n in List[Int]([4096, 1048576]):
            for step in range(6):
                var divisor = 1 << (6 - step if trial == 0 else step + 1)
                measure[synchronous](n, divisor, trial == 1, trial)
                measure[synchronous](n, divisor, trial == 0, trial)


def main() raises:
    var args = argv()
    if len(args) == 1:
        sweep[False]()
    elif len(args) == 2 and args[1] == "--synchronous":
        sweep[True]()
    else:
        raise Error("expected no options or --synchronous")
