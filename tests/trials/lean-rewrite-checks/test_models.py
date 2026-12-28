"""Small parser and rejection controls for the standalone-model checker."""
from pathlib import Path
import tempfile
import unittest

from check_models import SUPPORT_MODEL, check_axioms, dependency_order, expected_reports, read_models, source_code


class ModelChecks(unittest.TestCase):
    def test_qualified_and_short_names_and_wrapped_axioms(self):
        check_axioms(
            "'Outer.first' does not depend on any axioms\n"
            "'Outer.Inner.second' depends on axioms: [propext,\n Quot.sound, Classical.choice]\n",
            ["_root_.Outer.first", "second"],
        )

    def test_reject_reports(self):
        report = "'Model.claim' does not depend on any axioms\n"
        controls = (
            ("", ["Model.claim"]),
            (report, []),
            (report, ["Model.other"]),
            (report + report, ["claim", "claim"]),
            ("warning: unfinished proof\n" + report, ["claim"]),
            ("'claim' depends on axioms: [sorryAx]", ["claim"]),
            ("'claim' depends on axioms: [Model.assumption]", ["claim"]),
        )
        for stdout, names in controls:
            with self.subTest(stdout=stdout, names=names), self.assertRaises(ValueError):
                check_axioms(stdout, names)

    def test_comments_strings_and_source_rejections(self):
        text = source_code(
            '/- sorry /- axiom -/ #print axioms hidden -/\n'
            '-- admit\n def message := "sorry \\" admit"\n'
            '#print axioms Model.claim\n'
        )
        self.assertEqual(expected_reports(Path("Model.lean"), text), ["Model.claim"])
        self.assertEqual(expected_reports(SUPPORT_MODEL, ""), [])
        for source in ("", "theorem unfinished : True := by sorry", "by admit", "axiom hole : False"):
            with self.subTest(source=source), self.assertRaises(ValueError):
                expected_reports(Path("Model.lean"), source)

    def test_reject_missing_model_directory(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            with self.assertRaises(ValueError):
                read_models((directory,))
            (directory / "Model.lean").write_text("import Std")
            with self.assertRaises(ValueError):
                read_models((directory, directory / "missing"))

    def test_import_order_and_cycles(self):
        a, b, c = map(Path, ("A.lean", "B.lean", "C.lean"))
        sources = {c: "import B A", b: "import A", a: "import Std"}
        self.assertEqual(dependency_order(sources), [a, b, c])
        with self.assertRaises(ValueError):
            dependency_order({a: "import B", b: "import A"})
        with self.assertRaises(ValueError):
            dependency_order({a: "", Path("other/A.lean"): ""})


if __name__ == "__main__":
    unittest.main()
