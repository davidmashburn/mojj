# XOR with reusable layers

Run `pixi run mojj run examples/algorithms/xor/xor.mojj` from the repository root.
The runner imports [`layers.mojj`](layers.mojj) beside it and calls its named
`dense` verb as `inputs layers.dense weights`.

Each layer appends a homogeneous coordinate of one to each input row, multiplies
by the weights, and applies `tanh`. The last weight row supplies the biases.
`rank 1 2` shares the weight matrix across the input rows; a weight vector gives
one output per row. A decimal literal makes each weight noun Float64 for `tanh`.

The explicit weights implement XOR: the hidden units test whether the input sum
is above one half and one and a half, then the output responds to their
difference. For input rows `0 0`, `0 1`, `1 0`, and `1 1`, the scores are
approximately `[-0.999909, 0.999909, 0.999909, -0.999909]`. Thresholding at zero
prints `[False, True, True, False]`, or XOR bits `0 1 1 0`. These weights are hand
chosen; the example does not train.

The final scalar check differentiates the imported activation at zero and prints
`1.0`, the derivative of `tanh` there.
