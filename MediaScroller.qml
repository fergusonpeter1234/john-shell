import QtQuick

// Compact marquee media widget matching your Noctalia media-scroller config.
// Left-click: play/pause. Right-click: open morphing media panel.
Item {
    id: root

    required property var media
    property int maxWidth: 140
    property int scrollGap: 20
    property real scrollSpeed: 36
    property int artSize: 16
    property int fontSize: 11
    property int iconGap: 6
    property bool showArt: true

    signal panelRequested()
    signal clickedButton(int button)

    readonly property bool hasMedia: media !== null && media.active && media.title !== ""
    readonly property bool isPlaying: hasMedia && media.playing
    readonly property string displayText: !hasMedia ? "" : (media.artist !== "" ? media.title + " - " + media.artist : media.title)
    readonly property bool needsScroll: hasMedia && metrics.width > maxWidth
    readonly property real viewportWidth: needsScroll ? maxWidth : Math.min(metrics.width, maxWidth)
    readonly property real loopPeriod: metrics.width + scrollGap

    property real offsetPx: 0
    onDisplayTextChanged: offsetPx = 0
    onNeedsScrollChanged: if (!needsScroll) offsetPx = 0

    implicitWidth: hasMedia ? (row.implicitWidth + 4) : 0
    implicitHeight: Math.max(artSize, fontSize + 4)
    visible: hasMedia

    TextMetrics {
        id: metrics
        font.family: Theme.fontFamily
        font.pixelSize: root.fontSize
        text: root.displayText
    }

    Timer {
        interval: 33
        repeat: true
        running: root.visible && root.isPlaying && root.needsScroll
        onTriggered: {
            if (root.loopPeriod > 0) root.offsetPx = (root.offsetPx + root.scrollSpeed * (interval / 1000)) % root.loopPeriod
        }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: root.iconGap
        scale: Config.hoverEffect ? (mediaMouse.pressed ? 0.94 : mediaMouse.containsMouse ? 1.08 : 1.0) : 1.0
        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }

        Item {
            visible: root.showArt
            width: root.artSize
            height: root.artSize
            anchors.verticalCenter: parent.verticalCenter

            Image {
                id: artImg
                anchors.fill: parent
                source: root.media?.art ?? ""
                sourceSize.width: root.artSize * 2
                sourceSize.height: root.artSize * 2
                fillMode: Image.PreserveAspectCrop
                visible: source !== "" && status === Image.Ready
                smooth: true
            }

            Rectangle {
                anchors.fill: parent
                radius: 3
                color: Qt.rgba(1, 1, 1, 0.1)
                visible: !artImg.visible

                Text {
                    anchors.centerIn: parent
                    text: root.isPlaying ? "\uF001" : "\uF04C"
                    font.family: Theme.fontFamily
                    font.pixelSize: root.artSize - 5
                    color: root.isPlaying ? Theme.colors.accent : Theme.colors.muted
                }
            }
        }

        Item {
            width: root.viewportWidth
            height: root.fontSize + 4
            clip: true
            anchors.verticalCenter: parent.verticalCenter

            Row {
                x: root.needsScroll ? -root.offsetPx : 0
                anchors.verticalCenter: parent.verticalCenter
                spacing: root.scrollGap

                Text {
                    text: root.displayText
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSize
                    color: Theme.colors.fg
                }

                Text {
                    visible: root.needsScroll
                    text: root.displayText
                    font.family: Theme.fontFamily
                    font.pixelSize: root.fontSize
                    color: Theme.colors.fg
                }
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: -3
        radius: 6
        color: Qt.rgba(1, 1, 1, 0.12)
        opacity: (Config.hoverEffect && mediaMouse.containsMouse) ? 1.0 : 0.0
        scale: Config.hoverEffect ? (mediaMouse.pressed ? 0.94 : mediaMouse.containsMouse ? 1.08 : 1.0) : 1.0
        Behavior on opacity { NumberAnimation { duration: 120 } }
        Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
    }

    MouseArea {
        id: mediaMouse
        anchors.fill: parent
        anchors.margins: -3
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onClicked: mouse => root.clickedButton(mouse.button)
    }
}
