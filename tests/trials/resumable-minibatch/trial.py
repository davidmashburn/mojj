#!/usr/bin/env python3
"""S5: caller-owned regression state and NumPy RNG, installed Mojj arithmetic."""

import argparse
from copy import deepcopy
from dataclasses import dataclass
from datetime import datetime, timezone
from enum import Enum
from fractions import Fraction
import hashlib
import importlib.metadata
import json
import math
import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import tempfile

import numpy as np


HERE = Path(__file__).resolve().parent
NUMPY_VERSION = "2.5.5"
SCHEMA_VERSION = 1
TRIAL_ID = "mean-square-regression-v1"
SEED = 20261211
BATCH_SIZE = 4
EPOCHS = 3
STOP_AFTER = 4
RATE = 0.125
X = (-2, -1, 0, 1, 2, -2, -1, 1, 2)
Y = (-2.0, -0.5, 0.5, 1.5, 3.0, -1.75, -0.75, 1.75, 2.75)
INITIAL = (0.25, -0.5)  # Intercept, slope.
# Pinned independently of the training loop: PCG64(SEED).permutation(9), three times.
EXPECTED_ORDERS = (
    (1, 6, 3, 8, 2, 7, 0, 5, 4),
    (7, 4, 2, 8, 0, 3, 5, 1, 6),
    (0, 4, 6, 2, 5, 7, 1, 3, 8),
)
PHRASES = {
    "residual": "(X matmul weights) numpy_subtract target",
    "gradient": "((numpy_transpose X) matmul residual) numpy_divide count",
    "update": "weights numpy_subtract (rate numpy_multiply gradient)",
}


class Worker(str, Enum):
    FULL = "full"
    INTERRUPT = "interrupt"
    RESUME = "resume"


class Control(str, Enum):
    RESEEDED_RNG = "reseeded_rng"
    ADVANCED_RNG = "advanced_rng"
    STALE_PERMUTATION = "stale_permutation"
    RESET_MODEL = "reset_model"
    WRONG_CURSOR = "wrong_cursor"


def write_json(path, value):
    path.write_text(json.dumps(value, indent=2, allow_nan=False) + "\n")


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def hex_weights(weights):
    return [float(v).hex() for v in weights.flat]


def generator():
    # Select the bit generator explicitly; do not rely on default_rng defaults.
    return np.random.Generator(np.random.PCG64(SEED))


@dataclass
class State:
    weights: np.ndarray
    rng: np.random.Generator
    permutation: list[int]
    epoch: int
    cursor: int


def initial_state():
    rng = generator()
    return State(np.array(INITIAL, dtype=np.float64).reshape(2, 1), rng,
                 rng.permutation(len(X)).tolist(), 0, 0)


def checkpoint(state):
    # PCG64 state is JSON-compatible integers, including its cached uint32 word.
    # Save it AFTER drawing the current permutation, without consuming more RNG.
    return {
        "schema_version": SCHEMA_VERSION,
        "trial": TRIAL_ID,
        "numpy_version": np.__version__,
        "weights_hex": hex_weights(state.weights),
        "rng_state": deepcopy(state.rng.bit_generator.state),
        "permutation": state.permutation.copy(),
        "epoch": state.epoch,
        "cursor": state.cursor,
    }


def restore(data):
    """Validate this fixture's JSON contract; not a general checkpoint loader."""
    required = {"schema_version", "trial", "numpy_version", "weights_hex",
                "rng_state", "permutation", "epoch", "cursor"}
    if not isinstance(data, dict) or set(data) != required:
        raise ValueError("checkpoint fields must match, including rng_state")
    if type(data["schema_version"]) is not int or data["schema_version"] != SCHEMA_VERSION:
        raise ValueError("unsupported checkpoint schema_version")
    if data["trial"] != TRIAL_ID or data["numpy_version"] != NUMPY_VERSION:
        raise ValueError("checkpoint trial/NumPy version mismatch")
    if type(data["epoch"]) is not int or not 0 <= data["epoch"] < EPOCHS:
        raise ValueError("invalid epoch")
    cursors = (*range(0, len(X), BATCH_SIZE), len(X))
    if type(data["cursor"]) is not int or data["cursor"] not in cursors:
        raise ValueError("invalid batch cursor")
    order = data["permutation"]
    if (not isinstance(order, list) or len(order) != len(X)
            or any(type(i) is not int for i in order) or sorted(order) != list(range(len(X)))):
        raise ValueError("invalid permutation")
    values = data["weights_hex"]
    if not isinstance(values, list) or len(values) != 2 or any(type(v) is not str for v in values):
        raise ValueError("invalid model weights")
    weights = [float.fromhex(v) for v in values]
    if not all(math.isfinite(v) for v in weights):
        raise ValueError("nonfinite model weights")
    rng = generator()
    if not isinstance(data["rng_state"], dict) or data["rng_state"].get("bit_generator") != "PCG64":
        raise ValueError("expected explicit PCG64 state")
    rng.bit_generator.state = data["rng_state"]
    return State(np.array(weights, dtype=np.float64).reshape(2, 1), rng, order.copy(),
                 data["epoch"], data["cursor"])


