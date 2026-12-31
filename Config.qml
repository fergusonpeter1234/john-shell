pragma Singleton
import QtQuick
import Quickshell.Io

// Live-reloading user preferences for quickshell-lite (stored in config.json).
// Supports staged `trial` edits for live bar preview with Save / Cancel / Reset.
QtObject {
    id: root

    property var defaults: ({
        barOpacity: 0.34,
        barBlur: true,
        panelOpacity: 0.52,
        scaleOffset: 1.0,
        barRadius: 0,
        barMarginTop: 0,
        barMarginBottom: 0,
        barMarginX: 0,
        widgetSpacing: 12,
        iconGap: 6,
        workspaces: 9,
        workspaceStyle: "active-icon",
        clock24h: false,
        timeFormat: "",
        dateFormat: "",
        showCat: true,
        showMedia: true,
        showBattery: true,
        blurEnabled: true,
        blurSize: 8,
        blurPasses: 4,
        blurVibrancy: 0.98,
        dpi: 96,
        cursorTheme: "Adwaita",
        cursorSize: 24,
        nightLight: false,
        nightLightTemp: 4000,
        monitorScales: ({}),
        powerAnimation: "crt",
        powerAnimSpeed: 1.0,
        hoverEffect: true,
        barLeft: ["logo", "workspaces"],
        barCenter: ["cat", "clock"],
        barRight: ["media", "network", "battery", "volume"],
        widgetConfig: ({})
    })
    property var saved: ({})
    property var trial: ({})

    readonly property bool hasTrial: Object.keys(trial).length > 0

    readonly property real barOpacity: Number(val("barOpacity"))
    readonly property bool barBlur: val("barBlur") !== false
    readonly property real panelOpacity: Number(val("panelOpacity"))
    readonly property real scaleOffset: Number(val("scaleOffset"))
    readonly property int barRadius: Math.round(Number(val("barRadius")))
    readonly property int barMarginTop: Math.max(0, Math.min(32, Math.round(Number(val("barMarginTop")))))
    readonly property int barMarginBottom: Math.max(0, Math.min(32, Math.round(Number(val("barMarginBottom")))))
    readonly property int barMarginX: Math.max(0, Math.min(48, Math.round(Number(val("barMarginX")))))
    readonly property int widgetSpacing: Math.round(Number(val("widgetSpacing")))
    readonly property int iconGap: Math.round(Number(val("iconGap")))
    readonly property int workspaces: Math.max(1, Math.min(10, Math.round(Number(val("workspaces")))))
    readonly property string workspaceStyle: String(val("workspaceStyle") || "active-icon")
    readonly property bool clock24h: val("clock24h") === true
    readonly property string timeFormat: String(val("timeFormat") || "")
    readonly property string dateFormat: String(val("dateFormat") || "")
    readonly property bool showCat: val("showCat") !== false
    readonly property bool showMedia: val("showMedia") !== false
    readonly property bool showBattery: val("showBattery") !== false
    readonly property bool blurEnabled: val("blurEnabled") !== false
    readonly property int blurSize: Math.max(1, Math.min(20, Math.round(Number(val("blurSize")))))
    readonly property int blurPasses: Math.max(1, Math.min(6, Math.round(Number(val("blurPasses")))))
    readonly property real blurVibrancy: Math.max(0, Math.min(1, Number(val("blurVibrancy"))))
    readonly property int dpi: Math.max(72, Math.min(240, Math.round(Number(val("dpi")))))
    readonly property string cursorTheme: String(val("cursorTheme") || "Adwaita")
    readonly property int cursorSize: Math.max(16, Math.min(48, Math.round(Number(val("cursorSize")))))
    readonly property bool nightLight: val("nightLight") === true
    readonly property int nightLightTemp: Math.max(2000, Math.min(6500, Math.round(Number(val("nightLightTemp")))))
    readonly property var monitorScales: val("monitorScales") || ({})
    readonly property string powerAnimation: {
        const s = String(val("powerAnimation") || "crt")
        return (s === "crt" || s === "fade" || s === "off") ? s : "crt"
    }
    readonly property real powerAnimSpeed: Math.max(0.5, Math.min(2.0, Number(val("powerAnimSpeed") || 1.0)))
    readonly property bool hoverEffect: val("hoverEffect") !== false
    readonly property var barLeft: Array.isArray(val("barLeft")) ? val("barLeft") : defaults.barLeft
    readonly property var barCenter: Array.isArray(val("barCenter")) ? val("barCenter") : defaults.barCenter
    readonly property var barRight: Array.isArray(val("barRight")) ? val("barRight") : defaults.barRight
    readonly property var widgetConfig: val("widgetConfig") || ({})

    function widgetOpt(widgetId, key, fallback) {
        const cfg = widgetConfig[widgetId]
        return (cfg && cfg[key] !== undefined) ? cfg[key] : fallback
    }

    function widgetScale(widgetId) {
        const v = Number(widgetOpt(widgetId, "scale", 1.0))
        return isNaN(v) ? 1.0 : Math.max(0.6, Math.min(1.8, v))
    }

    function widgetIconScale(widgetId) {
        const v = Number(widgetOpt(widgetId, "iconScale", 1.0))
        return isNaN(v) ? 1.0 : Math.max(0.6, Math.min(1.8, v))
    }

    function previewWidgetOpt(widgetId, key, value) {
        const nextAll = Object.assign({}, widgetConfig)
        const nextOne = Object.assign({}, nextAll[widgetId] || ({}))
        nextOne[key] = value
        nextAll[widgetId] = nextOne
        preview("widgetConfig", nextAll)
    }

    function resetWidgetOpts(widgetId) {
        const nextAll = Object.assign({}, widgetConfig)
        delete nextAll[widgetId]
        preview("widgetConfig", nextAll)
    }

    function val(key) {
        if (trial[key] !== undefined) return trial[key]
        return saved[key] !== undefined ? saved[key] : defaults[key]
    }

    function preview(key, value) {
        const next = Object.assign({}, trial)
        next[key] = value
        trial = next
    }

    function commitTrial() {
        if (!hasTrial) return
        const next = Object.assign({}, saved, trial)
        saved = next
        trial = ({})
        file.setText(JSON.stringify(next, null, 2) + "\n")
    }

    function discardTrial() {
        trial = ({})
    }

    function set(key, value) {
        const next = Object.assign({}, saved)
        next[key] = value
        saved = next
        file.setText(JSON.stringify(next, null, 2) + "\n")
    }

    function resetAll() {
        trial = ({})
        saved = ({})
        file.setText("{}\n")
    }

    property FileView file: FileView {
        path: Qt.resolvedUrl("./config.json")
        blockLoading: true
        atomicWrites: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const parsed = JSON.parse(text() || "{}")
                if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) root.saved = parsed
            } catch (e) {
                console.warn("Config.qml:", e.message)
            }
        }
    }
}
