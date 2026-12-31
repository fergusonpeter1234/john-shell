import QtQuick
import QtQuick.Layouts
import QtQuick.Effects

// Heavily riced composable System Monitor morphing island.
// Displays any combination of ["cpu", "ram", "temp", "disk", "netspeed"] (or all at once for "sysmon")
// with animated CPU Cat, live 24-sample Canvas sparkline area graphs, glowing progress meters,
// and color-coded telemetry cards.
Item {
    id: root

    required property var stats
    property var modules: ["cpu", "ram", "temp", "disk", "netspeed"]
    property real uiScale: 1.0

    signal dismissed()

    function hasMod(m) { return modules.indexOf(m) >= 0 }
    readonly property bool showCpu: hasMod("cpu")
    readonly property bool showRam: hasMod("ram")
    readonly property bool showTemp: hasMod("temp")
    readonly property bool showDisk: hasMod("disk")
    readonly property bool showNet: hasMod("netspeed")
    readonly property bool showExtras: showTemp || showDisk || showNet || stats.gpuPct >= 0

    readonly property color baseCol: Qt.color(Theme.colors.barGlass ?? Theme.colors.accent ?? "#89b4fa")
    readonly property color accent: Qt.hsla(baseCol.hslHue, Math.max(baseCol.hslSaturation, 0.55), Math.max(baseCol.hslLightness, 0.65), 1)
    readonly property color fg: Qt.color(Theme.colors.fg ?? "#ffffff")
    readonly property color fgDim: Qt.rgba(fg.r, fg.g, fg.b, 0.62)
    readonly property color cpuCol: stats.cpu > 80 ? Theme.colors.crit : stats.cpu > 50 ? Theme.colors.warn : accent
    readonly property color ramCol: stats.memPct > 85 ? Theme.colors.crit : stats.memPct > 65 ? Theme.colors.warn : accent
    readonly property color tempCol: stats.tempC > 82 ? Theme.colors.crit : stats.tempC > 68 ? Theme.colors.warn : accent

    implicitWidth: Math.round((modules.length > 2 ? 420 : 320) * uiScale)
    implicitHeight: Math.round(col.implicitHeight + 32 * uiScale)

    function reset() { root.forceActiveFocus() }
    Keys.onEscapePressed: dismissed()

    Connections {
        target: root.stats
        function onCpuHistoryChanged() { if (root.visible) cpuSpark.requestPaint() }
        function onRamHistoryChanged() { if (root.visible) ramSpark.requestPaint() }
    }
    onVisibleChanged: {
        if (visible) {
            cpuSpark.requestPaint()
            ramSpark.requestPaint()
        }
    }

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Math.round(16 * root.uiScale)
        spacing: Math.round(12 * root.uiScale)

        // Header
        RowLayout {
            Layout.fillWidth: true
            Text {
                text: String.fromCodePoint(0xF012A) + "  System Monitor"
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(12 * root.uiScale)
                font.weight: Font.Bold
                color: root.accent
            }
            Item { Layout.fillWidth: true }
            Text {
                text: root.modules.map(m => m.toUpperCase()).join(" · ")
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(9 * root.uiScale)
                font.letterSpacing: 0.8
                color: root.fgDim
            }
        }

        // ── CPU CARD + LIVE SPARKLINE GRAPH ──
        Rectangle {
            visible: root.showCpu
            Layout.fillWidth: true
            implicitHeight: cpuColBox.implicitHeight + Math.round(20 * root.uiScale)
            radius: 14
            color: Qt.rgba(1, 1, 1, 0.06)
            border.width: 1
            border.color: Qt.rgba(root.cpuCol.r, root.cpuCol.g, root.cpuCol.b, 0.32)

            ColumnLayout {
                id: cpuColBox
                anchors.fill: parent
                anchors.margins: Math.round(10 * root.uiScale)
                spacing: Math.round(8 * root.uiScale)

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(10 * root.uiScale)

                    CpuCat {
                        cpu: root.stats.cpu
                        catSize: Math.round(32 * root.uiScale)
                        tint: root.cpuCol
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            text: Math.round(root.stats.cpu) + "%"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(22 * root.uiScale)
                            font.weight: Font.Bold
                            color: root.fg
                        }
                        Text {
                            text: "CPU · " + (root.stats.cpu < 10 ? "idle" : root.stats.cpu < 40 ? "walking" : "running")
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(10 * root.uiScale)
                            color: root.fgDim
                        }
                    }

                    // Live 24-sample CPU sparkline area chart
                    Canvas {
                        id: cpuSpark
                        Layout.preferredWidth: Math.round(135 * root.uiScale)
                        Layout.preferredHeight: Math.round(38 * root.uiScale)
                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            const arr = root.stats.cpuHistory || []
                            if (arr.length < 2) return
                            const stepX = width / (arr.length - 1)

                            ctx.beginPath()
                            ctx.moveTo(0, height)
                            for (let i = 0; i < arr.length; i++) {
                                const x = i * stepX
                                const y = height - Math.max(2, (arr[i] / 100) * (height - 4))
                                ctx.lineTo(x, y)
                            }
                            ctx.lineTo(width, height)
                            ctx.closePath()
                            const grad = ctx.createLinearGradient(0, 0, 0, height)
                            grad.addColorStop(0, Qt.rgba(root.cpuCol.r, root.cpuCol.g, root.cpuCol.b, 0.42))
                            grad.addColorStop(1, Qt.rgba(root.cpuCol.r, root.cpuCol.g, root.cpuCol.b, 0.02))
                            ctx.fillStyle = grad
                            ctx.fill()

                            ctx.beginPath()
                            for (let i = 0; i < arr.length; i++) {
                                const x = i * stepX
                                const y = height - Math.max(2, (arr[i] / 100) * (height - 4))
                                if (i === 0) ctx.moveTo(x, y)
                                else ctx.lineTo(x, y)
                            }
                            ctx.strokeStyle = root.cpuCol
                            ctx.lineWidth = 2
                            ctx.stroke()
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: Math.round(5 * root.uiScale)
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.12)
                    Rectangle {
                        width: parent.width * Math.max(0, Math.min(1, root.stats.cpu / 100))
                        height: parent.height; radius: parent.radius; color: root.cpuCol
                        Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    }
                }
            }
        }

        // ── RAM CARD + LIVE SPARKLINE GRAPH ──
        Rectangle {
            visible: root.showRam
            Layout.fillWidth: true
            implicitHeight: ramColBox.implicitHeight + Math.round(20 * root.uiScale)
            radius: 14
            color: Qt.rgba(1, 1, 1, 0.06)
            border.width: 1
            border.color: Qt.rgba(root.ramCol.r, root.ramCol.g, root.ramCol.b, 0.32)

            ColumnLayout {
                id: ramColBox
                anchors.fill: parent
                anchors.margins: Math.round(10 * root.uiScale)
                spacing: Math.round(8 * root.uiScale)

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(10 * root.uiScale)

                    Rectangle {
                        width: Math.round(32 * root.uiScale); height: width; radius: 10
                        color: Qt.rgba(root.ramCol.r, root.ramCol.g, root.ramCol.b, 0.22)
                        Text {
                            anchors.centerIn: parent
                            text: String.fromCodePoint(0xF035B)
                            font.family: Theme.fontFamily; font.pixelSize: Math.round(16 * root.uiScale); color: root.ramCol
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Text {
                            text: root.stats.memUsedGb.toFixed(1) + " / " + root.stats.memTotalGb.toFixed(1) + " GB"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(15 * root.uiScale)
                            font.weight: Font.Bold
                            color: root.fg
                        }
                        Text {
                            text: "Memory · " + root.stats.memPct + "% used"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(10 * root.uiScale)
                            color: root.fgDim
                        }
                    }

                    Canvas {
                        id: ramSpark
                        Layout.preferredWidth: Math.round(115 * root.uiScale)
                        Layout.preferredHeight: Math.round(34 * root.uiScale)
                        onPaint: {
                            const ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            const arr = root.stats.ramHistory || []
                            if (arr.length < 2) return
                            const stepX = width / (arr.length - 1)
                            ctx.beginPath()
                            ctx.moveTo(0, height)
                            for (let i = 0; i < arr.length; i++) {
                                const x = i * stepX
                                const y = height - Math.max(2, (arr[i] / 100) * (height - 4))
                                ctx.lineTo(x, y)
                            }
                            ctx.lineTo(width, height)
                            ctx.closePath()
                            const grad = ctx.createLinearGradient(0, 0, 0, height)
                            grad.addColorStop(0, Qt.rgba(root.ramCol.r, root.ramCol.g, root.ramCol.b, 0.4))
                            grad.addColorStop(1, Qt.rgba(root.ramCol.r, root.ramCol.g, root.ramCol.b, 0.02))
                            ctx.fillStyle = grad
                            ctx.fill()

                            ctx.beginPath()
                            for (let i = 0; i < arr.length; i++) {
                                const x = i * stepX
                                const y = height - Math.max(2, (arr[i] / 100) * (height - 4))
                                if (i === 0) ctx.moveTo(x, y)
                                else ctx.lineTo(x, y)
                            }
                            ctx.strokeStyle = root.ramCol
                            ctx.lineWidth = 2
                            ctx.stroke()
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: Math.round(5 * root.uiScale)
                    radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.12)
                    Rectangle {
                        width: parent.width * Math.max(0, Math.min(1, root.stats.memPct / 100))
                        height: parent.height; radius: parent.radius; color: root.ramCol
                        Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    }
                }
            }
        }

        // ── TELEMETRY GRID (Temp, GPU, Disk, Network Speed) ──
        GridLayout {
            visible: root.showExtras
            Layout.fillWidth: true
            columns: 2
            rowSpacing: Math.round(8 * root.uiScale)
            columnSpacing: Math.round(8 * root.uiScale)

            component StatTile: Rectangle {
                property string glyph: ""
                property string title: ""
                property string readout: ""
                property color tint: root.accent
                Layout.fillWidth: true
                implicitHeight: Math.round(48 * root.uiScale)
                radius: 12
                color: Qt.rgba(1, 1, 1, 0.06)
                border.width: 1
                border.color: Qt.rgba(tint.r, tint.g, tint.b, 0.25)

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: Math.round(10 * root.uiScale)
                    spacing: Math.round(8 * root.uiScale)
                    Text { text: parent.parent.glyph; font.family: Theme.fontFamily; font.pixelSize: Math.round(15 * root.uiScale); color: parent.parent.tint }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 0
                        Text { text: parent.parent.parent.title; font.family: Theme.fontFamily; font.pixelSize: Math.round(9 * root.uiScale); color: root.fgDim }
                        Text { text: parent.parent.parent.readout; font.family: Theme.fontFamily; font.pixelSize: Math.round(12 * root.uiScale); font.weight: Font.DemiBold; color: root.fg; elide: Text.ElideRight; Layout.fillWidth: true }
                    }
                }
            }

            StatTile {
                visible: root.showTemp
                glyph: String.fromCodePoint(0xF050F)
                title: "CPU TEMP"
                readout: root.stats.tempC > 0 ? (root.stats.tempC + "°C") : "N/A"
                tint: root.tempCol
            }
            StatTile {
                visible: root.stats.gpuPct >= 0 && (root.showCpu || root.showTemp)
                glyph: String.fromCodePoint(0xF061A)
                title: "GPU LOAD"
                readout: root.stats.gpuPct + "%"
                tint: root.accent
            }
            StatTile {
                visible: root.showDisk
                glyph: String.fromCodePoint(0xF02CA)
                title: "ROOT DISK"
                readout: root.stats.diskPct + "% (" + root.stats.diskUsedGb.toFixed(0) + "/" + root.stats.diskTotalGb.toFixed(0) + "G)"
                tint: root.stats.diskPct > 90 ? Theme.colors.crit : root.accent
            }
            StatTile {
                visible: root.showNet
                glyph: String.fromCodePoint(0xF06F3)
                title: "NETWORK"
                readout: "↓ " + root.stats.formatSpeed(root.stats.netDownKbs) + "  ↑ " + root.stats.formatSpeed(root.stats.netUpKbs)
                tint: root.accent
            }
        }
    }
}
