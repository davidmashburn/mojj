"""Generate the four positive Taylor polynomials in the trial build directory."""

import mpmath as mp


def coefficients(anchor, precision):
    with mp.workdps(precision):
        a = mp.mpf(anchor)
        width = 1 if anchor == 1 else a/2
        terms = [mp.erfc(a / mp.sqrt(2)) * mp.exp(a*a/2) / 2]
        terms.append(1 / mp.sqrt(2*mp.pi) - a*terms[0])
        for k in range(2, 100):
            terms.append((terms[-2] - a*terms[-1]) / k)
            assert terms[-1] > 0
            if terms[-1] * width**k < mp.mpf("1e-21"):
                return list(map(float, terms))
    raise AssertionError(f"series too long at {anchor}")


def generate():
    lines = ["from std.math import fma", "", "def scaled_tail(a: Float64) -> Float64:",
             "    var q: Float64"]
    for a in (1, 2, 4, 8):
        terms = coefficients(a, 120)
        assert terms == coefficients(a, 200)
        branch = "if" if a == 1 else "elif"
        lines.append(f"    {branch} a < {a}.:" if a < 8 else "    else:")
        lines.extend([f"        var h = {a}. - a", f"        q = {terms[-1]}"])
        lines.extend(f"        q = fma(h, q, {c})" for c in reversed(terms[:-1]))
    lines.append("    return q")
    return "\n".join(lines) + "\n"
