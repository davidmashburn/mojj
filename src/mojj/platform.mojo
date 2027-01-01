"""A hinged platform, stacked crates and a ball launched on tick 60."""

from std.math import hypot
from .physics import Body2D, Vec2
from .joints import rotate
from .collisions import Shape2D
from .world import BodyID, ContactEvent, JointID, World2D


def _same(a: BodyID, b: BodyID) -> Bool:
    return a.slot == b.slot and a.generation == b.generation


def _body(p: Vec2, mass: Float64, inertia: Float64) -> Body2D:
    return Body2D(
        p, Vec2(0, 0), 1 / mass if mass > 0 else 0,
        1 / inertia if inertia > 0 else 0, 0,
    )


@fieldwise_init
struct PlatformScene:
    """Handles and anchor geometry for a single world's platform trial."""

    comptime LAUNCH = 60
    comptime TICKS = 600

    var floor: BodyID
    var platform: BodyID
    var hinge: JointID
    var pivot: Vec2
    var arm: Vec2
    var crates: List[BodyID]
    var ball: BodyID
    var width: Float64

    @staticmethod
    def build(mut world: World2D, three_crates: Bool = False) raises -> Self:
        """Add the scene to a fresh 60 Hz world and queue the launch."""
        var fixed = _body(Vec2(0, 0), 0, 0)
        var floor = world.add(fixed, Shape2D.plane(Vec2(0, 1)))
        # The anchor fixture stays below the floor, clear of the action.
        var anchor = world.add(_body(Vec2(0, -5), 0, 0), Shape2D.disk(0.1))
        var pivot = Vec2(-2, 2)
        var center = Vec2(0, 2)
        var deck = world.add(
            _body(center, 8, 8 * (3 * 3 + 0.15 * 0.15) / 3),
            Shape2D.box(3, 0.15),
        )
        var hinge = world.hinge(anchor, deck, pivot, lower=0)
        var crates = List[BodyID]()
        var width: Float64 = 0.8 if three_crates else 1.0
        for i in range(3 if three_crates else 2):
            var p = Vec2(1.5, 2.15 + width * (0.5 + Float64(i)))
            crates.append(world.add(
                _body(p, 1, width * width / 6), Shape2D.box(width / 2, width / 2),
            ))
        var ball = world.add(
            _body(Vec2(-2, 2.53), 2, 0.38 * 0.38), Shape2D.disk(0.38),
        )
        world.impulse(ball, Vec2(24, 3.6 if three_crates else 12.5), Self.LAUNCH)
        return Self(floor, deck, hinge, pivot, pivot - center, crates^, ball, width)

    def drift(self, world: World2D) raises -> Float64:
        var offset = rotate(self.arm, world.angle(self.platform))
        var d = world.body(self.platform).position + offset - self.pivot
        return hypot(d.x, d.y)

    def crate_speed(self, world: World2D) raises -> Float64:
        """Bound the speed of any crate corner by translation plus rim speed."""
        var speed: Float64 = 0
        for handle in self.crates:
            var crate = world.body(handle)
            speed = max(
                speed, hypot(crate.velocity.x, crate.velocity.y)
                + hypot(self.width / 2, self.width / 2) * abs(crate.angular_velocity),
            )
        return speed

    def fallen(self, world: World2D) raises -> Int:
        """Number of crate centers below the platform's original underside."""
        var count = 0
        for handle in self.crates:
            if world.body(handle).position.y < 1.85:
                count += 1
        return count

    def struck(self, event: ContactEvent) -> Bool:
        if event.kind != ContactEvent.IMPACT:
            return False
        for crate in self.crates:
            if (
                (_same(event.a, self.ball) and _same(event.b, crate))
                or (_same(event.b, self.ball) and _same(event.a, crate))
            ):
                return True
        return False

    def quiet(self, world: World2D) raises -> Bool:
        """Every crate meets both speed limits on this completed tick."""
        for handle in self.crates:
            var b = world.body(handle)
            if hypot(b.velocity.x, b.velocity.y) >= 0.01 or abs(b.angular_velocity) >= 0.01:
                return False
        return True
