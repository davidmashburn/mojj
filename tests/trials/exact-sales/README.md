# Exact sales totals in integer cents

The CSV fixture in [check.mojo](check.mojo) contains a ten-cent sale, a
29-cent sale and a three-cent credit. Mojj reads prices as text. The trial
converts the three prices to integer cents, multiplies by units and sums
the resulting 30, 58 and −3 cents. It writes the total as `0.85` and reads
it back through Mojj's CSV parser.

This column has one currency and a fixed scale of two. An optional ASCII
sign precedes one or more ASCII digits, a period and exactly two digits.
An empty field, extra precision or a value outside signed Int64 raises an
error with the price column and logical record number. The input remains
available after failure. The line amount and total also use checked Int64
arithmetic. There is no rounding step.

The round trip preserves the amount. Output uses two decimal places and a
minus sign only for negative amounts, so `+001.20` prints as `1.20` and
`-0.00` as `0.00`. The trial includes the smallest and largest signed cent
amounts. Its conversion calls the table reader's checked integer parser.
The schema adapter lives entirely in the trial.

A second fixture masks exact sales and credit amounts `[30, 58, -3, -11]`
with the table's Boolean billable column `[true, false, true, false]`.
`numpy.multiply` accepts these Bool/Int64 nouns in either order and returns
Int64 `[30, 0, -3, 0]`. Both a nonbillable sale and a nonbillable credit become
zero. The checked sum is 27 cents, saved as `0.27` and read back exactly.
Mask multiplication cannot overflow: each integer is multiplied by zero or
one. The trial retains checked arithmetic for units and totals.

From the repository root, run:

```sh
pixi run mojo run -I src tests/trials/exact-sales/check.mojo
```
