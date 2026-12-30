import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Floating centered frosted-glass "About this System" window replicating gentoolarp-shell's
// SystemInfo.qml: bobbing distro emblem over a soft accent glow, distro name/version/website,
// right-aligned Software / Hardware / System fact rows from scripts/sysinfo.py, and Copy button.
PanelWindow {
    id: win

    property bool opened: false
    property var facts: null
    property bool copied: false

    readonly property color baseCol: Qt.color(Theme.colors.barGlass ?? Theme.colors.accent ?? "#61619f")
    readonly property color uiAccent: Qt.hsla(baseCol.hslHue, Math.max(baseCol.hslSaturation, 0.45), Math.max(baseCol.hslLightness, 0.62), 1)
    readonly property color uiAccentDeep: Qt.hsla(uiAccent.hslHue, uiAccent.hslSaturation, uiAccent.hslLightness * 0.72, 1)
    readonly property color uiText: Qt.color(Theme.colors.fg ?? "#ffffff")
    readonly property color uiTextDim: Qt.rgba(uiText.r, uiText.g, uiText.b, 0.65)
    readonly property color uiBgTint: Qt.color(Theme.colors.bg ?? "#101010")
    readonly property color uiGlassThin: Qt.rgba(Qt.darker(uiBgTint, 2.2).r, Qt.darker(uiBgTint, 2.2).g, Qt.darker(uiBgTint, 2.2).b, 0.34)
    readonly property color uiLink: Qt.hsla(uiAccent.hslHue, Math.min(1, uiAccent.hslSaturation + 0.1), 0.82, 1)

    function mix(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t) }

    function open() {
        copied = false
        opened = true
        proc.running = true
        card.forceActiveFocus()
    }

    function close() {
        opened = false
    }

    function copyText() {
        if (!facts) return
        var lines = ["Operating System: " + facts.name + (facts.version ? " " + facts.version : "")]
        for (const s of facts.sections) {
            lines.push("")
            lines.push(s.title)
            for (const r of s.rows) lines.push(r[0] + ": " + r[1])
        }
        Quickshell.execDetached(["wl-copy", "--", lines.join("\n")])
        copied = true
        copiedTimer.restart()
    }

    Timer { id: copiedTimer; interval: 1800; onTriggered: win.copied = false }

    Process {
        id: proc
        command: ["python3", Qt.resolvedUrl("./scripts/sysinfo.py").toString().replace(/^file:\/\//, "")]
        property string buf: ""
        stdout: SplitParser { splitMarker: ""; onRead: d => proc.buf += d }
        onStarted: buf = ""
        onExited: {
            try { win.facts = JSON.parse(buf) } catch (e) { console.warn("sysinfo:", e.message) }
        }
    }

    visible: opened || fadeAnim.running
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusiveZone: -1
    WlrLayershell.namespace: "quickshell-lite-settings"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: opened ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    MouseArea { anchors.fill: parent; onPressed: win.close() }

    Rectangle {
        id: card
        width: Math.min(win.width - 64, 600)
        height: Math.min(win.height - 80, body.implicitHeight + 52)
        anchors.centerIn: parent
        radius: 18
        clip: true
        gradient: Gradient {
            GradientStop { position: 0.0; color: win.mix(win.uiGlassThin, Qt.rgba(win.uiAccentDeep.r, win.uiAccentDeep.g, win.uiAccentDeep.b, 0.5), 0.35) }
            GradientStop { position: 0.55; color: win.uiGlassThin }
        }
        border.width: 1
        border.color: Qt.rgba(win.uiText.r, win.uiText.g, win.uiText.b, 0.14)
        opacity: win.opened ? 1.0 : 0.0
        scale: win.opened ? 1.0 : 0.94

        Behavior on opacity { NumberAnimation { id: fadeAnim; duration: 180; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) { win.close(); event.accepted = true }
            else if (event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier)) { win.copyText(); event.accepted = true }
        }

        MouseArea { anchors.fill: parent }

        Flickable {
            anchors.fill: parent
            anchors.margins: 26
            contentWidth: width
            contentHeight: body.implicitHeight
            clip: true

            ColumnLayout {
                id: body
                width: parent.width
                spacing: 14

                // Floating bobbing distro logo over glowing accent halo
                Item {
                    id: logoBox
                    Layout.fillWidth: true
                    implicitHeight: 120
                    property real bob: 0
                    SequentialAnimation on bob {
                        running: win.visible
                        loops: Animation.Infinite
                        NumberAnimation { from: 0; to: 1; duration: 2600; easing.type: Easing.InOutSine }
                        NumberAnimation { from: 1; to: 0; duration: 2600; easing.type: Easing.InOutSine }
                    }

                    Rectangle {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: 8
                        width: 108; height: 96; radius: 48
                        color: win.uiAccent
                        opacity: 0.34 + 0.14 * logoBox.bob
                        layer.enabled: true
                        layer.effect: MultiEffect { blurEnabled: true; blur: 1; blurMax: 64; autoPaddingEnabled: true }
                    }

                    Text {
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: -6 * logoBox.bob
                        text: Distro.glyph
                        font.family: Theme.fontFamily
                        font.pixelSize: 82
                        color: win.uiText
                    }
                }

                // Distro name, version, website
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: win.facts ? (win.facts.name + (win.facts.version ? " " + win.facts.version : "")) : Distro.distroName
                        font.family: Theme.fontFamily
                        font.pixelSize: 22
                        font.weight: Font.Bold
                        color: win.uiText
                    }

                    Text {
                        visible: !!(win.facts && win.facts.url)
                        Layout.alignment: Qt.AlignHCenter
                        text: win.facts ? (win.facts.url || "") : ""
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        color: win.uiLink
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (win.facts && win.facts.url) Quickshell.execDetached(["xdg-open", win.facts.url])
                        }
                    }
                }

                // Sections (Software / Hardware / System)
                Repeater {
                    model: win.facts ? win.facts.sections : []
                    ColumnLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle { Layout.fillWidth: true; height: 1; color: Qt.rgba(win.uiText.r, win.uiText.g, win.uiText.b, 0.1); Layout.topMargin: 4 }

                        Text {
                            text: modelData.title.toUpperCase()
                            font.family: Theme.fontFamily
                            font.pixelSize: 10
                            font.weight: Font.Bold
                            font.letterSpacing: 1.2
                            color: win.uiAccent
                            Layout.topMargin: 2
                        }

                        Repeater {
                            model: modelData.rows
                            RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: 14

                                Text {
                                    Layout.preferredWidth: 165
                                    horizontalAlignment: Text.AlignRight
                                    text: modelData[0] + ":"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    color: win.uiTextDim
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData[1]
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 12
                                    color: win.uiText
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }

                // Footer buttons: Copy Details + Close
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 8
                    spacing: 10

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        width: 124; height: 34; radius: 17
                        color: win.copied ? win.uiAccent : (cpm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08))
                        Text {
                            anchors.centerIn: parent
                            text: win.copied ? "Copied!" : "Copy Details"
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.Medium
                            color: win.copied ? Qt.darker(win.uiAccent, 3.2) : win.uiText
                        }
                        MouseArea { id: cpm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.copyText() }
                    }

                    Rectangle {
                        width: 82; height: 34; radius: 17
                        color: clm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                        Text { anchors.centerIn: parent; text: "Close"; font.family: Theme.fontFamily; font.pixelSize: 12; color: win.uiText }
                        MouseArea { id: clm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.close() }
                    }
                }
            }
        }
    }
}
