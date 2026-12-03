"""Check complete fixture coverage and report the direct reader's verdict."""
import csv
import json
import math
import sys
from pathlib import Path


def check(path):
    lengths = (0, 1, 2, 7, 8, 9, 15, 16, 17, 31, 32, 127, 128, 129, 255, 256, 257, 1024)
    expected = {(op, mean, n) for op in range(3) for mean in range(2) for n in lengths}
    cases = direct_bad = opaque_bad = 0
    domain_rows = 0
    with path.open() as stream:
        for row in csv.reader(stream):
            if row[0] == "domain":
                arg, result = map(int, row[1:])
                assert arg == 0xc000000000000000 and result & 0x7fffffffffffffff > 0x7ff0000000000000
                domain_rows += 1
            if row[0] != "summary":
                continue
            op, mean, n, count, finite, single, conflict, direct, opaque, direct_single, opaque_single, first, last = map(int, row[1:])
            expected.remove((op, mean, n))
            positions = len({p for p in (0, 1, 7, 8, n//2, n-2, n-1) if 0 <= p < n})
            assert count == 1 + 8*positions + 64*math.comb(positions, 2) + 8*(n > 0)
            assert finite + single + conflict == count
            assert all(0 <= v <= count for v in (finite, single, conflict, direct, opaque, first, last))
            assert 0 <= direct_single <= min(direct, single)
            assert 0 <= opaque_single <= min(opaque, single)
            cases += count
            direct_bad += direct
            opaque_bad += opaque
    assert not expected and domain_rows == 1 and cases == 107436
    return dict(cases=cases, direct_mismatches=direct_bad, opaque_mismatches=opaque_bad)


if __name__ == "__main__":
    print(json.dumps(check(Path(sys.argv[1])), indent=2))
