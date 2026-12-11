"""Expected compile failure: the supplied rule is not registered in ArrayGrad."""

import mojj as jj


def main() raises:
    var env = jj.Bindings()
    env.assign("logits", jj.Expr["2 3 reshape 0.25 _0.5 0.75 _0.375 0.625 0.125"].value())
    var seed = jj.Expr["1.25 _0.75"].value()
    _ = jj.ArrayGrad["scipy.special.logsumexp axis 1 logits"].pullback(env, seed)
