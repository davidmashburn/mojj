#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
calculus=${1:-../mojj-calculus/src}
test -f "$calculus/mojj/calculus.mojo" || {
    echo "Pass the src directory of the calculus checkout" >&2
    exit 1
}
# Both checkouts export a package named mojj. Give the numerical solver and physics
# a separate import path without copying or editing either package.
overlay=$(mktemp -d)
trap 'rm -rf "$overlay"' EXIT
mkdir "$overlay/numerical"
touch "$overlay/numerical/__init__.mojo"
for module in constraints _qr physics; do
    ln -s "$PWD/src/mojj/$module.mojo" "$overlay/numerical/$module.mojo"
done
pixi run mojo run --fp-mode contract=off -I "$calculus" -I "$overlay" examples/constraints/symbolic.mojo
