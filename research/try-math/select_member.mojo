"""One entry point for the notation probe and the existing family demo."""
from std.sys import argv
from probe import main as inspect_phrase
from demo import Context, Choices, formula, number
from deferred import Fraction, q


def select_member() raises:
    var args = argv()
    var env = Context(1, 0)
    var choices = Choices(env.scope, Dict[Int, Fraction]())
    var f = env.extract(String(args[1]))
    var depth = Int(args[2])
    for _ in range(depth):
        f = env.integrate(f)
    print("family     ", formula(f, choices))
    if len(args) == 3:
        return
    var point = q(Int(args[3]), Int(args[4]))
    var values = List[Fraction]()
    var stop = 5 + 2 * depth
    for i in range(5, stop, 2):
        values.append(q(Int(args[i]), Int(args[i + 1])))
    var selected = choices.through(f, point, values)
    print("member     ", formula(f, selected))
    if len(args) > stop:
        var x = q(Int(args[stop]), Int(args[stop + 1]))
        print("p(" + number(x) + ") =", number(selected.member(f)(x)))


def main() raises:
    var args = argv()
    if len(args) == 2:
        inspect_phrase()
    else:
        try:
            select_member()
        except err:
            print("error", err)
