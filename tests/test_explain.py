"""Check written source ranges through the same CLI used by the editor."""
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


class ExplainTest(unittest.TestCase):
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
        with patch.object(sys, "path", [str(CLI.parent), *sys.path]):
            parser = runpy.run_path(str(CLI))["explain_parser"]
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
