import QtQuick
import QtQuick.Layouts

// Properly scaled morphing month calendar (no transform clipping).
Item {
    id: root

    property date now: new Date()
    property real uiScale: 1.0
    property int shownYear: now.getFullYear()
    property int shownMonth: now.getMonth()

    signal dismissed()

    implicitWidth: Math.round(296 * uiScale)
    implicitHeight: col.implicitHeight + Math.round(32 * uiScale)

    function reset() {
        shownYear = now.getFullYear()
        shownMonth = now.getMonth()
        root.forceActiveFocus()
    }

    function shiftMonth(delta) {
        const d = new Date(shownYear, shownMonth + delta, 1)
        shownYear = d.getFullYear()
        shownMonth = d.getMonth()
    }

    readonly property var cells: {
        const first = new Date(shownYear, shownMonth, 1)
        const startDay = first.getDay()
        const daysInMonth = new Date(shownYear, shownMonth + 1, 0).getDate()
        const out = []
        for (let i = 0; i < startDay; i++) out.push(0)
        for (let d = 1; d <= daysInMonth; d++) out.push(d)
        while (out.length % 7 !== 0) out.push(0)
        return out
    }

    Keys.onEscapePressed: dismissed()

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: Math.round(16 * root.uiScale)
        spacing: Math.round(10 * root.uiScale)

        RowLayout {
            Layout.fillWidth: true
            Rectangle {
                width: Math.round(26 * root.uiScale)
                height: Math.round(26 * root.uiScale)
                radius: Math.round(7 * root.uiScale)
                color: pm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                Text { anchors.centerIn: parent; text: "\uF053"; font.family: Theme.fontFamily; font.pixelSize: Math.round(10 * root.uiScale); color: Theme.colors.fg }
                MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.shiftMonth(-1) }
            }
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: Qt.formatDate(new Date(root.shownYear, root.shownMonth, 1), "MMMM yyyy")
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(13 * root.uiScale)
                font.weight: Font.DemiBold
                color: Theme.colors.fg
            }
            Rectangle {
                width: Math.round(26 * root.uiScale)
                height: Math.round(26 * root.uiScale)
                radius: Math.round(7 * root.uiScale)
                color: nm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                Text { anchors.centerIn: parent; text: "\uF054"; font.family: Theme.fontFamily; font.pixelSize: Math.round(10 * root.uiScale); color: Theme.colors.fg }
                MouseArea { id: nm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.shiftMonth(1) }
            }
        }

        Grid {
            columns: 7
            rowSpacing: Math.round(4 * root.uiScale)
            columnSpacing: Math.round(4 * root.uiScale)
            Layout.alignment: Qt.AlignHCenter

            Repeater {
                model: ["S", "M", "T", "W", "T", "F", "S"]
                Text {
                    required property string modelData
                    width: Math.round(34 * root.uiScale)
                    height: Math.round(18 * root.uiScale)
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: modelData
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(10 * root.uiScale)
                    color: Theme.colors.muted
                }
            }

            Repeater {
                model: root.cells
                Rectangle {
                    required property int modelData
                    readonly property bool isToday: modelData > 0
                        && root.shownYear === root.now.getFullYear()
                        && root.shownMonth === root.now.getMonth()
                        && modelData === root.now.getDate()
                    width: Math.round(34 * root.uiScale)
                    height: Math.round(28 * root.uiScale)
                    radius: Math.round(7 * root.uiScale)
                    color: isToday ? Theme.colors.accent : "transparent"
                    Text {
                        anchors.centerIn: parent
                        text: modelData > 0 ? String(modelData) : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(11 * root.uiScale)
                        font.weight: isToday ? Font.Bold : Font.Normal
                        color: isToday ? Theme.colors.accentText : Theme.colors.fg
                    }
                }
            }
        }
    }
}
