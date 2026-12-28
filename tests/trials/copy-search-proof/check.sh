#!/bin/sh
# Build the two standalone models locally, then check their correspondence.
set -eu
cd "$(dirname "$0")"
lean=${LEAN:-"$HOME/.elan/toolchains/leanprover--lean4---v4.36.0/bin/lean"}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export LEAN_PATH="$work"
"$lean" --version
(cd ../copy-interval-proof && "$lean" -DwarningAsError=true -o "$work/CopyInterval.olean" CopyInterval.lean)
"$lean" -DwarningAsError=true -o "$work/CopySearch.olean" CopySearch.lean
"$lean" -DwarningAsError=true -o "$work/CopyLookup.olean" CopyLookup.lean
"$lean" -DwarningAsError=true CopyInt64.lean
"$lean" -DwarningAsError=true Insertion.lean
