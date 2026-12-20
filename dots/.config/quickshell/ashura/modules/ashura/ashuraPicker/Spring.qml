import QtQuick

// A critically damped spring: `value` follows `target` with no overshoot and no jolt
// when the target moves again (the speed carries on), and settles in about `duration`
// seconds however far it has to go. This is what skwd-wall v2's camera does
// (Spring in src/frontend/animation, MIT, github.com/liixini/skwd-wall; omega = 6.64 / duration,
// integrated in 1/240 s steps); a first-order ease or a speed limit cannot do both.
QtObject {
    id: s
    property real target: 0
    property real value: 0
    property real velocity: 0
    property real duration: 0.36        // seconds to settle
    property real zeta: 1.0             // 1 = critical; lower overshoots a little
    readonly property real omega: 6.64 / Math.max(0.05, duration)
    readonly property bool moving: Math.abs(value - target) > 0.0008 || Math.abs(velocity) > 0.008

    function snap(v) { target = v; value = v; velocity = 0; }

    function step(dt) {
        let rem = Math.min(dt, 0.05);
        const h = 1 / 240, k = omega * omega, c = 2 * zeta * omega;
        while (rem > 0) {
            const d = Math.min(rem, h);
            velocity += (-k * (value - target) - c * velocity) * d;
            value += velocity * d;
            rem -= d;
        }
        if (!moving) { value = target; velocity = 0; }
    }

    property FrameAnimation _frames: FrameAnimation {
        running: s.moving
        onTriggered: s.step(frameTime)
    }
}
