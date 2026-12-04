# Seeded watershed in Mojj words

Start with a few labeled pixels. Visit the lowest pixel waiting to be explored. Give its label to each unclaimed neighbor and add those neighbors to the queue. When two waiting pixels have the same height, visit the one that entered first.

That rule is enough to reproduce the label image for the two-dimensional, four-neighbor case tested here. We used unsigned 8-bit heights, nonnegative 64-bit integer markers, at least one seed, and Mahotas' default output without watershed lines. Height means the neighboring pixel's own value, even on a descent. For heights `1 0 0 1` and markers `7 0 0 3`, seed 7 claims the first zero. That zero gets visited before seed 3 and claims the next zero too. The final labels are `7 7 7 3`. [Mahotas 1.4.19 implementation](https://github.com/luispedro/mahotas/blob/v1.4.19/mahotas/_morph.cpp#L520-L636)

## Compile the footprint poem

In the [executable poem](../../../examples/algorithms/footprint-watershed.mojj), the footprint is a binary matrix. Moving a one changes where labels can spread. The CLI compiles the named choice, neighborhood, visit, and traversal rules to one Mojo flood. It reads the mask once, stores the active offsets in row-major order, and keeps one FIFO bucket per byte priority. Each reached pixel enters the queue once. For an image of N pixels, a mask of M cells with K active offsets, and R reached pixels, the work is O(N + M + R × K).

We tested a cross, a full 3×3 mask, a sparse 5×3 mask, and a directed mask on 270 images each. All 11,316 labels matched an independent stable heap flood. All 10,540 reachable labels also matched Mahotas 1.4.19. The other 776 pixels were unreachable under the directed mask. Mojj returns zero there. Mahotas leaves those cells unspecified, so the heap flood supplied their reference.

Median times per flood on one Apple M4, using the cross and five shuffled blocks per case:

| Image | Heights | Earlier worklist poem | Footprint poem | Handwritten bucket flood |
|---|---|---:|---:|---:|
| 8×8 | Varied | 1.85 ms | 7.8 µs | 2.8 µs |
| 8×8 | Plateau | 1.86 ms | 8.3 µs | 2.8 µs |
| 16×16 | Varied | 21.6 ms | 16.3 µs | 10.0 µs |
| 16×16 | Plateau | 20.5 ms | 14.5 µs | 9.3 µs |
| 32×32 | Varied | 319 ms | 45.7 µs | 37.5 µs |
| 32×32 | Plateau | 335 ms | 43.4 µs | 38.5 µs |

The earlier worklist checks the entire grid at every visit. The handwritten flood takes unboxed inputs and fixes the cross in code. The compiled poem includes noun binding, validation, and reading the footprint. These times exclude compiler and process startup. To repeat with the pinned reference environment described below, run `build/watershed/env/bin/python tests/perf/watershed/check_footprint.py --time`. It checks complete label images before collecting times and saves the raw CSV and JSON report in `build/watershed/`. [Measurement script](check_footprint.py)

## Write the visit as a worklist

In the [standalone worklist program](../../../examples/algorithms/worklist-watershed.mojj), `visit site from frontier by priorities` selects the next waiting pixel. The body computes which sites are one grid step away, filters out labeled sites, copies the parent label, and enqueues those it just claimed. Filtering sites in row-major order gives each batch its up, left, right, down order. An earlier visit on a plateau therefore keeps its claim. Changing `adjacent` changes connectivity in the program itself.

To let the flood cross diagonals, replace the definition of `adjacent` with `adjacent is (vertical less 2) and horizontal less 2`. This rule includes the current site, which `fresh` excludes because it already has a label. Changing this one line changed 95 of the 268 output images. Each version matched all 2,773 labels from Mahotas with the corresponding neighborhood. [Comparison script](check_worklist.py)

The scheduler only knows integer site IDs and byte priorities. The current body computes masks over the whole image at every visit. The timings below belong to the earlier implementations. [Run the worklist](../../../docs/CLI.md#visit-sites-in-priority-order)

## One Mojo traversal, three Mojj policies

A pixel flood needs two decisions each time it claims a neighbor. Where does the neighbor go in the queue? What label does it receive? The Mojj conjunction `flood` takes a verb for each decision. In `identity flood identity`, the first `identity` keeps the pixel's own height as its priority. The second passes the parent's label to the child. Mojo runs the queue and visits the four neighbors.

```mojj
watershed is identity flood identity
surface is 1 4 reshape 1 0 0 1
seeds is 1 4 reshape 7 0 0 3
labels is surface watershed seeds
labels
```

Run `pixi run mojj < examples/algorithms/watershed.mojj` at the repository root. It prints `shape [1, 4] [7, 7, 7, 3]`. Change just the definition to `watershed is (255 bind minus) flood identity` to visit high ground first. Seed 3 then claims the pixel to its left and the result is `7 7 3 3`. [Standalone example](../../../examples/algorithms/watershed.mojj)

| Result | Priority from the pixel’s height | Child label from its parent’s label |
|---|---|---|
| Watershed, low ground first | `identity` | `identity` |
| Watershed, high ground first | `255 bind minus` | `identity` |
| Distance from the nearest marker | `0 bind times` | `increment` |

Read the distance row aloud as “give every pixel equal priority and add one to its parent’s label.” Starting all markers at one makes each final label one plus the shortest four-neighbor distance. In the high-ground row, subtracting the height from 255 reverses which pixels leave the same queue first.

The original study called these compiled policy phrases from a Mojo traversal. All three policies matched their independent references on 268 images in that trial. On one random 128 × 128 image, the low-ground policy took 618 µs, against 445 µs for the earlier study compiler’s specialized Mojo loop (five-block medians on the same M4). This measures the complete traversal, including queue and label allocation. The timing does not isolate phrase evaluation. [Measurements](policy-m4.csv) · [Reference checks and timing harness](check.py)

## The original array sentences

Four sentences set up the pixel coordinates and the initial queue. Nine more express a complete visit. The last three find the unclaimed neighbors, give them the current label and append their positions in row-major order. On a flat region that order propagates into the tie breaker. [Initialization](initialize.mojj) · [One visit](step.mojj)

```mojj
fresh =: adjacent and labels equal 0
labels =: labels plus fresh times site gather labels
frontier =: frontier append fresh filter sites
```

All thirteen sentences use existing Mojj words. The one control operation supplied by Mojo is repeating the visit for the runtime pixel count. Every pixel in the rectangle is reachable, receives its label when first queued, and leaves the queue exactly once. Mojj's current `repeat` takes a literal count and passes one noun from visit to visit. This program carries both the labels and the queue. The worklist program above now expresses this traversal directly. [Host loop](phrase.mojo.in) · [Mojj repetition](../../../docs/SYNTAX.md)

## Where time goes

On an Apple M4 with Mojo 1.1.0, the word program and a handwritten Mojo binary heap each matched all 2,773 pixel labels from Mahotas 1.4.19 across 268 images. Cases include every ordered pair of seed positions on every binary 2×2 surface, thin rectangles, plateaus, and labels above the exact integer range of Float64.

| Image | Mojj words | Mojo heap | Mahotas |
|---|---:|---:|---:|
| 8 × 8 | 3.46 ms | 3.55 µs | 6.95 µs |
| 16 × 16 | 45.9 ms | 22.2 µs | 20.7 µs |
| 32 × 32 | 538 ms | 111 µs | 73.4 µs |

Each entry is the median time per image over five shuffled blocks on one fixed three-seed image per size. Both Mojo timers exclude process startup and input parsing. The phrase timer includes session setup and phrase evaluation. The Mahotas timer includes the Python API call. Each timed loop checks a rotating output pixel through an accumulated sum. These measurements cover one host and three small images. [Raw timings](timings-m4.csv) · [Harness](check.py) · [Heap implementation](trial.mojo)

For an image of N pixels, the word program calculates N distances and rebuilds a label mask on each of N visits. It also scans the frontier to select a minimum. The heap visits at most four neighbors per pixel, writes each new label once and maintains the frontier in O(N log N) total time. Fusing the mask arithmetic alone would still leave quadratic work.

## Earlier experiment with an eight-line traversal program

The second pass gives the author three operations the array version lacked: a stable priority queue, a loop over a pixel’s four neighbors, and an indexed label write. The author specifies when a pixel is claimed, which label it receives and what determines its priority. [Executable source](watershed.walk)

```text
for site in marked labels
    enqueue site by site gather surface
while queued
    site =: pop lowest
    for near in four neighbors of site
        if zero near gather labels
            store site gather labels at near
            enqueue near by near gather surface
```

The study’s small compiler translates each statement into Mojo before execution. The generated loop visits neighbors in up, left, right, down order. The queue uses one FIFO bucket per possible byte height and four 64-bit masks to locate the lowest occupied bucket. For this program each pixel enters the queue once, so the total work is linear in the pixel count. The earlier trial’s binary heap and this bucket queue were both hand-written in Mojo. The regular Mojj parser supports the original thirteen sentences. The traversal vocabulary currently lives in the study compiler. [Compiler](walk.py) · [Queue](../../../src/mojj/_byte_frontier.mojo) · [Queue tests](test_frontier.mojo)

The same compiler runs a second algorithm. Give all seeds label 1, change both enqueue priorities to zero, and store the successor of the parent label. FIFO order now visits pixels by distance from the nearest seed. The final label is one plus that Manhattan distance. Both word programs passed the 268-image corpus, watershed against Mahotas and distance against the minimum Manhattan distance calculated independently for every pixel. [Distance program](distance.walk) · [Reference checks](check.py)

| Image and surface | Traversal words | Handwritten heap | Mahotas |
|---|---:|---:|---:|
| 32 × 32, random | 34.5 µs | 77.5 µs | 48.1 µs |
| 64 × 64, random | 117 µs | 350 µs | 179 µs |
| 128 × 128, random | 489 µs | 2,041 µs | 1,083 µs |
| 128 × 128, flat | 442 µs | 906 µs | 428 µs |

On the 32 × 32 input, the original array sentences took 369 ms in this same run. On the 128 × 128 input, changing only the surface from random heights to a plateau largely erased the traversal program’s lead over Mahotas. These are five-block medians on one M4. Each implementation returned the complete reference label image before timing. Mojo times include allocating the queue and copying the seed labels, and Mahotas times include the Python call. The experiment measures byte heights and four-way connectivity. [Raw traversal timings](traversal-m4.csv)

## Reproduce

From the repository root, with Pixi and uv installed, run the following commands. Omit `--time` to run the label comparisons alone. The build script feeds each assignment through the existing Mojj session evaluator. The heap and both traversal programs share the same command-line and timing driver with the Mojj reference. Generated Mojo is available under `build/watershed/`.

```sh
uv venv --python 3.12 build/watershed/env
uv pip install --python build/watershed/env/bin/python mahotas==1.4.19 numpy==2.5.5
build/watershed/env/bin/python tests/perf/watershed/check_worklist.py
python3 tests/perf/watershed/build.py
pixi run --locked mojo run -I src tests/perf/watershed/test_frontier.mojo
build/watershed/env/bin/python tests/perf/watershed/check.py --time
```
