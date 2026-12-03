#!/usr/bin/env python3
"""Independent CSV acceptance evaluator; no compilation or execution."""
import argparse
import csv
import hashlib
import json
from pathlib import Path


# Freeze the ordered fixture keys independently of the platform's numerical results.
def check_schedule(rows, width, expected):
    keys = (",".join(row[:width]) for row in rows)
    if hashlib.sha256("\n".join(keys).encode()).hexdigest() != expected:
        raise ValueError("Incomplete or unexpected fixture schedule")


def matrix(path):
    rows = list(csv.reader(Path(path).open()))
    summaries = [r for r in rows if r[0] == 'summary']
    check_schedule(summaries, 6, "cd999ba924c0af74e9c2ad2f5fde4a7821e316db9920485069692911fece521e")
    suites = {}
    for suite, expected in [('0', 107436), ('1', 78960)]:
        selected = [r for r in summaries if r[1] == suite]
        suites[suite] = {
            'cases': sum(int(r[5]) for r in selected),
            'expected_cases': expected,
            'direct_bad': sum(int(r[6]) for r in selected),
            'A_block_bad': sum(int(r[7]) for r in selected),
            'B_ambiguous_leaf_bad': sum(int(r[8]) for r in selected),
            'C_replay_bad': sum(int(r[9]) for r in selected),
            'D_ambiguous_node_bad': sum(int(r[10]) for r in selected),
        }
    return {
        'path': str(path),
        'suites': suites,
        'complete': all(r['cases'] == r['expected_cases'] for r in suites.values()),
        'all_candidates_pass': all(
            all(r[k] == 0 for k in ['A_block_bad', 'B_ambiguous_leaf_bad', 'C_replay_bad', 'D_ambiguous_node_bad'])
            for r in suites.values()
        ),
        'CD_pass': all(r['C_replay_bad'] == r['D_ambiguous_node_bad'] == 0 for r in suites.values()),
        'mismatch_rows': [r for r in rows if r[0] == 'candidate_mismatch'],
    }


def counts(path):
    rows = [r for r in csv.reader(Path(path).open()) if r[0] == 'counts']
    check_schedule(rows, 4, "ea5569e11a88a206e58275ecdd41d60a29c3405027750d84ef8ce096410a93bc")
    return {
        'path': str(path),
        'rows': len(rows),
        'expected_rows': 268,
        'work_failures': sum(int(r[4]) != int(r[2]) or int(r[5]) != int(r[2]) or int(r[6]) != 0 for r in rows),
        'allocation_observations': sorted(set(tuple(map(int, r[11:16])) for r in rows)),
        'allocation_hook_observed': bool(rows) and all(int(r[11]) > 0 for r in rows),
        'allocation_bound_pass': bool(rows) and all(tuple(map(int, r[11:16])) == (2, 2, 2064, 2064, 0) for r in rows),
        'maximum_depth': max((int(r[7]) for r in rows), default=0),
        'maximum_n': max((int(r[2]) for r in rows), default=0),
        'D_join_replay_cases': sum(r[1] == '3' and int(r[10]) > 0 for r in rows),
        'D_maximum_join_replays': max((int(r[10]) for r in rows if r[1] == '3'), default=0),
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('directory', type=Path)
    parser.add_argument('--inject-bitflip', action='store_true', help='Negative control: force one candidate mismatch in evaluator input')
    args = parser.parse_args()
    result = {}
    for mode in ['default', 'contract-off']:
        result[mode] = {
            'matrix': matrix(args.directory / f'matrix-{mode}.stdout'),
            'counts': counts(args.directory / f'counts-{mode}.stdout'),
        }
    if args.inject_bitflip:
        result['default']['matrix']['suites']['0']['D_ambiguous_node_bad'] += 1
        result['default']['matrix']['CD_pass'] = False
        result['default']['matrix']['all_candidates_pass'] = False
    passed = all(
        r['matrix']['complete'] and r['matrix']['all_candidates_pass']
        and r['counts']['rows'] == r['counts']['expected_rows']
        and r['counts']['work_failures'] == 0
        and r['counts']['allocation_bound_pass']
        for r in result.values()
    )
    print(json.dumps({'passed': passed, 'results': result}, indent=2))
    raise SystemExit(0 if passed else 1)


if __name__ == '__main__':
    main()
