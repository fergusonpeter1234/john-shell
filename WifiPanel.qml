import QtQuick
import QtQuick.Layouts

// Centered morphing Wi-Fi selector panel (nmcli).
Item {
    id: root

    required property var wifi
    property real uiScale: 1.0
    property string promptSsid: ""
    property string promptPassword: ""

    signal dismissed()

    implicitWidth: Math.round(370 * uiScale)
    implicitHeight: Math.min(Math.round(420 * uiScale), col.implicitHeight + Math.round(32 * uiScale))

    function reset() {
        Deps.refresh()
        promptSsid = ""
        promptPassword = ""
        wifi.reset()
        root.forceActiveFocus()
    }

    Keys.onEscapePressed: {
        if (promptSsid !== "") { promptSsid = ""; promptPassword = ""; root.forceActiveFocus() }
        else dismissed()
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 16
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                text: root.wifi.icon
                font.family: Theme.fontFamily
                font.pixelSize: 15
                color: root.wifi.connected ? Theme.colors.good : Theme.colors.muted
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Text { text: "Wi-Fi"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.colors.fg }
                Text {
                    text: !Deps.hasNmcli ? "Install networkmanager (nmcli) to use"
                        : !root.wifi.enabled ? "Off"
                        : root.wifi.connectingSsid !== "" ? "Connecting to " + root.wifi.connectingSsid + "…"
                        : root.wifi.connected ? root.wifi.ssid + " (" + root.wifi.signal + "%)"
                        : "Disconnected"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    color: Theme.colors.muted
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }

            Rectangle {
                width: 26; height: 26; radius: 7
                enabled: Deps.hasNmcli
                opacity: Deps.hasNmcli ? 1.0 : 0.42
                color: refMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                Text { anchors.centerIn: parent; text: "\uF021"; font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.colors.fg; opacity: root.wifi.scanning ? 0.45 : 1 }
                MouseArea { id: refMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.wifi.refresh(true) }
            }

            Rectangle {
                width: 42; height: 22; radius: 11
                enabled: Deps.hasNmcli
                opacity: Deps.hasNmcli ? 1.0 : 0.42
                color: root.wifi.enabled ? Theme.colors.accent : Qt.rgba(1, 1, 1, 0.15)
                Behavior on color { ColorAnimation { duration: 160 } }
                Rectangle {
                    width: 16; height: 16; radius: 8
                    anchors.verticalCenter: parent.verticalCenter
                    x: root.wifi.enabled ? parent.width - width - 3 : 3
                    color: root.wifi.enabled ? Theme.colors.accentText : Theme.colors.fg
                    Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.wifi.toggleRadio() }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            visible: root.wifi.errorText !== ""
            implicitHeight: errTxt.implicitHeight + 10
            radius: 7
            color: Qt.rgba(1, 0.3, 0.3, 0.2)
            Text { id: errTxt; anchors.fill: parent; anchors.margins: 6; text: root.wifi.errorText; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.colors.crit; wrapMode: Text.WordWrap }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: Theme.colors.fg; opacity: 0.12 }

        Text {
            Layout.fillWidth: true
            visible: !root.wifi.enabled || root.wifi.networks.length === 0
            text: !root.wifi.enabled ? "Turn Wi-Fi on to see networks." : root.wifi.scanning ? "Scanning…" : "No networks found."
            font.family: Theme.fontFamily
            font.pixelSize: 11
            color: Theme.colors.muted
            horizontalAlignment: Text.AlignHCenter
            topPadding: 12; bottomPadding: 12
        }

        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(260, contentHeight)
            visible: root.wifi.enabled && root.wifi.networks.length > 0
            clip: true
            spacing: 4
            model: root.wifi.networks

            delegate: Rectangle {
                id: rowBg
                required property var modelData
                readonly property bool isPrompt: root.promptSsid === modelData.ssid
                width: list.width
                height: isPrompt ? (inner.implicitHeight + actRow.implicitHeight + 20) : (inner.implicitHeight + 12)
                radius: 7
                color: modelData.active ? Qt.rgba(1, 1, 1, 0.13) : rm.containsMouse ? Qt.rgba(1, 1, 1, 0.07) : "transparent"

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 6

                    RowLayout {
                        id: inner
                        Layout.fillWidth: true
                        spacing: 8
                        Text { text: "\uF1EB"; font.family: Theme.fontFamily; font.pixelSize: 12; color: modelData.active ? Theme.colors.good : modelData.signal >= 60 ? Theme.colors.fg : Theme.colors.muted }
                        Text { Layout.fillWidth: true; text: modelData.ssid; font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.colors.fg; elide: Text.ElideRight }
                        Text { visible: modelData.secure && !modelData.active; text: "\uF023"; font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.colors.muted }
                        Text { text: modelData.active ? "Connected" : (modelData.signal + "%"); font.family: Theme.fontFamily; font.pixelSize: 10; color: modelData.active ? Theme.colors.good : Theme.colors.muted }
                    }

                    RowLayout {
                        id: actRow
                        visible: rowBg.isPrompt
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            visible: !modelData.active
                            Layout.fillWidth: true
                            height: 26; radius: 6
                            color: Qt.rgba(0, 0, 0, 0.35)
                            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.2)
                            TextInput {
                                id: pw
                                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                echoMode: TextInput.Password
                                font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.colors.fg
                                text: root.promptPassword
                                onTextEdited: root.promptPassword = text
                                onAccepted: { root.wifi.connectTo(modelData.ssid, root.promptPassword); root.promptSsid = ""; root.promptPassword = "" }
                            }
                        }

                        Rectangle {
                            width: modelData.active ? 86 : 70; height: 26; radius: 6
                            color: modelData.active ? Qt.rgba(1, 0.3, 0.3, 0.26) : Theme.colors.accent
                            Text { anchors.centerIn: parent; text: modelData.active ? "Disconnect" : "Connect"; font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.DemiBold; color: modelData.active ? Theme.colors.fg : Theme.colors.accentText }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (modelData.active) { root.wifi.disconnect(); root.promptSsid = "" }
                                    else { root.wifi.connectTo(modelData.ssid, root.promptPassword); root.promptSsid = ""; root.promptPassword = "" }
                                }
                            }
                        }
                    }
                }

                MouseArea {
                    id: rm
                    anchors.fill: parent
                    anchors.bottomMargin: rowBg.isPrompt ? 34 : 0
                    hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (rowBg.isPrompt) { root.promptSsid = ""; root.promptPassword = "" }
                        else if (modelData.active) { root.promptSsid = modelData.ssid; root.promptPassword = "" }
                        else if (modelData.secure) { root.promptSsid = modelData.ssid; root.promptPassword = ""; Qt.callLater(() => pw.forceActiveFocus()) }
                        else root.wifi.connectTo(modelData.ssid, "")
                    }
                }
            }
        }
    }
}
