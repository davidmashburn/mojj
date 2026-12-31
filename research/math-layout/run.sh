#!/usr/bin/env bash
# Headless macOS probe, using a pre-existing Pixi environment and HarfBuzz.
set -euo pipefail
base=$(cd "$(dirname "$0")" && pwd)
repo=${1:?provide the absolute path to a local Moxi checkout}
rev=f8d02152c1ddbbdcd1db13a82557d3bc9e54b43f
hb=${MOXI_HARFBUZZ_PREFIX:-/opt/homebrew/opt/harfbuzz}
envroot="$repo/.pixi/envs/default"
export PATH="$envroot/bin:$PATH"
export MODULAR_HOME="$envroot/share/max"
work=$(mktemp -d /tmp/mojj-layout.XXXXXXXX)
trap 'rm -rf "$work"' EXIT
cd "$work"
git -C "$repo" archive "$rev" src native/macos_window.m native/math/font.m \
    native/macos_window_tables.def 'native/*.inc' 'native/*.h' assets/math | tar -xf -
"$envroot/bin/mojo" --version
clang -O2 -fobjc-arc -fmodules -c native/macos_window.m -o window.o
clang -O2 -fobjc-arc -fmodules -I "$hb/include/harfbuzz" -c native/math/font.m -o font.o
"$envroot/bin/mojo" build -O 1 -I src "$base/measure.mojo" \
    -Xlinker "$work/window.o" -Xlinker "$work/font.o" \
    -Xlinker "$hb/lib/libharfbuzz.dylib" -Xlinker -framework -Xlinker Cocoa \
    -Xlinker -framework -Xlinker CoreText -o measure
./measure
