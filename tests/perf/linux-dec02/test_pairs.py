"""Parser/adjudication tests; synthetic timings only, never host benchmarks."""
import copy
import subprocess
import unittest
from unittest.mock import patch

from run import Experiment, PAIRS, Verdict, broadcast_cases, find_openblas, rows, summarize, validate


class PairTests(unittest.TestCase):
    def fixture(self, experiment=Experiment.PREDICATE, ratios=None):
        from run import ARMS
        shape = "1x7x1"
        expected = {(experiment, "example", shape): 7}
        samples = []
        for block, ratio in enumerate(ratios or [2] * PAIRS):
            for arm_index, arm in enumerate(ARMS[experiment]):
                samples.append(dict(experiment=experiment, case="example", shape=shape,
                                    n=7, block=block, position=(arm_index + block) % 2, arm=arm,
                                    reps=10, ns=round(200_000 * (ratio if arm_index == 0 else 1)),
                                    sink="10", wanted="10"))
        return samples, expected

    def test_original_broadcast_cases_expand_to_eight_pairs(self):
        cases = broadcast_cases()
        self.assertCountEqual([(name, op) for name, left, right, op in cases],
                              [(name, op) for name in ("outer", "alternating", "padded", "same")
                               for op in ("add", "log")])
        self.assertTrue(all(left and right for _, left, right, _ in cases))

    def test_csv_and_practical_win(self):
        self.assertEqual(rows("arm,ns\nnative,42\n"), [{"arm": "native", "ns": "42"}])
        samples, expected = self.fixture()
        result = summarize(validate(samples, expected))[0]
        self.assertEqual(result["verdict"], Verdict.WIN)
        self.assertEqual(result["median_ratio"], 2)
        self.assertEqual(result["pairs"], 8)

    def test_normalizes_repetitions(self):
        samples, expected = self.fixture()
        for row in samples:
            if row["arm"] == "composed":
                row.update(reps=20, ns=400_000, sink="20", wanted="20")
        self.assertEqual(summarize(validate(samples, expected))[0]["median_ratio"], 2)

    def test_missing_pair_block_cell_and_duplicate(self):
        samples, expected = self.fixture()
        broken = [samples[:-1], samples[:-2], samples + [samples[0]], []]
        for entries in broken:
            with self.subTest(entries=len(entries)), self.assertRaises(ValueError):
                validate(entries, expected)

    def test_bad_sink_clock_reps_order_n_and_arm(self):
        samples, expected = self.fixture()
        for key, value in (("sink", "9"), ("sink", "nan"), ("ns", 0), ("reps", 0),
                           ("position", 9), ("n", 8), ("arm", "fallback"), ("block", 9)):
            altered = copy.deepcopy(samples)
            altered[0][key] = value
            with self.subTest(key=key), self.assertRaises(ValueError):
                validate(altered, expected)

    def test_broadcast_and_dense_require_identical_reps_and_sinks(self):
        for experiment in (Experiment.BROADCAST, Experiment.DENSE):
            for change in (dict(reps=11), dict(sink="11", wanted="11")):
                samples, expected = self.fixture(experiment)
                samples[0].update(change)
                with self.subTest(experiment=experiment, change=change), self.assertRaises(ValueError):
                    validate(samples, expected)

    def test_short_order_sensitive_noisy_and_marginal_are_inconclusive(self):
        trials = [([1.08] * 8, False), ([2, 0.9] * 4, False),
                  ([1.01, 3, 1.1, 5, 1.3, 7, 1.5, 9], False), ([2] * 8, True)]
        for ratios, short in trials:
            samples, expected = self.fixture(ratios=ratios)
            if short:
                samples[0]["ns"] = 50_000
            with self.subTest(ratios=ratios, short=short):
                self.assertEqual(summarize(validate(samples, expected))[0]["verdict"], Verdict.INCONCLUSIVE)

    def test_regression_and_missing_provider(self):
        samples, expected = self.fixture(ratios=[0.5] * 8)
        self.assertEqual(summarize(validate(samples, expected))[0]["verdict"], Verdict.REGRESSION)
        samples, expected = self.fixture(Experiment.DENSE)
        samples = [dict(row, position=0) for row in samples if row["arm"] == "native"]
        with self.assertRaises(ValueError):
            validate(samples, expected)
        self.assertEqual(summarize(validate(samples, expected, solo_dense=True))[0]["verdict"], Verdict.UNPAIRED)

    def test_provider_discovery_failure_preserves_other_trials(self):
        for failure in (FileNotFoundError("ldconfig missing"), subprocess.CalledProcessError(1, "ldconfig")):
            with self.subTest(failure=failure), patch("run.subprocess.run", side_effect=failure):
                result = find_openblas()
                self.assertIsNone(result["path"])
                self.assertIn("no installation attempted", result["reason"])


if __name__ == "__main__":
    unittest.main()
