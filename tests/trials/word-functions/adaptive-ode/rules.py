"""Shared scalar Euler/Heun calculations, states, policies and recorded work."""
from dataclasses import dataclass, field, replace
from enum import Enum
from math import isfinite, sqrt


class Status(Enum):
    RUNNING = "running"
    COMPLETE = "complete"
    TRIAL_LIMIT = "trial limit"
    STEP_LIMIT = "accepted step limit"
    STEP_FLOOR = "step floor"
    NO_PROGRESS = "time cannot advance"
    NONFINITE = "nonfinite trial"


class Decision(Enum):
    ACCEPT = "accept"
    REJECT = "reject"
    NONFINITE = "nonfinite"


@dataclass(frozen=True)
class Config:
    end: float
    atol: float = 1e-7
    rtol: float = 1e-4
    min_h: float = 1e-12
    max_trials: int = 20_000
    max_steps: int = 10_000

    def __post_init__(self):
        if (not all(isfinite(v) for v in (self.end, self.atol, self.rtol, self.min_h))
                or self.atol < 0 or self.rtol < 0 or self.atol+self.rtol <= 0
                or self.min_h <= 0
                or type(self.max_trials) is not int or type(self.max_steps) is not int
                or self.max_trials < 0 or self.max_steps < 0):
            raise ValueError("invalid finite solver limits or tolerances")


@dataclass(frozen=True)
class State:
    t: float
    y: float
    h: float
    trials: int = 0
    steps: int = 0
    status: Status = Status.RUNNING


@dataclass(frozen=True)
class Attempt:
    state: State
    end: float
    h: float
    euler: float
    heun: float
    error: float
    tolerance: float
    decision: Decision


@dataclass(frozen=True)
class Halt:
    state: State
    status: Status


@dataclass
class Trace:
    attempts: list[Attempt] = field(default_factory=list)
    evaluations: int = 0


def initial(config, t, y, h):
    if not all(isfinite(v) for v in (t, y, h)) or t > config.end or h <= 0:
        raise ValueError("expected a finite forward problem and positive step")
    return State(t, y, h, status=Status.COMPLETE if t == config.end else Status.RUNNING)


def vocabulary(f, config):
    trace = Trace()

    def trial(state):
        for condition, status in (
            (state.trials >= config.max_trials, Status.TRIAL_LIMIT),
            (state.steps >= config.max_steps, Status.STEP_LIMIT),
            (state.h < config.min_h, Status.STEP_FLOOR),
        ):
            if condition:
                return Halt(state, status)
        remaining = config.end-state.t
        h = min(state.h, remaining)
        end = config.end if h == remaining else state.t+h
        if end <= state.t:
            return Halt(state, Status.NO_PROGRESS)
        slope = f(state.t, state.y)
        euler = state.y + h*slope
        heun = state.y + (h/2)*(slope + f(end, euler))
        trace.evaluations += 2
        error = abs(heun-euler)
        tolerance = config.atol + config.rtol*max(abs(state.y), abs(heun))
        finite = all(isfinite(v) for v in (euler, heun, error, tolerance))
        decision = (Decision.NONFINITE if not finite else
                    Decision.ACCEPT if error <= tolerance else Decision.REJECT)
        candidate = Attempt(replace(state, trials=state.trials+1), end, h,
                            euler, heun, error, tolerance, decision)
        trace.attempts.append(candidate)
        return candidate

    def factor(candidate, safety, ceiling):
        return ceiling if candidate.error == 0 else min(
            ceiling, max(0.1, safety*sqrt(candidate.tolerance/candidate.error))
        )

    def shrink(candidate):
        if not isinstance(candidate, Attempt) or candidate.decision is not Decision.REJECT:
            raise ValueError("only a rejected trial can be retried")
        return trial(replace(candidate.state, h=candidate.h*factor(candidate, 0.9, 0.5)))

    def grow(candidate, safety=0.9, ceiling=2.0):
        if isinstance(candidate, Halt):
            return replace(candidate.state, status=candidate.status)
        if candidate.decision is Decision.NONFINITE:
            return replace(candidate.state, status=Status.NONFINITE)
        if candidate.decision is not Decision.ACCEPT:
            raise ValueError("a rejected trial cannot advance the accepted state")
        return State(candidate.end, candidate.heun,
                     candidate.h*factor(candidate, safety, ceiling),
                     candidate.state.trials, candidate.state.steps+1,
                     Status.COMPLETE if candidate.end == config.end else Status.RUNNING)

    words = dict(trial=trial, shrink=shrink,
                 settled=lambda candidate: isinstance(candidate, Halt) or candidate.decision is not Decision.REJECT,
                 grow=grow, cautious=lambda candidate: grow(candidate, 0.7, 1.25),
                 finished=lambda state: state.status is not Status.RUNNING,
                 report=lambda state: state)
    return words, trace
