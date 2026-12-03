"""Synthetic timing tests; no performance measurements on the test host."""
import copy
import csv
import io
from itertools import combinations
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from handles import (ARMS, DENSE_SHAPES, MAX_REPS, ORDERS, PAIRS, RAW_FIELDS, Arm, Phase,
                     next_reps, observation, oracle_sink, oracle_values, probe_provider, summaries, validate)
from run import Verdict


class HandleTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.repetitions = {(shape, arm): (index + 1) * 7 for shape in DENSE_SHAPES for index, arm in enumerate(ARMS)}
        cls.samples = []
        for shape in DENSE_SHAPES:
            for block, order in enumerate(ORDERS):
                for position, arm in enumerate(order):
                    reps = cls.repetitions[shape, arm]
                    sink = oracle_sink(shape, reps, block % 7)
                    cls.samples.append(dict(phase=Phase.SAMPLE, shape="x".join(map(str, shape)),
                                            block=block, position=position, arm=arm,
                                            m=shape[0], k=shape[1], n=shape[2], reps=reps, variant=block % 7,
                                            ns=reps * {Arm.NATIVE: 200_000, Arm.SCOPED: 400_000, Arm.RETAINED: 100_000}[arm],
                                            sink=sink, wanted=sink, verified_variants=7, actual_threads=1))

    def test_independent_dyadic_oracle(self):
        self.assertEqual(oracle_values((1, 2, 1), 0), (153,))
        self.assertEqual(oracle_values((1, 2, 1), 1), (257,))
        self.assertEqual(oracle_sink((1, 2, 1), 14, 0), 2 * oracle_sink((1, 2, 1), 7, 0))
        self.assertNotEqual(oracle_sink((32, 32, 32), 14, 0), oracle_sink((32, 32, 32), 14, 1))

    def test_balanced_orders_and_inventory(self):
        self.assertEqual(len(ORDERS), PAIRS)
        for a, b in combinations(ARMS, 2):
            self.assertEqual(sum(order.index(a) < order.index(b) for order in ORDERS), 6)
        for arm in ARMS:
            for position in range(3):
                self.assertEqual(sum(order[position] == arm for order in ORDERS), 4)
        found = validate(self.samples, self.repetitions)
        self.assertEqual(len(found), 144)
        result = summaries(found)
        self.assertEqual(len(result), 12)
        for item in result:
            self.assertEqual(item["pairs"], 12)
            if item["control"] == Arm.NATIVE and item["candidate"] == Arm.SCOPED:
                self.assertEqual(item["verdict"], Verdict.REGRESSION)
                self.assertEqual(item["median_ratio"], 0.5)
            else:
                self.assertEqual(item["verdict"], Verdict.WIN)
                self.assertIn(item["median_ratio"], (2, 4))

    def test_missing_duplicate_or_unexpected_observation(self):
        for samples in ([], self.samples[:-1], self.samples + [self.samples[0]]):
            with self.subTest(count=len(samples)), self.assertRaises(ValueError):
                validate(samples, self.repetitions)

    def test_metadata_clock_order_and_even_matching_fake_sinks_rejected(self):
        mutations = [dict(arm="unknown"), dict(m=31), dict(block=12), dict(position=2), dict(variant=6),
                     dict(ns=0), dict(reps=1), dict(actual_threads=2), dict(verified_variants=6),
                     dict(phase=Phase.CALIBRATION), dict(shape="bad"), dict(sink="nan"),
                     dict(sink=123, wanted=123)]
        for mutation in mutations:
            samples = copy.deepcopy(self.samples)
            samples[0].update(mutation)
            with self.subTest(mutation=mutation), self.assertRaises(ValueError):
                validate(samples, self.repetitions)

    def test_short_blocks_are_inconclusive(self):
        samples = copy.deepcopy(self.samples)
        samples[0]["ns"] = 99_999
        result = summaries(validate(samples, self.repetitions))
        affected = [x for x in result if x["shape"] == "32x32x32" and x["control"] == Arm.NATIVE]
        self.assertEqual(len(affected), 2)
        self.assertTrue(all(x["verdict"] == Verdict.INCONCLUSIVE for x in affected))

    def test_only_one_dissenting_pair_is_allowed(self):
        for bad_pairs, verdict in ((1, Verdict.WIN), (2, Verdict.INCONCLUSIVE)):
            samples = copy.deepcopy(self.samples)
            for row in samples:
                if row["shape"] == "32x32x32" and row["arm"] == Arm.RETAINED and row["block"] < bad_pairs:
                    row["ns"] = round(row["reps"] * 200_000 / 0.9)
            result = summaries(validate(samples, self.repetitions))
            item = next(x for x in result if x["shape"] == "32x32x32" and x["control"] == Arm.NATIVE
                        and x["candidate"] == Arm.RETAINED)
            self.assertEqual(item["verdict"], verdict)

    def test_check_mode_cannot_report_a_timing(self):
        row = dict(self.samples[0], ns=0)
        stream = io.StringIO()
        writer = csv.DictWriter(stream, RAW_FIELDS)
        writer.writeheader()
        writer.writerow({k: row[k] for k in RAW_FIELDS})
        text = stream.getvalue()
        self.assertEqual(observation(text, DENSE_SHAPES[0], Arm.NATIVE, 7, 0, Phase.CHECK)["ns"], "0")
        with self.assertRaises(ValueError):
            observation(text, DENSE_SHAPES[0], Arm.NATIVE, 7, 0, Phase.SAMPLE)
        for bad in (text + text.splitlines()[-1] + "\n", "arm,ns\nnative,1\n"):
            with self.assertRaises(ValueError):
                observation(bad, DENSE_SHAPES[0], Arm.NATIVE, 7, 0, Phase.CHECK)

    def test_calibration_is_bounded_and_measures_fast_arms(self):
        self.assertEqual(next_reps(7, 7_000), 20_006)
        self.assertEqual(next_reps(7, 1), MAX_REPS)
        self.assertEqual(next_reps(7, 1_000_000_000), 7)
        for reps, ns in ((6, 1), (MAX_REPS + 7, 1), (7, 0)):
            with self.assertRaises(ValueError):
                next_reps(reps, ns)

    def test_correctness_stub_is_not_a_performance_provider(self):
        with tempfile.TemporaryDirectory() as temp, patch("handles.ctypes.CDLL") as cdll:
            path = Path(temp) / "stub"
            path.write_bytes(b"not a performance library")
            lib = cdll.return_value
            lib.openblas_get_config.return_value = b"MOJJ_TEST_STUB_LP64_NOT_OPENBLAS"
            lib.openblas_get_num_threads.return_value = 1
            with self.assertRaises(ValueError):
                probe_provider(path)
            lib.openblas_get_config.return_value = b"OpenBLAS 0.3.26 USE64BITINT"
            with self.assertRaises(ValueError):
                probe_provider(path)
            lib.openblas_get_config.return_value = b"OpenBLAS 0.3.26 DYNAMIC_ARCH"
            lib.openblas_get_num_threads.return_value = 2
            with self.assertRaises(ValueError):
                probe_provider(path)


if __name__ == "__main__":
    unittest.main()
