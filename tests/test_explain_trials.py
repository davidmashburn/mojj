"""Check compiler recipe recognition on the displays in runnable trials."""

import functools
import json
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
TRIALS = ROOT / "tests" / "trials" / "primitive-basis"
CLI = ROOT / "bin" / "mojj"

with patch.object(sys, "path", [str(TRIALS), *sys.path]):
    import compiled

# Choose a display, never its expansion. The classifier supplies the full
# registry independently, so adding a recipe requires a runnable example.
EXAMPLES = (
    ("checked-addition", "0 addInts source", "plus"),
    ("checked-addition", "source addFloats 0.0 _0.0 0.0 _0.0", "plus"),
    ("scientific-recipes", "finite source", "numpy.isfinite"),
    ("scientific-recipes", "negativeInfinity source", "numpy.isneginf"),
    ("scientific-recipes", "positiveInfinity source", "numpy.isposinf"),
    ("float-fields", "unordered source", "numpy.isnan"),
    ("comparison-reflect", "source sameByOrder 1.0", "equal"),
    ("comparison-reflect", "source sameByBounds 1.0", "equal"),
    ("comparison-reflect", "(equal bind 0) source", "numpy.logical_not"),
    ("scientific-recipes", "(equal bind _) source", "numpy.isposinf"),
    ("scientific-recipes", "(equal bind __) source", "numpy.isneginf"),
    ("scientific-recipes", "(equal bind (negate _)) source", "numpy.isneginf"),
    ("scientific-recipes", "infinity source", "numpy.isinf"),
    ("scientific-recipes", "readSign source", "numpy.signbit"),
    ("scientific-recipes", "sigmoid source", "scipy.special.expit"),
    ("log-sigmoid", "logSigmoid source", "scipy.special.log_expit"),
    ("selection", "softplus source", "scipy.special.softplus"),
    ("shared-scalars", "(numpy.sqrt of numpy.var) source", "numpy.std"),
    ("shared-scalars", "(numpy.multiply reflex) source", "numpy.square"),
    ("shared-scalars", "(numpy.copysign bind 1.0) source", "numpy.absolute"),
    ("shared-scalars", "byLookup source", "numpy.absolute"),
    ("shared-scalars", "wrappedMagnitude source", "numpy.absolute"),
    ("truth-reductions", "allByInsert source", "numpy.all"),
    ("truth-reductions", "countByInsert source", "numpy.count_nonzero"),
    ("truth-reductions", "anyTrue source", "numpy.any"),
    ("truth-reductions", "allTrue source", "numpy.all"),
    ("truth-reductions", "countTrue source", "numpy.count_nonzero"),
    ("scan-reductions", "integerSum source", "numpy.sum"),
    ("scan-reductions", "integerProduct source", "numpy.prod"),
    ("scan-reductions", "integerCumsum source", "numpy.cumsum"),
    ("scan-reductions", "integerCumprod source", "numpy.cumprod"),
    ("scan-reductions", "floatRange source", "numpy.ptp"),
    ("scan-reductions", "checkedDiff source", "numpy.diff"),
    ("scan-reductions", "booleanDiff source", "numpy.diff"),
    ("scan-reductions", "numericDiff source", "numpy.diff"),
    ("sampled", "totalArea source", "numpy.trapezoid"),
    ("sampled", "rowArea source", "numpy.trapezoid"),
    ("centered", "rawMean source", "numpy.mean"),
    ("centered", "spread source", "numpy.var"),
    ("sampled", "cumulativeArea source", "scipy.integrate.cumulative_trapezoid"),
    ("insertion", "orderedInts integerInsertion source", "numpy.searchsorted"),
    ("pair-min", "source minimumByPairs 0.0", "numpy.minimum"),
    ("maximum-minimum", "source maximumFromMinimum 0.0 _0.0 2.0 4.0", "numpy.maximum"),
    ("maximum-minimum", "maximumReduction source", "numpy.max"),
    ("maximum-minimum", "skippingMaximum source", "numpy.nanmax"),
    ("signed-minimum", "leastSigned source", "numpy.min"),
    ("skip-minimum", "skipMinimum source", "numpy.nanmin"),
    ("assemble-items", "ravel laminate source", "ravel"),
    ("assemble-items", "firstItem source", "head"),
    ("assemble-items", "lastItem source", "tail"),
    ("assemble-items", "1 2 3 joinRows source", "stitch"),
    ("assemble-items", "9 stack source", "laminate"),
    ("angles", "radians source", "numpy.deg2rad"),
    ("angles", "degrees source", "numpy.rad2deg"),
    ("reverse-leading", "backwardItems source", "reverse"),
    ("iota-digits", "enumerateGrid source", "iota"),
    ("transpose-fold", "swapAxes source", "transpose"),
    ("flip-rank3", "flipAll source", "numpy.flip"),
    ("flat-take", "source flatTake indices", "numpy.take"),
    ("copy-gather", "counts copyItems source", "copy"),
)


