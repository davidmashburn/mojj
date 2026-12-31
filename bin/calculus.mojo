from std.sys import argv, exit, stderr
import mojj as jj


def main() raises:
    var args = argv()
    var source: String
    with open("/dev/stdin", "r") as stream:
        source = stream.read()
    try:
        var formula = jj.calculus(source, Int(args[1]))
        if len(args) == 2:
            print(formula.describe())
        else:
            var point = List[Float64]()
            for i in range(2, len(args)):
                point.append(Float64(args[i]))
            print(formula.display_at(point))
    except e:
        print("mojj math:", e, file=stderr)
        exit(1)
