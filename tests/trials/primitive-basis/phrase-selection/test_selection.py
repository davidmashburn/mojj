import copy
from hashlib import sha256
import json
from pathlib import Path
import subprocess
import sys
import unittest

import check_selection as audit


class SelectionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.snapshot = audit.SNAPSHOTS["current"]
        source, _ = audit.ledger_bytes(None, cls.snapshot)
        if sha256(source).hexdigest() != cls.snapshot.digest:
            raise ValueError("current ledger digest drift")
        cls.data = json.loads(source)
        cls.inputs = audit.census(cls.data, cls.snapshot)

    def solve(self, profile, mode="off", lock=False):
        return audit.solve(*self.inputs, self.snapshot.profiles[profile],
                           self.snapshot.delegations[mode], lock,
                           self.snapshot.matched_denominators)

    def assignments(self, result):
        return [result["fixed_choices"] | entry["variable_choices"] for entry in result["optima"]]

    def test_solver_bills_unreferenced_terminals_and_fixed_recipes(self):
        # graph_only isolates the bill from the tally/mean compatibility rules.
        profile = audit.Profile(graph_only=True)
        targets = {key: {"baseline": audit.RETAINED, "recipes": []}
                   for key in ("mean/D", "isolated/M")}
        baseline = set(targets)
        result = audit.solve(targets, {}, baseline, set(), profile, set())
        self.assertEqual((result["minimum"], result["optima"][0]["removed"]), (2, []))
        literal = "literal/Bool/scalar/1"
        for row in targets.values():
            row.update(baseline=audit.SYNTAX_EXPANDED, leaves=[literal])
        result = audit.solve(targets, {}, {literal}, set(), profile, set())
        self.assertEqual(result["minimum"], 1)
        self.assertEqual(result["optima"][0]["literal_users"], {literal: sorted(targets)})

    def test_fixed_recipe_follows_variable_edges_and_detects_cycles(self):
        native = audit.Choice(audit.NATIVE, frozenset({"N/M"}))
        free = audit.Choice(audit.FREE_WIRING, frozenset())
        terminals = {"N/M": native.leaves, "F/M": free.leaves}
        fixed = audit.Choice("fixed", frozenset({"V/M", "N/M", "F/M"}))
        literal = "literal/Bool/scalar/1"
        varying = audit.Choice("variable", frozenset({literal}))
        choices = {"A/M": fixed, "V/M": varying}
        bills = audit.expand(choices, terminals)
        self.assertEqual(bills, {"A/M": {"N/M", literal}, "V/M": {literal}})
        choices["V/M"] = audit.Choice("back edge", frozenset({"A/M"}))
        with self.assertRaisesRegex(audit.Cycle, "A/M -> V/M -> A/M"):
            audit.expand(choices, terminals)

    def test_certified_menu_matches_ledger(self):
        certified = {r["id"] for r in self.data["recipes"] if r.get("value_certified")}
        self.assertEqual(self.snapshot.profiles["certified-with-fallbacks"].recipes, certified)
        result = self.solve("certified-with-fallbacks")
        self.assertEqual((result["minimum"], len(result["optima"])), (202, 2))
        self.assertEqual({a["TRANSPOSE/M"] for a in self.assignments(result)},
                         {"native", "transpose-packed-callable"})

    def test_bare_average_saves_one_leaf_only_with_independent_valences(self):
        for lock, expected, minimum in ((False, "average-via-transpose", 202),
                                        (True, "native", 206)):
            result = self.solve("certified-with-fallbacks", lock=lock)
            self.assertEqual(result["minimum"], minimum)
            for assignment in self.assignments(result):
                self.assertEqual(assignment["NUMPY_AVERAGE/M"], expected)
                self.assertEqual(assignment["NUMPY_AVERAGE/D"], "native")
        for assignment in self.assignments(self.solve("whole-with-fallbacks")):
            self.assertEqual(assignment["NUMPY_AVERAGE/M"], "native")

    def test_staged_minimum_preserves_exact_checked_pairs(self):
        literal = self.solve("staged-literal")
        self.assertEqual((literal["minimum"], len(literal["optima"])), (201, 6))
        for assignment in self.assignments(literal):
            self.assertEqual((assignment["TALLY/D"], assignment["mean/D"]),
                             ("checked-copy", "mean-from-checked-copy"))
        matched = self.solve("staged-matched")
        self.assertEqual((matched["assignments"], matched["eligible"],
                          matched["denominator_pair_rejected"], matched["minimum"]), (72, 12, 12, 200))
        pairs = {(m, d) for m in ("transpose-packed", "transpose-gather-monad")
                 for d in ("transpose-gather-dyad", "transpose-axis-order", "transpose-positions")}
        for result in (literal, matched):
            self.assertEqual({(a["TRANSPOSE/M"], a["TRANSPOSE/D"])
                              for a in self.assignments(result)}, pairs)
            for item in result["optima"]:
                users = item["literal_users"]["literal/Int64/scalar/2"]
                positions = item["variable_choices"]["TRANSPOSE/D"] == "transpose-positions"
                self.assertEqual(users, ["cos/M"] if positions else ["TRANSPOSE/D", "cos/M"])
        for assignment in self.assignments(matched):
            self.assertEqual((assignment["TALLY/D"], assignment["mean/D"]),
                             ("checked-copy-constructed-zero", "mean-from-checked-copy-constructed-zero"))
        for item in literal["optima"]:
            self.assertIn("literal/Bool/vector[2]/0,0", item["added"])
        for item in matched["optima"]:
            self.assertNotIn("literal/Bool/vector[2]/0,0", item["added"])

    def test_guarded_denominator_and_copy_have_distinct_drivers(self):
        result = self.solve("recorded")
        self.assertEqual((result["eligible"], result["minimum"], len(result["optima"])), (11520, 197, 432))
        self.assertEqual({(a["TALLY/D"], a["mean/D"]) for a in self.assignments(result)}, {
            ("checked-copy-constructed-zero", "mean-from-checked-copy-constructed-zero"),
            ("checked-copy-constructed-zero", "mean-from-bounded-denominator-constructed-zero"),
            ("count-vector-copy", "mean-from-bounded-denominator-constructed-zero"),
        })

    def test_named_and_inline_reflection_have_separate_choices(self):
        direct = self.solve("direct-with-fallbacks", "comparisons")
        self.assertEqual((direct["minimum"], len(direct["optima"])), (198, 8))
        self.assertEqual({a["GREATER/D"] for a in self.assignments(direct)},
                         {"greater-via-reflected-less", "greater-named-reflection"})
        whole = self.solve("whole-with-fallbacks", "comparisons")
        self.assertEqual((whole["minimum"], len(whole["optima"])), (204, 1))
        assignment = self.assignments(whole)[0]
        self.assertEqual(assignment["GREATER_EQUAL/M"], "native")
        self.assertEqual(assignment["GREATER_EQUAL/D"], "greater-equal-named-reflection")
        locked = self.solve("whole-with-fallbacks", "comparisons", lock=True)
        self.assertEqual((locked["minimum"], locked["valence_lock_rejected"]), (205, 2))
        self.assertEqual(self.assignments(locked)[0]["GREATER_EQUAL/D"], "native")

    def test_census_fails_closed_for_changed_classifications(self):
        for recipe_id, field, value, diagnostic in (
            ("copy-uniform-assembly", "id", "future-copy", "unclassified or missing recipes"),
            ("mean-from-checked-copy-constructed-zero", "extends", "checked-copy", "matched denominator drift"),
            ("greater-named-reflection", "reach", "direct-call", "reflection classification drift"),
        ):
            with self.subTest(recipe=recipe_id, field=field):
                changed = copy.deepcopy(self.data)
                next(row for row in changed["recipes"] if row["id"] == recipe_id)[field] = value
                with self.assertRaisesRegex(ValueError, diagnostic):
                    audit.census(changed, self.snapshot)

    def test_wrong_ledger_and_snapshot_specific_mode_fail_closed(self):
        command = [sys.executable, "-B", str(Path(audit.__file__).resolve()), "--snapshot", "current"]
        bad_bytes = subprocess.run(command + ["--ledger", "-"], input=b"{}", capture_output=True)
        self.assertEqual(bad_bytes.returncode, 2)
        self.assertIn(b"reviewed ledger expected", bad_bytes.stderr)
        bad_mode = subprocess.run(command + ["--delegations", "flips"], capture_output=True)
        self.assertEqual(bad_mode.returncode, 2)
        self.assertIn(b"invalid delegations", bad_mode.stderr)


if __name__ == "__main__":
    unittest.main()
