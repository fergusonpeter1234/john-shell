import QtQuick
import QtQuick.Layouts

// Scaled morphing brightness slider panel (left-click brightness widget to open, scroll to adjust).
Item {
    id: root

    property int level: 50
    property bool available: true
    property real uiScale: 1.0

    signal levelChangedByUser(int pct)
    signal dismissed()

    implicitWidth: Math.round(280 * uiScale)
    implicitHeight: col.implicitHeight + Math.round(28 * uiScale)

    function reset() { root.forceActiveFocus() }
    Keys.onEscapePressed: dismissed()

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Math.round(14 * root.uiScale)
        spacing: Math.round(10 * root.uiScale)

        RowLayout {
            Layout.fillWidth: true
            spacing: Math.round(10 * root.uiScale)

            Rectangle {
                width: Math.round(30 * root.uiScale)
                height: Math.round(30 * root.uiScale)
                radius: Math.round(8 * root.uiScale)
                color: Qt.rgba(Qt.color(Theme.colors.accent ?? "#89b4fa").r, Qt.color(Theme.colors.accent ?? "#89b4fa").g, Qt.color(Theme.colors.accent ?? "#89b4fa").b, 0.2)

                Text {
                    anchors.centerIn: parent
                    text: "\uF185"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(13 * root.uiScale)
                    color: Theme.colors.accent
                }
            }

            // Interactive brightness slider
            Item {
                id: slider
                Layout.fillWidth: true
                height: Math.round(22 * root.uiScale)
                enabled: root.available
                opacity: root.available ? 1.0 : 0.42
                readonly property real frac: Math.max(0, Math.min(1, root.level / 100))

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: Math.round(6 * root.uiScale)
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.16)

                    Rectangle {
                        width: parent.width * slider.frac
                        height: parent.height
                        radius: parent.radius
                        color: Theme.colors.accent
                        Behavior on width { enabled: !dragArea.pressed; NumberAnimation { duration: 100 } }
                    }
                }

                Rectangle {
                    width: Math.round(14 * root.uiScale)
                    height: width
                    radius: width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(parent.width - width, parent.width * slider.frac - width / 2))
                    color: Theme.colors.fg
                    scale: dragArea.pressed ? 1.18 : 1.0
                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    id: dragArea
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    function apply(mx) {
                        const pct = Math.max(5, Math.min(100, Math.round((mx / Math.max(1, width)) * 100)))
                        root.levelChangedByUser(pct)
                    }
                    onPressed: m => apply(m.x)
                    onPositionChanged: m => { if (pressed) apply(m.x) }
                }
            }

            Text {
                Layout.preferredWidth: Math.round(38 * root.uiScale)
                horizontalAlignment: Text.AlignRight
                text: root.available ? (root.level + "%") : "N/A"
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * root.uiScale)
                font.weight: Font.DemiBold
                color: Theme.colors.fg
            }
        }
    }
}
