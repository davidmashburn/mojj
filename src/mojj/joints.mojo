"""Local-anchor joints for the ordered 2D impulse solver."""

from std.math import cos, hypot, inf, isfinite, sin
from .physics import Body2D, ImpulseRow, Vec2, _check_pair


def rotate(v: Vec2, angle: Float64) -> Vec2:
    var c = cos(angle)
    var s = sin(angle)
    return Vec2(c * v.x - s * v.y, s * v.x + c * v.y)


@fieldwise_init
struct Joint2D(ImplicitlyCopyable):
    """A center distance or a pair of coincident local hinge anchors."""

    var a: Int
    var b: Int
    var local_a: Vec2
    var local_b: Vec2
    var length: Float64
    var is_hinge: Bool
    var lower: Float64
    var upper: Float64
    var motor_speed: Float64
    var max_torque: Float64

    @staticmethod
    def distance(a: Int, b: Int, length: Float64) raises -> Self:
        if not isfinite(length) or length <= 0:
            raise Error("expected a positive finite distance")
        return Self(a, b, Vec2(0, 0), Vec2(0, 0), length, False, 0, 0, 0, 0)

    @staticmethod
    def hinge(
        a: Int, b: Int, local_a: Vec2, local_b: Vec2,
        lower: Float64 = -inf[DType.float64](), upper: Float64 = inf[DType.float64](),
        motor_speed: Float64 = 0.0, max_torque: Float64 = 0.0,
    ) raises -> Self:
        if not (
            local_a._finite() and local_b._finite() and isfinite(motor_speed)
            and isfinite(max_torque) and max_torque >= 0 and lower <= upper
            and lower < inf[DType.float64]() and upper > -inf[DType.float64]()
        ):
            raise Error("invalid hinge anchors, limits or motor")
        return Self(a, b, local_a, local_b, 0, True, lower, upper, motor_speed, max_torque)

    def append_rows(
        self, bodies: List[Body2D], angles: List[Float64], dt: Float64,
        mut rows: List[ImpulseRow], mut correction: List[ImpulseRow],
    ) raises:
        """Physical rows carry loads. Separate pseudo-velocities repair drift."""
        _check_pair(bodies, self.a, self.b)
        if len(angles) != len(bodies) or not isfinite(dt) or dt <= 0:
            raise Error("invalid joint poses or time step")
        var ra = rotate(self.local_a, angles[self.a])
        var rb = rotate(self.local_b, angles[self.b])
        var delta = (bodies[self.b].position - bodies[self.a].position) + (rb - ra)
        var unlimited = inf[DType.float64]()
        if not self.is_hinge:
            var row = ImpulseRow.distance(bodies, self.a, self.b)
            rows.append(row)
            row.target_speed = _repair(hypot(delta.x, delta.y) - self.length, dt)
            correction.append(row)
            return

        for i in range(2):
            var axis = Vec2(1, 0) if i == 0 else Vec2(0, 1)
            var row = ImpulseRow(
                self.a, self.b, axis, ra.cross(axis), rb.cross(axis),
                0, -unlimited, unlimited, 0,
            )
            rows.append(row)
            row.target_speed = _repair(delta.dot(axis), dt)
            correction.append(row)

        # Angle is unwrapped B minus A. Apply the stop after the motor.
        var angular = ImpulseRow(
            self.a, self.b, Vec2(0, 0), 1, 1, 0, -unlimited, unlimited, 0,
        )
        if self.max_torque > 0:
            var motor = angular
            motor.target_speed = self.motor_speed
            motor.upper = self.max_torque * dt
            motor.lower = -motor.upper
            rows.append(motor)
        var angle = angles[self.b] - angles[self.a]
        if self.lower == self.upper:
            rows.append(angular)
            angular.target_speed = _repair(angle - self.lower, dt)
            correction.append(angular)
            return

        # Permit travel up to each stop in this substep. At or beyond
        # the stop, block further outward motion and repair drift separately.
        for side in range(2):
            var lower = side == 0
            var gap = self.lower - angle if lower else self.upper - angle
            var stop = angular
            if lower:
                stop.lower = 0
                stop.target_speed = min(gap, 0.0) / dt
            else:
                stop.upper = 0
                stop.target_speed = max(gap, 0.0) / dt
            if isfinite(stop.target_speed):
                rows.append(stop)
                if stop.target_speed == 0:
                    stop.target_speed = _repair(-gap, dt)
                    correction.append(stop)


def _repair(error: Float64, dt: Float64) -> Float64:
    return max(-2.0, min(2.0, -0.25 * error / dt))
