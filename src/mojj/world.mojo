"""Fixed-tick 2D world. The caller owns the clock and the event log."""

from std.time import perf_counter_ns
from std.math import hypot, inf, isfinite, sqrt
from .physics import (
    Body2D, ImpulseRow, RowSeed, Vec2, _solve_blocks, _check_restitution,
)
from .joints import Joint2D, rotate
from .collisions import Shape2D, Contact2D, contacts, may_overlap, _disk_travel, _covered_face


@fieldwise_init
struct BodyID(ImplicitlyCopyable):
    var slot: Int
    var generation: Int


@fieldwise_init
struct JointID(ImplicitlyCopyable):
    var slot: Int
    var generation: Int


@fieldwise_init
struct _Fixture(ImplicitlyCopyable):
    var shape: Shape2D
    var friction: Float64
    var bounce: Float64
    var material: Int
    var generation: Int
    var active: Bool
    var quiet: Float64
    var quiet_this_tick: Bool
    var sleeping: Bool


@fieldwise_init
struct _Joint(ImplicitlyCopyable):
    var joint: Joint2D
    var generation: Int
    var active: Bool
    var impulse: Vec2
    var angular_impulse: Float64
    var seed: Vec2
    var seed_dt: Float64


@fieldwise_init
struct _Command(ImplicitlyCopyable):
    comptime IMPULSE = 0
    comptime FORCE = 1
    comptime BREAK = 2

    var kind: Int
    var slot: Int
    var generation: Int
    var vector: Vec2
    var start: Int
    var stop: Int


@fieldwise_init
struct _Contact(ImplicitlyCopyable):
    var a: Int
    var b: Int
    var hit: Contact2D
    var local_a: Vec2
    var local_b: Vec2
    var impulse: Float64
    var tangent: Float64
    var index: Int
    var incoming: Float64
    var fresh: Bool
    var friction: Float64


@fieldwise_init
struct ContactEvent(ImplicitlyCopyable):
    """Speeds are signed, positive on separation, before and after solving."""

    comptime BEGIN = 0
    comptime IMPACT = 1
    comptime END = 2
    comptime ELIGIBLE = 0
    comptime PERSISTENT = 1
    comptime BELOW_CUTOFF = 2
    comptime FRICTION = 3
    comptime COUPLED = 4

    var kind: Int
    var run: Int
    var tick: Int
    var substep: Int
    var a: BodyID
    var b: BodyID
    var material_a: Int
    var material_b: Int
    var feature: Int
    var normal: Vec2
    var local_a: Vec2
    var local_b: Vec2
    var before: Float64
    var after: Float64
    var cutoff: Float64
    var impulse: Float64
    var reason: Int
    var fresh: Bool
    var friction: Float64
    var coupled: Bool
    var residual: Float64


def _quiet(body: Body2D) -> Bool:
    return body.velocity.dot(body.velocity) < 1e-6 and abs(body.angular_velocity) < 0.001


def _dynamic(body: Body2D) -> Bool:
    return body.inverse_mass != 0 or body.inverse_inertia != 0


@fieldwise_init
struct StepTimes(ImplicitlyCopyable):
    """Optional nanosecond counters including clock overhead, reset each tick."""

    var broad: Int
    var narrow: Int
    var prepare: Int
    var solve: Int
    var integrate: Int

    @staticmethod
    def mark(enabled: Bool) -> Int:
        return Int(perf_counter_ns()) if enabled else 0


