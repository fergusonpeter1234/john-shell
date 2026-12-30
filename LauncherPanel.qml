import QtQuick
import QtQuick.Layouts
import Quickshell

// Minimal Arch logo menu: wallpapers, fuzzel, shell switcher, power.
Item {
    id: root

    signal openWallpapers()
    signal openSettings()
    signal dismissed()

    property real uiScale: 1.0

    implicitWidth: Math.round(240 * uiScale)
    implicitHeight: col.implicitHeight + Math.round(24 * uiScale)

    function reset() { root.forceActiveFocus() }
    Keys.onEscapePressed: dismissed()

    readonly property var actions: [
        { glyph: "\uF002", label: "Apps (fuzzel)", run: () => Quickshell.execDetached(["fuzzel"]) },
        { glyph: "\uF013", label: "Settings", run: () => root.openSettings() },
        { glyph: "\uF03E", label: "Wallpapers & Theme", run: () => root.openWallpapers() },
        { glyph: "\uF0EC", label: "Switch to Noctalia", run: () => Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/switch-shell", "noctalia"]) },
        { glyph: "\uF011", label: "Power Off", run: () => Quickshell.execDetached(["systemctl", "poweroff"]) },
        { glyph: "\uF021", label: "Reboot", run: () => Quickshell.execDetached(["systemctl", "reboot"]) }
    ]

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 12
        spacing: 4

        Repeater {
            model: root.actions
            Rectangle {
                required property var modelData
                Layout.fillWidth: true
                height: 30
                radius: 7
                color: am.containsMouse ? Qt.rgba(1, 1, 1, 0.1) : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10; anchors.rightMargin: 10
                    spacing: 10
                    Text { text: modelData.glyph; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.colors.accent }
                    Text { Layout.fillWidth: true; text: modelData.label; font.family: Theme.fontFamily; font.pixelSize: 12; color: Theme.colors.fg }
                }

                MouseArea {
                    id: am
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const fn = modelData.run
                        if (modelData.label !== "Wallpapers & Theme" && modelData.label !== "Settings") root.dismissed()
                        fn()
                    }
                }
            }
        }
    }
}
