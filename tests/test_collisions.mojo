"""Analytic fixtures for oriented 2D contact geometry."""

from std.math import cos, sin, sqrt, inf, nan
from std.testing import assert_equal, assert_raises, assert_true
from mojj.physics import Body2D, Vec2
from mojj.collisions import (
    Shape2D, Contact2D, contacts, may_overlap, disk_toi, _disk_travel, _covered_face,
)


def body(x: Float64, y: Float64) -> Body2D:
    return Body2D(Vec2(x, y), Vec2(0, 0), 1, 1, 0)


def close(actual: Float64, expected: Float64) raises:
    assert_true(abs(actual - expected) < 1e-11)


def same(a: Vec2, b: Vec2) raises:
    close(a.x, b.x)
    close(a.y, b.y)


def rotate(v: Vec2, angle: Float64) -> Vec2:
    return Vec2(
        cos(angle) * v.x - sin(angle) * v.y,
        sin(angle) * v.x + cos(angle) * v.y,
    )


def check_swap(a: List[Contact2D], b: List[Contact2D]) raises:
    assert_equal(len(a), len(b))
    for hit in a:
        var found = False
        for other in b:
            var d = hit.point - other.point
            if d.dot(d) < 1e-20:
                same(hit.normal, other.normal * -1)
                close(hit.depth, other.depth)
                found = True
        assert_true(found)


def test_disks() raises:
    var a = body(1, 2)
    var b = body(4, 6)
    var small = Shape2D.disk(2)
    var big = Shape2D.disk(3)
    var hits = contacts(a, small, 0, b, big, 0)
    assert_equal(len(hits), 1)
    same(hits[0].normal, Vec2(0.6, 0.8))
    same(hits[0].point, Vec2(2.2, 3.6))
    close(hits[0].depth, 0)
    check_swap(hits, contacts(b, big, 1, a, small, 2))
    assert_equal(len(contacts(a, small, 0, b, small, 0)), 0)
    var center = contacts(a, small, 0, a, big, 0)
    same(center[0].normal, Vec2(1, 0))
    close(center[0].depth, 5)


def test_plane() raises:
    var plane = Shape2D.plane(Vec2(0, 3))
    var box = Shape2D.box(2, 1)
    var a = body(0, 1)
    var b = body(1, 1.75)
    var hits = contacts(a, plane, 0, b, box, 0)
    assert_equal(len(hits), 2)
    assert_true(hits[0].feature != hits[1].feature)
    same(hits[0].point, Vec2(-1, 0.875))
    same(hits[1].point, Vec2(3, 0.875))
    close(hits[1].depth, 0.25)
    check_swap(hits, contacts(b, box, 0, a, plane, 0))
    assert_equal(len(contacts(a, plane, 0, b, box, 0.4)), 1)
    assert_equal(len(contacts(a, plane, 0, b, plane, 0)), 0)

    var disk = Shape2D.disk(1)
    var edge = contacts(a, plane, 1.5707963267948966, body(-1, 2), disk, 0)
    assert_equal(len(edge), 1)
    same(edge[0].normal, Vec2(-1, 0))
    same(edge[0].point, Vec2(0, 2))
    close(edge[0].depth, 0)
    assert_equal(len(contacts(a, plane, 0, body(0, 2.1), disk, 0)), 0)


