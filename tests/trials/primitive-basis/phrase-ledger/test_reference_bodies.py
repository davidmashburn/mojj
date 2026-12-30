"""Reference-body inventory controls using a captured live Mojo parser dump."""

from copy import deepcopy
from dataclasses import replace
import json
import unittest

import ledger
import reference_bodies as references


class ReferenceBodies(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        raw = (references.OUTPUTS / "reference-bodies-parser.tsv").read_text()
        cls.definitions, cls.asts = references.decode(raw)
        cls.leaves = ledger.Leaves(*ledger.discover()[:2])
        cls.data = references.build(cls.definitions, cls.asts, cls.leaves)
        rows = cls.data["definitions"]
        cls.monads = {r["word"]: r for r in rows if r["valence"] == ledger.Valence.MONAD}
        cls.dyads = {r["word"]: r for r in rows if r["valence"] == ledger.Valence.DYAD}
        cls.by_word = cls.dyads | cls.monads

    def test_selected_population_and_generated_outputs(self):
        self.assertEqual(set(self.by_word), {
            "numpy.isfinite", "numpy.isneginf", "numpy.isposinf", "scipy.special.expit",
            "numpy.std", "numpy.any", "numpy.ptp", "numpy.max", "numpy.nanmax", "numpy.deg2rad", "numpy.rad2deg",
            "numpy.isinf", "numpy.isnan", "numpy.logical_not", "numpy.sign", "numpy.angle", "numpy.imag", "scipy.special.softplus",
            "increment", "decrement", "square", "double", "halve", "sign", "times",
            "plus", "numpy.real", "numpy.positive", "numpy.conjugate",
            "numpy.square", "numpy.reciprocal",
            "numpy.transpose", "numpy.flip", "numpy.flipud", "numpy.fliplr",
            "scipy.special.cbrt", "scipy.special.log1p", "scipy.special.i0",
            "scipy.integrate.trapezoid",
            "and", "nand", "or", "nor", "unequal", "less_equal", "greater", "greater_equal", "numpy.maximum",
            "behead", "curtail", "head", "tail", "tally", "laminate", "stitch", "reverse",
        })
        self.assertEqual(self.data, json.loads((references.OUTPUTS / "reference-bodies.json").read_text()))
        self.assertEqual(references.markdown(self.data),
                         (references.OUTPUTS / "reference-bodies.md").read_text())

    def test_body_leaves_keep_valence_and_literals(self):
        self.assertEqual(self.by_word["numpy.isfinite"]["body_leaves"],
                         ["DOUBLE/D", "numpy_isinf/M", "numpy_isnan/M"])
        self.assertEqual(self.by_word["scipy.special.expit"]["body_leaves"],
                         ["GREATER_EQUAL/M", "numpy_exp/M", "numpy_negative/M", "numpy_reciprocal/M"])
        self.assertEqual(self.by_word["numpy.deg2rad"]["body_leaves"],
                         ["TIMES/D", "literal/Float64/scalar/0x3f91df46a2529d39"])
        self.assertEqual(self.by_word["numpy.rad2deg"]["body_leaves"],
                         ["TIMES/D", "literal/Float64/scalar/0x404ca5dc1a63c1f8"])

    def test_any_stops_at_unselected_all_and_axis_policy_is_explicit(self):
        self.assertEqual(self.by_word["numpy.any"]["terminal_leaves"],
                         ["EQUAL/D", "literal/Bool/scalar/0", "numpy_all/M"])
        self.assertEqual({word for word, row in self.by_word.items() if row["forwards_axis"]},
                         {"numpy.any", "numpy.std", "numpy.ptp", "numpy.max", "numpy.nanmax",
                          "scipy.integrate.trapezoid"})
        self.assertEqual(self.by_word["scipy.integrate.trapezoid"]["terminal_leaves"],
                         ["NUMPY_TRAPEZOID/M"])
        self.assertEqual(self.data["counts"]["reference_bodies"], 58)
        self.assertEqual(self.data["counts"]["terminal_leaves"], 45)

    def test_projection_bodies_add_no_terminal_leaves(self):
        for name in ("plus", "numpy.real", "numpy.positive", "numpy.conjugate"):
            row = self.by_word[name]
            self.assertEqual(row["phrase"], "right")
            self.assertEqual(row["body_leaves"], [])
            self.assertEqual(row["reference_dependencies"], [])
            self.assertEqual(row["terminal_leaves"], [])

    def test_extrema_share_negation_and_retain_distinct_nan_policies(self):
        self.assertEqual(self.by_word["numpy.ptp"]["reference_dependencies"], ["NUMPY_MAX/M"])
        self.assertEqual(self.by_word["numpy.ptp"]["terminal_leaves"],
                         ["MINUS/D", "NUMPY_MIN/M", "numpy_negative/M"])
        self.assertEqual(self.by_word["numpy.nanmax"]["terminal_leaves"],
                         ["numpy_nanmin/M", "numpy_negative/M"])

    def test_arithmetic_and_logic_expand_independently(self):
        self.assertEqual(self.by_word["scipy.special.expit"]["reference_dependencies"],
                         ["GREATER_EQUAL/M", "numpy_reciprocal/M"])
        expit = self.by_word["scipy.special.expit"]["terminal_leaves"]
        self.assertIn("DIVIDE/M", expit)
        self.assertNotIn("numpy_reciprocal/M", expit)
        self.assertEqual(self.by_word["numpy.square"]["terminal_leaves"], ["NUMPY_MULTIPLY/D"])
        self.assertEqual(self.by_word["numpy.reciprocal"]["terminal_leaves"], ["DIVIDE/M"])
        for name in ("cbrt", "log1p", "i0"):
            self.assertEqual(self.by_word[f"scipy.special.{name}"]["terminal_leaves"],
                             [f"numpy_{name}/M"])
        self.assertEqual(self.by_word["increment"]["terminal_leaves"],
                         ["PLUS/D", "literal/Bool/scalar/1"])
        self.assertEqual(self.by_word["double"]["terminal_leaves"], ["PLUS/D"])
        self.assertEqual(self.by_word["square"]["terminal_leaves"], ["TIMES/D"])
        finite = self.by_word["numpy.isfinite"]
        self.assertEqual(finite["reference_dependencies"], ["DOUBLE/D", "numpy_isinf/M", "numpy_isnan/M"])
        self.assertEqual(finite["terminal_leaves"],
                         ["EQUAL/D", "LESS/D", "literal/Bool/scalar/1",
                          "literal/Float64/scalar/0x7ff0000000000000",
                          "literal/Float64/scalar/0xfff0000000000000"])

    def test_sign_and_multiply_have_distinct_monads(self):
        sign = self.monads["sign"]
        times = self.monads["times"]
        self.assertEqual(sign["id"], "SIGN/M")
        self.assertEqual(times["id"], "TIMES/M")
        self.assertEqual(times["terminal_leaves"], ["TIMES/D", "literal/Bool/scalar/1"])
        self.assertIn(sign["id"], self.dyads["laminate"]["reference_dependencies"])
        self.assertNotIn(sign["id"], self.dyads["laminate"]["terminal_leaves"])

    def test_paired_gates_expand_in_dependency_order(self):
        self.assertEqual(
            {word: row["reference_dependencies"] for word, row in self.by_word.items()
             if row["paired_bits"]},
            {"and": [], "nand": ["AND/D"], "or": ["SQUARE/D"], "nor": ["OR/D"]})

    def test_two_argument_definitions(self):
        bits = ["LESS/D", "literal/Bool/scalar/1"]
        comparisons = ["EQUAL/D", *bits]
        expected = {
            "and": bits, "nand": bits, "or": bits, "nor": bits,
            "unequal": comparisons, "less_equal": comparisons,
            "greater": ["LESS/D"],
            "greater_equal": comparisons,
            "numpy.maximum": ["numpy_minimum/D", "numpy_negative/M"],
            "stitch": ["RAVEL_APPEND/D", "literal/Int64/scalar/-1", "modifier/RANK/D"],
            "laminate": [
                "EQUAL/D", "GATHER/D", "HEAD/D", "LESS/D", "MINUS/D", "PLUS/D",
                "RAVEL_APPEND/D", "RAVEL_APPEND/M", "SHAPE_RESHAPE/D", "SHAPE_RESHAPE/M", "TALLY/D",
                "literal/Bool/scalar/0", "literal/Bool/scalar/1",
            ],
        }
        self.assertEqual(
            {word: row["terminal_leaves"] for word, row in self.dyads.items()}, expected)
        self.assertEqual(self.monads.keys() & self.dyads.keys(), {"stitch", "laminate"})
        self.assertEqual(len(self.monads) + len(self.dyads), len(self.data["definitions"]))
        self.assertEqual(self.by_word["greater_equal"]["id"], "GREATER_EQUAL/D")

    def test_masks_share_equality_and_order(self):
        self.assertEqual(self.by_word["numpy.isnan"]["reference_dependencies"], ["UNEQUAL/D"])
        self.assertEqual(self.by_word["numpy.logical_not"]["terminal_leaves"],
                         ["EQUAL/D", "literal/Bool/scalar/0"])
        self.assertEqual(self.by_word["greater_equal"]["reference_dependencies"], ["LESS_EQUAL/D"])
        self.assertEqual(self.by_word["less_equal"]["reference_dependencies"], ["OR/D"])

    def test_selection_tables_preserve_type_and_order(self):
        sign = self.by_word["numpy.sign"]["terminal_leaves"]
        angle = self.by_word["numpy.angle"]["terminal_leaves"]
        self.assertIn("literal/Int64/vector[2]/1,-1", sign)
        self.assertIn("literal/Float64/vector[2]/0x0000000000000000,0x400921fb54442d18", angle)
        self.assertTrue({"GATHER/D", "modifier/RANK/M", "numpy_signbit/M"} <= set(sign) & set(angle))
        self.assertEqual(self.by_word["numpy.imag"]["reference_dependencies"], ["HEAD/M"])
        self.assertEqual(self.by_word["scipy.special.softplus"]["terminal_leaves"],
                         ["numpy_negative/M", "scipy_special_log_expit/M"])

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

    def test_reverse_uses_signed_iota_and_the_leading_dimension(self):
        reverse = self.by_word["reverse"]
        self.assertEqual(reverse["reference_dependencies"], ["DROP/M", "TALLY/M"])
        self.assertTrue({"MINUS/M", "IOTA/M", "GATHER/D"}.issubset(reverse["terminal_leaves"]))
        self.assertNotIn("REVERSE_ROTATE/M", reverse["terminal_leaves"])

    def test_axis_flips_share_the_leading_reverse_body(self):
        self.assertEqual(self.by_word["numpy.transpose"]["terminal_leaves"], ["TRANSPOSE/M"])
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
        self.assertEqual(reverse["modifier/INSERT/M"], {"STITCH/M"})
        self.assertEqual(reverse["TIMES/D"], {
            "MATCH_HALVE/M", "SQUARE/M", "STITCH/M", "TIMES/M", "numpy_deg2rad/M", "numpy_rad2deg/M",
        })
        for row in self.data["definitions"]:
            self.assertEqual(set(row["terminal_leaves"]),
                             {leaf for leaf, targets in reverse.items() if row["id"] in targets})

    def pair(self):
        definitions = self.definitions[:2]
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

    def test_reject_forward_reference_and_missing_body(self):
        definitions, asts = self.pair()
        first, second = definitions
        asts[first.key("body")] = asts[second.key("target")]
        with self.assertRaisesRegex(ValueError, "Forward reference"):
            references.build(definitions, asts, self.leaves)
        del asts[first.key("body")]
        with self.assertRaisesRegex(ValueError, "differ from the metadata"):
            references.build(definitions, asts, self.leaves)

    def test_reject_invalid_parse(self):
        definitions, asts = self.pair()
        asts[definitions[0].key("body")].error = "unclosed group"
        with self.assertRaisesRegex(ValueError, "Invalid reference syntax"):
            references.build(definitions, asts, self.leaves)

    def test_reject_missing_or_duplicate_metadata(self):
        with self.assertRaisesRegex(ValueError, "No executable"):
            references.decode("")
        raw = "R\t0\tM\tnumpy.any\t1\t0\tnumpy.all\n"
        with self.assertRaisesRegex(ValueError, "Duplicate reference index"):
            references.decode(raw + raw)


if __name__ == "__main__":
    unittest.main()
