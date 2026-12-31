#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
repo=${1:?absolute path to Mojj checkout with installed Pixi default environment}
revision=a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e
export PATH="$repo/.pixi/envs/default/bin:$PATH"
export MODULAR_HOME="$repo/.pixi/envs/default/share/max"
"$repo/.pixi/envs/default/bin/mojo" --version
python3 -B - "$repo" "$revision" <<'PYTHON'
from pathlib import Path
from subprocess import run, PIPE
from tempfile import TemporaryDirectory
import sys
repo, revision = sys.argv[1:]
with TemporaryDirectory() as scratch:
    archive = run(['git', '-C', repo, 'archive', revision, 'src', 'bin',
                   'tests/trials/word-functions/adaptive', 'tests/trials/word-functions/adaptive-ode'],
                  stdout=PIPE, check=True)
    run(['tar', '-xf', '-', '-C', scratch], input=archive.stdout, check=True)
    run([sys.executable, '-B', 'controls.py', scratch, repo, revision], check=True)
    run([sys.executable, '-B', 'check.py', scratch, repo], check=True)
PYTHON
