import QtQuick
import QtQuick.Layouts
import QtQuick.Effects

// Riced frosted-glass Timer & Stopwatch morphing island.
// Features a glowing Canvas radial progress ring with orbiting head dot,
// quick presets (1m..1h + Pomodoro), custom duration & label inputs,
// springy OutBack controls, and a Stopwatch mode with lap splits.
Item {
    id: root

    required property var state
    property real uiScale: 1.0

    signal dismissed()

    implicitWidth: Math.round(376 * uiScale)
    implicitHeight: Math.round(col.implicitHeight + 32 * uiScale)

    readonly property color baseCol: Qt.color(Theme.colors.barGlass ?? Theme.colors.accent ?? "#89b4fa")
    readonly property color accent: Qt.hsla(baseCol.hslHue, Math.max(baseCol.hslSaturation, 0.55), Math.max(baseCol.hslLightness, 0.65), 1)
    readonly property color fg: Qt.color(Theme.colors.fg ?? "#ffffff")
    readonly property color fgDim: Qt.rgba(fg.r, fg.g, fg.b, 0.62)
    readonly property color ringCol: {
        if (state.mode === "stopwatch") return accent
        if (state.timerFinished || (state.remainingMs <= 10000 && state.timerRunning)) return Qt.color(Theme.colors.crit ?? "#ff5566")
        if (state.progress < 0.22 && state.timerRunning) return Qt.color(Theme.colors.warn ?? "#f9e2af")
        return accent
    }

    function reset() {
        customField.focus = false
        labelField.focus = false
        root.forceActiveFocus()
    }

    Keys.onEscapePressed: dismissed()
    Keys.onSpacePressed: {
        if (!customField.activeFocus && !labelField.activeFocus) {
            if (state.mode === "timer") state.toggleTimer()
            else state.toggleStopwatch()
        }
    }

    // Repaint the glowing radial progress ring whenever progress / color / mode updates
    Connections {
        target: root.state
        function onTimersChanged() { ringCanvas.requestPaint() }
        function onSelectedIndexChanged() {
            ringCanvas.requestPaint()
            if (labelField.text !== root.state.label) labelField.text = root.state.label
        }
        function onSwElapsedMsChanged() { ringCanvas.requestPaint() }
        function onModeChanged() { ringCanvas.requestPaint() }
    }
    onRingColChanged: ringCanvas.requestPaint()
    onVisibleChanged: if (visible) ringCanvas.requestPaint()

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Math.round(16 * root.uiScale)
        spacing: Math.round(12 * root.uiScale)

        // ── Header: Mode Switcher (Timer | Stopwatch) + Close ──
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Item {
                id: modeSwitch
                Layout.preferredWidth: Math.round(188 * root.uiScale)
                Layout.preferredHeight: Math.round(30 * root.uiScale)

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.08)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.1)
                }

                Spring { id: modeX; omega: 20; zeta: 0.82; target: root.state.mode === "timer" ? 0 : (modeSwitch.width / 2 - 3) }
                Component.onCompleted: modeX.snap()

                Rectangle {
                    x: 3 + modeX.value
                    y: 3
                    width: modeSwitch.width / 2 - 3
                    height: modeSwitch.height - 6
                    radius: height / 2
                    color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.34)
                    border.width: 1
                    border.color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.7)
                }

                Row {
                    anchors.fill: parent
                    Repeater {
                        model: [{ id: "timer", label: "\uF017 Timer" }, { id: "stopwatch", label: "\uF2F2 Watch" }]
                        Item {
                            required property var modelData
                            width: modeSwitch.width / 2
                            height: modeSwitch.height
                            readonly property bool active: root.state.mode === modelData.id
                            Text {
                                anchors.centerIn: parent
                                text: modelData.label
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(11 * root.uiScale)
                                font.weight: active ? Font.DemiBold : Font.Normal
                                color: active ? root.fg : root.fgDim
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.state.mode = modelData.id
                            }
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true }

            // Optional label chip / input in Timer mode
            Rectangle {
                visible: root.state.mode === "timer"
                Layout.preferredWidth: Math.round(116 * root.uiScale)
                Layout.preferredHeight: Math.round(28 * root.uiScale)
                radius: 10
                color: Qt.rgba(1, 1, 1, 0.07)
                border.width: 1
                border.color: labelField.activeFocus ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.65) : Qt.rgba(1, 1, 1, 0.1)

                Text {
                    anchors.fill: parent
                    anchors.leftMargin: 8; anchors.rightMargin: 8
                    verticalAlignment: Text.AlignVCenter
                    visible: labelField.text === ""
                    text: "Label…"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(10 * root.uiScale)
                    color: root.fgDim
                    opacity: 0.55
                }
                TextInput {
                    id: labelField
                    anchors.fill: parent
                    anchors.leftMargin: 8; anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    text: root.state.label
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(10 * root.uiScale)
                    color: root.fg
                    selectionColor: root.accent
                    clip: true
                    onTextEdited: root.state.setLabel(text)
                    onAccepted: { labelField.focus = false; root.forceActiveFocus() }
                }
            }
        }

        // ── Multi-Timer Strip (select, add +, or remove timers) ──
        Flow {
            visible: root.state.mode === "timer"
            Layout.fillWidth: true
            spacing: Math.round(6 * root.uiScale)

            Repeater {
                model: root.state.timers
                Rectangle {
                    required property var modelData
                    required property int index
                    readonly property bool sel: root.state.selectedIndex === index
                    width: chipRow.implicitWidth + Math.round(14 * root.uiScale)
                    height: Math.round(24 * root.uiScale)
                    radius: height / 2
                    color: sel ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.34)
                         : (cm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06))
                    border.width: 1
                    border.color: sel ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.72)
                                : modelData.running ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.42)
                                : Qt.rgba(1, 1, 1, 0.08)

                    MouseArea {
                        id: cm
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.state.selectTimer(index)
                    }

                    Row {
                        id: chipRow
                        anchors.centerIn: parent
                        spacing: Math.round(5 * root.uiScale)
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: (modelData.label && modelData.label.trim() !== "") ? modelData.label.trim() : ("Timer " + (index + 1))
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(10 * root.uiScale)
                            font.weight: sel ? Font.DemiBold : Font.Normal
                            color: sel ? root.fg : root.fgDim
                        }
                        Text {
                            visible: modelData.running || modelData.finished
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.finished ? "Done" : root.state.formatCountdown(modelData.remainingMs)
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(9 * root.uiScale)
                            color: modelData.finished ? Qt.color(Theme.colors.crit ?? "#ff5566") : root.accent
                        }
                        Text {
                            visible: root.state.timers.length > 1
                            anchors.verticalCenter: parent.verticalCenter
                            text: "\uF00D"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(9 * root.uiScale)
                            color: delM.containsMouse ? Qt.color(Theme.colors.crit ?? "#ff5566") : root.fgDim
                            MouseArea {
                                id: delM
                                anchors.fill: parent; anchors.margins: -4
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.state.removeTimer(index)
                            }
                        }
                    }
                }
            }

            // Add new timer button (+)
            Rectangle {
                visible: root.state.timers.length < 6
                width: Math.round(26 * root.uiScale)
                height: Math.round(24 * root.uiScale)
                radius: height / 2
                color: addM.containsMouse ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.35) : Qt.rgba(1, 1, 1, 0.08)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.12)
                scale: addM.pressed ? 0.88 : addM.containsMouse ? 1.1 : 1.0
                Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                Text {
                    anchors.centerIn: parent
                    text: "+"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(13 * root.uiScale)
                    font.weight: Font.Bold
                    color: root.fg
                }
                MouseArea {
                    id: addM
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.state.addTimer()
                }
            }
        }

        // ── Glowing Radial Progress Ring + Digital Readout ──
        Item {
            id: dialWrap
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Math.round(164 * root.uiScale)
            Layout.preferredHeight: Math.round(164 * root.uiScale)

            // Subtle ambient glow behind the ring
            Rectangle {
                anchors.centerIn: parent
                width: parent.width * 0.72
                height: width
                radius: width / 2
                color: root.ringCol
                opacity: (root.state.anyRunning || root.state.timerFinished) ? 0.20 : 0.08
                Behavior on opacity { NumberAnimation { duration: 240 } }
                Behavior on color { ColorAnimation { duration: 240 } }
                layer.enabled: root.visible
                layer.effect: MultiEffect { blurEnabled: true; blur: 1.0; blurMax: 32; autoPaddingEnabled: true }
            }

            Canvas {
                id: ringCanvas
                anchors.fill: parent
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    const cx = width / 2
                    const cy = height / 2
                    const r = Math.min(cx, cy) - 10
                    const lw = Math.max(4, 6 * root.uiScale)

                    // Background track
                    ctx.beginPath()
                    ctx.arc(cx, cy, r, 0, Math.PI * 2)
                    ctx.strokeStyle = "rgba(255, 255, 255, 0.10)"
                    ctx.lineWidth = lw
                    ctx.stroke()

                    // Active arc
                    const frac = root.state.mode === "timer"
                        ? root.state.progress
                        : ((root.state.swElapsedMs % 60000) / 60000)
                    if (frac > 0.001) {
                        const startA = -Math.PI / 2
                        const endA = startA + Math.PI * 2 * frac
                        ctx.beginPath()
                        ctx.arc(cx, cy, r, startA, endA)
                        ctx.strokeStyle = root.ringCol
                        ctx.lineWidth = lw
                        ctx.lineCap = "round"
                        ctx.stroke()

                        // Glowing orbiting head dot
                        const hx = cx + Math.cos(endA) * r
                        const hy = cy + Math.sin(endA) * r
                        ctx.beginPath()
                        ctx.arc(hx, hy, lw * 0.72, 0, Math.PI * 2)
                        ctx.fillStyle = "#ffffff"
                        ctx.fill()
                    }
                }
            }

            // Center time readout + status
            ColumnLayout {
                anchors.centerIn: parent
                spacing: 2

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.state.mode === "timer"
                        ? root.state.formatCountdown(root.state.remainingMs)
                        : root.state.formatStopwatch(root.state.swElapsedMs, true)
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round((root.state.mode === "timer" && root.state.remainingMs >= 3600000 ? 22 : 28) * root.uiScale)
                    font.weight: Font.Bold
                    color: root.state.timerFinished ? root.ringCol : root.fg
                    Behavior on color { ColorAnimation { duration: 200 } }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: root.state.mode === "timer"
                        ? (root.state.timerFinished ? "Done!" : root.state.timerRunning ? (root.state.label || "Running") : "Paused")
                        : (root.state.swRunning ? "Running" : (root.state.swElapsedMs > 0 ? "Paused" : "Ready"))
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(10 * root.uiScale)
                    color: root.fgDim
                }
            }
        }

        // ── Primary Transport Controls (Reset | Play-Pause | +1m or Lap) ──
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Math.round(14 * root.uiScale)

            // Reset button (resets active countdown back to full duration, or clears stopwatch)
            Rectangle {
                readonly property bool canReset: root.state.mode === "timer" ? root.state.canResetTimer : root.state.canResetStopwatch
                width: Math.round(36 * root.uiScale)
                height: width; radius: width / 2
                enabled: canReset
                opacity: canReset ? 1.0 : 0.35
                color: rstM.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)
                scale: rstM.pressed ? 0.85 : rstM.containsMouse ? 1.12 : 1.0
                Behavior on opacity { NumberAnimation { duration: 150 } }
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                Text { anchors.centerIn: parent; text: "\uF021"; font.family: Theme.fontFamily; font.pixelSize: Math.round(12 * root.uiScale); color: root.fg }
                MouseArea {
                    id: rstM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.state.mode === "timer" ? root.state.resetTimer() : root.state.resetStopwatch()
                }
            }

            // Main Start / Pause glowing circle
            Rectangle {
                readonly property bool isOn: root.state.mode === "timer" ? root.state.timerRunning : root.state.swRunning
                width: Math.round(48 * root.uiScale)
                height: width; radius: width / 2
                color: root.ringCol
                scale: playM.pressed ? 0.84 : playM.containsMouse ? 1.12 : 1.0
                Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.6 } }
                Behavior on color { ColorAnimation { duration: 180 } }
                layer.enabled: root.visible
                layer.effect: MultiEffect { shadowEnabled: true; shadowColor: root.ringCol; shadowBlur: 0.75; shadowOpacity: 0.55; shadowHorizontalOffset: 0; shadowVerticalOffset: 0 }

                Text {
                    anchors.centerIn: parent
                    text: parent.isOn ? "\uF04C" : "\uF04B"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(16 * root.uiScale)
                    color: Qt.darker(root.ringCol, 3.2)
                }
                MouseArea {
                    id: playM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.state.mode === "timer" ? root.state.toggleTimer() : root.state.toggleStopwatch()
                }
            }

            // Right button: +1m in Timer mode, Lap in Stopwatch mode
            Rectangle {
                width: Math.round(36 * root.uiScale)
                height: width; radius: width / 2
                color: auxM.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)
                scale: auxM.pressed ? 0.85 : auxM.containsMouse ? 1.12 : 1.0
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                Text {
                    anchors.centerIn: parent
                    text: root.state.mode === "timer" ? "+1m" : "\uF024"
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round((root.state.mode === "timer" ? 10 : 12) * root.uiScale)
                    font.weight: Font.DemiBold
                    color: root.fg
                }
                MouseArea {
                    id: auxM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: root.state.mode === "timer" ? root.state.adjustSeconds(60) : root.state.recordLap()
                }
            }
        }

        // ── TIMER MODE: Quick Presets + Custom Time Input ──
        ColumnLayout {
            visible: root.state.mode === "timer"
            Layout.fillWidth: true
            spacing: Math.round(8 * root.uiScale)

            Flow {
                Layout.fillWidth: true
                spacing: Math.round(6 * root.uiScale)
                Repeater {
                    model: [
                        { label: "1m", sec: 60 },
                        { label: "5m", sec: 300 },
                        { label: "10m", sec: 600 },
                        { label: "15m", sec: 900 },
                        { label: "25m", sec: 1500 },
                        { label: "45m", sec: 2700 },
                        { label: "1h", sec: 3600 }
                    ]
                    Rectangle {
                        required property var modelData
                        readonly property bool sel: root.state.totalMs === modelData.sec * 1000 && !root.state.timerRunning
                        width: preLbl.implicitWidth + Math.round(16 * root.uiScale)
                        height: Math.round(26 * root.uiScale)
                        radius: height / 2
                        color: sel ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.34)
                             : (pm.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06))
                        border.width: 1
                        border.color: sel ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.7) : Qt.rgba(1, 1, 1, 0.08)
                        scale: pm.pressed ? 0.90 : pm.containsMouse ? 1.06 : 1.0
                        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                        Text {
                            id: preLbl
                            anchors.centerIn: parent
                            text: modelData.label
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(10 * root.uiScale)
                            font.weight: sel ? Font.DemiBold : Font.Normal
                            color: sel ? root.fg : root.fgDim
                        }
                        MouseArea {
                            id: pm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: root.state.setDurationSeconds(modelData.sec)
                        }
                    }
                }
            }

            // Custom duration input ("05:30", "1h20m", "90s")
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true
                    height: Math.round(30 * root.uiScale)
                    radius: 10
                    color: Qt.rgba(1, 1, 1, 0.07)
                    border.width: 1
                    border.color: customField.activeFocus ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.65) : Qt.rgba(1, 1, 1, 0.1)

                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 10; anchors.rightMargin: 10
                        verticalAlignment: Text.AlignVCenter
                        visible: customField.text === ""
                        text: "Custom (e.g. 12:30, 45s, 1h15m)…"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(10 * root.uiScale)
                        color: root.fgDim
                        opacity: 0.5
                    }
                    TextInput {
                        id: customField
                        anchors.fill: parent
                        anchors.leftMargin: 10; anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(11 * root.uiScale)
                        color: root.fg
                        selectionColor: root.accent
                        clip: true
                        onAccepted: {
                            if (root.state.parseAndSet(text)) {
                                text = ""
                                customField.focus = false
                                root.forceActiveFocus()
                            }
                        }
                    }
                }

                Rectangle {
                    width: Math.round(52 * root.uiScale)
                    height: Math.round(30 * root.uiScale)
                    radius: 10
                    color: setM.containsMouse ? root.accent : Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.28)
                    Text {
                        anchors.centerIn: parent
                        text: "Set"
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(11 * root.uiScale)
                        font.weight: Font.DemiBold
                        color: setM.containsMouse ? Qt.darker(root.accent, 3.2) : root.fg
                    }
                    MouseArea {
                        id: setM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.state.parseAndSet(customField.text)) {
                                customField.text = ""
                                customField.focus = false
                                root.forceActiveFocus()
                            }
                        }
                    }
                }
            }
        }

        // ── STOPWATCH MODE: Scrollable Laps List ──
        Rectangle {
            visible: root.state.mode === "stopwatch" && root.state.laps.length > 0
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(Math.round(116 * root.uiScale), lapCol.implicitHeight + 12)
            radius: 12
            color: Qt.rgba(1, 1, 1, 0.05)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.08)
            clip: true

            Flickable {
                anchors.fill: parent
                anchors.margins: 6
                contentWidth: width
                contentHeight: lapCol.implicitHeight

                Column {
                    id: lapCol
                    width: parent.width
                    spacing: 4
                    Repeater {
                        model: root.state.laps
                        RowLayout {
                            required property var modelData
                            width: lapCol.width
                            height: Math.round(22 * root.uiScale)
                            Text {
                                text: "Lap " + modelData.num
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(10 * root.uiScale)
                                color: root.accent
                                Layout.preferredWidth: Math.round(52 * root.uiScale)
                            }
                            Text {
                                text: "+" + root.state.formatStopwatch(modelData.splitMs, true)
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(10 * root.uiScale)
                                color: root.fgDim
                                Layout.fillWidth: true
                            }
                            Text {
                                text: root.state.formatStopwatch(modelData.totalMs, true)
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.round(10 * root.uiScale)
                                font.weight: Font.Medium
                                color: root.fg
                            }
                        }
                    }
                }
            }
        }
    }
}
