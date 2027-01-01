"""Pairwise rigid contact geometry. Angles are counterclockwise radians."""

from std.math import cos, hypot, inf, isfinite, sin, sqrt
from .physics import Body2D, Vec2


@fieldwise_init
struct Shape2D(ImplicitlyCopyable):
    """Centered disk or box, or a half-space through the local origin."""

    comptime DISK = 0
    comptime BOX = 1
    comptime PLANE = 2

    var kind: Int
    var half: Vec2
    var normal: Vec2

    @staticmethod
    def disk(radius: Float64) raises -> Self:
        var shape = Self(Self.DISK, Vec2(radius, radius), Vec2(0, 0))
        shape._check()
        return shape

    @staticmethod
    def box(half_width: Float64, half_height: Float64) raises -> Self:
        var shape = Self(Self.BOX, Vec2(half_width, half_height), Vec2(0, 0))
        shape._check()
        return shape

    @staticmethod
    def plane(normal: Vec2) raises -> Self:
        """The local normal points out of the solid into free space."""
        return Self(Self.PLANE, Vec2(0, 0), normal.unit())

    def _check(self) raises:
        if self.kind == Self.PLANE:
            _ = self.normal.unit()
            return
        if self.kind != Self.DISK and self.kind != Self.BOX:
            raise Error("unknown shape")
        if not (self.half._finite() and self.half.x > 0 and self.half.y > 0):
            raise Error("expected positive finite shape dimensions")
        if self.kind == Self.DISK and self.half.x != self.half.y:
            raise Error("disk requires equal radii")


@fieldwise_init
struct Contact2D(ImplicitlyCopyable):
    """World-space surface midpoint and A-to-B unit normal for an ordered pair."""

    var point: Vec2
    var normal: Vec2
    var depth: Float64
    var feature: Int


@fieldwise_init
struct _Frame(ImplicitlyCopyable):
    var p: Vec2
    var x: Vec2
    var y: Vec2
    var h: Vec2

    def local(self, v: Vec2) -> Vec2:
        return Vec2(v.dot(self.x), v.dot(self.y))

    def world(self, v: Vec2) -> Vec2:
        return self.x * v.x + self.y * v.y

    def radius(self, axis: Vec2) -> Float64:
        return abs(self.x.dot(axis)) * self.h.x + abs(self.y.dot(axis)) * self.h.y


def _frame(body: Body2D, shape: Shape2D, angle: Float64) raises -> _Frame:
    shape._check()
    if not body.position._finite() or not isfinite(angle):
        raise Error("expected a finite pose")
    var x = Vec2(cos(angle), sin(angle))
    if shape.kind == Shape2D.PLANE:
        var n = shape.normal.unit()
        x = Vec2(x.x * n.x - x.y * n.y, x.y * n.x + x.x * n.y)
    return _Frame(body.position, x, Vec2(-x.y, x.x), shape.half)


def _sign(value: Float64) -> Float64:
    return -1.0 if value < 0 else 1.0


# Box features 0..3 are faces (+x, -x, +y, -y), 4..7 are vertices.
def _face(y_axis: Bool, side: Float64) -> Int:
    return (2 if y_axis else 0) + (1 if side < 0 else 0)


def _vertex(p: Vec2) -> Int:
    return 4 + (1 if p.x < 0 else 0) + (2 if p.y < 0 else 0)


def _clamp(value: Float64, half: Float64) -> Float64:
    return max(-half, min(half, value))


def _add(
    mut result: List[Contact2D], surface_b: Vec2, n: Vec2,
    depth: Float64, feature: Int, tolerance: Float64,
) raises:
    if not isfinite(depth):
        raise Error("nonfinite contact depth")
    if depth >= -tolerance:
        var point = surface_b + n * (depth * 0.5)
        if not point._finite():
            raise Error("nonfinite contact point")
        result.append(Contact2D(point, n, max(0.0, depth), feature))


def _box_disk(
    mut result: List[Contact2D], box: _Frame, disk: _Frame, tolerance: Float64,
) raises:
    var p = box.local(disk.p - box.p)
    var q = Vec2(_clamp(p.x, box.h.x), _clamp(p.y, box.h.y))
    var d = p - q
    var gaps = box.h - Vec2(abs(p.x), abs(p.y))
    var use_y = gaps.y < gaps.x
    var side = _sign(p.y if use_y else p.x)
    var feature = _face(use_y, side)
    var n = (box.y if use_y else box.x) * side
    # An interior center escapes through the nearest face.
    var depth = disk.h.x + min(gaps.x, gaps.y)
    if d.x != 0 or d.y != 0:
        n = box.world(d.unit())
        depth = disk.h.x - hypot(d.x, d.y)
        if d.x != 0 and d.y != 0:
            feature = _vertex(q)
    _add(result, disk.p - n * disk.h.x, n, depth, feature, tolerance)


