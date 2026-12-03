"""End-to-end coverage through one real Mojo REPL, including recovery."""
import json
import math
import re
import subprocess
import sys
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "bin"))
from mojj_prompt import AXIS_VERBS, GROUP_WORDS, MODIFIER_SYMBOLS, MODIFIER_WORDS, VERB_SYMBOLS, VERB_WORDS, Role, highlight


class HighlightTest(unittest.TestCase):
    def check_roles(self, line, expected):
        fragments = highlight(line)
        self.assertEqual("".join(token for _, token in fragments), line)
        self.assertEqual([(token, Role(style)) for style, token in fragments if style], expected)

    def test_words_and_names(self):
        self.check_roles("samples2 =: (sum rank 1 readings_2", [
            ("samples2", Role.NOUN), ("sum", Role.VERB), ("rank", Role.MODIFIER),
            ("1", Role.NOUN), ("readings_2", Role.NOUN),
        ])
        self.check_roles("x times table dz", [
            ("x", Role.NOUN), ("times", Role.VERB), ("table", Role.MODIFIER), ("dz", Role.NOUN),
        ])
        self.check_roles("group v dot w end", [
            ("v", Role.NOUN), ("dot", Role.VERB), ("w", Role.NOUN),
        ])

    def test_numpy_words(self):
        self.check_roles("numpy_sum axis _1 X numpy_add axis_data", [
            ("numpy_sum", Role.VERB), ("axis", Role.MODIFIER), ("_1", Role.NOUN),
            ("X", Role.NOUN), ("numpy_add", Role.VERB), ("axis_data", Role.NOUN),
        ])

    def test_predicates(self):
        for word in ("numpy_isposinf", "numpy_isneginf", "numpy_logical_not"):
            self.check_roles(f"{word} A", [(word, Role.VERB), ("A", Role.NOUN)])
            self.assertNotIn(word, AXIS_VERBS)
        self.check_roles("numpy_count_nonzero of numpy_signbit samples", [
            ("numpy_count_nonzero", Role.VERB), ("of", Role.MODIFIER),
            ("numpy_signbit", Role.VERB), ("samples", Role.NOUN),
        ])

    def test_symbols_and_numbers(self):
        self.check_roles('(+/ . *)i.2', [
            ("+", Role.VERB), ("/", Role.MODIFIER), (".", Role.MODIFIER),
            ("*", Role.VERB), ("i.", Role.VERB), ("2", Role.NOUN),
        ])
        self.check_roles('3: @: o. "1', [
            ("3:", Role.VERB), ("@:", Role.MODIFIER), ("o.", Role.VERB),
            ('"', Role.MODIFIER), ("1", Role.NOUN),
        ])
        self.check_roles("_1.2e_3 .5 _ __", [
            ("_1.2e_3", Role.NOUN), (".5", Role.NOUN), ("_", Role.NOUN), ("__", Role.NOUN),
        ])
        self.check_roles(":quit", [])

    def test_logit_is_a_verb_without_an_axis_modifier(self):
        self.assertIn("scipy_special_logit", VERB_WORDS)
        self.assertNotIn("scipy_special_logit", AXIS_VERBS)
        self.check_roles("scipy_special_logit A", [
            ("scipy_special_logit", Role.VERB), ("A", Role.NOUN),
        ])

    def test_i0e_is_a_verb_without_an_axis_modifier(self):
        self.assertIn("scipy_special_i0e", VERB_WORDS)
        self.assertNotIn("scipy_special_i0e", AXIS_VERBS)
        self.check_roles("scipy_special_i0e A", [
            ("scipy_special_i0e", Role.VERB), ("A", Role.NOUN),
        ])

    def test_i1e_is_a_verb_without_an_axis_modifier(self):
        self.assertIn("scipy_special_i1e", VERB_WORDS)
        self.assertNotIn("scipy_special_i1e", AXIS_VERBS)
        self.check_roles("scipy_special_i1e A", [
            ("scipy_special_i1e", Role.VERB), ("A", Role.NOUN),
        ])

    def test_i0_is_a_verb_without_an_axis_modifier(self):
        self.assertIn("numpy_i0", VERB_WORDS)
        self.assertIn("scipy_special_i0", VERB_WORDS)
        self.assertNotIn("numpy_i0", AXIS_VERBS)
        self.assertNotIn("scipy_special_i0", AXIS_VERBS)
        self.check_roles("numpy_i0 A", [
            ("numpy_i0", Role.VERB), ("A", Role.NOUN),
        ])
        self.check_roles("scipy_special_i0 A", [
            ("scipy_special_i0", Role.VERB), ("A", Role.NOUN),
        ])

    def test_i1_is_a_verb_without_an_axis_modifier(self):
        self.assertIn("scipy_special_i1", VERB_WORDS)
        self.assertNotIn("scipy_special_i1", AXIS_VERBS)
        self.check_roles("scipy_special_i1 A", [
            ("scipy_special_i1", Role.VERB), ("A", Role.NOUN),
        ])

    def test_cbrt_is_a_verb_without_an_axis_modifier(self):
        self.assertIn("scipy_special_cbrt", VERB_WORDS)
        self.assertNotIn("scipy_special_cbrt", AXIS_VERBS)
        self.check_roles("scipy_special_cbrt A", [
            ("scipy_special_cbrt", Role.VERB), ("A", Role.NOUN),
        ])

    def test_log1p_is_a_verb_without_an_axis_modifier(self):
        self.assertIn("scipy_special_log1p", VERB_WORDS)
        self.assertNotIn("scipy_special_log1p", AXIS_VERBS)
        self.check_roles("scipy_special_log1p A", [
            ("scipy_special_log1p", Role.VERB), ("A", Role.NOUN),
        ])

    def test_extension_vocabulary_matches_prompt(self):
        vocabulary = json.loads((ROOT / "editors/vscode/vocabulary.json").read_text())
        self.assertEqual(vocabulary, {
            "verbs": sorted(VERB_WORDS), "axisVerbs": sorted(AXIS_VERBS), "modifiers": sorted(MODIFIER_WORDS),
            "grouping": sorted(GROUP_WORDS), "verbSymbols": sorted(VERB_SYMBOLS),
            "modifierSymbols": sorted(MODIFIER_SYMBOLS),
        })

    def test_all_parser_word_aliases_have_a_role(self):
        source = (ROOT / "src/mojj/_syntax.mojo").read_text()
        reserved = set(re.findall(r'word == "([a-z_]+)"', source))
        words = subprocess.run(
            ["pixi", "run", "mojo", "run", "-I", "src", "tests/registered_words.mojo"],
            cwd=ROOT, text=True, capture_output=True, check=True,
        )
        reserved.update(words.stdout.splitlines())
        self.assertSetEqual(VERB_WORDS | MODIFIER_WORDS | GROUP_WORDS, reserved)


