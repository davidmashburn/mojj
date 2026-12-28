# Take atoms by their flat positions

```mojj
flatTake is right gather (ravel of left)
```

Read the right argument as positions in the flattened left argument.
For the table `2 3 reshape 10 11 12 20 21 22`, the indices `1 0 1`
usually gather three rows. Raveling first makes an item a single
atom, so the same indices return `11 10 11`. The output keeps the
shape of the indices and the dtype of the table.

This defines the two-argument `numpy.take` for Int64 indices on dense
nouns. A negative index counts from the end. For six atoms, both `_6`
and `0` name the first. An empty index array works even on empty data.
Either out-of-bounds direction rejects the whole selection. Gather
also interprets Boolean and some Float64 indices. The optimizer leaves
those to the written phrase and preserves gather’s diagnostics when a
native call fails. Axis selection, clipping and wrapping are separate
operations.

[Runnable examples](flat-take.mojj) · [Block and position proofs](../lean-rewrite-checks/Gather.lean) · [Construction from S and K](constructive/README.md#selecting-whole-items)
