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

From the repository root, run:

```sh
pixi run mojo run -I src tests/trials/exact-sales/check.mojo
```
