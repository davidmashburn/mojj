"""Serial 2D velocity constraints at a fixed pose. All quantities use Float64."""

from std.math import hypot, inf, isfinite, sqrt


@fieldwise_init
struct Vec2(ImplicitlyCopyable):
    var x: Float64
    var y: Float64

    def __sub__(self, other: Self) -> Self:
        return Self(self.x - other.x, self.y - other.y)

    def __add__(self, other: Self) -> Self:
        return Self(self.x + other.x, self.y + other.y)

    def __mul__(self, scale: Float64) -> Self:
        return Self(self.x * scale, self.y * scale)

    def dot(self, other: Self) -> Float64:
        return self.x * other.x + self.y * other.y

    def cross(self, other: Self) -> Float64:
        return self.x * other.y - self.y * other.x

    def _finite(self) -> Bool:
        return isfinite(self.x) and isfinite(self.y)

    def unit(self) raises -> Self:
        var scale = max(abs(self.x), abs(self.y))
        if not self._finite() or scale == 0:
            raise Error("expected a finite nonzero direction")
        var scaled = Self(self.x / scale, self.y / scale)
        return scaled * (1 / sqrt(scaled.dot(scaled)))


@fieldwise_init
struct Body2D(ImplicitlyCopyable):
    """Zero inverse mass or inertia locks that component against impulses."""

    var position: Vec2
    var velocity: Vec2
    var inverse_mass: Float64
    var inverse_inertia: Float64
    var angular_velocity: Float64

    def _check(self) raises:
        if not (
            self.position._finite() and self.velocity._finite()
            and isfinite(self.angular_velocity)
            and isfinite(self.inverse_mass) and self.inverse_mass >= 0
            and isfinite(self.inverse_inertia) and self.inverse_inertia >= 0
        ):
            raise Error("expected finite body data and nonnegative inverse mass and inertia")


def _check_restitution(value: Float64) raises:
    if not (value >= 0 and value <= 1):
        raise Error("restitution must be between zero and one")


def _check_pair(bodies: List[Body2D], a: Int, b: Int) raises:
    if a == b or a < 0 or b < 0 or a >= len(bodies) or b >= len(bodies):
        raise Error("expected two distinct valid body indices")


@fieldwise_init
struct ImpulseRow(ImplicitlyCopyable):
    """Relative speed of B minus A along a unit axis with signed lever arms."""

    var a: Int
    var b: Int
    var axis: Vec2
    var arm_a: Float64
    var arm_b: Float64
    var target_speed: Float64
    var lower: Float64
    var upper: Float64
    var restitution: Float64

    def speed(self, a: Body2D, b: Body2D) -> Float64:
        return (
            (b.velocity - a.velocity).dot(self.axis)
            + self.arm_b * b.angular_velocity - self.arm_a * a.angular_velocity
        )

    @staticmethod
    def contact(
        bodies: List[Body2D], a: Int, b: Int, point: Vec2, normal: Vec2,
        restitution: Float64 = 0.0,
    ) raises -> Self:
        """Normal points from A to B. Separating contacts cannot pull."""
        _check_restitution(restitution)
        _check_pair(bodies, a, b)
        var axis = normal.unit()
        var ra = (point - bodies[a].position).cross(axis)
        var rb = (point - bodies[b].position).cross(axis)
        return Self(a, b, axis, ra, rb, 0, 0, inf[DType.float64](), restitution)

    @staticmethod
    def distance(bodies: List[Body2D], a: Int, b: Int) raises -> Self:
        """Hold the current center distance at velocity level."""
        _check_pair(bodies, a, b)
        var axis = (bodies[b].position - bodies[a].position).unit()
        var unlimited = inf[DType.float64]()
        return Self(a, b, axis, 0, 0, 0, -unlimited, unlimited, 0)


def add_disk_contact(
    mut rows: List[ImpulseRow], bodies: List[Body2D],
    a: Int, radius_a: Float64, b: Int, radius_b: Float64,
    restitution: Float64 = 0.0,
) raises:
    """Append one normal row when disks touch or overlap."""
    _check_pair(bodies, a, b)
    _check_restitution(restitution)
    if radius_a <= 0 or radius_b <= 0 or not isfinite(radius_a + radius_b):
        raise Error("expected positive finite disk radii with finite sum")
    var offset = bodies[b].position - bodies[a].position
    if not offset._finite():
        raise Error("expected finite relative disk positions")
    if hypot(offset.x, offset.y) <= radius_a + radius_b:
        # The normal goes through both centers. Computing a world-space
        # point and subtracting the centers can introduce spurious torque.
        rows.append(ImpulseRow(
            a, b, offset.unit(), 0, 0, 0, 0, inf[DType.float64](), restitution
        ))


