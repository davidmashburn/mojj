"""Check CI coverage without starting the Mojo compiler."""
import contextlib
import io
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import call, patch

import run_mojj as runner


class TrialSelection(unittest.TestCase):
    def test_all_files_and_boolean_once(self):
        paths, boolean = runner.select([])
        self.assertEqual(paths, sorted(runner.HERE.glob("*.mojj")))
        self.assertTrue(boolean)
        for count in (1, 8, len(paths)):
            with self.subTest(count=count):
                groups = [
                    runner.select(["--shard", f"{i}/{count}"])
                    for i in range(1, count + 1)
                ]
                self.assertEqual([b for _, b in groups], [True] + [False] * (count - 1))
                self.assertTrue(all(group for group, _ in groups))
                self.assertEqual(sorted(p for group, _ in groups for p in group), paths)
                self.assertEqual([g for g, _ in groups], runner.partition(paths[::-1], count))

    def test_explicit_paths_preserve_order_and_duplicates(self):
        names = ["last.mojj", "first.mojj", "last.mojj"]
        paths, boolean = runner.select(names)
        self.assertEqual([p.name for p in paths], names)
        self.assertFalse(boolean)

    def test_invalid_shards(self):
        limit = len(runner.select([])[0])
        for args in (["1"], ["0/2"], ["2/1"], ["1/0"], ["x/2"], ["1/2/3"],
                     [f"1/{limit + 1}"], ["1/2", "explicit.mojj"]):
            with self.subTest(args=args), contextlib.redirect_stderr(io.StringIO()):
                with self.assertRaises(SystemExit) as error:
                    runner.select(["--shard", *args])
                self.assertEqual(error.exception.code, 2)

    def test_failed_trial_does_not_skip_other_files_or_checker(self):
        args = ["--shard", "1/8"]
        paths, _ = runner.select(args)
        with patch.object(runner, "run_mojj", side_effect=[1] + [0] * (len(paths) - 1)) as run, \
             patch.object(runner.subprocess, "run") as checker, \
             contextlib.redirect_stdout(io.StringIO()):
            checker.return_value.returncode = 0
            self.assertEqual(runner.main(args), 1)
            self.assertEqual(run.call_args_list, [call(path) for path in paths])
            checker.assert_called_once_with(
                [runner.sys.executable, str(runner.HERE / "boolean.py")], cwd=runner.ROOT
            )


class DerivedChecks(unittest.TestCase):
    def check(self, trial, output, status):
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(runner.check_derived_file(trial, output), status)

    def test_unpaired_trials_have_exact_witnesses(self):
        required = set()
        for trial in runner.select([])[0]:
            preamble, groups = runner._displays(trial.read_text())
            if preamble or not groups or any(len(group) == 1 for group in groups):
                witness = runner.HERE / "witnesses" / (trial.stem + ".txt")
                required.add(witness)
                with self.subTest(trial=trial.name):
                    output = witness.read_text()
                    self.check(trial, output, 0)
                    tail = output.split("\n", 1)[1]
                    self.check(trial, "wrong\n" + tail, 1)
                    self.check(trial, tail, 1)
                    self.check(trial, "extra\n" + output, 1)
        self.assertEqual(required, set((runner.HERE / "witnesses").glob("*.txt")))

    def test_source_blocks_check_all_results(self):
        with TemporaryDirectory() as tmp:
            trial = Path(tmp) / "trial.mojj"
            trial.write_text("# note\nsource is 1\na is source\na\nb\nc\nsource is 2\nx\ny\n")
            output = "1\n1\n1\n2\n2\n"
            self.check(trial, output, 0)
            self.check(trial, "1\n3\n1\n2\n2\n", 1)
            self.check(trial, "Error\n" + output, 1)
            self.check(trial, output[2:], 1)
            self.check(trial, output + "2\n", 1)

    def test_external_trial_does_not_inherit_local_witness(self):
        with TemporaryDirectory() as tmp:
            trial = Path(tmp) / "rot90.mojj"
            trial.write_text("source is 1\na\nsource is 2\nb\nsource is 3\nc\n")
            self.check(trial, (runner.HERE / "witnesses/rot90.txt").read_text(), 1)
            trial.write_text("a =: 1\na\na\n")
            self.check(trial, "1\n1\n", 0)
            trial.write_text("a\nb\nc\n")
            self.check(trial, "1\n2\n2\n", 0)
            self.check(trial, "1\n2\n3\n", 1)