struct World2D(Copyable):
    """Use body and joint IDs only with the world that issued them."""

    var dt: Float64
    var gravity: Vec2
    var tick: Int
    var run: Int
    var sweeps: Int
    var substeps: Int
    var cutoff: Float64
    var event_limit: Int
    var overflow: Bool
    var events: List[ContactEvent]
    var pruning: Bool
    var warm_start: Bool
    var warm_joints: Bool
    var allow_sleep: Bool
    var sweep_disks: Bool
    var stale_commands: Int
    var breaks: Int
    var residual: Float64
    var peak_depth: Float64
    var matched: Int
    var tested_pairs: Int
    var row_visits: Int
    var profile: Bool
    var times: StepTimes
    var _last_dt: Float64
    var _last_gravity: Vec2
    var _bodies: List[Body2D]
    var _angles: List[Float64]
    var _fixtures: List[_Fixture]
    var _joints: List[_Joint]
    var _commands: List[_Command]
    var _cache: List[_Contact]

    def __init__(
        out self, gravity: Vec2 = Vec2(0, -9.81), dt: Float64 = 1.0 / 60,
        sweeps: Int = 8, substeps: Int = 1, event_limit: Int = 4096,
        cutoff: Float64 = 0.5, run: Int = 0,
    ):
        self.dt = dt
        self.gravity = gravity
        self.tick = 0
        self.run = run
        self.sweeps = sweeps
        self.substeps = substeps
        self.cutoff = cutoff
        self.event_limit = event_limit
        self.overflow = False
        self.events = List[ContactEvent]()
        self.pruning = True
        self.warm_start = True
        self.warm_joints = True
        self.allow_sleep = False
        self.sweep_disks = False
        self.stale_commands = 0
        self.breaks = 0
        self.residual = 0
        self.peak_depth = 0
        self.matched = 0
        self.tested_pairs = 0
        self.row_visits = 0
        self.profile = False
        self.times = StepTimes(0, 0, 0, 0, 0)
        self._last_dt = dt
        self._last_gravity = gravity
        self._bodies = List[Body2D]()
        self._angles = List[Float64]()
        self._fixtures = List[_Fixture]()
        self._joints = List[_Joint]()
        self._commands = List[_Command]()
        self._cache = List[_Contact]()

    def add(
        mut self, body: Body2D, shape: Shape2D, angle: Float64 = 0.0,
        friction: Float64 = 0.5, restitution: Float64 = 0.0, material: Int = 0,
    ) raises -> BodyID:
        body._check()
        shape._check()
        _check_restitution(restitution)
        if not (isfinite(angle) and isfinite(friction) and friction >= 0):
            raise Error("invalid angle or friction")
        if shape.kind == Shape2D.PLANE and _dynamic(body):
            raise Error("plane must have locked mass and inertia")
        var f = _Fixture(shape, friction, restitution, material, 1, True, 0, False, False)
        for i in range(len(self._fixtures)):
            if not self._fixtures[i].active:
                f.generation = self._fixtures[i].generation + 1
                self._fixtures[i] = f
                self._bodies[i] = body
                self._angles[i] = angle
                return BodyID(i, f.generation)
        self._fixtures.append(f)
        self._bodies.append(body)
        self._angles.append(angle)
        return BodyID(len(self._fixtures) - 1, f.generation)

    def _index(self, handle: BodyID) raises -> Int:
        var i = handle.slot
        if (
            i < 0 or i >= len(self._fixtures) or not self._fixtures[i].active
            or self._fixtures[i].generation != handle.generation
        ):
            raise Error("stale body handle")
        return i

    def _joint_index(self, handle: JointID) raises -> Int:
        var i = handle.slot
        if (
            i < 0 or i >= len(self._joints) or not self._joints[i].active
            or self._joints[i].generation != handle.generation
        ):
            raise Error("stale joint handle")
        return i

    def body(self, handle: BodyID) raises -> Body2D:
        return self._bodies[self._index(handle)]

    def angle(self, handle: BodyID) raises -> Float64:
        return self._angles[self._index(handle)]

    def sleeping(self, handle: BodyID) raises -> Bool:
        return self._fixtures[self._index(handle)].sleeping

    def _wake(mut self, i: Int):
        self._fixtures[i].quiet = 0
        self._fixtures[i].sleeping = False

    def remove(mut self, handle: BodyID) raises:
        var i = self._index(handle)
        var keep = List[_Contact]()
        for c in self._cache.copy():
            if c.a == i or c.b == i:
                self._emit(c, ContactEvent.END, 0, 0, ContactEvent.PERSISTENT)
                self._wake(c.b if c.a == i else c.a)
            else:
                keep.append(c)
        self._cache = keep^
        for j in range(len(self._joints)):
            var slot = self._joints[j]
            if slot.active and (slot.joint.a == i or slot.joint.b == i):
                self._detach(j)
        self._fixtures[i].active = False

    def _attach(mut self, joint: Joint2D) raises -> JointID:
        if joint.a == joint.b:
            raise Error("joint requires distinct bodies")
        self._wake(joint.a)
        self._wake(joint.b)
        var slot = _Joint(joint, 1, True, Vec2(0, 0), 0, Vec2(0, 0), 0)
        for i in range(len(self._joints)):
            if not self._joints[i].active:
                slot.generation = self._joints[i].generation + 1
                self._joints[i] = slot
                return JointID(i, slot.generation)
        self._joints.append(slot)
        return JointID(len(self._joints) - 1, 1)

    def distance(mut self, a: BodyID, b: BodyID, length: Float64) raises -> JointID:
        return self._attach(Joint2D.distance(self._index(a), self._index(b), length))

    def hinge(
        mut self, a: BodyID, b: BodyID, anchor: Vec2,
        lower: Float64 = -inf[DType.float64](), upper: Float64 = inf[DType.float64](),
        motor_speed: Float64 = 0.0, max_torque: Float64 = 0.0,
    ) raises -> JointID:
        var i = self._index(a)
        var j = self._index(b)
        return self._attach(Joint2D.hinge(
            i, j, rotate(anchor - self._bodies[i].position, -self._angles[i]),
            rotate(anchor - self._bodies[j].position, -self._angles[j]),
            lower, upper, motor_speed, max_torque,
        ))

    def _detach(mut self, i: Int):
        self._wake(self._joints[i].joint.a)
        self._wake(self._joints[i].joint.b)
        self._joints[i].active = False

    def detach(mut self, joint: JointID) raises:
        self._detach(self._joint_index(joint))

    def load(self, joint: JointID) raises -> Vec2:
        """Average reaction on B over the last tick, excluding drift correction."""
        return self._joints[self._joint_index(joint)].impulse * (1 / self._last_dt)

    def torque(self, joint: JointID) raises -> Float64:
        return self._joints[self._joint_index(joint)].angular_impulse / self._last_dt

    def anchor_error(self, joint: JointID) raises -> Float64:
        var j = self._joints[self._joint_index(joint)].joint
        var d = self._bodies[j.b].position - self._bodies[j.a].position
        d = d + (rotate(j.local_b, self._angles[j.b]) - rotate(j.local_a, self._angles[j.a]))
        return abs(hypot(d.x, d.y) - j.length)

    def queue_break(mut self, joint: JointID) raises:
        _ = self._joint_index(joint)
        self._commands.append(_Command(
            _Command.BREAK, joint.slot, joint.generation, Vec2(0, 0), self.tick, self.tick + 1,
        ))

    def impulse(mut self, body: BodyID, value: Vec2, tick: Int) raises:
        self._queue(body, value, tick, 1, _Command.IMPULSE)

    def force(mut self, body: BodyID, value: Vec2, tick: Int, duration: Int) raises:
        self._queue(body, value, tick, duration, _Command.FORCE)

    def _queue(mut self, body: BodyID, value: Vec2, tick: Int, duration: Int, kind: Int) raises:
        _ = self._index(body)
        if tick < self.tick or duration <= 0 or not value._finite():
            raise Error("invalid command time, duration or vector")
        self._commands.append(_Command(
            kind, body.slot, body.generation, value, tick, tick + duration,
        ))

    def _consume(mut self) -> List[Vec2]:
        var forces = List[Vec2](length=len(self._bodies), fill=Vec2(0, 0))
        var future = List[_Command]()
        for cmd in self._commands:
            if cmd.start > self.tick:
                future.append(cmd)
                continue
            var i = cmd.slot
            if cmd.kind == _Command.BREAK:
                if self._joints[i].active and self._joints[i].generation == cmd.generation:
                    self._detach(i)
                    self.breaks += 1
                else:
                    self.stale_commands += 1
                continue
            if not self._fixtures[i].active or self._fixtures[i].generation != cmd.generation:
                self.stale_commands += 1
                continue
            self._wake(i)
            if cmd.kind == _Command.IMPULSE:
                var body = self._bodies[i]
                self._bodies[i].velocity = body.velocity + cmd.vector * body.inverse_mass
            else:
                forces[i] = forces[i] + cmd.vector
            if cmd.stop > self.tick + 1:
                future.append(cmd)
        self._commands = future^
        return forces^

    def _emit(
        mut self, c: _Contact, kind: Int, sub: Int, after: Float64, reason: Int,
        coupled: Bool = False, residual: Float64 = 0.0,
    ):
        if len(self.events) >= self.event_limit:
            self.overflow = True
            return
        var a = self._fixtures[c.a]
        var b = self._fixtures[c.b]
        self.events.append(ContactEvent(
            kind, self.run, self.tick, sub, BodyID(c.a, a.generation), BodyID(c.b, b.generation),
            a.material, b.material, c.hit.feature, c.hit.normal, c.local_a, c.local_b,
            0.0 if kind == ContactEvent.END else c.incoming, after, self.cutoff,
            0.0 if kind == ContactEvent.END else c.impulse, reason,
            kind != ContactEvent.END and c.fresh, c.friction, coupled, residual,
        ))

    def _linked(self, i: Int, j: Int) -> Bool:
        for idx in range(len(self._joints)):
            var slot = self._joints[idx]
            if slot.active and (
                (slot.joint.a == i and slot.joint.b == j)
                or (slot.joint.a == j and slot.joint.b == i)
            ):
                return True
        return False

    def _interior_face(self, i: Int, other: Int, normal: Vec2) raises -> Bool:
        # A clipped corner can select a buried side at a tile seam. Only
        # suppress that side if another collidable tile spans all of it.
        if (
            self._fixtures[i].shape.kind != Shape2D.BOX
            or _dynamic(self._bodies[i]) or self._moving_support(i)
        ):
            return False
        for j in range(len(self._fixtures)):
            var f = self._fixtures[j]
            if (
                i == j or not f.active or f.shape.kind != Shape2D.BOX
                or _dynamic(self._bodies[j]) or self._moving_support(j)
                or self._linked(j, other)
            ):
                continue
            if _covered_face(
                self._bodies[i], self._fixtures[i].shape, self._angles[i],
                self._bodies[j], f.shape, self._angles[j], normal,
            ):
                return True
        return False

    def _detect(mut self, sub: Int) raises -> List[_Contact]:
        var start = StepTimes.mark(self.profile)
        var result = List[_Contact]()
        var kept = List[Bool](length=len(self._cache), fill=False)
        for i in range(len(self._fixtures)):
            var a = self._fixtures[i]
            if not a.active:
                continue
            for j in range(i + 1, len(self._fixtures)):
                var b = self._fixtures[j]
                if not b.active or self._linked(i, j):
                    continue
                var first = self._bodies[i]
                var second = self._bodies[j]
                if not (_dynamic(first) or _dynamic(second)):
                    continue
                var aa = self._angles[i]
                var ab = self._angles[j]
                if self.pruning and not may_overlap(first, a.shape, aa, second, b.shape, ab):
                    continue
                self.tested_pairs += 1
                self.times.broad += StepTimes.mark(self.profile) - start
                start = StepTimes.mark(self.profile)
                var hits = contacts(first, a.shape, aa, second, b.shape, ab)
                for hit in hits:
                    if a.shape.kind == Shape2D.BOX and b.shape.kind == Shape2D.BOX and (
                        self._interior_face(i, j, hit.normal)
                        or self._interior_face(j, i, hit.normal * -1)
                    ):
                        continue
                    var local_a = rotate(hit.point - first.position, -aa)
                    var local_b = rotate(hit.point - second.position, -ab)
                    var mu = sqrt(a.friction) * sqrt(b.friction)
                    var c = _Contact(i, j, hit, local_a, local_b, 0, 0, -1, 0, True, mu)
                    self.peak_depth = max(self.peak_depth, hit.depth)
                    for k in range(len(self._cache)):
                        var old = self._cache[k]
                        if old.a != i or old.b != j or old.hit.feature != hit.feature:
                            continue
                        kept[k] = True
                        c.fresh = False
                        var da = local_a - old.local_a
                        var db = local_b - old.local_b
                        if (
                            self.warm_start and old.hit.normal.dot(hit.normal) > 0.99
                            and da.dot(da) + db.dot(db) < 0.01
                        ):
                            c.impulse = old.impulse
                            c.tangent = old.tangent
                            self.matched += 1
                        break
                    result.append(c)
                self.times.narrow += StepTimes.mark(self.profile) - start
                start = StepTimes.mark(self.profile)
        self.times.broad += StepTimes.mark(self.profile) - start
        for k in range(len(self._cache)):
            if not kept[k]:
                var lost = self._cache[k]
                self._emit(lost, ContactEvent.END, sub, 0, ContactEvent.PERSISTENT)
                self._wake(lost.a)
                self._wake(lost.b)
        return result^

    def _moving_support(self, i: Int) -> Bool:
        var b = self._bodies[i]
        return not _dynamic(b) and (
            b.velocity.x != 0 or b.velocity.y != 0 or b.angular_velocity != 0
        )

    def _connect(mut self, i: Int, j: Int) -> Bool:
        # Static supports must not couple otherwise independent sleepers.
        if not _dynamic(self._bodies[i]) or not _dynamic(self._bodies[j]):
            return False
        var earlier = min(self._fixtures[i].quiet, self._fixtures[j].quiet)
        var changed = self._fixtures[i].quiet != self._fixtures[j].quiet
        self._fixtures[i].quiet = earlier
        self._fixtures[j].quiet = earlier
        return changed

    def _islands(mut self, pairs: List[_Contact]):
        for _ in range(len(self._fixtures)):
            var changed = False
            for c in pairs:
                if self._connect(c.a, c.b):
                    changed = True
            for idx in range(len(self._joints)):
                var slot = self._joints[idx]
                if slot.active and self._connect(slot.joint.a, slot.joint.b):
                    changed = True
            if not changed:
                break
        for i in range(len(self._fixtures)):
            var f = self._fixtures[i]
            if f.active and _dynamic(self._bodies[i]):
                self._fixtures[i].sleeping = self.allow_sleep and f.quiet >= 0.5

    def _awake(self, i: Int) -> Bool:
        return _dynamic(self._bodies[i]) and not self._fixtures[i].sleeping

    def _normal(self, c: _Contact) raises -> ImpulseRow:
        var a = self._fixtures[c.a]
        var b = self._fixtures[c.b]
        var row = ImpulseRow.contact(
            self._bodies, c.a, c.b, c.hit.point, c.hit.normal, max(a.bounce, b.bounce),
        )
        if a.shape.kind == Shape2D.DISK:
            row.arm_a = 0
        if b.shape.kind == Shape2D.DISK:
            row.arm_b = 0
        return row

    def _substep(mut self, h: Float64, sub: Int, forces: List[Vec2]) raises:
        var pairs = self._detect(sub)
        var mark = StepTimes.mark(self.profile)
        var degree = List[Int](length=len(self._bodies), fill=0)
        for c in pairs:
            degree[c.a] += 1
            degree[c.b] += 1
            if c.fresh or self._moving_support(c.a) or self._moving_support(c.b):
                self._wake(c.a)
                self._wake(c.b)
        for idx in range(len(self._joints)):
            var slot = self._joints[idx]
            if slot.active:
                degree[slot.joint.a] += 1
                degree[slot.joint.b] += 1
                if (
                    slot.joint.max_torque > 0 or self._moving_support(slot.joint.a)
                    or self._moving_support(slot.joint.b)
                ):
                    self._wake(slot.joint.a)
                    self._wake(slot.joint.b)
        self._islands(pairs)
        var bias = self._bodies.copy()
        for i in range(len(self._bodies)):
            var b = self._bodies[i]
            bias[i].velocity = Vec2(0, 0)
            bias[i].angular_velocity = 0
            if self._fixtures[i].active and self._awake(i) and b.inverse_mass > 0:
                var acceleration = self.gravity + forces[i] * b.inverse_mass
                self._bodies[i].velocity = b.velocity + acceleration * h

        var rows = List[ImpulseRow]()
        var correction = List[ImpulseRow]()
        var seeds = List[RowSeed]()
        var blocks = List[Int]()
        var bias_blocks = List[Int]()
        for k in range(len(pairs)):
            var c = pairs[k]
            if not (self._awake(c.a) or self._awake(c.b)):
                continue
            var normal = self._normal(c)
            c.incoming = normal.speed(self._bodies[c.a], self._bodies[c.b])
            # Solve a two-point support jointly when a dynamic body also
            # carries another contact or joint. Preserve the scalar friction
            # order for an isolated pair (e.g. a box resting on a slope).
            if k and (
                (degree[c.a] > 2 and _dynamic(self._bodies[c.a]))
                or (degree[c.b] > 2 and _dynamic(self._bodies[c.b]))
            ):
                var prev = pairs[k - 1]
                if prev.a == c.a and prev.b == c.b and prev.index >= 0:
                    blocks.append(prev.index)
                    bias_blocks.append(len(correction) - 1)
            c.index = len(rows)
            pairs[k] = c
            rows.append(normal)
            seeds.append(RowSeed(c.impulse, -1, 0))
            if c.friction > 0:
                var tangent = Vec2(-normal.axis.y, normal.axis.x)
                var slide = ImpulseRow.contact(self._bodies, c.a, c.b, c.hit.point, tangent)
                slide.lower = -inf[DType.float64]()
                rows.append(slide)
                seeds.append(RowSeed(c.tangent, c.index, c.friction))
            normal.restitution = 0
            normal.target_speed = min(2.0, 0.25 * max(0.0, c.hit.depth - 0.001) / h)
            correction.append(normal)

        var starts = List[Int]()
        for idx in range(len(self._joints)):
            var slot = self._joints[idx]
            starts.append(len(rows))
            var j = slot.joint
            if slot.active and (self._awake(j.a) or self._awake(j.b)):
                j.append_rows(self._bodies, self._angles, h, rows, correction)
        starts.append(len(rows))
        for k in range(len(self._joints)):
            var slot = self._joints[k]
            for r in range(starts[k], starts[k + 1]):
                # Project the last substep's linear impulse onto today's
                # distance axis. Hinges, motors and stops start at zero.
                var seed: Float64 = 0
                if self.warm_joints and not slot.joint.is_hinge and slot.seed_dt == h:
                    seed = slot.seed.dot(rows[r].axis)
                seeds.append(RowSeed(seed, -1, 0))
        self.times.prepare += StepTimes.mark(self.profile) - mark
        mark = StepTimes.mark(self.profile)
        var solution = _solve_blocks(self._bodies, rows, seeds, self.sweeps, self.cutoff, blocks)
        _ = _solve_blocks(bias, correction, List[RowSeed](), self.sweeps, 0, bias_blocks)
        self.times.solve += StepTimes.mark(self.profile) - mark
        self.residual = max(self.residual, solution.residual)
        self.row_visits += len(rows) * self.sweeps
        for k in range(len(self._joints)):
            var slot = self._joints[k]
            slot.seed = Vec2(0, 0)
            slot.seed_dt = h
            for r in range(starts[k], starts[k + 1]):
                var impulse = solution.totals[r]
                slot.seed = slot.seed + rows[r].axis * impulse
                slot.impulse = slot.impulse + rows[r].axis * impulse
                if rows[r].axis.dot(rows[r].axis) == 0:
                    slot.angular_impulse += impulse
            self._joints[k] = slot
        for k in range(len(pairs)):
            var c = pairs[k]
            if c.index < 0:
                continue
            c.impulse = solution.totals[c.index]
            if c.friction > 0:
                c.tangent = solution.totals[c.index + 1]
            var after = rows[c.index].speed(self._bodies[c.a], self._bodies[c.b])
            var coupled = (
                (degree[c.a] > 1 and _dynamic(self._bodies[c.a]))
                or (degree[c.b] > 1 and _dynamic(self._bodies[c.b]))
            )
            var reason = ContactEvent.ELIGIBLE
            if not c.fresh:
                reason = ContactEvent.PERSISTENT
            elif c.incoming >= -self.cutoff:
                reason = ContactEvent.BELOW_CUTOFF
            elif c.friction > 0:
                reason = ContactEvent.FRICTION
            elif coupled:
                reason = ContactEvent.COUPLED
            if c.fresh:
                self._emit(c, ContactEvent.BEGIN, sub, after, reason, coupled, solution.residual)
            if c.incoming < 0 and c.impulse > 0 and (c.fresh or c.incoming < -self.cutoff):
                self._emit(c, ContactEvent.IMPACT, sub, after, reason, coupled, solution.residual)
            pairs[k] = c
        self._cache = pairs^
        mark = StepTimes.mark(self.profile)
        for i in range(len(self._bodies)):
            if not self._fixtures[i].active or self._fixtures[i].sleeping:
                continue
            var b = self._bodies[i]
            if self.allow_sleep:
                # A split impulse changes the pose even at zero kinetic energy.
                self._fixtures[i].quiet_this_tick = (
                    (sub == 0 or self._fixtures[i].quiet_this_tick)
                    and _quiet(b) and _quiet(bias[i])
                )
            if self.sweep_disks and self._fixtures[i].shape.kind == Shape2D.DISK and _dynamic(b):
                # Sweep the same path we integrate. Adding correction after
                # landing can leave the disk just short of a wall every tick.
                var path = b
                path.velocity = b.velocity + bias[i].velocity
                b.position = b.position + path.velocity * self._travel(i, path, h)
            else:
                b.position = b.position + b.velocity * h + bias[i].velocity * h
            self._angles[i] += (b.angular_velocity + bias[i].angular_velocity) * h
            b._check()
            if not isfinite(self._angles[i]):
                raise Error("nonfinite angle")
            self._bodies[i] = b
        self.times.integrate += StepTimes.mark(self.profile) - mark

    def _travel(self, i: Int, path: Body2D, dt: Float64) raises -> Float64:
        # Clamp to the first static wall. The next substep processes the
        # impact normally. This deliberately drops remaining flight time.
        var travel = dt
        for j in range(len(self._fixtures)):
            var wall = self._bodies[j]
            var f = self._fixtures[j]
            if (
                not f.active or _dynamic(wall) or f.shape.kind == Shape2D.DISK
                or wall.velocity.x != 0 or wall.velocity.y != 0 or wall.angular_velocity != 0
                or self._linked(i, j)
            ):
                continue
            var toi = _disk_travel(
                path, self._fixtures[i].shape, wall, f.shape, self._angles[j], travel,
            )
            if toi == 0:
                # Coupled contacts can still be closing after a finite
                # number of sweeps. Allow tangential and separating motion.
                var hits = contacts(path, self._fixtures[i].shape, 0, wall, f.shape, self._angles[j])
                var speed = max(abs(path.velocity.x), abs(path.velocity.y))
                if len(hits) == 0 or path.velocity.dot(hits[0].normal) > 2e-15 * speed:
                    return 0
            else:
                travel = min(travel, toi)
        return travel

    def step(mut self) raises:
        """Consume commands for tick, publish the result, then increment tick."""
        if not (
            self.sweeps > 0 and self.substeps > 0 and self.event_limit >= 0
            and isfinite(self.dt) and self.dt > 0 and self.gravity._finite()
            and isfinite(self.cutoff) and self.cutoff >= 0
        ):
            raise Error("invalid world step settings")
        var h = self.dt / Float64(self.substeps)
        if h == 0:
            raise Error("substep duration underflow")
        for k in range(len(self._joints)):
            self._joints[k].impulse = Vec2(0, 0)
            self._joints[k].angular_impulse = 0
        self.residual = 0
        self.peak_depth = 0
        self.matched = 0
        self.tested_pairs = 0
        self.row_visits = 0
        self.times = StepTimes(0, 0, 0, 0, 0)
        if (
            not self.allow_sleep or self.gravity.x != self._last_gravity.x
            or self.gravity.y != self._last_gravity.y
        ):
            for i in range(len(self._fixtures)):
                if self._fixtures[i].quiet != 0:
                    self._wake(i)
        self._last_gravity = self.gravity
        var forces = self._consume()
        for sub in range(self.substeps):
            self._substep(h, sub, forces)
        if self.allow_sleep:
            for i in range(len(self._bodies)):
                var body = self._bodies[i]
                if not self._fixtures[i].active or not _dynamic(body):
                    continue
                if self._fixtures[i].quiet_this_tick:
                    self._fixtures[i].quiet += self.dt
                else:
                    self._wake(i)
            # A load-bearing joint must keep solving so the next tick's
            # support measurement cannot silently turn into zero.
            for j in range(len(self._joints)):
                var slot = self._joints[j]
                if slot.active and (
                    slot.impulse.x != 0 or slot.impulse.y != 0 or slot.angular_impulse != 0
                ):
                    self._wake(slot.joint.a)
                    self._wake(slot.joint.b)
            self._islands(self._cache.copy())
            for i in range(len(self._bodies)):
                if self._fixtures[i].sleeping:
                    self._bodies[i].velocity = Vec2(0, 0)
                    self._bodies[i].angular_velocity = 0
        self._last_dt = self.dt
        self.tick += 1


    def calibration(self, first: Int, second: Int) raises -> ImpactSamples:
        """Select one unordered material pair. Never fit a truncated log."""
        if self.overflow:
            raise Error("incomplete impact log due to overflow")
        var sample = ImpactSamples()
        for e in self.events:
            if e.kind != ContactEvent.IMPACT:
                continue
            if not (
                (e.material_a == first and e.material_b == second)
                or (e.material_a == second and e.material_b == first)
            ):
                sample.other_material += 1
            elif e.reason != ContactEvent.ELIGIBLE:
                sample.rejected[e.reason] += 1
            else:
                sample.approaches.append(-e.before)
                sample.rebounds.append(e.after)
        return sample^


struct ImpactSamples:
    var approaches: List[Float64]
    var rebounds: List[Float64]
    var rejected: List[Int]
    var other_material: Int

    def __init__(out self):
        self.approaches = List[Float64]()
        self.rebounds = List[Float64]()
        self.rejected = List[Int](length=ContactEvent.COUPLED + 1, fill=0)
        self.other_material = 0


struct TickClock:
    """Keep fractional display time. Call step once per returned tick."""

    var dt: Float64
    var fraction: Float64

    def __init__(out self, dt: Float64) raises:
        if not isfinite(dt) or dt <= 0:
            raise Error("expected a finite positive clock interval")
        self.dt = dt
        self.fraction = 0

    def due(mut self, elapsed: Float64) raises -> Int:
        var ticks = self.fraction + elapsed / self.dt
        if not isfinite(ticks) or elapsed < 0 or ticks > 1e12:
            raise Error("invalid elapsed display time")
        var count = Int(ticks)
        self.fraction = ticks - Float64(count)
        if self.fraction >= 1 - 1e-12:
            count += 1
            self.fraction = 0
        return count
