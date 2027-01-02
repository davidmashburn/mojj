"""Check source ranges and fold inspection through the CLI used by the editor."""
from html import unescape
import json
from pathlib import Path
import re
import runpy
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

CLI = Path(__file__).resolve().parents[1] / "bin" / "mojj"

AND_LINE = "  and is ((less bind 1) of left) less right\n"
OR_LINES = AND_LINE + (
    "  nand is (less bind 1) of and\n"
    "  or is nand bind (less bind 1)\n"
)
GATE_LINES = OR_LINES + "  nor is (less bind 1) of or\n"
EQUAL_LINES = GATE_LINES + (
    "  greater is less reflex\n"
    "  equal is (less nor greater) and (and bind ((less bind _) or (0 bind less)))\n"
)
GATE_NOTE = "  Boolean words check each pair of atoms first. On bits, less bind 1 means not.\n"
NEGATE_LINES = (
    "  negate is right numpy.copysign ((0 bind minus) of (1.0 bind numpy.copysign)) for Float64\n"
    "  negate is 0 bind minus for other accepted inputs\n"
)
PLUS_LINES = NEGATE_LINES + (
    "  Pair atoms by leading agreement. A Float64 operand promotes the other atom before addition.\n"
    "  plus is left minus (negate of right) for finite Float64 pairs\n"
    "  Nonfinite pairs use native addition.\n"
    "  reflect is _1 bind minus\n"
    "  plus is reflect of ((reflect of left) minus right) for Int64 and Bool pairs\n"
)
SIGN_LINES = (
    "  sign is (plus bind 0.0) of ((unequal bind 0) minus (double of (less bind 0))) for Float64\n"
    "  sign is (unequal bind 0) minus (double of (less bind 0)) for other accepted inputs\n"
    "  A signaling NaN selects native sign to preserve exception flags.\n"
)
BROADCAST_LINE = "  Pair atoms by trailing-axis broadcasting. A mask paired with an integer supplies zero or one.\n"
WRAP_LINE = "  On Int64 overflow, retry the whole operation with wraparound.\n"
MULTIPLY_LINES = BROADCAST_LINE + (
    "  numpy.multiply is times for numeric pairs\n"
    "  numpy.multiply is and for two masks\n"
) + WRAP_LINE
ABSOLUTE_LINES = PLUS_LINES + "  double is plus reflex\n" + EQUAL_LINES + "  unequal is (less bind 1) of equal\n" + MULTIPLY_LINES + SIGN_LINES + (
    "  numpy.absolute is numpy.copysign bind 1.0 for Float64\n"
    "  numpy.absolute is right numpy.multiply sign for Int64\n"
    "  numpy.absolute is right for Bool\n"
)
MIN_LINES = (
    "  least is min insert\n"
    "  signs is 1.0 bind numpy.copysign\n"
    "  numpy.min is (least numpy.copysign (least of signs)) of ravel\n"
    "  The second minimum makes negative zero win ties. Empty inputs and NaNs use native numpy.min.\n"
)
MINIMUM_LINES = MIN_LINES + (
    "  broadcastLeft is numpy.copysign numpy.copysign left\n"
    "  pairMin is (numpy.min of append) rank 0\n"
    "  numpy.minimum is broadcastLeft pairMin (broadcastLeft reflex)\n"
    "  A signaling NaN on the right selects native minimum to preserve exception flags.\n"
)
NUMPY_NEGATIVE_LINES = NEGATE_LINES + AND_LINE + MULTIPLY_LINES + (
    "  numpy.negative is negate for Float64\n"
    "  numpy.negative is numpy.multiply bind _1 for other accepted inputs\n"
)


with patch.object(sys, "path", [str(CLI.parent), *sys.path]):
    explain_parser = runpy.run_path(str(CLI))["explain_parser"]


def setUpModule():
    # Build once on a cold checkout. Each CLI invocation still has 60 seconds.
    explain_parser()


