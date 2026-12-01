# Preparing Mojj reductions from Python

Run `pixi run python tests/perf/python-phrases/run.py` from the checkout.
The harness compares two ways to prepare the same user-written phrase once and
call it on several vectors. The first builds and loads a shared library with
the phrase as an `Expr` specialization. The second loads one shared library,
parses the phrase at runtime with Mojj's parser, and evaluates a small set of
nodes using Mojj's existing verbs. The trial ABI accepts trusted buffers from
the driver. It is private to this experiment.

Both evaluate `sum divide tally` and `sum of square` on three inputs, including
an empty vector, and reject a malformed phrase. The runtime trial covers
composition, a fork with divide in the middle, plus insertion, tally and square.
Valid verbs outside that subset fail at execution. Runtime errors return a
status code. Compiled syntax errors include the parser diagnostic.

The driver prints one cold phrase-build/load or parse observation per phrase.
The reusable runtime library is already loaded for its parse observation.
Call measurements are the median of seven batches of 1,000 Python-to-native
calls on a 32-element Float64 vector. They include ctypes dispatch, copying
the input into Mojj, and writing the scalar result. The Python-side input
buffer already exists. These small samples guide the next API experiment.
