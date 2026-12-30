import QtQuick
import QtQuick.Layouts
import Quickshell

// Compact sidebar-tabbed Settings menu with live bar preview on slider drag,
// Save / Cancel / Reset controls.
Item {
    id: root

    required property var wifi
    property int volume: 0
    property bool muted: false
    property real uiScale: 1.0
    property int tab: 0    // 0: Bar, 1: Theme, 2: System
    property string activeSlider: ""
    readonly property bool previewing: activeSlider !== ""

    signal openWallpapers()
    signal volumeChangedByUser(real value)
    signal muteToggled()
    signal dismissed()

    implicitWidth: Math.round(470 * uiScale)
    implicitHeight: Math.round(360 * uiScale)

    function reset() {
        activeSlider = ""
        root.forceActiveFocus()
    }

    function cancelAndClose() {
        activeSlider = ""
        Config.discardTrial()
        dismissed()
    }

    function saveAndClose() {
        activeSlider = ""
        Config.commitTrial()
        dismissed()
    }

    Keys.onEscapePressed: cancelAndClose()

    component ToggleRow: RowLayout {
        property string label: ""
        property bool checked: false
        signal toggled()
        Layout.fillWidth: true
        spacing: Math.round(8 * root.uiScale)
        opacity: root.previewing ? 0.22 : 1.0
        Behavior on opacity { NumberAnimation { duration: 150 } }

        Text {
            Layout.fillWidth: true
            text: label
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(11 * root.uiScale)
            color: Theme.colors.fg
        }
        Rectangle {
            width: Math.round(36 * root.uiScale)
            height: Math.round(18 * root.uiScale)
            radius: height / 2
            color: checked ? Theme.colors.accent : Qt.rgba(1, 1, 1, 0.16)
            Behavior on color { ColorAnimation { duration: 150 } }
            Rectangle {
                width: Math.round(12 * root.uiScale)
                height: width
                radius: width / 2
                anchors.verticalCenter: parent.verticalCenter
                x: checked ? parent.width - width - 3 : 3
                color: checked ? Theme.colors.accentText : Theme.colors.fg
                Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: toggled() }
        }
    }

    component SliderRow: RowLayout {
        id: sRow
        property string sliderId: ""
        property string label: ""
        property real value: 0
        property real minVal: 0
        property real maxVal: 1
        property string readout: ""
        readonly property bool isActive: root.activeSlider === sliderId
        signal moved(real v)

        Layout.fillWidth: true
        spacing: Math.round(8 * root.uiScale)
        // Only fade OTHER rows while dragging; keep the active slider 100% opaque and slidable.
        opacity: (root.previewing && !isActive) ? 0.2 : 1.0
        Behavior on opacity { NumberAnimation { duration: 140 } }

        Text {
            Layout.preferredWidth: Math.round(92 * root.uiScale)
            text: label
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(11 * root.uiScale)
            font.weight: sRow.isActive ? Font.DemiBold : Font.Normal
            color: Theme.colors.fg
        }
        Item {
            id: sArea
            Layout.fillWidth: true
            height: Math.round(18 * root.uiScale)
            readonly property real frac: Math.max(0, Math.min(1, (value - minVal) / Math.max(0.0001, maxVal - minVal)))
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width; height: Math.round(5 * root.uiScale); radius: height / 2
                color: Qt.rgba(1, 1, 1, 0.2)
                Rectangle { width: parent.width * sArea.frac; height: parent.height; radius: parent.radius; color: Theme.colors.accent }
            }
            Rectangle {
                width: Math.round(12 * root.uiScale); height: width; radius: width / 2
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, Math.min(parent.width - width, parent.width * sArea.frac - width / 2))
                color: Theme.colors.fg
                scale: sMouse.pressed ? 1.25 : 1.0
                Behavior on scale { NumberAnimation { duration: 100 } }
            }
            MouseArea {
                id: sMouse
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                function apply(mx) {
                    const f = Math.max(0, Math.min(1, mx / Math.max(1, width)))
                    moved(minVal + f * (maxVal - minVal))
                }
                onPressed: m => {
                    if (sRow.sliderId !== "") root.activeSlider = sRow.sliderId
                    apply(m.x)
                }
                onPositionChanged: m => { if (pressed) apply(m.x) }
                onReleased: if (root.activeSlider === sRow.sliderId) root.activeSlider = ""
                onCanceled: if (root.activeSlider === sRow.sliderId) root.activeSlider = ""
            }
        }
        Text {
            Layout.preferredWidth: Math.round(42 * root.uiScale)
            horizontalAlignment: Text.AlignRight
            text: readout
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(10 * root.uiScale)
            color: sRow.isActive ? Theme.colors.fg : Theme.colors.muted
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: Math.round(14 * root.uiScale)
        spacing: Math.round(12 * root.uiScale)

        // Left sidebar (fades while dragging a preview slider)
        Rectangle {
            Layout.preferredWidth: Math.round(116 * root.uiScale)
            Layout.fillHeight: true
            radius: Math.round(8 * root.uiScale)
            color: Qt.rgba(0, 0, 0, 0.25)
            opacity: root.previewing ? 0.16 : 1.0
            Behavior on opacity { NumberAnimation { duration: 150 } }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Math.round(8 * root.uiScale)
                spacing: Math.round(4 * root.uiScale)

                Text {
                    text: "Settings"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(12 * root.uiScale)
                    font.weight: Font.DemiBold
                    color: Theme.colors.fg
                    leftPadding: Math.round(6 * root.uiScale)
                    bottomPadding: Math.round(4 * root.uiScale)
                }

                Repeater {
                    model: [
                        { glyph: "\uF0C9", name: "Bar" },
                        { glyph: "\uF1FC", name: "Theme" },
                        { glyph: "\uF013", name: "System" }
                    ]
                    Rectangle {
                        required property int index
                        required property var modelData
                        Layout.fillWidth: true
                        height: Math.round(28 * root.uiScale)
                        radius: Math.round(6 * root.uiScale)
                        color: root.tab === index ? Theme.colors.accent : tm.containsMouse ? Qt.rgba(1, 1, 1, 0.08) : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: Math.round(8 * root.uiScale)
                            spacing: Math.round(7 * root.uiScale)
                            Text {
                                text: modelData.glyph
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11 * root.uiScale)
                                color: root.tab === index ? Theme.colors.accentText : Theme.colors.muted
                            }
                            Text {
                                Layout.fillWidth: true
                                text: modelData.name
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11 * root.uiScale)
                                font.weight: root.tab === index ? Font.DemiBold : Font.Normal
                                color: root.tab === index ? Theme.colors.accentText : Theme.colors.fg
                            }
                        }
                        MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.tab = index }
                    }
                }

                Item { Layout.fillHeight: true }

                Rectangle {
                    Layout.fillWidth: true
                    height: Math.round(24 * root.uiScale)
                    radius: Math.round(6 * root.uiScale)
                    color: rm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                    Text {
                        anchors.centerIn: parent
                        text: "Reset"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(10 * root.uiScale)
                        color: Theme.colors.fg
                    }
                    MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Config.resetAll() }
                }
            }
        }

        // Right content pane
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Math.round(9 * root.uiScale)

            // ── BAR TAB ──
            ColumnLayout {
                visible: root.tab === 0
                Layout.fillWidth: true
                spacing: Math.round(8 * root.uiScale)

                Text {
                    text: root.previewing ? "Previewing bar live…" : "Bar & Layout"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(13 * root.uiScale)
                    font.weight: Font.DemiBold
                    color: root.previewing ? Theme.colors.accent : Theme.colors.fg
                }

                SliderRow {
                    sliderId: "scale"
                    label: "Scale"
                    value: Config.scaleOffset
                    minVal: 0.75; maxVal: 1.4
                    readout: Math.round(Config.scaleOffset * 100) + "%"
                    onMoved: v => Config.preview("scaleOffset", Math.round(v * 20) / 20)
                }
                SliderRow {
                    sliderId: "opacity"
                    label: "Bar Opacity"
                    value: Config.barOpacity
                    minVal: 0; maxVal: 1
                    readout: Math.round(Config.barOpacity * 100) + "%"
                    onMoved: v => Config.preview("barOpacity", Math.round(v * 100) / 100)
                }
                ToggleRow {
                    label: "Bar Blur"
                    checked: Config.barBlur
                    onToggled: {
                        const next = !Config.barBlur
                        Config.preview("barBlur", next)
                        Quickshell.execDetached(["hyprctl", "eval", "hl.layer_rule({ match = { namespace = \"quickshell-lite\" }, blur = " + next + ", ignore_alpha = 0.1 })"])
                    }
                }
                SliderRow {
                    sliderId: "workspaces"
                    label: "Workspaces"
                    value: Config.workspaces
                    minVal: 1; maxVal: 10
                    readout: String(Config.workspaces)
                    onMoved: v => Config.preview("workspaces", Math.round(v))
                }
                SliderRow {
                    sliderId: "widgetSpacing"
                    label: "Widget Gap"
                    value: Config.widgetSpacing
                    minVal: 4; maxVal: 32
                    readout: Config.widgetSpacing + "px"
                    onMoved: v => Config.preview("widgetSpacing", Math.round(v))
                }
                SliderRow {
                    sliderId: "iconGap"
                    label: "Icon Gap"
                    value: Config.iconGap
                    minVal: 2; maxVal: 16
                    readout: Config.iconGap + "px"
                    onMoved: v => Config.preview("iconGap", Math.round(v))
                }
                SliderRow {
                    sliderId: "radius"
                    label: "Bar Radius"
                    value: Config.barRadius
                    minVal: 0; maxVal: 16
                    readout: Config.barRadius + "px"
                    onMoved: v => Config.preview("barRadius", Math.round(v))
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: Theme.colors.fg; opacity: root.previewing ? 0.04 : 0.1 }

                ToggleRow { label: "24-hour clock"; checked: Config.clock24h; onToggled: Config.preview("clock24h", !Config.clock24h) }
                ToggleRow { label: "Show CPU cat"; checked: Config.showCat; onToggled: Config.preview("showCat", !Config.showCat) }
                ToggleRow { label: "Show media scroller"; checked: Config.showMedia; onToggled: Config.preview("showMedia", !Config.showMedia) }
                ToggleRow { label: "Show battery"; checked: Config.showBattery; onToggled: Config.preview("showBattery", !Config.showBattery) }
            }

            // ── THEME TAB ──
            ColumnLayout {
                visible: root.tab === 1
                Layout.fillWidth: true
                spacing: Math.round(8 * root.uiScale)

                Text { text: "Theme & Blur"; font.family: Theme.fontFamily; font.pixelSize: Math.round(13 * root.uiScale); font.weight: Font.DemiBold; color: Theme.colors.fg }

                SliderRow {
                    sliderId: "panelOpacity"
                    label: "Panel Opacity"
                    value: Config.panelOpacity
                    minVal: 0.2; maxVal: 1
                    readout: Math.round(Config.panelOpacity * 100) + "%"
                    onMoved: v => Config.preview("panelOpacity", Math.round(v * 100) / 100)
                }

                ToggleRow {
                    label: "Blur behind windows"
                    checked: Config.blurEnabled
                    onToggled: {
                        const next = !Config.blurEnabled
                        Config.preview("blurEnabled", next)
                        Quickshell.execDetached(["hyprctl", "eval", "hl.config({ decoration = { blur = { enabled = " + next + " } } })"])
                    }
                }
                SliderRow {
                    sliderId: "blurSize"
                    label: "Blur Size"
                    value: Config.blurSize
                    minVal: 1; maxVal: 20
                    readout: String(Config.blurSize)
                    onMoved: v => {
                        const n = Math.round(v)
                        Config.preview("blurSize", n)
                        Quickshell.execDetached(["hyprctl", "eval", "hl.config({ decoration = { blur = { size = " + n + " } } })"])
                    }
                }
                SliderRow {
                    sliderId: "blurPasses"
                    label: "Blur Passes"
                    value: Config.blurPasses
                    minVal: 1; maxVal: 6
                    readout: String(Config.blurPasses)
                    onMoved: v => {
                        const n = Math.round(v)
                        Config.preview("blurPasses", n)
                        Quickshell.execDetached(["hyprctl", "eval", "hl.config({ decoration = { blur = { passes = " + n + " } } })"])
                    }
                }
                SliderRow {
                    sliderId: "blurVibrancy"
                    label: "Vibrancy"
                    value: Config.blurVibrancy
                    minVal: 0; maxVal: 1
                    readout: Math.round(Config.blurVibrancy * 100) + "%"
                    onMoved: v => {
                        const n = Math.round(v * 100) / 100
                        Config.preview("blurVibrancy", n)
                        Quickshell.execDetached(["hyprctl", "eval", "hl.config({ decoration = { blur = { vibrancy = " + n + " } } })"])
                    }
                }

                Row {
                    spacing: Math.round(8 * root.uiScale)
                    opacity: root.previewing ? 0.2 : 1.0
                    Repeater {
                        model: [
                            { name: "bg", col: Theme.colors.bg },
                            { name: "glass", col: Theme.colors.barGlass ?? Theme.colors.bg },
                            { name: "accent", col: Theme.colors.accent },
                            { name: "good", col: Theme.colors.good },
                            { name: "warn", col: Theme.colors.warn },
                            { name: "crit", col: Theme.colors.crit }
                        ]
                        Column {
                            required property var modelData
                            spacing: 2
                            Rectangle {
                                width: Math.round(30 * root.uiScale); height: Math.round(18 * root.uiScale)
                                radius: Math.round(5 * root.uiScale)
                                color: modelData.col
                                border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.name
                                font.family: Theme.fontFamily; font.pixelSize: Math.round(8 * root.uiScale); color: Theme.colors.muted
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: Math.round(28 * root.uiScale)
                    radius: Math.round(7 * root.uiScale)
                    color: Theme.colors.accent
                    opacity: root.previewing ? 0.2 : 1.0
                    Text {
                        anchors.centerIn: parent
                        text: "Pick Wallpaper & Auto-Match Colors"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(11 * root.uiScale)
                        font.weight: Font.DemiBold
                        color: Theme.colors.accentText
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.openWallpapers() }
                }
            }

            // ── SYSTEM TAB ──
            ColumnLayout {
                visible: root.tab === 2
                Layout.fillWidth: true
                spacing: Math.round(10 * root.uiScale)

                Text { text: "System"; font.family: Theme.fontFamily; font.pixelSize: Math.round(13 * root.uiScale); font.weight: Font.DemiBold; color: Theme.colors.fg }

                SliderRow {
                    sliderId: "sysVol"
                    label: "Volume"
                    value: root.volume / 100
                    minVal: 0; maxVal: 1
                    readout: root.muted ? "Mute" : root.volume + "%"
                    onMoved: v => root.volumeChangedByUser(v)
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "Wi-Fi"; font.family: Theme.fontFamily; font.pixelSize: Math.round(11 * root.uiScale); color: Theme.colors.muted }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: root.wifi.connected ? root.wifi.ssid + " (" + root.wifi.signal + "%)" : "Disconnected"
                        font.family: Theme.fontFamily; font.pixelSize: Math.round(11 * root.uiScale); color: Theme.colors.fg
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Text { text: "Mullvad VPN"; font.family: Theme.fontFamily; font.pixelSize: Math.round(11 * root.uiScale); color: Theme.colors.muted }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: root.wifi.vpnConnected ? ("Connected" + (root.wifi.vpnRelay ? " · " + root.wifi.vpnRelay : "")) : "Disconnected"
                        font.family: Theme.fontFamily; font.pixelSize: Math.round(11 * root.uiScale)
                        color: root.wifi.vpnConnected ? Theme.colors.good : Theme.colors.muted
                    }
                }

                Rectangle { Layout.fillWidth: true; height: 1; color: Theme.colors.fg; opacity: 0.1 }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(8 * root.uiScale)

                    Rectangle {
                        Layout.fillWidth: true
                        height: Math.round(28 * root.uiScale)
                        radius: Math.round(7 * root.uiScale)
                        color: snm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                        Text { anchors.centerIn: parent; text: "Use Noctalia"; font.family: Theme.fontFamily; font.pixelSize: Math.round(10 * root.uiScale); color: Theme.colors.fg }
                        MouseArea { id: snm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.dismissed(); Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/switch-shell", "noctalia"]) } }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        height: Math.round(28 * root.uiScale)
                        radius: Math.round(7 * root.uiScale)
                        color: sgm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                        Text { anchors.centerIn: parent; text: "Use gentoolarp"; font.family: Theme.fontFamily; font.pixelSize: Math.round(10 * root.uiScale); color: Theme.colors.fg }
                        MouseArea { id: sgm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { root.dismissed(); Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/switch-shell", "gentoolarp"]) } }
                    }
                }
            }

            Item { Layout.fillHeight: true }

            // Footer: Cancel (discard trial) / Save (commit trial)
            RowLayout {
                Layout.fillWidth: true
                spacing: Math.round(8 * root.uiScale)
                opacity: root.previewing ? 0.16 : 1.0
                Behavior on opacity { NumberAnimation { duration: 150 } }

                Text {
                    Layout.fillWidth: true
                    text: Config.hasTrial ? "Unsaved changes" : ""
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(10 * root.uiScale)
                    color: Theme.colors.warn
                }

                Rectangle {
                    width: Math.round(68 * root.uiScale)
                    height: Math.round(26 * root.uiScale)
                    radius: Math.round(6 * root.uiScale)
                    color: cm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                    Text {
                        anchors.centerIn: parent
                        text: Config.hasTrial ? "Cancel" : "Close"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(11 * root.uiScale)
                        color: Theme.colors.fg
                    }
                    MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.cancelAndClose() }
                }

                Rectangle {
                    width: Math.round(68 * root.uiScale)
                    height: Math.round(26 * root.uiScale)
                    radius: Math.round(6 * root.uiScale)
                    color: Config.hasTrial ? Theme.colors.accent : Qt.rgba(1, 1, 1, 0.08)
                    opacity: Config.hasTrial ? 1.0 : 0.45
                    Text {
                        anchors.centerIn: parent
                        text: "Save"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(11 * root.uiScale)
                        font.weight: Font.DemiBold
                        color: Config.hasTrial ? Theme.colors.accentText : Theme.colors.muted
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: Config.hasTrial
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.saveAndClose()
                    }
                }
            }
        }
    }
}
