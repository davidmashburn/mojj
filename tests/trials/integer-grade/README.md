# Stable grade for integer vectors

A grade returns the positions that would put keys in order. Import
[grade.mojj](grade.mojj) and use the same positions to gather any aligned
column. For example, [aligned.mojj](aligned.mojj) orders row labels by a
separate integer key. Rows with equal keys retain their input order.

```mojj
import grade

keys is 2 _1 2 3 _1
rows is 10 20 30 40 50
(grade.down keys) gather rows
```

The result is `[40, 10, 30, 20, 50]`. For descending order, the phrase maps
each integer key `k` to `-1 - k`, then applies the existing stable ascending
grade. This reverses the integer ordering, preserves equality and maps each
Int64 endpoint exactly to the other.

Run `pixi run python tests/trials/integer-grade/check.py` with the
[pinned J runtime](../../reference/README.md) installed. The trial compares
both permutations with J's `/:` and `\:` on empty, singleton, tied and
boundary inputs, and checks a gather of the aligned row labels. Its contract
covers integer vectors.
