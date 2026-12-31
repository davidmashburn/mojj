"""Reproduce the corpus screen, existing Python trials and optional J comparison."""
from pathlib import Path
from subprocess import run, STDOUT, PIPE
import sys

scratch, repo = map(Path, sys.argv[1:3])
revision = sys.argv[3]


def git(*args):
    return run(['git', '-C', repo, *args], text=True, stdout=PIPE, check=True).stdout.splitlines()


files = [f for f in git('ls-tree', '-r', '--name-only', revision) if f.endswith('.mojj')]
matches = git('grep', '-lE', 'gather .*append|gather .*laminate|gather .*stitch', revision, '--', '*.mojj')
assert (len(files), len(matches)) == (147, 17)
assert all(':tests/trials/primitive-basis/' in f for f in matches)
print('same-line gather + join screen', len(matches), 'of', len(files), flush=True)
for directory in ('adaptive', 'adaptive-ode'):
    source = scratch / 'tests/trials/word-functions' / directory / 'compare.py'
    result = run([sys.executable, '-B', source], stdout=PIPE, text=True, check=True)
    print(directory, result.stdout.splitlines()[-1], flush=True)

j = repo / 'build/reference/runtime/j64/jconsole'
if j.is_file():
    control = run([j, '-jprofile', '/dev/null'], input="0!:0 <'control.ijs'\n",
                  text=True, stdout=PIPE, stderr=STDOUT, check=True)
    print(control.stdout, end='', flush=True)
    assert control.stdout.splitlines()[1:] == [
        'each 9 3 9', 'fork 9', 'each 9 3 9', 'fork 18',
        'safe 3', 'agenda error 6', 'each error 6']
else:
    print('SKIP optional bundled J comparison')
