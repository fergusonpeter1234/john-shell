import QtQuick
import QtQuick.Layouts

// Morphing CPU (and optional RAM) panel opened by clicking the cat or RAM widget on the bar.
Item {
    id: root

    property real cpu: 0
    property real memUsedGb: 0
    property int memPct: 0
    property bool showRam: false
    property real uiScale: 1.0

    signal dismissed()

    readonly property color tint: cpu > 80 ? Theme.colors.crit : cpu > 50 ? Theme.colors.warn : Theme.colors.accent
    readonly property color ramTint: memPct > 85 ? Theme.colors.crit : memPct > 65 ? Theme.colors.warn : Theme.colors.accent

    implicitWidth: Math.round(256 * uiScale)
    implicitHeight: col.implicitHeight + Math.round(32 * uiScale)

    function reset() { root.forceActiveFocus() }
    Keys.onEscapePressed: dismissed()

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Math.round(16 * root.uiScale)
        spacing: Math.round(10 * root.uiScale)

        RowLayout {
            Layout.fillWidth: true
            spacing: Math.round(12 * root.uiScale)

            CpuCat {
                cpu: root.cpu
                catSize: Math.round(38 * root.uiScale)
                tint: root.tint
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: Math.round(root.cpu) + "%"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(24 * root.uiScale)
                    font.weight: Font.DemiBold
                    color: Theme.colors.fg
                }

                Text {
                    text: "CPU · " + (root.cpu < 10 ? "idle" : root.cpu < 40 ? "walking" : "running")
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(11 * root.uiScale)
                    color: Theme.colors.muted
                }
            }
        }

        // CPU usage bar
        Rectangle {
            Layout.fillWidth: true
            height: Math.round(6 * root.uiScale)
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.14)

            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, root.cpu / 100))
                height: parent.height
                radius: parent.radius
                color: root.tint
                Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 250 } }
            }
        }

        // Optional RAM section (enabled via Bar Customizer -> CPU Cat -> Show RAM)
        Rectangle {
            visible: root.showRam
            Layout.fillWidth: true
            height: 1
            color: Qt.rgba(1, 1, 1, 0.10)
        }

        RowLayout {
            visible: root.showRam
            Layout.fillWidth: true
            spacing: Math.round(8 * root.uiScale)

            Text {
                text: String.fromCodePoint(0xF035B)
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(15 * root.uiScale)
                color: root.ramTint
            }
            Text {
                Layout.fillWidth: true
                text: "RAM · " + root.memUsedGb.toFixed(1) + " GB"
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * root.uiScale)
                font.weight: Font.Medium
                color: Theme.colors.fg
            }
            Text {
                text: root.memPct + "%"
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * root.uiScale)
                font.weight: Font.DemiBold
                color: root.ramTint
            }
        }

        Rectangle {
            visible: root.showRam
            Layout.fillWidth: true
            height: Math.round(6 * root.uiScale)
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.14)

            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, root.memPct / 100))
                height: parent.height
                radius: parent.radius
                color: root.ramTint
                Behavior on width { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 250 } }
            }
        }
    }
}
