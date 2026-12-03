"""Frozen finite choices and reproducible paired schedule; no external dependencies."""
from enum import IntEnum, StrEnum
from itertools import permutations
import random
class Arm(IntEnum):
    EAGER=0
    BLOCK=1
    NODE=2
class FPMode(StrEnum):
    DEFAULT='default'
    CONTRACT_OFF='contract-off'
class Scenario(IntEnum):
    FINITE=0
    SINGLE=1
    CONFLICT=2
class Gate(StrEnum):
    DIAGNOSTIC='diagnostic'
    PASSES='passes'
    REGRESSION='practical_regression'
    INCONCLUSIVE='inconclusive'
class Decision(StrEnum):
    PROMISING='PROMISING_FOR_THIS_LARGE_WORKLOAD'
    HOLD='HOLD'
class Phase(StrEnum):
    BUILD='build-check'
    MEASURE='measure'
class BuildStatus(StrEnum):
    REVIEW_REQUIRED='CORRECTNESS_GATES_PASS_CODEGEN_REVIEW_REQUIRED'
    MEASURED='MEASURED_COMPLETE_ANALYSIS_PENDING'
MODES=tuple(FPMode)
BLOCKS=24
ATOMS=524288
# n, scenario, mean (map is LogExpit except cell 8, Absolute)
CELLS=((128,Scenario.FINITE,False),(129,Scenario.CONFLICT,False),
       (65536,Scenario.FINITE,False),(65536,Scenario.FINITE,True),
       (65536,Scenario.SINGLE,False),(65536,Scenario.SINGLE,True),
       (65536,Scenario.CONFLICT,False),(65536,Scenario.CONFLICT,True),
       (65536,Scenario.FINITE,False))
SEED=20261203
FIELDS=['mode','cell','block','position','arm','n','scenario','mean','reps','total_ns','oracle_bits','last_bits','count','errors','sink']

def schedule():
    rng=random.Random(SEED);jobs=[]
    for mode in MODES:
        for cell in range(len(CELLS)):
            orders=list(permutations(range(len(Arm))))*4;rng.shuffle(orders)
            for block,order in enumerate(orders):
                jobs.append({'mode':str(mode),'cell':cell,'block':block,'order':list(order)})
    rng.shuffle(jobs)
    return jobs

def sink_hash(bits,reps):
    state=0;mask=(1<<64)-1
    for count in range(reps):
        state=(((state<<7)|(state>>57)) ^ bits ^ ((0x9e3779b97f4a7c15+count)&mask))&mask
    return state