def train(state, limit=None):
    import mojj as jj

    # Reconstruct native callables in every process; serialize no prepared handles.
    prepared = {name: jj.prepare(source) for name, source in PHRASES.items()}
    design = np.array([(1.0, x) for x in X], dtype=np.float64)
    target = np.array(Y, dtype=np.float64).reshape(-1, 1)
    rate = np.array(RATE, dtype=np.float64)
    trace = []
    while state.epoch < EPOCHS:
        if state.cursor == len(X):
            state.epoch += 1
            if state.epoch == EPOCHS:
                break
            state.permutation = state.rng.permutation(len(X)).tolist()
            state.cursor = 0
        ids = state.permutation[state.cursor:state.cursor + BATCH_SIZE]
        rows = design[ids]
        residual = prepared["residual"](X=rows, weights=state.weights, target=target[ids])
        gradient = prepared["gradient"](
            X=rows, residual=residual, count=np.array(len(ids), dtype=np.float64))
        state.weights = prepared["update"](weights=state.weights, rate=rate, gradient=gradient)
        assert type(state.weights) is np.ndarray
        assert state.weights.shape == (2, 1) and state.weights.dtype == np.dtype(np.float64)
        assert np.isfinite(state.weights).all()
        state.cursor += len(ids)
        trace.append({"epoch": state.epoch, "samples": ids, "weights_hex": hex_weights(state.weights)})
        if limit is not None and len(trace) == limit:
            break
    return trace


def oracle():
    # No Mojj, ndarray arithmetic, RNG calls, or training/state helpers. The known
    # sample IDs drive scalar exact rational gradients of half mean-square loss.
    weights = list(map(Fraction, INITIAL))
    trace = []
    for epoch, order in enumerate(EXPECTED_ORDERS):
        for start in range(0, len(X), BATCH_SIZE):
            ids = list(order[start:start + BATCH_SIZE])
            residuals = [weights[0] + X[i] * weights[1] - Fraction(Y[i]) for i in ids]
            gradients = [sum(residuals) / len(ids),
                         sum(X[i] * r for i, r in zip(ids, residuals)) / len(ids)]
            weights = [w - Fraction(1, 8) * g for w, g in zip(weights, gradients)]
            # These data and 4/4/1 batches keep all oracle values exactly binary.
            assert all(Fraction.from_float(float(v)) == v for v in residuals + gradients + weights)
            trace.append({"epoch": epoch, "samples": ids,
                          "weights_hex": [float(v).hex() for v in weights]})
    initial_loss = sum((Fraction(INITIAL[0]) + X[i] * Fraction(INITIAL[1]) - Fraction(Y[i]))**2
                       for i in range(len(X))) / len(X)
    final_loss = sum((weights[0] + X[i] * weights[1] - Fraction(Y[i]))**2
                     for i in range(len(X))) / len(X)
    assert final_loss < initial_loss / 100
    return trace, {"final_weights_fraction": [str(w) for w in weights],
                   "initial_mse": float(initial_loss), "final_mse": float(final_loss)}


