"""Audit the observation table independently of the native replay."""
from contextlib import redirect_stdout
from io import StringIO
import unittest

from obstructions import HERE, split
from inline_basis import (
    AXES, CASES, DIRECT, STRICT, Valence, arms, check_direct, compare, context_checks,
    described_arms, report, with_contexts, with_descriptions,
)


class InlineChecks(unittest.TestCase):
    def test_inventory(self):
        menu, free = arms()
        self.assertEqual(len(menu), 191)
        self.assertEqual(free, {"LEFT/M", "RIGHT/M", "LEFT/D", "RIGHT/D"})

    def test_obstruction_parts(self):
        source = (HERE.parent / "primitive-obstructions.mojo").read_text()
        menu, _ = arms()
        parts = list(split(source, menu))
        self.assertEqual([part.count("](matrix)") for part in parts], [48, 48, 48, 47])
        prefix = source[:source.index('    monad["')]
        for part in parts:
            self.assertTrue(part.startswith(prefix))
        self.assertEqual(prefix + "".join(p[len(prefix):] for p in parts), source)
        broken = source.replace('    dyad["and"]', '    unexpected()\n    dyad["and"]')
        with self.assertRaisesRegex(ValueError, "contiguous census"):
            list(split(broken, menu))

    @staticmethod
    def row(word, rank="0", outcome="Int[] 1"):
        values = [outcome] + ["error"] * (CASES[Valence.MONAD] - 1)
        return "\t".join(["M", word, rank, *values])

    def test_ties_and_separations(self):
        menu = {(Valence.MONAD, name): name for name in ("free", "tied", "type", "rank", "admit")}
        rows = [self.row("free"), self.row("tied"), self.row("type", outcome="Bool[] True"),
                self.row("rank", rank="-1"), self.row("admit").replace("error", "Int[] 1", 1)]
        groups = compare(menu, "\n".join(rows))
        self.assertEqual(len(groups), 4)
        with redirect_stdout(StringIO()):
            self.assertEqual(report(groups, {"free"}), 3)

    def test_direct_ties_require_exact_bits(self):
        menu, free = arms()
        value = "Float64[2] zero:0 nan:9221120237041090561"
        rows = [self.row(word, outcome=value) for (arm, word), key in menu.items()
                if arm == Valence.MONAD and (key in DIRECT or key in DIRECT.values())]
        subset = {key: val for key, val in menu.items() if val in DIRECT or val in DIRECT.values()}
        def observed(lines, exact=True):
            return compare(subset, "\n".join(lines), exact=exact)
        exact = observed(rows)
        self.assertEqual(check_direct(menu, exact, free), 181)
        self.assertEqual(check_direct(menu, exact, free, STRICT), 183)
        self.assertEqual(DIRECT.keys() - STRICT.keys(), {"numpy_real/M", "numpy_conjugate/M"})
        checks = list(context_checks(menu))
        self.assertEqual(len(set(checks)), 8 + 11 * len(AXES))
        for axis in AXES:
            self.assertIn(f'    check_axis["scipy.integrate.trapezoid axis {axis}", '
                          f'"numpy.trapezoid axis {axis}"](monads)', checks)
        for (arm, word), key in menu.items():
            if key in STRICT or key in STRICT.values():
                self.assertIn(f'    reject_derivative("{word}")', checks)
        for old, new in (("zero:0", "zero:9223372036854775808"), ("0561", "0562")):
            changed = [rows[0].replace(old, new), *rows[1:]]
            self.assertEqual(observed(rows, False), observed(changed, False))
            with self.assertRaises(AssertionError):
                check_direct(menu, observed(changed), free)

    def test_incomplete_or_duplicate_output_fails(self):
        menu = {(Valence.MONAD, "safe"): "SAFE/M"}
        row = self.row("safe")
        for bad in ("", row + "\n" + row, row.rsplit("\t", 1)[0],
                    self.row("other"), self.row("safe", outcome="error")):
            with self.subTest(bad=bad), self.assertRaises(AssertionError):
                compare(menu, bad)

    def test_descriptions_require_distinct_witnesses(self):
        menu, free = arms()
        words = described_arms(menu)
        self.assertEqual(words["numpy_real/M"], "numpy.real")
        self.assertNotIn("LEFT/M", words)
        groups = {0: ["numpy_real/M", "numpy_conjugate/M"], 1: ["LEFT/M", "RIGHT/M"]}
        self.assertEqual(with_descriptions(groups, free, words), 2)
        for broken in ({}, {key: "same" for key in groups[0]}):
            with self.assertRaises(AssertionError):
                with_descriptions(groups, free, broken)
        groups[1].append("OTHER/M")
        with self.assertRaises(AssertionError):
            with_descriptions(groups, free, words)

    def test_contexts_require_exact_paid_ties(self):
        groups = {
            0: ["NUMPY_AVERAGE/M"],
            4: ["NUMPY_MEAN/M"],
            1: ["numpy_conjugate/M", "numpy_positive/M"],
            3: ["PLUS/M", "numpy_real/M"],
            2: ["LEFT/M", "RIGHT/M"],
        }
        self.assertEqual(with_contexts(groups, {"LEFT/M"}), 4)
        self.assertEqual(with_contexts(groups, {"LEFT/M"}, preserve_rejections=True), 6)
        with self.assertRaises(AssertionError):
            with_descriptions({0: ["PLUS/M", "numpy_real/M"]}, set(), {"numpy_real/M": "+"})
        with self.assertRaises(AssertionError):
            with_contexts(groups, {"numpy_positive/M"})
        groups[0].extend(groups.pop(4))
        with self.assertRaises(AssertionError):
            with_contexts(groups, set())


if __name__ == "__main__":
    unittest.main()
