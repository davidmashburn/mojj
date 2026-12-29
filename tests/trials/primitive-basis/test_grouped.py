"""Exercise grouped binding prediction and REPL protocol framing."""

import json
import unittest
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import Mock, call, patch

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

    def test_displays_share_one_cell_without_constant_branches(self):
        cli = grouped.CLI
        boundary = grouped.BOUNDARY
        warning = "[User] warning: Expression [2]:3:8: 'if' condition always evaluates to 'True'"
        value = "shape [2, 1, 3] [5.5, 4.5, 3.5, 2.5, 1.5, 0.5]"
        stream = [boundary, cli["RESULT"] + value, warning, boundary,
                  cli["RESULT"] + value, cli["OK"], cli["DONE"]]
        proc = Mock(stdin=StringIO(), stdout=StringIO("\n".join(stream)))
        output = StringIO()
        with redirect_stdout(output):
            grouped.grouped(proc, enumerate(["derived", "numpy.flip source"], 1),
                            cli["Modules"](Path.cwd()), self.fail)
        self.assertEqual(output.getvalue().splitlines(), [value, value])
        cell = proc.stdin.getvalue()
        self.assertNotIn("if True:", cell)
        self.assertNotIn('end=""', cell)
        self.assertEqual(cell.count('display(evaluate['), 2)

    def test_error_in_a_later_statement_fails_the_cell(self):
        cli = grouped.CLI
        stream = [grouped.BOUNDARY, cli["RESULT"] + "4", grouped.BOUNDARY,
                  cli["ERROR"] + "undefined name: missing", cli["OK"], cli["DONE"]]
        proc = Mock(stdin=StringIO(), stdout=StringIO("\n".join(stream)))
        output = StringIO()
        with redirect_stdout(output), self.assertRaisesRegex(ValueError, "undefined name: missing"):
            grouped.grouped(proc, enumerate(["4", "missing"], 1),
                            cli["Modules"](Path.cwd()), self.fail)
        self.assertEqual(output.getvalue(), "")

    def test_checked_marker_order_and_count(self):
        line, verb = grouped.BOUNDARY, grouped.CLI["VERB"]
        for actual in ([], [line, verb], [line, line], [line, line, verb],
                       [verb, line, line], [line, verb, line, line]):
            with self.subTest(actual=actual), self.assertRaises(ValueError):
                grouped.run_group(None, [("a", True), ("b", False)], lambda *_: actual)

    def test_leading_modifiers_validate_before_cells_and_wrap_classifier_phrases(self):
        declaration = "modifier suffixByPrefix u is reverse of ((u of reverse) prefix) of reverse"
        phrase = "minus insert suffixByPrefix"
        modules = grouped.CLI["Modules"](Path.cwd())
        program = [declaration, "f is " + phrase, "source is 1 2 3", "f source"]
        classified = declaration + "\n" + phrase
        is_verb = Mock(side_effect=lambda source: source == classified)
        markers = [grouped.BOUNDARY, grouped.CLI["VERB"], grouped.BOUNDARY, grouped.BOUNDARY]
        exchange = Mock(side_effect=[[], markers])
        with patch.dict(grouped.CLI, exchange=exchange), \
             patch.dict(grouped.CLI["submit"].__globals__, exchange=exchange):
            grouped.grouped(None, enumerate(program, 1), modules, is_verb)
            validation, cell = exchange.call_args_list
        literal = json.dumps(declaration + "\nidentity suffixByPrefix")
        self.assertIn(f'validate_modifier[{literal}](env, "suffixByPrefix")', validation.args[1])
        self.assertNotIn(grouped.BOUNDARY, validation.args[1])
        self.assertEqual(cell.args[1].count(grouped.BOUNDARY), 3)
        self.assertIn(f'assign_phrase[{json.dumps(classified)}]', cell.args[1])
        literal = json.dumps(declaration + "\n(" + phrase + ") source")
        self.assertIn(f'evaluate[{literal}]', cell.args[1])
        self.assertEqual(modules.verbs["f"], phrase)
        is_verb.assert_has_calls([call(classified), call("1 2 3")])

    def test_grouping_rejects_external_paths_and_unsupported_lines_before_repl(self):
        with TemporaryDirectory() as tmp, patch.dict(grouped.CLI, run=self.fail):
            path = Path(tmp).resolve() / "test.mojj"
            path.write_text("2\n")
            with self.assertRaisesRegex(ValueError, "primitive-basis"):
                grouped.main(path, "parser")
            path.write_text("2\nimport something\n")
            with patch.object(grouped, "HERE", path.parent), self.assertRaisesRegex(ValueError, ":2:"):
                grouped.main(path, "parser")
            for content in ("2\nmodifier twice f is f of f\n", "modifier twice f\n",
                            "modifier twice f is f of f\ntwice is 3\n"):
                with self.subTest(content=content), patch.object(grouped, "HERE", path.parent):
                    path.write_text(content)
                    with self.assertRaises(ValueError):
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
