#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
case "$(uname -s)" in
    Darwin) lib="$work/libreaders.dylib" ;;
    *) lib="$work/libreaders.so" ;;
esac
mojo build -O3 -I src -I "${MOXI_SRC:-../moxi/src}" --emit shared-lib \
    experiments/arrow/readers.mojo -o "$lib"
"${CC:-cc}" -std=c11 -Wall -Wextra -Werror -O2 experiments/arrow/fixture.c \
    "$lib" -Wl,-rpath,"$work" -o "$work/arrow"
"$work/arrow"
if [ -n "${ARROW_PYTHON:-}" ]; then
    "$ARROW_PYTHON" -B experiments/arrow/pyarrow_trial.py "$lib"
    if [ "${ARROW_FILES:-0}" = 1 ]; then
        "$ARROW_PYTHON" -B experiments/arrow/column_trial.py "$lib" "$work"
        "$ARROW_PYTHON" -B experiments/arrow/file_trial.py "$lib" "$work"
    fi
elif [ "${ARROW_FILES:-0}" = 1 ]; then
    echo "Set ARROW_PYTHON to an interpreter with PyArrow and CFFI" >&2
    exit 2
fi
