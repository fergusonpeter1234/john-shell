import QtQuick
import QtQuick.Effects

// Animated running cat widget (dotnetrob/cat port using catwalk2.otf).
Item {
    id: root

    property real cpu: 0
    property int catSize: 18
    property int walkThreshold: 10
    property int runThreshold: 40
    property color tint: Theme.colors.accent

    readonly property string pace: {
        const floor = Math.max(runThreshold, walkThreshold + 1)
        if (cpu < walkThreshold) return "idle"
        if (cpu < floor) return "walking"
        return "running"
    }

    readonly property var runGlyphs: ["b", "c", "d", "e", "f"]
    property int frameIndex: 0
    property real frameElapsed: 0

    readonly property int frameDurationMs: {
        const floor = Math.max(runThreshold, walkThreshold + 1)
        if (cpu < walkThreshold) return 380
        if (cpu < floor) {
            const t = Math.max(0, Math.min(1, (cpu - walkThreshold) / Math.max(floor - walkThreshold, 1)))
            return Math.round(380 - t * 200)
        }
        const t = Math.max(0, Math.min(1, (cpu - floor) / Math.max(100 - floor, 1)))
        return Math.round(160 - t * 105)
    }

    readonly property real bounceLift: {
        if (pace === "idle") return 0
        const progress = Math.max(0, Math.min(1, frameElapsed / Math.max(1, frameDurationMs)))
        const phase = (frameIndex + progress) / runGlyphs.length
        return 0.08 * Math.sin(phase * Math.PI)
    }

    implicitWidth: glyph.implicitWidth + 2
    implicitHeight: catSize

    FontLoader {
        id: catFont
        source: Qt.resolvedUrl("fonts/catwalk2.otf")
    }

    Timer {
        interval: 80
        repeat: true
        running: root.visible && root.pace !== "idle"
        onTriggered: {
            root.frameElapsed += interval
            if (root.frameElapsed >= root.frameDurationMs) {
                root.frameElapsed = 0
                root.frameIndex = (root.frameIndex + 1) % root.runGlyphs.length
            }
        }
    }

    onPaceChanged: if (pace === "idle") { frameIndex = 0; frameElapsed = 0 }

    // Solid blurred halo behind the cat: follows Theme.colors.accent (warn > 50%, crit > 80%)
    Rectangle {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -root.bounceLift * root.catSize
        width: glyph.implicitWidth + 6
        height: root.catSize
        radius: height / 2
        color: root.cpu > 80 ? Theme.colors.crit : root.cpu > 50 ? Theme.colors.warn : Theme.colors.accent
        opacity: root.pace === "idle" ? 0.62 : root.pace === "walking" ? 0.78 : 0.92
        z: -1
        Behavior on opacity { NumberAnimation { duration: 250 } }
        Behavior on color { ColorAnimation { duration: 220 } }
        layer.enabled: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 1.0
            blurMax: root.pace === "running" ? 28 : 22
            autoPaddingEnabled: true
        }
    }

    Text {
        id: glyph
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -root.bounceLift * root.catSize
        text: root.pace === "idle" ? "a" : root.runGlyphs[root.frameIndex]
        font.family: catFont.name
        font.pixelSize: root.catSize
        color: root.tint
        Behavior on color { ColorAnimation { duration: 220 } }
    }
}
