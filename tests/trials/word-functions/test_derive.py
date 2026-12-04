import subprocess
import unittest
from pathlib import Path

from derive import derive, read


HERE = Path(__file__).resolve().parent
TWICE = (HERE / "twice.mojj").read_text()
FIX = (HERE / "fix.mojj").read_text()


class WordTrials(unittest.TestCase):
    def test_user_defined_modifier(self):
        definitions = read(TWICE + "modifier thrice g is g of (g twice)\ncubeStep is increment thrice")
        self.assertEqual(derive(definitions, "quarter"), "halve of halve")
        self.assertEqual(derive(definitions, "sixteenth"), "(halve of halve) of (halve of halve)")
        self.assertEqual(derive(definitions, "cubeStep"), "increment of (increment of increment)")

    def test_fix_points(self):
        for recipe, expected in [
            ("empty", "identity"),
            ("prepend halve empty", "halve of identity"),
            ("recipe", "increment of (square of identity)"),
            ("prepend square (prepend increment recipe)",
             "square of (increment of (increment of (square of identity)))"),
        ]:
            with self.subTest(recipe=recipe):
                for combinator, lazy in [("fix", False), ("y", True)]:
                    definitions = read(FIX + f"answer is {combinator} assemble ({recipe})")
                    self.assertEqual(derive(definitions, "answer", lazy=lazy), expected)

    def test_eager_y_exhausts_budget_even_when_builder_ignores_recursion(self):
        definitions = read(FIX + "constant unused is halve\nanswer is y constant")
        self.assertEqual(derive(definitions, "answer", lazy=True), "halve")
        with self.assertRaisesRegex(ValueError, "evaluation budget"):
            derive(definitions, "answer", limit=80)

    def test_declarations_cannot_call_themselves_by_name(self):
        with self.assertRaisesRegex(ValueError, "unknown word: cycle"):
            read("cycle x is cycle x")

    def test_native_results(self):
        twice = read(TWICE)
        fix = read(FIX + "reverseOrder is fix assemble (prepend square (prepend increment empty))")
        phrases = [
            (derive(twice, "quarter"), "8.0 20.0"),
            ("halve of halve", "8.0 20.0"),
            (derive(twice, "sixteenth"), "16.0 32.0"),
            (derive(fix, "transform"), "2 3"),
            (derive(fix, "classical", lazy=True), "2 3"),
            (derive(fix, "reverseOrder"), "2 3"),
        ]
        script = "".join(f"({phrase}) {noun}\n" for phrase, noun in phrases)
        run = subprocess.run([str(HERE.parents[2] / "bin/mojj"), "run", "-"],
                             input=script, text=True, capture_output=True, timeout=300)
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(run.stdout.splitlines(), [
            "[2.0, 5.0]", "[2.0, 5.0]", "[1.0, 2.0]", "[5, 10]", "[5, 10]", "[9, 16]",
        ])


if __name__ == "__main__":
    unittest.main()
