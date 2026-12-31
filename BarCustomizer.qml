import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland

// Full-screen interactive Bar Layout Customizer (macOS/iOS style).
// Blurs everything below the top bar so the live bar stays 100% sharp and updates in real time.
// Drag widgets from the bottom dock onto Left / Center / Right bar lanes, reorder existing
// widgets across lanes, or drag them down off the bar to remove.
PanelWindow {
    id: cust

    property bool opened: false
    property int barBottomY: 36

    signal dismissed()

    // Full catalog of 15 bar widgets (existing + new)
    readonly property var catalog: [
        { id: "logo",       name: "Distro Menu",  glyph: Distro.glyph,                 desc: "Control panel & power" },
        { id: "workspaces", name: "Workspaces",   glyph: "\uF009",                     desc: "Pills / active app icons" },
        { id: "cat",        name: "CPU Cat",      glyph: "\uF6BE",                     desc: "Running cat + CPU panel" },
        { id: "clock",      name: "Clock",        glyph: "\uF017",                     desc: "Time, date & calendar" },
        { id: "media",      name: "Media",        glyph: "\uF001",                     desc: "Now playing & deck" },
        { id: "network",    name: "Wi-Fi / VPN",  glyph: "\uF1EB",                     desc: "Network & Mullvad shield" },
        { id: "battery",    name: "Battery",      glyph: "\uF240",                     desc: "Charge level & status" },
        { id: "volume",     name: "Volume",       glyph: "\uF028",                     desc: "Slider, mute & scroll" },
        { id: "nightlight", name: "Night Light",  glyph: "\uF186",                     desc: "Blue-light filter toggle" },
        { id: "brightness", name: "Brightness",   glyph: "\uF185",                     desc: "Backlight slider & scroll" },
        { id: "timer",      name: "Timer",        glyph: "\uF2F2",                     desc: "Multi-timer & stopwatch" },
        { id: "sysmon",     name: "Sys Monitor",  glyph: String.fromCodePoint(0xF012A),desc: "Riced graphs & telemetry" },
        { id: "ram",        name: "RAM",          glyph: String.fromCodePoint(0xF035B),desc: "Live memory usage" },
        { id: "temp",       name: "CPU Temp",     glyph: String.fromCodePoint(0xF050F),desc: "Live temperature (°C)" },
        { id: "disk",       name: "Disk",         glyph: String.fromCodePoint(0xF02CA),desc: "Root storage usage %" },
        { id: "netspeed",   name: "Net Speed",    glyph: String.fromCodePoint(0xF06F3),desc: "Live download / upload" },
        { id: "lock",       name: "Lock",         glyph: String.fromCodePoint(0xF033E),desc: "1-click Wayland lock" },
        { id: "screenshot", name: "Screenshot",   glyph: "\uF030",                     desc: "Region capture" },
        { id: "power",      name: "Power",        glyph: String.fromCodePoint(0xF0425),desc: "Quick control menu" }
    ]

    function widgetMeta(id) {
        for (let i = 0; i < catalog.length; i++) {
            if (catalog[i].id === id) return catalog[i]
        }
        return { id: id, name: id, glyph: "\uF111", desc: "" }
    }

    function isOnBar(id) {
        return Config.barLeft.indexOf(id) >= 0
            || Config.barCenter.indexOf(id) >= 0
            || Config.barRight.indexOf(id) >= 0
    }

    // ── Drag-and-Drop State ──
    property bool dragging: false
    property string dragId: ""
    property string dragOrigin: ""      // "dock", "left", "center", "right"
    property real dragX: 0
    property real dragY: 0
    property real dragVelX: 0
    property string hoverZone: ""       // "left", "center", "right", "remove", ""
    property int hoverIndex: -1
    property string inspectedId: ""     // widget currently open in the Inspector
    property string activeBtnTab: "leftClick"  // "leftClick", "rightClick", "middleClick"

    readonly property var actionChoices: [
        { id: "default",    label: "Default" },
        { id: "none",       label: "None" },
        { id: "sysmon",     label: "Sys Monitor" },
        { id: "cpu",        label: "CPU" },
        { id: "ram",        label: "RAM" },
        { id: "temp",       label: "Temp" },
        { id: "disk",       label: "Disk" },
        { id: "netspeed",   label: "Net Speed" },
        { id: "calendar",   label: "Calendar" },
        { id: "media",      label: "Media" },
        { id: "media-big",  label: "Vinyl Deck" },
        { id: "wifi",       label: "Wi-Fi" },
        { id: "volume",     label: "Volume" },
        { id: "mute",       label: "Mute" },
        { id: "brightness", label: "Brightness" },
        { id: "nightlight", label: "Night Light" },
        { id: "timer",      label: "Timer" },
        { id: "menu",       label: "Control Menu" },
        { id: "settings",   label: "Settings" },
        { id: "lock",       label: "Lock" },
        { id: "screenshot", label: "Screenshot" },
        { id: "playpause",  label: "Play/Pause" }
    ]

    function compatibleAnds(primary) {
        const telemetry = ["cpu", "ram", "temp", "disk", "netspeed"]
        if (telemetry.indexOf(primary) >= 0) return telemetry.filter(x => x !== primary)
        if (primary === "brightness") return ["nightlight"]
        if (primary === "nightlight") return ["brightness"]
        if (primary === "volume") return ["media"]
        if (primary === "media") return ["volume"]
        return []
    }

    function actionLabel(id) {
        for (let i = 0; i < actionChoices.length; i++) if (actionChoices[i].id === id) return actionChoices[i].label
        return id
    }

    function toggleAndAction(widgetId, btnKey, targetId) {
        const andKey = btnKey + "And"
        const cur = (Config.widgetOpt(widgetId, andKey, []) || []).slice()
        const idx = cur.indexOf(targetId)
        if (idx >= 0) cur.splice(idx, 1)
        else cur.push(targetId)
        Config.previewWidgetOpt(widgetId, andKey, cur)
    }

    readonly property color baseCol: Qt.color(Theme.colors.barGlass ?? Theme.colors.accent ?? "#89b4fa")
    readonly property color accent: Qt.hsla(baseCol.hslHue, Math.max(baseCol.hslSaturation, 0.55), Math.max(baseCol.hslLightness, 0.65), 1)
    readonly property color accentDeep: Qt.hsla(accent.hslHue, accent.hslSaturation, accent.hslLightness * 0.72, 1)
    readonly property color fg: Qt.color(Theme.colors.fg ?? "#ffffff")
    readonly property color fgDim: Qt.rgba(fg.r, fg.g, fg.b, 0.62)
    readonly property color bgTint: Qt.color(Theme.colors.bg ?? "#101010")
    readonly property color crit: Qt.color(Theme.colors.crit ?? "#ff5566")

    function open() {
        dragging = false
        dragId = ""
        hoverZone = ""
        inspectedId = ""
        activeBtnTab = "leftClick"
        opened = true
        keyTrap.forceActiveFocus()
    }

    function cancelAndClose() {
        dragging = false
        Config.discardTrial()
        opened = false
        dismissed()
    }

    function saveAndClose() {
        dragging = false
        Config.commitTrial()
        opened = false
        dismissed()
    }

    function resetLayout() {
        Config.preview("barLeft", Config.defaults.barLeft.slice())
        Config.preview("barCenter", Config.defaults.barCenter.slice())
        Config.preview("barRight", Config.defaults.barRight.slice())
    }

    function removeFromAll(id) {
        const l = Config.barLeft.filter(x => x !== id)
        const c = Config.barCenter.filter(x => x !== id)
        const r = Config.barRight.filter(x => x !== id)
        return { left: l, center: c, right: r }
    }

    function placeWidget(id, zone, idx) {
        const lists = removeFromAll(id)
        if (zone === "left" || zone === "center" || zone === "right") {
            const arr = lists[zone].slice()
            const pos = (idx < 0 || idx > arr.length) ? arr.length : idx
            arr.splice(pos, 0, id)
            lists[zone] = arr
        }
        Config.preview("barLeft", lists.left)
        Config.preview("barCenter", lists.center)
        Config.preview("barRight", lists.right)
    }

    function beginDrag(id, origin, globalX, globalY) {
        dragId = id
        dragOrigin = origin
        dragX = globalX
        dragY = globalY
        dragVelX = 0
        dragging = true
        updateDropTarget(globalX, globalY)
    }

    function moveDrag(globalX, globalY) {
        if (!dragging) return
        dragVelX = Math.max(-28, Math.min(28, (globalX - dragX) * 0.65))
        dragX = globalX
        dragY = globalY
        updateDropTarget(globalX, globalY)
    }

    function updateDropTarget(gx, gy) {
        // Check if pointer is inside the top bar-editor lanes band
        const bandTop = lanesBar.y - 24
        const bandBottom = lanesBar.y + lanesBar.height + 36
        if (gy >= bandTop && gy <= bandBottom) {
            const zones = [
                { name: "left",   item: leftLane,   list: Config.barLeft },
                { name: "center", item: centerLane, list: Config.barCenter },
                { name: "right",  item: rightLane,  list: Config.barRight }
            ]
            for (let i = 0; i < zones.length; i++) {
                const z = zones[i]
                const p = z.item.mapToItem(rootItem, 0, 0)
                if (gx >= p.x - 10 && gx <= p.x + z.item.width + 10) {
                    hoverZone = z.name
                    // Estimate insertion index based on X position inside lane
                    const relX = gx - p.x - 12
                    const count = z.list.length
                    const approxChipW = count > 0 ? Math.max(70, (z.item.width - 24) / Math.max(1, count)) : 90
                    hoverIndex = Math.max(0, Math.min(count, Math.round(relX / Math.min(115, approxChipW))))
                    return
                }
            }
        }
        hoverZone = dragOrigin !== "dock" ? "remove" : ""
        hoverIndex = -1
    }

    function endDrag() {
        if (!dragging) return
        const id = dragId
        const zone = hoverZone
        const idx = hoverIndex
        dragging = false
        dragId = ""
        hoverZone = ""
        hoverIndex = -1
        dragVelX = 0

        if (zone === "left" || zone === "center" || zone === "right") {
            placeWidget(id, zone, idx)
        } else if (zone === "remove" && dragOrigin !== "dock") {
            placeWidget(id, "", -1)
        }
    }

    // Anchor BELOW the live bar so the real bar at top remains 100% crisp & unblurred!
    anchors { top: true; bottom: true; left: true; right: true }
    margins { top: barBottomY }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-lite-customizer"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    color: "transparent"
    visible: appearSpring.value > 0.01

    Spring { id: appearSpring; target: cust.opened ? 1 : 0; omega: 18; zeta: 0.84 }

    Item {
        id: rootItem
        anchors.fill: parent
        opacity: Math.max(0, Math.min(1, appearSpring.value))

        Item {
            id: keyTrap
            focus: cust.opened
            Keys.onEscapePressed: cust.cancelAndClose()
        }

        // ── Heavy Frosted Blur Covering Everything EXCEPT the Top Bar ──
        Item {
            anchors.fill: parent
            clip: true

            ScreencopyView {
                anchors.left: parent.left
                anchors.right: parent.right
                y: -cust.barBottomY
                height: parent.height + cust.barBottomY
                captureSource: cust.screen
                live: true
                layer.enabled: cust.visible
                layer.effect: MultiEffect {
                    blurEnabled: true
                    blur: 1.0
                    blurMax: 52
                    saturation: 0.2
                }
            }

            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(cust.bgTint.r * 0.28, cust.bgTint.g * 0.28, cust.bgTint.b * 0.28, 0.56)
            }
        }

        // ── TOP INTERACTIVE DROP LANES (mirrors Left / Center / Right of live bar right above!) ──
        RowLayout {
            id: lanesBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.topMargin: 14
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            spacing: 14
            y: 14 - (1 - appearSpring.value) * 24

            component DropLane: Rectangle {
                id: lane
                property string zoneId: ""
                property string title: ""
                property var items: []
                readonly property bool isTarget: cust.dragging && cust.hoverZone === zoneId

                Layout.fillWidth: true
                implicitHeight: Math.max(58, laneFlow.implicitHeight + 28)
                radius: 16
                color: isTarget
                    ? Qt.rgba(cust.accent.r, cust.accent.g, cust.accent.b, 0.22)
                    : Qt.rgba(cust.bgTint.r * 0.35, cust.bgTint.g * 0.35, cust.bgTint.b * 0.35, 0.58)
                border.width: isTarget ? 2 : 1
                border.color: isTarget ? cust.accent : Qt.rgba(1, 1, 1, 0.16)
                scale: isTarget ? 1.015 : 1.0
                Behavior on color { ColorAnimation { duration: 150 } }
                Behavior on border.color { ColorAnimation { duration: 150 } }
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 2.0 } }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: lane.title.toUpperCase()
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            font.letterSpacing: 1.2
                            color: lane.isTarget ? cust.accent : cust.fgDim
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            visible: lane.isTarget
                            text: "Drop to place"
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            color: cust.accent
                        }
                    }

                    Flow {
                        id: laneFlow
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: lane.items
                            Item {
                                id: chipWrap
                                required property string modelData
                                required property int index
                                readonly property var meta: cust.widgetMeta(modelData)
                                readonly property bool beingDragged: cust.dragging && cust.dragId === modelData
                                readonly property bool showGapBefore: lane.isTarget && cust.hoverIndex === index

                                width: chipRect.width + (showGapBefore ? 14 : 0)
                                height: 30
                                Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                                // Glowing insertion indicator bar
                                Rectangle {
                                    visible: chipWrap.showGapBefore
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 4; height: 24; radius: 2
                                    color: cust.accent
                                }

                                    Rectangle {
                                        id: chipRect
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: chipRow.implicitWidth + 18
                                        height: 30
                                        radius: 10
                                        readonly property bool inspected: cust.inspectedId === chipWrap.modelData
                                        opacity: chipWrap.beingDragged ? 0.28 : 1.0
                                        color: inspected ? Qt.rgba(cust.accent.r, cust.accent.g, cust.accent.b, 0.42)
                                             : cm.containsMouse ? Qt.rgba(cust.accent.r, cust.accent.g, cust.accent.b, 0.28)
                                             : Qt.rgba(1, 1, 1, 0.11)
                                        border.width: inspected ? 1.5 : 1
                                        border.color: (inspected || cm.containsMouse) ? cust.accent : Qt.rgba(1, 1, 1, 0.18)
                                        scale: cm.pressed ? 0.92 : cm.containsMouse ? 1.06 : 1.0
                                        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 2.2 } }
                                        Behavior on opacity { NumberAnimation { duration: 140 } }

                                        Row {
                                            id: chipRow
                                            anchors.centerIn: parent
                                            spacing: 6
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: chipWrap.meta.glyph
                                                font.family: Theme.fontFamily; font.pixelSize: 12; color: cust.accent
                                            }
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: chipWrap.meta.name
                                                font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.Medium; color: cust.fg
                                            }
                                        }

                                        MouseArea {
                                            id: cm
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                            property real pressX: 0
                                            property real pressY: 0
                                            property bool movedEnough: false
                                            onPressed: m => {
                                                pressX = m.x; pressY = m.y; movedEnough = false
                                                const p = mapToItem(rootItem, m.x, m.y)
                                                cust.beginDrag(chipWrap.modelData, lane.zoneId, p.x, p.y)
                                            }
                                            onPositionChanged: m => {
                                                if (!pressed) return
                                                if (Math.hypot(m.x - pressX, m.y - pressY) > 6) movedEnough = true
                                                const p = mapToItem(rootItem, m.x, m.y)
                                                cust.moveDrag(p.x, p.y)
                                            }
                                            onReleased: {
                                                if (!movedEnough) {
                                                    cust.dragging = false
                                                    cust.dragId = ""
                                                    cust.hoverZone = ""
                                                    cust.inspectedId = (cust.inspectedId === chipWrap.modelData) ? "" : chipWrap.modelData
                                                    cust.activeBtnTab = "leftClick"
                                                } else {
                                                    cust.endDrag()
                                                }
                                            }
                                            onCanceled: cust.endDrag()
                                        }
                                    }
                            }
                        }

                        // Trailing insertion bar when dropping at end of lane
                        Rectangle {
                            visible: lane.isTarget && cust.hoverIndex >= lane.items.length
                            width: 4; height: 24; radius: 2
                            color: cust.accent
                        }

                        Text {
                            visible: lane.items.length === 0 && !lane.isTarget
                            text: "Drop widgets here"
                            font.family: Theme.fontFamily; font.pixelSize: 11
                            color: cust.fgDim; opacity: 0.55
                        }
                    }
                }
            }

            DropLane { id: leftLane;   zoneId: "left";   title: "Left";   items: Config.barLeft }
            DropLane { id: centerLane; zoneId: "center"; title: "Center"; items: Config.barCenter }
            DropLane { id: rightLane;  zoneId: "right";  title: "Right";  items: Config.barRight }
        }

        // ── Center Hint / Drag-to-Remove Pill ──
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: lanesBar.bottom
            anchors.topMargin: 18
            width: hintTxt.implicitWidth + 32
            height: 34
            radius: 17
            color: (cust.dragging && cust.hoverZone === "remove")
                ? Qt.rgba(cust.crit.r, cust.crit.g, cust.crit.b, 0.30)
                : Qt.rgba(cust.bgTint.r * 0.35, cust.bgTint.g * 0.35, cust.bgTint.b * 0.35, 0.55)
            border.width: 1
            border.color: (cust.dragging && cust.hoverZone === "remove") ? cust.crit : Qt.rgba(1, 1, 1, 0.14)
            Behavior on color { ColorAnimation { duration: 150 } }
            Behavior on border.color { ColorAnimation { duration: 150 } }

            Text {
                id: hintTxt
                anchors.centerIn: parent
                text: (cust.dragging && cust.hoverZone === "remove")
                    ? "\uF1F8  Release here to remove from bar"
                    : "Drag widgets onto Left/Center/Right · Click any placed widget above to customize its clicks & features"
                font.family: Theme.fontFamily
                font.pixelSize: 11
                color: (cust.dragging && cust.hoverZone === "remove") ? "#ffffff" : cust.fgDim
            }
        }

        // ── PER-WIDGET INSPECTOR CARD (click any bar chip to customize clicks, scale & features!) ──
        Rectangle {
            id: inspector
            visible: cust.inspectedId !== "" && !cust.dragging
            readonly property var meta: cust.widgetMeta(cust.inspectedId)
            readonly property real maxH: Math.max(240, rootItem.height - lanesBar.height - dock.height - 104)
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: lanesBar.bottom
            anchors.topMargin: 58
            width: Math.min(parent.width - 80, 700)
            height: Math.min(inspCol.implicitHeight + 32, maxH)
            radius: 20
            color: Qt.rgba(cust.bgTint.r * 0.30, cust.bgTint.g * 0.30, cust.bgTint.b * 0.30, 0.86)
            border.width: 1
            border.color: Qt.rgba(cust.accent.r, cust.accent.g, cust.accent.b, 0.55)
            scale: visible ? 1.0 : 0.94
            Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 2.0 } }

            Flickable {
                anchors.fill: parent
                anchors.margins: 16
                contentWidth: width
                contentHeight: inspCol.implicitHeight
                clip: true

                ColumnLayout {
                    id: inspCol
                    width: parent.width
                    spacing: 11

                    // Inspector header
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        Text { text: inspector.meta.glyph; font.family: Theme.fontFamily; font.pixelSize: 16; color: cust.accent }
                        Text { text: inspector.meta.name + " Settings"; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.Bold; color: cust.fg }
                        Item { Layout.fillWidth: true }
                        Rectangle {
                            width: 84; height: 26; radius: 13
                            color: irM.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)
                            Text { anchors.centerIn: parent; text: "Reset"; font.family: Theme.fontFamily; font.pixelSize: 10; color: cust.fg }
                            MouseArea {
                                id: irM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Config.resetWidgetOpts(cust.inspectedId)
                                    if (cust.inspectedId === "clock") {
                                        Config.preview("timeFormat", "")
                                        Config.preview("dateFormat", "")
                                    }
                                }
                            }
                        }
                        Rectangle {
                            width: 26; height: 26; radius: 13
                            color: icM.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)
                            Text { anchors.centerIn: parent; text: "\uF00D"; font.family: Theme.fontFamily; font.pixelSize: 10; color: cust.fg }
                            MouseArea { id: icM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cust.inspectedId = "" }
                        }
                    }

                    // Per-widget Button Scale & Icon Scale sliders
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        component ScalePill: Rectangle {
                            id: sp
                            property string title: ""
                            property real val: 1.0
                            signal adjusted(real next)
                            Layout.fillWidth: true
                            height: 34; radius: 12
                            color: Qt.rgba(1, 1, 1, 0.06)
                            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.10)

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10; anchors.rightMargin: 10
                                spacing: 8
                                Text {
                                    text: sp.title
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.Medium; color: cust.fgDim
                                }
                                // Draggable slider track
                                Item {
                                    id: sTrack
                                    Layout.fillWidth: true
                                    height: 20
                                    readonly property real frac: Math.max(0, Math.min(1, (sp.val - 0.6) / 1.2))

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width; height: 5; radius: 2.5
                                        color: Qt.rgba(1, 1, 1, 0.14)
                                        Rectangle {
                                            width: parent.width * sTrack.frac; height: parent.height; radius: 2.5
                                            color: cust.accent
                                        }
                                    }
                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: Math.max(0, Math.min(parent.width - width, parent.width * sTrack.frac - width / 2))
                                        width: 13; height: 13; radius: 6.5
                                        color: "#ffffff"
                                        border.width: 2; border.color: cust.accent
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        function setFromX(mx) {
                                            const f = Math.max(0, Math.min(1, mx / Math.max(1, width)))
                                            const v = Math.round((0.6 + f * 1.2) * 20) / 20
                                            sp.adjusted(v)
                                        }
                                        onPressed: m => setFromX(m.x)
                                        onPositionChanged: m => { if (pressed) setFromX(m.x) }
                                    }
                                }
                                Text {
                                    text: Math.round(sp.val * 100) + "%"
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.DemiBold; color: cust.fg
                                    Layout.minimumWidth: 34; horizontalAlignment: Text.AlignRight
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: sp.adjusted(1.0) }
                                }
                            }
                        }

                        ScalePill {
                            title: "Button Scale"
                            val: Config.widgetScale(cust.inspectedId)
                            onAdjusted: v => Config.previewWidgetOpt(cust.inspectedId, "scale", v)
                        }
                        ScalePill {
                            visible: cust.inspectedId !== "clock"
                            title: "Icon Scale"
                            val: Config.widgetIconScale(cust.inspectedId)
                            onAdjusted: v => Config.previewWidgetOpt(cust.inspectedId, "iconScale", v)
                        }
                    }

                    // Custom Time & Date Format editor (shown when inspecting Clock)
                    ColumnLayout {
                        visible: cust.inspectedId === "clock"
                        Layout.fillWidth: true
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            // Time format input
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "TIME FORMAT"; font.family: Theme.fontFamily; font.pixelSize: 9; font.weight: Font.Bold; font.letterSpacing: 1.0; color: cust.fgDim }
                                    Item { Layout.fillWidth: true }
                                    Repeater {
                                        model: [
                                            { label: "Auto", fmt: "" },
                                            { label: "12h:s", fmt: "h:mm:ss AP" },
                                            { label: "24h", fmt: "HH:mm" },
                                            { label: "24h:s", fmt: "HH:mm:ss" }
                                        ]
                                        Rectangle {
                                            required property var modelData
                                            readonly property bool sel: Config.timeFormat === modelData.fmt
                                            width: tpL.implicitWidth + 10; height: 18; radius: 9
                                            color: sel ? Qt.rgba(cust.accent.r, cust.accent.g, cust.accent.b, 0.36) : Qt.rgba(1, 1, 1, 0.08)
                                            Text { id: tpL; anchors.centerIn: parent; text: modelData.label; font.family: Theme.fontFamily; font.pixelSize: 9; color: sel ? cust.fg : cust.fgDim }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Config.preview("timeFormat", modelData.fmt) }
                                        }
                                    }
                                }
                                Rectangle {
                                    Layout.fillWidth: true; height: 30; radius: 9
                                    color: Qt.rgba(1, 1, 1, 0.07)
                                    border.width: 1; border.color: timeFmtIn.activeFocus ? cust.accent : Qt.rgba(1, 1, 1, 0.14)
                                    TextInput {
                                        id: timeFmtIn
                                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                        verticalAlignment: Text.AlignVCenter
                                        font.family: Theme.fontFamily; font.pixelSize: 11; color: cust.fg
                                        selectionColor: cust.accent
                                        text: Config.timeFormat
                                        onTextEdited: Config.preview("timeFormat", text)
                                        Keys.onEscapePressed: keyTrap.forceActiveFocus()
                                        Keys.onReturnPressed: keyTrap.forceActiveFocus()
                                    }
                                    Text {
                                        visible: timeFmtIn.text === ""
                                        anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: 10
                                        text: Config.clock24h ? "Default (HH:mm)" : "Default (h:mm AP)"
                                        font.family: Theme.fontFamily; font.pixelSize: 10; color: cust.fgDim; opacity: 0.65
                                    }
                                }
                            }

                            // Date format input
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: "DATE FORMAT"; font.family: Theme.fontFamily; font.pixelSize: 9; font.weight: Font.Bold; font.letterSpacing: 1.0; color: cust.fgDim }
                                    Item { Layout.fillWidth: true }
                                    Repeater {
                                        model: [
                                            { label: "Auto", fmt: "" },
                                            { label: "Short", fmt: "ddd, MMM d" },
                                            { label: "Num", fmt: "MM/dd/yyyy" },
                                            { label: "ISO", fmt: "yyyy-MM-dd" }
                                        ]
                                        Rectangle {
                                            required property var modelData
                                            readonly property bool sel: Config.dateFormat === modelData.fmt
                                            width: dpL.implicitWidth + 10; height: 18; radius: 9
                                            color: sel ? Qt.rgba(cust.accent.r, cust.accent.g, cust.accent.b, 0.36) : Qt.rgba(1, 1, 1, 0.08)
                                            Text { id: dpL; anchors.centerIn: parent; text: modelData.label; font.family: Theme.fontFamily; font.pixelSize: 9; color: sel ? cust.fg : cust.fgDim }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Config.preview("dateFormat", modelData.fmt) }
                                        }
                                    }
                                }
                                Rectangle {
                                    Layout.fillWidth: true; height: 30; radius: 9
                                    color: Qt.rgba(1, 1, 1, 0.07)
                                    border.width: 1; border.color: dateFmtIn.activeFocus ? cust.accent : Qt.rgba(1, 1, 1, 0.14)
                                    TextInput {
                                        id: dateFmtIn
                                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                        verticalAlignment: Text.AlignVCenter
                                        font.family: Theme.fontFamily; font.pixelSize: 11; color: cust.fg
                                        selectionColor: cust.accent
                                        text: Config.dateFormat
                                        onTextEdited: Config.preview("dateFormat", text)
                                        Keys.onEscapePressed: keyTrap.forceActiveFocus()
                                        Keys.onReturnPressed: keyTrap.forceActiveFocus()
                                    }
                                    Text {
                                        visible: dateFmtIn.text === ""
                                        anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: 10
                                        text: "Default (dddd, MMMM d)"
                                        font.family: Theme.fontFamily; font.pixelSize: 10; color: cust.fgDim; opacity: 0.65
                                    }
                                }
                            }
                        }
                    }

                // Widget-specific feature toggles
                Flow {
                    Layout.fillWidth: true
                    spacing: 8

                    component OptChip: Rectangle {
                        property string label: ""
                        property bool on: false
                        signal toggled()
                        width: ol.implicitWidth + 22; height: 28; radius: 14
                        color: on ? Qt.rgba(cust.accent.r, cust.accent.g, cust.accent.b, 0.34) : Qt.rgba(1, 1, 1, 0.07)
                        border.width: 1; border.color: on ? cust.accent : Qt.rgba(1, 1, 1, 0.12)
                        Text { id: ol; anchors.centerIn: parent; text: (parent.on ? "\uF00C  " : "") + parent.label; font.family: Theme.fontFamily; font.pixelSize: 11; color: parent.on ? cust.fg : cust.fgDim }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: parent.toggled() }
                    }

                    OptChip {
                        visible: cust.inspectedId === "cat"
                        label: "Show RAM in CPU panel"
                        on: Config.widgetOpt("cat", "showRam", false)
                        onToggled: Config.previewWidgetOpt("cat", "showRam", !on)
                    }
                    OptChip {
                        visible: cust.inspectedId === "cat"
                        label: "Show CPU % next to cat"
                        on: Config.widgetOpt("cat", "showCpuText", false)
                        onToggled: Config.previewWidgetOpt("cat", "showCpuText", !on)
                    }
                    OptChip {
                        visible: cust.inspectedId === "brightness"
                        label: "Night Light inside Brightness slider"
                        on: Config.widgetOpt("brightness", "showNightLight", true)
                        onToggled: Config.previewWidgetOpt("brightness", "showNightLight", !on)
                    }
                    OptChip {
                        visible: cust.inspectedId === "brightness"
                        label: "Show % on bar"
                        on: Config.widgetOpt("brightness", "showPct", true)
                        onToggled: Config.previewWidgetOpt("brightness", "showPct", !on)
                    }
                    OptChip {
                        visible: cust.inspectedId === "volume"
                        label: "Show % on bar"
                        on: Config.widgetOpt("volume", "showPct", true)
                        onToggled: Config.previewWidgetOpt("volume", "showPct", !on)
                    }
                    OptChip {
                        visible: cust.inspectedId === "network"
                        label: "Show Wi-Fi SSID on bar"
                        on: Config.widgetOpt("network", "showSsid", true)
                        onToggled: Config.previewWidgetOpt("network", "showSsid", !on)
                    }
                    OptChip {
                        visible: cust.inspectedId === "battery"
                        label: "Show % on bar"
                        on: Config.widgetOpt("battery", "showPct", true)
                        onToggled: Config.previewWidgetOpt("battery", "showPct", !on)
                    }
                    OptChip {
                        visible: cust.inspectedId === "clock"
                        label: "Show date on bar"
                        on: Config.widgetOpt("clock", "showDate", true)
                        onToggled: Config.previewWidgetOpt("clock", "showDate", !on)
                    }
                    OptChip {
                        visible: cust.inspectedId === "media"
                        label: "Show album art on bar"
                        on: Config.widgetOpt("media", "showArt", true)
                        onToggled: Config.previewWidgetOpt("media", "showArt", !on)
                    }
                    Repeater {
                        model: cust.inspectedId === "ram" ? [{ id: "gb", label: "Format: GB" }, { id: "pct", label: "Format: %" }, { id: "both", label: "Format: GB + %" }] : []
                        OptChip {
                            required property var modelData
                            label: modelData.label
                            on: Config.widgetOpt("ram", "format", "gb") === modelData.id
                            onToggled: Config.previewWidgetOpt("ram", "format", modelData.id)
                        }
                    }
                }

                // Mouse button action remapping tabs (Left / Right / Middle click)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Text { text: "CUSTOM ACTIONS:"; font.family: Theme.fontFamily; font.pixelSize: 9; font.weight: Font.Bold; font.letterSpacing: 1.0; color: cust.fgDim }
                    Repeater {
                        model: [
                            { id: "leftClick", label: "Left Click" },
                            { id: "rightClick", label: "Right Click" },
                            { id: "middleClick", label: "Middle Click" }
                        ]
                        Rectangle {
                            required property var modelData
                            readonly property bool sel: cust.activeBtnTab === modelData.id
                            width: btLbl.implicitWidth + 18; height: 24; radius: 12
                            color: sel ? cust.accent : Qt.rgba(1, 1, 1, 0.08)
                            Text {
                                id: btLbl; anchors.centerIn: parent; text: modelData.label
                                font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: sel ? Font.DemiBold : Font.Normal
                                color: sel ? Qt.darker(cust.accent, 3.2) : cust.fgDim
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cust.activeBtnTab = modelData.id }
                        }
                    }
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    Repeater {
                        model: cust.actionChoices
                        Rectangle {
                            required property var modelData
                            readonly property bool sel: Config.widgetOpt(cust.inspectedId, cust.activeBtnTab, "default") === modelData.id
                            width: acLbl.implicitWidth + 16; height: 24; radius: 12
                            color: sel ? Qt.rgba(cust.accent.r, cust.accent.g, cust.accent.b, 0.36) : Qt.rgba(1, 1, 1, 0.06)
                            border.width: 1; border.color: sel ? cust.accent : Qt.rgba(1, 1, 1, 0.08)
                            Text {
                                id: acLbl; anchors.centerIn: parent; text: modelData.label
                                font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: sel ? Font.DemiBold : Font.Normal
                                color: sel ? cust.fg : cust.fgDim
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Config.previewWidgetOpt(cust.inspectedId, cust.activeBtnTab, modelData.id)
                                    // Clear any now-incompatible AND selections when primary changes
                                    const allowed = cust.compatibleAnds(modelData.id)
                                    const prevAnd = Config.widgetOpt(cust.inspectedId, cust.activeBtnTab + "And", []) || []
                                    const kept = prevAnd.filter(x => allowed.indexOf(x) >= 0)
                                    Config.previewWidgetOpt(cust.inspectedId, cust.activeBtnTab + "And", kept)
                                }
                            }
                        }
                    }
                }

                // Smart "AND" combo row (only shows actions compatible with the chosen primary action!)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    readonly property string primaryAct: Config.widgetOpt(cust.inspectedId, cust.activeBtnTab, "default")
                    readonly property var compat: cust.compatibleAnds(primaryAct)
                    readonly property var curAnds: Config.widgetOpt(cust.inspectedId, cust.activeBtnTab + "And", []) || []

                    Text {
                        text: "AND (+):"
                        font.family: Theme.fontFamily; font.pixelSize: 9; font.weight: Font.Bold; font.letterSpacing: 1.0; color: cust.accent
                    }

                    Text {
                        visible: parent.compat.length === 0
                        text: "Pick CPU, RAM, Temp, Disk, Net Speed, Brightness, or Volume to combine compatible actions"
                        font.family: Theme.fontFamily; font.pixelSize: 10; color: cust.fgDim; opacity: 0.7
                        elide: Text.ElideRight; Layout.fillWidth: true
                    }

                    Flow {
                        visible: parent.compat.length > 0
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: parent.parent.compat
                            Rectangle {
                                required property string modelData
                                readonly property bool on: (Config.widgetOpt(cust.inspectedId, cust.activeBtnTab + "And", []) || []).indexOf(modelData) >= 0
                                width: andL.implicitWidth + 18; height: 24; radius: 12
                                color: on ? Qt.rgba(cust.accent.r, cust.accent.g, cust.accent.b, 0.36) : Qt.rgba(1, 1, 1, 0.06)
                                border.width: 1; border.color: on ? cust.accent : Qt.rgba(1, 1, 1, 0.12)
                                Text {
                                    id: andL; anchors.centerIn: parent
                                    text: (parent.on ? "\uF00C " : "+ ") + cust.actionLabel(modelData)
                                    font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: parent.on ? Font.DemiBold : Font.Normal
                                    color: parent.on ? cust.fg : cust.fgDim
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: cust.toggleAndAction(cust.inspectedId, cust.activeBtnTab, modelData)
                                }
                            }
                        }
                    }
                }
            }
            }
        }

        // ── BOTTOM FLOATING FROSTED-GLASS WIDGET DOCK ──
        Rectangle {
            id: dock
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 22 - (1 - appearSpring.value) * 90
            width: Math.min(parent.width - 48, 980)
            implicitHeight: dockCol.implicitHeight + 36
            radius: 24
            color: Qt.rgba(cust.bgTint.r * 0.35, cust.bgTint.g * 0.35, cust.bgTint.b * 0.35, 0.72)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.16)

            ColumnLayout {
                id: dockCol
                anchors.fill: parent
                anchors.margins: 18
                spacing: 14

                // Dock Header + Quick Bar Tweaks + Action Buttons
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Text {
                        text: "\uF0C9  Customize Bar"
                        font.family: Theme.fontFamily
                        font.pixelSize: 16
                        font.weight: Font.Bold
                        color: cust.fg
                    }

                    // Quick inline Hover / Float / Scale / Radius steppers
                    Row {
                        spacing: 8
                        Rectangle {
                            width: hovLbl.implicitWidth + 16; height: 28; radius: 14
                            color: Config.hoverEffect ? Qt.rgba(cust.accent.r, cust.accent.g, cust.accent.b, 0.30) : Qt.rgba(1, 1, 1, 0.07)
                            border.width: 1; border.color: Config.hoverEffect ? cust.accent : Qt.rgba(1, 1, 1, 0.1)
                            Text { id: hovLbl; anchors.centerIn: parent; text: "Hover " + (Config.hoverEffect ? "On" : "Off"); font.family: Theme.fontFamily; font.pixelSize: 10; color: cust.fg }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Config.preview("hoverEffect", !Config.hoverEffect) }
                        }
                        Repeater {
                            model: [
                                { label: "Scale " + Math.round(Config.scaleOffset * 100) + "%", minus: () => Config.preview("scaleOffset", Math.max(0.75, Math.round((Config.scaleOffset - 0.05) * 20) / 20)), plus: () => Config.preview("scaleOffset", Math.min(1.4, Math.round((Config.scaleOffset + 0.05) * 20) / 20)) },
                                { label: "Float " + Config.barMarginTop + "px", minus: () => Config.preview("barMarginTop", Math.max(0, Config.barMarginTop - 2)), plus: () => Config.preview("barMarginTop", Math.min(24, Config.barMarginTop + 2)) },
                                { label: "Radius " + Config.barRadius + "px", minus: () => Config.preview("barRadius", Math.max(0, Config.barRadius - 2)), plus: () => Config.preview("barRadius", Math.min(16, Config.barRadius + 2)) }
                            ]
                            Rectangle {
                                required property var modelData
                                width: stRow.implicitWidth + 12
                                height: 28
                                radius: 14
                                color: Qt.rgba(1, 1, 1, 0.07)
                                border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.1)
                                Row {
                                    id: stRow
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Text {
                                        text: "−"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Bold; color: cust.accent
                                        MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: modelData.minus() }
                                    }
                                    Text { text: modelData.label; font.family: Theme.fontFamily; font.pixelSize: 10; color: cust.fg }
                                    Text {
                                        text: "+"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Bold; color: cust.accent
                                        MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: modelData.plus() }
                                    }
                                }
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        width: 96; height: 32; radius: 16
                        color: rstM.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)
                        Text { anchors.centerIn: parent; text: "Reset Layout"; font.family: Theme.fontFamily; font.pixelSize: 11; color: cust.fg }
                        MouseArea { id: rstM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cust.resetLayout() }
                    }

                    Rectangle {
                        width: 74; height: 32; radius: 16
                        color: canM.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.08)
                        Text { anchors.centerIn: parent; text: "Cancel"; font.family: Theme.fontFamily; font.pixelSize: 11; color: cust.fg }
                        MouseArea { id: canM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cust.cancelAndClose() }
                    }

                    Rectangle {
                        width: 78; height: 32; radius: 16
                        color: cust.accent
                        scale: savM.pressed ? 0.92 : savM.containsMouse ? 1.06 : 1.0
                        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
                        Text { anchors.centerIn: parent; text: "Save"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Bold; color: Qt.darker(cust.accent, 3.2) }
                        MouseArea { id: savM; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: cust.saveAndClose() }
                    }
                }

                // 15 Draggable Widget Cards Grid (5 columns × 3 rows)
                GridLayout {
                    Layout.fillWidth: true
                    columns: 5
                    rowSpacing: 10
                    columnSpacing: 10

                    Repeater {
                        model: cust.catalog
                        Rectangle {
                            id: card
                            required property var modelData
                            readonly property bool activeOnBar: cust.isOnBar(modelData.id)
                            Layout.fillWidth: true
                            implicitHeight: 62
                            radius: 14
                            color: activeOnBar
                                ? Qt.rgba(cust.accent.r, cust.accent.g, cust.accent.b, 0.18)
                                : (dm.containsMouse ? Qt.rgba(1, 1, 1, 0.13) : Qt.rgba(1, 1, 1, 0.07))
                            border.width: 1
                            border.color: activeOnBar
                                ? Qt.rgba(cust.accent.r, cust.accent.g, cust.accent.b, 0.55)
                                : (dm.containsMouse ? Qt.rgba(1, 1, 1, 0.24) : Qt.rgba(1, 1, 1, 0.09))
                            scale: dm.pressed ? 0.93 : dm.containsMouse ? 1.05 : 1.0
                            Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 2.4 } }
                            Behavior on color { ColorAnimation { duration: 140 } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 34; Layout.preferredHeight: 34; radius: 10
                                    color: Qt.rgba(cust.accent.r, cust.accent.g, cust.accent.b, activeOnBar ? 0.30 : 0.14)
                                    Text {
                                        anchors.centerIn: parent
                                        text: card.modelData.glyph
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 15
                                        color: cust.accent
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    RowLayout {
                                        Layout.fillWidth: true
                                        Text {
                                            text: card.modelData.name
                                            font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold; color: cust.fg
                                            elide: Text.ElideRight; Layout.fillWidth: true
                                        }
                                        Text {
                                            visible: card.activeOnBar
                                            text: "\uF00C"
                                            font.family: Theme.fontFamily; font.pixelSize: 10; color: cust.accent
                                        }
                                    }
                                    Text {
                                        text: card.modelData.desc
                                        font.family: Theme.fontFamily; font.pixelSize: 9; color: cust.fgDim
                                        elide: Text.ElideRight; Layout.fillWidth: true
                                    }
                                }
                            }

                            MouseArea {
                                id: dm
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                property real pressX: 0
                                property real pressY: 0
                                property bool movedEnough: false
                                onPressed: m => {
                                    pressX = m.x; pressY = m.y; movedEnough = false
                                    const p = mapToItem(rootItem, m.x, m.y)
                                    cust.beginDrag(card.modelData.id, "dock", p.x, p.y)
                                }
                                onPositionChanged: m => {
                                    if (!pressed) return
                                    if (Math.hypot(m.x - pressX, m.y - pressY) > 6) movedEnough = true
                                    const p = mapToItem(rootItem, m.x, m.y)
                                    cust.moveDrag(p.x, p.y)
                                }
                                onReleased: {
                                    if (!movedEnough) {
                                        // Quick click toggles widget onto/off the right side of the bar
                                        cust.dragging = false
                                        cust.dragId = ""
                                        cust.hoverZone = ""
                                        if (card.activeOnBar) cust.placeWidget(card.modelData.id, "", -1)
                                        else cust.placeWidget(card.modelData.id, "right", -1)
                                    } else {
                                        cust.endDrag()
                                    }
                                }
                                onCanceled: cust.endDrag()
                            }
                        }
                    }
                }
            }
        }

        // ── Floating Tactile Drag Ghost Pill (velocity-tilted + glowing shadow) ──
        Rectangle {
            id: ghost
            visible: cust.dragging && cust.dragId !== ""
            readonly property var meta: cust.widgetMeta(cust.dragId)
            readonly property bool removing: cust.hoverZone === "remove"
            x: cust.dragX - width / 2
            y: cust.dragY - height / 2
            z: 100
            width: ghostRow.implicitWidth + 24
            height: 36
            radius: 18
            color: removing ? cust.crit : cust.accent
            scale: visible ? 1.12 : 0.85
            rotation: cust.dragVelX * 0.45
            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack; easing.overshoot: 2.5 } }
            Behavior on rotation { NumberAnimation { duration: 90 } }
            Behavior on color { ColorAnimation { duration: 140 } }
            layer.enabled: visible
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: ghost.removing ? cust.crit : cust.accent
                shadowBlur: 0.9
                shadowOpacity: 0.75
                shadowHorizontalOffset: 0
                shadowVerticalOffset: 4
            }

            Row {
                id: ghostRow
                anchors.centerIn: parent
                spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: ghost.removing ? "\uF1F8" : ghost.meta.glyph
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    color: ghost.removing ? "#ffffff" : Qt.darker(cust.accent, 3.2)
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: ghost.removing ? ("Remove " + ghost.meta.name) : ghost.meta.name
                    font.family: Theme.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: ghost.removing ? "#ffffff" : Qt.darker(cust.accent, 3.2)
                }
            }
        }
    }
}
