import QtQuick

// Critically-damped / slightly underdamped spring animation (same feel as gentoolarp-shell).
Item {
    id: root

    property real target: 0
    property real value: 0
    property real velocity: 0
    property real omega: 18
    property real zeta: 0.9

    readonly property bool settled: Math.abs(target - value) < 0.0005 && Math.abs(velocity) < 0.0005

    function snap() {
        value = target
        velocity = 0
    }

    onTargetChanged: {
        if (!frame.running && !settled) frame.start()
    }

    FrameAnimation {
        id: frame
        running: !root.settled
        onTriggered: {
            const dt = Math.min(frameTime, 0.05)
            const x = root.value - root.target
            const accel = -root.omega * root.omega * x - 2 * root.zeta * root.omega * root.velocity
            root.velocity += accel * dt
            root.value += root.velocity * dt
            if (Math.abs(root.target - root.value) < 0.0005 && Math.abs(root.velocity) < 0.0005) {
                root.value = root.target
                root.velocity = 0
                frame.stop()
            }
        }
    }
}