def test_box_disk() raises:
    var box = Shape2D.box(2, 1)
    var disk = Shape2D.disk(0.5)
    var a = body(0, 0)
    var inside = contacts(a, box, 0, body(0, -0.25), disk, 0)
    same(inside[0].normal, Vec2(0, -1))
    close(inside[0].depth, 1.25)
    same(inside[0].point, Vec2(0, -0.375))
    var corner = contacts(a, box, 0, body(2.3, 1.4), disk, 0)
    same(corner[0].normal, Vec2(0.6, 0.8))
    same(corner[0].point, Vec2(2, 1))
    close(corner[0].depth, 0)
    assert_equal(len(contacts(a, box, 0, body(2.4, 1.4), disk, 0)), 0)
    var angle: Float64 = 0.63
    var b = body(0, 0)
    b.position = rotate(Vec2(2.3, 1.4), angle)
    var rotated = contacts(a, box, angle, b, disk, 0)
    same(rotated[0].normal, rotate(corner[0].normal, angle))
    same(rotated[0].point, rotate(corner[0].point, angle))
    assert_equal(rotated[0].feature, corner[0].feature)
    check_swap(rotated, contacts(b, disk, 0, a, box, angle))


def test_boxes() raises:
    var box = Shape2D.box(1, 1)
    var a = body(0, 0)
    var b = body(2, 0.3)
    var hits = contacts(a, box, 0, b, box, 0)
    assert_equal(len(hits), 2)
    same(hits[0].point, Vec2(1, -0.7))
    same(hits[1].point, Vec2(1, 1))
    same(hits[0].normal, Vec2(1, 0))
    assert_true(hits[0].feature != hits[1].feature)
    check_swap(hits, contacts(b, box, 0, a, box, 0))
    var moved = contacts(a, box, 0, body(1.99, 0.32), box, 0)
    for i in range(2):
        assert_equal(hits[i].feature, moved[i].feature)
        close(moved[i].depth, 0.01)
    var angle: Float64 = 0.73
    b.position = rotate(b.position, angle)
    var rotated = contacts(a, box, angle, b, box, angle)
    assert_equal(len(rotated), 2)
    for i in range(2):
        same(rotated[i].point, rotate(hits[i].point, angle))
        same(rotated[i].normal, rotate(hits[i].normal, angle))
        assert_equal(rotated[i].feature, hits[i].feature)
    var tip = contacts(a, box, 0, body(2, 2), box, 0)
    assert_equal(len(tip), 1)
    same(tip[0].point, Vec2(1, 1))
    var diamond = body(1 + sqrt(Float64(2)), 0)
    var tilted = contacts(a, box, 0, diamond, box, 0.7853981633974483)
    assert_equal(len(tilted), 1)
    same(tilted[0].point, Vec2(1, 0))
    close(tilted[0].depth, 0)
    check_swap(tilted, contacts(diamond, box, 0.7853981633974483, a, box, 0))
    var thin = Shape2D.box(3, 0.05)
    var offset = body(-0.1, 0.1)
    assert_true(may_overlap(a, thin, 0.78, offset, thin, 0.78))
    assert_equal(len(contacts(a, thin, 0.78, offset, thin, 0.78)), 0)


def corners(p: Vec2, half: Vec2, angle: Float64) -> List[Vec2]:
    var points = List[Vec2]()
    for i in range(4):
        var x = half.x if i == 0 or i == 3 else -half.x
        var y = half.y if i < 2 else -half.y
        points.append(p + rotate(Vec2(x, y), angle))
    return points^


def intersects(a: List[Vec2], b: List[Vec2]) -> Bool:
    # Independent oracle: segment intersections or full containment.
    var inside_a = True
    var inside_b = True
    for i in range(4):
        var u = a[(i + 1) % 4] - a[i]
        var w = b[(i + 1) % 4] - b[i]
        inside_a = inside_a and u.cross(b[0] - a[i]) >= -1e-12
        inside_b = inside_b and w.cross(a[0] - b[i]) >= -1e-12
        for j in range(4):
            var v = b[(j + 1) % 4] - b[j]
            var det = u.cross(v)
            if abs(det) > 1e-12:
                var d = b[j] - a[i]
                var s = d.cross(v) / det
                var t = d.cross(u) / det
                if -1e-12 <= s <= 1 + 1e-12 and -1e-12 <= t <= 1 + 1e-12:
                    return True
    return inside_a or inside_b


