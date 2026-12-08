import QtQuick

// Two concentric segmented LED arcs (270° sweep).
// Outer ring = 5-hour usage, inner ring = weekly usage.
// The white marks show how much of each time window has passed ("pace"):
// if the lit segments run ahead of the mark, usage is faster than an even pace.
Canvas {
    id: g
    property real outerPct: 0
    property real innerPct: 0
    property real outerPace: -1      // 0..100, -1 = hidden
    property real innerPace: -1
    property bool dimmed: false
    property int outerTicks: 40
    property int innerTicks: 32

    onOuterPctChanged: requestPaint()
    onInnerPctChanged: requestPaint()
    onOuterPaceChanged: requestPaint()
    onInnerPaceChanged: requestPaint()
    onDimmedChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var cx = width / 2, cy = height / 2
        var R = Math.min(width, height) / 2 - 6
        var start = 0.75 * Math.PI, sweep = 1.5 * Math.PI

        function ring(n, r0, r1, pct, pal) {
            var p = Math.max(0, Math.min(100, pct || 0))
            var lit = Math.round(p / 100 * n)
            if (p > 0 && lit === 0) lit = 1
            var step = sweep / n, gap = step * 0.3
            for (var i = 0; i < n; i++) {
                var a0 = start + i * step + gap / 2, a1 = a0 + step - gap
                var frac = (i + 0.5) / n
                var col = frac < 0.6 ? pal[0] : (frac < 0.85 ? pal[1] : pal[2])
                ctx.beginPath()
                ctx.arc(cx, cy, r1, a0, a1, false)
                ctx.arc(cx, cy, r0, a1, a0, true)
                ctx.closePath()
                if (i < lit && !dimmed) {
                    ctx.fillStyle = col
                    ctx.shadowColor = col
                    ctx.shadowBlur = 8
                } else {
                    ctx.fillStyle = i < lit ? "rgba(255,255,255,0.22)" : "rgba(255,255,255,0.07)"
                    ctx.shadowBlur = 0
                }
                ctx.fill()
            }
        }
        function paceMark(r0, r1, pace) {
            if (pace < 0) return
            var a = start + sweep * Math.max(0, Math.min(100, pace)) / 100
            ctx.shadowBlur = 4
            ctx.shadowColor = "#ffffff"
            ctx.strokeStyle = "rgba(255,255,255,0.9)"
            ctx.lineWidth = 2
            ctx.beginPath()
            ctx.moveTo(cx + Math.cos(a) * (r0 - 3), cy + Math.sin(a) * (r0 - 3))
            ctx.lineTo(cx + Math.cos(a) * (r1 + 3), cy + Math.sin(a) * (r1 + 3))
            ctx.stroke()
        }

        var o0 = R * 0.82, o1 = R, i0 = R * 0.66, i1 = R * 0.77
        ring(outerTicks, o0, o1, outerPct, ["#3ddc84", "#ffb020", "#ff4d4d"])
        ring(innerTicks, i0, i1, innerPct, ["#29b6f6", "#ffb020", "#ff4d4d"])
        paceMark(o0, o1, outerPace)
        paceMark(i0, i1, innerPace)

        // scale labels at both ends
        ctx.shadowBlur = 0
        ctx.fillStyle = "rgba(255,255,255,0.35)"
        ctx.font = Math.max(8, R * 0.09) + "px monospace"
        ctx.textAlign = "center"
        var ly = cy + Math.sin(start) * R + R * 0.14
        ctx.fillText("0", cx + Math.cos(start) * R * 0.86, ly)
        ctx.fillText("100", cx - Math.cos(start) * R * 0.86, ly)
    }
}
