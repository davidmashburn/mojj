"""Nested functions as S/K graphs, using the same reducer as arrays.sk."""

from dataclasses import dataclass

from sk import K, S, abstract, apply, link, observe


@dataclass(frozen=True)
class Lam:
    name: str
    body: object


def translate(expr):
    """Strings are variables, pairs are applications. Eliminate inner binders first."""
    if isinstance(expr, str):
        return "v" + expr
    if isinstance(expr, Lam):
        return abstract("v" + expr.name, translate(expr.body))
    function, argument = expr
    return translate(function), translate(argument)


def closed(expr):
    try:
        return link(translate(expr), {S: S, K: K})
    except KeyError as exc:
        raise ValueError(f"free variable {exc.args[0][1:]}") from None


def numeral(n):
    if n < 0:
        raise ValueError("expected a natural number")
    body = "start"
    for _ in range(n):
        body = ("step", body)
    return Lam("step", Lam("start", body))


YES = Lam("yes", Lam("no", "yes"))
NO = Lam("yes", Lam("no", "no"))
ZERO_TEST = Lam("n", (("n", Lam("ignored", NO)), YES))

ZERO = Lam("zero", Lam("succ", "zero"))
NEXT = Lam("tail", Lam("zero", Lam("succ", ("succ", "tail"))))
TO_SCOTT = Lam("n", (("n", NEXT), ZERO))
SUCCESSOR = Lam("n", Lam("zero", Lam("succ", ("succ", (TO_SCOTT, "n")))))
ADDITION = Lam("m", Lam("n", (("m", NEXT), (("n", NEXT), ZERO))))
MULTIPLICATION = Lam("m", Lam("n", (("m", Lam("acc", (("n", NEXT), "acc"))), ZERO)))


def read_scott(term, *, limit):
    """Count one-argument successor cells up to a caller-supplied bound."""
    zero, succ = object(), object()
    for count in range(limit + 1):
        tag, args = observe(term, zero, succ)
        if tag is zero and not args:
            return count
        if tag is not succ or len(args) != 1:
            raise ValueError("malformed Scott numeral")
        term, = args
    raise RuntimeError("Scott numeral exceeded the trial size budget")


def check(zero_test, to_scott, successor, numerals):
    for n, value in enumerate(numerals):
        choice = observe(apply(zero_test, value), "yes", "no")
        if choice != ("yes" if n == 0 else "no", []):
            raise AssertionError((n, choice))
        for program, expected in ((to_scott, n), (successor, n + 1)):
            actual = read_scott(apply(program, value), limit=n + 1)
            if actual != expected:
                raise AssertionError((n, expected, actual))


def check_binary(addition, multiplication, numerals):
    """Check the full Church-input grid with exact Scott output bounds."""
    numerals = tuple(numerals)
    for m, left in enumerate(numerals):
        for n, right in enumerate(numerals):
            for program, expected in ((addition, m + n), (multiplication, m * n)):
                actual = read_scott(apply(program, left, right), limit=expected)
                if actual != expected:
                    raise AssertionError((m, n, expected, actual))


if __name__ == "__main__":
    check(closed(ZERO_TEST), closed(TO_SCOTT), closed(SUCCESSOR),
          (closed(numeral(n)) for n in range(65)))
    print("Zero test, conversion and successor agree on Church inputs 0 through 64.")
    check_binary(closed(ADDITION), closed(MULTIPLICATION),
                 (closed(numeral(n)) for n in range(9)))
    print("Addition and multiplication agree on every pair of Church inputs 0 through 8.")
