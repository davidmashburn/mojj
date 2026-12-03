"""Parse native correctness stdout for build/check gates only (no hosted archive audit)."""
import collections
import csv
import hashlib
import math
from pathlib import Path

sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()
ns = [0, 1, 2, 7, 8, 9, 15, 16, 17, 31, 32, 127, 128, 129, 255, 256, 257, 1024]
xs = [0, 1, 2, 7, 8, 9, 16, 17, 127, 128, 129, 255, 256, 257, 511, 513, 1024, 2049]


def fixture_count(n):
    p = len({i for i in [0, 1, 7, 8, n // 2, n - 2, n - 1] if 0 <= i < n})
    return 1 + 8 * p + 64 * math.comb(p, 2) + (8 if n else 0)


def historical(path):
    rows = list(csv.reader(path.open()))
    summaries = [r for r in rows if r[0] == "summary"]
    expected = [(op, mean, n, fixture_count(n)) for n in ns for op in range(3) for mean in range(2)]
    observed = [tuple(map(int, r[1:5])) for r in summaries]
    assert observed == expected, (path, "fixture schedule")
    assert all(int(r[5]) + int(r[6]) + int(r[7]) == int(r[4]) for r in summaries)
    assert all(
        all(0 <= int(r[k]) <= int(r[4]) for k in range(5, 14))
        and int(r[10]) <= int(r[6])
        and int(r[11]) <= int(r[6])
        for r in summaries
    )
    payloads = {
        0x7FF0000000000001,
        0xFFF0000000000001,
        0x7FF8000000000001,
        0xFFF8000000000001,
        0x7FF0000007654321,
        0xFFF8000007654321,
        0x7FFFFFFFFFFFFFFF,
        0xFFFFFFFFFFFFFFFF,
    }
    printed = collections.Counter()
    for r in rows:
        if r[0] not in ("mismatch", "opaque_mismatch"):
            continue
        assert len(r) == 12
        op, mean, n, p, q, a, b, e, d, z, conflict = map(int, r[1:])
        assert (op, mean, n) in {(o, m, n) for n in ns for o in range(3) for m in range(2)}
        assert all(0 <= x < 1 << 64 for x in (a, b, e, d, z)) and conflict in (0, 1)
        assert e != (d if r[0] == "mismatch" else z)
        positions = list(dict.fromkeys(x for x in [0, 1, 7, 8, n // 2, n - 2, n - 1] if 0 <= x < n))
        if p == -2:
            assert n > 0 and q in range(8) and a == b == 0
        elif p == -1:
            assert q == -1 and a == b == 0
        elif q == -1:
            assert p in positions and a in payloads and b == 0
        else:
            assert (
                p in positions
                and q in positions
                and positions.index(p) < positions.index(q)
                and a in payloads
                and b in payloads
            )
        printed[r[0], op, mean, n] += 1
    for r in summaries:
        op, mean, n = map(int, r[1:4])
        assert printed["mismatch", op, mean, n] == min(int(r[8]), 4)
        assert printed["opaque_mismatch", op, mean, n] == min(int(r[9]), 2)
    return {
        "sha256": sha(path),
        "summary_rows": len(summaries),
        "cases": sum(int(r[4]) for r in summaries),
        "direct_bad": sum(int(r[8]) for r in summaries),
        "opaque_bad": sum(int(r[9]) for r in summaries),
        "homogeneous_direct_bad": sum(int(r[10]) for r in summaries),
    }


def matrix(path):
    rows = list(csv.reader(path.open()))
    summaries = [r for r in rows if r[0] == "summary"]
    expected = [(0, op, m, n, fixture_count(n)) for n in ns for op in range(3) for m in range(2)]
    expected += [(1, op, m, n, 20 + (800 if n > 1 else 0)) for n in xs for op in [4, 3, 0] for m in range(2)]
    assert [tuple(map(int, r[1:6])) for r in summaries] == expected, (path, "matrix schedule")
    assert not any(r[0] == "candidate_mismatch" for r in rows)
    assert all(0 <= int(r[6]) <= int(r[5]) and all(int(r[k]) == 0 for k in range(7, 11)) for r in summaries), (
        path,
        "candidate counters",
    )
    return {
        "sha256": sha(path),
        "summary_rows": len(summaries),
        "suites": {
            str(s): {
                "cases": sum(int(r[5]) for r in summaries if int(r[1]) == s),
                "direct_bad": sum(int(r[6]) for r in summaries if int(r[1]) == s),
                "candidate_bad": {
                    name: sum(int(r[k]) for r in summaries if int(r[1]) == s)
                    for k, name in enumerate(["A", "B", "C", "D"], 7)
                },
            }
            for s in range(2)
        },
    }


def shape(n):
    if n <= 128:
        return (1, 1)
    s = (n // 2) // 8 * 8
    a, b = shape(s), shape(n - s)
    return (a[0] + b[0], 1 + max(a[1], b[1]))


def counts(path):
    rows = [r for r in csv.reader(path.open()) if r[0] == "counts"]
    lengths = [0, 1, 7, 8, 9, 127, 128, 129, 257, 1024, 65536]
    keys = [(p, n, s) for n in lengths for s in range(6) for p in range(4)] + [(3, n, 5) for n in [8, 129, 257, 65536]]
    assert [tuple(map(int, r[1:4])) for r in rows] == keys
    for r in rows:
        p, n, s = map(int, r[1:4])
        v = list(map(int, r[4:16]))
        leaves, depth = shape(n)
        assert v[:3] == [n, n, 0], (path, r, "read/map/order")
        assert v[3:5] == [depth, leaves], (path, r, "tree shape")
        assert 0 <= v[5] <= leaves and 0 <= v[6] <= leaves - 1
        assert v[7:] == [2, 2, 2064, 2064, 0], (path, r, "aligned requested bytes")
        if p in [0, 2]:
            assert v[5] == 0
        if p in [0, 1]:
            assert v[6] == 0
        if p == 2:
            assert v[6] == leaves - 1
    return {
        "sha256": sha(path),
        "rows": len(rows),
        "max_n": max(int(r[2]) for r in rows),
        "max_depth": max(int(r[7]) for r in rows),
        "allocation_observations": sorted({tuple(map(int, r[11:16])) for r in rows}),
    }