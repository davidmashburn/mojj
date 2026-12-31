#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
repo=${1:?pass the absolute path to your Mojj checkout}
rev=a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e
envroot="$repo/.pixi/envs/default"
export MODULAR_HOME="$envroot/share/max"
export PATH="$envroot/bin:$PATH"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
case ${2:---pinned} in
    --pinned)
        echo "Mojj $rev"
        git -C "$repo" archive "$rev" src | tar -xf - -C "$work"
        ;;
    --live)
        echo "Working copy at $(git -C "$repo" rev-parse HEAD)"
        git -C "$repo" status --short -- src/mojj
        cp -R "$repo/src" "$work/src"
        ;;
    *) echo "expected --pinned or --live" >&2; exit 2 ;;
esac
"$envroot/bin/mojo" --version
"$envroot/bin/mojo" build -O 1 -I "$work/src" trial.mojo -o "$work/trial"
"$work/trial"
