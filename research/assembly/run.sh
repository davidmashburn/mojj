#!/usr/bin/env bash
# Use only an already installed Pixi environment. No checkout or dependency update.
set -euo pipefail
cd "$(dirname "$0")"
repo=${1:?pass the absolute path to the Mojj checkout}
rev=a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e
envroot="$repo/.pixi/envs/default"
export MODULAR_HOME="$envroot/share/max"
export PATH="$envroot/bin:$PATH"
"$envroot/bin/mojo" --version
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git -C "$repo" archive "$rev" src | tar -xf - -C "$work"
"$envroot/bin/mojo" build -O 1 -I "$work/src" trial.mojo -o "$work/trial"
"$work/trial" > "$work/compiled"
python3 check.py < "$work/compiled"
"$envroot/bin/mojo" run -O 1 -I "$work/src" trial.mojo > "$work/runner"
cmp "$work/compiled" "$work/runner"
echo 'PASS: compiled and runner output agree with both phrase modes'
