# Can Moxi typeset the antiderivative family?

**Yes. Show the resulting family directly.** The native engine laid out
$x^2/2+C$ and $x^3/6+C_1x+C_2$ using fractions, scripts and rows. Keep an
indefinite integral as a separate semantic request in Poem. The pinned
Moxi model has no integral constructor that omits the limits.

The [working bridge](bridge/README.md) starts with a Poem phrase. It builds
Moxi documents from the exact coefficients and free terms, then draws both
the family and a member selected by initial conditions.

## What the limit slots cost

The engine rejects `integral(x, x)`. The four-child
`integral(x, ?, ?, x)` produces two empty regions with six caret stops.
The [editor](https://github.com/davidmashburn/moxi/blob/f8d02152c1ddbbdcd1db13a82557d3bc9e54b43f/src/moxi_math/view.mojo#L666-L669)
draws empty slots. The [offscreen comparison](sheet/README.md)
shows that a read-only view hides the outlines while retaining the space.
With `integral(x, "", "", x)`, the snapshot instead
contains two □ glyphs. Both variants took exactly the width, height and
baseline of `integral(x, 0, 1, x)` at all three sizes. The
[model](https://github.com/davidmashburn/moxi/blob/f8d02152c1ddbbdcd1db13a82557d3bc9e54b43f/src/moxi_math/model.mojo#L114-L127)
treats only selected root and script slots as optional.

A display-only candidate, `row(∫, x, d, x)`, has no limits or placeholders.
It gives a row with four ordinary tokens. It loses the integral's variable
and body roles along with the enlarged operator. A structured limit-free
integral would need a model and layout decision before it could round-trip
as such.

## Measured size

These are native snapshot dimensions in layout units at font size 32.
The last column compares natural width with a 120-unit content area at
unit zoom. The [layout API](https://github.com/davidmashburn/moxi/blob/f8d02152c1ddbbdcd1db13a82557d3bc9e54b43f/src/moxi_math/layout.mojo#L553-L578)
takes a font size and has no width parameter. This tests a fit threshold,
without simulating scrolling, clipping or line breaking.

| Formula | Width | Height | Fits 120 |
| --- | ---: | ---: | --- |
| $x^2/2$ | 50.3 | 86.0 | Yes |
| $x^2/2+C$ | 111.4 | 86.0 | Yes |
| $x^3/6+C_1x+C_2$ | 219.1 | 86.0 | No |
| $(x+1)^2$ | 131.6 | 54.0 | No |
| Bounded, holes or empty-string limits | 95.9 | 105.6 | Yes |
| Limit-free token row | 75.2 | 32.8 | Yes |

At size 16 all eight fixtures fit, with the longer family at 116.8.
At size 48 only the fraction and the token row fit. These measurements
say nothing about comfortable reading size. A narrow display needs a
choice about scrolling, scaling or alternative notation.

## Reproduce

On macOS, use a local Moxi clone containing
`f8d02152c1ddbbdcd1db13a82557d3bc9e54b43f`, an existing default Pixi
environment, Clang and HarfBuzz. Set `MOXI_HARFBUZZ_PREFIX` for a prefix
other than `/opt/homebrew/opt/harfbuzz`. From this planning worktree run

```sh
bash research/math-layout/run.sh /absolute/path/to/moxi
```

[The script](run.sh) exports the pinned sources and STIX Two Math font
to a temporary directory, builds the native adapters and deletes the
directory on exit. [The probe](measure.mojo) checks 24 snapshots for
notation round-trip, diagnostics, glyph ink and region bounds, fraction
rules and visible holes. It also checks the rejected short constructor,
square glyphs and equal integral dimensions. Each run prints the raw
measurements. Verified with Mojo 1.1.0 (8189361e) and HarfBuzz 15.2.0.
No window, pixel comparison, interaction, accessibility or backend
evaluation was exercised.
