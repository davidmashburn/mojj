"""File modules through the shipped CLI and its persistent Mojo session."""
import io
import json
import runpy
import select
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import Mock, patch

if __package__:
    from .cli_process import cli_process, run_cli
else:
    from cli_process import cli_process, run_cli


ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "bin/mojj"
sys.path.insert(0, str(ROOT / "bin"))
from mojj_modules import BindingKind, Modules


class ModuleStateTest(unittest.TestCase):
    def test_body_inspection_follows_saved_verb_without_evaluating_it(self):
        submit = runpy.run_path(str(CLI))["submit"]
        modules = Modules(ROOT)
        with patch.dict(submit.__globals__, checked_verb=Mock(return_value=True)):
            submit(None, "items is tally", modules, modules.main)
            submit(None, "saved is items", modules, modules.main)
            submit(None, "items is curtail", modules, modules.main)
        output = io.StringIO()
        with redirect_stdout(output):
            submit(None, ":explain --body saved", modules, modules.main)
        self.assertIn("  tally is head of (append bind 1) of shape\n", output.getvalue())
        self.assertNotIn("curtail", output.getvalue())
        with self.assertRaisesRegex(ValueError, "expected a phrase after --body"):
            submit(None, ":explain --body", modules, modules.main)

    def test_definition_view_reads_saved_source_after_rebinding(self):
        submit = runpy.run_path(str(CLI))["submit"]
        modules = Modules(ROOT)
        scope = modules.main
        with patch.dict(submit.__globals__, checked_verb=Mock(return_value=True)):
            submit(None, "helper is times reflex", modules, scope)
            submit(None, "energy is sum of helper", modules, scope)
            submit(None, "helper is plus reflex", modules, scope)
        output = io.StringIO()
        with redirect_stdout(output):
            submit(None, ":explain --definition energy", modules, scope)
        self.assertEqual(output.getvalue(), "energy is sum of helper\n"
                         "  bound as sum of (times reflex)\n")
        with patch.dict(submit.__globals__, exchange=Mock(side_effect=ValueError("invalid")),
                        checked_verb=Mock(return_value=False)):
            with self.assertRaisesRegex(ValueError, "invalid"):
                submit(None, "energy is plus of", modules, scope)
        self.assertIn("times reflex", modules.definition("energy", scope))
        with patch.dict(submit.__globals__, exchange=Mock(return_value=[])):
            submit(None, "energy is 2 3", modules, scope)
        with self.assertRaisesRegex(ValueError, "no authored verb definition"):
            modules.definition("energy", scope)

    def test_definition_view_requires_one_authored_verb(self):
        submit = runpy.run_path(str(CLI))["submit"]
        modules = Modules(ROOT)
        for argument in ("", "sum of square", "--folds energy", "energy plus"):
            with self.subTest(argument=argument), self.assertRaisesRegex(ValueError, "expected a verb name"):
                submit(None, ":explain --definition " + argument, modules, modules.main)
        for argument in ("square", "missing", "numpy.sum"):
            with self.subTest(argument=argument), self.assertRaisesRegex(ValueError, "no authored verb definition"):
                submit(None, ":explain --definition " + argument, modules, modules.main)
        for kind in (BindingKind.NOUN, BindingKind.MODIFIER, BindingKind.FRONTIER):
            modules.bind(modules.main, "other", kind)
            with self.subTest(kind=kind), self.assertRaisesRegex(ValueError, "no authored verb definition"):
                submit(None, ":explain --definition other", modules, modules.main)
        with self.assertRaisesRegex(ValueError, "session commands are unavailable in a module"):
            submit(None, ":explain --definition energy", modules, modules.main, show=False)

    def test_builtin_definition_view_uses_native_metadata(self):
        submit = runpy.run_path(str(CLI))["submit"]
        modules = Modules(ROOT)
        expected = {
            "sum": "plus insert", "mean": "sum divide #",
            "sin": "1 bind circle", "cos": "2 bind circle", "dot": "sum . *",
        }
        output = io.StringIO()
        with redirect_stdout(output):
            for word in expected:
                submit(None, ":explain --definition " + word, modules, modules.main)
        self.assertEqual(output.getvalue().splitlines(),
                         [f"{word} is {phrase}" for word, phrase in expected.items()])

    def test_builtin_lookup_does_not_override_binding_ownership(self):
        modules = Modules(ROOT)
        lookup = Mock(return_value="plus insert")
        modules.bind(modules.main, "sum", BindingKind.NOUN)
        with self.assertRaisesRegex(ValueError, "no authored verb definition"):
            modules.definition("sum", modules.main, lookup)
        for word in ("missing", "numpy.sum"):
            with self.assertRaisesRegex(ValueError, "no authored verb definition"):
                modules.definition(word, modules.main, lookup)
        lookup.assert_not_called()

    def test_parser_can_confirm_a_definition_without_a_repl_cell(self):
        submit = runpy.run_path(str(CLI))["submit"]
        modules = Modules(ROOT)
        scope = modules.main
        exchange = Mock(side_effect=AssertionError("unexpected REPL cell"))
        with patch.dict(submit.__globals__, exchange=exchange):
            submit(None, "helper is times reflex", modules, scope)
            submit(None, "energy is sum of helper", modules, scope)
            submit(None, "helper is plus reflex", modules, scope)
        self.assertEqual(scope.verbs, {"helper": "plus reflex", "energy": "sum of (times reflex)"})
        self.assertEqual(scope.bindings["energy"].kind, BindingKind.VERB)

    def test_unconfirmed_assignments_still_use_the_repl(self):
        cli = runpy.run_path(str(CLI))
        submit = cli["submit"]
        modules = Modules(ROOT)
        scope = modules.main
        exchange = Mock(side_effect=ValueError("original diagnostic"))
        with patch.dict(submit.__globals__, exchange=exchange):
            for sentence in ("sum is plus", "v is plus of", "v is plus bind offset"):
                with self.subTest(sentence=sentence), self.assertRaisesRegex(ValueError, "original diagnostic"):
                    submit(None, sentence, modules, scope)
                self.assertIn("assign_phrase", exchange.call_args.args[1])
            self.assertEqual(scope.bindings, {})
            with patch.dict(submit.__globals__, run_explanation=Mock(side_effect=OSError)):
                exchange.side_effect = None
                exchange.return_value = [cli["VERB"]]
                submit(None, "v is plus", modules, scope)
                self.assertIn("assign_phrase", exchange.call_args.args[1])
                self.assertEqual(scope.verbs["v"], "plus")

    def test_compiled_evaluation_uses_resolved_source_and_current_visibility(self):
        cli = runpy.run_path(str(CLI))
        modules = Modules(ROOT)
        submit = cli["submit"]
        proc = Mock()

        def send(sentence, *lines, show=True):
            proc.stdin = io.StringIO()
            proc.stdout = iter([*lines, cli["DONE"]])
            submit(proc, sentence, modules, modules.main, show=show)
            return proc.stdin.getvalue()

        with self.assertRaisesRegex(ValueError, "invalid"):
            send("sum plus", "constraint failed: invalid")
        self.assertEqual(modules.evaluations, {})
        with self.assertRaisesRegex(ValueError, "missing"):
            send("square data", cli["ERROR"] + "missing", cli["OK"], show=False)
        self.assertEqual(set(modules.evaluations), {"square data"})
        cached = modules.evaluations["square data"]
        self.assertIn(cached + "(env, True)", send("square data", cli["OK"]))
        self.assertNotIn("evaluate[", send("square data", cli["OK"], show=False))
        with patch.dict(submit.__globals__, checked_verb=Mock(return_value=True)):
            send("f is double")
            send("f data", cli["OK"])
            send("f is square")
            send("f data", cli["OK"])
        self.assertEqual(set(modules.evaluations), {"square data", "(double) data", "(square) data"})
        self.assertEqual(Modules(ROOT).evaluations, {})

    def test_noun_replacement_and_grouped_emission_keep_the_original_cell(self):
        cli = runpy.run_path(str(CLI))
        submit = cli["submit"]
        modules = Modules(ROOT)
        scope = modules.main
        exchange = Mock(side_effect=[[], [cli["VERB"]]])
        emit = Mock(return_value=[cli["VERB"]])
        checker = Mock(side_effect=AssertionError("unexpected parser process"))
        with patch.dict(submit.__globals__, exchange=exchange, run_explanation=checker):
            submit(None, "v is 2 3", modules, scope)
            self.assertEqual(scope.bindings["v"].kind, BindingKind.NOUN)
            submit(None, "v is square", modules, scope)
            self.assertIn("assign_phrase", exchange.call_args.args[1])
            submit(None, "u is double", modules, scope, emit=emit)
        self.assertEqual(scope.verbs, {"v": "square", "u": "double"})
        self.assertEqual(scope.bindings["v"].definition.authored, "square")
        self.assertEqual(scope.bindings["u"].definition.resolved, "double")
        self.assertIn("assign_phrase", emit.call_args.args[0])
        self.assertEqual(emit.call_args.args[1], "double")

    def test_failed_scope_cleanup_preserves_initialized_dependencies(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "failed.mojj").write_text("")
            (root / "dependency.mojj").write_text("")
            modules = Modules(root)
            disposed = []

            def discard(scope):
                disposed.extend(scope.names.values())
                modules.discard(scope)

            def execute(source, scope):
                if Path(source.name).stem == "dependency":
                    modules.bind(scope, "value", BindingKind.NOUN)
                    return
                modules.import_into("dependency", scope, execute, discard)
                modules.bind(scope, "value", BindingKind.NOUN)
                modules.bind(scope, "verb", BindingKind.VERB, "square")
                modifier = modules.name(scope, "twice")
                modules.modifiers[modifier] = "modifier " + modifier + " f is f of f"
                modules.bind(scope, "twice", BindingKind.MODIFIER)
                choice = modules.name(scope, "chosen")
                modules.frontier.define(choice, "oldest among lowest")
                modules.bind(scope, "chosen", BindingKind.FRONTIER)
                modules.name(scope, "partialVisitBinding")
                raise ValueError("initializer failed")

            with self.assertRaisesRegex(ValueError, "initializer failed"):
                modules.import_into("failed", modules.main, execute, discard)
            self.assertEqual(len(disposed), 5)
            self.assertFalse(modules.main.imports)
            self.assertEqual(set(modules.loaded), {"dependency"})
            self.assertEqual(modules.used_names, set(modules.loaded["dependency"].names.values()))
            for registry in (modules.verbs, modules.modifiers, modules.frontier.rules):
                self.assertFalse(registry)


