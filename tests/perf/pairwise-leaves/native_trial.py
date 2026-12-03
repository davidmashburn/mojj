#!/usr/bin/env python3
"""Bounded native-Linux handoff. Does not provision hosts or perform network actions.

Run only under a parent's independent authorization. This script requires a
native-x86 attestation and explicit stop directory/deadline, and caps total work
at 180 seconds and each child at 60 seconds. No timing benchmarks are performed.
"""
import argparse
import csv
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import platform
import shutil
import signal
import subprocess
import sys
import time

from summarize import matrix, counts, check_schedule


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--mojo', required=True, type=Path)
    parser.add_argument('--stop-root', required=True, type=Path)
    parser.add_argument('--deadline', required=True, help='ISO UTC timestamp, e.g. 2026-12-03T11:08:00+00:00')
    parser.add_argument('--attest-native-x86', required=True, action='store_true', help='Operator confirms native x86 Linux, including hardware VMs; not QEMU user emulation or Rosetta')
    parser.add_argument('--counts', action='store_true', help='Also run separate opaque work and aligned-allocation probes')
    parser.add_argument('--out', default='native-results')
    args = parser.parse_args()
    if platform.system() != 'Linux' or platform.machine() not in ('x86_64', 'amd64'):
        parser.error('native x86 Linux required; local macOS/Rosetta cannot validate this failure')
    if not args.stop_root.is_dir() or not args.mojo.is_file():
        parser.error('stop-root and Mojo executable must already exist')
    args.mojo = args.mojo.resolve()
    args.stop_root = args.stop_root.resolve()
    deadline = dt.datetime.fromisoformat(args.deadline)
    if deadline.tzinfo is None:
        parser.error('deadline must include UTC offset')
    limit = time.monotonic() + 180
    root = Path(__file__).resolve().parent
    output = root / args.out
    if output.resolve().parent != root or output.exists():
        parser.error('out must be a new single directory inside this scratch harness')
    env = os.environ.copy()
    env['MODULAR_TELEMETRY_ENABLED'] = '0'
    env['PATH'] = str(args.mojo.parent) + ':' + env.get('PATH', '')

    def stopped():
        return (args.stop_root / 'event.json').exists() or (args.stop_root / 'closed').exists() or dt.datetime.now(dt.timezone.utc) >= deadline or time.monotonic() >= limit

    if stopped():
        parser.error('STOP marker/deadline/budget before creating output')
    output.mkdir()

    def run(argv, label):
        if stopped():
            raise RuntimeError('STOP marker/deadline/budget')
        with (output / (label + '.stdout')).open('w') as stdout, (output / (label + '.stderr')).open('w') as stderr:
            child = subprocess.Popen(list(map(str, argv)), cwd=root, env=env, stdout=stdout, stderr=stderr, start_new_session=True)
            phase_limit = time.monotonic() + 60
            while child.poll() is None:
                if stopped() or time.monotonic() >= phase_limit:
                    os.killpg(child.pid, signal.SIGTERM)
                    try:
                        child.wait(timeout=1)
                    except subprocess.TimeoutExpired:
                        os.killpg(child.pid, signal.SIGKILL)
                        child.wait()
                    raise RuntimeError('STOP/phase budget: ' + label)
                time.sleep(0.1)
        with (output / 'commands.jsonl').open('a') as log:
            log.write(json.dumps({'utc': dt.datetime.now(dt.timezone.utc).isoformat(), 'argv': list(map(str, argv)), 'exit': child.returncode}) + '\n')
        if child.returncode:
            raise RuntimeError(f'{label}: exit {child.returncode}; retain logs')

    result = {}
    try:
        if stopped():
            raise RuntimeError('STOP before work')
        # Hash the snapshot and every source participating in the trial.
        inputs = list((root / 'src').rglob('*.mojo')) + [root / n for n in ['matrix.mojo', 'candidates.mojo', 'historical-probe.mojo', 'minimal.mojo', 'counts.mojo', 'counted_candidates.mojo', 'counter.c', 'native_trial.py', 'summarize.py']]
        hashes = {str(p.relative_to(root)): hashlib.sha256(p.read_bytes()).hexdigest() for p in inputs}
        if hashes['historical-probe.mojo'] != 'b7cdd13b4d768d5eb45674e3aea240bcdaa63eb6fd6db651c576ad191df16b3d':
            raise ValueError('historical probe differs from hosted experiment 905733b')
        (output / 'environment.json').write_text(json.dumps({'utc': dt.datetime.now(dt.timezone.utc).isoformat(), 'platform': platform.platform(), 'uname': list(platform.uname()), 'native_x86_attested': True, 'cpuinfo': Path('/proc/cpuinfo').read_text(), 'source_sha256': hashes}, indent=2) + '\n')
        run([args.mojo, '--version'], 'mojo-version')
        version = (output / 'mojo-version.stdout').read_text() + (output / 'mojo-version.stderr').read_text()
        if '1.1.0 (8189361e)' not in version:
            raise RuntimeError('Pinned Mojo 1.1.0 (8189361e) required to compare with the hosted failure; retain version evidence')
        run(['lscpu'], 'lscpu')
        # Preserve historical module name "probe", not an alternate caller.
        historical = output / 'probe.mojo'
        shutil.copyfile(root / 'historical-probe.mojo', historical)
        for mode in ['default', 'contract-off']:
            flags = [] if mode == 'default' else ['--fp-mode', 'contract=off']
            for name, source in [('historical', historical), ('minimal', root / 'minimal.mojo'), ('matrix', root / 'matrix.mojo')]:
                binary = output / (name + '-' + mode)
                run([args.mojo, 'build', *flags, '-I', root / 'src', '-I', root, source, '-o', binary], 'build-' + name + '-' + mode)
                run([binary], name + '-' + mode)
            old = [r for r in csv.reader((output / ('historical-' + mode + '.stdout')).open()) if r[0] == 'summary']
            check_schedule(old, 5, "9a5143efcde23e91d0049763afefea8f079fc08448c142e3e884ee4b7c76f099")
            result[mode] = {'historical_cases': sum(int(r[4]) for r in old), 'historical_direct_bad': sum(int(r[8]) for r in old), 'matrix': matrix(output / ('matrix-' + mode + '.stdout'))}
            (output / 'progress.json').write_text(json.dumps({'status': 'INCOMPLETE', 'results': result}, indent=2) + '\n')
            # Assembly is from the SAME native default target, not generic x86 cross output.
            run([args.mojo, 'build', *flags, '--emit', 'asm', '-I', root / 'src', '-I', root, root / 'matrix.mojo', '-o', output / ('matrix-' + mode + '.s')], 'asm-' + mode)
        if args.counts:
            obj = output / 'counter.o'
            run(['cc', '-c', '-fPIC', root / 'counter.c', '-o', obj], 'build-counter')
            for mode in ['default', 'contract-off']:
                flags = [] if mode == 'default' else ['--fp-mode', 'contract=off']
                binary = output / ('counts-' + mode)
                run([args.mojo, 'build', *flags, '-I', root / 'src', '-I', root, '-Xlinker', obj, '-Xlinker', '--wrap=KGEN_CompilerRT_AlignedAlloc', '-Xlinker', '--wrap=KGEN_CompilerRT_AlignedFree', root / 'counts.mojo', '-o', binary], 'build-counts-' + mode)
                run([binary], 'counts-' + mode)
                result[mode]['counts'] = counts(output / ('counts-' + mode + '.stdout'))
        passed = all(r['historical_cases'] == 107436 and r['historical_direct_bad'] > 0 and r['matrix']['complete'] and r['matrix']['CD_pass'] for r in result.values())
        if args.counts:
            passed &= all(r['counts']['rows'] == 268 and r['counts']['work_failures'] == 0 and r['counts']['allocation_bound_pass'] for r in result.values())
        record = {'status': 'RESTRICTED_NATIVE_CORPUS_PASS_REQUIRES_CODEGEN_REVIEW' if passed else 'HOLD', 'results': result, 'counts_requested': args.counts, 'native_codegen_review': 'not automated; inspect actual List specialization, leaf and replay tail calls and recursive combine'}
        (output / 'result.json').write_text(json.dumps(record, indent=2) + '\n')
        print(json.dumps(record, indent=2))
        return 0 if passed else 1
    except BaseException as exc:
        (output / 'INCOMPLETE.txt').write_text(str(exc) + '\n')
        (output / 'result.json').write_text(json.dumps({'status': 'INCOMPLETE', 'error': str(exc), 'results': result, 'counts_requested': args.counts}, indent=2) + '\n')
        raise


if __name__ == '__main__':
    sys.exit(main())
