#!/bin/sh
# Correctness only. Run inside the pinned Mojo environment from the repo root.
set -eu
out=${1:?usage: sh tests/openblas/run-fixtures.sh OUTPUT_DIRECTORY [IMPORT_ROOT]}
imports=${2:-src}
mkdir -p "$out"
out=$(cd "$out" && pwd)
case $(uname -s) in
    Darwin) shared=-dynamiclib ;;
    Linux) shared=-shared ;;
    *) echo 'Unsupported fixture platform' >&2; exit 1 ;;
esac

build_fixture() {
    name=$1
    shift
    "${CC:-cc}" "$shared" -fPIC -O2 -ffp-contract=off "$@" tests/openblas/fixture.c -o "$out/$name.so"
}
build_fixture valid
build_fixture missing-config -DFIXTURE_NO_CONFIG
build_fixture ilp64 -DFIXTURE_ILP64
build_fixture missing-gemm -DFIXTURE_NO_GEMM
build_fixture null-config -DFIXTURE_NULL_CONFIG
build_fixture long-config -DFIXTURE_LONG_CONFIG
build_fixture unknown -DFIXTURE_UNKNOWN
build_fixture no-cblas -DFIXTURE_NO_CBLAS
mojo build --fp-mode contract=off -I "$imports" tests/test_openblas.mojo -o "$out/test-openblas"
: > "$out/trace.log"
MOJJ_OPENBLAS_TRACE="$out/trace.log" "$out/test-openblas" "$out/valid.so" "$out"
# Includes a complete load/use/unload before the longer reuse test.
test "$(grep -c '^load ' "$out/trace.log")" -eq 9
test "$(grep -c '^unload ' "$out/trace.log")" -eq 9
grep -q '^unload config=1 gemm=1$' "$out/trace.log"
if grep '^unload ' "$out/trace.log" | grep -v 'gemm=0$' | grep -v 'config=1 gemm=1$' | grep -v 'config=3 gemm=50$'; then
    echo 'Unexpected provider lifecycle/call counts' >&2
    exit 1
fi
echo 'Fixture load/unload and no-probe checks passed'
if mojo build -I "$imports" tests/openblas/escape_library.mojo -o "$out/invalid-escape" > "$out/escape.log" 2>&1; then
    echo 'Library escape unexpectedly compiled' >&2
    exit 1
fi
grep -q "origin_of(library)" "$out/escape.log"
grep -q "origin_of(unrelated)" "$out/escape.log"
if mojo build -I "$imports" tests/openblas/move_library.mojo -o "$out/invalid-move" > "$out/move.log" 2>&1; then
    echo 'Use after owner move unexpectedly compiled' >&2
    exit 1
fi
grep -q "use of uninitialized value 'library'" "$out/move.log"
echo 'Borrowed-library compile-failure checks passed'
