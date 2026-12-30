import QtQuick
import QtQuick.Layouts
import Quickshell.Io

// Morphing wallpaper picker: lists images & videos from your Pictures dirs
// and runs scripts/palette.py to auto-match colors.json when you pick one.
Item {
    id: root

    property var items: []
    property string applying: ""
    property string status: ""

    signal wallpaperPicked(string path)
    signal dismissed()

    implicitWidth: 420
    implicitHeight: Math.min(380, col.implicitHeight + 32)

    function reset() {
        status = ""
        scanProc.running = true
        root.forceActiveFocus()
    }

    Keys.onEscapePressed: dismissed()

    Process {
        id: scanProc
        command: ["sh", "-c", "find \"$HOME/Pictures/Wallpapers\" \"$HOME/Pictures/WallHaven\" -maxdepth 2 -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.mp4' -o -iname '*.webm' -o -iname '*.mkv' -o -iname '*.mov' -o -iname '*.gif' \\) 2>/dev/null | sort | head -n 80"]
        property string buf: ""
        stdout: SplitParser { splitMarker: ""; onRead: d => scanProc.buf += d }
        onStarted: buf = ""
        onExited: {
            const lines = buf.split("\n").map(s => s.trim()).filter(Boolean)
            root.items = lines.map(p => ({
                path: p,
                name: p.split("/").pop(),
                video: /\.(mp4|webm|mkv|mov|gif)$/i.test(p)
            }))
        }
    }

    Process {
        id: applyProc
        onExited: code => {
            root.status = code === 0 ? "Applied + theme matched!" : "Failed to extract palette"
            root.applying = ""
        }
    }

    function apply(path) {
        applying = path
        status = "Matching colors…"
        root.wallpaperPicked(path)
        applyProc.command = ["python3", Qt.resolvedUrl("./scripts/palette.py").toString().replace(/^file:\/\//, ""), path]
        applyProc.running = true
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 16
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Text { text: "\uF03E"; font.family: Theme.fontFamily; font.pixelSize: 14; color: Theme.colors.accent }
            Text { Layout.fillWidth: true; text: "Wallpapers + Auto Theme"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.colors.fg }
            Text { text: root.status; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.colors.muted }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.colors.fg; opacity: 0.12 }

        Text {
            Layout.fillWidth: true
            visible: root.items.length === 0
            text: "No images/videos found in ~/Pictures/Wallpapers or WallHaven."
            font.family: Theme.fontFamily
            font.pixelSize: 11
            color: Theme.colors.muted
            horizontalAlignment: Text.AlignHCenter
            topPadding: 14; bottomPadding: 14
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(270, contentHeight)
            visible: root.items.length > 0
            clip: true
            spacing: 4
            model: root.items

            delegate: Rectangle {
                required property var modelData
                width: list.width
                height: 30
                radius: 7
                color: root.applying === modelData.path ? Qt.rgba(1, 1, 1, 0.16) : wm.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8; anchors.rightMargin: 8
                    spacing: 8
                    Text { text: modelData.video ? "\uF03D" : "\uF03E"; font.family: Theme.fontFamily; font.pixelSize: 11; color: modelData.video ? Theme.colors.accent : Theme.colors.muted }
                    Text { Layout.fillWidth: true; text: modelData.name; font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.colors.fg; elide: Text.ElideRight }
                    Text { visible: modelData.video; text: "VIDEO"; font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.colors.accent }
                }

                MouseArea {
                    id: wm
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.apply(modelData.path)
                }
            }
        }
    }
}
