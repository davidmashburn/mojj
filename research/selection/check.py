"""Use the CLI's own worklist lowering, then compile the complete native probe."""
from pathlib import Path
from subprocess import run
from textwrap import indent
import sys

scratch, repo = map(Path, sys.argv[1:3])
sys.path.insert(0, str(scratch / 'bin'))
from mojj_worklist import ASSIGN, lower_visit

lines = Path('guard.mojj').read_text().splitlines()
blocks = []
for line in lines[:2]:
    name, expression = ASSIGN.fullmatch(line).groups()
    blocks.append(f'env.assign("{name}", evaluate["{expression.strip()}"](env))')
for i in [2, 4]:
    blocks.append(lower_visit(lines[i], [lines[i+1]], {}).replace('worklist', f'worklist{i}'))
source = Path('trial.mojo').read_text().replace('    # GUARD', indent('\n'.join(blocks), '    '))
(scratch / 'probe.mojo').write_text(source)
run([repo/'.pixi/envs/default/bin/mojo', 'build', '-O', '1', '-I', scratch/'src',
     scratch/'probe.mojo', '-o', scratch/'probe'], check=True)
run([scratch/'probe'], check=True)
