"""Symbolic calculus and Float64 evaluation through the shipped CLI."""
import json
import math
from pathlib import Path
import sys
import tempfile
import unittest

if __package__:
    from .cli_process import run_cli
else:
    from cli_process import run_cli


ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "bin" / "mojj"
POLYNOMIAL = "((square of left) times right)"
FIELD = """x is 0 bind gather
y is 1 bind gather
z is 2 bind gather
field is (x times y) collect ((y times z) collect (z times x))
"""


class CalculusTest(unittest.TestCase):
    def command(self, *arguments):
        return run_cli([sys.executable, CLI, "math", *map(str, arguments)],
                       cwd=ROOT, timeout=240)

    def program(self, source, *arguments):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "calculus.poem"
            path.write_text(source, encoding="utf-8")
            return self.command("--file", path, *arguments)

    def output(self, result):
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, "")
        self.assertTrue(result.stdout.isascii(), result.stdout)
        self.assertTrue(result.stdout.strip())
        return result.stdout.strip()

    def numeric(self, result):
        # Parsing the whole output also catches labels or extra query output.
        return json.loads(self.output(result))

    def error(self, result):
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout, "")
        self.assertTrue(result.stderr.strip())
        self.assertNotIn("Traceback", result.stderr)
        return result.stderr

    def test_dimension_defaults_to_one(self):
        value = self.numeric(self.command("square derivative", "--at", 3))
        self.assertIsInstance(value, float)
        self.assertEqual(value, 6.0)

    def test_repeated_derivative(self):
        self.assertEqual(self.numeric(self.command(
            "square derivative derivative", "--at", 3)), 2.0)

    def test_composition_uses_chain_rule(self):
        self.assertAlmostEqual(self.numeric(self.command(
            "(sin of square) derivative", "--at", 0.5)), math.cos(0.25), places=12)

    def test_gradient(self):
        self.assertEqual(self.numeric(self.command(
            "--dim", 2, POLYNOMIAL + " gradient", "--at", 2, 3)), [12.0, 4.0])

    def test_hessian(self):
        self.assertEqual(self.numeric(self.command(
            "--dim", 2, POLYNOMIAL + " hessian", "--at", 2, 3)),
            [[6.0, 4.0], [4.0, 0.0]])

    def test_partial_indices_are_zero_based(self):
        for index, expected in ((0, 12.0), (1, 4.0)):
            with self.subTest(index=index):
                self.assertEqual(self.numeric(self.command(
                    "--dim", 2, POLYNOMIAL + f" partial {index}", "--at", 2, 3)),
                    expected)

    def test_jacobian_rows_follow_output_components(self):
        self.assertEqual(self.numeric(self.command(
            "--dim", 2, "(times collect (square of left)) jacobian", "--at", 2, 3)),
            [[3.0, 2.0], [4.0, 0.0]])

    def test_three_dimensional_divergence(self):
        self.assertEqual(self.numeric(self.program(
            FIELD + "field divergence\n", "--dim", 3, "--at", 2, 3, 5)), 10.0)

    def test_three_dimensional_curl_orientation(self):
        self.assertEqual(self.numeric(self.program(
            FIELD + "field curl\n", "--dim", 3, "--at", 2, 3, 5)),
            [-3.0, -5.0, -2.0])

    def test_file_definitions_feed_the_final_query(self):
        source = "energy is (square of left) times right\nenergy gradient\n"
        self.assertEqual(self.numeric(self.program(
            source, "--dim", 2, "--at", 2, 3)), [12.0, 4.0])

    def test_unknown_function_chain_rule_stays_symbolic(self):
        output = self.output(self.program(
            "symbolic f\nsymbolic g\n(f of g) derivative\n"))
        self.assertIn("f'(g(x))", output.replace(" ", ""))
        self.assertIn("g'(x)", output.replace(" ", ""))

    def test_binary_unknown_function_partial(self):
        output = self.output(self.program(
            "symbolic u 2\nu partial 0\n", "--dim", 2))
        self.assertIn("D0(u)(x,y)", output.replace(" ", ""))

    def test_integral_retains_constant_of_other_coordinates(self):
        output = self.output(self.command("--dim", 2, POLYNOMIAL + " integral 0"))
        self.assertIn("C(y)", output.replace(" ", ""))
        self.assertIn("x", output)

    def test_symbolic_function_cannot_be_evaluated_numerically(self):
        self.error(self.program("symbolic f\nf derivative\n", "--at", 2))

    def test_integral_constant_cannot_be_evaluated_numerically(self):
        self.error(self.command("--dim", 2, POLYNOMIAL + " integral 0", "--at", 2, 3))

    def test_definite_integral(self):
        for lower, upper, expected in ((0, 3, 9.0), (3, 0, -9.0), (2, 2, 0.0)):
            with self.subTest(lower=lower, upper=upper):
                self.assertEqual(self.numeric(self.command(
                    f"square integrate {lower} {upper}")), expected)

    def test_axis_integral_keeps_remaining_coordinate(self):
        self.assertEqual(self.numeric(self.command(
            "times integrate axis 0 from 0 to 2", "--at", 3)), 6.0)

    def test_taylor_polynomial_at_default_center(self):
        point = 0.5
        expected = point - point ** 3 / math.factorial(3) + point ** 5 / math.factorial(5)
        self.assertAlmostEqual(self.numeric(self.command(
            "sin taylor 5", "--at", point)), expected, places=12)

    def test_taylor_polynomial_uses_explicit_center(self):
        for point, expected in ((0, -4.0), (2, 4.0), (3, 8.0)):
            with self.subTest(point=point):
                self.assertEqual(self.numeric(self.command(
                    "square taylor 1 around 2", "--at", point)), expected)

    def test_symbolic_taylor_polynomial_keeps_unknown_coefficients(self):
        output = self.output(self.program("symbolic f\nf taylor 3\n"))
        self.assertIn("f(0)", output.replace(" ", ""))
        self.assertIn("f'''(0)", output.replace(" ", ""))
        self.assertIn("x", output)
        self.error(self.program("symbolic f\nf taylor 3\n", "--at", 1))

    def test_forward_difference(self):
        for point, expected in ((0, 1.0), (3, 7.0), (-2, -3.0)):
            with self.subTest(point=point):
                self.assertEqual(self.numeric(self.command(
                    "square difference", "--at", point)), expected)

    def test_antidifference_retains_constant(self):
        self.assertIn("C", self.output(self.command("square antidifference")))
        self.error(self.command("square antidifference", "--at", 3))

    def test_difference_recovers_antidifference_input(self):
        for point in (-2, 0, 3):
            with self.subTest(point=point):
                self.assertAlmostEqual(self.numeric(self.command(
                    "square antidifference difference", "--at", point)),
                    point ** 2, places=12)

    def test_finite_summation_has_half_open_bounds(self):
        for lower, upper, expected in ((0, 4, 14.0), (1, 4, 14.0), (2, 2, 0.0)):
            with self.subTest(lower=lower, upper=upper):
                self.assertEqual(self.numeric(self.command(
                    f"square summation {lower} {upper}")), expected)

    def test_summation_without_bounds_uses_input_as_upper_bound(self):
        self.assertEqual(self.numeric(self.command(
            "square summation", "--at", 4)), 14.0)

    def test_removable_limit(self):
        self.assertEqual(self.numeric(self.command("(sin divide right) limit 0")), 1.0)

    def test_one_sided_limits_keep_infinity_sign(self):
        for side, expected in (("fromRight", "+infinity"), ("fromLeft", "-infinity")):
            with self.subTest(side=side):
                self.assertEqual(self.output(self.command(
                    f"reciprocal limit 0 {side}")), expected)

    def test_incompatible_one_sided_limits_do_not_exist(self):
        self.assertEqual(self.output(self.command("reciprocal limit 0")), "does not exist")

    def test_unknown_function_limit_is_undetermined(self):
        self.assertEqual(self.output(self.program(
            "symbolic f\nf limit 0\n")), "undetermined")

    def test_malformed_calculus_extensions(self):
        for phrase in ("square integrate", "square integrate 0", "square integrate 0 nope",
                       "times integrate axis from 0 to 2",
                       "times integrate axis 0 from 0", "square taylor",
                       "square taylor 1.5", "square taylor _1", "square taylor 1 around",
                       "1 difference", "1 antidifference", "square summation 0",
                       "square summation 0 1.5", "square limit", "square limit nope",
                       "square limit 0 fromAbove"):
            with self.subTest(phrase=phrase):
                self.error(self.command(phrase))

    def test_stdin_and_mixed_partials(self):
        result = run_cli([sys.executable, CLI, "math", "--file", "-", "--dim", "2"],
                         input="symbolic u 2\nu partial 1 partial 0\n", cwd=ROOT, timeout=240)
        self.assertEqual(self.output(result), "D0(D1(u))(x, y)")

    def test_vector_composition_permutes_arguments(self):
        result = self.program("symbolic u 2\n(u of (right collect left)) gradient", "--dim", 2)
        self.assertEqual(self.output(result), "[D1(u)(y, x), D0(u)(y, x)]")

    def test_example(self):
        result = self.command("--dim", 3, "--file", ROOT / "examples/calculus.poem",
                              "--at", 2, 3, 5)
        self.assertEqual(self.numeric(result), [-3., -5., -2.])

    def test_nonfinite_points_and_results(self):
        for x in ("inf", "nan", "1e200"):
            with self.subTest(x=x):
                self.error(self.command("square", "--at", x))

    def test_declared_functions_are_explicit_and_scoped(self):
        for source in ("symbolic C\nC", "symbolic square\nsquare", "f is g\ng is square\nf",
                       "f is f\nf", "square\nsquare"):
            with self.subTest(source=source):
                self.error(self.program(source))

    def test_bad_operands(self):
        for phrase, reason in (("right collect 2", "collect requires two verbs"),
                               ("1 gradient", "requires a verb"),
                               ("square partial", "requires a coordinate"),
                               ("square partial 0.5", "integer coordinate"),
                               ("square divide right", "nonzero numeric constant")):
            with self.subTest(phrase=phrase):
                self.assertIn(reason, self.error(self.command(phrase)))

    def test_invalid_coordinate_count(self):
        for coordinates in ((2,), (2, 3, 5)):
            with self.subTest(coordinates=coordinates):
                self.error(self.command("--dim", 2, POLYNOMIAL, "--at", *coordinates))

    def test_invalid_partial_index(self):
        for index in ("_1", "2"):
            with self.subTest(index=index):
                self.error(self.command("--dim", 2, POLYNOMIAL + " partial " + index))

    def test_invalid_symbolic_arity(self):
        for arity in (0, 3):
            with self.subTest(arity=arity):
                self.error(self.program(f"symbolic f {arity}\nf\n"))

    def test_undeclared_function_is_an_error(self):
        self.assertIn("missing", self.error(self.command("missing derivative")))

    def test_phrase_and_file_are_mutually_exclusive(self):
        self.error(self.program("square derivative\n", "square"))

    def test_missing_query_is_an_error(self):
        self.error(self.program("symbolic f\n"))

    def test_nonnumeric_coordinate_is_an_error(self):
        self.error(self.command("square derivative", "--at", "invalid"))


if __name__ == "__main__":
    unittest.main()
