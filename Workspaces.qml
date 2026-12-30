import QtQuick
import Quickshell.Hyprland

// Exact Noctalia focus_hint pill workspaces (active_pill_size=1.9, inactive=1.05, pill_scale=0.7).
Row {
    id: root

    property int count: 9
    property real uiScale: 1.0

    spacing: Math.round(4 * uiScale)

    function wsObj(num) {
        return Hyprland.workspaces.values.find(w => w.id === num) ?? null
    }

    Repeater {
        model: root.count

        Rectangle {
            id: pill
            required property int index
            readonly property int wsId: index + 1
            readonly property var ws: root.wsObj(wsId)
            readonly property bool active: (Hyprland.focusedWorkspace?.id ?? -1) === wsId
            readonly property bool occupied: ws !== null && ws.toplevels.values.length > 0

            anchors.verticalCenter: parent.verticalCenter
            height: Math.max(5, Math.round(7 * root.uiScale))
            width: Math.round((active ? 19 : (occupied ? 10.5 : 7)) * root.uiScale)
            radius: height / 2
            color: active
                ? Theme.colors.accent
                : occupied
                  ? Qt.rgba(Qt.color(Theme.colors.fg).r, Qt.color(Theme.colors.fg).g, Qt.color(Theme.colors.fg).b, 0.52)
                  : Qt.rgba(Qt.color(Theme.colors.fg).r, Qt.color(Theme.colors.fg).g, Qt.color(Theme.colors.fg).b, 0.22)

            Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 180 } }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -4
                cursorShape: Qt.PointingHandCursor
                onClicked: Hyprland.dispatch("workspace " + pill.wsId)
            }
        }
    }
}