def test_grid() raises:
    var shapes: List[Shape2D] = [
        Shape2D.disk(0.6), Shape2D.box(1, 0.2), Shape2D.box(0.45, 0.8),
        Shape2D.plane(Vec2(1, -1)),
    ]
    var a = body(0, 0)
    var rejected = 0
    for sa in shapes:
        for sb in shapes:
            for i in range(-9, 10):
                for j in range(-9, 10):
                    var b = body(Float64(i) / 4, Float64(j) / 4)
                    var aa = Float64(j) * 0.17
                    var ab = Float64(i) * 0.27 + 0.42
                    var hits = contacts(a, sa, aa, b, sb, ab)
                    if not may_overlap(a, sa, aa, b, sb, ab):
                        rejected += 1
                        assert_equal(len(hits), 0)
                    if sa.kind == Shape2D.BOX and sb.kind == Shape2D.BOX:
                        var oracle = intersects(
                            corners(a.position, sa.half, aa),
                            corners(b.position, sb.half, ab),
                        )
                        assert_equal(len(hits) > 0, oracle)
                        if i != 0 or j != 0:
                            check_swap(hits, contacts(b, sb, ab, a, sa, aa))
                    assert_true(len(hits) <= 2)
                    if len(hits) == 2:
                        assert_true(hits[0].feature != hits[1].feature)
                    for hit in hits:
                        close(hit.normal.dot(hit.normal), 1)
                        assert_true(hit.depth >= 0)
    assert_true(rejected > 0)


def test_sweep() raises:
    var disk = Shape2D.disk(0.5)
    var wall = body(0, 0)
    var box = Shape2D.box(0.01, 1)
    var plane = Shape2D.plane(Vec2(-1, 0))
    var a = body(-10, 0)
    var miss = inf[DType.float64]()
    assert_equal(disk_toi(a, disk, wall, box, 0, 1), miss)
    a.velocity = Vec2(2000, 0)
    close(disk_toi(a, disk, wall, box, 0, 0.01), 9.49 / 2000)
    close(disk_toi(a, disk, wall, plane, 0, 0.01), 9.5 / 2000)
    assert_equal(disk_toi(a, disk, wall, box, 0, 0.004), miss)
    close(disk_toi(a, disk, wall, plane, 0, 9.5 / 2000), 9.5 / 2000)
    # At each starting phase, the disk crosses the wall within a single
    # tick. Neither endpoint intersects, but advancing to TOI must touch.
    for phase in range(32):
        a.position.x = -1.0 - Float64(phase) * 0.5
        var time = disk_toi(a, disk, wall, box, 0, 0.01)
        close(time, (-0.51 - a.position.x) / 2000)
        var hit = body(a.position.x + time * 2000, 0)
        assert_equal(len(contacts(hit, disk, 0, wall, box, 0)), 1)
    a.position.x = -10
    a.position.y = 1.4
    close(disk_toi(a, disk, wall, box, 0, 0.01), 9.69 / 2000)
    # The ray enters the expanded AABB but stops short of the rounded corner.
    assert_equal(disk_toi(a, disk, wall, box, 0, 9.6 / 2000), miss)
    a.position.y = 1.5
    close(disk_toi(a, disk, wall, box, 0, 0.01), 9.99 / 2000)
    a.position.y = 1.51
    assert_equal(disk_toi(a, disk, wall, box, 0, 0.01), miss)
    a.position = rotate(Vec2(-10, 0), 0.345)
    a.velocity = rotate(a.velocity, 0.345)
    close(disk_toi(a, disk, wall, box, 0.345, 0.01), 9.49 / 2000)
    for i in range(20):
        var angle = Float64(i) * 0.1
        a.position = rotate(Vec2(-10, 1.5), angle)
        a.velocity = rotate(Vec2(2000, 0), angle)
        close(disk_toi(a, disk, wall, box, angle, 0.01), 9.99 / 2000)
    a.position = Vec2(-10, 1.5)
    a.velocity = Vec2(-1, 0)
    assert_equal(disk_toi(a, disk, wall, plane, 0, 1), miss)
    a.position = Vec2(-0.5, 0)
    close(disk_toi(a, disk, wall, plane, 0, 0), 0)


