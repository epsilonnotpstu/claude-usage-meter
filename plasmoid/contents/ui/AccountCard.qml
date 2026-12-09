import QtQuick
import QtQuick.Layouts

Rectangle {
    id: card
    property var acc: ({})
    property real now: Date.now()
    property bool stale: false
    property real s: 1.0                       // scale factor

    readonly property var fh: acc.five_hour || null
    readonly property var wk: acc.seven_day || null
    readonly property real fhPct: fh && fh.pct !== null ? fh.pct : 0
    readonly property real wkPct: wk && wk.pct !== null ? wk.pct : 0
    readonly property bool hasData: fh !== null || wk !== null
    readonly property bool problem: acc.status !== "ok" || stale
    readonly property bool keepalive: acc.keepalive === true
    readonly property var ping: acc.ping || null
    readonly property string pingError: ping && ping.ok === false ? (ping.error || "ping failed") : ""

    radius: 14 * s
    color: "#0e1218"
    border.color: Qt.rgba(1, 1, 1, 0.08)
    border.width: 1

    function levelColor(p, base) {
        return p >= 85 ? "#ff4d4d" : (p >= 60 ? "#ffb020" : base)
    }
    function fmtPct(p) {
        if (p === null || p === undefined) return "--.-"
        if (p >= 100) return "100"
        var t = p.toFixed(1)
        while (t.length < 4) t = " " + t
        return t
    }
    function msLeft(iso) { return iso ? new Date(iso).getTime() - now : NaN }
    function fmtLeft(iso) {
        var ms = msLeft(iso)
        if (isNaN(ms)) return "--"
        if (ms <= 0) return "resetting"
        var m = Math.floor(ms / 60000), d = Math.floor(m / 1440), h = Math.floor((m % 1440) / 60)
        m = m % 60
        if (d > 0) return d + "d " + h + "h"
        if (h > 0) return h + "h " + (m < 10 ? "0" : "") + m + "m"
        return m + "m"
    }
    function fmtAt(iso, withDay) {
        if (!iso) return ""
        var dt = new Date(iso)
        return Qt.formatDateTime(dt, withDay ? "ddd hh:mm" : "hh:mm")
    }
    // how far through the window we are, in % (for the pace mark)
    function pace(iso, windowMs) {
        var ms = msLeft(iso)
        if (isNaN(ms)) return -1
        return Math.max(0, Math.min(100, 100 * (1 - ms / windowMs)))
    }
    function fmtAgo(iso) {
        if (!iso) return "never"
        var m = Math.floor((now - new Date(iso).getTime()) / 60000)
        if (m < 1) return "just now"
        if (m < 60) return m + "m ago"
        var h = Math.floor(m / 60)
        return h < 24 ? h + "h " + (m % 60) + "m ago" : Math.floor(h / 24) + "d ago"
    }
    function pingColor() {
        if (!ping || ping.ok === undefined) return "#6b7787"
        if (ping.ok) return "#3ddc84"
        return pingError.indexOf("expired") >= 0 ? "#ff4d4d" : "#ffb020"
    }
    function pingDetail() {
        if (!ping) return "waiting"
        if (ping.ok === false) return "FAILED"
        var t = card.fmtAgo(ping.last_ping_at)
        return ping.backend ? t + " · " + ping.backend : t
    }
    function statusColor() {
        if (acc.status === "expired") return "#ff4d4d"
        if (acc.status === "error" || stale) return "#ffb020"
        return "#3ddc84"
    }
    function statusText() {
        if (acc.status === "expired") return "LOGIN EXPIRED"
        if (acc.status === "error") return "OFFLINE · LAST DATA"
        if (stale) return "STALE"
        return "LIVE"
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10 * card.s
        spacing: 4 * card.s

        // header
        RowLayout {
            Layout.fillWidth: true
            Text {
                text: acc.name || "?"
                color: "#e8edf3"
                font.family: "monospace"
                font.bold: true
                font.pixelSize: 15 * card.s
                font.letterSpacing: 2 * card.s
            }
            // keep-alive badge: this account gets a tiny ping when its 5h window ends
            Rectangle {
                visible: card.keepalive
                implicitWidth: autoText.implicitWidth + 8 * card.s
                implicitHeight: autoText.implicitHeight + 2 * card.s
                radius: 3 * card.s
                color: "transparent"
                border.color: card.pingColor()
                border.width: 1
                Text {
                    id: autoText
                    anchors.centerIn: parent
                    text: "AUTO"
                    color: card.pingColor()
                    font.family: "monospace"; font.bold: true
                    font.pixelSize: 8 * card.s
                }
            }
            Item { Layout.fillWidth: true }
            Rectangle {
                width: 8 * card.s; height: width; radius: width / 2
                color: card.statusColor()
                SequentialAnimation on opacity {
                    running: !card.problem
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.35; duration: 900 }
                    NumberAnimation { to: 1.0; duration: 900 }
                }
            }
            Text {
                text: card.statusText()
                color: card.statusColor()
                font.family: "monospace"
                font.pixelSize: 9 * card.s
            }
        }

        // gauge + center readout
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 190 * card.s
            Gauge {
                id: gauge
                anchors.centerIn: parent
                width: Math.min(parent.width, parent.height * 1.08)
                height: width
                outerPct: card.fhPct
                innerPct: card.wkPct
                outerPace: fh ? card.pace(fh.resets_at, 5 * 3600 * 1000) : -1
                innerPace: wk ? card.pace(wk.resets_at, 7 * 24 * 3600 * 1000) : -1
                dimmed: !card.hasData
            }
            Column {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 4 * card.s
                spacing: 3 * card.s
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 2 * card.s
                    SevenSeg {
                        text: card.fmtPct(fh ? fh.pct : null)
                        digitHeight: 30 * card.s
                        onColor: card.levelColor(card.fhPct, "#3ddc84")
                    }
                    Text {
                        text: "%"; color: card.levelColor(card.fhPct, "#3ddc84")
                        font.family: "monospace"; font.bold: true
                        font.pixelSize: 13 * card.s
                        anchors.bottom: parent.bottom
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "5-HOUR"
                    color: "#8a96a6"; font.family: "monospace"
                    font.pixelSize: 9 * card.s; font.letterSpacing: 2 * card.s
                }
                Item { width: 1; height: 2 * card.s }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 2 * card.s
                    SevenSeg {
                        text: card.fmtPct(wk ? wk.pct : null)
                        digitHeight: 15 * card.s
                        onColor: card.levelColor(card.wkPct, "#29b6f6")
                    }
                    Text {
                        text: "%"; color: card.levelColor(card.wkPct, "#29b6f6")
                        font.family: "monospace"; font.bold: true
                        font.pixelSize: 9 * card.s
                        anchors.bottom: parent.bottom
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "WEEKLY"
                    color: "#8a96a6"; font.family: "monospace"
                    font.pixelSize: 9 * card.s; font.letterSpacing: 2 * card.s
                }
            }
        }

        // reset countdowns
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: rows.implicitHeight + 10 * card.s
            radius: 8 * card.s
            color: "#080b10"
            border.color: Qt.rgba(1, 1, 1, 0.05)
            GridLayout {
                id: rows
                anchors.fill: parent
                anchors.margins: 5 * card.s
                anchors.leftMargin: 8 * card.s
                anchors.rightMargin: 8 * card.s
                columns: 3
                rowSpacing: 2 * card.s
                Text { text: "5H RESET"; color: "#3ddc84"; font.family: "monospace"; font.pixelSize: 10 * card.s }
                Text {
                    Layout.fillWidth: true; horizontalAlignment: Text.AlignRight
                    text: card.fmtLeft(fh ? fh.resets_at : null)
                    color: "#e8edf3"; font.family: "monospace"; font.bold: true; font.pixelSize: 11 * card.s
                }
                Text {
                    Layout.preferredWidth: 62 * card.s; horizontalAlignment: Text.AlignRight
                    text: card.fmtAt(fh ? fh.resets_at : null, false)
                    color: "#6b7787"; font.family: "monospace"; font.pixelSize: 10 * card.s
                }
                Text { text: "WK RESET"; color: "#29b6f6"; font.family: "monospace"; font.pixelSize: 10 * card.s }
                Text {
                    Layout.fillWidth: true; horizontalAlignment: Text.AlignRight
                    text: card.fmtLeft(wk ? wk.resets_at : null)
                    color: "#e8edf3"; font.family: "monospace"; font.bold: true; font.pixelSize: 11 * card.s
                }
                Text {
                    Layout.preferredWidth: 62 * card.s; horizontalAlignment: Text.AlignRight
                    text: card.fmtAt(wk ? wk.resets_at : null, true)
                    color: "#6b7787"; font.family: "monospace"; font.pixelSize: 10 * card.s
                }
                Text {
                    visible: card.keepalive
                    text: "PING"; color: card.pingColor(); font.family: "monospace"; font.pixelSize: 10 * card.s
                }
                Text {
                    visible: card.keepalive
                    Layout.fillWidth: true; horizontalAlignment: Text.AlignRight
                    text: card.pingDetail()
                    color: card.ping && card.ping.ok === false ? card.pingColor() : "#e8edf3"
                    font.family: "monospace"; font.bold: true; font.pixelSize: 11 * card.s
                }
                Text {
                    visible: card.keepalive
                    Layout.preferredWidth: 62 * card.s; horizontalAlignment: Text.AlignRight
                    text: card.ping && card.ping.last_ping_at ? card.fmtAt(card.ping.last_ping_at, false) : ""
                    color: "#6b7787"; font.family: "monospace"; font.pixelSize: 10 * card.s
                }
            }
        }

        Text {
            Layout.fillWidth: true
            visible: !!(acc.error || card.pingError)
            text: acc.error || ("ping: " + card.pingError)
            elide: Text.ElideRight
            color: "#ffb020"; font.family: "monospace"; font.pixelSize: 9 * card.s
        }
    }
}
