"""One entry point for the notation probe and the existing family demo."""
from std.sys import argv
from probe import main as inspect_phrase
from mojj.polynomial import CheckedPolynomial
from demo import formula, number, through, unbound
from deferred import Fraction, q


def select_member() raises:
    var args = argv()
    var p = CheckedPolynomial(String(args[1]))
    var depth = Int(args[2])
    print("family     ", unbound(p, depth))
    if len(args) == 3:
        return
    var point = q(Int(args[3]), Int(args[4]))
    var values = List[Fraction]()
    var stop = 5 + 2 * depth
    for i in range(5, stop, 2):
        values.append(q(Int(args[i]), Int(args[i + 1])))
    var selected = through(p, depth, point, values)
    print("member     ", formula(selected))
    if len(args) > stop:
        var x = q(Int(args[stop]), Int(args[stop + 1]))
        print("p(" + number(x) + ") =", number(selected(x)))


def main() raises:
    var args = argv()
    if len(args) == 2:
        inspect_phrase()
    else:
        try:
            select_member()
        except err:
            print("error", err)