def installed_identity(installed):
    import mojj as jj

    dist = importlib.metadata.distribution("mojj")
    package = Path(jj.__file__).resolve().parent
    if package != (installed / "mojj").resolve():
        raise ValueError("Mojj was imported from outside the requested installation")
    assert package == Path(dist.locate_file("mojj")).resolve()
    assert package != HERE.parents[2] / "python" / "src" / "mojj", "Use an installed wheel"
    files = {str(p): digest(Path(dist.locate_file(p))) for p in dist.files
             if str(p).startswith("mojj/") and "__pycache__" not in str(p)}
    return {"mojj_version": dist.version, "wheel_metadata": dist.read_text("WHEEL"),
            "installed_file_sha256": files}


def worker(mode, state_path, result_path, installed):
    identity = installed_identity(installed)
    state = restore(json.loads(state_path.read_text())) if mode is Worker.RESUME else initial_state()
    trace = train(state, STOP_AFTER if mode is Worker.INTERRUPT else None)
    if mode is Worker.INTERRUPT:
        write_json(state_path, checkpoint(state))
    write_json(result_path, {"pid": os.getpid(), "trace": trace,
                            "weights_hex": hex_weights(state.weights),
                            "rng_state": state.rng.bit_generator.state,
                            "checkpoint_sha256": digest(state_path) if state_path.exists() else None,
                            "installed_identity": identity})


def sample_order(trace):
    return [i for step in trace for i in step["samples"]]


