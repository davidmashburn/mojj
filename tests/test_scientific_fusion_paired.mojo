from mojj import Expr
from mojj.strings import _Verb
from test_scientific_fusion import special_values, word


def check[name: StringLiteral]():
    comptime one = "numpy.diff of " + name
    comptime two = "numpy.diff of (" + one + ")"
    comptime late = name + " of numpy.diff"
    comptime assert _Verb[one, Expr[one].ast.root].Region.uses_rolling
    comptime assert _Verb[two, Expr[two].ast.root].Region.uses_rolling
    comptime assert not _Verb[late, Expr[late].ast.root].Region.uses_rolling


def main() raises:
    check["numpy.log1p"]()
    check["scipy.special.log1p"]()
    check["numpy.cbrt"]()
    check["scipy.special.cbrt"]()
    check["numpy.i0"]()
    check["scipy.special.i0"]()
    var special = special_values()
    word["numpy.cbrt"](special)
    word["numpy.i0"](special)
    word["scipy.special.i0"](special)
