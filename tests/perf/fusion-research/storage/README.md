# Storage for a nested rank-one difference

The tested public expression takes two forward differences after adding 0.125 to each Float64 input. Its existing recursive element loop beat both explicit storage schedules at every tested length. Substituting a sine producer reversed the result. The sine experiment uses a handwritten producer because the native vector-region collector currently accepts only scalar additions and differences.

Median microseconds per owned result, nine rotating blocks per size on Apple M4. Mode numbers identify the rows in [samples.csv](samples.csv).

| Producer | Length | Public Expr (0) | Eager native words (1) | Pull (2) | Rolling (3) | Materialize producer (4) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Add | 32 | 0.086 | 0.466 | 0.088 | 0.113 | 0.177 |
| Add | 1,024 | 1.082 | 4.155 | 1.052 | 1.835 | 2.526 |
| Add | 8,192 | 8.750 | 32.500 | 8.750 | 15.000 | 17.500 |
| Sine | 32 | | | 0.275 | 0.153 | 0.242 |
| Sine | 1,024 | | | 8.351 | 3.536 | 4.299 |
| Sine | 8,192 | | | 69.917 | 23.417 | 35.750 |

Pull evaluates each output as two differences of two producer calls. Rolling keeps the preceding transformed value and first difference across iterations. Full storage writes every transformed input to a Float64 list before forming the two differences. All preserve the order of subtraction. For n >= 3, instrumented source-level producer calls were 4(n-2), n, and n respectively. Each made zero calls at shorter lengths. At length 8,192 this gives 32,760 versus 8,192, with two carried scalars for rolling or 65,536 bytes of producer payload for full storage. Actual instructions, allocator overhead and compiler common-subexpression elimination were unmeasured. The timed variants compile without instrumentation.

Both outputs of length zero and nonempty outputs were checked against two native numpy_diff calls after independently creating the transformed input. Checks cover lengths 0, 1, 2, 3, 4, 7, 17, 32, 1,024, 8,192, signed zeros, cancellation, infinity, and distinct adjacent NaN payloads. Dtype, dimensions and every output bit must agree. Each timed block varied the first input, retained the result pointer, and accumulated the first output. All schedules agreed on the sink for each producer, size and block. Only rank-one Float64 inputs were tested. The timings used the initial dirty vector-region implementation over b4eac7b, with floating-point contraction disabled. The adjacent-NaN check was added and run separately after timing.

Keep the existing scheduling choice for add followed by two differences. If a costly pure producer becomes publicly expressible, compare these same three schedules through that public entry point on its actual expression. A proposed gate for selecting rolling is bit-exact agreement, one producer call per needed source value and at least 10% lower paired median time than both pull and full storage at two held-out lengths. Independently check that existing add paths stay within 5% of their baseline. This run cannot establish a schedule for deeper differences, other architectures or producers with observable errors.

From the repository root, build and run [trial.mojo](trial.mojo) with the implementation under test:

```sh
mkdir -p build/burninate/storage
pixi run mojo build --fp-mode contract=off -I src tests/perf/fusion-research/storage/trial.mojo -o build/burninate/storage/trial
build/burninate/storage/trial
build/burninate/storage/trial time > build/burninate/storage/samples-no-header.csv
```
