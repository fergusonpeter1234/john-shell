//@ pragma Env QT_FFMPEG_ENCODING_HW_DEVICE_TYPES=,
//@ pragma Env QSG_RENDER_LOOP=threaded

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtMultimedia

// Lightweight image & looping video wallpaper player (auto-pauses behind fullscreen).
// Also handles IPC calls for instant switching without relying solely on file watch events.
ShellRoot {
    id: root

    property string path: ""
    property bool paused: false
    readonly property bool isVideo: /\.(mp4|mkv|webm|mov|gif)$/i.test(path)

    function fileUrl(p) {
        return "file://" + p.split("/").map(encodeURIComponent).join("/")
    }

    function applyPath(p) {
        const clean = (p ?? "").trim()
        if (clean === "") return
        path = clean
    }

    FileView {
        id: wallFile
        path: Quickshell.env("HOME") + "/.cache/quickshell-lite/wallpaper"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.applyPath(text())
        Component.onCompleted: root.applyPath(text())
    }

    IpcHandler {
        target: "wallpaper"
        function open(p: string): void { root.applyPath(p) }
        function pause(on: bool): void { root.paused = on }
        function current(): string { return root.path }
        function quit(): void { Qt.quit() }
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: win
            required property var modelData
            readonly property bool isHypr: (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ?? "") !== ""
            readonly property var monitor: isHypr ? Hyprland.monitorFor(modelData) : null
            readonly property bool covered: root.paused || (isHypr && (monitor?.activeWorkspace?.hasFullscreen ?? false))

            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "quickshell-lite-wallpaper"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            color: "#141314"

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: Quickshell.execDetached([
                    "qs", "-p", Quickshell.env("HOME") + "/.config/quickshell-lite/shell.qml",
                    "ipc", "call", "shell", "toggle", "wallpapers"
                ])
            }

            Image {
                anchors.fill: parent
                visible: !root.isVideo && root.path !== ""
                source: (!root.isVideo && root.path !== "") ? root.fileUrl(root.path) : ""
                sourceSize: Qt.size(win.width * win.modelData.devicePixelRatio, win.height * win.modelData.devicePixelRatio)
                asynchronous: true
                autoTransform: true
                retainWhileLoading: true
                fillMode: Image.PreserveAspectCrop
            }

            Loader {
                id: vidLoader
                anchors.fill: parent
                active: root.isVideo && root.path !== ""
                sourceComponent: VideoOutput {
                    id: out
                    fillMode: VideoOutput.PreserveAspectCrop
                    readonly property bool covered: win.covered
                    onCoveredChanged: covered ? player.pause() : player.play()

                    MediaPlayer {
                        id: player
                        source: root.isVideo ? root.fileUrl(root.path) : ""
                        videoOutput: out
                        loops: MediaPlayer.Infinite
                        autoPlay: !out.covered
                        onSourceChanged: {
                            if (source != "") {
                                if (out.covered) pause()
                                else play()
                            }
                        }
                        onErrorOccurred: (e, msg) => console.warn("wallpaper:", msg)
                    }
                }
            }
        }
    }
}
