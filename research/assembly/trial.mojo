from mojj._session import Session, evaluate
from mojj.nouns import Noun


def values(n: Noun) raises -> List[Float64]:
    return [n.as_float()] if n.is_scalar() else n.as_floats()


def show[source: StringLiteral](env: Session) raises:
    var reference = evaluate[source, False](env)
    var optimized = evaluate[source, True](env)
    var atoms = values(reference)
    if (
        optimized.dtype != reference.dtype
        or not optimized.same_shape(reference)
        or values(optimized) != atoms
    ):
        raise Error("phrase optimization changed " + String(source))
    print(String(source), reference.dtype.describe(), reference.dims(), atoms, sep="|")


def probe(var x: Noun) raises:
    var env = Session()
    print("IN", x.dims(), x.dtype.describe(), sep="|")
    env.assign("data", x^)
    show["right data"](env)
    show["square data"](env)
    show["increment data"](env)
    show["(right laminate square) data"](env)
    show["(right stitch square) data"](env)
    show["(right (append rank _1) square) data"](env)
    show["(right append square) data"](env)
    show["(right stitch (square stitch increment)) data"](env)
    show["(right laminate (square laminate increment)) data"](env)
    show["((right laminate square) append increment) data"](env)
    show["(laminate append ((laminate of square) append (laminate of increment))) data"](env)
    show["((minimum insert) append (sum append (maximum insert))) data"](env)
    show["(((minimum insert) laminate sum) append (maximum insert)) data"](env)
    show["((right laminate square) append behead) data"](env)
    show["(head laminate right) data"](env)
    show["(right laminate (plus bind 0.5)) data"](env)
    show["(right laminate behead) data"](env)


def main() raises:
    var env = Session()
    probe(Noun(3))
    probe(evaluate["2 3 4"](env))
    probe(evaluate["2 3 reshape 1 2 3 4 5 6"](env))
    probe(evaluate["0 reshape 1"](env))
    probe(evaluate["0 reshape 2"](env))
    probe(evaluate["2 0 reshape 2"](env))
    probe(evaluate["0 3 reshape 2"](env))