@fieldwise_init
struct _Edge(ImplicitlyCopyable):
    var center: Vec2
    var span: Vec2
    var face: Int
    var low: Int
    var high: Int


def _incident(box: _Frame, n: Vec2) -> _Edge:
    # Select the face with outward normal most opposed to n.
    var v = box.local(n)
    var y = abs(v.y) > abs(v.x)
    var side = -_sign(v.y if y else v.x)
    var center = Vec2(0, side * box.h.y) if y else Vec2(side * box.h.x, 0)
    var span = Vec2(box.h.x, 0) if y else Vec2(0, box.h.y)
    return _Edge(
        box.world(center), box.world(span), _face(y, side),
        _vertex(center - span), _vertex(center + span),
    )


def _plane(
    mut result: List[Contact2D], plane: _Frame, b: _Frame, kind: Int,
    tolerance: Float64,
) raises:
    var n = plane.x
    var delta = b.p - plane.p
    if kind == Shape2D.DISK:
        _add(result, b.p - n * b.h.x, n, b.h.x - delta.dot(n), 0, tolerance)
    elif kind == Shape2D.BOX:
        var edge = _incident(b, n)
        for i in range(2):
            var offset = edge.center - edge.span if i == 0 else edge.center + edge.span
            _add(
                result, b.p + offset, n, -(delta + offset).dot(n),
                edge.low if i == 0 else edge.high, tolerance,
            )


def _clip(
    mut result: List[Contact2D], reference: _Frame, other: _Frame, n: Vec2,
    use_y: Bool, reverse: Bool, tolerance: Float64,
) raises:
    var tangent = reference.x if use_y else reference.y
    var extent = reference.h.x if use_y else reference.h.y
    var reach = reference.h.y if use_y else reference.h.x
    var face = _face(use_y, n.dot(reference.y if use_y else reference.x))
    var edge = _incident(other, n)
    var center = (other.p - reference.p) + edge.center
    # Parameterize by distance along the reference tangent. The incident
    # tangent is within 45 degrees of parallel, so this projection is nonzero.
    var mid = center.dot(tangent)
    var span = edge.span.dot(tangent)
    var lo = max(-extent, mid - abs(span))
    var hi = min(extent, mid + abs(span))
    if lo > hi + tolerance:
        return
    for i in range(2):
        if i == 1 and hi - lo <= tolerance:
            break
        var t = lo if i == 0 else hi
        var u = _clamp((t - mid) / span, 1)
        var offset = center + edge.span * u
        var vertex = edge.low if u < 0 else edge.high
        var left = face
        var right = vertex
        # A clipped endpoint belongs to a reference vertex and incident face.
        if abs(t - mid) < abs(span) - tolerance:
            left = _vertex(reference.local(n * reach + tangent * t))
            right = edge.face
        var feature = right * 8 + left if reverse else left * 8 + right
        _add(result, reference.p + offset, n, reach - offset.dot(n), feature, tolerance)


def _boxes(
    mut result: List[Contact2D], a: _Frame, b: _Frame, tolerance: Float64,
) raises -> Bool:
    """Return whether the second box supplied the reference face."""
    var best = inf[DType.float64]()
    var normal = a.x
    var index = 0
    for i in range(4):
        var box = a if i < 2 else b
        var axis = box.x if i % 2 == 0 else box.y
        var distance = (b.p - a.p).dot(axis)
        var depth = a.radius(axis) + b.radius(axis) - abs(distance)
        if not isfinite(depth):
            raise Error("nonfinite separating axis projection")
        if depth < -tolerance:
            return False
        if depth < best - tolerance:
            best = depth
            # At zero signed separation either escape direction is equally
            # short. Break the tie antisymmetrically for distinct centers.
            var side = distance if distance != 0 else axis.cross(b.p - a.p)
            normal = axis * _sign(side)
            index = i
    if index < 2:
        _clip(result, a, b, normal, index == 1, False, tolerance)
        return False
    _clip(result, b, a, normal * -1, index == 3, True, tolerance)
    return True


def _tolerance(a: _Frame, b: _Frame) raises -> Float64:
    if not (a.p - b.p)._finite():
        raise Error("expected finite relative positions")
    return 8e-15 * max(max(a.h.x, a.h.y), max(b.h.x, b.h.y))


