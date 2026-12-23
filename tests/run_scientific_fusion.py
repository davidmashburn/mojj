"""Run each fusion test in both floating-point modes, one compiler at a time."""

import subprocess

# Each word specializes multiple Expr trees. Keep the groups small enough
# for the compiler to build on memory-constrained hosts.
TESTS = (
    "tests/test_scientific_fusion_paired.mojo",
    "tests/test_scientific_fusion_numpy_exp_log.mojo",
    "tests/test_scientific_fusion_numpy_trig_abs.mojo",
    "tests/test_scientific_fusion_scipy_distributions.mojo",
    "tests/test_scientific_fusion_scipy_special.mojo",
    "tests/test_scientific_fusion.mojo",
    "tests/perf/fusion-research/map-reduce/replay.mojo",
    "tests/perf/fusion-research/ranked-pointwise/bound_identities.mojo",
    "tests/perf/fusion-research/ranked-pointwise/replay.mojo",
    "tests/perf/fusion-research/entr/replay.mojo",
)


def main():
    for path in TESTS:
        for flags in ((), ("--fp-mode", "contract=off")):
            command = ["mojo", "run", *flags, "-I", "src", path]
            print(" ".join(command), flush=True)
            subprocess.run(command, check=True)


if __name__ == "__main__":
    main()
