#!/bin/sh
# Compile independent groups to keep peak memory down in both FP modes.
set -eu
for group in arrays lookup numeric reductions; do
    echo "Testing $group recipes"
    mojo run -D MOJJ_RECIPE_GROUP="$group" -I src tests/test_recipes.mojo
    mojo run --fp-mode contract=off -D MOJJ_RECIPE_GROUP="$group" -I src tests/test_recipes.mojo
done
