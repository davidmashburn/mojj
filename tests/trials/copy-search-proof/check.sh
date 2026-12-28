#!/bin/sh
# Check copy, left insertion, stable sorting, first extrema and finite remainders.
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
"$lean" -DwarningAsError=true Segments.lean
"$lean" -DwarningAsError=true -o "$work/Fmod.olean" Fmod.lean
"$lean" -DwarningAsError=true -o "$work/FmodPack.olean" FmodPack.lean
"$lean" -DwarningAsError=true -o "$work/Insertion.olean" Insertion.lean
"$lean" -DwarningAsError=true InsertionTable.lean
"$lean" -DwarningAsError=true -o "$work/StableSort.olean" StableSort.lean
"$lean" -DwarningAsError=true -o "$work/FirstExtremum.olean" FirstExtremum.lean
cd ../lean-rewrite-checks
for proof in CheckedAddition FloatPredicates Extrema FloatOrder FloatStep; do
    "$lean" -DwarningAsError=true -o "$work/$proof.olean" "$proof.lean"
done
"$lean" -DwarningAsError=true -o "$work/FloatInsertion.olean" FloatInsertion.lean
cd ../copy-search-proof
"$lean" -DwarningAsError=true ExtremumBits.lean
"$lean" -DwarningAsError=true -o "$work/FmodBits.olean" FmodBits.lean
"$lean" -DwarningAsError=true FmodFields.lean
