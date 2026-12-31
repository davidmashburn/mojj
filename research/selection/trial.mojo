"""Compiled Mojj arms. Only the numeric-tag interpreter below is a host model."""
from mojj._session import Session, evaluate, validate_name
from mojj._syntax import parse
from mojj._site_worklist import SiteWorklist
from mojj.nouns import Noun


def encode(n: Noun) raises -> String:
    var atoms = [n.as_float()] if n.is_scalar() else n.as_floats()
    return n.dtype.describe() + String(n.dims()) + String(atoms)


def check[source: StringLiteral](env: Session, expected: String) raises:
    comptime for mode in range(2):
        comptime optimize = mode == 1
        var got = String()
        try:
            got = encode(evaluate[source, optimize](env))
        except error:
            got = String(error)
        if got != expected:
            raise Error(String(source) + " got " + got + " expected " + expected)
    print(String(source), expected, sep=" => ")


def dispatch[optimize: Bool](env: Session) raises -> Noun:
    # Resolve the entire selector using Mojj's own gather, including negatives.
    var ids = evaluate["ids gather 0 1 2 3", optimize](env)
    var answers = List[Int]()
    for i in ids.as_ints():
        if i == 0:
            answers.append(evaluate["right data", optimize](env).as_int())
        elif i == 1:
            answers.append(evaluate["plus data", optimize](env).as_int())
        elif i == 2:
            answers.append(evaluate["square data", optimize](env).as_int())
        else:
            answers.append(evaluate["3 gather data", optimize](env).as_int())
    return Noun(answers^)


def run_ids(mut env: Session, ids: List[Int], expected: String) raises:
    env.assign("ids", Noun(ids))
    comptime for mode in range(2):
        comptime optimize = mode == 1
        var got = String()
        try:
            got = encode(dispatch[optimize](env))
        except error:
            got = String(error)
        if got != expected:
            raise Error("dispatch " + String(ids) + " got " + got)
    print("dispatch", ids, expected)


def guarded(mut env: Session) raises:
    # GUARD


def main() raises:
    var env = Session()
    env.assign("data", Noun(3))
    var bad = String("gather index out of range")
    for middle in range(2):
        run_ids(env, [2, middle, 2], "Int[3][9.0, 3.0, 9.0]")
        check["ids gather (right append plus laminate square) data"](env, "Int[3][9.0, 3.0, 9.0]")
        check["ids gather (right append plus append square laminate (3 bind gather)) data"](env, bad)
        var expected = String("Int[][9.0]") if middle == 0 else String("Int[][18.0]")
        check["(1 gather ids) gather (square laminate (square plus square)) data"](env, expected)
    check["(square right square) data"](env, "Int[][9.0]")
    check["(square plus square) data"](env, "Int[][18.0]")
    run_ids(env, [2, 2, 0], "Int[3][9.0, 9.0, 3.0]")
    check["ids gather (right append plus laminate square) data"](env, "Int[3][9.0, 9.0, 3.0]")
    run_ids(env, [-2, 0], "Int[2][9.0, 3.0]")
    run_ids(env, [3], bad)
    run_ids(env, [4], bad)
    run_ids(env, List[Int](), "Int[0][]")
    check["ids gather (right append plus append square laminate (3 bind gather)) data"](env, bad)
    check["((3 bind gather) repeat 0) data"](env, "Int[][3.0]")
    check["0 gather (right laminate (plus bind 0.5)) data"](env, "Float64[][3.0]")
    check["right data"](env, "Int[][3.0]")
    env.assign("data", Noun(List[Int]([2, 3, 4])))
    check["1 gather (right laminate behead) data"](env, "Int[3][3.0, 4.0, 0.0]")
    check["behead data"](env, "Int[2][3.0, 4.0]")
    for choice in range(2):
        env.assign("choice", Noun(choice))
        check["choice gather (head laminate (3 bind gather)) data"](env, bad)
        check["(choice gather 0 3) gather data"](env, "Int[][2.0]" if choice == 0 else bad)
        check["choice gather (sum laminate (3 bind gather)) data"](env, bad)
        env.forget("answer")
        var result = String()
        try:
            guarded(env)
            result = encode(env.borrow("answer"))
        except error:
            result = String(error)
        if result != ("Int[][9.0]" if choice == 0 else bad):
            raise Error("guard got " + result)
        print("guard", choice, result)
    for source in ["(square repeat choice) data", "(square ^: choice) data", "(right`square @. choice) data", "(right @. choice) data"]:
        var ast = parse(source, True)
        if ast.error == "":
            raise Error("unexpectedly parsed " + source)
        print(source, ast.error)
