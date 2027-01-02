#!/bin/sh
# Run from the repository root with pixi run sh .../check.sh.
set -eu
here=$(dirname "$0")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
case $(uname) in
    Darwin) cc -O2 -dynamiclib "$here/flags.c" -o "$work/flags.dylib"
            lib="$work/flags.dylib" ;;
    *) cc -O2 -shared -fPIC "$here/flags.c" -lm -o "$work/flags.so"
       lib="$work/flags.so" ;;
esac
check() {
    for probe in check rounding minimum log_expit difference minimum_fold panels statistics scales; do
        mojo build "$@" -I src -Xlinker "$lib" "$here/$probe.mojo" -o "$work/$probe"
        "$work/$probe"
    done
}
check
check --fp-mode contract=off