def add_plane_contact(
    mut rows: List[ImpulseRow], bodies: List[Body2D],
    plane: Int, normal: Vec2, disk: Int, radius: Float64,
    restitution: Float64 = 0.0,
) raises:
    """The plane passes through its body position. Normal points into free space."""
    _check_pair(bodies, plane, disk)
    _check_restitution(restitution)
    if not isfinite(radius) or radius <= 0:
        raise Error("expected a positive finite disk radius")
    var axis = normal.unit()
    var offset = bodies[disk].position - bodies[plane].position
    var separation = offset.dot(axis)
    if not isfinite(separation):
        raise Error("expected finite disk-plane separation")
    if separation <= radius:
        rows.append(ImpulseRow(
            plane, disk, axis, offset.cross(axis), 0, 0, 0, inf[DType.float64](), restitution
        ))


@fieldwise_init
struct _PreparedRow(ImplicitlyCopyable):
    var denominator: Float64
    var target: Float64


def _prepare(
    row: ImpulseRow, bodies: List[Body2D], bounce_threshold: Float64
) raises -> _PreparedRow:
    _check_pair(bodies, row.a, row.b)
    if not (
        isfinite(row.arm_a) and isfinite(row.arm_b)
        and (
            abs(row.axis.dot(row.axis) - 1) <= 1e-12
            or (row.axis.x == 0 and row.axis.y == 0 and row.arm_a == 1 and row.arm_b == 1)
        )
        and isfinite(row.target_speed) and row.lower <= 0 and row.upper >= 0
        and row.restitution >= 0 and row.restitution <= 1
    ):
        raise Error("invalid impulse row geometry, bounds, target or restitution")
    var a = bodies[row.a]
    var b = bodies[row.b]
    var d = (
        (a.inverse_mass + b.inverse_mass) * row.axis.dot(row.axis)
        + row.arm_a * a.inverse_inertia * row.arm_a
        + row.arm_b * b.inverse_inertia * row.arm_b
    )
    var result = _PreparedRow(d, row.target_speed)
    var incoming = row.speed(a, b)
    if not isfinite(d) or not isfinite(incoming):
        raise Error("nonfinite effective mass or incoming speed")
    if row.restitution > 0 and incoming < -bounce_threshold:
        result.target = max(result.target, -row.restitution * incoming)
    return result


def solve_impulses(
    mut bodies: List[Body2D], rows: List[ImpulseRow],
    sweeps: Int = 1, bounce_threshold: Float64 = 0.0,
) raises -> List[Float64]:
    """Solve in row order. Return the signed total impulse for each row."""
    var result = solve_rows(bodies, rows, List[RowSeed](), sweeps, bounce_threshold)
    return result.totals.copy()


@fieldwise_init
struct RowSeed(ImplicitlyCopyable):
    """A tangent names its preceding normal. Independent rows use -1."""

    var initial: Float64
    var normal: Int
    var friction: Float64

    def project(self, value: Float64, row: ImpulseRow, totals: List[Float64]) -> Float64:
        if self.normal >= 0:
            var cap = self.friction * totals[self.normal]
            return max(row.lower, -cap, min(row.upper, cap, value))
        return max(row.lower, min(row.upper, value))


@fieldwise_init
struct RowSolution:
    var totals: List[Float64]
    var residual: Float64


def _apply(mut bodies: List[Body2D], row: ImpulseRow, delta: Float64) raises:
    var a = bodies[row.a]
    var b = bodies[row.b]
    a.velocity = a.velocity - row.axis * (delta * a.inverse_mass)
    b.velocity = b.velocity + row.axis * (delta * b.inverse_mass)
    a.angular_velocity -= delta * (a.inverse_inertia * row.arm_a)
    b.angular_velocity += delta * (b.inverse_inertia * row.arm_b)
    a._check()
    b._check()
    bodies[row.a] = a
    bodies[row.b] = b


