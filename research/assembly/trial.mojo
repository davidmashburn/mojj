from mojj._session import Session, evaluate
from mojj.nouns import Noun

def show[source: StringLiteral](env: Session):
    try:
        var n = evaluate[source, False](env)
        var values = [n.as_float()] if n.is_scalar() else n.as_floats()
        print(String(source), n.dtype.describe(), n.dims(), values, sep="|")
    except e:
        print(String(source), "error", e, sep="|")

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
