"""Exercise grouped binding prediction and REPL protocol framing."""

import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import Mock, patch

import grouped
import run_mojj


class GroupedTrials(unittest.TestCase):
    def test_rebind_verb_in_same_cell_and_across_cells(self):
        modules = grouped.CLI["Modules"](Path.cwd())
        program = ["f is times reflex", "f 3", "f is 7", "f"]
        first = [grouped.BOUNDARY, grouped.CLI["VERB"], grouped.BOUNDARY]
        second = [grouped.BOUNDARY] * 2
        with patch.object(grouped, "GROUP_SIZE", 2), patch.dict(grouped.CLI) as cli:
            cli["exchange"] = Mock(side_effect=[first, second])
            grouped.grouped(None, enumerate(program, 1), modules, lambda s: s == "times reflex")
            first_call, second_call = cli["exchange"].call_args_list
        self.assertIn('evaluate["(times reflex) 3"]', first_call.args[1])
        self.assertIn('evaluate["f"]', second_call.args[1])
        self.assertNotIn("f", modules.verbs)

    def test_checked_marker_order_and_count(self):
        line, verb = grouped.BOUNDARY, grouped.CLI["VERB"]
        for actual in ([], [line, verb], [line, line], [line, line, verb],
                       [verb, line, line], [line, verb, line, line]):
            with self.subTest(actual=actual), self.assertRaises(ValueError):
                grouped.run_group(None, [("a", True), ("b", False)], lambda *_: actual)

    def test_grouping_rejects_external_paths_and_unsupported_lines_before_repl(self):
        with TemporaryDirectory() as tmp, patch.dict(grouped.CLI, run=self.fail):
            path = Path(tmp).resolve() / "test.mojj"
            path.write_text("2\n")
            with self.assertRaisesRegex(ValueError, "primitive-basis"):
                grouped.main(path, "parser")
            path.write_text("2\nimport something\n")
            with patch.object(grouped, "HERE", path.parent), self.assertRaisesRegex(ValueError, ":2:"):
                grouped.main(path, "parser")

    def test_share_classifier_across_files(self):
        with patch.object(run_mojj, "trial_classifier", return_value=Path("cached")) as build, \
             patch.object(run_mojj, "run_mojj", return_value=0) as run:
            self.assertEqual(run_mojj.main(["--grouped", "one.mojj", "two.mojj"]), 0)
        build.assert_called_once()
        first, second = run.call_args_list
        self.assertEqual(first.args[2], second.args[2])
        self.assertEqual(first.args[2], Path("cached"))


if __name__ == "__main__":
    unittest.main()