def contacts(
    a: Body2D, shape_a: Shape2D, angle_a: Float64,
    b: Body2D, shape_b: Shape2D, angle_b: Float64,
) raises -> List[Contact2D]:
    """Up to two contacts including tangencies. Plane pairs have no contacts.

    Coincident disks use +x. Feature IDs are local to the ordered shape pair.
    """
    var fa = _frame(a, shape_a, angle_a)
    var fb = _frame(b, shape_b, angle_b)
    var tolerance = _tolerance(fa, fb)
    var result = List[Contact2D]()
    var reverse = False
    if shape_a.kind == Shape2D.PLANE:
        _plane(result, fa, fb, shape_b.kind, tolerance)
    elif shape_b.kind == Shape2D.PLANE:
        _plane(result, fb, fa, shape_a.kind, tolerance)
        reverse = True
    elif shape_a.kind == Shape2D.BOX and shape_b.kind == Shape2D.BOX:
        reverse = _boxes(result, fa, fb, tolerance)
    elif shape_a.kind == Shape2D.BOX:
        _box_disk(result, fa, fb, tolerance)
    elif shape_b.kind == Shape2D.BOX:
        _box_disk(result, fb, fa, tolerance)
        reverse = True
    else:
        var d = fb.p - fa.p
        var n = Vec2(1, 0) if d.x == 0 and d.y == 0 else d.unit()
        var depth = fa.h.x + fb.h.x - hypot(d.x, d.y)
        _add(result, fb.p - n * fb.h.x, n, depth, 0, tolerance)
    if reverse:
        for i in range(len(result)):
            result[i].normal = result[i].normal * -1
    return result^


def may_overlap(
    a: Body2D, shape_a: Shape2D, angle_a: Float64,
    b: Body2D, shape_b: Shape2D, angle_b: Float64,
) raises -> Bool:
    """Conservative AABB test. Always retain pairs with an infinite plane."""
    var fa = _frame(a, shape_a, angle_a)
    var fb = _frame(b, shape_b, angle_b)
    var pad = 4 * _tolerance(fa, fb)
    if shape_a.kind == Shape2D.PLANE or shape_b.kind == Shape2D.PLANE:
        return True
    for i in range(2):
        var axis = Vec2(1, 0) if i == 0 else Vec2(0, 1)
        var ra = fa.h.x if shape_a.kind == Shape2D.DISK else fa.radius(axis)
        var rb = fb.h.x if shape_b.kind == Shape2D.DISK else fb.radius(axis)
        if abs((fb.p - fa.p).dot(axis)) > ra + rb + pad:
            return False
    return True


def _face_distance(
    p: Float64, v: Float64, reach: Float64,
    along: Float64, slide: Float64, extent: Float64,
) -> Float64:
    # Only the entering face can be a first hit.
    if v != 0:
        var distance = (-_sign(v) * reach - p) / v
        if distance >= 0 and abs(along + slide * distance) <= extent:
            return distance
    return inf[DType.float64]()


def _corner_distance(offset: Vec2, direction: Vec2, radius: Float64) -> Float64:
    # Intersect the ray with a corner disk. Each whole disk is inside the
    # rounded rectangle, so an interior arc can never preempt a first hit.
    var along = direction.dot(offset)
    var across = abs(direction.cross(offset))
    # A rigid rotation followed by the inverse pose transform can put
    # the same tangent ray on either side of the circle by a few ulps.
    var uncertainty = 2e-15 * max(abs(offset.x), abs(offset.y))
    if abs(across - radius) <= uncertainty:
        across = radius
    if along <= 0 or across > radius:
        return inf[DType.float64]()
    var chord = sqrt(radius - across) * sqrt(radius + across)
    return max(0.0, along - chord)


