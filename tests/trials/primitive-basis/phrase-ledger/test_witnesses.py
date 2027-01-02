"""Negative controls for the trial dependency report, using the live Mojo parser."""

from graphlib import CycleError
import unittest
from unittest.mock import patch

import ledger
import witnesses as w


class ConstructionChecks(unittest.TestCase):
    sine = w.Witness("example", "numpy.sin", "sine")
    cosine = w.Witness("example", "numpy.cos", "cosine")

    @classmethod
    def setUpClass(cls):
        cls.leaves = ledger.Leaves(*ledger.discover()[:2])
        examples = (
            "numpy.sin", "numpy.cos", "numpy.sin source", "numpy.cos source",
            "numpy.sin of abs", "numpy.cos of abs", "1 bind circle",
            "numpy.sin parts", "abs source", "square source",
        )
        cls.asts, _, _ = ledger.run_probe({expr: ("parse", expr) for expr in examples})

    def test_unsigned_counter_uses_only_four_structural_leaves(self):
        witness = w.Witness("empty-rows", "iota", "countUp")
        self.assertIn(witness, w.WITNESSES)
        recipes, requests = w.prepare([witness])
        asts, _, _ = ledger.run_probe(requests)
        [(observed, target, dependencies)] = w.audit(recipes, asts, self.leaves)
        self.assertEqual(observed, witness)
        self.assertEqual(target, "IOTA/M")
        self.assertEqual(dependencies, {
            "RAVEL_APPEND/D", "SHAPE_RESHAPE/M", "SHAPE_RESHAPE/D", "modifier/INSERT/M",
        })

    def direct(self, *pairs):
        recipes = {}
        asts = dict(self.asts)
        for witness, phrase in pairs:
            recipes[witness] = {"id": witness.verb, "phrase": phrase}
            key = "recipe:" + witness.verb
            asts[key] = asts[phrase]
            asts[key + ":display"] = asts[witness.target + " source"]
        return w.audit(recipes, asts, self.leaves)

    def staged(self, result):
        recipe = {"id": "split", "arguments": ["source"],
                  "steps": [("parts", "abs source"), ("result", result)]}
        asts = dict(self.asts)
        asts["recipe:split:display"] = asts["numpy.sin source"]
        for label, expr in recipe["steps"]:
            asts["recipe:split:" + label] = asts[expr]
        return w.audit({self.sine: recipe}, asts, self.leaves)

    def test_reject_rebound_verb(self):
        trial = ["sine is 1 bind circle", "source is 0.0", "sine is numpy.sin of abs",
                 "sine source", "numpy.sin source"]
        with patch.object(w, "sentences", return_value=enumerate(trial, 1)):
            with self.assertRaisesRegex(ValueError, "redefined leading name sine"):
                w.definitions("rebound.mojj")

    def test_selector(self):
        (_, _, deps), = self.direct((self.sine, "1 bind circle"))
        self.assertEqual(deps, {"CIRCLE/D", "literal/Bool/scalar/1"})

    def test_reject_renaming_and_nonverb(self):
        with self.assertRaisesRegex(ValueError, "single word"):
            self.direct((self.sine, "numpy.cos"))
        with self.assertRaisesRegex(ValueError, "Expected a verb"):
            self.direct((self.sine, "abs source"))

    def test_reject_self_reference(self):
        with self.assertRaisesRegex(ValueError, "Self-reference"):
            self.direct((self.sine, "numpy.sin of abs"))
        with self.assertRaisesRegex(ValueError, "Self-reference"):
            self.staged("numpy.sin parts")

    def test_reject_indirect_cycle(self):
        with self.assertRaises(CycleError):
            self.direct((self.sine, "numpy.cos of abs"), (self.cosine, "numpy.sin of abs"))

    def test_reject_dead_stage(self):
        with self.assertRaisesRegex(ValueError, "Unused stages"):
            self.staged("square source")

    def test_require_same_operands_and_valence(self):
        aliases = {"sine": "1 bind circle"}
        for trial in [["sine source", "numpy.sin another"],
                      ["other sine source", "other numpy.sin source"],
                      ["sine source", "numpy.sinh source"]]:
            with self.subTest(trial=trial), self.assertRaisesRegex(ValueError, "No paired"):
                w.select(self.sine, aliases, [trial])

    def test_dont_expand_fixture_inputs(self):
        witness = w.Witness("example", "numpy.divide", "ratio", w.D, ("magnitudes",))
        aliases = {"magnitudes": "abs", "ratio": "divide", "numerators": "3 4 5"}
        trial = ["parts is magnitudes numerators", "parts ratio source",
                 "numerators numpy.divide source"]
        recipe = w.select(witness, aliases, [trial])
        self.assertEqual(recipe["steps"][0], ("parts", "(abs) numerators"))


if __name__ == "__main__":
    unittest.main()
