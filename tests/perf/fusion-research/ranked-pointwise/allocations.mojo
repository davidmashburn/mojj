"""Count runtime allocations for one evaluation on the same owned input."""
from std.ffi import external_call
from mojj import Noun
from replay import affine, odds, roots, same, trig
from trial import evaluate, input, Schedule


def count[phrase: StringLiteral](y: Noun) raises:
    var expected = evaluate[phrase, Schedule.eager_words](y)
    comptime for schedule in range(3):
        var calls: UInt64 = 0
        var nbytes: UInt64 = 0
        external_call["start_measuring", NoneType]()
        var result = evaluate[phrase, schedule](y)
        external_call["stop_measuring", NoneType](Pointer(to=calls), Pointer(to=nbytes))
        same(result, expected)
        print(phrase, y.rank, y.length(), schedule, calls, nbytes, sep=",")


def main() raises:
    print("phrase,rank,n,schedule,allocations,bytes")
    var high = List[Int](length=64, fill=1)
    high[33] = 32768
    for dims in [List[Int](), List[Int]([7, 0, 3]), List[Int]([128, 256]), high^]:
        var y = input(dims, 731)
        count[affine](y)
        count[roots](y)
        count[trig](y)
        count[odds](y)
