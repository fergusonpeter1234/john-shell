import QtQuick
import QtQuick.Layouts

// Compact morphing media controls panel with album art / thumbnail preview.
Item {
    id: root

    required property var media
    property real uiScale: 1.0
    signal dismissed()

    implicitWidth: Math.round(340 * uiScale)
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
            spacing: 12

            Rectangle {
                width: 68; height: 68; radius: 10
                clip: true
                color: Qt.rgba(1, 1, 1, 0.08)
                border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.12)

                Image {
                    id: artImg
                    anchors.fill: parent
                    source: root.media?.art ?? ""
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    smooth: true
                    visible: source != "" && status === Image.Ready
                }

                Text {
                    anchors.centerIn: parent
                    visible: !artImg.visible
                    text: "\uF001"
                    font.family: Theme.fontFamily
                    font.pixelSize: 22
                    color: Theme.colors.muted
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                Text {
                    Layout.fillWidth: true
                    text: root.media?.active ? root.media.title : "Nothing playing"
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: Theme.colors.fg
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text: root.media?.artist ?? ""
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Theme.colors.muted
                    elide: Text.ElideRight
                    visible: text !== ""
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 4; radius: 2
            color: Qt.rgba(1, 1, 1, 0.14)
            Rectangle {
                width: parent.width * (root.media?.progress ?? 0)
                height: parent.height; radius: 2
                color: Theme.colors.accent
                Behavior on width { NumberAnimation { duration: 150 } }
            }
        }

        Row {
            Layout.alignment: Qt.AlignHCenter
            spacing: 18

            component MediaBtn: Rectangle {
                property string glyph: ""
                property bool primary: false
                signal clicked()
                width: primary ? 38 : 30
                height: primary ? 38 : 30
                radius: primary ? 19 : 8
                anchors.verticalCenter: parent.verticalCenter
                color: primary ? Theme.colors.accent : (bm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06))
                Text { anchors.centerIn: parent; text: glyph; font.family: Theme.fontFamily; font.pixelSize: primary ? 14 : 12; color: primary ? Theme.colors.accentText : Theme.colors.fg }
                MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: parent.clicked() }
            }

            MediaBtn { glyph: "\uF048"; onClicked: root.media.prev() }
            MediaBtn { glyph: root.media?.playing ? "\uF04C" : "\uF04B"; primary: true; onClicked: root.media.toggle() }
            MediaBtn { glyph: "\uF051"; onClicked: root.media.next() }
        }
    }
}
