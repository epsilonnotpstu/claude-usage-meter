import QtQuick

// Seven-segment "LED" readout. Unlit segments show as faint ghosts (like a real meter).
Canvas {
    id: seg
    property string text: "0"
    property color onColor: "#3ddc84"
    property color offColor: Qt.rgba(1, 1, 1, 0.06)
    property real digitHeight: 40
    property bool glow: true

    readonly property real dw: digitHeight * 0.56     // digit width
    readonly property real th: digitHeight * 0.13     // segment thickness
    readonly property real sp: digitHeight * 0.16     // spacing between digits
    readonly property real dotW: th * 1.6

    implicitHeight: digitHeight + 2
    implicitWidth: {
        var w = digitHeight * 0.1 + 2
        for (var i = 0; i < text.length; i++)
            w += text[i] === "." ? dotW : dw + sp
        return w
    }
    width: implicitWidth
    height: implicitHeight

    onTextChanged: requestPaint()
    onOnColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    //            a  b  c  d  e  f  g
    readonly property var map: ({
        "0": [1, 1, 1, 1, 1, 1, 0], "1": [0, 1, 1, 0, 0, 0, 0],
        "2": [1, 1, 0, 1, 1, 0, 1], "3": [1, 1, 1, 1, 0, 0, 1],
        "4": [0, 1, 1, 0, 0, 1, 1], "5": [1, 0, 1, 1, 0, 1, 1],
        "6": [1, 0, 1, 1, 1, 1, 1], "7": [1, 1, 1, 0, 0, 0, 0],
        "8": [1, 1, 1, 1, 1, 1, 1], "9": [1, 1, 1, 1, 0, 1, 1],
        "-": [0, 0, 0, 0, 0, 0, 1], " ": [0, 0, 0, 0, 0, 0, 0]
    })

    onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var h = digitHeight, w = dw, t = th, gp = t * 0.18
        // slight italic slant
        ctx.transform(1, 0, -0.09, 1, 0.09 * h + 1, 1)

        function horiz(x0, y, x1, x2) {
            ctx.beginPath()
            ctx.moveTo(x0 + x1, y)
            ctx.lineTo(x0 + x1 + t / 2, y - t / 2)
            ctx.lineTo(x0 + x2 - t / 2, y - t / 2)
            ctx.lineTo(x0 + x2, y)
            ctx.lineTo(x0 + x2 - t / 2, y + t / 2)
            ctx.lineTo(x0 + x1 + t / 2, y + t / 2)
            ctx.closePath()
            ctx.fill()
        }
        function vert(x0, x, y1, y2) {
            ctx.beginPath()
            ctx.moveTo(x0 + x, y1)
            ctx.lineTo(x0 + x + t / 2, y1 + t / 2)
            ctx.lineTo(x0 + x + t / 2, y2 - t / 2)
            ctx.lineTo(x0 + x, y2)
            ctx.lineTo(x0 + x - t / 2, y2 - t / 2)
            ctx.lineTo(x0 + x - t / 2, y1 + t / 2)
            ctx.closePath()
            ctx.fill()
        }
        var L = t / 2, R = w - t / 2, T = t / 2, M = h / 2, B = h - t / 2
        function digit(x0, bits, lit) {
            var segs = [
                function () { horiz(x0, T, L + gp, R - gp) },
                function () { vert(x0, R, T + gp, M - gp) },
                function () { vert(x0, R, M + gp, B - gp) },
                function () { horiz(x0, B, L + gp, R - gp) },
                function () { vert(x0, L, M + gp, B - gp) },
                function () { vert(x0, L, T + gp, M - gp) },
                function () { horiz(x0, M, L + gp, R - gp) }
            ]
            for (var s = 0; s < 7; s++) {
                if (lit) {
                    if (!bits[s]) continue
                    ctx.fillStyle = onColor
                    ctx.shadowColor = onColor
                    ctx.shadowBlur = glow ? t * 1.2 : 0
                } else {
                    ctx.fillStyle = offColor
                    ctx.shadowBlur = 0
                }
                segs[s]()
            }
        }

        var x = 0
        for (var i = 0; i < text.length; i++) {
            var c = text[i]
            if (c === ".") {
                ctx.fillStyle = onColor
                ctx.shadowColor = onColor
                ctx.shadowBlur = glow ? t : 0
                ctx.fillRect(x + (dotW - t) / 2 - sp / 2, h - t, t, t)
                x += dotW
                continue
            }
            digit(x, map["8"], false)                 // ghost segments
            digit(x, map[c] || map[" "], true)        // lit segments
            x += w + sp
        }
    }
}
