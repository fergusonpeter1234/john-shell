pragma Singleton
import QtQuick
import Quickshell.Io

// Detects the running Linux distribution from /etc/os-release and returns its Nerd Font glyph.
QtObject {
    id: root

    property string distroId: "linux"
    property string distroName: "Linux"

    readonly property var glyphs: ({
        arch: "\uF303",
        cachyos: "\uF303",
        endeavouros: "\uF322",
        manjaro: "\uF312",
        gentoo: "\uF30D",
        exherbo: "\uF17C",
        nixos: "\uF313",
        fedora: "\uF30A",
        ubuntu: "\uF31B",
        debian: "\uF306",
        linuxmint: "\uF30E",
        pop: "\uF32A",
        opensuse: "\uF314",
        alpine: "\uF300",
        void: "\uF32E",
        kali: "\uF327",
        rocky: "\uF32B",
        centos: "\uF304",
        elementary: "\uF309",
        zorin: "\uF32F",
        linux: "\uF17C"
    })

    readonly property string glyph: glyphs[distroId] ?? glyphs.linux

    property FileView osRelease: FileView {
        path: "/etc/os-release"
        blockLoading: true
        printErrors: false
        Component.onCompleted: parse(text())
        onLoaded: parse(text())

        function parse(raw) {
            if (!raw) return
            let id = ""
            let idLike = ""
            let pretty = ""
            for (const line of raw.split("\n")) {
                const m = line.match(/^([A-Z_]+)=(.*)$/)
                if (!m) continue
                const val = m[2].replace(/^["']|["']$/g, "").trim()
                if (m[1] === "ID") id = val.toLowerCase()
                else if (m[1] === "ID_LIKE") idLike = val.toLowerCase()
                else if (m[1] === "PRETTY_NAME") pretty = val
            }
            if (pretty) root.distroName = pretty
            if (id && root.glyphs[id] !== undefined) {
                root.distroId = id
            } else if (idLike) {
                for (const parent of idLike.split(/\s+/)) {
                    if (root.glyphs[parent] !== undefined) {
                        root.distroId = parent
                        return
                    }
                }
                root.distroId = id || "linux"
            } else {
                root.distroId = id || "linux"
            }
        }
    }
}
