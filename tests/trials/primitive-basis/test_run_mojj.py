"""Check CI coverage without starting the Mojo compiler."""
import contextlib
import io
import os
import subprocess
import sys
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import call, patch

import run_mojj as runner


class ClassifierCache(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        here = self.root / "trials"
        for name in ("pixi.toml", "pixi.lock", "trials/classify.mojo", "src/mojj/_syntax.mojo"):
            source = self.root / name
            source.parent.mkdir(parents=True, exist_ok=True)
            source.write_text(name)
        roots = patch.multiple(runner, ROOT=self.root, HERE=here)
        roots.start()
        self.addCleanup(roots.stop)

    def build(self, command, **kwargs):
        self.assertEqual(kwargs["cwd"], self.root)
        self.assertTrue(kwargs["check"])
        self.assertEqual(command[-3], "trials/classify.mojo")
        Path(command[-1]).write_bytes(b"classifier")

    def test_reuse_until_entry_grammar_or_environment_changes(self):
        with patch("subprocess.run", side_effect=self.build) as compiler:
            binary = runner.trial_classifier()
            self.assertEqual(binary.read_bytes(), b"classifier")
            self.assertEqual(binary.parent, self.root / "build/trial-classifier")
            self.assertEqual(runner.trial_classifier(), binary)
            compiler.assert_called_once()
            for name in ("trials/classify.mojo", "src/mojj/_syntax.mojo", "pixi.toml", "pixi.lock"):
                (self.root / name).write_text("updated")
                changed = runner.trial_classifier()
                self.assertNotEqual(changed, binary)
                binary = changed
            self.assertEqual(compiler.call_count, 5)

    def test_failed_build_never_publishes_partial_output(self):
        def fail(command, **kwargs):
            self.build(command, **kwargs)
            raise subprocess.CalledProcessError(1, command)

        with patch("subprocess.run", side_effect=fail), self.assertRaises(subprocess.CalledProcessError):
            runner.trial_classifier()
        self.assertEqual(list((self.root / "build/trial-classifier").iterdir()), [])
        with patch("subprocess.run", side_effect=self.build):
            self.assertEqual(runner.trial_classifier().read_bytes(), b"classifier")

    def test_read_only_checkout_uses_user_cache(self):
        with patch("os.access", return_value=False), \
             patch.dict(os.environ, XDG_CACHE_HOME=str(self.root / "user")), \
             patch("subprocess.run", side_effect=self.build) as compiler:
            binary = runner.trial_classifier()
            self.assertEqual(binary.parent, self.root / "user/mojj/trial-classifier")
            self.assertEqual(runner.trial_classifier(), binary)
            compiler.assert_called_once()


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
            self.assertEqual(run.call_args_list, [call(path, runner.idle_limit(), None) for path in paths])
            checker.assert_called_once_with(
                [runner.sys.executable, str(runner.HERE / "boolean.py")], cwd=runner.ROOT
            )


class IdleLimit(unittest.TestCase):
    def test_configuration(self):
        with patch.dict(os.environ):
            os.environ.pop(runner.IDLE_SETTING, None)
            self.assertIsNone(runner.idle_limit())
            os.environ[runner.IDLE_SETTING] = "600"
            self.assertEqual(runner.idle_limit(), 600)
            for invalid in ("", "0", "-1", "0.5", "nan", "86401"):
                os.environ[runner.IDLE_SETTING] = invalid
                with contextlib.redirect_stderr(io.StringIO()), patch.object(runner, "run_mojj") as run:
                    self.assertEqual(runner.main(["example.mojj"]), 2)
                    run.assert_not_called()

    def test_status_and_full_output(self):
        result = runner.run_bounded([sys.executable, "-c", "print('z' * 100000); exit(7)"], 5)
        self.assertEqual(result.returncode, 7)
        self.assertEqual(result.stdout, "z" * 100000 + "\n")

    def test_displays_reset_the_limit(self):
        code = "import time\nfor i in range(4):\n print(i, flush=True)\n time.sleep(0.35)"
        result = runner.run_bounded([sys.executable, "-c", code], 1)
        self.assertEqual(result.returncode, 0)
        self.assertEqual(result.stdout.splitlines(), ["0", "1", "2", "3"])

    def test_descendant_holds_pipe_after_parent_exits(self):
        child = "import time; time.sleep(15)"
        code = (f"import subprocess, sys; subprocess.Popen([sys.executable, '-c', {child!r}]); "
                "print('partial', flush=True)")
        with patch.object(os, "killpg", wraps=os.killpg) as kill, self.assertRaises(
            subprocess.TimeoutExpired
        ) as caught:
            runner.run_bounded([sys.executable, "-c", code], 1)
        self.assertEqual(caught.exception.output, b"partial\n")
        kill.assert_called_once()
        self.assertNotEqual(kill.call_args.args[0], os.getpgrp())

    def test_eof_does_not_restart_timer(self):
        with patch.object(runner, "monotonic", side_effect=[0, 2, 2.75]), \
             patch.object(runner.selectors, "DefaultSelector"), \
             patch.object(runner.subprocess, "Popen") as create, \
             patch.object(os, "read", side_effect=[b"display", b""]):
            process = create.return_value.__enter__.return_value
            process.wait.return_value = 0
            runner.run_bounded(["cli"], 1)
            process.wait.assert_called_once_with(timeout=0.25)

    def test_shutdown_without_stdout(self):
        code = "import os, time; os.close(1); time.sleep(15)"
        with self.assertRaises(subprocess.TimeoutExpired):
            runner.run_bounded([sys.executable, "-c", code], 1)

    def test_partial_answers_cannot_pass(self):
        error = subprocess.TimeoutExpired(["cli"], 10, output=b"3\n3\n")
        with patch.object(runner, "run_bounded", side_effect=error), \
             contextlib.redirect_stderr(io.StringIO()) as err, contextlib.redirect_stdout(io.StringIO()) as out:
            self.assertEqual(runner.run_mojj(runner.HERE / "example.mojj", 10), 1)
        self.assertIn("3\n3\n", out.getvalue())
        self.assertIn("example.mojj: no CLI output for 10s", err.getvalue())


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

    def test_modifier_declarations_do_not_count_as_displays(self):
        with TemporaryDirectory() as tmp:
            trial = Path(tmp) / "trial.mojj"
            trial.write_text(
                "# leading declarations\n"
                "modifier suffixByPrefix u is reverse of ((u of reverse) prefix) of reverse\n"
                "modifier twice f is f of f\n\n"
                "source is 1 2 3\nminus insert suffixByPrefix source\nminus insert suffix source\n"
            )
            self.assertEqual(runner._displays(trial.read_text()),
                             ([], [["minus insert suffixByPrefix source", "minus insert suffix source"]]))
            self.check(trial, "[2, -1, 3]\n[2, -1, 3]\n", 0)
            self.check(trial, "extra\n[2, -1, 3]\n[2, -1, 3]\n", 1)
            self.check(trial, "[2, -1, 3]\n", 1)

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
