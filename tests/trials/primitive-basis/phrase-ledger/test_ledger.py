"""Focused census/leaf controls; ledger.py --check separately reruns Mojo."""
import json
from pathlib import Path
import re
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

    def test_derived_word_candidates(self):
        self.assertTrue({"sum", "mean", "sin", "cos", "dot"} <= self.ordinary)

    def test_parser_population_and_snapshot(self):
        requests = ledger.requests_for(self.ordinary, self.scientific, self.symbols, self.config)
        self.assertEqual(set(requests), set(self.asts))
        self.assertEqual(self.data, json.loads((self.directory / "outputs/ledger.json").read_text()))
        expected = dict(scientific_spellings=121, ordinary_word_candidates=96,
                        accepted_verb_modifier_spellings=262, primitive_verb_identities=163,
                        primitive_verb_targets=191, modifier_schemas=13, modifier_targets=23,
                        primitive_verb_spellings=231, modifier_spellings=26,
                        sugar_spellings=5, sugar_targets=7, target_rows=221,
                        baseline_leaves=206, withheld_targets=8, retained_without_recipe_literals=198,
                        proposal_leaves=202, unresolved_value_targets=5, unresolved_proposal_targets=10)
        for key, count in expected.items():
            self.assertEqual(self.data["counts"][key], count, key)
        self.assertEqual(len(self.targets), len(self.data["targets"]))
        self.assertEqual(sum(t["kind"] == "sugar" for t in self.targets.values()), 7)

    def test_spellings_select_only_their_own_arms(self):
        for target, aliases in {
            "SQUARE/M": {"square", "*:"}, "SQUARE/D": {"nand", "*:"},
            "TALLY/M": {"tally", "#"}, "TALLY/D": {"copy", "filter", "#"},
            "SHAPE_RESHAPE/M": {"shape", "$"}, "SHAPE_RESHAPE/D": {"reshape", "$"},
            "RAVEL_APPEND/M": {"ravel", ","}, "RAVEL_APPEND/D": {"append", ","},
            "SIGN/M": {"sign", "*"}, "TIMES/M": {"times"}, "TIMES/D": {"times", "*"},
        }.items():
            self.assertEqual(aliases, set(self.targets[target]["spellings"]))
        for word, arm in (("nand", ledger.Valence.MONAD), ("tally", ledger.Valence.DYAD)):
            with self.assertRaisesRegex(ValueError, "Unsupported valence"):
                self.leaves.expression(self.asts["word:" + word], arm)
        self.assertIn("CURTAIL/M", self.targets)
        self.assertNotIn("CURTAIL/D", self.targets)
        self.assertIn("NUMPY_AVERAGE/D", self.targets)
        self.assertEqual(self.targets["MATMUL/D"]["proposal"], ledger.Status.RETAINED.value)
        self.assertFalse(any(t["kind"] == "CAP" for t in self.targets.values()))

    def test_inventory_distinguishes_glyph_arms(self):
        verbs = {("SIGN", "TIMES", "M"): {"sign", "*"},
                 ("TIMES", "TIMES", "D"): {"times", "*"},
                 ("TIMES", "TIMES", "M"): {"times"}}
        result = ledger.inventory_reconciliation(verbs, {}, {}, "| `*` | MD |")
        self.assertEqual(result["rows"][0]["identity"], "SIGN/TIMES")
        self.assertEqual(result["parser_targets_absent_from_inventory"], ["TIMES/M"])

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
                    "checked-copy-constructed-zero": 26, "mean-from-checked-copy-constructed-zero": 28,
                    "average-via-transpose": 2, "transpose-gather": 13, "transpose-take": 12, "transpose-numpy-alias": 1,
                    "copy-uniform-assembly": 12, "mean-from-bounded-denominator": 27,
                    "mean-from-bounded-denominator-constructed-zero": 27,
                    "transpose-packed": 16, "transpose-packed-callable": 16,
                    "transpose-gather-monad": 21, "transpose-gather-dyad": 26,
                    "transpose-axis-order": 25, "transpose-positions": 23,
                    "fixed-axis-flipud": 3, "fixed-axis-fliplr": 3, "conjugate-via-real": 1,
                    "greater-via-reflected-less": 1, "greater-equal-via-reflected-less-equal": 1,
                    "greater-named-reflection": 1, "greater-equal-named-reflection": 1}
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
        for arm, recipe_count in (("M", 1), ("D", 4)):
            target = self.targets["mean/" + arm]
            self.assertEqual(target["proposal"], ledger.Status.BOUNDED.value)
            self.assertEqual(len(target["recipes"]), recipe_count)
            self.assertEqual(target["unresolved_dependencies"], ["TALLY/" + arm])
        self.assertEqual(set(self.data["unresolved_proposal_targets"]),
                         set(self.config["withheld"]) | {"mean/M", "mean/D"})
        self.assertEqual(set(self.data["unresolved_value_targets"]),
                         {"SQUARE/D", "DOUBLE/D", "TALLY/D", "TRANSPOSE/D", "mean/D"})
        self.assertFalse(self.data["scope"]["candidate_is_sufficient"])
        self.assertFalse(self.data["scope"]["minimality_proven"])

    def test_obstructions_cover_every_primitive_arm_once(self):
        source = (self.directory.parent / "primitive-obstructions.mojo").read_text()
        for arm, name, count in (("M", "monad", 132), ("D", "dyad", 59)):
            spellings = re.findall(rf'^    {name}\["([^"]+)"\]\(matrix\)$', source, re.MULTILINE)
            targets = {key: target for key, target in self.targets.items()
                       if target["valence"] == arm and target["kind"] != "sugar"
                       and not key.startswith("modifier/")}
            aliases = {word: key for key, target in targets.items() for word in target["spellings"]}
            self.assertEqual(len(targets), count)
            self.assertCountEqual([aliases[word] for word in spellings], list(targets))
        self.assertEqual({key for key in self.targets if key.startswith("modifier/") and
                          key.endswith("/D")}, {f"modifier/{name}/D" for name in (
                              "ATOP", "AXIS", "BIND", "COMPOSE", "DOT", "FLOOD", "INSERT",
                              "PREFIX", "RANK", "REFLEX", "REPEAT", "SUFFIX")})

    def test_conditional_fixed_axis_flip_union(self):
        result = self.data["conditional_fixed_axis"]
        self.assertEqual(result["counts"], {"baseline": 205, "without_recipe_literals": 197,
                                            "expanded": 200})
        expected = {"NUMPY_FLIP/M", "modifier/AXIS/M"}
        for name, axis in (("flipud", 0), ("fliplr", 1)):
            recipe = self.recipes["fixed-axis-" + name]
            self.assertEqual(recipe["status"], ledger.Status.CONDITIONAL.value)
            self.assertEqual(self.targets[recipe["target"]]["proposal"], ledger.Status.RETAINED.value)
            self.assertEqual(set(recipe["leaves"]), expected | {f"literal/Bool/scalar/{axis}"})
        self.assertEqual(set(result["leaves"]), expected | {"literal/Bool/scalar/0", "literal/Bool/scalar/1"})
        combined = self.data["conditional_flips_and_conjugate"]
        self.assertEqual(combined["counts"], {"baseline": 204, "without_recipe_literals": 196,
                                              "expanded": 199})
        self.assertEqual(set(combined["targets"]), set(result["targets"]) | {"numpy_conjugate/M"})
        self.assertEqual(set(combined["leaves"]), set(result["leaves"]) | {"numpy_real/M"})
        self.assertEqual(self.recipes["conjugate-via-real"]["leaves"], ["numpy_real/M"])
        self.assertEqual(self.targets["numpy_conjugate/M"]["proposal"], ledger.Status.RETAINED.value)

    def test_reflected_comparisons_bill_only_the_retained_dyads(self):
        trial = self.directory.parent / "comparison-reflect.mojo"
        source = trial.read_text()
        adapter = ledger.typed_body(source, "def scalar_dyad(x: Noun, y: Noun) raises -> Noun:")
        self.assertEqual(adapter, ["return Self.Retained.scalar_dyad(y, x)"])
        expected = (
            ("greater", "less", "Greater", "Less", "GT", "greater_via_less"),
            ("greater-equal", "less-equal", "GreaterEqual", "LessEqual", "GE", "ge_via_le"),
        )
        leaves = set()
        targets = set()
        for target, leaf, target_type, leaf_type, adapter_name, alias in expected:
            target_id = target.upper().replace("-", "_") + "/D"
            leaf_id = leaf.upper().replace("-", "_") + "/D"
            inline = self.recipes[f"{target}-via-reflected-{leaf}"]
            named = self.recipes[f"{target}-named-reflection"]
            for recipe in (inline, named):
                self.assertEqual(recipe["target"], target_id)
                self.assertEqual(recipe["trial"], {"file": "comparison-reflect.mojj", "verb": alias})
                self.assertEqual(recipe["phrase"], leaf.replace("-", "_") + " reflex")
                self.assertEqual(recipe["leaves"], [leaf_id])
                self.assertEqual(recipe["adapter_leaves"], [])
                self.assertFalse(recipe.get("value_certified"))
            self.assertIn(f"comptime {adapter_name} = ReflectedArm[{target_type}, {leaf_type}]", source)
            self.assertIn(f'check_pair[{target_type}, {adapter_name}, "{inline["phrase"]}"]', source)
            self.assertEqual(inline["status"], ledger.Status.BOUNDED.value)
            self.assertEqual(inline["reach"], ledger.Reach.DIRECT.value)
            self.assertEqual(named["status"], ledger.Status.CONDITIONAL.value)
            self.assertEqual(named["reach"], ledger.Reach.NAMED_DYAD.value)
            self.assertEqual(self.targets[target_id]["proposal"], ledger.Status.RETAINED.value)
            leaves.add(leaf_id)
            targets.add(target_id)
        self.assertEqual(self.data["unions"]["reflected-comparison-dyads"], sorted(leaves))
        self.assertEqual(self.data["conditional_reflected_comparisons"], {
            "targets": sorted(targets), "leaves": sorted(leaves),
            "counts": {"baseline": 204, "without_recipe_literals": 196, "expanded": 200},
        })
        combined = self.data["conditional_named_delegations"]
        previous = self.data["conditional_flips_and_conjugate"]
        self.assertEqual(set(combined["targets"]), set(previous["targets"]) | targets)
        self.assertEqual(set(combined["leaves"]), set(previous["leaves"]) | leaves)
        self.assertEqual(combined["counts"], {"baseline": 202, "without_recipe_literals": 194,
                                              "expanded": 197})
        for target in ("GREATER_EQUAL/M", "LESS_EQUAL/M"):
            self.assertEqual(self.targets[target]["proposal"], ledger.Status.RETAINED.value)
            self.assertNotIn(target, combined["targets"])

    def test_stage_and_rank_adapter_costs(self):
        rank = {"modifier/RANK/D",
                "literal/Float64/vector[3]/0x7ff0000000000000,0x3ff0000000000000,0x7ff0000000000000"}
        for name, body_count in {"checked-copy": 25, "mean-from-checked-copy": 27,
                                 "mean-from-bounded-denominator": 25,
                                 "transpose-gather-dyad": 24, "transpose-axis-order": 23,
                                 "transpose-positions": 21}.items():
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

    def test_constructed_zero_recipes_match_actual_transformed_fixtures(self):
        source_dir = self.directory.parent
        runner = runpy.run_path(str(source_dir / "copy-literal.py"))
        copy = self.recipes["checked-copy-constructed-zero"]
        mean = self.recipes["mean-from-checked-copy-constructed-zero"]
        bounded = self.recipes["mean-from-bounded-denominator-constructed-zero"]
        for recipe, trial, quotient in ((copy, "copy-checked", False),
                                        (bounded, "mean-dyad-bounded", True)):
            original = (source_dir / (trial + ".mojj")).read_text()
            variant = runner["transformed"](original)
            replay = runner["stages"](variant, trial, include_quotient=quotient)
            self.assertEqual(recipe["steps"], [list(step) for step in replay])
        numerator, *copy_stages, quotient = mean["steps"]
        self.assertEqual(copy_stages, copy["steps"])
        self.assertEqual(numerator, ["numerator", "controls (plus insert) source"])
        self.assertEqual(quotient, ["quotient", "numerator divide result"])
        typed = (source_dir / "copy-checked.mojo").read_text()
        self.assertEqual(ledger.typed_body(typed, "def replay_mean(controls: Noun, source: Noun) raises -> Noun:"), [
            'var numerator = Expr["plus insert"].dyad(controls, source)',
            'return Expr["divide"].dyad(numerator, RankedCopy.dyad(controls, source))',
        ])
        rank = set(self.recipes["checked-copy"]["adapter_leaves"])
        vector = {"literal/Bool/vector[2]/0,0"}
        for recipe, old_name, body_count, added in (
            (copy, "checked-copy", 24, set()),
            (mean, "mean-from-checked-copy", 26, set()),
            (bounded, "mean-from-bounded-denominator", 25, {"RAVEL_APPEND/D"}),
        ):
            with self.subTest(recipe=recipe["id"]):
                body = set(recipe["body_leaves"])
                old_body = set(self.recipes[old_name]["body_leaves"])
                self.assertEqual(len(body), body_count)
                self.assertEqual(old_body - body, vector)
                self.assertEqual(body - old_body, added)
                self.assertTrue(body.isdisjoint({"TALLY/M", "TALLY/D"}))
                self.assertEqual(set(recipe["adapter_leaves"]), rank)
                self.assertFalse(recipe.get("value_certified"))
        body = ledger.staged_leaves({**bounded, "steps": bounded["steps"][1:-1]},
                                    self.asts, self.leaves)
        self.assertEqual(len(body), 23)
        self.assertEqual(set(bounded["body_leaves"]) - body, {"DIVIDE/D", "modifier/INSERT/D"})
        self.assertTrue(vector <= set(self.data["proposal_leaves"]))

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
        self.assertEqual(len(controls), 17)
        self.assertEqual(set(controls["average-empty-take"]["leaves"]),
                         {"NUMPY_TAKE/D", "literal/Bool/scalar/0", "SHAPE_RESHAPE/M", "NUMPY_MEAN/M"})
        self.assertEqual(set(self.recipes["average-via-transpose"]["leaves"]),
                         {"NUMPY_TRANSPOSE/M", "NUMPY_MEAN/M"})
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
        certified = {"TALLY/M": "leading-count-no-append", "mean/M": "mean-from-leading-count",
                     "SQUARE/M": "square-atomic", "DOUBLE/M": "double-atomic",
                     "TRANSPOSE/M": "transpose-packed-callable",
                     "NUMPY_AVERAGE/M": "average-via-transpose"}
        self.assertEqual({r["id"] for r in self.recipes.values() if r.get("value_certified")},
                         set(certified.values()))
        for name, recipe_id in certified.items():
            recipe = self.recipes[recipe_id]
            target = self.targets[name]
            expected = ledger.Status.RETAINED if name == "NUMPY_AVERAGE/M" else ledger.Status.BOUNDED
            self.assertEqual(target["proposal"], expected.value)
            self.assertEqual(target["value_proposal"], ledger.Status.CERTIFIED_VALUE.value)
            self.assertEqual(target["value_leaves"], recipe["leaves"])
        self.assertIn("TALLY/M", self.targets["mean/M"]["leaves"])
        self.assertEqual(self.targets["mean/M"]["unresolved_value_dependencies"], [])
        self.assertEqual(self.targets["mean/D"]["unresolved_value_dependencies"], ["TALLY/D"])

    def test_only_rank_preserving_monadic_recipes_can_be_certified(self):
        for bad_id in ("square-reflex", "nand-via-and", "transpose-packed", "fixed-axis-flipud"):
            recipes = [{**r, "value_certified": r["id"] == bad_id}
                       for r in self.config["recipes"]]
            with self.subTest(recipe=bad_id), self.assertRaisesRegex(
                ValueError, "Invalid monadic value certificate: " + bad_id
            ):
                ledger.build(self.asts, self.kinds, self.scientific, self.ordinary,
                             self.symbols, {**self.config, "recipes": recipes})

    def test_packed_transpose_uses_the_billed_callable(self):
        recipe = self.recipes["transpose-packed-callable"]
        self.assertEqual(recipe["leaves"], self.recipes["transpose-packed"]["leaves"])
        self.assertEqual(len(self.asts["recipe:" + recipe["id"]].nodes), 44)
        source = (self.directory.parent / "transpose-packed-callable.mojo").read_text()
        self.assertIn("comptime PACKED = " + json.dumps(recipe["phrase"]), source.splitlines())
        self.assertIn("assert_same(Expr[PACKED].monad(source), Transpose.monad(source))", source)

    def test_all_inline_candidates_have_a_substitution_counterexample(self):
        candidates = [r for r in self.recipes.values()
                      if r["target"] in self.data["unresolved_proposal_targets"]
                      and r["form"] == "callable"]
        # The remaining one-node alias fails on rank 65 in the native replay.
        self.assertEqual({r["id"] for r in candidates if "parser_context" not in r},
                         {"transpose-numpy-alias"})
        for recipe in candidates:
            if "parser_context" in recipe:
                self.assertIn(recipe["parser_context"]["native"],
                              self.targets[recipe["target"]]["spellings"])

    def test_fail_closed_for_recipe_cycles(self):
        with self.assertRaisesRegex(ValueError, "Cyclic recipe reference: a -> b -> a"):
            ledger.resolve_recipes([{"id": "a", "extends": "b"}, {"id": "b", "extends": "a"}])
        asts = {**self.asts, "recipe:square-reflex": self.asts["word:square"]}
        with self.assertRaisesRegex(ValueError, "depends on withheld targets.*SQUARE/M"):
            ledger.build(asts, self.kinds, self.scientific, self.ordinary, self.symbols, self.config)
        by_id = {recipe["id"]: recipe.copy() for recipe in self.config["recipes"]}
        by_id["checked-copy-constructed-zero"]["extends"] = "mean-from-checked-copy-constructed-zero"
        with self.assertRaisesRegex(ValueError, "Cyclic recipe reference: checked-copy-constructed-zero "
                                    "-> mean-from-checked-copy-constructed-zero -> checked-copy-constructed-zero"):
            ledger.resolve_recipes(list(by_id.values()))
        asts = {**self.asts, "recipe:greater-named-reflection": self.asts["word:greater"]}
        with self.assertRaisesRegex(ValueError, "greater-named-reflection depends on withheld targets.*GREATER/D"):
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
            "src/mojj/autodiff.mojo", "python/phrase_runtime.mojo", "python/array_runtime.mojo",
            "tests/trials/primitive-basis/copy-literal.py",
            "tests/trials/primitive-basis/comparison-reflect.mojj",
            "tests/trials/primitive-basis/comparison-reflect.mojo",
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

    def test_offset_transposes_bill_the_executed_axis_order(self):
        for name in ("transpose-axis-order", "transpose-positions"):
            recipe = self.recipes[name]
            self.assertIn(name, ledger.REQUIRED_TYPED_REPLAYS)
            native = (self.directory / recipe["typed_replay"]["file"]).read_text()
            ledger.verify_typed_replay(recipe, native)
            for before, after in (("keepOrder) append normalAxes", "keepOrder) append axisRange"),
                                  ("check[dyad]()", "check[other]()")):
                changed = native.replace(before, after)
                self.assertNotEqual(changed, native)
                with self.assertRaisesRegex(ValueError, "Typed replay differs"):
                    ledger.verify_typed_replay(recipe, changed)
        previous = set(self.recipes["transpose-axis-order"]["leaves"])
        current = set(self.recipes["transpose-positions"]["leaves"])
        self.assertEqual(previous - current, {"NUMPY_SEARCHSORTED/D", "literal/Int64/scalar/2"})
        self.assertFalse(current - previous)

    def test_typed_transpose_proof_cannot_be_omitted(self):
        recipe_sources = json.loads((self.directory / "recipes.json").read_bytes())["recipes"]
        for name in sorted(ledger.REQUIRED_TYPED_REPLAYS):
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
        self.assertEqual(len(inventory["rows"]), 218)  # excludes four legend rows and topic rows
        self.assertEqual(inventory["disposition_counts"],
                         {"host-only": 21, "matched": 196, "syntax-only": 1})
        self.assertEqual(inventory["parser_targets_absent_from_inventory"], [])

    def test_inventory_reports_incorrect_signatures_and_missing_forms(self):
        verbs, modifiers, sugar, *_ = ledger.census(
            self.asts, self.kinds, self.scientific, self.ordinary, self.symbols, self.leaves)
        text = (self.directory.parent / "inventory.md").read_text()
        old = text.replace("| `curtail` | M |", "| `curtail` | D |").replace(
            "| `numpy.average` | MD |", "| `numpy.average` | M |")
        old = "\n".join(line for line in old.splitlines()
                        if not line.startswith(("| `derivative` |", "| `.` |", "| `mean` |")))
        inventory = ledger.inventory_reconciliation(verbs, sugar, modifiers, old)
        self.assertEqual(inventory["disposition_counts"]["signature-differs"], 2)
        self.assertEqual(set(inventory["parser_targets_absent_from_inventory"]),
                         {"CURTAIL/M", "NUMPY_AVERAGE/D", "modifier/DERIVATIVE/M", "modifier/DOT/D",
                          "mean/M", "mean/D"})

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
