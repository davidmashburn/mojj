"""Check trial generation and output framing without a Mojo compiler."""

import contextlib
import io
import json
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

import compiled


class CompiledTrials(unittest.TestCase):
    def setUp(self):
        tmp = TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.path = Path(tmp.name).resolve() / 'quote".mojj'

    def test_rebinding_and_file_isolation(self):
        self.path.write_text("f is times reflex\nf 3\nf is 7\nf\n")
        second = self.path.with_name("other.mojj")
        second.write_text("f is times reflex\nf 4\n")
        source = compiled.program([second, self.path], lambda p: p == "times reflex")
        self.assertEqual(source.count("var env = Session()"), 2)
        self.assertEqual(source.count('assign_phrase["times reflex"]'), 2)
        self.assertIn('evaluate["(times reflex) 3"]', source)
        self.assertIn('assign_phrase["7"](env, "f") != False', source)
        self.assertIn('evaluate["f"]', source)
        self.assertNotIn(self.path.name, source)

    def test_quote_phrases_as_data(self):
        self.path.write_text('x is 2"in\\put\n')
        source = compiled.program([self.path], lambda _: False)
        self.assertIn(r'assign_phrase["2\"in\\put"]', source)

    def test_exact_compares_every_display_once_within_each_source_block(self):
        self.path.write_text(
            "1\nsource is 0 2 reshape 1\nsource\nsource\nsource\n"
            "source is 3\nsource is 4\nsource\nsource\n"
        )
        source = compiled.program([self.path], lambda _: False, exact=True)
        self.assertEqual(source.count("from test_reference_expr import same"), 1)
        self.assertIn('display(evaluate["1"](env))', source)
        self.assertEqual(source.count("evaluate["), 6)
        self.assertEqual(source.count('evaluate["source"]'), 5)
        self.assertEqual(source.count("        same("), 3)
        for actual, expected in ((4, 3), (5, 3), (9, 8)):
            self.assertIn(f"same(result_{actual}, result_{expected})", source)
        self.assertIn(json.dumps(
            f"{self.path}:4: exact check failed against line 3 "
            "(source block at line 2): "
        ), source)
        self.assertIn("except error:", source)

    def test_exact_skips_preamble_and_resets_between_files(self):
        self.path.write_text("source is 1\nsource\nsource\n")
        second = self.path.with_name("other.mojj")
        second.write_text("9\nsource is 2\nsource\n")
        source = compiled.program([self.path, second], lambda _: False, exact=True)
        self.assertEqual(source.count("        same("), 1)
        second_trial = source.split("def trial_1() raises:")[1].split("def main()")[0]
        self.assertIn('display(evaluate["9"](env))', second_trial)
        self.assertNotIn("same(", second_trial)

    def test_exact_is_opt_in(self):
        self.path.write_text("source is 1\nsource\nsource\n")
        source = compiled.program([self.path], lambda _: False)
        self.assertNotIn("test_reference_expr", source)
        self.assertNotIn("same(", source)
        self.assertNotIn("optimize=False", source)
        self.assertEqual(source.count('display(evaluate["source"](env))'), 2)

    def test_reference_checks_preamble_displays_and_noun_assignments(self):
        self.path.write_text(
            "# preamble\n\nx is 2\nx\nf is times reflex\nx is f x\n"
            "source is x\nsource\nsource\n"
        )
        source = compiled.program([self.path], lambda p: p == "times reflex",
                                  reference=True)
        self.assertEqual(source.count("from test_reference_expr import same"), 1)
        self.assertEqual(source.count("optimize=False"), 6)
        self.assertEqual(source.count("        same("), 6)
        for number, phrase in ((4, "x"), (8, "source"), (9, "source")):
            self.assertIn(f'var result_{number} = evaluate["{phrase}"](env)', source)
            self.assertIn(f"display(result_{number})", source)
            self.assertIn(
                f'same(result_{number}, evaluate["{phrase}", optimize=False](env))',
                source,
            )
        for number, name, phrase in ((3, "x", "2"), (6, "x", "(times reflex) x"),
                                     (7, "source", "x")):
            self.assertIn(
                f'var reference_{number} = evaluate["{phrase}", optimize=False](env)',
                source,
            )
            self.assertIn(f'same(env.borrow("{name}"), reference_{number})', source)
        self.assertIn('assign_phrase["times reflex"](env, "f") != True', source)
        self.assertNotIn('evaluate["times reflex"', source)
        for number in (3, 4, 6, 7, 8, 9):
            self.assertIn(json.dumps(
                f"{self.path}:{number}: reference check failed: "
            ), source)
        self.assertNotIn("exact check failed", source)

    def test_reference_reads_rhs_before_self_rebinding(self):
        self.path.write_text("x is 1\nx is x plus 1\n")
        source = compiled.program([self.path], lambda _: False, reference=True)
        before = 'var reference_2 = evaluate["x plus 1", optimize=False](env)'
        assignment = 'assign_phrase["x plus 1"](env, "x") != False'
        after = 'same(env.borrow("x"), reference_2)'
        self.assertLess(source.index(before), source.index(assignment))
        self.assertLess(source.index(assignment), source.index(after))
        self.assertEqual(source.count(before), 1)
        self.assertEqual(source.count(assignment), 1)
        self.assertEqual(source.count(after), 1)

    def test_reference_and_exact_reuse_each_display_result(self):
        self.path.write_text("9\nsource is 1\nsource\nsource\nsource is 2\nsource\nsource\n")
        source = compiled.program([self.path], lambda _: False,
                                  exact=True, reference=True)
        self.assertEqual(source.count("from test_reference_expr import same"), 1)
        self.assertEqual(source.count("evaluate["), 12)
        self.assertEqual(source.count("optimize=False"), 7)
        self.assertEqual(source.count('evaluate["source"](env)'), 4)
        self.assertEqual(source.count("        same("), 9)
        self.assertEqual(source.count("reference check failed"), 7)
        self.assertEqual(source.count("exact check failed"), 2)
        self.assertIn("same(result_4, result_3)", source)
        self.assertIn("same(result_7, result_6)", source)

    def test_unsupported_forms(self):
        for line in (":quit", "import other", "modifier m v is v", "visit a from b by c",
                     "a =: 1", "(plus\n) 4", "a is 𝟛"):
            with self.subTest(line=line), self.assertRaises(ValueError):
                self.path.write_text(line)
                compiled.program([self.path], lambda _: False)

    def test_invalid_classifier_response(self):
        with patch("compiled.subprocess.check_output", return_value="unknown"):
            with self.assertRaises(ValueError):
                compiled.classify("parser", "source")

    def test_boundaries_are_ordered_and_complete(self):
        first, second = (compiled.MARKER + str(i) for i in range(2))
        data = f"{first}\n1\n1\n{second}\n2\n"
        self.assertEqual(compiled.results(data, 2), ["1\n1", "2"])
        for bad in ("", first, second, "noise\n" + data, data + second, data + first):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                compiled.results(bad, 2)

    def test_external_paths_rejected(self):
        for flags in ([], ["--exact"], ["--reference"], ["--exact", "--reference"]):
            with self.subTest(flags=flags), self.assertRaises(ValueError):
                compiled.main([*flags, str(self.path)])

    def test_check_flags_preserve_path_and_shard_selection(self):
        for args in ([], ["--shard", "1/2"], ["--shard", "2/2"],
                     [str(self.path), str(self.path)], ["--", "--exact.mojj"],
                     ["--", "--reference.mojj"]):
            for flags in ([], ["--exact"], ["--reference"], ["--reference", "--exact"]):
                with self.subTest(args=args, flags=flags):
                    expected = compiled.select(args)
                    self.assertEqual(
                        compiled.select_trials([*flags, *args]),
                        (*expected, "--exact" in flags, "--reference" in flags),
                    )
        for args in (["--shard", "1/2", str(self.path)], ["--shard", "0/2"],
                     ["--shard", "--exact", "1/2"], ["--unknown"]):
            with self.subTest(args=args), contextlib.redirect_stderr(io.StringIO()):
                with self.assertRaises(SystemExit) as error:
                    compiled.select_trials(["--exact", *args])
                self.assertEqual(error.exception.code, 2)

    def test_check_flags_keep_stdout_check_and_add_tests_import_path(self):
        self.path.write_text("source is 1\nsource\nsource\n")
        for flags in ([], ["--exact"], ["--reference"], ["--exact", "--reference"]):
            with self.subTest(flags=flags), \
                 patch.object(compiled, "HERE", self.path.parent), \
                 patch.object(compiled, "ROOT", self.path.parent), \
                 patch.object(compiled, "trial_classifier", return_value="parser"), \
                 patch.object(compiled, "classify", return_value=False), \
                 patch.object(compiled, "program", wraps=compiled.program) as program, \
                 patch.object(compiled.subprocess, "check_output", return_value=(
                     f"{compiled.MARKER}0\n1\n1\n"
                 )) as run, \
                 patch.object(compiled, "check_derived_file", return_value=1) as check, \
                 contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(compiled.main([*flags, str(self.path)]), 1)
                check.assert_called_once_with(self.path, "1\n1")
                self.assertEqual(program.call_args.kwargs,
                                 dict(exact="--exact" in flags,
                                      reference="--reference" in flags))
                command = run.call_args.args[0]
                self.assertEqual(command[:-1], ["mojo", "run", "-I", "src"]
                                 + (["-I", "tests"] if flags else []))
