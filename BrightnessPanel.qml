import QtQuick
import QtQuick.Layouts

// Scaled morphing brightness slider panel with optional embedded Night Light toggle & color temp slider!
Item {
    id: root

    property int level: 50
    property bool available: true
    property bool showNightLight: true
    property bool nightLightOn: false
    property int nightLightTemp: 4000
    property real uiScale: 1.0

    signal levelChangedByUser(int pct)
    signal nightLightToggled()
    signal nightLightTempChanged(int kelvin)
    signal dismissed()

    implicitWidth: Math.round(300 * uiScale)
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

        // ── Brightness Row ──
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
                Layout.preferredWidth: Math.round(42 * root.uiScale)
                horizontalAlignment: Text.AlignRight
                text: root.available ? (root.level + "%") : "N/A"
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * root.uiScale)
                font.weight: Font.DemiBold
                color: Theme.colors.fg
            }
        }

        // ── Optional Embedded Night Light Toggle + Temp Slider ──
        Rectangle {
            visible: root.showNightLight
            Layout.fillWidth: true
            height: 1
            color: Qt.rgba(1, 1, 1, 0.10)
        }

        RowLayout {
            visible: root.showNightLight
            Layout.fillWidth: true
            spacing: Math.round(10 * root.uiScale)
            enabled: Deps.hasNightLight
            opacity: Deps.hasNightLight ? 1.0 : 0.42

            Rectangle {
                width: Math.round(30 * root.uiScale)
                height: Math.round(30 * root.uiScale)
                radius: Math.round(8 * root.uiScale)
                color: root.nightLightOn ? Qt.rgba(1.0, 0.76, 0.32, 0.28) : Qt.rgba(1, 1, 1, 0.08)
                Behavior on color { ColorAnimation { duration: 160 } }

                Text {
                    anchors.centerIn: parent
                    text: "\uF186"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(13 * root.uiScale)
                    color: root.nightLightOn ? Theme.colors.warn : Theme.colors.muted
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.nightLightToggled()
                }
            }

            Item {
                id: tempSlider
                Layout.fillWidth: true
                height: Math.round(22 * root.uiScale)
                readonly property real frac: Math.max(0, Math.min(1, (root.nightLightTemp - 2500) / 4000))

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: Math.round(6 * root.uiScale)
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.16)

                    Rectangle {
                        width: parent.width * tempSlider.frac
                        height: parent.height
                        radius: parent.radius
                        color: root.nightLightOn ? Theme.colors.warn : Theme.colors.muted
                        Behavior on width { enabled: !nlDrag.pressed; NumberAnimation { duration: 100 } }
                    }
                }

                Rectangle {
                    width: Math.round(14 * root.uiScale)
                    height: width
                    radius: width / 2
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(parent.width - width, parent.width * tempSlider.frac - width / 2))
                    color: Theme.colors.fg
                    scale: nlDrag.pressed ? 1.18 : 1.0
                    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    id: nlDrag
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    function apply(mx) {
                        const k = Math.max(2500, Math.min(6500, Math.round((2500 + (mx / Math.max(1, width)) * 4000) / 100) * 100))
                        if (k !== root.nightLightTemp) root.nightLightTempChanged(k)
                    }
                    onPressed: m => apply(m.x)
                    onPositionChanged: m => { if (pressed) apply(m.x) }
                }
            }

            Text {
                Layout.preferredWidth: Math.round(42 * root.uiScale)
                horizontalAlignment: Text.AlignRight
                text: root.nightLightOn ? (Math.round(root.nightLightTemp / 100) / 10).toFixed(1) + "K" : "Off"
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(11 * root.uiScale)
                font.weight: Font.DemiBold
                color: root.nightLightOn ? Theme.colors.warn : Theme.colors.muted
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.nightLightToggled()
                }
            }
        }
    }
}
