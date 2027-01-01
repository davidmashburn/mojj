#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
calculus=${1:-../mojj-calculus/src}
test -f "$calculus/mojj/calculus.mojo" || {
    echo "Pass the src directory of the calculus checkout" >&2
    exit 1
}
# Both checkouts export a package named mojj. Give just the numerical module
# a separate import path without copying or editing either package.
overlay=$(mktemp -d)
trap 'unlink "$overlay/constraints.mojo"; rmdir "$overlay"' EXIT
ln -s "$PWD/src/mojj/constraints.mojo" "$overlay/constraints.mojo"
pixi run mojo run --fp-mode contract=off -I "$calculus" -I "$overlay" examples/constraints/symbolic.mojo