class ModuleTest(unittest.TestCase):
    def run_program(self, directory, program, *options, stdin=False, timeout=240):
        if stdin:
            return run_cli([CLI, *options], input=program, cwd=directory,
                           timeout=timeout)
        path = Path(directory) / "main.mojj"
        path.write_text(program)
        return run_cli([CLI, "run", path, *options], cwd=ROOT, timeout=timeout)

    def test_compiled_evaluation_recovers_and_reads_current_bindings(self):
        program = """energy is sum of square
energy data
data is 3 4
energy data
saved is energy
data is 5 12
energy data
energy is sum of double
energy data
saved data
"""
        with tempfile.TemporaryDirectory() as directory:
            result = self.run_program(directory, program)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(result.stdout.splitlines(), ["25", "169", "34", "169"])
        self.assertIn("undefined name: data", result.stderr)

    def test_declarative_measures(self):
        result = run_cli(
            [CLI, "run", ROOT / "examples/declarative/readings.mojj"],
            cwd=ROOT, timeout=240,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), [
            "6.0", "2.0", "[1.0, 4.0, 9.0]", "[2.0, 4.0, 6.0]",
            "14.0", "2.160246899469287", "[-1.0, 0.0, 1.0]",
            "2.0", "0.6666666666666666", "2.0", "0.6666666666666666",
        ])

    def test_definition_view_imports_and_lexical_rebinding(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "stats.mojj").write_text("helper is times reflex\n"
                                            "energy is sum of helper\n"
                                            "helper is plus reflex\n"
                                            "modifier twice f is f of f\n"
                                            "fourSteps is increment twice twice\n")
            result = self.run_program(directory, """helper is increment
import stats
measure is stats.energy
:explain --definition stats.energy
:explain --definition stats.helper
:explain --definition measure
measure 1 2 3
stats.energy 1 2 3
:explain --definition stats.fourSteps
stats.fourSteps 2
""")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines()[:8], [
            "stats.energy is sum of helper",
            "  bound as sum of (times reflex)",
            "stats.helper is plus reflex",
            "  bound as plus reflex",
            "measure is stats.energy",
            "  bound as sum of (times reflex)",
            "14", "14",
        ])
        self.assertIn("stats.fourSteps is increment twice twice", result.stdout)
        self.assertIn("modifier stats.twice f is f of f", result.stdout)
        self.assertEqual(result.stdout.splitlines()[-1], "6")

    def test_recipe_uses_the_bound_definition(self):
        with tempfile.TemporaryDirectory() as directory:
            (Path(directory) / "stats.mojj").write_text("finite is numpy.isinf nor numpy.isnan\n")
            result = self.run_program(directory, """import stats
measure is stats.finite
:explain --recipe measure
measure is numpy.isinf and numpy.signbit
:explain --recipe measure
:explain --recipe stats.finite
:explain --recipes reverse of measure of stats.finite
""")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual([line for line in result.stdout.splitlines() if line.endswith(" can evaluate")], [
            "numpy.isfinite can evaluate",
            "numpy.isneginf can evaluate",
            "numpy.isfinite can evaluate",
            "numpy.isneginf can evaluate",
            "numpy.isfinite can evaluate",
        ])

    def test_explain_fold_uses_the_bound_definition(self):
        with tempfile.TemporaryDirectory() as directory:
            (Path(directory) / "stats.mojj").write_text("energy is sum of (times reflex)\n")
            result = self.run_program(directory, """import stats
measure is stats.energy
:explain --folds measure
measure is sum of (plus reflex)
:explain --folds measure
:explain --folds stats.energy
""")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual([line.strip() for line in result.stdout.splitlines()
                          if "Map each value" in line], [
            "Map each value with square (value * value).",
            "Map each value with double (value + value).",
            "Map each value with square (value * value).",
        ])

    def test_scientific_words_in_main_imported_modules_and_stdin(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "stats.mojj").write_text("""numpy is 7
scipy is 8
axis is 9
numpy_sum is 10
scipy_special_entr is increment
modifier numpy_square f is f of f
columnSums is numpy.sum axis 0
entropyTerms is numpy.sum of scipy.special.entr
""")
            program = """numpy is 99
scipy is 88
axis is 12
import stats
A is 2 3 reshape 1.0 2.0 3.0 4.0 5.0 6.0
numpy.sum axis 0 A
stats.columnSums A
numpy
scipy
stats.numpy
P is 0.125 0.25 0.625
entropyTerms is numpy.sum of scipy.special.entr
entropyTerms P
stats.entropyTerms P
(numpy.sum of scipy.special.entr) P
:explain stats.entropyTerms
stats.numpy_sum
stats.scipy_special_entr 2
increment stats.numpy_square 3
numpy.sum A
"""
            for stdin in (False, True):
                with self.subTest(stdin=stdin):
                    result = self.run_program(directory, program, stdin=stdin, timeout=600)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    lines = result.stdout.splitlines()
                    self.assertEqual(lines[:5], ["[5.0, 7.0, 9.0]", "[5.0, 7.0, 9.0]", "99", "88", "7"])
                    self.assertEqual(lines[5], lines[6])
                    self.assertEqual(lines[6], lines[7])
                    explanation = json.loads(lines[8])
                    source = explanation["source"]
                    self.assertEqual(source, "numpy.sum of scipy.special.entr")
                    self.assertEqual([(role, source[start:end]) for role, start, end in explanation["tokens"]], [
                        ("verb", "numpy.sum"), ("conjunction", "of"), ("verb", "scipy.special.entr"),
                    ])
                    self.assertEqual(lines[9:], ["10", "3", "5", "21.0"])

    def test_scientific_paths_fail_exactly_and_recover(self):
        program = """numpy.sum is square
scipy.special.entr =: square
numpy.missing 1.0
numpy.sum.extra 1.0
scipy.special.log.expit 1.0
import numpy
import scipy
numpy is 9
numpy.sum 1.0 2.0 3.0
numpy
"""
        with tempfile.TemporaryDirectory() as directory:
            result = self.run_program(directory, program, timeout=600)
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ["6.0", "9"])
        for name in ("numpy.sum", "scipy.special.entr"):
            self.assertIn("qualified definitions are reserved: '" + name + "'", result.stderr)
        for name in ("numpy.missing", "numpy.sum.extra", "scipy.special.log.expit"):
            self.assertIn("Mojj syntax at byte 0: unknown qualified word '" + name + "'", result.stderr)
        for root in ("numpy", "scipy"):
            self.assertIn("module name is reserved for scientific words: " + root, result.stderr)

    def test_lexical_definitions_exact_members_and_explanation(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "helpers.mojj").write_text("squared is square\n")
            (root / "stats.mojj").write_text("""import helpers
helper is helpers.squared
energy is sum of helper
samples is 3 4
snapshot is samples
samples is samples plus 1
modifier twice f is f of f
fourSteps is increment twice twice
scalarLoss is square of increment
chosen is oldest among lowest
energy samples
""")
            result = self.run_program(directory, """helper is square
localEnergy is sum of helper
helper is increment
samples is 90
modifier twice f is f
import stats
stats.energy stats.snapshot
stats.samples
stats.fourSteps 2
increment stats.twice 2
increment twice 2
(0 1) stats.chosen (9 2)
stats.scalarLoss derivative 2.0
:explain stats.energy
:explain localEnergy
:explain stats.samples
stats.energgy 3
stats.helpers.squared 3
helpers.squared 3
stats.samples.extra
samples
helper 2
""", timeout=600)
        self.assertEqual(result.returncode, 1, result.stderr)
        lines = result.stdout.splitlines()
        self.assertEqual(lines[:7], ["25", "[4, 5]", "6", "4", "3", "1", "6.0"], result.stderr)
        self.assertEqual(json.loads(lines[7]), json.loads(lines[8]))
        self.assertEqual(json.loads(lines[7])["source"], "sum of (square)")
        self.assertEqual(json.loads(lines[9]), {"source": "stats.samples", "tokens": [["noun", 0, 13]], "groups": []})
        self.assertEqual(lines[10:], ["90", "3"], result.stderr)
        for message in ("undefined module member: stats.energgy", "undefined module member: stats.helpers.squared",
                        "module not imported: helpers", "undefined module member: stats.samples.extra"):
            self.assertIn(message, result.stderr)

    def test_failed_imports_do_not_capture_or_publish_caller_bindings(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "nounLeak.mojj").write_text("copied is callerOnly\n")
            (root / "verbLeak.mojj").write_text("derived is callerVerb\n")
            (root / "axisLeak.mojj").write_text("copied is axis\n")
            (root / "capture.mojj").write_text("offset is 2\nshift is plus bind offset\n")
            (root / "a.mojj").write_text("import b\n")
            (root / "b.mojj").write_text("import a\n")
            result = self.run_program(directory, """callerOnly is 8
callerVerb is square
offset is 99
axis is 9
import nounLeak
nounLeak.copied
import verbLeak
verbLeak.derived 3
import axisLeak
axisLeak.copied
import capture
capture.offset
import a
a.value
import absent
import a.b
import nounLeak as alias
copied
callerOnly
callerVerb 3
offset
""")
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ["8", "9", "99"], result.stderr)
        for message in ("nounLeak.mojj:1: undefined name: callerOnly", "verbLeak.mojj:1: undefined name: callerVerb",
                        "session names in a derived verb require a literal operand", "module not imported: nounLeak",
                        "axisLeak.mojj:1: undefined name: axis", "module not imported: axisLeak",
                        "module not imported: verbLeak", "module not imported: capture", "circular import: a -> b -> a",
                        "module not imported: a", "cannot import absent:", "expected 'import NAME'", "undefined name: copied"):
            self.assertIn(message, result.stderr)

    def test_module_visit_effects_and_noun_scope(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "flow.mojj").write_text("""levels is 2 1
seeds is 0 1
order is iota 0
visit site from seeds by levels
    order is order append site
snapshot is order
99
""")
            result = self.run_program(directory, """order is 90
import flow
flow.order
flow.snapshot
order
visit task from flow.seeds by flow.levels
    order is order append task
order
""", stdin=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ["[1, 0]", "[1, 0]", "90", "[90, 1, 0]"], result.stderr)

    def test_cached_initialization_failed_retry_and_explicit_source_root(self):
        with tempfile.TemporaryDirectory() as directory, tempfile.TemporaryDirectory() as caller:
            root = Path(directory)
            stats = root / "stats.mojj"
            shared = root / "shared.mojj"
            broken = root / "broken.mojj"
            stats.write_text("value is 7\nvalue\n")
            shared.write_text("value is 10\n")
            broken.write_text("import shared\nvalue is sqrt _1\nimport neverReached\n")
            with cli_process([CLI, "--source-root", root, "run", "-"], cwd=caller,
                             stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                             text=True) as process:
                def send(program, expected):
                    process.stdin.write(program)
                    process.stdin.flush()
                    self.assertTrue(select.select([process.stdout], [], [], 180)[0], "CLI did not respond")
                    self.assertEqual(process.stdout.readline().rstrip(), expected)

                send("import stats\nstats.value\n", "7")
                stats.write_text("value is 8\n")
                send("import stats\nstats.value\n", "7")
                send("import broken\nbroken.value\n7\n", "7")
                shared.write_text("value is 20\n")
                broken.write_text("import shared\nvalue is increment shared.value\n")
                send("import broken\nbroken.value\n", "11")
                process.stdin.write(":quit\n")
                process.stdin.flush()
                output, errors = process.communicate(timeout=180)
        self.assertEqual(process.returncode, 1, errors)
        self.assertEqual(output, "")
        self.assertIn("broken.mojj:2:", errors)
        self.assertIn("module not imported: broken", errors)
        self.assertNotIn("neverReached", errors)

    def test_source_root_overrides_script_directory(self):
        with tempfile.TemporaryDirectory() as directory, tempfile.TemporaryDirectory() as modules:
            (Path(directory) / "stats.mojj").write_text("value is 1\n")
            (Path(modules) / "stats.mojj").write_text("value is 2\n")
            result = self.run_program(directory, "import stats\nstats.value\n", "--source-root", modules)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ["2"])

    def test_internal_name_collisions_axis_and_j_spellings(self):
        with tempfile.TemporaryDirectory() as directory:
            (Path(directory) / "stats.mojj").write_text("value is 2\naxis is 9\ntotal is numpy.sum axis 0 1.0 2.0 3.0\n")
            result = self.run_program(directory, """M1Xvalue is 40
axis is 9
import stats
stats.value
stats.total
M1Xvalue
M2Xvalue is 50
M2Xvalue
numpy.sum axis 0 1.0 2.0 3.0
import i
import o
i. 3
o. 1
""")
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout.splitlines(), ["2", "6.0", "40", "50", "6.0", "[0, 1, 2]", "3.141592653589793"], result.stderr)
        self.assertIn("module name collides with J spelling: i.", result.stderr)
        self.assertIn("module name collides with J spelling: o.", result.stderr)


if __name__ == "__main__":
    unittest.main()
