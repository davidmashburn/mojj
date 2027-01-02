"""Reference-body inventory controls using a captured live Mojo parser dump."""

from copy import deepcopy
from dataclasses import replace
import json
import unittest

import ledger
import literal_basis
import reference_bodies as references


class ReferenceBodies(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        raw = (references.OUTPUTS / "reference-bodies-parser.tsv").read_text()
        cls.definitions, cls.asts = references.decode(raw)
        cls.leaves = ledger.Leaves(*ledger.discover()[:2])
        cls.constants = literal_basis.phrases(literal_basis.TRIAL.read_text())
        cls.data = references.inventory(cls.definitions, cls.asts, cls.leaves, cls.constants)
        rows = cls.data["definitions"]
        cls.monads = {r["word"]: r for r in rows if r["valence"] == ledger.Valence.MONAD}
        cls.dyads = {r["word"]: r for r in rows if r["valence"] == ledger.Valence.DYAD}
        cls.by_word = cls.dyads | cls.monads

    def test_selected_population_and_generated_outputs(self):
        self.assertEqual(set(self.by_word), {
            "numpy.isfinite", "numpy.isneginf", "numpy.isposinf", "scipy.special.expit",
            "numpy.mean", "numpy.var", "numpy.std", "numpy.any", "numpy.all", "numpy.count_nonzero", "numpy.ptp", "numpy.min", "numpy.max", "numpy.nanmin", "numpy.nanmax", "numpy.deg2rad", "numpy.rad2deg",
            "numpy.isinf", "numpy.isnan", "numpy.logical_not", "numpy.sign", "numpy.angle", "numpy.imag",
            "scipy.special.log_expit", "scipy.special.softplus",
            "increment", "decrement", "square", "double", "halve", "sign", "times", "negate", "divide",
            "plus", "max", "numpy.real", "numpy.positive", "numpy.conjugate",
            "numpy.add", "numpy.subtract", "numpy.divide",
            "numpy.square", "numpy.multiply", "numpy.reciprocal", "numpy.negative", "numpy.signbit",
            "numpy.absolute", "numpy.ceil", "numpy.trunc",
            "iota", "transpose", "numpy.transpose", "numpy.flip", "numpy.flipud", "numpy.fliplr", "numpy.diff",
            "scipy.special.cbrt", "scipy.special.log1p", "scipy.special.i0",
            "numpy.trapezoid", "scipy.integrate.trapezoid",
            "and", "nand", "or", "nor", "equal", "unequal", "less_equal", "greater", "greater_equal", "numpy.minimum", "numpy.maximum", "numpy.take",
            "drop", "behead", "curtail", "head", "tail", "tally", "laminate", "stitch", "reverse",
        })
        self.assertEqual(self.data, json.loads((references.OUTPUTS / "reference-bodies.json").read_text()))
        self.assertEqual(references.markdown(self.data),
                         (references.OUTPUTS / "reference-bodies.md").read_text())

    def test_one_constant_constructs_every_typed_literal(self):
        basis = self.data["literal_basis"]
        expected = {r["id"] for r in self.data["terminals"] if not r["id"].startswith("literal/")}
        expected.add("literal/Float64/scalar/0x400921fb54442d18")
        self.assertEqual(basis["terminal_leaves"], sorted(expected))
        self.assertEqual(len(basis["constructions"]), 9)
        self.assertEqual(len(expected), 24)

    def test_reject_direct_and_hidden_literal_cycles(self):
        for key, replacement in [("stage:zeroBit", "literal:zeroBit"),
                                 ("stage:negativeOne", "stage:two")]:
            with self.subTest(key=key):
                asts = {**self.asts, key: self.asts[replacement]}
                with self.assertRaisesRegex(ValueError, "Cyclic literal"):
                    references.inventory(self.definitions, asts, self.leaves, self.constants)

    def test_require_distinct_literal_fixtures_and_closed_nouns(self):
        for replacement, error in [("literal:oneBit", "Duplicate literal"),
                                   ("stage:zeroBit", "Expected a literal")]:
            asts = {**self.asts, "literal:zeroBit": self.asts[replacement]}
            with self.assertRaisesRegex(ValueError, error):
                references.inventory(self.definitions, asts, self.leaves, self.constants)
        asts = {**self.asts, "stage:circleRatio": self.asts["stage:oneFloat"]}
        with self.assertRaisesRegex(ValueError, "Unbound noun"):
            references.inventory(self.definitions, asts, self.leaves, self.constants)

    def test_reject_incomplete_literal_coverage_and_dead_assignments(self):
        missing = "literal:angleTable"
        sources = {k: v for k, v in self.constants.items() if k != missing}
        asts = {k: v for k, v in self.asts.items() if k != missing}
        with self.assertRaisesRegex(ValueError, "differ from the reference terminals"):
            references.inventory(self.definitions, asts, self.leaves, sources)
        sources = {**self.constants, "stage:dead": "0"}
        asts = {**self.asts, "stage:dead": self.asts["literal:zeroBit"]}
        with self.assertRaisesRegex(ValueError, "Unused constant assignments"):
            references.inventory(self.definitions, asts, self.leaves, sources)

    def test_body_leaves_keep_valence_and_literals(self):
        self.assertEqual(self.by_word["numpy.isfinite"]["body_leaves"],
                         ["DOUBLE/D", "numpy_isinf/M", "numpy_isnan/M"])
        self.assertEqual(self.by_word["scipy.special.expit"]["body_leaves"],
                         ["GREATER_EQUAL/M", "numpy_exp/M", "numpy_negative/M", "numpy_reciprocal/M"])
        self.assertEqual(self.by_word["numpy.deg2rad"]["body_leaves"],
                         ["TIMES/D", "literal/Float64/scalar/0x3f91df46a2529d39"])
        self.assertEqual(self.by_word["numpy.rad2deg"]["body_leaves"],
                         ["TIMES/D", "literal/Float64/scalar/0x404ca5dc1a63c1f8"])

    def test_flattened_truth_and_axis_policy(self):
        whole = self.monads["numpy.all"]
        either = self.monads["numpy.any"]
        self.assertEqual(whole["reference_dependencies"], ["AND/D", "UNEQUAL/D"])
        self.assertEqual(either["reference_dependencies"], ["numpy_all/M", "numpy_logical_not/M"])
        expected = sorted([*self.dyads["unequal"]["terminal_leaves"],
                           "RAVEL_APPEND/M", "modifier/INSERT/M"])
        count = self.monads["numpy.count_nonzero"]
        self.assertEqual(count["reference_dependencies"], ["PLUS/D", "UNEQUAL/D"])
        self.assertEqual(count["terminal_leaves"], sorted(set(expected) | set(self.dyads["plus"]["terminal_leaves"])))
        self.assertEqual(whole["terminal_leaves"], expected)
        self.assertEqual(either["terminal_leaves"], expected)
        self.assertNotIn("numpy_all/M", {r["id"] for r in self.data["terminals"]})
        self.assertEqual({word for word, row in self.by_word.items() if row["forwards_axis"]},
                         {"numpy.any", "numpy.std", "numpy.ptp", "numpy.max", "numpy.nanmax",
                          "scipy.integrate.trapezoid"})
        area = self.monads["numpy.trapezoid"]
        self.assertEqual(self.monads["scipy.integrate.trapezoid"]["terminal_leaves"],
                         area["terminal_leaves"])
        self.assertIn("NUMPY_SUM/M", area["terminal_leaves"])
        self.assertNotIn("NUMPY_TRAPEZOID/M", area["terminal_leaves"])
        self.assertEqual(self.data["counts"]["reference_bodies"], 86)
        self.assertEqual(self.data["counts"]["terminal_leaves"], 32)

    def test_whole_population_statistics_share_sum(self):
        mean = self.monads["numpy.mean"]
        variance = self.monads["numpy.var"]
        std = self.monads["numpy.std"]
        self.assertEqual(mean["reference_dependencies"], ["TALLY/M"])
        self.assertEqual(variance["reference_dependencies"], ["NUMPY_MEAN/M", "SQUARE/M"])
        self.assertEqual(std["reference_dependencies"], ["NUMPY_VAR/M"])
        self.assertIn("NUMPY_SUM/M", mean["terminal_leaves"])
        self.assertEqual(set(variance["terminal_leaves"]),
                         set(mean["terminal_leaves"]) | {"TIMES/D", "MINUS/D"})
        self.assertEqual(set(std["terminal_leaves"]),
                         set(variance["terminal_leaves"]) | {"numpy_sqrt/M"})
        self.assertFalse(mean["forwards_axis"] or variance["forwards_axis"])

    def test_reading_order_covers_each_valence_after_its_dependencies(self):
        rows = self.data["definitions"]
        levels = references.definition_levels(reversed(rows))
        ordered = [row for level in levels.values() for row in level]
        self.assertCountEqual([row["id"] for row in ordered], [row["id"] for row in rows])
        seen = set()
        for depth in sorted(levels):
            level = levels[depth]
            for row in level:
                self.assertTrue(set(row["reference_dependencies"]) <= seen, row["word"])
            seen.update(row["id"] for row in level)
        for depth, word in enumerate(("and", "nand", "or", "nor"), start=1):
            self.assertIn(self.dyads[word], levels[depth])

    def test_difference_reuses_end_drops_for_each_row(self):
        diff = self.monads["numpy.diff"]
        self.assertEqual(diff["reference_dependencies"], ["CURTAIL/M", "DROP/M", "UNEQUAL/D"])
        self.assertEqual(diff["phrase"], "(behead minus curtail) rank 1")
        self.assertEqual(diff["integral_phrase"], diff["phrase"])
        self.assertEqual(diff["boolean_phrase"], "(behead unequal curtail) rank 1")
        self.assertFalse(diff["forwards_axis"])

    def test_flat_take_uses_only_gather_and_ravel(self):
        take = self.dyads["numpy.take"]
        self.assertEqual(take["terminal_leaves"], ["GATHER/D", "RAVEL_APPEND/M"])
        self.assertEqual(take["reference_dependencies"], [])
        self.assertFalse(take["forwards_axis"])

    def test_halve_constructs_two_without_an_extra_literal(self):
        self.assertEqual(self.monads["halve"]["terminal_leaves"],
                         sorted([*self.dyads["plus"]["terminal_leaves"], "DIVIDE/D", "literal/Bool/scalar/1"]))
        self.assertNotIn("literal/Float64/scalar/0x3fe0000000000000",
                         {row["id"] for row in self.data["terminals"]})

    def test_negate_uses_only_dyadic_subtraction_and_copying_signs(self):
        row = self.monads["negate"]
        self.assertEqual(row["phrase"], "right numpy.copysign ((0 bind minus) of (1.0 bind numpy.copysign))")
        self.assertEqual(row["integral_phrase"], "0 bind minus")
        self.assertEqual(row["terminal_leaves"], [
            "MINUS/D", "literal/Bool/scalar/0", "literal/Float64/scalar/0x3ff0000000000000",
            "numpy_copysign/D",
        ])
        self.assertEqual(row["body_leaves"], row["terminal_leaves"])
        self.assertEqual(row["reference_dependencies"], [])

    def test_typed_bodies_union_their_alternatives(self):
        negative = self.by_word["numpy.negative"]
        self.assertEqual(negative["phrase"], "negate")
        self.assertEqual(negative["integral_phrase"], "numpy.multiply bind _1")
        self.assertEqual(negative["body_leaves"], [
            "MINUS/M", "NUMPY_MULTIPLY/D", "literal/Int64/scalar/-1",
        ])
        self.assertEqual(negative["reference_dependencies"], ["MINUS/M", "NUMPY_MULTIPLY/D"])
        self.assertEqual(set(negative["terminal_leaves"]), set(self.monads["negate"]["terminal_leaves"])
                         | set(self.dyads["numpy.multiply"]["terminal_leaves"]) | {"literal/Int64/scalar/-1"})
        signbit = self.by_word["numpy.signbit"]
        self.assertEqual(signbit["phrase"], "(less bind 0.0) of (1.0 bind numpy.copysign)")
        self.assertEqual(signbit["integral_phrase"], "less bind 0")
        self.assertEqual(signbit["body_leaves"], [
            "LESS/D", "literal/Bool/scalar/0",
            "literal/Float64/scalar/0x0000000000000000",
            "literal/Float64/scalar/0x3ff0000000000000", "numpy_copysign/D",
        ])
        self.assertEqual(signbit["terminal_leaves"], signbit["body_leaves"])
        self.assertEqual({row["word"] for row in self.data["definitions"] if "integral_phrase" in row},
                         {"numpy.negative", "numpy.add", "numpy.multiply", "numpy.signbit", "negate", "plus", "max",
                          "numpy.absolute", "numpy.ceil", "numpy.trunc", "sign", "numpy.sign", "numpy.diff"})

    def test_ordinary_maximum_reverses_order_after_promotion(self):
        row = self.dyads["max"]
        self.assertEqual(row["phrase"], "negate of ((negate of left) min (negate of right))")
        self.assertEqual(row["integral_phrase"],
                         "(_1 bind minus) of (((_1 bind minus) of left) min ((_1 bind minus) of right))")
        self.assertEqual(row["boolean_phrase"], "or")
        self.assertEqual(row["reference_dependencies"], ["MINUS/M", "OR/D"])

    def test_addition_uses_checked_subtraction_on_both_paths(self):
        add = self.dyads["plus"]
        self.assertEqual(add["phrase"], "left minus (negate of right)")
        self.assertEqual(add["integral_phrase"], "(_1 bind minus) of (((_1 bind minus) of left) minus right)")
        self.assertEqual(add["body_leaves"], ["MINUS/D", "MINUS/M", "literal/Int64/scalar/-1"])
        self.assertEqual(add["reference_dependencies"], ["MINUS/M"])
        self.assertNotIn("PLUS/D", {row["id"] for row in self.data["terminals"]})

    def test_sum_uses_numeric_and_boolean_pairs(self):
        total = self.dyads["numpy.add"]
        self.assertEqual(total["phrase"], "plus")
        self.assertEqual(total["integral_phrase"], total["phrase"])
        self.assertEqual(total["boolean_phrase"], "or")
        self.assertEqual(total["body_leaves"], ["OR/D", "PLUS/D"])
        self.assertEqual(total["reference_dependencies"], ["OR/D", "PLUS/D"])

    def test_product_uses_numeric_and_boolean_pairs(self):
        product = self.dyads["numpy.multiply"]
        self.assertEqual(product["phrase"], "times")
        self.assertEqual(product["integral_phrase"], product["phrase"])
        self.assertEqual(product["boolean_phrase"], "and")
        self.assertEqual(product["body_leaves"], ["AND/D", "TIMES/D"])
        self.assertEqual(product["reference_dependencies"], ["AND/D"])
        self.assertNotIn(product["id"], {row["id"] for row in self.data["terminals"]})

    def test_rounding_expands_its_typed_helpers(self):
        absolute = self.monads["numpy.absolute"]
        self.assertEqual(absolute["integral_phrase"], "right numpy.multiply sign")
        self.assertEqual(absolute["boolean_phrase"], "right")
        self.assertEqual(absolute["reference_dependencies"], ["NUMPY_MULTIPLY/D", "SIGN/M"])
        self.assertEqual(set(absolute["terminal_leaves"]),
                         set(self.monads["sign"]["terminal_leaves"]) |
                         set(self.dyads["numpy.multiply"]["terminal_leaves"]) |
                         {"numpy_copysign/D", "literal/Float64/scalar/0x3ff0000000000000"})
        for word, helper in (("numpy.ceil", "negate"), ("numpy.trunc", "numpy.absolute")):
            row = self.monads[word]
            self.assertEqual(row["integral_phrase"], "right")
            self.assertEqual(row["reference_dependencies"], [self.monads[helper]["id"]])
            self.assertEqual(set(row["terminal_leaves"]),
                             set(self.monads[helper]["terminal_leaves"]) | {"numpy_floor/M"})
        report = references.markdown(self.data)
        self.assertIn("`negate` for Float64<br>`numpy.multiply bind _1` for other accepted inputs", report)
        self.assertIn("includes leaves from every alternative", report)
        self.assertIn("for Int64<br>`right` for Bool", report)

    def test_projection_bodies_add_no_terminal_leaves(self):
        for name in ("plus", "numpy.real", "numpy.positive", "numpy.conjugate"):
            row = self.by_word[name]
            self.assertEqual(row["phrase"], "right")
            self.assertEqual(row["body_leaves"], [])
            self.assertEqual(row["reference_dependencies"], [])
            self.assertEqual(row["terminal_leaves"], [])

    def test_whole_minimum_folds_values_and_signs(self):
        row = self.monads["numpy.min"]
        self.assertFalse(row["forwards_axis"])
        self.assertEqual(row["reference_dependencies"], [])
        self.assertEqual(row["terminal_leaves"], [
            "FLOOR_MIN/D", "RAVEL_APPEND/M", "literal/Float64/scalar/0x3ff0000000000000",
            "modifier/INSERT/M", "numpy_copysign/D",
        ])
        self.assertNotIn("NUMPY_MIN/M", {r["id"] for r in self.data["terminals"]})

    def test_extrema_share_negation_and_retain_distinct_nan_policies(self):
        self.assertEqual(self.by_word["numpy.ptp"]["reference_dependencies"], ["NUMPY_MAX/M", "NUMPY_MIN/M"])
        negative = set(self.monads["numpy.negative"]["terminal_leaves"])
        self.assertEqual(set(self.monads["numpy.ptp"]["terminal_leaves"]), negative | set(self.monads["numpy.min"]["terminal_leaves"]))
        skip = self.monads["numpy.nanmin"]
        self.assertFalse(skip["forwards_axis"])
        self.assertEqual(skip["reference_dependencies"], ["NUMPY_MIN/M", "numpy_all/M", "numpy_isnan/M"])
        self.assertNotIn("numpy_nanmin/M", {r["id"] for r in self.data["terminals"]})
        self.assertEqual(set(self.monads["numpy.nanmax"]["terminal_leaves"]),
                         negative | set(skip["terminal_leaves"]))

    def test_arithmetic_and_logic_expand_independently(self):
        self.assertEqual(self.by_word["scipy.special.expit"]["reference_dependencies"],
                         ["GREATER_EQUAL/M", "numpy_negative/M", "numpy_reciprocal/M"])
        expit = self.by_word["scipy.special.expit"]["terminal_leaves"]
        self.assertIn("DIVIDE/D", expit)
        self.assertNotIn("DIVIDE/M", expit)
        self.assertNotIn("numpy_reciprocal/M", expit)
        self.assertNotIn("numpy_negative/M", expit)
        self.assertTrue(set(self.by_word["numpy.negative"]["terminal_leaves"]) <= set(expit))
        self.assertEqual(self.by_word["numpy.square"]["body_leaves"], ["NUMPY_MULTIPLY/D"])
        self.assertEqual(self.by_word["numpy.square"]["terminal_leaves"],
                         self.dyads["numpy.multiply"]["terminal_leaves"])
        self.assertEqual(self.monads["numpy.reciprocal"]["reference_dependencies"], ["DIVIDE/M"])
        for word in ("numpy.reciprocal", "divide"):
            self.assertEqual(self.monads[word]["terminal_leaves"], ["DIVIDE/D", "literal/Bool/scalar/1"])
        for name in ("cbrt", "log1p", "i0"):
            self.assertEqual(self.by_word[f"scipy.special.{name}"]["terminal_leaves"],
                             [f"numpy_{name}/M"])
        self.assertEqual(self.by_word["increment"]["terminal_leaves"],
                         sorted([*self.dyads["plus"]["terminal_leaves"], "literal/Bool/scalar/1"]))
        self.assertEqual(self.by_word["double"]["terminal_leaves"], self.dyads["plus"]["terminal_leaves"])
        self.assertEqual(self.by_word["square"]["terminal_leaves"], ["TIMES/D"])
        finite = self.by_word["numpy.isfinite"]
        self.assertEqual(finite["reference_dependencies"], ["DOUBLE/D", "numpy_isinf/M", "numpy_isnan/M"])
        self.assertEqual(self.monads["numpy.isneginf"]["reference_dependencies"], ["EQUAL/D", "MINUS/M"])
        self.assertEqual(finite["terminal_leaves"],
                         sorted(set(self.dyads["equal"]["terminal_leaves"]) |
                                set(self.monads["negate"]["terminal_leaves"])))
        self.assertNotIn("literal/Float64/scalar/0xfff0000000000000",
                         {leaf["id"] for leaf in self.data["terminals"]})

    def test_sign_and_multiply_have_distinct_monads(self):
        sign = self.monads["sign"]
        times = self.monads["times"]
        self.assertEqual(sign["id"], "SIGN/M")
        self.assertEqual(sign["integral_phrase"], "(unequal bind 0) minus (double of (less bind 0))")
        self.assertEqual(sign["phrase"], f"(plus bind 0.0) of ({sign['integral_phrase']})")
        self.assertEqual(sign["reference_dependencies"], ["DOUBLE/M", "PLUS/D", "UNEQUAL/D"])
        self.assertEqual(times["id"], "TIMES/M")
        self.assertEqual(times["terminal_leaves"], ["TIMES/D", "literal/Bool/scalar/1"])
        self.assertEqual(self.dyads["laminate"]["reference_dependencies"], ["TALLY/M"])

    def test_paired_gates_expand_in_dependency_order(self):
        self.assertEqual(
            {word: row["reference_dependencies"] for word, row in self.by_word.items()
             if row["paired_bits"]},
            {"and": [], "nand": ["AND/D"], "or": ["SQUARE/D"], "nor": ["OR/D"]})

    def test_two_argument_definitions(self):
        bits = ["LESS/D", "literal/Bool/scalar/1"]
        comparisons = sorted([*bits, "literal/Bool/scalar/0", "literal/Float64/scalar/0x7ff0000000000000"])
        paired_min = sorted([
            "RAVEL_APPEND/D", "modifier/RANK/D", "literal/Bool/scalar/0",
            *self.monads["numpy.min"]["terminal_leaves"],
        ])
        self.assertNotIn("numpy_minimum/D", {r["id"] for r in self.data["terminals"]})
        self.assertIn("numpy_minimum/D", self.dyads["numpy.maximum"]["reference_dependencies"])
        expected = {
            "plus": sorted([*self.monads["negate"]["terminal_leaves"], "literal/Int64/scalar/-1"]),
            "max": sorted(set(bits) | set(self.dyads["plus"]["terminal_leaves"]) | {"FLOOR_MIN/D"}),
            "and": bits, "nand": bits, "or": bits, "nor": bits,
            "equal": comparisons, "unequal": comparisons, "less_equal": comparisons,
            "greater": ["LESS/D"],
            "greater_equal": comparisons,
            "numpy.minimum": paired_min,
            "numpy.add": sorted(set(bits) | set(self.dyads["plus"]["terminal_leaves"])),
            "numpy.subtract": ["MINUS/D"],
            "numpy.divide": ["DIVIDE/D"],
            "numpy.multiply": ["LESS/D", "TIMES/D", "literal/Bool/scalar/1"],
            "numpy.take": ["GATHER/D", "RAVEL_APPEND/M"],
            "numpy.maximum": sorted(set(self.monads["numpy.negative"]["terminal_leaves"]) | set(paired_min)),
            "drop": sorted(set(comparisons) | {
                "HEAD/D", "GATHER/D", "SHAPE_RESHAPE/M", "RAVEL_APPEND/D", "TIMES/D",
                "MINUS/D", "literal/Int64/scalar/-1", "numpy_copysign/D", "literal/Bool/scalar/0",
                "literal/Float64/scalar/0x0000000000000000",
                "literal/Float64/scalar/0x3ff0000000000000",
            }),
            "stitch": ["RAVEL_APPEND/D", "literal/Int64/scalar/-1", "modifier/RANK/D"],
            "laminate": [
                "GATHER/D", "HEAD/D", "LESS/D", "RAVEL_APPEND/D", "RAVEL_APPEND/M",
                "SHAPE_RESHAPE/D", "SHAPE_RESHAPE/M",
                "literal/Bool/scalar/0", "literal/Bool/scalar/1",
            ],
        }
        self.assertEqual(
            {word: row["terminal_leaves"] for word, row in self.dyads.items()}, expected)
        self.assertEqual(self.monads.keys() & self.dyads.keys(), {"stitch", "laminate", "plus"})
        self.assertEqual(len(self.monads) + len(self.dyads), len(self.data["definitions"]))
        self.assertEqual(self.by_word["greater_equal"]["id"], "GREATER_EQUAL/D")

    def test_masks_share_equality_and_order(self):
        self.assertEqual(self.by_word["numpy.isnan"]["reference_dependencies"], ["UNEQUAL/D"])
        self.assertEqual(self.by_word["numpy.logical_not"]["terminal_leaves"],
                         self.dyads["equal"]["terminal_leaves"])
        self.assertEqual(self.dyads["equal"]["reference_dependencies"],
                         ["AND/D", "DOUBLE/D", "GREATER/D", "OR/D"])
        self.assertEqual(self.by_word["greater_equal"]["reference_dependencies"], ["LESS_EQUAL/D"])
        self.assertEqual(self.by_word["less_equal"]["reference_dependencies"], ["EQUAL/D", "OR/D"])

    def test_selection_tables_preserve_type_and_order(self):
        sign = self.by_word["numpy.sign"]["terminal_leaves"]
        angle = self.by_word["numpy.angle"]["terminal_leaves"]
        self.assertEqual(self.monads["numpy.sign"]["integral_phrase"], "sign")
        self.assertIn("SIGN/M", self.monads["numpy.sign"]["reference_dependencies"])
        self.assertIn("literal/Float64/vector[2]/0x0000000000000000,0x400921fb54442d18", angle)
        self.assertTrue({"GATHER/D", "modifier/RANK/M"} <= set(sign) & set(angle))
        self.assertIn("numpy_signbit/M", self.monads["numpy.angle"]["reference_dependencies"])
        # Sign uses double and plus. Their Float64 addition negates via copysign.
        self.assertNotIn("numpy_copysign/D", self.monads["numpy.sign"]["body_leaves"])
        self.assertIn("numpy_copysign/D", sign)
        self.assertEqual(self.by_word["numpy.imag"]["reference_dependencies"], ["HEAD/M"])

    def test_log_sigmoid_shares_the_softplus_correction(self):
        sigmoid = self.monads["scipy.special.log_expit"]
        self.assertIn("numpy_minimum/D", sigmoid["reference_dependencies"])
        self.assertIn("MINUS/M", sigmoid["reference_dependencies"])
        self.assertTrue({"numpy_exp/M", "numpy_log1p/M", "MINUS/D"} <= set(sigmoid["terminal_leaves"]))
        self.assertNotIn("scipy_special_log_expit/M", {row["id"] for row in self.data["terminals"]})
        self.assertEqual(self.monads["scipy.special.softplus"]["terminal_leaves"],
                         sorted(set(self.monads["numpy.negative"]["terminal_leaves"]) |
                                set(sigmoid["terminal_leaves"])))

    def test_tally_depends_on_head_through_take_and_gather(self):
        tally = self.by_word["tally"]
        self.assertIn("HEAD/M", tally["body_leaves"])
        self.assertEqual(self.by_word["head"]["body_leaves"], [
            "GATHER/D", "HEAD/D", "literal/Bool/scalar/0", "literal/Bool/scalar/1",
        ])
        self.assertEqual(self.by_word["tail"]["body_leaves"], [
            "GATHER/D", "HEAD/D", "literal/Bool/scalar/0", "literal/Int64/scalar/-1",
        ])
        self.assertEqual(self.by_word["behead"]["body_leaves"],
                         ["DROP/D", "literal/Bool/scalar/1"])
        self.assertEqual(tally["terminal_leaves"], [
            "GATHER/D", "HEAD/D", "RAVEL_APPEND/D", "SHAPE_RESHAPE/M",
            "literal/Bool/scalar/0", "literal/Bool/scalar/1",
        ])

    def test_drop_uses_take_without_a_cycle_through_behead(self):
        drop = self.dyads["drop"]
        self.assertIn("HEAD/D", drop["body_leaves"])
        self.assertIn("TALLY/M", drop["reference_dependencies"])
        for word in ("behead", "curtail"):
            self.assertEqual(self.monads[word]["reference_dependencies"], ["DROP/D"])
            self.assertNotIn("DROP/D", self.monads[word]["terminal_leaves"])

    def test_signed_digits_need_no_index_generator(self):
        row = self.monads["iota"]
        self.assertEqual(row["reference_dependencies"], [
            "DROP/M", "GREATER_EQUAL/M", "PLUS/D", "TAIL/M", "TALLY/M", "numpy_absolute/M",
        ])
        self.assertTrue({"FLOOR_MIN/D", "modifier/INSERT/M", "modifier/INSERT/D"}
                        .issubset(row["terminal_leaves"]))
        for name in ("IOTA/M", "REVERSE_ROTATE/M", "numpy_cumsum/M", "modifier/PREFIX/M"):
            self.assertNotIn(name, row["terminal_leaves"])

    def test_reverse_uses_signed_iota_and_the_leading_dimension(self):
        reverse = self.by_word["reverse"]
        self.assertEqual(reverse["reference_dependencies"], ["DROP/M", "IOTA/M", "MINUS/M", "TALLY/M"])
        self.assertTrue({"MINUS/D", "modifier/INSERT/D", "GATHER/D"}.issubset(reverse["terminal_leaves"]))
        self.assertNotIn("REVERSE_ROTATE/M", reverse["terminal_leaves"])

    def test_transpose_builds_the_address_grid(self):
        transpose = self.monads["transpose"]
        numpy = self.monads["numpy.transpose"]
        self.assertEqual(numpy["reference_dependencies"], ["TRANSPOSE/M"])
        self.assertEqual(transpose["reference_dependencies"], ["IOTA/M", "PLUS/D", "REVERSE_ROTATE/M"])
        self.assertEqual(numpy["terminal_leaves"], transpose["terminal_leaves"])
        self.assertNotIn("TRANSPOSE/M", transpose["terminal_leaves"])
        self.assertEqual(set(transpose["terminal_leaves"]), set(self.monads["reverse"]["terminal_leaves"])
                         | set(self.dyads["plus"]["terminal_leaves"]) | {"modifier/INSERT/D", "modifier/INSERT/M"})

    def test_axis_flips_share_the_leading_reverse_body(self):
        reverse = self.by_word["reverse"]["terminal_leaves"]
        for word in ("numpy.flip", "numpy.flipud", "numpy.fliplr"):
            self.assertEqual(self.by_word[word]["reference_dependencies"], ["REVERSE_ROTATE/M"])
        self.assertFalse(self.by_word["numpy.flip"]["forwards_axis"])
        self.assertEqual(self.by_word["numpy.flip"]["terminal_leaves"], reverse)
        self.assertEqual(self.by_word["numpy.flipud"]["terminal_leaves"], reverse)
        self.assertEqual(set(self.by_word["numpy.fliplr"]["terminal_leaves"]),
                         set(reverse) | {"modifier/RANK/M", "literal/Int64/scalar/-1"})

    def test_reverse_dependencies_reconcile_with_terminal_union(self):
        reverse = {row["id"]: set(row["used_by"]) for row in self.data["terminals"]}
        grids = {
            "IOTA/M", "REVERSE_ROTATE/M", "NUMPY_FLIP/M", "NUMPY_FLIPUD/M", "NUMPY_FLIPLR/M",
            "TRANSPOSE/M", "NUMPY_TRANSPOSE/M",
        }
        self.assertNotIn("IOTA/M", reverse)
        self.assertEqual(reverse["modifier/INSERT/D"], grids)
        self.assertEqual(reverse["modifier/INSERT/M"], grids | {
            "STITCH/M", "numpy_all/M", "numpy_any/M", "numpy_count_nonzero/M",
            "numpy_nanmin/M", "numpy_nanmax/M", "NUMPY_MIN/M", "NUMPY_MAX/M",
            "numpy_minimum/D", "numpy_maximum/D", "numpy_ptp/M",
            "scipy_special_log_expit/M", "scipy_special_softplus/M",
        })
        self.assertEqual(reverse["TIMES/D"], {
            "IOTA/M", "TRANSPOSE/M", "NUMPY_TRANSPOSE/M",
            "SQUARE/M", "STITCH/M", "TIMES/M", "numpy_deg2rad/M", "numpy_rad2deg/M",
            "DROP/D", "DROP/M", "CURTAIL/M", "REVERSE_ROTATE/M",
            "NUMPY_FLIP/M", "NUMPY_FLIPUD/M", "NUMPY_FLIPLR/M", "NUMPY_DIFF/M",
            "NUMPY_TRAPEZOID/M", "SCIPY_INTEGRATE_TRAPEZOID/M", "NUMPY_VAR/M", "NUMPY_STD/M",
            "NUMPY_MULTIPLY/D", "numpy_square/M", "numpy_negative/M", "numpy_absolute/M",
            "numpy_trunc/M", "NUMPY_MAX/M", "numpy_maximum/D", "numpy_nanmax/M", "numpy_ptp/M",
            "scipy_special_expit/M", "scipy_special_log_expit/M", "scipy_special_softplus/M",
        })
        self.assertTrue({"numpy_signbit/M", "numpy_angle/M", "MINUS/M",
                         "numpy_negative/M", "REVERSE_ROTATE/M"} <= reverse["numpy_copysign/D"])
        self.assertNotIn("literal/Int64/vector[2]/1,-1", reverse)
        self.assertNotIn("NUMPY_ADD/D", reverse)
        self.assertNotIn("MAGNITUDE_RESIDUE/M", reverse)
        self.assertNotIn("TALLY/D", reverse)
        self.assertNotIn("EQUAL/D", reverse)
        self.assertNotIn("DROP/D", reverse)
        self.assertNotIn("MINUS/M", reverse)
        self.assertNotIn("DIVIDE/M", reverse)
        self.assertNotIn("numpy_negative/M", reverse)
        self.assertNotIn("numpy_signbit/M", reverse)
        for row in self.data["definitions"]:
            self.assertEqual(set(row["terminal_leaves"]),
                             {leaf for leaf, targets in reverse.items() if row["id"] in targets})

    def pair(self):
        definitions = [d for d in self.definitions if d.integral_phrase is None][:2]
        asts = {d.key(part): deepcopy(self.asts[d.key(part)])
                for d in definitions for part in ("target", "body")}
        return list(definitions), asts

    def test_reference_expansion_keeps_direct_edge_and_terminal_closure(self):
        definitions, asts = self.pair()
        first, second = definitions
        definitions[1] = replace(second, phrase=first.word)
        asts[second.key("body")] = asts[first.key("target")]
        rows = references.build(definitions, asts, self.leaves)["definitions"]
        self.assertEqual(rows[1]["body_leaves"], [rows[0]["id"]])
        self.assertEqual(rows[1]["reference_dependencies"], [rows[0]["id"]])
        self.assertEqual(rows[1]["terminal_leaves"], rows[0]["terminal_leaves"])

    def test_boolean_override_requires_its_own_tree_and_tracks_dependencies(self):
        definitions, asts = self.pair()
        first, second = definitions
        definitions[1] = replace(second, integral_phrase=second.phrase, boolean_phrase=first.word)
        asts[second.key("integral")] = asts[second.key("body")]
        with self.assertRaisesRegex(ValueError, "ASTs differ"):
            references.build(definitions, asts, self.leaves)
        asts[second.key("boolean")] = asts[first.key("target")]
        rows = references.build(definitions, asts, self.leaves)["definitions"]
        self.assertEqual(rows[1]["reference_dependencies"], [rows[0]["id"]])
        self.assertEqual(rows[1]["boolean_phrase"], first.word)
        definitions[1] = replace(definitions[1], boolean_phrase=second.word)
        asts[second.key("boolean")] = asts[second.key("target")]
        with self.assertRaisesRegex(ValueError, "Cyclic"):
            references.build(definitions, asts, self.leaves)

    def test_integral_alternative_keeps_both_dependency_closures(self):
        definitions, asts = self.pair()
        first, second = definitions
        baseline = references.build(definitions, asts, self.leaves)["definitions"]
        definitions[1] = replace(second, integral_phrase=first.word)
        asts[second.key("integral")] = asts[first.key("target")]
        rows = references.build(definitions, asts, self.leaves)["definitions"]
        self.assertEqual(rows[1]["body_leaves"], sorted(set(baseline[1]["body_leaves"]) | {rows[0]["id"]}))
        self.assertEqual(rows[1]["reference_dependencies"], [rows[0]["id"]])
        self.assertEqual(rows[1]["terminal_leaves"],
                         sorted(set(baseline[0]["terminal_leaves"]) | set(baseline[1]["terminal_leaves"])))
        self.assertEqual(rows[1]["integral_phrase"], first.word)
        self.assertNotIn("integral_phrase", rows[0])

    def test_reject_self_and_indirect_cycles(self):
        definitions, asts = self.pair()
        first, second = definitions
        asts[first.key("body")] = asts[first.key("target")]
        with self.assertRaisesRegex(ValueError, "Cyclic"):
            references.build(definitions, asts, self.leaves)
        asts[first.key("body")] = asts[second.key("target")]
        asts[second.key("body")] = asts[first.key("target")]
        with self.assertRaisesRegex(ValueError, "Cyclic"):
            references.build(definitions, asts, self.leaves)

    def test_reject_integral_self_and_indirect_cycles(self):
        for indirect in (False, True):
            with self.subTest(indirect=indirect):
                definitions, asts = self.pair()
                first, second = definitions
                definitions[0] = replace(first, integral_phrase=second.word if indirect else first.word)
                asts[first.key("integral")] = asts[(second if indirect else first).key("target")]
                if indirect:
                    definitions[1] = replace(second, integral_phrase=first.word)
                    asts[second.key("integral")] = asts[first.key("target")]
                with self.assertRaisesRegex(ValueError, "Cyclic"):
                    references.build(definitions, asts, self.leaves)

    def test_reject_forward_reference_and_missing_body(self):
        definitions, asts = self.pair()
        first, second = definitions
        asts[first.key("body")] = asts[second.key("target")]
        with self.assertRaisesRegex(ValueError, "Forward reference"):
            references.build(definitions, asts, self.leaves)
        del asts[first.key("body")]
        with self.assertRaisesRegex(ValueError, "differ from the metadata"):
            references.build(definitions, asts, self.leaves)

    def test_reject_integral_forward_reference_and_mismatched_ast(self):
        definitions, asts = self.pair()
        first, second = definitions
        definitions[0] = replace(first, integral_phrase=second.word)
        with self.assertRaisesRegex(ValueError, "differ from the metadata"):
            references.build(definitions, asts, self.leaves)
        asts[first.key("integral")] = asts[second.key("target")]
        with self.assertRaisesRegex(ValueError, "Forward reference"):
            references.build(definitions, asts, self.leaves)
        definitions[0] = first
        with self.assertRaisesRegex(ValueError, "differ from the metadata"):
            references.build(definitions, asts, self.leaves)

    def test_reject_invalid_parse(self):
        for part in ("target", "body", "integral"):
            with self.subTest(part=part):
                definitions, asts = self.pair()
                first = definitions[0]
                if part == "integral":
                    definitions[0] = replace(first, integral_phrase=first.phrase)
                    asts[first.key(part)] = deepcopy(asts[first.key("body")])
                asts[first.key(part)].error = "unclosed group"
                with self.assertRaisesRegex(ValueError, "Invalid reference syntax"):
                    references.build(definitions, asts, self.leaves)

    def test_reject_integral_noun_body(self):
        definitions, asts = self.pair()
        first = definitions[0]
        definitions[0] = replace(first, integral_phrase="0")
        asts[first.key("integral")] = ledger.Ast(0, 2, "")
        with self.assertRaisesRegex(ValueError, "must be verbs"):
            references.build(definitions, asts, self.leaves)

    def test_decode_optional_integral_metadata(self):
        raw = "R\t0\tM\tnumpy.negative\t0\t0\tnegate"
        definitions, _ = references.decode(raw + "\n")
        self.assertIsNone(definitions[0].integral_phrase)
        definitions, _ = references.decode(raw + "\tnumpy.multiply bind _1\n")
        self.assertEqual(definitions[0].integral_phrase, "numpy.multiply bind _1")
        definitions, _ = references.decode(raw + "\tx\tright\n")
        self.assertEqual(definitions[0].boolean_phrase, "right")
        product = "R\t0\tD\tnumpy.multiply\t0\t0\ttimes"
        definitions, _ = references.decode(product + "\ttimes\tand\n")
        self.assertEqual(definitions[0].boolean_phrase, "and")
        addition = "R\t0\tD\tplus\t0\t0\tfloats\tintegers"
        definitions, _ = references.decode(addition + "\n")
        self.assertEqual(definitions[0].integral_phrase, "integers")
        maximum = addition.replace("plus", "max")
        definitions, _ = references.decode(maximum + "\tbits\n")
        self.assertEqual(definitions[0].boolean_phrase, "bits")
        for malformed in (maximum, addition + "\tbits", product + "\ttimes", product + "\tplus\tand",
                          raw + "\t", raw + "\t ", raw + "\tx\ty\tz",
                          raw + "\t\tright", raw + "\tx\t ",
                          raw.replace("\tM\t", "\tD\t") + "\tx"):
            with self.subTest(raw=malformed):
                with self.assertRaisesRegex(ValueError, "Invalid reference metadata"):
                    references.decode(malformed + "\n")

    def test_reject_missing_or_duplicate_metadata(self):
        with self.assertRaisesRegex(ValueError, "No executable"):
            references.decode("")
        raw = "R\t0\tM\tnumpy.any\t1\t0\tnumpy.all\n"
        with self.assertRaisesRegex(ValueError, "Duplicate reference index"):
            references.decode(raw + raw)


if __name__ == "__main__":
    unittest.main()
