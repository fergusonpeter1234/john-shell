import QtQuick
import QtQuick.Layouts

// Morphing CPU panel opened by clicking the cat widget on the bar.
Item {
    id: root

    property real cpu: 0
    property real uiScale: 1.0

    signal dismissed()

    readonly property color tint: cpu > 80 ? Theme.colors.crit : cpu > 50 ? Theme.colors.warn : Theme.colors.accent

    implicitWidth: Math.round(240 * uiScale)
    implicitHeight: col.implicitHeight + Math.round(28 * uiScale)

    function reset() { root.forceActiveFocus() }
    Keys.onEscapePressed: dismissed()

    ColumnLayout {
        id: col
        anchors.fill: parent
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

        // Smooth usage bar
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
    }
}
