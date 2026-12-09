# Arbitrary axis permutation by row-major gather

Let `S` be the source shape of rank `r`. Use the `numpy_transpose(source, axes)`
convention: `p[j]` is the **source** axis occupying output position `j`. Here
`p` is a validated permutation of `0 … r-1` (normalize signed axes before
applying the algorithm). The output shape is `D[j] = S[p[j]]`, or `p gather S`.

## Peel the output index, then apply source strides

For a nonempty output, list the flat sites with `iota times insert D`. For a
site `t`, begin with `q = t` and peel coordinates from last axis to first:

```text
for j = r-1 down to 0:
    c[j] = D[j] residue q
    q    = floor(q / D[j])
```

In Mojj terms, take the next extent with `tail` of the remaining shape
prefix, then remove that axis with `curtail`. Apply `d residue q` and
`floor q divide d` to the whole site vector at each step. The equation
`q_before = q_after * d + c[j]` with `0 <= c[j] < d` supplies exactly one
mixed-radix digit. After the split, `q_after` is the row-major flat index in
the remaining prefix; after all axes it is zero.

The source stride `s[i]` is the product of extents strictly after axis `i`.
Drop the leading extent with `behead` and reduce the suffix with
`times insert`; repeat `behead` for each successive stride. The last stride
is the empty product, `1`. A coordinate `c[j]` belongs to source axis `p[j]`,
so its contribution is `c[j] * s[p[j]]`. Sum the contributions (`plus insert`
over the axis terms) to get the flat source index:

```text
F(t) = sum over j of c[j] * s[p[j]]
```

Using `s[p[j]]` directly avoids constructing the inverse permutation.
Reshape the index vector to `D`, then gather from `ravel source`. The shaped
control gives the result its output dimensions and the gather keeps the
source dtype.

If any extent is zero, use a shaped, empty integer control and skip the
products and splits. For rank zero the empty permutation leaves
one site, `0`; the empty sum is `0`, so gather that atom with a scalar
control. The quotient in the algorithm is exact integer floor division.
The phrase spelling `floor q divide d` uses Float64 division and tolerant
floor in Mojj, so it is not an exact substitute at arbitrary magnitudes.
The native witness uses integer `//` and `%`. The loop is an algorithm
schema, not a claim that the current phrase surface implements a
rank-generic transpose definition.

## Worked rank-4 example

Use `S = (2, 3, 4, 5)` and `p = (2, 0, 3, 1)`. Then `D = (4, 2, 5, 3)`
and the source strides are `(60, 20, 5, 1)`. Peel output site `88`:

| Output axis `j` | Extent `D[j]` | Incoming `q` | Coordinate `c[j]` | Next `q` |
| ---: | ---: | ---: | ---: | ---: |
| 3 | 3 | 88 | 1 | 29 |
| 2 | 5 | 29 | 4 | 5 |
| 1 | 2 | 5 | 1 | 2 |
| 0 | 4 | 2 | 2 | 0 |

The output coordinate `(2, 1, 4, 1)` maps to source coordinate
`(1, 1, 2, 4)`. In output-axis order the contributions are
`2*5 + 1*60 + 4*1 + 1*20 = 94`. Output atom `88` therefore comes from
source atom `94`.

## Native witness

[transpose-rank4.mojo](transpose-rank4.mojo) compares shape, dtype and
values with `numpy_transpose` on Int64 inputs for all 24 permutations of
each of the 16 shapes with extents in `{0, 1}`. Only the all-ones shape
contains an atom, so the trial also checks all permutations of
`(2, 3, 4, 5)` with distinct atoms and pins the worked example. Run it
from the repository root:

```sh
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/transpose-rank4.mojo
```
