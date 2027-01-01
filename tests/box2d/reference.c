// Independent Box2D reference for examples/impacts.mojo and the warm stack
// in examples/dynamics/workloads.mojo. This executable is never linked to Mojj.
#include <box2d/box2d.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

enum { boxes = 10, ticks = 180, rest_ticks = 60, substeps = 4 };
static const float dt = 1.0f / 60.0f;

static void require(int ok, const char *message) {
    if (!ok) {
        fprintf(stderr, "%s\n", message);
        exit(EXIT_FAILURE);
    }
}

static b2WorldId world(float gravity) {
    b2WorldDef def = b2DefaultWorldDef();
    def.gravity = (b2Vec2){0, gravity};
    def.enableSleep = false;
    def.enableContinuous = false;
    def.restitutionThreshold = 0.5f;
    b2WorldId id = b2CreateWorld(&def);
    b2World_EnableWarmStarting(id, true);
    return id;
}

static b2BodyId disk(b2WorldId id, float x, float vx) {
    b2BodyDef def = b2DefaultBodyDef();
    def.type = b2_dynamicBody;
    def.position.x = x;
    def.linearVelocity.x = vx;
    b2BodyId body = b2CreateBody(id, &def);
    b2ShapeDef shape = b2DefaultShapeDef();
    shape.material.friction = 0;
    shape.material.restitution = 0.5f;
    b2Circle circle = {{0, 0}, 1};
    b2CreateCircleShape(body, &shape, &circle);
    b2Body_SetMassData(body, (b2MassData){1, {0, 0}, 0.5f});
    return body;
}

static void impact(int approach) {
    b2WorldId id = world(0);
    b2BodyId a = disk(id, -1, approach * 0.5f);
    b2BodyId b = disk(id, 1, -approach * 0.5f);
    b2World_Step(id, dt, 1);
    b2ContactData contact;
    require(b2Body_GetContactData(a, &contact, 1) == 1 && contact.manifold.pointCount == 1,
            "expected a single disk contact");
    float impulse = contact.manifold.points[0].totalNormalImpulse;
    float left = b2Body_GetLinearVelocity(a).x;
    float right = b2Body_GetLinearVelocity(b).x;
    require(fabsf(left + right) < 1e-6f && fabsf(right + approach * 0.5f - impulse) < 1e-6f,
            "disk momentum or contact impulse mismatch");
    printf("approach %d rebound %.9g impulse %.9g\n", approach, right - left, impulse);
    b2DestroyWorld(id);
}

static b2BodyId box(b2WorldId id, float y, float width, b2BodyType type) {
    b2BodyDef def = b2DefaultBodyDef();
    def.type = type;
    def.position.y = y;
    b2BodyId body = b2CreateBody(id, &def);
    b2ShapeDef shape = b2DefaultShapeDef();
    shape.material.friction = 0.5f;
    shape.material.restitution = 0;
    shape.density = 1;
    shape.enableContactEvents = true;
    b2Polygon polygon = b2MakeBox(width / 2, 0.5f);
    b2CreatePolygonShape(body, &shape, &polygon);
    return body;
}

static void stack(void) {
    b2WorldId id = world(-9.81f);
    box(id, -0.5f, 200, b2_staticBody);
    b2BodyId bodies[boxes];
    for (int i = 0; i < boxes; ++i) {
        bodies[i] = box(id, i + 0.5f, 1, b2_dynamicBody);
        require(fabsf(b2Body_GetMass(bodies[i]) - 1) < 1e-6f &&
                fabsf(b2Body_GetRotationalInertia(bodies[i]) - 1.0f / 6) < 1e-6f,
                "unit square mass or inertia mismatch");
    }

    int begins = 0, ends = 0;
    float depth = 0, speed = 0, spin = 0;
    for (int t = 0; t < ticks; ++t) {
        b2World_Step(id, dt, substeps);
        b2ContactEvents events = b2World_GetContactEvents(id);
        begins += events.beginCount;
        ends += events.endCount;
        for (int i = 0; i < boxes; ++i) {
            b2BodyId body = bodies[i];
            b2Vec2 v = b2Body_GetLinearVelocity(body);
            float omega = b2Body_GetAngularVelocity(body);
            b2Pos p = b2Body_GetPosition(body);
            require(isfinite(v.x) && isfinite(v.y) && isfinite(omega) &&
                    isfinite(p.x) && isfinite(p.y) && fabsf(p.x) < 99,
                    "nonfinite state or floor boundary reached");
            if (t >= ticks - rest_ticks) {
                speed = fmaxf(speed, hypotf(v.x, v.y));
                spin = fmaxf(spin, fabsf(omega));
            }
            // Ten other fixtures at most. Visiting interior pairs twice
            // leaves the maximum unchanged. Events above are counted once.
            b2ContactData contacts[boxes];
            int count = b2Body_GetContactData(body, contacts, boxes);
            for (int j = 0; j < count; ++j) {
                b2Manifold m = contacts[j].manifold;
                for (int k = 0; k < m.pointCount; ++k) {
                    require(isfinite(m.points[k].separation), "nonfinite separation");
                    depth = fmaxf(depth, -m.points[k].separation);
                }
            }
        }
    }
    require(begins >= boxes && ends <= begins, "unexpected stack event counts");
    float top = b2Body_GetPosition(bodies[boxes - 1]).y;
    printf("stack %.9g %.9g %.9g %.9g %d %d\n", depth, speed, spin, top, begins, ends);
    b2DestroyWorld(id);
}

int main(void) {
    for (int u = 1; u <= 3; ++u) {
        impact(u);
    }
    stack();
}
