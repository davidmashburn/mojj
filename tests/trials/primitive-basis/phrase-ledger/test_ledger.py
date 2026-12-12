"""Focused census/leaf controls; ledger.py --check separately reruns Mojo."""
import json
from pathlib import Path
import unittest

import ledger


class LedgerControls(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.directory = Path(__file__).resolve().parent
        cls.config = json.loads((cls.directory / "recipes.json").read_text())
        cls.kinds, cls.scientific, cls.ordinary, cls.symbols = ledger.discover()
        cls.asts = ledger.decode_probe((cls.directory / "outputs/parser-output.tsv").read_text())
        cls.leaves = ledger.Leaves(cls.kinds, cls.scientific)
        cls.data = ledger.build(cls.asts, cls.kinds, cls.scientific,
                                cls.ordinary, cls.symbols, cls.config)
        cls.targets = {t["id"]: t for t in cls.data["targets"]}
        cls.recipes = {r["id"]: r for r in cls.data["recipes"]}
        cls.controls = {c["id"]: c["leaves"] for c in cls.data["controls"]}

    def test_parser_population_and_snapshot(self):
        requests = ledger.requests_for(self.ordinary, self.scientific, self.symbols, self.config)
        self.assertEqual(set(requests), set(self.asts))
        self.assertEqual(self.data, json.loads((self.directory / "outputs/ledger.json").read_text()))
        expected = dict(scientific_spellings=121, ordinary_word_candidates=95,
                        accepted_verb_modifier_spellings=261, primitive_verb_identities=162,
                        primitive_verb_targets=190, modifier_schemas=13, modifier_targets=23,
                        primitive_verb_spellings=230, modifier_spellings=26,
                        sugar_spellings=5, sugar_targets=7, target_rows=220,
                        baseline_leaves=205, proposal_leaves=197, unresolved_proposal_targets=10)
        for key, count in expected.items():
            self.assertEqual(self.data["counts"][key], count, key)
        self.assertEqual(len(self.targets), len(self.data["targets"]))
        self.assertEqual(sum(t["kind"] == "sugar" for t in self.targets.values()), 7)

    def test_aliases_share_identity_and_valences(self):
        for identity, aliases in {
            "SQUARE": {"square", "nand", "*:"}, "TALLY": {"tally", "copy", "filter", "#"},
            "SHAPE_RESHAPE": {"shape", "reshape", "$"}, "RAVEL_APPEND": {"ravel", "append", ","},
        }.items():
            for arm in "MD":
                self.assertTrue(aliases <= set(self.targets[identity + "/" + arm]["spellings"]))
        self.assertIn("CURTAIL/M", self.targets)
        self.assertNotIn("CURTAIL/D", self.targets)
        self.assertIn("NUMPY_AVERAGE/D", self.targets)
        self.assertEqual(self.targets["MATMUL/D"]["proposal"], ledger.Status.RETAINED.value)
        self.assertFalse(any(t["kind"] == "CAP" for t in self.targets.values()))

    def test_modifier_expansion_and_valence(self):
        self.assertEqual(self.controls["dot"], self.controls["dot-spelled"])
        self.assertEqual(set(self.controls["dot"]),
                         {"PLUS/D", "TIMES/D", "modifier/INSERT/M", "modifier/DOT/D"})
        self.assertEqual(set(self.controls["table"]), {"LESS_EQUAL/D", "modifier/INSERT/D"})
        self.assertIn("modifier/INSERT/M", self.controls["sum"])
        self.assertNotIn("modifier/INSERT/D", self.controls["sum"])
        self.assertEqual(set(self.controls["authored"]), {"MINUS/M", "MINUS/D"})
        self.assertEqual(set(self.controls["axis"]),
                         {"NUMPY_SUM/M", "modifier/AXIS/M", "literal/Int64/scalar/-1"})

    def test_literals_bill_dtype_shape_and_float_bits(self):
        self.assertEqual(self.controls["literal-bool"], ["literal/Bool/scalar/1"])
        self.assertEqual(self.controls["literal-float"], ["literal/Float64/scalar/0x3ff0000000000000"])
        self.assertEqual(set(self.controls["literal-vector"]),
                         {"PLUS/D", "literal/Float64/vector[2]/0x3ff0000000000000,0x3ff0000000000000"})
        self.assertNotEqual(self.controls["literal-positive-zero"], self.controls["literal-negative-zero"])
        self.assertEqual(set(self.controls["sin"]), {"CIRCLE/D", "literal/Bool/scalar/1"})
        self.assertEqual(set(self.controls["cos"]), {"CIRCLE/D", "literal/Int64/scalar/2"})

    def test_recipe_unions_and_candidate_gaps(self):
        expected = {"square-reflex": 1, "double-reflex": 1, "leading-count": 4,
                    "count-vector-copy": 7, "transpose-gather": 13, "transpose-take": 12}
        for name, count in expected.items():
            self.assertEqual(self.recipes[name]["count"], count)
            self.assertFalse(set(self.recipes[name]["leaves"]) & set(self.config["withheld"]))
        self.assertEqual(len(self.data["unions"]["gather+tally"]), 16)
        self.assertEqual(len(self.data["unions"]["take+tally"]), 15)
        self.assertIn("GATHER/D", self.data["proposal_leaves"])
        self.assertIn("RAVEL_APPEND/M", self.data["proposal_leaves"])
        self.assertEqual(self.targets["TALLY/D"]["proposal"], ledger.Status.BOUNDED.value)
        self.assertEqual(self.targets["TRANSPOSE/D"]["proposal"], ledger.Status.UNCOVERED.value)
        for arm in "MD":
            target = self.targets["mean/" + arm]
            self.assertEqual(target["proposal"], ledger.Status.UNCOVERED.value)
            self.assertEqual(target["unresolved_dependencies"], ["TALLY/" + arm])
        self.assertFalse(self.data["scope"]["candidate_is_sufficient"])
        self.assertFalse(self.data["scope"]["minimality_proven"])

    def test_inventory_reconciliation(self):
        inventory = self.data["inventory"]
        self.assertEqual(len(inventory["rows"]), 207)  # excludes four legend rows and topic rows
        self.assertEqual(inventory["disposition_counts"],
                         {"host-only": 21, "matched": 177, "signature-differs": 8, "syntax-only": 1})
        self.assertEqual(set(inventory["parser_targets_absent_from_inventory"]),
                         {"CURTAIL/M", "NUMPY_AVERAGE/D", "modifier/DERIVATIVE/M", "modifier/DOT/D"})

    def test_fail_closed_for_unhandled_syntax_and_host_nouns(self):
        with self.assertRaisesRegex(ValueError, "Unreviewed verb kind"):
            ledger.signature("NUMPY_A_NEW_KERNEL")
        for spelling in ("gather", "dot"):
            with self.assertRaises(ValueError):
                self.leaves.expression(self.asts["word:" + spelling], "M")
        for kind in ("DERIVATIVE", "FLOOD"):
            with self.assertRaises(ValueError):
                self.leaves.expression(self.asts["modifier:" + kind], "M" if kind == "DERIVATIVE" else "D")
        with self.assertRaisesRegex(ValueError, "Unbound noun"):
            self.leaves.expression(self.asts["recipe:transpose-gather:outShape"])
        self.assertTrue(all(self.asts["native:" + op].error for op in self.scientific.values()))


if __name__ == "__main__":
    unittest.main(verbosity=2)
