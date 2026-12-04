"""Run both poems, compare every trial, and check analytical solutions and limits."""
from math import exp, inf
from pathlib import Path

import explicit
import poem_eval
from rules import Config, Decision, Status, initial, vocabulary

HERE = Path(__file__).resolve().parent
ARMS = ((explicit.read, (HERE/"iterate.mojj").read_text()),
        (poem_eval.read, (HERE/"recursive.mojj").read_text()))


def fingerprint(trace):
    # hex also makes nonfinite values comparable between independent runs.
    return (trace.evaluations, tuple(
        (attempt.state.t.hex(), attempt.state.y.hex(), attempt.state.h.hex(),
         attempt.state.trials, attempt.state.steps, attempt.end.hex(),
         attempt.h.hex(), attempt.euler.hex(), attempt.heun.hex(),
         attempt.error.hex(), attempt.tolerance.hex(), attempt.decision)
        for attempt in trace.attempts
    ))


def check_transitions(state, trace):
    accepted = sum(a.decision is Decision.ACCEPT for a in trace.attempts)
    assert state.steps == accepted
    assert state.trials == len(trace.attempts)
    assert trace.evaluations == 2*len(trace.attempts)
    for previous, current in zip(trace.attempts, trace.attempts[1:]):
        if previous.decision is Decision.ACCEPT:
            assert current.state.t == previous.end
            assert current.state.y == previous.heun
            assert current.state.steps == previous.state.steps+1
        else:
            assert previous.decision is Decision.REJECT
            assert (current.state.t, current.state.y, current.state.steps) == (
                previous.state.t, previous.state.y, previous.state.steps
            )
            assert current.h < previous.h
        assert current.state.trials == previous.state.trials+1


def paired(f, config, *, t=0.0, y=1.0, h=0.8, changed=False):
    runs = []
    for reader, source in ARMS:
        words, trace = vocabulary(f, config)
        if changed:
            source = source.replace("grow", "cautious")
        result = reader(source, words)(initial(config, t, y, h))
        check_transitions(result, trace)
        runs.append((result, trace))
    (left, left_trace), (right, right_trace) = runs
    assert left == right and left.y.hex() == right.y.hex()
    assert fingerprint(left_trace) == fingerprint(right_trace)
    return left, left_trace


def summary(name, state, trace, oracle=None):
    rejected = sum(a.decision is Decision.REJECT for a in trace.attempts)
    error = "" if oracle is None else f" error={abs(state.y-oracle):.3g}"
    print(f"{name}: status={state.status.value} accepted={state.steps} "
          f"rejected={rejected} evaluations={trace.evaluations}{error}")


def main():
    cases = (
        ("decay", lambda t, y: -y, Config(2.0), 1.0, exp(-2.0), 3e-5),
        ("gaussian", lambda t, y: -2*t*y, Config(2.0), 1.0, exp(-4.0), 3e-5),
        ("logistic", lambda t, y: y*(1-y), Config(4.0), 0.1,
         1/(1+9*exp(-4.0)), 6e-5),
        ("tight decay", lambda t, y: -y,
         Config(2.0, atol=1e-9, rtol=1e-6), 1.0, exp(-2.0), 3e-7),
    )
    for name, f, config, y, oracle, bound in cases:
        state, trace = paired(f, config, y=y)
        assert state.status is Status.COMPLETE and state.t == config.end
        assert abs(state.y-oracle) < bound, (name, state.y, oracle)
        assert any(a.decision is Decision.REJECT for a in trace.attempts), name
        assert len({a.h.hex() for a in trace.attempts if a.decision is Decision.ACCEPT}) > 1
        summary(name, state, trace, oracle)
        if name == "logistic":
            changed, changed_trace = paired(f, config, y=y, changed=True)
            assert changed.status is Status.COMPLETE and abs(changed.y-oracle) < bound
            assert fingerprint(changed_trace) != fingerprint(trace)
            assert changed.y.hex() != state.y.hex()
            assert changed.steps != state.steps
            summary("logistic, cautious word", changed, changed_trace, oracle)

    f = lambda t, y: -y
    for name, config, expected in (
        ("trial cap", Config(2.0, max_trials=1), Status.TRIAL_LIMIT),
        ("accepted cap", Config(2.0, max_steps=1), Status.STEP_LIMIT),
        ("step floor", Config(2.0, min_h=0.2), Status.STEP_FLOOR),
    ):
        state, trace = paired(f, config)
        assert state.status is expected and state.t < config.end
        assert state.trials <= config.max_trials and state.steps <= config.max_steps
        if expected is Status.TRIAL_LIMIT:
            assert state.t == 0 and state.y == 1 and state.steps == 0
        summary(name, state, trace)

    state, trace = paired(f, Config(1e16+4), t=1e16, h=0.25)
    assert state.status is Status.NO_PROGRESS and trace.evaluations == 0
    summary("time floor", state, trace)
    state, trace = paired(lambda t, y: inf, Config(1.0))
    assert state.status is Status.NONFINITE and state.y == 1.0 and state.steps == 0
    summary("nonfinite slope", state, trace)
    state, trace = paired(f, Config(0.0))
    assert state.status is Status.COMPLETE and not trace.attempts
    state, trace = paired(f, Config(1.0, max_trials=0))
    assert state.status is Status.TRIAL_LIMIT and not trace.attempts
    # Independent one-step values also check the shared numerical kernel.
    state, trace = paired(f, Config(0.1, atol=0.01, rtol=0.0), h=0.1)
    assert state.status is Status.COMPLETE and state.steps == 1 and state.y == 0.905
    assert trace.attempts[0].euler == 0.9

    for kwargs in ({"max_trials": inf}, {"max_steps": 1.5}, {"max_trials": -1},
                   {"atol": 0.0, "rtol": 0.0}, {"min_h": 0.0}, {"end": inf}):
        try:
            Config(**({"end": 1.0} | kwargs))
        except ValueError:
            pass
        else:
            raise AssertionError("invalid finite limit was accepted")

    for config, t, y, h in ((Config(1.0), 2.0, 1.0, 0.1),
                             (Config(1.0), 0.0, inf, 0.1),
                             (Config(1.0), 0.0, 1.0, 0.0)):
        try:
            initial(config, t, y, h)
        except ValueError:
            pass
        else:
            raise AssertionError("invalid initial problem was accepted")

    # A malformed nonterminating poem is bounded separately from solver work.
    try:
        poem_eval.read("solution state is solution state", {}, evaluation_limit=100)(None)
    except poem_eval.EvaluationLimit:
        pass
    else:
        raise AssertionError("reader evaluation budget did not stop recursion")
    # Lazy choose must skip the recursive arm when no work is needed.
    words, trace = vocabulary(f, Config(0.0))
    recursive = ARMS[1][1].replace("(grow (settle (trial state)))", "state")
    state = poem_eval.read(recursive, words, evaluation_limit=20)(initial(Config(0.0), 0.0, 1.0, 0.8))
    assert state.status is Status.COMPLETE and not trace.attempts
    print("zero interval, zero budget, one-step oracle, invalid input, lazy branch and reader fuel checks passed")


if __name__ == "__main__":
    main()
