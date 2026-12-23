from std.sys import argv
from trial import sweep


def main() raises:
    var args = argv()
    if len(args) != 2:
        raise Error("expected one integer seed")
    print("seed,source,n,block,schedule,reps,total_ns,sink")
    var seed = Int(args[1])
    sweep["numpy.log1p"](seed, True)
    sweep["scipy.special.log1p"](seed, True)
    sweep["numpy.cbrt"](seed, True)
    sweep["scipy.special.cbrt"](seed, True)
    sweep["numpy.i0"](seed, True)
    sweep["scipy.special.i0"](seed, True)