def disk_toi(
    a: Body2D, disk: Shape2D, wall: Body2D, shape: Shape2D,
    angle: Float64, dt: Float64,
) raises -> Float64:
    """First contact in [0, dt] at constant velocity, or positive infinity.

    The fixed wall is a plane or oriented box. Initial contact returns zero,
    even for separating motion. Time is measured in seconds.
    """
    if disk.kind != Shape2D.DISK or shape.kind == Shape2D.DISK:
        raise Error("expected a disk against a plane or box")
    if not (isfinite(dt) and dt >= 0 and a.velocity._finite()):
        raise Error("expected finite velocity and nonnegative finite duration")
    if wall.velocity.x != 0 or wall.velocity.y != 0 or wall.angular_velocity != 0:
        raise Error("expected a stationary wall")
    if len(contacts(a, disk, 0, wall, shape, angle)) > 0:
        return 0
    var miss = inf[DType.float64]()
    var speed = hypot(a.velocity.x, a.velocity.y)
    if speed == 0 or dt == 0:
        return miss
    if not isfinite(speed):
        raise Error("expected finite disk speed")
    var frame = _frame(wall, shape, angle)
    var p = frame.local(a.position - wall.position)
    var v = frame.local(a.velocity.unit())
    var r = disk.half.x
    var distance = miss
    if shape.kind == Shape2D.PLANE:
        if v.x < 0:
            distance = (r - p.x) / v.x
    else:
        var h = frame.h
        distance = min(
            _face_distance(p.x, v.x, h.x + r, p.y, v.y, h.y),
            _face_distance(p.y, v.y, h.y + r, p.x, v.x, h.x),
        )
        for i in range(4):
            var corner = Vec2(h.x if i < 2 else -h.x, h.y if i % 2 == 0 else -h.y)
            distance = min(distance, _corner_distance(corner - p, v, r))
    var time = distance / speed
    return time if time <= dt else miss


def _disk_travel(
    a: Body2D, disk: Shape2D, wall: Body2D, shape: Shape2D,
    angle: Float64, dt: Float64,
) raises -> Float64:
    """Return a representable landing time for the world's integration step."""
    var time = disk_toi(a, disk, wall, shape, angle, dt)
    if time <= 0 or time >= dt:
        return time
    var landed = a
    landed.position = a.position + a.velocity * time
    if len(contacts(landed, disk, 0, wall, shape, angle)) > 0:
        return time

    # A real TOI can round to a point just outside the surface. The next
    # tick would see another tiny TOI, sometimes with no change of position.
    # Only adjust a confirmed hit, never widen the collision test itself.
    var frame = _frame(wall, shape, angle)
    var p = frame.local(landed.position - wall.position)
    var gap = p.x - disk.half.x
    var n = frame.x
    if shape.kind == Shape2D.BOX:
        var offset = p - Vec2(_clamp(p.x, frame.h.x), _clamp(p.y, frame.h.y))
        n = frame.world(offset.unit())
        gap = hypot(offset.x, offset.y) - disk.half.x
    var closing = -a.velocity.dot(n)
    if closing <= 0:
        return time
    # Bound the adjustment by roundoff in the position and travel, and
    # require the adjusted landing to be a contact on the same wall.
    var speed = max(abs(a.velocity.x), abs(a.velocity.y))
    var margin = 8e-16 * (max(abs(a.position.x), abs(a.position.y)) + speed * time)
    if gap > 8 * margin:
        return time
    var adjusted = min(dt, time + (gap + margin) / closing)
    # A grazing trajectory can turn a tiny normal error into substantial
    # travel along the wall. Keep the analytic time in that case.
    if (adjusted - time) * speed > 64 * margin:
        return time
    landed.position = a.position + a.velocity * adjusted
    if len(contacts(landed, disk, 0, wall, shape, angle)) > 0:
        return adjusted
    return time


def _covered_face(
    a: Body2D, shape_a: Shape2D, angle_a: Float64,
    b: Body2D, shape_b: Shape2D, angle_b: Float64, outward: Vec2,
) raises -> Bool:
    """Does stationary neighbor B cover the entire outward face of tile A?

    The caller verifies both fixtures are stationary supports. A partial
    step, a gap, or a rotated edge touching one end leaves the face exposed.
    """
    if shape_a.kind != Shape2D.BOX or shape_b.kind != Shape2D.BOX:
        return False
    var fa = _frame(a, shape_a, angle_a)
    var fb = _frame(b, shape_b, angle_b)
    var na = fa.local(outward)
    var nb = fb.local(outward)
    if (
        abs(outward.dot(outward) - 1) > 8e-15
        or min(abs(na.x), abs(na.y)) > 8e-15
        or min(abs(nb.x), abs(nb.y)) > 8e-15
    ):
        return False
    var tolerance = _tolerance(fa, fb)
    var d = b.position - a.position
    var gap = d.dot(outward) - (fa.radius(outward) + fb.radius(outward))
    var tangent = Vec2(-outward.y, outward.x)
    return (
        abs(gap) <= tolerance
        and abs(d.dot(tangent)) + fa.radius(tangent) <= fb.radius(tangent) + tolerance
    )