def run(installed, output_dir):
    assert np.__version__ == NUMPY_VERSION, (np.__version__, NUMPY_VERSION)
    assert sys.version_info[:3] == (3, 13, 11), sys.version
    output_dir.mkdir(parents=True, exist_ok=False)
    expected, numeric_reference = oracle()
    with tempfile.TemporaryDirectory(prefix="mojj-s5-") as temporary:
        work = Path(temporary)
        # A discoverable ambient package must not stand in for a missing target.
        installed_identity(installed)
        try:
            installed_identity(work / "absent-installation")
        except ValueError as error:
            assert str(error) == "Mojj was imported from outside the requested installation"
        else:
            raise AssertionError("Missing installation passed the identity check")
        children = []

        def launch(mode, name, state_path):
            result_path = work / f"{name}.json"
            command = [sys.executable, "-I", "-B", str(Path(__file__).resolve()),
                       "--installed", str(installed), "--worker", mode.value,
                       "--checkpoint", str(state_path), "--result", str(result_path)]
            result = subprocess.run(command, cwd=work, capture_output=True, text=True, timeout=60)
            if result.returncode:
                raise RuntimeError(f"{name} failed ({result.returncode}):\n{result.stderr[-5000:]}")
            report = json.loads(result_path.read_text())
            children.append(report)
            return report

        saved_path = work / "checkpoint.json"
        full = launch(Worker.FULL, "full", work / "unused.json")
        interrupted = launch(Worker.INTERRUPT, "interrupted", saved_path)
        saved = json.loads(saved_path.read_text())
        assert (saved["epoch"], saved["cursor"]) == (1, 4)
        assert saved["permutation"] == list(EXPECTED_ORDERS[1])
        assert saved["weights_hex"] == expected[STOP_AFTER - 1]["weights_hex"]
        saved_rng = generator()
        for order in EXPECTED_ORDERS[:2]:
            assert saved_rng.permutation(len(X)).tolist() == list(order)
        assert saved["rng_state"] == saved_rng.bit_generator.state

        resumed = launch(Worker.RESUME, "resumed", saved_path)
        assert full["trace"] == expected  # Every batch, not merely the final model.
        assert interrupted["trace"] == expected[:STOP_AFTER]
        assert resumed["trace"] == expected[STOP_AFTER:]
        assert full["weights_hex"] == resumed["weights_hex"] == expected[-1]["weights_hex"]
        assert full["rng_state"] == resumed["rng_state"]
        assert resumed["checkpoint_sha256"] == interrupted["checkpoint_sha256"] == digest(saved_path)

        controls = {}
        remaining = sample_order(resumed["trace"])
        for control in Control:
            bad = deepcopy(saved)
            if control is Control.RESEEDED_RNG:
                bad["rng_state"] = generator().bit_generator.state
            elif control is Control.ADVANCED_RNG:
                rng = generator()
                rng.bit_generator.state = bad["rng_state"]
                rng.random()  # One unrecorded draw after the checkpoint.
                bad["rng_state"] = rng.bit_generator.state
            elif control is Control.STALE_PERMUTATION:
                bad["permutation"] = list(EXPECTED_ORDERS[0])
            elif control is Control.RESET_MODEL:
                bad["weights_hex"] = [v.hex() for v in INITIAL]
            elif control is Control.WRONG_CURSOR:
                bad["cursor"] = 0
            path = work / f"{control.value}-checkpoint.json"
            write_json(path, bad)
            observed = launch(Worker.RESUME, control.value, path)
            order = sample_order(observed["trace"])
            same_order = order == remaining
            same_model = observed["weights_hex"] == full["weights_hex"]
            assert not same_model, control
            assert same_order == (control is Control.RESET_MODEL), control
            if control in (Control.RESEEDED_RNG, Control.ADVANCED_RNG):
                # RNG cannot change the already-drawn five remaining samples.
                assert order[:5] == remaining[:5] and order[5:] != remaining[5:]
            if control is Control.STALE_PERMUTATION:
                assert order[:5] != remaining[:5] and order[5:] == remaining[5:]
            controls[control.value] = {"same_remaining_order": same_order, "same_final_model": same_model,
                                       "remaining_order": order, "final_weights_hex": observed["weights_hex"]}

        rejected = []
        for field, value in (("rng_state", None), ("schema_version", 2),
                             ("numpy_version", "unsupported"), ("permutation", [0] * len(X)),
                             ("cursor", 3), ("weights_hex", ["nan", "0x0p+0"])):
            bad = deepcopy(saved)
            if value is None:
                del bad[field]
            else:
                bad[field] = value
            try:
                restore(json.loads(json.dumps(bad, allow_nan=False)))
            except ValueError as exc:
                rejected.append({"field": field, "diagnostic": str(exc)})
            else:
                raise AssertionError(f"invalid {field} accepted")

        assert len({r["pid"] for r in children}) == len(children) == 8
        assert all(r["installed_identity"] == full["installed_identity"] for r in children)
        shutil.copy2(saved_path, output_dir / "checkpoint.json")
        report = {
            "outcome": "PASS", "captured_at_utc": datetime.now(timezone.utc).isoformat(),
            "fixture": {"trial": TRIAL_ID, "seed": SEED, "bit_generator": "PCG64", "epochs": EPOCHS,
                        "batch_sizes_per_epoch": [4, 4, 1], "stop_after_batches": STOP_AFTER,
                        "stop_epoch_zero_based": 1, "stop_cursor": 4, "phrases": PHRASES},
            "expected_epoch_orders": EXPECTED_ORDERS,
            "oracle": {"method": "scalar fractions.Fraction and pinned literal sample orders",
                       "comparison": "exact float.hex at every update; no tolerance", **numeric_reference},
            "uninterrupted_trace": full["trace"], "remaining_sample_order": remaining,
            "resumed_trace_equals_uninterrupted_suffix": True,
            "final_weights_hex": resumed["weights_hex"], "final_rng_states_equal": True,
            "checkpoint_sha256": digest(output_dir / "checkpoint.json"),
            "fresh_worker_processes": len(children), "all_workers_same_installed_artifacts": True,
            "controls": controls, "rejected_checkpoints": rejected,
            "environment": {"python": sys.version, "numpy": np.__version__, "platform": platform.platform(),
                            **full["installed_identity"]},
        }
        write_json(output_dir / "result.json", report)
    print("PASS: 8 fresh workers; exact uninterrupted, checkpoint prefix, resumed suffix and Fraction oracle")
    print("PASS: five discriminating controls; missing RNG and five invalid checkpoints rejected")
    print(f"Evidence: {output_dir}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--installed", type=Path, required=True, help="uv --target wheel installation")
    parser.add_argument("--output-dir", type=Path, help="New directory for retained evidence")
    parser.add_argument("--worker", type=Worker, choices=list(Worker), help=argparse.SUPPRESS)
    parser.add_argument("--checkpoint", type=Path, help=argparse.SUPPRESS)
    parser.add_argument("--result", type=Path, help=argparse.SUPPRESS)
    args = parser.parse_args()
    sys.path.insert(0, str(args.installed.resolve()))
    if args.worker:
        worker(args.worker, args.checkpoint, args.result, args.installed)
    else:
        if args.output_dir is None:
            parser.error("--output-dir is required")
        run(args.installed.resolve(), args.output_dir.resolve())


if __name__ == "__main__":
    main()