def _solve_pair(
    mut work: List[Body2D], rows: List[ImpulseRow], prepared: List[_PreparedRow],
    mut totals: List[Float64], i: Int, j: Int,
) raises -> Bool:
    """Enumerate the four active sets for two unilateral normal rows."""
    var r = rows[i]
    var s = rows[j]
    if (
        r.a != s.a or r.b != s.b or r.axis.x != s.axis.x or r.axis.y != s.axis.y
        or r.lower != 0 or s.lower != 0 or r.upper != inf[DType.float64]()
        or s.upper != inf[DType.float64]()
    ):
        return False
    var a = work[r.a]
    var b = work[r.b]
    var d = prepared[i].denominator
    var e = prepared[j].denominator
    var k = (
        (a.inverse_mass + b.inverse_mass) * r.axis.dot(s.axis)
        + r.arm_a * a.inverse_inertia * s.arm_a
        + r.arm_b * b.inverse_inertia * s.arm_b
    )
    var det = d * e - k * k
    if not isfinite(det) or det <= 1e-8 * max(d, e) * max(d, e):
        return False
    # Undo both accumulated impulses in the right hand side. Solve for
    # new totals, so that stale warm starts can shrink all the way to zero.
    var u = prepared[i].target - r.speed(a, b) + d * totals[i] + k * totals[j]
    var v = prepared[j].target - s.speed(a, b) + k * totals[i] + e * totals[j]
    var x = (e * u - k * v) / det
    var y = (d * v - k * u) / det
    if not (x >= 0 and y >= 0):
        if u >= 0 and k * (u / d) >= v:
            x = u / d
            y = 0
        elif v >= 0 and k * (v / e) >= u:
            x = 0
            y = v / e
        elif u <= 0 and v <= 0:
            x = 0
            y = 0
        else:
            return False
    if not (isfinite(x) and isfinite(y)):
        return False
    if x != totals[i]:
        _apply(work, r, x - totals[i])
    if y != totals[j]:
        _apply(work, s, y - totals[j])
    totals[i] = x
    totals[j] = y
    return True


def solve_rows(
    mut bodies: List[Body2D], rows: List[ImpulseRow], seeds: List[RowSeed],
    sweeps: Int = 1, bounce_threshold: Float64 = 0.0,
) raises -> RowSolution:
    """Snapshot rebound speeds, warm start once, then solve in input order."""
    return _solve_blocks(bodies, rows, seeds, sweeps, bounce_threshold, List[Int]())


def _solve_blocks(
    mut bodies: List[Body2D], rows: List[ImpulseRow], seeds: List[RowSeed],
    sweeps: Int, bounce_threshold: Float64, firsts: List[Int],
) raises -> RowSolution:
    """First normal row of each paired manifold, in ascending row order."""
    if sweeps < 1 or not isfinite(bounce_threshold) or bounce_threshold < 0:
        raise Error("expected positive sweeps and a finite nonnegative bounce threshold")
    if len(seeds) != 0 and len(seeds) != len(rows):
        raise Error("expected one seed per row or no seeds")
    for body in bodies:
        body._check()
    var prepared = List[_PreparedRow]()
    var impulses = List[Float64]()
    var cold = RowSeed(0, -1, 0)
    var work = bodies.copy()
    for i in range(len(rows)):
        var row = rows[i]
        var p = _prepare(row, bodies, bounce_threshold)
        prepared.append(p)
        var seed = seeds[i] if len(seeds) else cold
        if (
            not isfinite(seed.initial) or not isfinite(seed.friction)
            or seed.friction < 0 or seed.normal < -1 or seed.normal >= i
        ):
            raise Error("invalid warm start or friction binding")
        if seed.normal >= 0:
            var n = rows[seed.normal]
            if (
                n.a != row.a or n.b != row.b or n.lower != 0
                or seeds[seed.normal].normal >= 0 or abs(n.axis.dot(row.axis)) > 1e-12
                or row.restitution != 0 or row.axis.dot(row.axis) == 0
                or n.axis.dot(n.axis) == 0
            ):
                raise Error("expected an orthogonal friction row on the same contact")
        var initial = seed.project(seed.initial, row, impulses) if p.denominator else 0.0
        impulses.append(initial)
        if initial != 0:
            _apply(work, row, initial)

    # Evaluate one last projected correction without applying it. A motor
    # against its limit may have a nonzero speed error but zero residual.
    var residual: Float64 = 0
    for visit in range(sweeps + 1):
        var cursor = 0
        var skip = -1
        for i in range(len(rows)):
            if i == skip:
                continue
            if visit < sweeps and cursor < len(firsts) and firsts[cursor] == i:
                cursor += 1
                var j = i + 1
                if j < len(seeds) and seeds[j].normal == i:
                    j += 1  # Skip the first point's tangent.
                if j < len(rows) and _solve_pair(work, rows, prepared, impulses, i, j):
                    skip = j
                    continue
            var row = rows[i]
            var p = prepared[i]
            if p.denominator == 0:
                continue
            var speed = row.speed(work[row.a], work[row.b])
            var correction = (p.target - speed) / p.denominator
            if not isfinite(correction):
                raise Error("nonfinite impulse correction")
            var seed = seeds[i] if len(seeds) else cold
            var total = seed.project(impulses[i] + correction, row, impulses)
            var delta = total - impulses[i]
            if not isfinite(delta):
                raise Error("nonfinite impulse increment")
            if visit == sweeps:
                residual = max(residual, abs(delta))
            elif delta != 0:
                impulses[i] = total
                _apply(work, row, delta)
    bodies = work^
    return RowSolution(impulses^, residual)
