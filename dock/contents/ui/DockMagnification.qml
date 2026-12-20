pragma ComponentBehavior: Bound

import QtQuick
import "MagnificationLayout.js" as Layout

Item {
    id: motion

    property real pointer: 0
    property bool active: false
    property real response: 50
    property real damping: 1
    property bool automatic: true
    property bool animationsEnabled: true

    // One sample supplies both the window layout and its rendered icons.
    property point sample: Qt.point(0, 0)
    property real strengthVelocity: 0
    property bool strengthSettled: true
    property real pointerGrace: 0
    property real previousPointer: 0
    property int previousDirection: 0
    property bool pointerMovesConsistently: false
    readonly property bool moving: !strengthSettled || (active && sample.x !== pointer)

    // Keep the frame clock warm between pointer events, then idle on a hold.
    readonly property bool sampling: moving || (active && pointerGrace > 0)
    onPointerChanged: {
        const direction = Math.sign(pointer - previousPointer);
        previousPointer = pointer;
        if (!active)
            return;
        if (!animationsEnabled) {
            settleImmediately();
            return;
        }
        pointerMovesConsistently = pointerGrace > 0 && direction === previousDirection;
        previousDirection = direction;
        pointerGrace = 0.064;
    }

    onAnimationsEnabledChanged: {
        if (!animationsEnabled)
            settleImmediately();
    }

    onActiveChanged: {
        previousDirection = 0;
        pointerMovesConsistently = false;
        if (!animationsEnabled) {
            settleImmediately();
            return;
        }
        strengthSettled = false;
        if (active && sample.y <= 0)
            sample = Qt.point(pointer, 0);
    }

    function settleImmediately() {
        sample = Qt.point(active ? pointer : sample.x, active ? 1 : 0);
        strengthVelocity = 0;
        strengthSettled = true;
        pointerGrace = 0;
    }

    function advance(frameSeconds) {
        const elapsed = Math.min(Math.max(frameSeconds, 0), 0.1);
        const pointerWasQuiet = pointerGrace === 0;
        if (!pointerWasQuiet && elapsed > 0)
            pointerGrace = Math.max(0, pointerGrace - elapsed);
        // Suppress tiny reversals while following slow, intentional movement.
        // When the pointer stops, settle exactly at its final position.
        let center = sample.x;
        const delta = pointer - center;
        if (active && elapsed > 0
                && (pointerWasQuiet || pointerMovesConsistently || Math.abs(delta) >= 0.5)) {
            const remaining = delta * Math.exp(-elapsed / 0.008);
            center = Math.abs(remaining) < 0.025 ? pointer : pointer - remaining;
        }
        if (elapsed <= 0 || strengthSettled) {
            if (center !== sample.x)
                sample = Qt.point(center, sample.y);
            return;
        }

        const targetStrength = active ? 1 : 0;
        // The non-overshooting profile takes 117 ms at response 58.
        // Recover the current phase on reversal so the shelf never jumps.
        if (damping >= 1) {
            const phase = Math.acos(1 - 2 * Math.max(0, Math.min(1, sample.y))) / Math.PI;
            const deltaPhase = elapsed * response / 6.8;
            const progress = active ? Math.min(1, phase + deltaPhase) : Math.max(0, phase - deltaPhase);
            strengthSettled = progress === targetStrength;
            strengthVelocity = 0;
            sample = Qt.point(center, strengthSettled ? targetStrength : (1 - Math.cos(Math.PI * progress)) / 2);
            return;
        }
        const rate = response * (active ? 0.68 : 0.88);
        const next = Layout.stepSpring(sample.y, strengthVelocity, targetStrength,
            elapsed, rate, damping, 0.0005);

        sample = Qt.point(center, next.position);
        strengthVelocity = next.velocity;
        strengthSettled = next.settled;
    }

    FrameAnimation {
        running: motion.animationsEnabled && motion.automatic && motion.sampling
        onTriggered: motion.advance(frameTime)
    }
}
