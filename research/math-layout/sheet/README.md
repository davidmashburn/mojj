# Antiderivatives in Moxi’s macOS renderer

![Six expressions at sizes 16, 32 and 48. Only the editor outlines missing limits. Both result families have stacked fractions and the second has subscripted constants.](sheet.png)

At 32 and 48 the exponents, fraction bars and numbered constants are easy
to distinguish in this capture. At 16 the second family fits in 120 units,
but its subscripts are small enough to warrant checking at actual display
scale. See the [measurements](../README.md) for natural widths.

The first two rows use the **same** `integral(x, ?, ?, x)`. The
[editor outlines the two slots, while read-only rendering emits just glyphs and rules](https://github.com/davidmashburn/moxi/blob/f8d02152c1ddbbdcd1db13a82557d3bc9e54b43f/src/moxi_math/view.mojo#L629-L669).
The read-only result looks unbounded but still reserves room for limits.
Empty strings produce visible squares even in read-only mode. The token row packs
`xdx` together and loses the large integral sign. In the structured integral
the last *x* is smaller than *d* because the
[variable gets script size along with the limits](https://github.com/davidmashburn/moxi/blob/f8d02152c1ddbbdcd1db13a82557d3bc9e54b43f/src/moxi_math/layout.mojo#L222-L242)
and [the differential uses the base size](https://github.com/davidmashburn/moxi/blob/f8d02152c1ddbbdcd1db13a82557d3bc9e54b43f/src/moxi_math/layout.mojo#L421-L428).

## Reproduce

Use the [parent probe’s macOS prerequisites](../README.md#reproduce).
From this worktree, regenerate `sheet.png` with

```sh
bash research/math-layout/sheet/run.sh /absolute/path/to/moxi
```

The script exports Moxi and its STIX Two Math font to a temporary directory.
[Mojo](sheet.mojo) checks notation round-trips, diagnostics, glyph IDs, fit
and draw command counts for all 18 cells. The [bitmap adapter](sheet.m)
calls Moxi’s own [AppKit drawRect:](https://github.com/davidmashburn/moxi/blob/f8d02152c1ddbbdcd1db13a82557d3bc9e54b43f/native/math/font.m#L250-L301)
offscreen. It adds the labels and separators. Each cell is centered at
unit zoom with one pixel per point. The editor is unfocused. A live view
can have a different backing scale, viewport, scroll position, caret or
selection. This capture does not test interaction, accessibility or algebra.
