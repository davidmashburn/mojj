"""End-to-end coverage through one real Mojo REPL, including recovery."""
import fcntl
import json
import math
import os
import re
import select
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import patch

if __package__:
    from .cli_process import cli_process, run_cli
else:
    from cli_process import cli_process, run_cli


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "bin"))
from mojj_prompt import AXIS_VERBS, GROUP_WORDS, MODIFIER_SYMBOLS, MODIFIER_WORDS, QUALIFIED_VERBS, VERB_SYMBOLS, VERB_WORDS, Role, completion_words, highlight, highlighted_prompt, with_modifiers
from mojj_frontier import FrontierRules
from mojj_worklist import lower_visit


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
        self.check_roles("sign x", [("sign", Role.VERB), ("x", Role.NOUN)])
        self.check_roles("x times table dz", [
            ("x", Role.NOUN), ("times", Role.VERB), ("table", Role.MODIFIER), ("dz", Role.NOUN),
        ])
        self.check_roles("group v dot w end", [
            ("v", Role.NOUN), ("dot", Role.VERB), ("w", Role.NOUN),
        ])

    def test_authored_modifier_roles(self):
        self.check_roles("modifier twice f is f of f", [
            ("modifier", Role.MODIFIER), ("twice", Role.MODIFIER),
            ("f", Role.VERB), ("f", Role.VERB), ("of", Role.MODIFIER), ("f", Role.VERB),
        ])
        fragments = highlight("step twice samples", {"step": "increment"}, {"twice": "unused"})
        self.assertEqual([(token, Role(style)) for style, token in fragments if style], [
            ("step", Role.VERB), ("twice", Role.MODIFIER), ("samples", Role.NOUN),
        ])
        fragments = highlight("modifier once twice is twice", {}, {"twice": "unused"})
        self.assertEqual([(token, Role(style)) for style, token in fragments if style], [
            ("modifier", Role.MODIFIER), ("once", Role.MODIFIER),
            ("twice", Role.VERB), ("twice", Role.VERB),
        ])

    def test_only_used_modifier_declarations_are_supplied(self):
        twice = "modifier twice f is f of f"
        neighbors = "modifier betweenNeighbors f is behead f curtail"
        modifiers = {"twice": twice, "betweenNeighbors": neighbors}
        self.assertEqual(with_modifiers("increment 2", modifiers), "increment 2")
        self.assertEqual(with_modifiers("sum twice_values", modifiers), "sum twice_values")
        self.assertEqual(with_modifiers("increment twice 2", modifiers), twice + "\nincrement twice 2")
        phrase = "minus betweenNeighbors of increment twice samples"
        self.assertEqual(with_modifiers(phrase, modifiers), twice + "\n" + neighbors + "\n" + phrase)

    def test_numpy_words(self):
        self.check_roles("numpy.sum axis _1 X numpy.add axis_data", [
            ("numpy.sum", Role.VERB), ("axis", Role.MODIFIER), ("_1", Role.NOUN),
            ("X", Role.NOUN), ("numpy.add", Role.VERB), ("axis_data", Role.NOUN),
        ])

    def test_qualified_scientific_words(self):
        self.check_roles("numpy.sum axis 0 scipy.special.entr A", [
            ("numpy.sum", Role.VERB), ("axis", Role.MODIFIER), ("0", Role.NOUN),
            ("scipy.special.entr", Role.VERB), ("A", Role.NOUN),
        ])
        self.assertEqual(completion_words("numpy.s"), sorted(w for w in QUALIFIED_VERBS if w.startswith("numpy.s")))
        self.assertEqual(completion_words("scipy.special."), sorted(w for w in QUALIFIED_VERBS if w.startswith("scipy.special.")))
        self.assertEqual(completion_words("scipy.special.en"), ["scipy.special.entr"])
        self.assertEqual(completion_words("scipy.special.log."), [])
        self.assertTrue(all(not word.startswith(("numpy", "scipy")) for word in completion_words("")))

    def test_prompt_completion_replaces_qualified_prefixes(self):
        try:
            from prompt_toolkit.completion import CompleteEvent
            from prompt_toolkit.document import Document
        except ImportError:
            self.skipTest("prompt_toolkit is optional")
        with patch("prompt_toolkit.PromptSession") as session, patch("prompt_toolkit.print_formatted_text"):
            highlighted_prompt({}, {})
        completer = session.call_args.kwargs["completer"]
        for prefix, expected in (("numpy.su", "numpy.sum"), ("scipy.special.en", "scipy.special.entr")):
            source = "(" + prefix
            matches = list(completer.get_completions(Document(source), CompleteEvent()))
            completion, = [match for match in matches if match.text == expected]
            self.assertEqual(source[:len(source) + completion.start_position] + completion.text,
                             "(" + expected)

    def test_retired_words_are_local_names(self):
        self.check_roles("numpy_sum scipy_special_entr", [
            ("numpy_sum", Role.NOUN), ("scipy_special_entr", Role.NOUN),
        ])
        self.assertEqual(completion_words("numpy_s"), [])
        self.assertEqual(completion_words("scipy_special_"), [])
        self.assertEqual(completion_words("numpy_s", {"numpy_sum": "increment"}), ["numpy_sum"])

    def test_predicates(self):
        for word in ("numpy.isposinf", "numpy.isneginf", "numpy.logical_not"):
            self.check_roles(f"{word} A", [(word, Role.VERB), ("A", Role.NOUN)])
            self.assertNotIn(word, AXIS_VERBS)
        self.check_roles("numpy.count_nonzero of numpy.signbit samples", [
            ("numpy.count_nonzero", Role.VERB), ("of", Role.MODIFIER),
            ("numpy.signbit", Role.VERB), ("samples", Role.NOUN),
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
        self.assertIn("scipy.special.logit", VERB_WORDS)
        self.assertNotIn("scipy.special.logit", AXIS_VERBS)
        self.check_roles("scipy.special.logit A", [
            ("scipy.special.logit", Role.VERB), ("A", Role.NOUN),
        ])

    def test_i0e_is_a_verb_without_an_axis_modifier(self):
        self.assertIn("scipy.special.i0e", VERB_WORDS)
        self.assertNotIn("scipy.special.i0e", AXIS_VERBS)
        self.check_roles("scipy.special.i0e A", [
            ("scipy.special.i0e", Role.VERB), ("A", Role.NOUN),
        ])

    def test_i1e_is_a_verb_without_an_axis_modifier(self):
        self.assertIn("scipy.special.i1e", VERB_WORDS)
        self.assertNotIn("scipy.special.i1e", AXIS_VERBS)
        self.check_roles("scipy.special.i1e A", [
            ("scipy.special.i1e", Role.VERB), ("A", Role.NOUN),
        ])

    def test_i0_is_a_verb_without_an_axis_modifier(self):
        self.assertIn("numpy.i0", VERB_WORDS)
        self.assertIn("scipy.special.i0", VERB_WORDS)
        self.assertNotIn("numpy.i0", AXIS_VERBS)
        self.assertNotIn("scipy.special.i0", AXIS_VERBS)
        self.check_roles("numpy.i0 A", [
            ("numpy.i0", Role.VERB), ("A", Role.NOUN),
        ])
        self.check_roles("scipy.special.i0 A", [
            ("scipy.special.i0", Role.VERB), ("A", Role.NOUN),
        ])

    def test_i1_is_a_verb_without_an_axis_modifier(self):
        self.assertIn("scipy.special.i1", VERB_WORDS)
        self.assertNotIn("scipy.special.i1", AXIS_VERBS)
        self.check_roles("scipy.special.i1 A", [
            ("scipy.special.i1", Role.VERB), ("A", Role.NOUN),
        ])

    def test_cbrt_is_a_verb_without_an_axis_modifier(self):
        self.assertIn("scipy.special.cbrt", VERB_WORDS)
        self.assertNotIn("scipy.special.cbrt", AXIS_VERBS)
        self.check_roles("scipy.special.cbrt A", [
            ("scipy.special.cbrt", Role.VERB), ("A", Role.NOUN),
        ])

    def test_log1p_is_a_verb_without_an_axis_modifier(self):
        self.assertIn("scipy.special.log1p", VERB_WORDS)
        self.assertNotIn("scipy.special.log1p", AXIS_VERBS)
        self.check_roles("scipy.special.log1p A", [
            ("scipy.special.log1p", Role.VERB), ("A", Role.NOUN),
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
        reserved = {word for word in re.findall(r'word == "([a-z_]+)"', source)
                    if not word.startswith(("numpy_", "scipy_"))}
        words = run_cli(
            ["pixi", "run", "mojo", "run", "-I", "src", "tests/registered_words.mojo"],
            cwd=ROOT, check=True,
        )
        reserved.update(words.stdout.splitlines())
        self.assertSetEqual(VERB_WORDS | MODIFIER_WORDS | GROUP_WORDS, reserved)


class CliTest(unittest.TestCase):
    def test_retired_library_names_are_available_to_authors(self):
        program = """numpy_sum is 9
numpy_sum
scipy_special_entr is increment
scipy_special_entr 2
modifier numpy_square f is f of f
increment numpy_square 3
numpy.sum 1.0 2.0 3.0
"""
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "retired-names.mojj"
            path.write_text(program)
            result = run_cli([ROOT / "bin/mojj", "run", path], timeout=600)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ["9", "3", "5", "6.0"])

    def test_xor_with_imported_layers(self):
        path = ROOT / "examples/algorithms/xor/xor.mojj"
        result = run_cli([ROOT / "bin/mojj", "run", path], timeout=240)
        self.assertEqual(result.returncode, 0, result.stderr)
        scores, labels, slope = result.stdout.splitlines()
        self.assertEqual([score > 0 for score in json.loads(scores)], [False, True, True, False])
        self.assertEqual(labels, "[False, True, True, False]")
        self.assertEqual(float(slope), 1.0)

    def test_native_modifier_program(self):
        program = (ROOT / "examples/algorithms/neighbor-measures.mojj").read_text()
        extra = """modifier twice f is f of f
increment twice 3
grow is increment twice
grow twice 3
increment twice twice 3
samples is 5
samples
"""
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "modifiers.mojj"
            path.write_text(program + "\n" + extra)
            result = run_cli([ROOT / "bin/mojj", "run", path], timeout=240)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ["[3.0, -2.0, 4.0]", "9.0", "9.5", "5", "7", "7", "5"])

    def test_modifier_declaration_validation_and_recovery(self):
        commands = """modifier broken f is f of
broken is 7
broken
modifier captured f is f of missing
captured is 8
captured
modifier ignored f is identity
ignored is 9
ignored
modifier twice f is f of f
modifier twice f is f
twice is 9
3 twice
increment twice 3
bound is 6
modifier bound f is f
bound
named is increment
modifier named f is f
named 1
chosen is oldest among lowest
modifier chosen f is f
(0 1) chosen (8 2)
modifier plus f is f
3 plus 4
"""
        result = run_cli([ROOT / "bin/mojj"], input=commands, timeout=240)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ["7", "8", "9", "5", "6", "2", "1", "7"], result.stderr)
        self.assertIn("Mojj syntax", result.stderr)
        for message in ("unknown or captured name 'missing'", "modifier body must use its verb parameter",
                        "authored modifier requires a verb operand", "modifier name collides"):
            self.assertIn(message, result.stderr)
        for message in ("name already bound: twice", "name already bound as modifier: twice",
                        "name already bound: bound", "name already bound: named", "name already bound: chosen"):
            self.assertIn(message, result.stderr)

    def test_modifiers_in_frontier_and_visit_operands(self):
        commands = """modifier twice f is f of f
chosen is oldest among lowest
(increment twice 0 1) chosen (4 2 3 1)
levels is 2 1
seeds is 0
order is iota 0
visit site from seeds by levels
    order is order append increment twice site
order
visit twice from seeds by levels
    enqueue iota 0
increment twice 3
"""
        result = run_cli([ROOT / "bin/mojj"], input=commands, timeout=240)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ["3", "[2]", "5"], result.stderr)
        self.assertIn("visit bindings cannot replace modifiers", result.stderr)

    def test_visit_statement_errors(self):
        header = "visit site from seeds by levels"
        for body, diagnostic in [
            ([], "indented body"),
            (["  enqueue site"], "four spaces"),
            (["    site =: 5"], "current site"),
            (["    sum site"], "noun assignment or enqueue"),
            (["    enqueue"], "noun assignment or enqueue"),
            (["    current =: 0"], "noun names"),
        ]:
            with self.subTest(body=body), self.assertRaisesRegex(ValueError, diagnostic):
                lower_visit(header, body, {"current": "tally"})
        with self.assertRaisesRegex(ValueError, "cannot replace modifiers"):
            lower_visit(header, ["    twice is 0"], {}, {"twice": "modifier twice f is f of f"})

    def test_standalone_watershed(self):
        program = (ROOT / "examples/algorithms/watershed.mojj").read_text()
        result = run_cli([ROOT / "bin" / "mojj"], input=program, timeout=180)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ["shape [1, 4] [7, 7, 7, 3]"])

    def test_footprint_watershed(self):
        program = (ROOT / "examples/algorithms/footprint-watershed.mojj").read_text()
        variations = """
0 fresh markers
surface is 1 4 reshape 1 0 0 1
markers is 1 4 reshape 7 0 0 3
surface watershed markers
top is oldest among highest
near is unmarked neighbors of top under footprint
spread is label near from top and enqueue near
ridges is spread until frontier empty
surface ridges markers
footprint is 1 3 reshape 1 0 0
surface watershed markers
markers
waiting is 2 1 0
levels is 9 1 1
waiting chosen levels
waiting top levels
"""
        run = run_cli([ROOT / "bin/mojj"], input=program + variations, timeout=240)
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(run.stdout.splitlines(), [
            "shape [4, 5] [7, 7, 7, 7, 3, 7, 7, 7, 3, 3, 7, 7, 9, 3, 3, 7, 9, 9, 9, 3]",
            "[1, 5]", "shape [1, 4] [7, 7, 7, 3]", "shape [1, 4] [7, 7, 3, 3]",
            "shape [1, 4] [7, 3, 3, 3]", "shape [1, 4] [7, 0, 0, 3]", "2", "0",
        ])

    def test_frontier_composition_errors(self):
        rules = FrontierRules()
        rules.define("first", "oldest among lowest")
        rules.define("last", "oldest among highest")
        rules.define("near", "unmarked neighbors of first under mask")
        for phrase, message in [
            ("label near from last and enqueue near", "same neighbors"),
            ("label near from first and enqueue other", "same neighbors"),
            ("near until frontier empty", "visit rule"),
            ("unmarked neighbors of missing under mask", "choice rule"),
        ]:
            with self.subTest(phrase=phrase), self.assertRaisesRegex(ValueError, message):
                rules.parse(phrase)

    def test_worklist_program(self):
        watershed = ROOT / "examples/algorithms/worklist-watershed.mojj"
        # The second block uses the same scheduler without an image or labels.
        extra = """levels =: 2 1 1
starts =: 0
more =: 2 1 2
order =: iota 0
record =: append
visit task from starts by levels
    order =: order record task
    enqueue more
    more =: iota 0
order
"""
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "program.mojj"
            path.write_text(watershed.read_text() + "\n" + extra)
            run = run_cli([ROOT / "bin/mojj", "run", path], timeout=240)
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(run.stdout.splitlines(), [
            "shape [4, 5] [7, 7, 7, 7, 3, 7, 7, 7, 3, 3, 7, 7, 9, 3, 3, 7, 9, 9, 9, 3]",
            "[0, 2, 1]",
        ])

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
        result = run_cli([cli], input=commands, timeout=180)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout.splitlines(), [
            "20", "[1, 2, 3, 4]", "shape [2, 2] [2, 4, 6, 8]", "[6, 14]", "20", "True",
            "[1.0, 2.0]", "[2.0, 3.0]", "shape [2, 2] [2.0, 2.0, 1.0, 3.0]",
        ], result.stderr)
        for message in ("negative", "Mojj syntax", "undefined name: unknown", "reserved or invalid name: sum"):
            self.assertIn(message, result.stderr)

    def test_registered_axis_reductions(self):
        commands = """B =: 2 3 reshape 4 1 2 4 3 2
pick =: numpy.argmax axis 0
pick B
numpy.argmin axis _1 B
numpy.count_nonzero axis 1 B
numpy.any B
numpy.all B
"""
        result = run_cli([ROOT / "bin" / "mojj"], input=commands, timeout=180)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ["[0, 1, 0]", "[1, 2]", "[3, 3]", "True", "True"])
        phrase = "numpy.argmax axis _1 B"
        explain = run_cli([ROOT / "bin" / "mojj", "explain", phrase], check=True)
        self.assertEqual(json.loads(explain.stdout), {
            "source": phrase, "tokens": [["verb", 0, 12], ["conjunction", 13, 17], ["noun", 18, 20], ["noun", 21, 22]],
            "groups": [["derived-verb", 0, 20], ["monad", 0, 22]],
        })

    def test_predicate_composition(self):
        commands = """A =: 2 2 reshape _1 0 2 _3
negative =: numpy.signbit
negative A
numpy.count_nonzero of numpy.signbit A
numpy.any axis 0 of numpy.signbit A
logical =: numpy.logical_not
logical A
numpy.count_nonzero axis 0 of numpy.logical_not A
numpy.any axis _1 of numpy.logical_not A
numpy.logical_not _0. 0. _ __
"""
        result = run_cli([ROOT / "bin" / "mojj"], input=commands, timeout=180)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), [
            "shape [2, 2] [True, False, False, True]", "2", "[True, True]",
            "shape [2, 2] [False, True, False, False]", "[0, 1]", "[True, False]",
            "[True, True, False, False]",
        ])
        phrase = "numpy.count_nonzero of numpy.signbit A"
        explain = run_cli([ROOT / "bin" / "mojj", "explain", phrase], check=True)
        self.assertEqual(json.loads(explain.stdout)["tokens"],
                         [["verb", 0, 19], ["conjunction", 20, 22], ["verb", 23, 36], ["noun", 37, 38]])

    def test_argument_roles(self):
        commands = """sign =: 17
times _5
sign _5
* _5
sq =: square
1 sq 1
nand 5
1 nand 1
(times square) 3
(double times square) 3
"""
        result = run_cli([ROOT / "bin" / "mojj"], input=commands, timeout=180)
        self.assertEqual(result.returncode, 1)
        self.assertIn("reserved or invalid name: sign", result.stderr)
        self.assertIn("'square' takes one argument", result.stderr)
        self.assertIn("'nand' takes two arguments", result.stderr)
        self.assertEqual(result.stdout.splitlines(), ["-5", "-1", "-1", "False", "27", "54"],
                         result.stderr)

    def test_named_square_fold(self):
        commands = """energy is sum of (times reflex)
twiceEnergy is double of energy
twiceEnergy 2.0 _3.0
energy is sum of (plus reflex)
energy 2.0 _3.0
twiceEnergy 1.0 4.0
"""
        result = run_cli([ROOT / "bin" / "mojj"], input=commands, timeout=180)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ["26.0", "-2.0", "34.0"])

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
        result = run_cli([ROOT / "bin" / "mojj"], input=commands, timeout=180)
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
A numpy.add offset
numpy.diff axis 1 A numpy.add offset
numpy.sum axis 1 numpy.diff axis 1 A numpy.add offset
numpy.sum axis 0 A
numpy.sum A
numpy.diff A
numpy.sum axis 2 A
numpy.sum axis _1 2.0 3.0
axis =: 4.0
1.0 numpy.add axis
numpy.sum axis 1 transpose A
numpy.diff axis 0 reverse A
numpy.diff A numpy.add 1.0
sum A
numpy.mean axis 0 numpy.prod axis _1 A
"""
        result = run_cli([ROOT / "bin" / "mojj"], input=commands, timeout=180)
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


class CliProcessTest(unittest.TestCase):
    def child_command(self):
        directory = self.enterContext(tempfile.TemporaryDirectory())
        lock_path = Path(directory) / "child.lock"
        child = """
