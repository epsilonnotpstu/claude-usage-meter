import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    property var usage: ({ accounts: [] })
    property real now: Date.now()
    property bool fetching: false
    property string loadError: ""

    readonly property string readCmd: "sh -c 'cat \"${XDG_CACHE_HOME:-$HOME/.cache}/claude-usage-meter/usage.json\"'"
    readonly property string fetchCmd: "sh -c 'systemctl --user start claude-usage-meter.service; echo done'"
    readonly property real updatedMs: usage.updated_at ? new Date(usage.updated_at).getTime() : 0
    readonly property bool stale: updatedMs > 0 && (now - updatedMs) > 25 * 60 * 1000

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    readonly property bool inPanel: Plasmoid.formFactor === PlasmaCore.Types.Horizontal
                                    || Plasmoid.formFactor === PlasmaCore.Types.Vertical
    preferredRepresentation: inPanel ? compactRepresentation : fullRepresentation
    toolTipMainText: "Claude Usage"
    toolTipSubText: (usage.accounts || []).map(function (a) {
        return a.name + ": 5h " + pct(a.five_hour) + "  ·  week " + pct(a.seven_day)
               + (a.keepalive ? "  ·  auto" + (a.ping && a.ping.ok === false ? " (ping failed)" : "") : "")
    }).join("\n")

    function pct(w) { return w && w.pct !== null && w.pct !== undefined ? Math.round(w.pct) + "%" : "--" }
    function agoText() {
        if (!updatedMs) return "no data yet"
        var m = Math.floor((now - updatedMs) / 60000)
        return m < 1 ? "updated just now" : "updated " + m + "m ago"
    }

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: function (source, data) {
            disconnectSource(source)
            if (source === root.readCmd) {
                try {
                    root.usage = JSON.parse(data["stdout"])
                    root.loadError = ""
                } catch (e) {
                    root.loadError = "waiting for first fetch…"
                }
            } else if (source === root.fetchCmd) {
                root.fetching = false
                root.reload()
            }
        }
    }

    function reload() { exec.connectSource(readCmd) }
    function fetchNow() {
        if (fetching) return
        fetching = true
        exec.connectSource(fetchCmd)
    }

    // Everything on the cards shows whole minutes, and each tick repaints the gauges, so 30 s is enough.
    Timer { interval: 30000; running: true; repeat: true; onTriggered: root.now = Date.now() }
    Timer { interval: 30000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.reload() }

    // ---- panel (compact) form: three small numbers ----
    compactRepresentation: MouseArea {
        Layout.minimumWidth: compactRow.implicitWidth + 8
        onClicked: root.expanded = !root.expanded
        Row {
            id: compactRow
            anchors.centerIn: parent
            spacing: 6
            Repeater {
                model: root.usage.accounts || []
                Text {
                    property real p: modelData.five_hour && modelData.five_hour.pct !== null ? modelData.five_hour.pct : 0
                    text: Math.round(p) + "%"
                    color: p >= 85 ? "#ff4d4d" : (p >= 60 ? "#ffb020" : "#3ddc84")
                    font.family: "monospace"; font.bold: true
                    font.pixelSize: Math.max(10, Math.min(18, root.height * 0.45))
                }
            }
        }
    }

    // ---- desktop (full) form: three digital meters ----
    fullRepresentation: Item {
        id: full
        readonly property int n: Math.max(1, (root.usage.accounts || []).length)
        readonly property real baseW: n * 230 + (n - 1) * 10 + 28
        readonly property real s: Math.max(0.6, Math.min(width / baseW, height / 360))

        Layout.preferredWidth: baseW
        Layout.preferredHeight: 360
        Layout.minimumWidth: baseW * 0.6
        Layout.minimumHeight: 360 * 0.6

        Rectangle {
            anchors.fill: parent
            radius: 18 * full.s
            color: Qt.rgba(0.03, 0.04, 0.06, 0.88)
            border.color: Qt.rgba(1, 1, 1, 0.10)
            border.width: 1
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14 * full.s
            spacing: 8 * full.s

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "CLAUDE USAGE METER"
                    color: "#e8edf3"; font.family: "monospace"; font.bold: true
                    font.pixelSize: 13 * full.s; font.letterSpacing: 3 * full.s
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: root.fetching ? "fetching…" : (root.loadError || root.agoText())
                    color: root.stale ? "#ffb020" : "#6b7787"
                    font.family: "monospace"; font.pixelSize: 10 * full.s
                }
                Kirigami.Icon {
                    source: "view-refresh"
                    Layout.preferredWidth: 18 * full.s
                    Layout.preferredHeight: 18 * full.s
                    opacity: refreshMouse.containsMouse ? 1.0 : 0.6
                    RotationAnimation on rotation {
                        running: root.fetching; loops: Animation.Infinite
                        from: 0; to: 360; duration: 1000
                    }
                    MouseArea {
                        id: refreshMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.fetchNow()
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 10 * full.s
                Repeater {
                    model: root.usage.accounts || []
                    AccountCard {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        acc: modelData
                        now: root.now
                        stale: root.stale
                        s: full.s
                    }
                }
            }
        }
    }
}
