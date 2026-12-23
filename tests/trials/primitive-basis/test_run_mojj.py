"""Check CI coverage without starting the Mojo compiler."""
import contextlib
import io
import unittest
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