import fcntl, os, sys, time
with open(sys.argv[1], "w") as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    lock.write(str(os.getpid()))
    lock.flush()
    print("ready", flush=True)
    time.sleep(60)
"""
        parent = """
import subprocess, sys, time
subprocess.Popen([sys.executable, "-c", sys.argv[1], sys.argv[2]])
time.sleep(2)
"""
        command = [sys.executable, "-c", parent, child, str(lock_path)]
        original_popen = subprocess.Popen

        def locked():
            if not lock_path.exists():
                return False
            with lock_path.open() as lock:
                try:
                    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                except BlockingIOError:
                    return True
            return False

        def start(*args, **kwargs):
            process = original_popen(*args, **kwargs)

            def cleanup():
                # Clean only this fixture's processes, including on regression failure.
                if locked():
                    try:
                        os.kill(int(lock_path.read_text()), signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                if process.poll() is None:
                    process.kill()
                process.communicate(timeout=5)

            self.addCleanup(cleanup)
            self.assertTrue(select.select([process.stdout], [], [], 10)[0], "child did not start")
            self.assertEqual(process.stdout.readline(), "ready\n")
            return process

        # Start the timeout only after the real descendant holds its lock.
        self.enterContext(patch.object(subprocess, "Popen", side_effect=start))
        return command, locked

    def assert_stopped(self, locked):
        # Group signaling and a descendant's final resource release are asynchronous.
        deadline = time.monotonic() + 2
        while locked() and time.monotonic() < deadline:
            time.sleep(0.01)
        self.assertFalse(locked(), "failed CLI left its descendant running")

    def test_timeout_stops_descendants(self):
        command, locked = self.child_command()
        with self.assertRaises(subprocess.TimeoutExpired):
            run_cli(command, timeout=0.05)
        self.assert_stopped(locked)

    def test_interactive_timeout_stops_descendants(self):
        command, locked = self.child_command()
        with self.assertRaises(subprocess.TimeoutExpired):
            with cli_process(command, text=True, stdout=subprocess.PIPE) as process:
                process.communicate(timeout=0.05)
        self.assert_stopped(locked)

    def test_interactive_assertion_stops_descendants(self):
        command, locked = self.child_command()
        with self.assertRaisesRegex(AssertionError, "CLI did not respond"):
            with cli_process(command, text=True, stdout=subprocess.PIPE):
                raise AssertionError("CLI did not respond")
        self.assert_stopped(locked)

    def test_result_preserves_input_output_and_returncode(self):
        result = run_cli(
            [sys.executable, "-c", "import sys; print(sys.stdin.read().upper()); "
             "print('diagnostic', file=sys.stderr); sys.exit(3)"],
            input="phrase", timeout=5,
        )
        self.assertEqual(result.returncode, 3)
        self.assertEqual(result.stdout, "PHRASE\n")
        self.assertEqual(result.stderr, "diagnostic\n")

    def test_check_preserves_failure_output(self):
        with self.assertRaises(subprocess.CalledProcessError) as failure:
            run_cli(
                [sys.executable, "-c", "import sys; print('output'); "
                 "print('diagnostic', file=sys.stderr); sys.exit(3)"],
                check=True, timeout=5,
            )
        self.assertEqual(failure.exception.returncode, 3)
        self.assertEqual(failure.exception.stdout, "output\n")
        self.assertEqual(failure.exception.stderr, "diagnostic\n")


if __name__ == "__main__":
    unittest.main()
