import QtQuick
import QtQuick.Layouts

// Scaled morphing volume slider panel (left-click volume icon to open, right-click to mute).
Item {
    id: root

    property int volume: 0
    property bool muted: false
    property real uiScale: 1.0

    signal volumeChangedByUser(real value)
    signal muteToggled()
    signal dismissed()

    implicitWidth: Math.round(280 * uiScale)
    implicitHeight: col.implicitHeight + Math.round(28 * uiScale)

    function reset() { root.forceActiveFocus() }
    Keys.onEscapePressed: dismissed()

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: Math.round(14 * root.uiScale)
        spacing: Math.round(10 * root.uiScale)

        RowLayout {
            Layout.fillWidth: true
            spacing: Math.round(10 * root.uiScale)

            // Mute button
            Rectangle {
                width: Math.round(30 * root.uiScale)
                height: Math.round(30 * root.uiScale)
                radius: Math.round(8 * root.uiScale)
                color: root.muted
                    ? Qt.rgba(Qt.color(Theme.colors.crit).r, Qt.color(Theme.colors.crit).g, Qt.color(Theme.colors.crit).b, 0.28)
                    : muteMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)

                Text {
                    anchors.centerIn: parent
                    text: root.muted || root.volume === 0 ? "\uF026" : root.volume < 50 ? "\uF027" : "\uF028"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(13 * root.uiScale)
                    color: root.muted ? Theme.colors.crit : Theme.colors.fg
                }

                MouseArea {
                    id: muteMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.muteToggled()
                }
            }

            // Draggable volume slider
            Item {
                id: trackArea
                Layout.fillWidth: true
                height: Math.round(22 * root.uiScale)

                readonly property real frac: Math.max(0, Math.min(1, root.volume / 100))

                function updateFromX(mx) {
                    const f = Math.max(0, Math.min(1, mx / Math.max(1, width)))
                    root.volumeChangedByUser(f)
                }

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: Math.round(6 * root.uiScale)
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.16)

                    Rectangle {
                        width: parent.width * trackArea.frac
                        height: parent.height
                        radius: parent.radius
                        color: root.muted ? Theme.colors.muted : Theme.colors.accent
                        Behavior on color { ColorAnimation { duration: 140 } }
                    }
                }

                Rectangle {
                    id: knob
                    width: Math.round(14 * root.uiScale)
                    height: width
                    radius: width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(parent.width - width, parent.width * trackArea.frac - width / 2))
                    color: root.muted ? Theme.colors.muted : Theme.colors.fg
                    scale: dragArea.pressed ? 1.18 : 1.0
                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    id: dragArea
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onPressed: mouse => trackArea.updateFromX(mouse.x)
                    onPositionChanged: mouse => { if (pressed) trackArea.updateFromX(mouse.x) }
                    onWheel: event => {
                        const step = event.angleDelta.y > 0 ? 0.05 : -0.05
                        root.volumeChangedByUser(Math.max(0, Math.min(1.5, root.volume / 100 + step)))
                    }
                }
            }

            // Percentage readout
            Text {
                Layout.preferredWidth: Math.round(38 * root.uiScale)
                horizontalAlignment: Text.AlignRight
                text: root.volume + "%"
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * root.uiScale)
                font.weight: Font.Medium
                color: root.muted ? Theme.colors.muted : Theme.colors.fg
            }
        }
    }
}