def explain(mode, source):
    return subprocess.run(
        [CLI, "explain", mode, "--stdin"], input=source,
        text=True, capture_output=True, check=True, timeout=60,
    ).stdout


class TrialRecipes(unittest.TestCase):
    def helper_lines(self, filename, alias, word, *, field="phrase", valence=None):
        trial = TRIALS / filename
        lines = []
        for statement in compiled.expanded(trial, lambda _: True):
            lines.append("  " + statement.line)
            if statement.name == alias:
                break
        self.assertEqual(statement.name, alias)
        lines[-1] = lines[-1].replace(alias, word)
        ledger = TRIALS / "phrase-ledger" / "outputs" / "reference-bodies.json"
        rows = json.loads(ledger.read_text())["definitions"]
        matches = [row[field] for row in rows if row["word"] == word
                   and (valence is None or row["valence"] == valence)]
        self.assertEqual(matches, [statement.source])
        return "\n".join(lines) + "\n"

    def test_signed_digits_build_the_iota_grid(self):
        body = self.helper_lines("iota-digits.mojj", "enumerateGrid", "iota")
        for phrase in ("iota", "i. data", "reverse", "transpose"):
            output = explain("--body", phrase)
            self.assertIn(body, output)
            self.assertIn("empty grids and large folds use native iota", output)

    def test_axis_fold_builds_the_monadic_transpose(self):
        body = self.helper_lines("transpose-fold.mojj", "swapAxes", "transpose")
        for phrase in ("transpose", "|: data", "numpy.transpose"):
            output = explain("--body", phrase)
            self.assertIn(body, output)
            self.assertIn("empty arrays or oversized grids", output)
        self.assertIn("No reference body", explain("--body", "axes transpose data"))

    def test_integer_addition_expands_to_the_dyadic_body(self):
        body = self.helper_lines("checked-addition.mojj", "addInts", "plus",
                                 field="integral_phrase", valence="D")
        self.assertIn(body.rstrip() + " for Int64 and Bool pairs\n", explain("--body", "x + y"))

    def test_panel_helpers_expand_to_the_last_axis_body(self):
        area = self.helper_lines("sampled.mojj", "rowArea", "numpy.trapezoid")
        for phrase in ("numpy.trapezoid", "scipy.integrate.trapezoid"):
            self.assertIn(area, explain("--body", phrase))
            self.assertNotIn(area, explain("--body", phrase + " axis 0"))

    def test_minimum_helpers_expand_to_the_reference_body(self):
        minimum = self.helper_lines("signed-minimum.mojj", "leastSigned", "numpy.min")
        for phrase in ("numpy.min", "numpy.max", "numpy.ptp", "x numpy.minimum y"):
            self.assertIn(minimum, explain("--body", phrase))
        body = self.helper_lines("pair-min.mojj", "minimumByPairs", "numpy.minimum")
        for phrase in ("x numpy.minimum y", "x numpy.maximum y"):
            self.assertIn(body, explain("--body", phrase))

    def test_drop_helpers_expand_to_the_reference_body(self):
        body = self.helper_lines("drop-take.mojj", "dropByTake", "drop")
        for phrase in ("x drop y", "x }. y", "behead", "curtail"):
            explanation = explain("--body", phrase)
            self.assertIn("  Convert the counts to an integer list first.\n" + body, explanation)

    def test_written_calls_cover_registry(self):
        binary = compiled.trial_classifier()
        registry = subprocess.check_output([binary], text=True, timeout=60).splitlines()
        expected = [tuple(line.split("\t")) for line in registry]
        observed = []
        is_verb = functools.cache(functools.partial(compiled.classify, binary))

        @functools.cache
        def displays(trial):
            path = TRIALS / (trial + ".mojj")
            return [s for s in compiled.expanded(path, is_verb) if s.kind == compiled.Kind.DISPLAY]

        for trial, line, target in EXAMPLES:
            with self.subTest(trial=trial, line=line):
                call = next((s for s in displays(trial) if s.line == line), None)
                self.assertIsNotNone(call, "missing trial display")
                # --recipe pins the outer call. --recipes excludes native
                # names, so replacing the definition with its target fails.
                outer = explain("--recipe", call.source)
                self.assertEqual(outer.splitlines()[0], target + " can evaluate", call.source)
                self.assertEqual(explain("--recipes", call.source), outer, call.source)
                observed.append((target, outer.splitlines()[1].strip()))
        # A single target can implement several distinct phrases.
        self.assertCountEqual(observed, expected)