def test_rounded_landing() raises:
    var disk = Shape2D.disk(0.1)
    var wall = body(1000, 1000)
    var box = Shape2D.box(0.01, 2)
    var plane = Shape2D.plane(Vec2(-1, 0))
    for shape in [box, plane]:
        var radius: Float64 = 0.11 if shape.kind == Shape2D.BOX else 0.1
        for i in range(64):
            var distance = (Float64(i) + 0.5) / 64 * 10
            var a = body(0, 0)
            a.position = wall.position + rotate(Vec2(-radius - distance, 0), 0.37)
            a.velocity = rotate(Vec2(600, 12), 0.37)
            var time = disk_toi(a, disk, wall, shape, 0.37, 1.0 / 60)
            var stop = _disk_travel(a, disk, wall, shape, 0.37, 1.0 / 60)
            close(time, distance / 600)
            assert_true(stop >= time and stop - time < 1e-14)
            a.position = a.position + a.velocity * stop
            var hits = contacts(a, disk, 0, wall, shape, 0.37)
            assert_equal(len(hits), 1)
            assert_true(hits[0].depth < 1e-11)
    var away = body(998, 1000)
    away.velocity = Vec2(-600, 0)
    assert_equal(_disk_travel(away, disk, wall, box, 0, 1), inf[DType.float64]())


def test_covered_face() raises:
    var tile = Shape2D.box(2, 0.5)
    var a = body(-2, -0.5)
    var b = body(2, -0.5)
    var right = Vec2(1, 0)
    assert_true(_covered_face(a, tile, 0, b, tile, 0, right))
    assert_true(_covered_face(b, tile, 0, a, tile, 0, Vec2(-1, 0)))
    assert_true(not _covered_face(a, tile, 0, b, tile, 0, Vec2(0, 1)))
    assert_true(not _covered_face(a, tile, 0, body(2.001, -0.5), tile, 0, right))
    assert_true(not _covered_face(a, tile, 0, body(2, -0.51), tile, 0, right))
    assert_true(not _covered_face(a, tile, 0, body(2, -0.49), tile, 0, right))
    assert_true(not _covered_face(a, tile, 0, b, tile, 0.01, right))
    assert_true(not _covered_face(a, tile, 0, b, Shape2D.disk(2), 0, right))
    a.position = rotate(a.position, 0.73)
    b.position = rotate(b.position, 0.73)
    assert_true(_covered_face(a, tile, 0.73, b, tile, 0.73, rotate(right, 0.73)))


def test_invalid() raises:
    var disk = Shape2D.disk(1)
    var box = Shape2D.box(1, 1)
    var a = body(0, 0)
    with assert_raises(contains="positive"):
        _ = Shape2D.box(1, 0)
    with assert_raises(contains="positive"):
        _ = Shape2D.disk(inf[DType.float64]())
    with assert_raises(contains="nonzero"):
        _ = Shape2D.plane(Vec2(0, 0))
    with assert_raises(contains="pose"):
        _ = contacts(a, disk, nan[DType.float64](), a, box, 0)
    with assert_raises(contains="plane or box"):
        _ = disk_toi(a, disk, a, disk, 0, 1)
    with assert_raises(contains="duration"):
        _ = disk_toi(a, disk, a, box, 0, -1)
    var moving = body(1, 0)
    moving.angular_velocity = 1
    with assert_raises(contains="stationary"):
        _ = disk_toi(a, disk, moving, box, 0, 1)


def main() raises:
    test_disks()
    test_plane()
    test_box_disk()
    test_boxes()
    test_grid()
    test_sweep()
    test_rounded_landing()
    test_covered_face()
    test_invalid()
    print("PASS collision geometry")