class ExplainTest(unittest.TestCase):
    def body(self, phrase, *, stdin=False):
        result = subprocess.run(
            [CLI, "explain", "--body", *(["--stdin"] if stdin else ["--", phrase])],
            input=phrase if stdin else None, text=True, capture_output=True,
            check=True, timeout=60,
        )
        return result.stdout

    def test_body_shows_helpers_before_the_name(self):
        expected = (
            "Reference definitions for one argument\n"
            "  head is (0 bind gather) of (1 bind take)\n"
            "  tally is head of (append bind 1) of shape\n"
            "  No input was evaluated.\n"
        )
        for phrase in ["tally", "#", "# missing", "tally (head values)"]:
            self.assertEqual(self.body(phrase), expected, phrase)
        self.assertEqual(self.body("tally\n", stdin=True), expected)
        for glyph, name in [("{.", "head"), ("{:", "tail"), ("}.", "behead"),
                            ("}:", "curtail"), (",:", "laminate"), (",.", "stitch"), ("|.", "reverse")]:
            self.assertEqual(self.body(glyph), self.body(name))
            self.assertIn(f"  {name} is ", self.body(glyph))

    def test_body_selects_the_join_by_argument_count(self):
        for name, glyph, phrase in (
            ("stitch", ",.", "append rank _1"),
            ("laminate", ",:", "append bind ((((reshape bind 1) of (0 bind less) of tally of shape) append shape) reshape ravel)"),
        ):
            one = self.body(name)
            self.assertIn("Reference definitions for one argument", one)
            self.assertEqual(self.body(f"{glyph} y"), one)
            two = self.body(f"x {name} y")
            self.assertIn("Reference definitions for two arguments", two)
            self.assertIn(f"  {name} is {phrase}\n", two)
            self.assertEqual(self.body(f"x {glyph} y"), two)
        stack = self.body("x laminate y")
        self.assertLess(stack.index("head is "), stack.index("tally is "))
        self.assertLess(stack.index("tally is "), stack.index("laminate is "))

    def test_body_reuses_reverse_at_the_selected_rank(self):
        self.assertIn("  numpy.transpose is transpose\n", self.body("numpy.transpose"))
        self.assertIn("No reference body", self.body("numpy.flip axis 0 data"))
        self.assertIn("No reference body", self.body("numpy.flip axis _1"))
        for name, phrase in (("numpy.flip", "shape reshape (reverse of ravel)"),
                             ("numpy.flipud", "reverse"), ("numpy.fliplr", "reverse rank _1")):
            body = self.body(name)
            self.assertIn(f"  {name} is {phrase}\n", body)
            self.assertLess(body.index("  reverse is "), body.index(f"  {name} is "))

    def test_body_shares_a_projection_only_for_one_argument(self):
        for name in ("plus", "numpy.real", "numpy.positive", "numpy.conjugate"):
            expected = (
                "Reference definitions for one argument\n"
                f"  {name} is right\n"
                "  No input was evaluated.\n"
            )
            self.assertEqual(self.body(name), expected)
            self.assertEqual(self.body(f"{name} samples"), expected)
        self.assertEqual(self.body("+"), self.body("plus"))
        for source in ("x + y", "x plus y"):
            self.assertEqual(self.body(source), "Reference definitions for two arguments\n"
                             + PLUS_LINES + "  No input was evaluated.\n")
        self.assertIn("No reference body", self.body("right"))

    def test_body_separates_sign_from_multiplication_by_one(self):
        body = self.body("sign")
        self.assertEqual(self.body("*"), body)
        self.assertEqual(self.body("* y"), body)
        self.assertIn(SIGN_LINES, body)
        self.assertNotIn("head", body)
        numpy = self.body("numpy.sign")
        self.assertIn(SIGN_LINES, numpy)
        self.assertIn("  numpy.sign is ((numpy.isnan or numpy.logical_not) gather (sign append right)) rank 0 for Float64\n"
                      "  numpy.sign is sign for other accepted inputs\n"
                      "  A signaling NaN selects native numpy.sign to preserve exception flags.\n", numpy)
        for helper in ("unequal", "double"):
            self.assertLess(body.index(f"  {helper} is "), body.index("  sign is "))
        self.assertIn("  times is 1 bind times\n", self.body("times y"))
        for source in ("x * y", "x times y"):
            self.assertIn("No reference body", self.body(source))

    def test_body_distinguishes_arithmetic_and_logical_valences(self):
        for name, glyph, dyad, phrase in (
            ("square", "*:", "nand", "times reflex"),
            ("double", "+:", "nor", "plus reflex"),
            ("increment", ">:", "greater_equal", "plus bind 1"),
            ("decrement", "<:", "less_equal", "minus bind 1"),
            ("halve", "-:", "match", "divide bind (1 plus 1)"),
        ):
            self.assertIn(f"  {name} is {phrase}\n", self.body(name))
            self.assertEqual(self.body(glyph), self.body(name))
            if dyad == "match":
                self.assertIn("No reference body", self.body(dyad))
            else:
                self.assertIn(f"  {dyad} is ", self.body(dyad))
            self.assertEqual(self.body(f"a {glyph} b"), self.body(dyad))
        expit = self.body("scipy.special.expit")
        self.assertIn("  increment is plus bind 1\n", expit)
        self.assertIn("  numpy.reciprocal is divide\n", expit)
        self.assertIn("  numpy.square is numpy.multiply reflex\n", self.body("numpy.square"))
        for word in ("cbrt", "log1p", "i0"):
            self.assertIn(f"  scipy.special.{word} is numpy.{word}\n",
                          self.body(f"scipy.special.{word}"))
        self.assertEqual(self.body("numpy.isfinite"), (
            "Reference definitions for one argument\n"
            + NEGATE_LINES + EQUAL_LINES +
            "  unequal is (less bind 1) of equal\n"
            "  numpy.isnan is unequal reflex\n"
            "  numpy.isposinf is equal bind _\n"
            "  numpy.isneginf is equal bind (negate _)\n"
            "  numpy.isinf is numpy.isposinf or numpy.isneginf\n"
            "  numpy.isfinite is numpy.isinf nor numpy.isnan\n"
            + GATE_NOTE + "  No input was evaluated.\n"
        ))

    def test_typed_bodies_show_both_phrases_without_evaluating_inputs(self):
        signbit = ("  numpy.signbit is (less bind 0.0) of (1.0 bind numpy.copysign) for Float64\n"
                   "  numpy.signbit is less bind 0 for other accepted inputs\n")
        for word, lines in (
            ("numpy.negative", NUMPY_NEGATIVE_LINES),
            ("numpy.signbit", signbit),
            ("numpy.absolute", ABSOLUTE_LINES),
            ("numpy.ceil", NEGATE_LINES +
             "  numpy.ceil is negate of numpy.floor of negate for Float64\n"
             "  numpy.ceil is right for other accepted inputs\n"),
            ("numpy.trunc", ABSOLUTE_LINES +
             "  numpy.trunc is (numpy.floor of numpy.absolute) numpy.copysign right for Float64\n"
             "  numpy.trunc is right for other accepted inputs\n"),
            ("negate", NEGATE_LINES),
            ("minus", NEGATE_LINES),
            ("-", NEGATE_LINES),
        ):
            note = GATE_NOTE if word in ("numpy.absolute", "numpy.trunc", "numpy.negative") else ""
            expected = (f"Reference definitions for one argument\n{lines}{note}"
                        "  No input was evaluated.\n")
            self.assertEqual(self.body(word), expected)
            self.assertEqual(self.body(f"{word} missing"), expected)
            if word != "negate":
                self.assertIn("No reference body", self.body(f"x {word} y"))

    def test_divide_supplies_one_only_for_the_monad(self):
        lines = "  divide is 1 bind divide\n"
        for word in ("divide", "%"):
            expected = (f"Reference definitions for one argument\n{lines}"
                        "  No input was evaluated.\n")
            self.assertEqual(self.body(word), expected)
            self.assertEqual(self.body(f"{word} missing"), expected)
            self.assertIn("No reference body", self.body(f"x {word} y"))
        self.assertIn(lines + "  numpy.reciprocal is divide\n", self.body("numpy.reciprocal"))

    def test_body_shows_the_dyad_for_calls_and_binary_names(self):
        for name, alias, lines in (
            ("greater", ">", "  greater is less reflex\n"),
            ("numpy.take", "numpy.take", "  numpy.take is right gather (ravel of left)\n"),
            ("numpy.minimum", "numpy.minimum", MINIMUM_LINES),
            ("numpy.add", "numpy.add", PLUS_LINES + OR_LINES + BROADCAST_LINE +
             "  numpy.add is plus for numeric pairs\n  numpy.add is or for two masks\n" + WRAP_LINE + GATE_NOTE),
            ("numpy.subtract", "numpy.subtract", BROADCAST_LINE +
             "  numpy.subtract is minus for numeric pairs\n  Two masks cannot be subtracted.\n" + WRAP_LINE),
            ("numpy.divide", "numpy.divide",
             "  Pair Float64 atoms by trailing-axis broadcasting.\n  numpy.divide is divide\n"),
            ("numpy.multiply", "numpy.multiply", AND_LINE + MULTIPLY_LINES + GATE_NOTE),
            ("numpy.maximum", "numpy.maximum", NUMPY_NEGATIVE_LINES + MINIMUM_LINES +
             "  numpy.maximum is numpy.negative of ((numpy.negative of left) numpy.minimum (numpy.negative of right))\n"
             + GATE_NOTE),
        ):
            expected = (f"Reference definitions for two arguments\n{lines}"
                        "  No input was evaluated.\n")
            self.assertEqual(self.body(name), expected)
            self.assertEqual(self.body(f"missing {alias} values"), expected)
        self.assertIn("No reference body", self.body("greater values"))
        for name, alias, lines in (
            ("equal", "=", EQUAL_LINES),
            ("unequal", "~:", EQUAL_LINES + "  unequal is (less bind 1) of equal\n"),
        ):
            expected = (f"Reference definitions for two arguments\n{lines}"
                        f"{GATE_NOTE}  No input was evaluated.\n")
            self.assertEqual(self.body(name), expected)
            self.assertEqual(self.body(f"missing {alias} values"), expected)
            self.assertIn("No reference body", self.body(f"{name} values"))

    def test_inclusive_comparisons_share_the_same_fork(self):
        inclusive = self.body("less_equal")
        self.assertEqual(self.body("x <: y"), inclusive)
        self.assertIn("  less_equal is less or equal\n", inclusive)
        self.assertIn("  or is nand bind (less bind 1)\n", inclusive)
        reflected = inclusive.replace("  Boolean words", "  greater_equal is less_equal reflex\n  Boolean words")
        self.assertEqual(self.body("greater_equal"), reflected)
        self.assertEqual(self.body("x >: y"), reflected)

    def test_gate_definitions_share_comparison_and_one(self):
        lines = ["Reference definitions for two arguments"]
        for name, glyph, phrase in [
            ("and", "*.", "((less bind 1) of left) less right"),
            ("nand", "*:", "(less bind 1) of and"),
            ("or", "+.", "nand bind (less bind 1)"),
            ("nor", "+:", "(less bind 1) of or"),
        ]:
            lines.append(f"  {name} is {phrase}")
            expected = "\n".join([*lines,
                                  "  Boolean words check each pair of atoms first. On bits, less bind 1 means not.",
                                  "  No input was evaluated.", ""])
            self.assertEqual(self.body(name), expected)
            self.assertEqual(self.body(f"x {glyph} y"), expected)

    def test_body_displays_axis_without_rewriting_the_definition(self):
        for axis in ("_1", "0"):
            self.assertEqual(self.body(f"numpy.ptp axis {axis} values"), (
                "Reference definitions for one argument\n"
                f"{NUMPY_NEGATIVE_LINES}"
                "  numpy.max is numpy.negative of numpy.min of numpy.negative\n"
                "  numpy.ptp is numpy.max minus numpy.min\n"
                f"{GATE_NOTE}  Each reduction uses axis {axis}.\n"
                "  No input was evaluated.\n"
            ))
        self.assertNotIn("axis", self.body("numpy.std"))

    def test_mean_and_population_variance_use_the_whole_input(self):
        mean = self.body("numpy.mean")
        self.assertIn("  tally is head of (append bind 1) of shape\n", mean)
        self.assertIn("  numpy.mean is numpy.sum divide (tally of ravel)\n", mean)
        variance = self.body("numpy.var")
        self.assertIn("  square is times reflex\n", variance)
        self.assertIn("  numpy.var is numpy.mean of square of (right minus numpy.mean)\n", variance)
        std = self.body("numpy.std")
        self.assertIn("  Empty arrays use native numpy.mean.\n", std)
        self.assertIn("  Empty arrays and nonfinite inputs use native numpy.var.\n", std)
        for word in ("numpy.mean", "numpy.var"):
            self.assertEqual(std.count(f"  {word} is "), 1)
            for axis in ("0", "_1"):
                self.assertIn("No reference body", self.body(f"{word} axis {axis}"))
                self.assertNotIn(f"  {word} is ", self.body(f"numpy.std axis {axis}"))

    def test_whole_input_truth_body_stops_at_a_selected_axis(self):
        header = "Reference definitions for one argument\n" + EQUAL_LINES
        unequal = "  unequal is (less bind 1) of equal\n"
        negate = "  numpy.logical_not is equal bind 0\n"
        all_body = "  numpy.all is (and insert) of (unequal bind 0) of ravel\n"
        any_body = "  numpy.any is numpy.logical_not of numpy.all of numpy.logical_not\n"
        end = "  No input was evaluated.\n"
        count_body = "  numpy.count_nonzero is (plus bind 0) of sum of (unequal bind 0) of ravel\n"
        self.assertEqual(self.body("numpy.count_nonzero"), "Reference definitions for one argument\n"
                         + PLUS_LINES + EQUAL_LINES + unequal + count_body + GATE_NOTE + end)
        self.assertEqual(self.body("numpy.all"), header + unequal + all_body + GATE_NOTE + end)
        self.assertEqual(self.body("numpy.any"),
                         header + unequal + negate + all_body + any_body + GATE_NOTE + end)
        for axis in ("0", "_1"):
            self.assertEqual(self.body(f"numpy.any axis {axis}"),
                             header + negate + any_body + GATE_NOTE +
                             f"  Each reduction uses axis {axis}.\n" + end)
            self.assertEqual(self.body(f"numpy.count_nonzero axis {axis} samples"),
                             "No reference body for this verb or outer call.\n")
            self.assertEqual(self.body(f"numpy.all axis {axis} samples"),
                             "No reference body for this verb or outer call.\n")

    def test_softplus_reuses_the_log_sigmoid_correction(self):
        body = self.body("scipy.special.softplus")
        definition = ("  scipy.special.log_expit is (numpy.minimum bind (negate 0.0)) minus "
                      "(numpy.log1p of numpy.exp of numpy.negative of numpy.absolute)\n")
        self.assertIn(definition, self.body("scipy.special.log_expit"))
        self.assertEqual(body.count(definition), 1)
        self.assertIn("A NaN selects native log_expit", body)
        self.assertLess(body.index("  numpy.minimum is "), body.index(definition))
        self.assertLess(body.index(definition), body.index("  scipy.special.softplus is "))

    def test_difference_uses_last_axis_only_by_default(self):
        body = self.body("numpy.diff")
        for line in ("behead is 1 bind drop", "curtail is _1 bind drop",
                     "numpy.diff is (behead minus curtail) rank 1 for Float64 and Int64",
                     "numpy.diff is (behead unequal curtail) rank 1 for Bool",
                     "Empty arrays and Int64 overflow use native numpy.diff. Int64 differences wrap."):
            self.assertIn(f"  {line}\n", body)
        for axis in ("0", "_1"):
            self.assertEqual(self.body(f"numpy.diff axis {axis} samples"),
                             "No reference body for this verb or outer call.\n")

    def test_min_reduces_signs_only_for_whole_arrays(self):
        self.assertEqual(self.body("numpy.min"), "Reference definitions for one argument\n"
                         + MIN_LINES + "  No input was evaluated.\n")
        for word in ("numpy.min", "numpy.max", "numpy.nanmin", "numpy.nanmax", "numpy.ptp"):
            self.assertEqual(self.body(word).count(MIN_LINES), 1)
            for axis in ("0", "_1"):
                self.assertNotIn("numpy.min is ", self.body(f"{word} axis {axis}"))

    def test_nanmin_replaces_nans_only_for_whole_arrays(self):
        definition = "  numpy.nanmin is ((numpy.all of numpy.isnan) gather ((numpy.min of ((numpy.isnan gather (append bind _)) rank 0)) append numpy.min)) of ravel\n"
        for word in ("numpy.nanmin", "numpy.nanmax"):
            body = self.body(word)
            self.assertIn("  numpy.all is (and insert) of (unequal bind 0) of ravel\n", body)
            self.assertIn(definition, body)
            self.assertEqual(body.count("  numpy.isnan is unequal reflex\n"), 1)
            for axis in ("0", "_1"):
                self.assertNotIn(definition, self.body(f"{word} axis {axis}"))

    def test_body_shares_trapezoid_and_forwards_the_selected_axis(self):
        for axis in (None, "0", "_1", "_2"):
            suffix = f" axis {axis}" if axis is not None else ""
            if axis is None:
                body = self.body("numpy.trapezoid")
                self.assertIn("  numpy.trapezoid is totalArea rank 1\n", body)
                note = "  Empty arrays and nonfinite samples use native numpy.trapezoid.\n"
                self.assertIn(note, body)
                expected = body.replace(note, note + "  scipy.integrate.trapezoid is numpy.trapezoid\n")
            else:
                expected = (
                    "Reference definitions for one argument\n"
                    "  scipy.integrate.trapezoid is numpy.trapezoid\n"
                    f"  Each reduction uses axis {axis}.\n"
                    "  No input was evaluated.\n"
                )
            for source in (f"scipy.integrate.trapezoid{suffix}",
                           f"scipy.integrate.trapezoid{suffix} samples"):
                self.assertEqual(self.body(source), expected, source)
            self.assertEqual(self.body(f"x scipy.integrate.trapezoid{suffix} y"),
                             "No reference body for this verb or outer call.\n")

    def test_body_does_not_invert_a_recipe_or_change_valence(self):
        for phrase in ("take", "copy", "filter", "x # y", "x {. y", "x |. y",
                       "ravel", "numpy.all axis 0", "numpy.count_nonzero axis 0", "numpy.trapezoid axis 0",
                       "numpy.sqrt of numpy.var", "mean", "tally of head", "42"):
            self.assertEqual(self.body(phrase), "No reference body for this verb or outer call.\n", phrase)

    def test_body_preserves_parser_diagnostics_and_output_exclusivity(self):
        for args in [["(head"]] + [[opt, "head"] for opt in
                                    ("--html", "--recipe", "--recipes", "--folds", "--definition")]:
            result = subprocess.run([CLI, "explain", "--body", *args],
                                    text=True, capture_output=True, timeout=60)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(result.stdout, "")
            self.assertIn("Mojj syntax" if len(args) == 1 else "not allowed", result.stderr)

    def test_builtin_definition(self):
        for args, source in [(["sum"], None), (["--stdin"], " sum\n")]:
            result = subprocess.run(
                [CLI, "explain", "--definition", *args], input=source,
                text=True, capture_output=True, check=True, timeout=60,
            )
            self.assertEqual(result.stdout, "sum is plus insert\n")

    def test_definition_requires_one_known_name_and_its_own_output_mode(self):
        for args, message in [
            (["sum of square"], "expected a verb name"),
            (["square"], "no authored verb definition"),
            (["--folds", "sum"], "not allowed"),
            (["--recipe", "sum"], "not allowed"),
            (["--html", "sum"], "not allowed"),
        ]:
            result = subprocess.run(
                [CLI, "explain", "--definition", *args],
                text=True, capture_output=True, timeout=60,
            )
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(result.stdout, "")
            self.assertIn(message, result.stderr)

    def test_recipe_lookup_in_both_directions(self):
        for name, phrase, domain in [
            ("numpy.signbit", "(less bind 0.0) of (1.0 bind numpy.copysign)",
             "One Float64 argument. The phrase keeps its own errors on other inputs."),
            ("numpy.isnan", "unequal reflex", "One Bool, Int64 or Float64 argument."),
            ("numpy.logical_not", "equal bind 0", "One Bool, Int64 or Float64 argument."),
            ("numpy.isinf", "numpy.isposinf or numpy.isneginf", "One Bool, Int64 or Float64 argument."),
            ("numpy.isfinite", "numpy.isinf nor numpy.isnan", "One Bool, Int64 or Float64 argument."),
            ("numpy.sum", "(numpy.add insert) of (append bind 0) of ((plus bind 0) of ravel)",
             "Flatten one Bool or Int64 argument. Widen Bool and wrap arithmetic in Int64."),
            ("numpy.prod", "(numpy.multiply insert) of (append bind 1) of ((plus bind 0) of ravel)",
             "Flatten one Bool or Int64 argument. Widen Bool and wrap arithmetic in Int64."),
            ("numpy.cumsum", "(((numpy.add insert) of (append bind 0) of ((plus bind 0) of ravel)) prefix) of ravel",
             "Flatten one Bool or Int64 argument. Widen Bool and wrap arithmetic in Int64."),
            ("numpy.cumprod", "(((numpy.multiply insert) of (append bind 1) of ((plus bind 0) of ravel)) prefix) of ravel",
             "Flatten one Bool or Int64 argument. Widen Bool and wrap arithmetic in Int64."),
            ("numpy.deg2rad", "times bind 0.017453292519943295",
             "One Float64 argument. The phrase keeps its own errors on other inputs."),
            ("numpy.rad2deg", "times bind 57.29577951308232",
             "One Float64 argument. The phrase keeps its own errors on other inputs."),
            ("scipy.special.log_expit", "(numpy.minimum bind (negate 0.0)) minus (numpy.log1p of numpy.exp of numpy.negative of numpy.absolute)",
             "One Float64 argument without NaNs. A NaN keeps the written subtraction."),
            ("scipy.special.softplus", "numpy.negative of scipy.special.log_expit of numpy.negative",
             "One Float64 argument. The phrase keeps its own errors on other inputs."),
            ("numpy.square", "numpy.multiply reflex",
             "Square Float64 or wrap Int64. Boolean inputs keep the written self-AND."),
            ("head", "(0 bind gather) of (1 bind take)",
             "Select the first item. Fill one item if the leading axis is empty."),
            ("tail", "(0 bind gather) of (_1 bind take)",
             "Select the last item. Fill one item if the leading axis is empty."),
            ("ravel", "ravel of laminate",
             "Flatten a nonscalar array directly. A leading axis of length one keeps every atom in order."),
            ("reverse", "shape reshape ((ravel of iota of ((negate of tally) append (behead of shape))) gather ravel)",
             "Reverse leading items using one signed iota index per atom."),
            ("iota", "(numpy.absolute of ravel) reshape (((ravel of ((((numpy.absolute of behead of "
             "((right append (increment of tail of right)) insert) of (((reshape bind 0) of numpy.absolute)"
             " append (min bind _1))) of left) times (tally of right)) (plus table) right)) insert)"
             " of (append bind 0) of ravel)",
             "Count directly for an Int64 atom or list with nonzero widths and a representable intermediate grid."),
            ("transpose", "((((iota of left) (plus table) times) insert) of ((append bind 0) of reverse of shape)) gather ravel",
             "Reverse the axis order directly for nonempty arrays of rank two or higher with a representable address grid."),
            ("numpy.flip", "shape reshape (reverse of ravel)",
             "Reverse all axes by reversing the flattened atoms and restoring the shape."),
            ("scipy.integrate.cumulative_trapezoid", "numpy.cumsum of halve of (behead plus curtail)",
             "One nonempty finite Float64 vector. Accumulate panel areas from left to right."),
            ("numpy.min", "((min insert) numpy.copysign ((min insert) of (1.0 bind numpy.copysign))) of ravel",
             "One nonempty Float64 array without NaNs. Other inputs keep the two written folds."),
            ("numpy.max", "numpy.negative of numpy.min of numpy.negative",
             "One Float64 argument. The phrase keeps its own errors on other inputs."),
            ("numpy.nanmax", "numpy.negative of numpy.nanmin of numpy.negative",
             "One Float64 argument. The phrase keeps its own errors on other inputs."),
            ("numpy.max axis 0", "numpy.negative of numpy.min axis 0 of numpy.negative",
             "One Float64 argument. The phrase keeps its own errors on other inputs."),
            ("numpy.nanmax axis _1", "numpy.negative of numpy.nanmin axis _1 of numpy.negative",
             "One Float64 argument. The phrase keeps its own errors on other inputs."),
            ("numpy.ptp", "numpy.max minus numpy.min",
             "One Float64 argument. The phrase keeps its own errors on other inputs."),
            ("numpy.ptp axis _1", "numpy.max axis _1 minus numpy.min axis _1",
             "One Float64 argument. The phrase keeps its own errors on other inputs."),
            ("numpy.mean", "numpy.sum divide (tally of ravel)",
             "Divide the pairwise sum by the full atom count on nonempty Float64 inputs."),
            ("numpy.var", "numpy.mean of square of (right minus numpy.mean)",
             "Average squared deviations from the whole mean on nonempty finite Float64 inputs."),
            ("numpy.std", "numpy.sqrt of numpy.var",
             "One Float64 argument. The phrase keeps its own errors on other inputs."),
            ("numpy.std axis _1", "numpy.sqrt of numpy.var axis _1",
             "One Float64 argument. The phrase keeps its own errors on other inputs."),
            ("numpy.any axis _1", "numpy.logical_not of numpy.all axis _1 of numpy.logical_not",
             "One Bool, Int64 or Float64 argument."),
            ("numpy.all axis 0", "numpy.logical_not of numpy.any axis 0 of numpy.logical_not",
             "One Bool, Int64 or Float64 argument."),
            ("numpy.count_nonzero axis 1", "numpy.sum axis 1 of numpy.logical_not of numpy.logical_not",
             "One Bool, Int64 or Float64 argument."),
            ("scipy.special.expit", "numpy.reciprocal of increment of numpy.exp of numpy.negative",
             "One Float64 argument. The phrase keeps its own errors on other inputs."),
        ]:
            expected = f"{name} can evaluate\n  {phrase}\n  {domain}\n  No input was evaluated.\n"
            for args, source in [([name], None), (["--stdin"], phrase), ([f"({phrase}) samples"], None)]:
                result = subprocess.run(
                    [CLI, "explain", "--recipe", *args], input=source,
                    text=True, capture_output=True, check=True, timeout=60,
                )
                self.assertEqual(result.stdout, expected)

    def test_trapezoid_distinguishes_vectors_and_rows(self):
        expected = ""
        for phrase, domain in [
            ("numpy.sum of halve of (behead plus curtail)",
             "One finite Float64 vector. Add panel areas with a pairwise sum."),
            ("(numpy.sum of (halve of (behead plus curtail))) rank 1",
             "Sum panels within each last-axis row of a nonempty finite Float64 array."),
        ]:
            message = f"numpy.trapezoid can evaluate\n  {phrase}\n  {domain}\n  No input was evaluated.\n"
            expected += message
            self.assertEqual(self.recipes(phrase), message)
            self.assertEqual(self.recipes(f"({phrase}) samples"), message)
        result = subprocess.run([CLI, "explain", "--recipe", "numpy.trapezoid"],
                                text=True, capture_output=True, check=True, timeout=60)
        self.assertEqual(result.stdout, expected)

    def test_signed_minimum_requires_the_whole_array(self):
        for axis in ("0", "_1"):
            self.assertNotIn("numpy.min can evaluate", self.recipes(f"numpy.min axis {axis}"))

    def test_flattened_truth_recipes_require_the_whole_array(self):
        for name, phrase in (
            ("numpy.all", "(and insert) of (unequal bind 0) of ravel"),
            ("numpy.count_nonzero", "(plus bind 0) of sum of (unequal bind 0) of ravel"),
        ):
            message = (f"{name} can evaluate\n  {phrase}\n"
                       "  One Bool, Int64 or Float64 argument.\n  No input was evaluated.\n")
            self.assertEqual(self.recipes(phrase), message)
            for source, applies in ((name, True), (f"{name} axis _1", False)):
                result = subprocess.run([CLI, "explain", "--recipe", source],
                                        text=True, capture_output=True, check=True, timeout=60)
                self.assertEqual(message in result.stdout, applies, source)
            for changed in (phrase.replace("unequal", "equal"), phrase.replace("bind 0", "bind 1"),
                            phrase.replace(" of ravel", "")):
                self.assertNotIn(f"{name} can evaluate", self.recipes(changed))

    def test_diff_recipes_have_distinct_input_types(self):
        expected = ""
        for phrase, domain in [
            ("(behead minus curtail) rank 1",
             "Subtract adjacent items along the last axis of a nonempty Float64 array."),
            ("(behead unequal curtail) rank 1",
             "Compare adjacent items along the last axis of a nonempty Bool array."),
            ("(behead numpy.subtract curtail) rank 1",
             "Subtract along the last axis of a nonempty Float64 or Int64 array. Int64 wraps."),
        ]:
            message = f"numpy.diff can evaluate\n  {phrase}\n  {domain}\n  No input was evaluated.\n"
            expected += message
            self.assertEqual(self.recipes(phrase), message)
            self.assertEqual(self.recipes(f"({phrase}) samples"), message)
        result = subprocess.run([CLI, "explain", "--recipe", "numpy.diff"],
                                text=True, capture_output=True, check=True, timeout=60)
        self.assertEqual(result.stdout, expected)
        for axis in ("0", "_1"):
            result = subprocess.run([CLI, "explain", "--recipe", f"numpy.diff axis {axis}"],
                                    text=True, capture_output=True, check=True, timeout=60)
            self.assertNotIn("numpy.diff can evaluate", result.stdout)

    def test_diff_requires_forward_pairs_at_vector_rank(self):
        for op in ("minus", "unequal", "numpy.subtract"):
            fork = f"behead {op} curtail"
            for phrase in (fork, f"({fork}) rank 0", f"({fork}) rank 2",
                           f"(curtail {op} behead) rank 1", f"(behead {op} behead) rank 1"):
                self.assertNotIn("numpy.diff can evaluate", self.recipes(phrase), phrase)

    def test_log_sigmoid_matches_the_closed_negative_zero(self):
        phrase = "(numpy.minimum bind (negate 0.0)) minus (numpy.log1p of numpy.exp of numpy.negative of numpy.absolute)"
        name = "scipy.special.log_expit can evaluate"
        self.assertIn(name, self.recipes(phrase))
        for operand in ("negate _0.0", "negate 1.0", "plus 0.0", "negate 0", "negate 0.0 0.0"):
            changed = phrase.replace("negate 0.0", operand)
            self.assertNotIn(name, self.recipes(changed), changed)

    def test_nanmin_recipe_requires_whole_input(self):
        phrase = "((numpy.all of numpy.isnan) gather ((numpy.min of ((numpy.isnan gather (append bind _)) rank 0)) append numpy.min)) of ravel"
        expected = (f"numpy.nanmin can evaluate\n  {phrase}\n"
                    "  One nonempty Float64 array. A signaling NaN keeps the written reductions.\n"
                    "  No input was evaluated.\n")
        self.assertEqual(self.recipes(phrase), expected)
        for changed in (
            phrase.replace("numpy.all", "(numpy.all axis 0)"),
            phrase.replace("numpy.min of", "(numpy.min axis 0) of"),
            phrase.replace("append numpy.min)", "append (numpy.min axis 0))"),
            phrase.replace("rank 0", "rank 1"),
            phrase.replace("bind _", "bind __"),
        ):
            self.assertNotIn("numpy.nanmin can evaluate", self.recipes(changed), changed)
        for source, applies in (("numpy.nanmin", True), ("numpy.nanmin axis 0", False)):
            result = subprocess.run([CLI, "explain", "--recipe", source],
                                    text=True, capture_output=True, check=True, timeout=60)
            self.assertEqual(expected in result.stdout, applies, source)

    def test_magnitude_recipes_have_distinct_input_types(self):
        floating = "numpy.copysign bind 1.0"
        integer = "right numpy.multiply ((gather bind 1 _1) of (less bind 0))"
        expected = ""
        for phrase, domain in [
            (floating, "One Float64 argument. The phrase keeps its own errors on other inputs."),
            (integer, "One Int64 argument. The smallest integer wraps to itself."),
            ("right numpy.multiply sign", "One Int64 argument. The smallest integer wraps to itself."),
        ]:
            message = f"numpy.absolute can evaluate\n  {phrase}\n  {domain}\n  No input was evaluated.\n"
            expected += message
            self.assertEqual(self.recipes(phrase), message)
        result = subprocess.run([CLI, "explain", "--recipe", "numpy.absolute"],
                                text=True, capture_output=True, check=True, timeout=60)
        self.assertEqual(result.stdout, expected)
        for table in ("1 1", "_1 1", "1 _1.0", "1 _1 1"):
            self.assertIn("No checked phrases", self.recipes(integer.replace("1 _1", table)))

    def test_equality_recipe_requires_both_ordered_arguments(self):
        phrase = "(less nor greater) and (and bind ((less bind _) or (__ bind less)))"
        expected = (f"equal can evaluate\n  {phrase}\n"
                    "  Compare agreeing arguments with tolerance. A NaN is unequal even to itself.\n"
                    "  No input was evaluated.\n")
        zero = phrase.replace("__ bind less", "0 bind less")
        zero_expected = expected.replace(phrase, zero)
        for source, answer in (
            ("equal", expected + zero_expected), ("x equal y", expected + zero_expected),
            (phrase, expected), (f"x ({phrase}) y", expected),
            (zero, zero_expected), (f"x ({zero}) y", zero_expected),
        ):
            result = subprocess.run([CLI, "explain", "--recipe", source],
                                    text=True, capture_output=True, check=True, timeout=60)
            self.assertEqual(result.stdout, answer, source)
        self.assertIn("No checked phrases", self.recipes("less nor greater"))

    def test_join_recipes_require_two_arguments(self):
        for name, phrase, condition in (
            ("stitch", "append rank _1",
             "Append corresponding items for nonempty inputs with agreeing frames and representable rows."),
            ("laminate", "append bind ((((reshape bind 1) of (0 bind less) of tally of shape) append shape) reshape ravel)",
             "Stack both arguments as items. A scalar extends to the other item's shape."),
        ):
            expected = f"{name} can evaluate\n  {phrase}\n  {condition}\n  No input was evaluated.\n"
            for source in (name, phrase, f"x ({phrase}) y", f"x {name} y"):
                result = subprocess.run(
                    [CLI, "explain", "--recipe", source],
                    text=True, capture_output=True, check=True, timeout=60,
                )
                self.assertEqual(result.stdout, expected, source)
            self.assertEqual(self.recipes(f"x (ravel of ({phrase})) y"), expected)
            with self.assertRaises(subprocess.CalledProcessError) as caught:
                self.recipes(f"({phrase}) y")
            self.assertIn("'append' takes two arguments", caught.exception.stderr)

    def test_recipe_lookup_for_insertion(self):
        phrase = "(plus insert) of (plus bind 0) of (less insert)"
        name = "numpy.searchsorted"
        expected = (
            f"{name} can evaluate\n  {phrase}\n"
            "  Ascending Int64 vector on the left, Int64 keys on the right. Count strictly smaller rows.\n"
            "  No input was evaluated.\n"
        )
        for source in [
            name, phrase, f"rows ({phrase}) keys", f"rows {name} keys",
            "(plus insert) (plus bind 0) (rows (less insert) keys)",
            "(plus insert) (rows ((plus bind 0) of (less insert)) keys)",
        ]:
            result = subprocess.run(
                [CLI, "explain", "--recipe", source],
                text=True, capture_output=True, check=True, timeout=60,
            )
            self.assertEqual(result.stdout, expected, source)

    def test_addition_recipes_keep_their_own_domains(self):
        integers = "(_1 bind minus) of (((_1 bind minus) of left) minus right)"
        floats = "left minus (negate of right)"
        native = subprocess.check_output([CLI, "explain", "--recipe", "2 plus 3"], text=True, timeout=60)
        self.assertEqual(native.count("plus can evaluate"), 2)
        for phrase, guard in (
            (integers, "Two Int64 or Bool arguments. Overflow keeps the subtraction error."),
            (floats, "A finite Float64 right argument and a finite numeric left argument."),
        ):
            expected = f"plus can evaluate\n  {phrase}\n  {guard}\n  No input was evaluated.\n"
            self.assertIn(expected, native)
            self.assertEqual(self.recipes(f"x ({phrase}) y"), expected)
            self.assertNotIn("plus can evaluate", self.recipes(f"({phrase}) y"))
            self.assertNotIn("plus can evaluate", self.recipes(f"x ({phrase.replace('left', 'right')}) y"))

    def test_recipe_lookup_for_pair_minimum(self):
        phrase = ("(numpy.copysign numpy.copysign left) ((numpy.min of append) rank 0) "
                  "((numpy.copysign numpy.copysign left) reflex)")
        expected = (
            f"numpy.minimum can evaluate\n  {phrase}\n"
            "  Two Float64 arguments with compatible trailing dimensions.\n"
            "  A signaling NaN on the right keeps the written pair reduction.\n"
            "  No input was evaluated.\n"
        )
        for source in ("numpy.minimum", phrase, f"x ({phrase}) y", "x numpy.minimum y"):
            result = subprocess.run([CLI, "explain", "--recipe", source],
                                    text=True, capture_output=True, check=True, timeout=60)
            self.assertEqual(result.stdout, expected, source)
        for changed in (phrase.replace("numpy.min", "numpy.min axis 1"),
                        phrase.replace("rank 0", "rank 1"), phrase.replace("left", "right", 1)):
            self.assertIn("No checked phrases", self.recipes(f"x ({changed}) y"))

    def test_recipe_lookup_for_broadcast_maximum(self):
        phrase = "numpy.negative of ((numpy.negative of left) numpy.minimum (numpy.negative of right))"
        name = "numpy.maximum"
        expected = (
            f"{name} can evaluate\n  {phrase}\n"
            "  Two Float64 arguments with compatible trailing dimensions.\n"
            "  No input was evaluated.\n"
        )
        nested = "numpy.negative (x ((numpy.negative of left) numpy.minimum (numpy.negative of right)) y)"
        self.assertEqual(self.recipes(nested), expected)
        for source in [name, phrase, f"x ({phrase}) y", f"x {name} y", nested]:
            result = subprocess.run(
                [CLI, "explain", "--recipe", source],
                text=True, capture_output=True, check=True, timeout=60,
            )
            self.assertEqual(result.stdout, expected, source)
        self.assertEqual(self.recipes(f"x (increment of {phrase}) y"), expected)
        swapped = "numpy.negative of ((numpy.negative of right) numpy.minimum (numpy.negative of left))"
        for source in [f"({phrase}) y", f"x ({swapped}) y", f"x ({phrase} of plus) y"]:
            self.assertEqual(self.recipes(source), "No checked phrases found in compositions or calls.\n", source)

    def test_recipe_lookup_for_copy(self):
        phrase = ("((plus insert of ((plus insert prefix) (less_equal table) "
                  "(iota of (plus insert)))) of left) gather right")
        expected = (
            f"copy can evaluate\n  {phrase}\n"
            "  One nonnegative Int64 count per leading item of a nonscalar right argument.\n"
            "  No input was evaluated.\n"
        )
        for source in ["copy", phrase, f"x ({phrase}) y", "x copy y"]:
            result = subprocess.run(
                [CLI, "explain", "--recipe", source],
                text=True, capture_output=True, check=True, timeout=60,
            )
            self.assertEqual(result.stdout, expected, source)
        self.assertEqual(self.recipes(f"x (increment of ({phrase})) y"), expected)
        for other in [phrase.replace("prefix", "suffix"), phrase.replace("less_equal", "less")]:
            self.assertEqual(self.recipes(f"x ({other}) y"),
                             "No checked phrases found in compositions or calls.\n")

    def test_expanded_mask_recipes(self):
        inf = "(equal bind _) or (equal bind __)"
        for phrase, body, name in [
            (inf, "numpy.isposinf or numpy.isneginf", "numpy.isinf"),
            (inf.replace("__", "(negate _)"), "numpy.isposinf or numpy.isneginf", "numpy.isinf"),
            ("numpy.isposinf or (equal bind __)", "numpy.isposinf or numpy.isneginf", "numpy.isinf"),
            (f"({inf}) nor (unequal reflex)", "numpy.isinf nor numpy.isnan", "numpy.isfinite"),
            ("numpy.isinf nor (unequal reflex)", "numpy.isinf nor numpy.isnan", "numpy.isfinite"),
        ]:
            with self.subTest(phrase=phrase):
                self.assertEqual(self.recipes(phrase), self.recipes(body))
                self.assertIn(f"{name} can evaluate", self.recipes(f"({phrase}) data"))
                plan = self.folds(f"numpy.sum axis _1 of ({phrase})")
                self.assertIn(f"Recognize `{body}` as `{name}`.", plan)
                self.assertIn(f"Test `{name}` over each lane", plan)
        for other in ["(equal bind __) or (equal bind _)", f"({inf}) nor (equal bind 0)",
                      "numpy.isposinf or ((equal bind __) rank 0)", f"x ({inf}) y"]:
            self.assertEqual(self.recipes(other), "No checked phrases found in compositions or calls.\n")

    def test_signed_infinity_comparisons(self):
        for literal, name in [("_", "numpy.isposinf"), ("__", "numpy.isneginf")]:
            phrase = f"equal bind {literal}"
            expected = (
                f"{name} can evaluate\n  {phrase}\n"
                "  One Bool, Int64 or Float64 argument.\n"
                "  No input was evaluated.\n"
            )
            self.assertEqual(self.recipes(f"({phrase}) samples"), expected)
            sign = "numpy.signbit" if literal == "__" else "(numpy.logical_not of numpy.signbit)"
            other = expected.replace(phrase, f"numpy.isinf and {sign}")
            derived = ""
            if literal == "__":
                derived = expected.replace(phrase, "equal bind (negate _)")
                self.assertEqual(self.recipes("(equal bind (negate _)) samples"), derived)
            for source in (name, f"{name} samples"):
                result = subprocess.run(
                    [CLI, "explain", "--recipe", source],
                    text=True, capture_output=True, check=True, timeout=60,
                )
                self.assertEqual(result.stdout, other + expected + derived)
            self.assertIn(f"Recognize `{phrase}` as `{name}`.", self.folds(f"numpy.any of ({phrase})"))
        for other in ["equal bind 0.0", "equal bind _0.0", "_ bind equal",
                      "equal bind _ __", "x (unequal reflex) y", "numpy.isposinf or numpy.isnan"]:
            self.assertEqual(self.recipes(other), "No checked phrases found in compositions or calls.\n")

    def test_recipe_lookup_for_flat_take(self):
        phrase = "right gather (ravel of left)"
        name = "numpy.take"
        expected = (
            f"{name} can evaluate\n  {phrase}\n"
            "  Int64 indices on the right select atoms from the flattened left argument.\n"
            "  No input was evaluated.\n"
        )
        for source in [name, phrase, f"x ({phrase}) y", f"x {name} y"]:
            result = subprocess.run(
                [CLI, "explain", "--recipe", source],
                text=True, capture_output=True, check=True, timeout=60,
            )
            self.assertEqual(result.stdout, expected, source)
        self.assertEqual(self.recipes(f"x (increment of ({phrase})) y"), expected)
        for source in [f"({phrase}) y", "x (left gather (ravel of right)) y", "x (right gather left) y"]:
            self.assertEqual(self.recipes(source), "No checked phrases found in compositions or calls.\n", source)

    def test_recipe_lookup_for_nested_calls(self):
        for call, phrase in [
            ("numpy.sum halve (behead plus curtail) samples", "numpy.sum of halve of (behead plus curtail)"),
            ("numpy.cumsum halve (behead plus curtail) samples", "numpy.cumsum of halve of (behead plus curtail)"),
            ("numpy.any numpy.isnan samples", "numpy.logical_not of numpy.all of numpy.logical_not"),
            ("numpy.sqrt numpy.var axis _1 samples", "numpy.sqrt of numpy.var axis _1"),
            ("numpy.logical_not numpy.all axis 0 numpy.logical_not samples",
             "numpy.logical_not of numpy.all axis 0 of numpy.logical_not"),
            ("numpy.reciprocal increment numpy.exp numpy.negative samples",
             "numpy.reciprocal of increment of numpy.exp of numpy.negative"),
        ]:
            result = subprocess.run(
                [CLI, "explain", "--recipe", call],
                text=True, capture_output=True, check=True, timeout=60,
            )
            self.assertIn(f"  {phrase}\n", result.stdout)

    def test_recipe_lookup_keeps_arity_and_outer_verb(self):
        for phrase in ["numpy.isinf and numpy.isnan", "numpy.isinf nor numpy.isnan rank 0",
                       "numpy.any of (numpy.isinf nor numpy.isnan)", "plus 3", "2 minus 3",
                       "((plus insert) of (plus bind 0) of (less insert)) keys",
                       "rows ((plus insert) of (plus bind 0.0) of (less insert)) keys",
                       "numpy.sum axis 0", "numpy.prod axis _1",
                       "numpy.cumsum axis _1", "numpy.cumprod axis 1",
                       "times bind 0.017453292519943292", "57.29577951308232 bind times",
                       "times bind 57.29577951308233", "sign bind 57.29577951308232",
                       "x (ravel of laminate) y", "ravel atop laminate", "ravel of ,:",
                       "(0 bind gather) of (0 bind take)", "(0 bind gather) of (1 bind drop)",
                       "(0.0 bind gather) of (1 bind take)", "(0 bind gather) of (_1.0 bind take)",
                       "numpy.flip axis 0", "shape reshape (ravel of reverse)",
                       "shape reshape ((ravel of iota of ((negate of head) append (behead of shape))) gather ravel)",
                       "shape reshape ((ravel of iota of ((negate of tally) append (curtail of shape))) gather ravel)",
                       "numpy.trapezoid axis 0", "scipy.integrate.cumulative_trapezoid axis _1",
                       "numpy.sum axis 0 of halve of (behead plus curtail)",
                       "numpy.cumsum axis _1 halve (behead plus curtail) samples",
                       "numpy.max axis 0 minus numpy.min axis _1",
                       "numpy.sqrt of numpy.mean axis 0", "numpy.var axis 1"]:
            result = subprocess.run(
                [CLI, "explain", "--recipe", phrase],
                text=True, capture_output=True, check=True, timeout=60,
            )
            self.assertEqual(result.stdout, "No checked recipe for this verb or outer call.\n")

    def recipes(self, source):
        return subprocess.run(
            [CLI, "explain", "--recipes", "--stdin"], input=source,
            text=True, capture_output=True, check=True, timeout=60,
        ).stdout

    def test_recipes_find_subphrases_and_independent_calls(self):
        for phrase in [
            "double of numpy.sqrt of numpy.var axis _1 of square",
            "(double of numpy.sqrt) of (numpy.var axis _1 of square)",
            "double of (numpy.sqrt of (numpy.var axis _1 of square))",
            "(right of (right of (right of (right of (right of numpy.sqrt)))))"
            " of (((((numpy.var axis _1 of right) of right) of right) of right) of right)",
            "(double of numpy.sqrt of numpy.var axis _1 of square) samples",
            "double numpy.sqrt numpy.var axis _1 square samples",
        ]:
            with self.subTest(phrase=phrase):
                self.assertEqual(self.recipes(phrase), (
                    "numpy.std axis _1 can evaluate\n"
                    "  numpy.sqrt of numpy.var axis _1\n"
                    "  One Float64 argument. The phrase keeps its own errors on other inputs.\n"
                    "  No input was evaluated.\n"
                ))
        both = self.recipes("(numpy.sqrt numpy.var values) plus ((numpy.isinf nor numpy.isnan) data)")
        self.assertEqual([line for line in both.splitlines() if line.endswith(" can evaluate")],
                         ["numpy.std can evaluate", "numpy.isfinite can evaluate"])

    def test_recipes_respect_call_valence_and_stop_at_other_combinators(self):
        insertion = "(plus insert) of (plus bind 0) of (less insert)"
        for phrase in [f"increment of {insertion}", f"rows (increment of {insertion}) keys"]:
            self.assertIn("numpy.searchsorted can evaluate", self.recipes(phrase))
        for phrase in [
            f"(increment of {insertion}) samples", f"({insertion}) of reverse",
            "x (numpy.sqrt of numpy.var) y", "numpy.sqrt of (numpy.var atop square)",
            "numpy.sqrt of numpy.mean", "numpy.std samples", "numpy.std of square",
            "(numpy.sqrt of numpy.var) rank 1",
        ]:
            with self.subTest(phrase=phrase):
                self.assertEqual(self.recipes(phrase), "No checked phrases found in compositions or calls.\n")

    def test_recipes_report_shared_sites_once(self):
        source = "modifier twice f is f of f\n(numpy.sqrt of numpy.var)" + " twice" * 15
        self.assertEqual(self.recipes(source).count("numpy.std can evaluate"), 1)

    def folds(self, source):
        return subprocess.run(
            [CLI, "explain", "--folds", "--stdin"], input=source,
            text=True, capture_output=True, check=True, timeout=60,
        ).stdout

    def test_shared_compositions_bound_plan_expansion(self):
        boundary = "modifier more f is f of f of halve\nsum of (halve more more more more more)"
        self.assertEqual(self.folds(boundary).count("Map each value"), 63)
        for repetitions in [6, 15]:
            source = "modifier twice f is f of f\nsum of (halve" + " twice" * repetitions + ")"
            self.assertIn("No mapped reduction", self.folds(source))

    def test_fold_candidate_uses_composed_plan(self):
        output = self.folds("sqrt of mean of (times reflex)")
        self.assertIn("No input was evaluated", output)
        self.assertIn("Possible implementation for a mapped mean", output)
        self.assertIn("Requires one Float64 vector", output)
        self.assertIn("Map each value with square (value * value)", output)
        self.assertIn("Add from right to left, then divide by the input length", output)
        self.assertIn("total is NaN, replay the written expression before any outer steps", output)
        self.assertIn("Apply the outer verb at `sqrt`", output)
        for source in ("sqrt of (mean of (times reflex))", "(sqrt of mean) of (times reflex)"):
            with self.subTest(source=source):
                self.assertIn("Possible implementation for a mapped mean", self.folds(source))

    def test_fold_input_categories_and_lowered_application(self):
        output = self.folds("mean of square of (identity minus mean)")
        self.assertIn("Compute the input mean, then subtract it", output)
        output = self.folds("sum of (times reflex) of minus")
        self.assertIn("left Float64 vector and a right Float64 scalar or equal-length vector", output)
        self.assertIn("Subtract the right input from the left", output)
        self.assertNotIn("Apply the outer verb", output)
        self.assertIn("Possible implementation for a mapped mean", self.folds("mean (square A)"))

    def test_fold_nested_applications(self):
        expected = self.folds("sum of square of halve")
        for source in ("sum square halve A", "(sum of square) (halve A)", "sum (square of halve) A"):
            with self.subTest(source=source):
                self.assertEqual(self.folds(source), expected)
        self.assertEqual(self.folds("mean square halve (A - B)"),
                         self.folds("mean of square of halve of minus"))

    def test_fold_beneath_nonfolding_noun_application(self):
        output = self.folds("sqrt mean square halve A")
        self.assertEqual(output, "Nested application 1 at `mean`\n" +
                         self.folds("mean of square of halve"))
        self.assertEqual(output.count("Possible implementation"), 1)
        self.assertNotIn("Apply the outer verb", output)

    def test_fold_nested_composed_verb_anchors_its_outer_verb(self):
        self.assertEqual(self.folds("sqrt (mean of square of halve) A"),
                         "Nested application 1 at `mean`\n" +
                         self.folds("mean of square of halve"))
        self.assertEqual(self.folds("sqrt (abs of mean of square) A"),
                         "Nested application 1 at `abs`\n" +
                         self.folds("abs of mean of square"))

    def test_fold_in_separate_noun_operands(self):
        output = self.folds("(mean square A) plus (sum halve B)")
        self.assertEqual(output, "Nested application 1 at `mean`\n" +
                         self.folds("mean of square") +
                         "Nested application 2 at `sum`\n" +
                         self.folds("sum of halve"))

    def test_fold_root_candidate_keeps_single_plan_output(self):
        self.assertEqual(self.folds("sum square (iota mean square A)"),
                         self.folds("sum of square"))

    def test_fold_nested_dyadic_candidate_keeps_input_guard(self):
        output = self.folds("sqrt mean square halve (A minus B)")
        self.assertEqual(output, "Nested application 1 at `mean`\n" +
                         self.folds("mean of square of halve of minus"))
        self.assertIn("left Float64 vector and a right Float64 scalar", output)

    def test_fold_nested_search_preserves_call_arity(self):
        for source in ("sqrt (sum of square of minus) A",
                       "sqrt (A (sum of (plus reflex)) B)"):
            with self.subTest(source=source):
                output = self.folds(source)
                self.assertIn("No mapped reduction at the phrase root", output)
                self.assertNotIn("Possible implementation", output)

    def test_fold_nested_search_does_not_descend_into_verbs(self):
        for source in ("sqrt of mean of square rank 0",
                       "sqrt ((mean of square) rank 0) A",
                       "sqrt (identity plus (mean of square)) A",
                       "sqrt (mean atop square) A"):
            with self.subTest(source=source):
                output = self.folds(source)
                self.assertIn("No mapped reduction at the phrase root", output)
                self.assertNotIn("Possible implementation", output)

    def test_fold_nested_search_can_inspect_rank_input(self):
        output = self.folds("(identity rank 0) (mean square A)")
        self.assertEqual(output, "Nested application 1 at `mean`\n" +
                         self.folds("mean of square"))

    def test_fold_map_labels_and_outer_execution_order(self):
        for source, label in (
            ("sum of (plus reflex)", "double (value + value)"),
            ("sum of halve", "halve (value * 0.5)"),
            ("sum of abs", "absolute value"),
            ("sum of divide", "reciprocal (1 / value)"),
        ):
            with self.subTest(source=source):
                self.assertIn("Map each value with " + label, self.folds(source))
        output = self.folds("mean of square of halve")
        self.assertLess(output.index("halve ("), output.index("square ("))
        output = self.folds("abs of sqrt of mean of square")
        self.assertIn("Apply the outer verb at `sqrt`.\n  Apply the outer verb at `abs`", output)

    def test_fold_no_match_does_not_claim_no_optimization(self):
        for source in ("sum atop square", "sum of (double rank 0)", "A", "sum"):
            with self.subTest(source=source):
                output = self.folds(source)
                self.assertIn("No mapped reduction at the phrase root", output)
                self.assertNotIn("Possible implementation for a mapped", output)

    def test_numpy_fold_candidate_uses_existing_pairwise_kernel(self):
        for consumer in ("numpy.sum", "numpy.mean"):
            for producer, label in (
                ("square", "square"),
                ("(times reflex)", "times reflex"),
                ("numpy.square", "numpy.square"),
                ("numpy.absolute", "numpy.absolute"),
                ("scipy.special.entr", "scipy.special.entr"),
            ):
                with self.subTest(consumer=consumer, producer=producer):
                    output = self.folds(f"{consumer} of {producer}")
                    self.assertIn("Possible implementation for a NumPy mapped " +
                                  ("mean" if consumer == "numpy.mean" else "sum"), output)
                    self.assertEqual(self.folds(f"{consumer} {producer} A"), output)
                    self.assertIn("Map each value with `" + label + "`", output)
                    self.assertIn("Requires one non-scalar Float64 array with valid storage", output)
                    self.assertIn("NumPy's pairwise grouping", output)
                    self.assertIn("If quieted NaN signs or payloads disagree, replay the written expression", output)
                    self.assertIn("No input was evaluated", output)
                    self.assertNotIn("right to left", output)
                    self.assertEqual("Divide by the element count. An empty mean gives NaN" in output,
                                     consumer == "numpy.mean")

    def test_numpy_fold_monadic_application_and_nested_noun_branches(self):
        expected = self.folds("numpy.sum of square")
        for source in ("(numpy.sum of square) A", "numpy.sum of square A",
                       "numpy.sum of (square)", "(numpy.sum) of square"):
            with self.subTest(source=source):
                self.assertEqual(self.folds(source), expected)
        self.assertEqual(self.folds("sqrt (numpy.sum of square) A"),
                         "Nested application 1 at `numpy.sum`\n" + expected)
        self.assertEqual(self.folds("(numpy.mean of square A) plus (numpy.sum of scipy.special.entr B)"),
                         "Nested application 1 at `numpy.mean`\n" + self.folds("numpy.mean of square") +
                         "Nested application 2 at `numpy.sum`\n" + self.folds("numpy.sum of scipy.special.entr"))
        self.assertEqual(self.folds("(identity rank 0) (numpy.sum of square A)"),
                         "Nested application 1 at `numpy.sum`\n" + expected)
        self.assertEqual(self.folds("(numpy.sum of square) (iota (mean square A))"), expected)

    def test_numpy_fold_preserves_map_order_and_outer_steps(self):
        expected = self.folds("numpy.sum of square of halve")
        self.assertLess(expected.index("halve (value * 0.5)"), expected.index("`square`"))
        for source in ("numpy.sum of (square of halve)", "(numpy.sum of square) of halve",
                       "numpy.sum square halve A", "numpy.sum (square of halve) A"):
            with self.subTest(source=source):
                self.assertEqual(self.folds(source), expected)
        outer = self.folds("sqrt of numpy.mean of numpy.square of double of halve")
        self.assertLess(outer.index("halve ("), outer.index("double ("))
        self.assertLess(outer.index("double ("), outer.index("`numpy.square`"))
        self.assertLess(outer.index("Divide by the element count"), outer.index("outer verb at `sqrt`"))
        self.assertIn("pairwise grouping", outer)

    def test_numpy_fold_requires_exact_selector_shape_and_monadic_valence(self):
        for source in (
            "numpy.sum axis 0 of square", "numpy.mean axis _1 of numpy.absolute",
            "numpy.sum of (square rank 0)", "(numpy.sum of square) rank 0",
            "numpy.sum atop square", "numpy.sum of abs", "numpy.sum of double",
            "numpy.sum of numpy.negative", "numpy.average of square", "numpy.sum of nand",
            "A (numpy.sum of (times reflex)) B", "sqrt (A (numpy.sum of (times reflex)) B)",
            "numpy.sum of double of square", "numpy.mean of square of (halve rank 0)",
        ):
            with self.subTest(source=source):
                output = self.folds(source)
                self.assertIn("No mapped reduction at the phrase root", output)
                self.assertNotIn("Possible implementation", output)

    def test_classifier_reduction_explains_compositions_and_calls(self):
        producer = "(numpy.isinf nor numpy.isnan)"
        expected = self.folds(f"numpy.sum axis _1 of {producer}")
        self.assertIn("Possible implementation for `numpy.sum axis _1`", expected)
        self.assertIn("Recognize `numpy.isinf nor numpy.isnan` as `numpy.isfinite`.", expected)
        self.assertIn("Test `numpy.isfinite` over each lane without building a Bool mask.", expected)
        self.assertIn("Count true results. An empty reduction gives zero.", expected)
        self.assertIn("Strided lanes", expected)
        self.assertIn("Empty Bool inputs", expected)
        self.assertTrue(expected.endswith("No input was evaluated.\n"))
        for source in (f"numpy.sum axis _1 {producer} A", f"(numpy.sum axis _1 of {producer}) A"):
            self.assertEqual(self.folds(source), expected)

    def test_classifier_reduction_explains_empty_identities_and_independent_inputs(self):
        any_nan = self.folds("numpy.any of numpy.isnan")
        self.assertIn("Test `numpy.isnan` over the whole input", any_nan)
        self.assertIn("first true result. An empty reduction gives false.", any_nan)
        self.assertNotIn("Strided lanes", any_nan)
        all_finite = self.folds("numpy.all axis 0 of numpy.isfinite")
        self.assertIn("`numpy.all axis 0`", all_finite)
        self.assertIn("first false result. An empty reduction gives true.", all_finite)
        self.assertNotIn("Empty Bool inputs", all_finite)
        self.assertEqual(self.folds("(numpy.any numpy.isnan A) plus (numpy.all axis 0 numpy.isfinite B)"),
                         "Nested application 1 at `numpy.any`\n" + any_nan +
                         "Nested application 2 at `numpy.all axis 0`\n" + all_finite)
        count = self.folds("numpy.count_nonzero axis 0 of numpy.signbit")
        self.assertIn("Count true results", count)
        self.assertNotIn("Empty Bool inputs", count)

    def test_classifier_reduction_requires_compatible_verb_and_valence(self):
        for source in ("numpy.mean of numpy.isfinite", "numpy.any of (numpy.isnan rank 0)",
                       "numpy.sum of (numpy.isinf and numpy.isnan)", "A (numpy.all of numpy.isnan) B",
                       "(numpy.count_nonzero of numpy.isinf) rank 1"):
            with self.subTest(source=source):
                self.assertIn("No mapped reduction", self.folds(source))

    def test_numpy_fold_invalid_phrase_has_no_output(self):
        for source in ("(numpy.sum of square", "(numpy.sum of square) A B",
                       "numpy.sum of numpy_square"):
            with self.subTest(source=source):
                result = subprocess.run([CLI, "explain", "--folds", source],
                                        capture_output=True, timeout=60)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(result.stdout, b"")
                self.assertIn(b"Mojj syntax at byte", result.stderr)

    def test_fold_bad_phrase_has_no_output(self):
        result = subprocess.run([CLI, "explain", "--folds", "(A"], capture_output=True, timeout=60)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout, b"")
        self.assertIn(b"Mojj syntax at byte 2: unclosed group", result.stderr)

    def test_fold_and_html_modes_are_exclusive(self):
        result = subprocess.run([CLI, "explain", "--folds", "--html", "sum of square"],
                                capture_output=True, timeout=60)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout, b"")
        self.assertIn(b"not allowed with argument", result.stderr)

    def test_qualified_scientific_source_ranges(self):
        phrase = "numpy.sum axis 0 of scipy.special.entr A"
        result = self.ranges(phrase)
        self.assertEqual([(role, phrase[start:end]) for role, start, end in result["tokens"]], [
            ("verb", "numpy.sum"), ("conjunction", "axis"), ("noun", "0"),
            ("conjunction", "of"), ("verb", "scipy.special.entr"), ("noun", "A"),
        ])
        self.assertIn(["derived-verb", 0, len("numpy.sum axis 0")], result["groups"])

    def ranges(self, source):
        output = subprocess.run(
            [CLI, "explain", "--stdin"], input=source.encode(), capture_output=True,
            check=True, timeout=60,
        )
        result = json.loads(output.stdout)
        self.assertEqual(result["source"], source)
        return result

    def test_compiled_parser_reused_until_dependency_changes(self):
        parser = explain_parser
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for name in ["pixi.toml", "pixi.lock", "bin/explain.mojo", "src/mojj/_syntax.mojo"]:
                source = root / name
                source.parent.mkdir(parents=True, exist_ok=True)
                source.write_text(name)

            def build(command, **kwargs):
                Path(command[-1]).write_bytes(b"built")

            with patch.dict(parser.__globals__, ROOT=root), patch("subprocess.run", side_effect=build) as compiler:
                first = parser()
                self.assertEqual(first.read_bytes(), b"built")
                self.assertEqual(parser(), first)
                compiler.assert_called_once()
                (root / "src/mojj/_syntax.mojo").write_text("updated grammar")
                self.assertNotEqual(parser(), first)
                self.assertEqual(compiler.call_count, 2)

    def test_signed_infinity_predicates(self):
        for word in ("numpy.isposinf", "numpy.isneginf"):
            result = self.ranges(f"{word} A")
            self.assertEqual(result["tokens"], [["verb", 0, len(word)], ["noun", len(word) + 1, len(word) + 2]])

    def test_i0_composition(self):
        phrase = "numpy.i0 of numpy.positive A"
        result = self.ranges(phrase)
        self.assertEqual([(role, phrase[start:end]) for role, start, end in result["tokens"]], [
            ("verb", "numpy.i0"), ("conjunction", "of"),
            ("verb", "numpy.positive"), ("noun", "A"),
        ])

    def test_i0e_composition(self):
        phrase = "scipy.special.i0e of numpy.positive A"
        result = self.ranges(phrase)
        self.assertEqual([(role, phrase[start:end]) for role, start, end in result["tokens"]], [
            ("verb", "scipy.special.i0e"), ("conjunction", "of"),
            ("verb", "numpy.positive"), ("noun", "A"),
        ])

    def test_i1_composition(self):
        phrase = "scipy.special.i1 of numpy.positive A"
        result = self.ranges(phrase)
        self.assertEqual([(role, phrase[start:end]) for role, start, end in result["tokens"]], [
            ("verb", "scipy.special.i1"), ("conjunction", "of"),
            ("verb", "numpy.positive"), ("noun", "A"),
        ])

    def test_i1e_composition(self):
        phrase = "scipy.special.i1e of numpy.positive A"
        result = self.ranges(phrase)
        self.assertEqual([(role, phrase[start:end]) for role, start, end in result["tokens"]], [
            ("verb", "scipy.special.i1e"), ("conjunction", "of"),
            ("verb", "numpy.positive"), ("noun", "A"),
        ])

    def test_cbrt_composition(self):
        phrase = "scipy.special.cbrt of numpy.positive A"
        result = self.ranges(phrase)
        self.assertEqual([(role, phrase[start:end]) for role, start, end in result["tokens"]], [
            ("verb", "scipy.special.cbrt"), ("conjunction", "of"),
            ("verb", "numpy.positive"), ("noun", "A"),
        ])

    def test_log1p_composition(self):
        phrase = "scipy.special.log1p of numpy.positive A"
        result = self.ranges(phrase)
        self.assertEqual([(role, phrase[start:end]) for role, start, end in result["tokens"]], [
            ("verb", "scipy.special.log1p"), ("conjunction", "of"),
            ("verb", "numpy.positive"), ("noun", "A"),
        ])

    def test_logical_not_predicate(self):
        word = "numpy.logical_not"
        result = self.ranges(f"{word} A")
        self.assertEqual(result["tokens"], [["verb", 0, len(word)], ["noun", len(word) + 1, len(word) + 2]])

    def test_logical_not_composition(self):
        phrase = "numpy.any axis 0 of numpy.logical_not A"
        result = self.ranges(phrase)
        self.assertEqual([(role, phrase[start:end]) for role, start, end in result["tokens"]], [
            ("verb", "numpy.any"), ("conjunction", "axis"), ("noun", "0"),
            ("conjunction", "of"), ("verb", "numpy.logical_not"), ("noun", "A"),
        ])

    def test_nested_numpy_calls(self):
        phrase = "  numpy.sum axis 1\r\n numpy.diff\taxis _1 A numpy.add offset  "
        ranges = self.ranges(phrase)
        groups = [(role, phrase[start:end]) for role, start, end in ranges["groups"]]
        self.assertEqual(groups, [
            ("derived-verb", "numpy.sum axis 1"),
            ("derived-verb", "numpy.diff\taxis _1"),
            ("dyad", "A numpy.add offset"),
            ("monad", "numpy.diff\taxis _1 A numpy.add offset"),
            ("monad", phrase.strip()),
        ])
        tokens = [(role, phrase[start:end]) for role, start, end in ranges["tokens"]]
        self.assertEqual(tokens, [
            ("verb", "numpy.sum"), ("conjunction", "axis"), ("noun", "1"), ("verb", "numpy.diff"),
            ("conjunction", "axis"), ("noun", "_1"), ("noun", "A"), ("verb", "numpy.add"), ("noun", "offset"),
        ])

    def test_trapezoid_axis_monads(self):
        for word in ("numpy.trapezoid", "scipy.integrate.trapezoid"):
            phrase = f"{word} axis 0 A"
            ranges = self.ranges(phrase)
            self.assertEqual([(role, phrase[a:b]) for role, a, b in ranges["groups"]],
                             [("derived-verb", f"{word} axis 0"), ("monad", phrase)])
            self.assertEqual([(role, phrase[a:b]) for role, a, b in ranges["tokens"]],
                             [("verb", word), ("conjunction", "axis"), ("noun", "0"), ("noun", "A")])

    def test_gather_along_axis_dyad(self):
        phrase = "A numpy.take_along_axis axis _1 I"
        ranges = self.ranges(phrase)
        self.assertEqual([(role, phrase[start:end]) for role, start, end in ranges["groups"]], [
            ("derived-verb", "numpy.take_along_axis axis _1"), ("dyad", phrase),
        ])
        self.assertEqual([(role, phrase[start:end]) for role, start, end in ranges["tokens"]], [
            ("noun", "A"), ("verb", "numpy.take_along_axis"), ("conjunction", "axis"),
            ("noun", "_1"), ("noun", "I"),
        ])

    def test_axis_conjunction_and_session_noun(self):
        phrase = "numpy.sum axis 0"
        ranges = self.ranges(phrase)
        self.assertEqual(ranges["groups"], [["derived-verb", 0, len(phrase)]])
        self.assertEqual(self.ranges("axis")["tokens"], [["noun", 0, 4]])

    def test_adverb_then_conjunction(self):
        phrase = "+ insert rank 1 A"
        ranges = self.ranges(phrase)
        self.assertEqual([role for role, _, _ in ranges["tokens"]],
                         ["verb", "adverb", "conjunction", "noun", "noun"])
        self.assertEqual([(role, phrase[start:end]) for role, start, end in ranges["groups"]],
                         [("derived-verb", "+ insert"), ("derived-verb", "+ insert rank 1"),
                          ("monad", phrase)])

    def test_written_trains_and_parentheses(self):
        for source, expected in [
            ("(+ *:) 3", [("hook", "+ *:"), ("monad", "(+ *:) 3")]),
            ("X group + * - end Y", [("fork", "+ * -"), ("dyad", "X group + * - end Y")]),
            ("([: + *:) y", [("fork", "[: + *:"), ("monad", "([: + *:) y")]),
            ("mean (sqrt _1)", [("monad", "sqrt _1"), ("monad", "mean (sqrt _1)")]),
            ("(+/ 1  2) + A", [("derived-verb", "+/"), ("monad", "+/ 1  2"), ("dyad", "(+/ 1  2) + A")]),
        ]:
            with self.subTest(source=source):
                self.assertEqual([(role, source[start:end]) for role, start, end
                                  in self.ranges(source)["groups"]], expected)

    def test_html_through_editor_command(self):
        source = "missing < other"
        result = subprocess.run([CLI, "explain", "--html", "--stdin"], input=source,
                                text=True, capture_output=True, check=True, timeout=60)
        code = re.search(r"<pre\b[^>]*>(.*?)</pre>", result.stdout, re.DOTALL).group(1)
        self.assertEqual(unescape(re.sub(r"<[^>]+>", "", code)), source)
        self.assertIn("kind-dyad", code)

    def test_bad_phrase_has_no_html(self):
        result = subprocess.run([CLI, "explain", "--html", "(A"], capture_output=True, timeout=60)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout, b"")
        self.assertIn(b"Mojj syntax at byte 2: unclosed group", result.stderr)
