"""Focused census/leaf controls; ledger.py --check separately reruns Mojo."""
import json
from pathlib import Path
import runpy
from tempfile import TemporaryDirectory
import unittest

import ledger


class LedgerControls(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.directory = Path(__file__).resolve().parent
        cls.config = json.loads((cls.directory / "recipes.json").read_text())
        cls.config["recipes"] = ledger.resolve_recipes(cls.config["recipes"])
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
                        baseline_leaves=205, withheld_targets=8, retained_without_recipe_literals=197,
                        proposal_leaves=201, unresolved_value_targets=8, unresolved_proposal_targets=10)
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
        expected = {"square-reflex": 1, "double-reflex": 1, "square-atomic": 2, "double-atomic": 2,
                    "nand-via-and": 2, "nor-via-or": 2, "leading-count": 4, "count-vector-copy": 7,
                    "leading-count-no-append": 5, "mean-from-leading-count": 7,
                    "checked-copy": 27, "mean-from-checked-copy": 29,
                    "transpose-gather": 13, "transpose-take": 12, "transpose-numpy-alias": 1,
                    "copy-uniform-assembly": 12, "mean-from-bounded-denominator": 27,
                    "transpose-packed": 16, "transpose-gather-monad": 21, "transpose-gather-dyad": 26,
                    "fixed-axis-flipud": 3, "fixed-axis-fliplr": 3, "conjugate-via-real": 1}
        self.assertEqual(set(self.recipes), set(expected))
        for name, count in expected.items():
            self.assertEqual(self.recipes[name]["count"], count)
            self.assertFalse(set(self.recipes[name]["leaves"]) & set(self.config["withheld"]))
        self.assertEqual(len(self.data["unions"]["gather+tally"]), 16)
        self.assertEqual(len(self.data["unions"]["take+tally"]), 15)
        self.assertEqual(len(self.data["unions"]["arithmetic-direct"]), 5)
        self.assertEqual(len(self.data["unions"]["arithmetic-atomic-monads"]), 3)
        self.assertIn("GATHER/D", self.data["proposal_leaves"])
        self.assertIn("RAVEL_APPEND/M", self.data["proposal_leaves"])
        self.assertEqual(self.targets["TALLY/D"]["proposal"], ledger.Status.BOUNDED.value)
        self.assertEqual(self.targets["TRANSPOSE/D"]["proposal"], ledger.Status.BOUNDED.value)
        for arm, recipe_count in (("M", 1), ("D", 2)):
            target = self.targets["mean/" + arm]
            self.assertEqual(target["proposal"], ledger.Status.BOUNDED.value)
            self.assertEqual(len(target["recipes"]), recipe_count)
            self.assertEqual(target["unresolved_dependencies"], ["TALLY/" + arm])
        self.assertEqual(set(self.data["unresolved_proposal_targets"]),
                         set(self.config["withheld"]) | {"mean/M", "mean/D"})
        self.assertEqual(set(self.data["unresolved_value_targets"]),
                         set(self.data["unresolved_proposal_targets"]) - {"TALLY/M", "mean/M"})
        self.assertFalse(self.data["scope"]["candidate_is_sufficient"])
        self.assertFalse(self.data["scope"]["minimality_proven"])

    def test_conditional_fixed_axis_flip_union(self):
        result = self.data["conditional_fixed_axis"]
        self.assertEqual(result["counts"], {"baseline": 204, "without_recipe_literals": 196,
                                            "expanded": 199})
        expected = {"NUMPY_FLIP/M", "modifier/AXIS/M"}
        for name, axis in (("flipud", 0), ("fliplr", 1)):
            recipe = self.recipes["fixed-axis-" + name]
            self.assertEqual(recipe["status"], ledger.Status.CONDITIONAL.value)
            self.assertEqual(self.targets[recipe["target"]]["proposal"], ledger.Status.RETAINED.value)
            self.assertEqual(set(recipe["leaves"]), expected | {f"literal/Bool/scalar/{axis}"})
        self.assertEqual(set(result["leaves"]), expected | {"literal/Bool/scalar/0", "literal/Bool/scalar/1"})
        combined = self.data["conditional_named_delegations"]
        self.assertEqual(combined["counts"], {"baseline": 203, "without_recipe_literals": 195,
                                              "expanded": 198})
        self.assertEqual(set(combined["targets"]), set(result["targets"]) | {"numpy_conjugate/M"})
        self.assertEqual(set(combined["leaves"]), set(result["leaves"]) | {"numpy_real/M"})
        self.assertEqual(self.recipes["conjugate-via-real"]["leaves"], ["numpy_real/M"])
        self.assertEqual(self.targets["numpy_conjugate/M"]["proposal"], ledger.Status.RETAINED.value)

    def test_stage_and_rank_adapter_costs(self):
        rank = {"modifier/RANK/D",
                "literal/Float64/vector[3]/0x7ff0000000000000,0x3ff0000000000000,0x7ff0000000000000"}
        for name, body_count in {"checked-copy": 25, "mean-from-checked-copy": 27,
                                 "mean-from-bounded-denominator": 25,
                                 "transpose-gather-dyad": 24}.items():
            recipe = self.recipes[name]
            self.assertEqual(recipe["form"], "staged")
            self.assertEqual(recipe["reach"], ledger.Reach.CELL.value)
            self.assertEqual(set(recipe["adapter_leaves"]), rank)
            self.assertEqual(len(recipe["body_leaves"]), body_count)
            self.assertEqual(set(recipe["leaves"]), set(recipe["body_leaves"]) | rank)
        self.assertEqual(set(self.recipes["mean-from-checked-copy"]["leaves"])
                         - set(self.recipes["checked-copy"]["leaves"]),
                         {"DIVIDE/D", "modifier/INSERT/D"})
        self.assertEqual(set(self.data["proposal_recipe_literals"]),
                         {"literal/Bool/scalar/0", "literal/Bool/vector[2]/0,0",
                          "literal/Int64/vector[2]/0,-1"}
                         | {leaf for leaf in rank if leaf.startswith("literal/")})

    def test_mean_denominator_matches_typed_replay(self):
        recipe = self.recipes["mean-from-bounded-denominator"]
        numerator, *denominator, quotient = recipe["steps"]
        self.assertEqual(numerator, ["numerator", "controls (plus insert) source"])
        self.assertEqual(quotient, ["quotient", "numerator divide denominator"])
        runner = runpy.run_path(str(self.directory.parent / "mean-dyad-bounded.py"))
        typed_steps = runner["steps"](recipe["trial"]["file"], 3)
        self.assertEqual(denominator, [list(step) for step in typed_steps])
        body = ledger.staged_leaves({**recipe, "steps": denominator}, self.asts, self.leaves)
        self.assertEqual(len(body), 23)
        self.assertEqual(set(recipe["body_leaves"]) - body, {"DIVIDE/D", "modifier/INSERT/D"})
        self.assertEqual(self.controls["mean-dyad"], ["DIVIDE/D", "PLUS/D", "TALLY/D", "modifier/INSERT/D"])
        self.assertEqual(recipe["rank_adapter"], "right rank _ 1 _")
        source = (self.directory.parent / "mean-dyad-bounded.mojo").read_text().splitlines()
        self.assertIn("comptime Bounded = Fork[Insert[Plus], Divide, Rank[Denominator[True], Int.MAX, 1, Int.MAX]]",
                      source)
        self.assertIn("comptime Legacy = Fork[Insert[Plus], Divide, Rank[Denominator[False], Int.MAX, 1, Int.MAX]]",
                      source)
        start = source.index("struct Denominator[bounded: Bool](Verb):")
        end = next(index for index in range(start + 1, len(source)) if source[index].startswith("comptime "))
        denominator_verb = source[start:end]
        dyad = denominator_verb.index("    def dyad(x: Noun, y: Noun) raises -> Noun:")
        end_dyad = denominator_verb.index("    @staticmethod", dyad + 1)
        self.assertEqual(denominator_verb[dyad + 1:end_dyad], [
            "        comptime if Self.bounded:",
            "            return bounded_denominator(x, y)",
            "        else:",
            "            return legacy_denominator(x, y)",
            "",
        ])
        self.assertFalse(recipe.get("value_certified"))

    def test_uniform_copy_matches_authored_phrase_and_adds_one_literal(self):
        recipe = self.recipes["copy-uniform-assembly"]
        self.assertEqual(recipe["form"], "callable")
        self.assertEqual(recipe["adapter_leaves"], [])
        source = (self.directory.parent / "copy-assembly-rank.mojo").read_text()
        self.assertIn("comptime DIRECT = " + json.dumps(recipe["phrase"]), source.splitlines())
        self.assertEqual(set(recipe["leaves"]), {
            "DROP/D", "HEAD/D", "LAMINATE/M", "RAVEL_APPEND/D", "RAVEL_APPEND/M",
            "SHAPE_RESHAPE/D", "SHAPE_RESHAPE/M", "TIMES/D", "modifier/INSERT/M",
            "modifier/RANK/D", "literal/Int64/scalar/2", "literal/Int64/vector[2]/0,-1",
        })
        self.assertEqual(set(recipe["leaves"]) - set(self.data["baseline_leaves"]),
                         {"literal/Int64/vector[2]/0,-1"})
        self.assertFalse(recipe.get("value_certified"))

    def test_numpy_average_comparison_bills_stay_outside_proposal(self):
        controls = {c["id"]: c for c in self.data["controls"] if c.get("comparison")}
        self.assertEqual(len(controls), 16)
        for mode, literal in (("bare", None), ("first", "literal/Bool/scalar/0"),
                              ("last", "literal/Int64/scalar/-1"), ("ranked", "literal/Int64/scalar/-1")):
            for name, identity, arm in (("average", "NUMPY_AVERAGE", "M"), ("average", "NUMPY_AVERAGE", "D"),
                                        ("average-mean", "NUMPY_MEAN", "M"), ("average-mean", "NUMPY_MEAN", "D")):
                valence = "monad" if arm == "M" else "dyad"
                control = controls[f"{name}-{mode}-{valence}"]
                if (identity, arm) == ("NUMPY_MEAN", "D"):
                    self.assertEqual(control["expected_leaf_error"], "Unsupported valence NUMPY_MEAN/D")
                    self.assertEqual(control["leaves"], [])
                    continue
                expected = {f"{identity}/{arm}"}
                if literal:
                    expected.update({f"modifier/AXIS/{arm}", literal})
                if mode == "ranked":
                    expected.update({f"modifier/RANK/{arm}", "literal/Int64/scalar/2"})
                self.assertEqual(set(control["leaves"]), expected)
                self.assertEqual(self.targets[f"{identity}/{arm}"]["proposal"], ledger.Status.RETAINED.value)
        self.assertNotIn("literal/Int64/scalar/-1", self.data["proposal_leaves"])

    def test_certified_monadic_values_preserve_original_sugar_dependencies(self):
        tally = self.recipes["leading-count-no-append"]
        self.assertEqual(tally["form"], "callable")
        self.assertEqual(tally["reach"], ledger.Reach.MONADIC.value)
        self.assertEqual(tally["claim"], ledger.Evidence.SOURCE.value)
        self.assertEqual(set(tally["leaves"]),
                         {"HEAD/M", "LESS/D", "PLUS/D", "SHAPE_RESHAPE/M", "literal/Bool/scalar/1"})
        self.assertEqual(set(self.recipes["mean-from-leading-count"]["leaves"]) - set(tally["leaves"]),
                         {"DIVIDE/D", "modifier/INSERT/M"})
        self.assertEqual(self.recipes["transpose-gather"]["claim"], ledger.Evidence.FIXTURE.value)
        for name, recipe in (("TALLY/M", tally), ("mean/M", self.recipes["mean-from-leading-count"])):
            target = self.targets[name]
            self.assertEqual(target["proposal"], ledger.Status.BOUNDED.value)
            self.assertEqual(target["value_proposal"], ledger.Status.CERTIFIED_VALUE.value)
            self.assertEqual(target["value_leaves"], recipe["leaves"])
        self.assertIn("TALLY/M", self.targets["mean/M"]["leaves"])
        self.assertEqual(self.targets["mean/M"]["unresolved_value_dependencies"], [])
        self.assertEqual(self.targets["mean/D"]["unresolved_value_dependencies"], ["TALLY/D"])

    def test_fail_closed_for_recipe_cycles(self):
        with self.assertRaisesRegex(ValueError, "Cyclic recipe reference: a -> b -> a"):
            ledger.resolve_recipes([{"id": "a", "extends": "b"}, {"id": "b", "extends": "a"}])
        asts = {**self.asts, "recipe:square-reflex": self.asts["word:square"]}
        with self.assertRaisesRegex(ValueError, "depends on withheld targets.*SQUARE/M"):
            ledger.build(asts, self.kinds, self.scientific, self.ordinary, self.symbols, self.config)
        recipe = self.recipes["transpose-packed"]
        with self.assertRaisesRegex(ValueError, "Unbound noun"):
            ledger.staged_leaves({**recipe, "steps": recipe["steps"][::-1]}, self.asts, self.leaves)
        with self.assertRaisesRegex(ValueError, "Duplicate assignment"):
            ledger.staged_leaves({**recipe, "steps": recipe["steps"] * 2}, self.asts, self.leaves)

    def test_withholding_rejects_non_leaf_verb_targets(self):
        for unsupported in ("modifier/FLOOD/D", "RIGHT/M", "mean/D"):
            config = {**self.config, "withheld": [*self.config["withheld"], unsupported]}
            with self.subTest(target=unsupported), self.assertRaisesRegex(
                ValueError, "Only retained verb arms.*" + unsupported
            ):
                ledger.build(self.asts, self.kinds, self.scientific, self.ordinary, self.symbols, config)

    def test_manifest_pins_recipe_evidence_and_direct_runtime_dependencies(self):
        manifest = json.loads((self.directory / "outputs/manifest.json").read_bytes())
        sources = ledger.manifest_sources(self.config["recipes"], self.config["control_evidence"])
        self.assertEqual(set(manifest["sources"]), set(sources))
        self.assertTrue({
            "src/mojj/numpy_flip.mojo", "src/mojj/numpy_permutations.mojo", "src/mojj/_numpy_layout.mojo",
            "src/mojj/array_modifiers.mojo", "src/mojj/_verb_base.mojo", "src/mojj/nouns.mojo",
            "src/mojj/_noun_storage.mojo", "src/mojj/numpy_unary.mojo", "src/mojj/_unary_word.mojo",
            "src/mojj/numpy_average.mojo", "src/mojj/_mapped_numpy_sum.mojo", "src/mojj/numpy_reductions.mojo",
        } <= set(sources))
        for recipe in self.config["recipes"]:
            for path in recipe["evidence"]:
                source = (self.directory / path).resolve(strict=True).relative_to(ledger.ROOT)
                self.assertIn(str(source), manifest["sources"])
        missing = {**self.config["recipes"][0], "evidence": ["missing-evidence.mojo"]}
        with self.assertRaises(FileNotFoundError):
            ledger.manifest_sources([missing])

    def test_typed_transpose_drift_fails_before_billing(self):
        recipe = self.recipes["transpose-gather-dyad"]
        native = (self.directory / recipe["typed_replay"]["file"]).read_text()
        ledger.verify_typed_replay(recipe, native)
        edits = (
            ("(ravel axes) gather axisRange", "axes gather axisRange"),
            ("iota times insert safeOut", "iota plus insert safeOut"),
            ("return permute(env)", 'return env.lookup("source")'),
        )
        for original, replacement in edits:
            changed = native.replace(original, replacement)
            self.assertNotEqual(changed, native)
            with self.subTest(stage=original), self.assertRaisesRegex(
                ValueError, "Typed replay differs from billed stages for transpose-gather-dyad"
            ):
                ledger.verify_typed_replay(recipe, changed)

    def test_typed_transpose_proof_cannot_be_omitted(self):
        recipe_sources = json.loads((self.directory / "recipes.json").read_bytes())["recipes"]
        for name in ("transpose-packed", "transpose-gather-monad", "transpose-gather-dyad"):
            recipes = [recipe.copy() for recipe in recipe_sources]
            recipe = next(recipe for recipe in recipes if recipe["id"] == name)
            del recipe["typed_replay"]
            with self.subTest(recipe=name), self.assertRaisesRegex(
                ValueError, f"Recipe {name} requires typed_replay evidence"
            ):
                ledger.resolve_recipes(recipes)

    def test_reproduction_detects_crlf_changes(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            name = "generated.txt"
            outputs = {name: b"alpha\nbeta\n"}
            path = root / name
            path.write_bytes(outputs[name])
            ledger.check_outputs(root, outputs)
            before = ledger.source_hashes(root, [name])
            path.write_bytes(b"alpha\r\nbeta\r\n")
            self.assertNotEqual(before, ledger.source_hashes(root, [name]))
            with self.assertRaisesRegex(SystemExit, "Stale outputs: generated.txt"):
                ledger.check_outputs(root, outputs)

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