class CliTest(unittest.TestCase):
    def test_session(self):
        commands = """v =: 1 2 3 4
snapshot =: v
v =: v + v
sum v
snapshot
A =: (2 2 reshape
    v)
A
(+/"1) A
v =: sqrt _1
v =: (
    3 + )
sum v
unknown
sum =: 9
3 = 3
M =: 2 2 reshape 0.0 2.0 1.0 1.0
M solve 4.0 3.0
diagonal M dot M
M matmul M
"""
        cli = Path(__file__).resolve().parents[1] / "bin" / "mojj"
        result = subprocess.run([cli], input=commands, text=True, capture_output=True, timeout=180)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout.splitlines(), [
            "20", "[1, 2, 3, 4]", "shape [2, 2] [2, 4, 6, 8]", "[6, 14]", "20", "True",
            "[1.0, 2.0]", "[2.0, 3.0]", "shape [2, 2] [2.0, 2.0, 1.0, 3.0]",
        ], result.stderr)
        for message in ("negative", "Mojj syntax", "undefined name: unknown", "reserved or invalid name: sum"):
            self.assertIn(message, result.stderr)

    def test_registered_axis_reductions(self):
        commands = """B =: 2 3 reshape 4 1 2 4 3 2
pick =: numpy_argmax axis 0
pick B
numpy_argmin axis _1 B
numpy_count_nonzero axis 1 B
numpy_any B
numpy_all B
"""
        result = subprocess.run([ROOT / "bin" / "mojj"], input=commands, text=True,
                                capture_output=True, timeout=180)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ["[0, 1, 0]", "[1, 2]", "[3, 3]", "True", "True"])
        phrase = "numpy_argmax axis _1 B"
        explain = subprocess.run([ROOT / "bin" / "mojj", "explain", phrase], text=True,
                                 capture_output=True, check=True)
        self.assertEqual(json.loads(explain.stdout), {
            "source": phrase, "tokens": [["verb", 0, 12], ["conjunction", 13, 17], ["noun", 18, 20], ["noun", 21, 22]],
            "groups": [["derived-verb", 0, 20], ["monad", 0, 22]],
        })

    def test_predicate_composition(self):
        commands = """A =: 2 2 reshape _1 0 2 _3
negative =: numpy_signbit
negative A
numpy_count_nonzero of numpy_signbit A
numpy_any axis 0 of numpy_signbit A
logical =: numpy_logical_not
logical A
numpy_count_nonzero axis 0 of numpy_logical_not A
numpy_any axis _1 of numpy_logical_not A
numpy_logical_not _0. 0. _ __
"""
        result = subprocess.run([ROOT / "bin" / "mojj"], input=commands, text=True,
                                capture_output=True, timeout=180)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), [
            "shape [2, 2] [True, False, False, True]", "2", "[True, True]",
            "shape [2, 2] [False, True, False, False]", "[0, 1]", "[True, False]",
            "[True, True, False, False]",
        ])
        phrase = "numpy_count_nonzero of numpy_signbit A"
        explain = subprocess.run([ROOT / "bin" / "mojj", "explain", phrase], text=True,
                                 capture_output=True, check=True)
        self.assertEqual(json.loads(explain.stdout)["tokens"],
                         [["verb", 0, 19], ["conjunction", 20, 22], ["verb", 23, 36], ["noun", 37, 38]])

    def test_named_verbs(self):
        commands = """avg =: sum divide tally
avg 1 2 3 4 5
avg (i. 0)
mean (i. 0)
sum (i. 0)
avg 9223372036854775807 1
operation =: plus
3 operation 4
saved =: operation
operation =: times
3 saved 4
3 operation 4
avg =: sqrt _1
avg 2 4
avg =: 9
avg
avg =: sum
avg 3 4
sum =: plus
"""
        result = subprocess.run([ROOT / "bin" / "mojj"], input=commands, text=True,
                                capture_output=True, timeout=180)
        self.assertEqual(result.returncode, 1)
        self.assertIn("Int overflow", result.stderr)
        output = result.stdout.splitlines()
        self.assertTrue(all(math.isnan(float(value)) for value in output[1:3]))
        self.assertEqual(output[:1] + output[3:], ["3.0", "0", "7", "7", "12", "3.0", "9", "7"],
                         result.stderr)
        self.assertIn("negative", result.stderr)
        self.assertIn("reserved or invalid name: sum", result.stderr)

    def test_numpy_session(self):
        commands = """A =: 2 3 reshape 1.0 2.0 4.0 3.0 5.0 8.0
offset =: 10.0 20.0 30.0
A numpy_add offset
numpy_diff axis 1 A numpy_add offset
numpy_sum axis 1 numpy_diff axis 1 A numpy_add offset
numpy_sum axis 0 A
numpy_sum A
numpy_diff A
numpy_sum axis 2 A
numpy_sum axis _1 2.0 3.0
axis =: 4.0
1.0 numpy_add axis
numpy_sum axis 1 transpose A
numpy_diff axis 0 reverse A
numpy_diff A numpy_add 1.0
sum A
numpy_mean axis 0 numpy_prod axis _1 A
"""
        result = subprocess.run([ROOT / "bin" / "mojj"], input=commands, text=True, capture_output=True, timeout=180)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertIn("numpy axis out of range", result.stderr)
        self.assertEqual(result.stdout.splitlines(), [
            "shape [2, 3] [11.0, 22.0, 34.0, 13.0, 25.0, 38.0]",
            "shape [2, 2] [11.0, 12.0, 12.0, 13.0]", "[23.0, 25.0]",
            "[4.0, 7.0, 12.0]", "23.0", "shape [2, 2] [1.0, 2.0, 2.0, 3.0]", "5.0", "5.0",
            "[4.0, 7.0, 12.0]", "shape [1, 3] [-2.0, -3.0, -4.0]",
            "shape [2, 2] [1.0, 2.0, 2.0, 3.0]",
            "[4.0, 7.0, 12.0]", "64.0",
        ], result.stderr)


if __name__ == "__main__":
    unittest.main()
