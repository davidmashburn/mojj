# From a Poem phrase to native math

The [earlier sheet](../sheet/) starts with hand-entered Moxi notation.
This [image](example.png) starts with `3 plus square`. Three integrations
leave three free constants. Setting the value and first two derivatives at
−1 to 209/60, −41/12 and −1/3 selects the second row.

![Family and selected member drawn by Moxi](example.png)

The [scratch patch](terms.patch) exposes the [family demo](../../family-demo/demo.mojo)'s
exact coefficients before its ASCII formatting loop. Each power below the
integration depth corresponds to a slot. For example, an open quadratic
slot after three integrations contributes a factor of 1/2 and the label
C₁. The [bridge](bridge.mojo) builds Moxi tokens, scripts, rows and fractions
from those coefficients and slot positions. It sends the resulting
`MathDocument` directly to native layout. ASCII is a parallel output.
Reparsing Moxi's own canonical text is a separate validation step.

## Reproduce

On macOS use Python 3.11+, Git, Clang, HarfBuzz and Moxi's existing
default Pixi environment. The runner archives Mojj `a65aa6b5` and Moxi
`f8d02152` in scratch, reuses the [offscreen adapter](../sheet/sheet.m)
and writes only the requested PNG, replacing it if present. Set `MOXI_HARFBUZZ_PREFIX` if HarfBuzz
is outside `/opt/homebrew/opt/harfbuzz`. From the planning worktree run

```sh
python3 -B research/math-layout/bridge/run.py ../mojj ../moxi family.png
python3 -B research/math-layout/bridge/run.py ../mojj ../moxi curve.png \
  'identity' --through '6 42 19'
```

The bridge passes its phrase straight to `CheckedPolynomial` and labels
the independent variable x. This also accepts the constant noun `0`.
The [ASCII inspector](../../try-math/README.md) checks for a verb first.

After the point, give the value, optionally the first derivative, then
optionally the second. The count determines the integration depth.
Each run checks five pairs against expected canonical notation, including
the earlier sheet's first two families, zero, a leading negative fraction
and the example above. The probe also checks round-trips, diagnostic and
hole regions, glyph IDs, fraction rules and native drawing command counts.

This is read-only display at 32 pt. A row preserves visual adjacency,
without encoding multiplication semantics or shared slot identity.
Editing, accessibility, partial binding, narrow layouts and inferring
a polynomial back from notation remain untested.
