"""Synthetic integrity/gate checks; never launch a compiler or benchmark."""
import csv
import hashlib
import io
import json
import unittest
from pathlib import Path
from unittest.mock import patch

import run as trial

HERE = Path(__file__).resolve().parent


def mix(sink, bits):
    return ((sink ^ bits) * 6364136223846793005 + 1442695040888963407) & trial.MASK


def fixture():
    output = []
    for mode in trial.MODES:
        for n, case, mean in trial.CELLS:
            bits = (0x7ff8000000123456 if case != trial.Case.FINITE or (n == 0 and mean) else 0x4030000000000000)
            sink = trial.uint64(str(mix(mix(117, bits), bits)))
            for block in range(trial.BLOCKS):
                for position, arm in enumerate(trial.ORDERS[block % 4]):
                    ns = 5_000_000
                    if arm == trial.D and case == trial.Case.FINITE:
                        ns = 4_000_000
                    output.append(dict(mode=mode, n=str(n), case=str(int(case)), mean=str(mean),
                                       seed=str(trial.SEEDS[block//4]), block=str(block), position=str(position),
                                       arm=arm, reps="2", ns=str(ns), sink=str(sink), wanted=str(sink),
                                       oracle=str(bits), first_bits=str(bits), last_bits=str(bits)))
    return output


class RunnerTests(unittest.TestCase):
    def test_complete_balanced_fixture(self):
        rows = fixture()
        self.assertEqual(len(rows), 3072)
        summary = trial.summarize(trial.validate(rows), True)
        self.assertTrue(summary["finite_gain"])
        self.assertEqual(summary["decision"], trial.Decision.FOLLOWUP)
        self.assertFalse(summary["production_promotion"])
        self.assertEqual(summary["cells"][0]["expression_comparison"]["paired_median_ratio"], 1.25)

    def test_all_positions_and_predecessors_balanced(self):
        for arm in trial.ARMS:
            self.assertEqual(sorted(order.index(arm) for order in trial.ORDERS), list(range(4)))
        edges = [(a,b) for order in trial.ORDERS for a,b in zip(order,order[1:])]
        self.assertEqual(len(set(edges)), 12)
        for a in trial.ARMS:
            for b in trial.ARMS:
                if a != b:
                    self.assertEqual(sum(order.index(a) < order.index(b) for order in trial.ORDERS), 2)

    def test_reject_missing_duplicate_and_wrong_schedule(self):
        rows = fixture()
        for changed in (rows[:-1], rows+[rows[0]], [{**rows[0], "position":"1"}]+rows[1:],
                        [{**rows[0], "seed":"999"}]+rows[1:], [{**rows[0], "block":"99"}]+rows[1:],
                        [{**rows[0], "position":"-4"}]+rows[1:]):
            with self.subTest(change=changed[0]), self.assertRaises(ValueError):
                trial.validate(changed)

    def test_nan_payload_and_sign_mismatch_across_arms_rejected(self):
        for field in ("sink", "oracle", "first_bits", "last_bits"):
            rows = fixture()
            row = next(r for r in rows if r["case"] == str(int(trial.Case.CONFLICT_AB)))
            row[field] = str(int(row[field]) ^ (1 << 63))
            if field == "sink":
                row["wanted"] = row[field]
            with self.subTest(field=field), self.assertRaises(ValueError):
                trial.validate(rows)

    def test_nan_is_integer_bits_and_even_hash_does_not_cancel(self):
        a, b = 0x7ff8000000123456, 0xfff8000000043210
        self.assertTrue(trial.nan_bits(a))
        self.assertNotEqual(mix(mix(117,a),a), mix(mix(117,b),b))
        for bad in ("nan", "NaN", "inf", "0x7ff8000000123456", "1.0", "-1", str(1<<64)):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                trial.uint64(bad)

    def test_clock_and_sink_validation(self):
        row = fixture()[0]
        row = {k:v for k,v in row.items() if k not in ("mode","block","position","arm")}
        row["compiled"] = "0"
        def parse(changes, timed=True):
            data = {**row,**changes}
            stream = io.StringIO()
            writer = csv.DictWriter(stream, data.keys())
            writer.writeheader()
            writer.writerow(data)
            return trial.parse_sample(stream.getvalue(), 0, trial.Case.FINITE, 0, 117, 2, 0, timed)
        self.assertEqual(parse({})["ns"], "5000000")
        self.assertEqual(parse({"ns":"0"}, False)["ns"], "0")
        for changes in ({"ns":"0"}, {"ns":"-1"}, {"sink":"0"}, {"seed":"9"}, {"first_bits":str(0x7ff8000000000001)}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                parse(changes)

    def test_fallback_penalty_is_separate_from_finite_gain(self):
        rows = fixture()
        for row in rows:
            if row["arm"] == trial.D and int(row["case"]) in (trial.Case.CONFLICT_AB,trial.Case.CONFLICT_BA):
                row["ns"] = "10000000"
        result = trial.summarize(trial.validate(rows), True)
        self.assertTrue(result["finite_gain"])
        self.assertFalse(result["conflicting_nan_fallback_acceptable"])
        self.assertEqual(result["decision"], trial.Decision.FALLBACK)

    def test_control_drift_short_clocks_and_steal_prevent_claim(self):
        for kind in ("control-drift", "short", "host-steal"):
            rows = fixture()
            for row in rows:
                if kind == "control-drift" and row["arm"] == trial.C:
                    row["ns"] = "6000000"
                if kind == "short":
                    row["ns"] = str(int(row["ns"])//100)
            result = trial.summarize(trial.validate(rows), kind != "host-steal")
            self.assertFalse(result["finite_gain"])
            self.assertEqual(result["decision"], trial.Decision.INCONCLUSIVE)

    def test_order_effect_cannot_manufacture_win(self):
        rows = fixture()
        for row in rows:
            if row["arm"] == trial.D and int(row["block"]) % 4 in (0,2):
                row["ns"] = "6000000"
        result = trial.summarize(trial.validate(rows), True)
        self.assertFalse(result["finite_gain"])

    def test_replay_completeness_and_bitwise_nans(self):
        line = "bits,numpy_sum of scipy_special_log_expit,9221120237041095220,9221120237041095220\n"
        valid = line*trial.REPLAY_ROWS+"log_expit map-reduce replay passed\n"
        self.assertEqual(len(trial.replay_bits(valid)), trial.REPLAY_ROWS)
        for bad in (line, valid.replace("passed","failed"), valid.replace("9221120237041095220,9221120237041095220", "9221120237041095220,9221120237041095221",1)):
            with self.assertRaises(ValueError):
                trial.replay_bits(bad)

    def test_non_native_cli_stops_before_builds_or_timings(self):
        with patch("sys.argv", ["run.py", "--output", "unused"]), patch("run.platform.system", return_value="Darwin"):
            with self.assertRaisesRegex(SystemExit, "native x86-64 Linux only"):
                trial.main()

    def test_provenance_matches_frozen_preflight_and_expectations(self):
        prov = json.loads((HERE / "provenance.json").read_text())
        digest = lambda name: hashlib.sha256((HERE / name).read_bytes()).hexdigest()
        self.assertEqual(digest("candidate-source.mojo"), prov["preflight_source_sha256"])
        self.assertEqual(digest("held-source.mojo"), prov["held_source_sha256"])
        self.assertEqual(digest("candidate.patch"), prov["candidate_patch_sha256"])
        workflow = HERE.parents[2] / ".github/workflows/linux-log-expit-preflight-dec03.yml"
        self.assertEqual(digest(workflow), prov["workflow_preflight_sha256"])
        for name, expected in prov["harness_files_sha256"].items():
            with self.subTest(file=name):
                self.assertEqual(digest(name), expected)

    def test_conflict_can_end_at_either_payload(self):
        self.assertEqual(
            trial.valid_probe_counts(32, trial.Case.CONFLICT_AB, trial.CountTree.HELD),
            {(48, 0), (64, 0)},
        )
        self.assertEqual(
            trial.valid_probe_counts(65536, trial.Case.CONFLICT_AB, trial.CountTree.PREFLIGHT),
            {(2, 49153)},
        )

    def test_map_count_gate_rejects_mismatch_and_skips(self):
        lines = []
        for n, case, mean in trial.CELLS:
            selected = case not in (trial.Case.CONFLICT_AB, trial.Case.CONFLICT_BA)
            ops, raw = min(trial.valid_probe_counts(n, case, trial.CountTree.PREFLIGHT))
            total = ops if selected else ops + n
            lines.append(f"counts,{n},{int(case)},{int(mean)},{int(selected)},{ops},{raw},{n},{total},{raw}")
        trial.validate_map_counts("\n".join(lines), trial.CountTree.PREFLIGHT)
        for bad in (lines[1:], lines[:-1] + lines[:1]):
            with self.assertRaisesRegex(ValueError, "incomplete or duplicate"):
                trial.validate_map_counts("\n".join(bad), trial.CountTree.PREFLIGHT)
        corrupt = lines[:-1] + [lines[-1] + "0"]
        with self.assertRaisesRegex(ValueError, "map-count mismatch"):
            trial.validate_map_counts("\n".join(corrupt), trial.CountTree.PREFLIGHT)


if __name__ == "__main__":
    unittest.main()
