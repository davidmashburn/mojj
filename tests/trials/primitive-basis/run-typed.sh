#!/bin/sh
# Run the typed adapters with separate Float64 multiplies and additions.
set -eu

for trial in packing join-select sampled-list interpolation spatial csr solve-two matmul-seeded clenshaw
do
    file="tests/trials/primitive-basis/$trial.mojo"
    printf '%s\n' "$file"
    mojo run --fp-mode contract=off -I src -I tests "$file"
done
