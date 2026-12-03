#!/usr/bin/env python3
"""Validate complete paired raw rows before any inference; conditional host-run analysis."""
import argparse, collections, csv, json, math, random, statistics
from pathlib import Path
from design import Arm, FPMode, Gate, Decision, CELLS, BLOCKS, ATOMS, schedule, sink_hash
from guarded import Guard


def validate(rows,partial=False):
    expected={}
    for job in schedule():
        for position,arm in enumerate(job['order']):expected[(job['mode'],job['cell'],job['block'],position)]=Arm(arm)
    seen=set();paired={};hashes={};observed_order=[]
    for r in rows:
        mode=FPMode(r['mode']);cell=int(r['cell']);block=int(r['block']);pos=int(r['position']);arm=Arm(int(r['arm']))
        key=(str(mode),cell,block,pos)
        if key not in expected or key in seen or expected[key]!=arm:raise ValueError('duplicate/extra/wrong-order sample: '+str(key))
        seen.add(key);observed_order.append(key);n,scenario,mean=CELLS[cell];reps=max(1,ATOMS//n)
        if tuple(int(r[k]) for k in ['n','scenario','mean','reps'])!=(n,int(scenario),int(mean),reps):raise ValueError('fixture/repetitions changed')
        oracle=int(r['oracle_bits']);last=int(r['last_bits']);count=int(r['count']);errors=int(r['errors']);sink=int(r['sink'])
        if (oracle,reps) not in hashes:hashes[oracle,reps]=sink_hash(oracle,reps)
        expected_sink=hashes[oracle,reps]
        if not 0<=oracle<1<<64 or last!=oracle or count!=reps or errors or sink!=expected_sink:raise ValueError('oracle/count/sink gate failed: '+str(key))
        ns=int(r['total_ns'])
        if ns<=0:raise ValueError('nonpositive measurement')
        paired.setdefault((str(mode),cell,block),{})[arm]=r
    if not partial and seen!=set(expected):raise ValueError(f'incomplete samples: {len(seen)}/{len(expected)}')
    if observed_order!=list(expected)[:len(observed_order)]:raise ValueError('sample chronology differs from frozen schedule')
    for key,group in paired.items():
        if set(group)!=set(Arm):raise ValueError('incomplete paired block: '+str(key))
        if len({r['oracle_bits'] for r in group.values()})!=1 or len({r['sink'] for r in group.values()})!=1:raise ValueError('unequal paired oracle/sinks')
    return paired


def analyze(rows, resamples=50000, check=lambda:None):
    pairs=validate(rows);results=[]
    orders={(j['mode'],j['cell'],j['block']):tuple(j['order']) for j in schedule()}
    chronology={(j['mode'],j['cell'],j['block']):i for i,j in enumerate(schedule())}
    rng=random.Random(20261204)
    for mode in FPMode:
        for cell in range(len(CELLS)):
            check()
            block_order=sorted(range(BLOCKS),key=lambda b:chronology[str(mode),cell,b])
            groups=[pairs[str(mode),cell,b] for b in block_order]
            eager=[int(g[Arm.EAGER]['total_ns'])/int(g[Arm.EAGER]['reps']) for g in groups]
            drift=statistics.median(eager[12:])/statistics.median(eager[:12])
            for arm in [Arm.BLOCK,Arm.NODE]:
                logs=[math.log(int(g[Arm.EAGER]['total_ns'])/int(g[arm]['total_ns'])) for g in groups]
                strata=collections.defaultdict(list)
                for b,value in zip(block_order,logs):strata[orders[str(mode),cell,b]].append(value)
                if sorted(map(len,strata.values()))!=[4]*6:raise ValueError('unbalanced arm-order strata')
                boot=[]
                for sample_index in range(resamples):
                    if sample_index%1024==0:check()
                    sampled=[rng.choice(bucket) for bucket in strata.values() for __ in range(4)]
                    boot.append(statistics.median(sampled))
                boot.sort()
                quantile=lambda p:math.exp(boot[min(len(boot)-1,int(p*len(boot)))])
                primary=cell in [2,3];guard=cell in [4,5,6,7]
                alpha=.05/8 if primary else .05/16 if guard else .025
                interval=[quantile(.025),quantile(.975)]
                low=quantile(alpha);high=quantile(1-alpha)
                floor=min(int(g[Arm.EAGER]['total_ns']) for g in groups)<1_000_000
                valid=not (abs(drift-1)>.10 or (primary and floor))
                threshold=1.05 if primary else 1/1.05 if guard else None
                state=Gate.DIAGNOSTIC
                if threshold is not None:
                    state=Gate.INCONCLUSIVE if not valid else Gate.PASSES if low>=threshold else Gate.REGRESSION if high<1/1.05 else Gate.INCONCLUSIVE
                results.append({'mode':str(mode),'cell':cell,'arm':arm.name,'paired_blocks':len(groups),
                    'median_speed_ratio':math.exp(statistics.median(logs)),'pointwise_95_interval':interval,
                    'familywise_one_sided_alpha':alpha,'lower_bound':low,'upper_bound':high,
                    'eager_ns_per_op_median':statistics.median(eager),
                    'candidate_ns_per_op_median':statistics.median(int(g[arm]['total_ns'])/int(g[arm]['reps']) for g in groups),
                    'eager_second_half_over_first':drift,'submillisecond_eager_sample':floor,
                    'chronological_block_ids':block_order,'paired_speed_ratio_by_block':[math.exp(x) for x in logs], 'gate':state})
    decisions={}
    for arm in [Arm.BLOCK,Arm.NODE]:
        selected=[r for r in results if r['arm']==arm.name and r['cell'] in range(2,8)]
        decisions[arm.name]=Decision.PROMISING if all(r['gate']==Gate.PASSES for r in selected) else Decision.HOLD
    return {'status':'COMPLETE_CONDITIONAL_HOST_SESSION_ANALYSIS','rows':len(rows),'decisions':decisions,
        'scope':'Fixed warm-cache inputs/extent, paired blocks on one native host/session; intervals do not establish multi-host performance or product eligibility.', 'results':results}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('csv',type=Path);parser.add_argument('out',type=Path)
    parser.add_argument('--inject-bitflip',action='store_true');parser.add_argument('--validate-only',action='store_true')
    parser.add_argument('--stop-root',required=True,type=Path);parser.add_argument('--deadline',required=True)
    args=parser.parse_args()
    if args.out.exists():parser.error('new output file required')
    guard=Guard(args.stop_root,args.deadline,60,args.out.parent)
    rows=list(csv.DictReader(args.csv.open()));guard.check()
    if args.inject_bitflip:rows[0]['last_bits']=str(int(rows[0]['last_bits'])^1)
    if args.validate_only:
        validate(rows);result={'rows':len(rows),'status':'PAIR_AND_SINK_GATES_PASS'}
    else:result=analyze(rows,check=guard.check)
    guard.check()
    args.out.write_text(json.dumps(result,indent=2)+'\n')
    print(json.dumps({k:v for k,v in result.items() if k!='results'}))
if __name__=='__main__':main()
