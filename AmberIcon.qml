import QtQuick
import qs.Commons
import qs.Commons as Commons

// Organic tumbled Baltic Amber stone mark:
// - Smooth, gently tilted natural pebble/cabochon silhouette (never a pointed water drop or shield).
// - Panel header (warm: true): translucent honey-to-cognac amber stone with subsurface glow & resin strata.
// - Omarchy bar (warm: false): sleek monochrome tilted pebble with curved polish highlight.
// - Paused/Snoozed (muted: true): clean dimmed stone outline.
Item {
  id: root

  property color color: Commons.Color.foreground
  property bool warm: false
  property bool muted: false

  implicitWidth: Style.bar.iconSize
  implicitHeight: Style.bar.iconSize

  onColorChanged: canvas.requestPaint()
  onWarmChanged: canvas.requestPaint()
  onMutedChanged: canvas.requestPaint()
  onWidthChanged: canvas.requestPaint()
  onHeightChanged: canvas.requestPaint()

  Canvas {
    id: canvas
    anchors.fill: parent
    antialiasing: true

    onPaint: {
      var ctx = getContext("2d")
      var w = width
      var h = height
      if (w <= 0 || h <= 0) return

      ctx.reset()
      ctx.clearRect(0, 0, w, h)

      var cx = w * 0.5
      var cy = h * 0.5
      var s = Math.min(w, h)

      // Smooth, organic river-tumbled amber pebble contour (centered at origin, tilted -24 deg)
      function tracePebble(c) {
        var rx = s * 0.44
        var ry = s * 0.34
        c.beginPath()
        // Top-left gentle fullness -> top-right slightly narrower -> bottom-right full belly -> bottom-left smooth curve
        c.moveTo(-rx * 0.08, -ry * 0.98)
        c.bezierCurveTo(
          rx * 0.58, -ry * 1.02,
          rx * 1.02, -ry * 0.52,
          rx * 0.96,  ry * 0.08
        )
        c.bezierCurveTo(
          rx * 0.90,  ry * 0.72,
          rx * 0.38,  ry * 1.02,
         -rx * 0.16,  ry * 0.96
        )
        c.bezierCurveTo(
         -rx * 0.74,  ry * 0.90,
         -rx * 1.04,  ry * 0.42,
         -rx * 0.98, -ry * 0.16
        )
        c.bezierCurveTo(
         -rx * 0.92, -ry * 0.72,
         -rx * 0.54, -ry * 0.95,
         -rx * 0.08, -ry * 0.98
        )
        c.closePath()
      }

      ctx.save()
      ctx.translate(cx, cy)
      ctx.rotate(-26 * Math.PI / 180)
      ctx.lineCap = "round"
      ctx.lineJoin = "round"

      if (root.muted) {
        tracePebble(ctx)
        ctx.strokeStyle = Qt.rgba(root.color.r, root.color.g, root.color.b, 0.44)
        ctx.lineWidth = Math.max(1.25, s * 0.085)
        ctx.stroke()
        ctx.restore()
        return
      }

      if (root.warm) {
        // Soft ambient amber glow behind the stone
        var aura = ctx.createRadialGradient(0, 0, s * 0.06, 0, 0, s * 0.50)
        aura.addColorStop(0.0, "rgba(245, 158, 11, 0.36)")
        aura.addColorStop(0.65, "rgba(217, 119, 6, 0.10)")
        aura.addColorStop(1.0, "rgba(217, 119, 6, 0.0)")
        ctx.beginPath()
        ctx.arc(0, 0, s * 0.50, 0, Math.PI * 2)
        ctx.fillStyle = aura
        ctx.fill()

        // 1. Rich honey-to-cognac Baltic amber body
        var bodyGrad = ctx.createRadialGradient(
          -s * 0.10, -s * 0.08, s * 0.03,
           s * 0.05,  s * 0.06, s * 0.46
        )
        bodyGrad.addColorStop(0.00, "#fef08a") // sunlit honey core
        bodyGrad.addColorStop(0.32, "#f59e0b") // warm Baltic amber
        bodyGrad.addColorStop(0.72, "#c2410c") // deep burnt amber
        bodyGrad.addColorStop(1.00, "#7c2d12") // cognac resin rim
        tracePebble(ctx)
        ctx.fillStyle = bodyGrad
        ctx.fill()

        // 2. Clipped internal resin depth, warm strata & cabochon polish
        ctx.save()
        tracePebble(ctx)
        ctx.clip()

        // Subsurface warm refraction pool near lower-right belly
        var bounce = ctx.createRadialGradient(
          s * 0.16, s * 0.14, s * 0.02,
          s * 0.14, s * 0.14, s * 0.28
        )
        bounce.addColorStop(0.0, "rgba(254, 240, 138, 0.72)")
        bounce.addColorStop(0.55, "rgba(251, 146, 60, 0.26)")
        bounce.addColorStop(1.0, "rgba(251, 146, 60, 0.0)")
        ctx.beginPath()
        ctx.arc(s * 0.14, s * 0.14, s * 0.28, 0, Math.PI * 2)
        ctx.fillStyle = bounce
        ctx.fill()

        // Subtle organic amber resin vein across the interior
        ctx.beginPath()
        ctx.moveTo(-s * 0.36, s * 0.14)
        ctx.quadraticCurveTo(-s * 0.02, -s * 0.02, s * 0.34, s * 0.08)
        ctx.strokeStyle = "rgba(124, 45, 18, 0.28)"
        ctx.lineWidth = Math.max(1.2, s * 0.07)
        ctx.stroke()

        // Silky curved cabochon glass highlight along upper edge
        ctx.beginPath()
        ctx.moveTo(-s * 0.24, -s * 0.13)
        ctx.quadraticCurveTo(-s * 0.04, -s * 0.24, s * 0.17, -s * 0.16)
        ctx.strokeStyle = "rgba(255, 253, 242, 0.80)"
        ctx.lineWidth = Math.max(1.3, s * 0.078)
        ctx.stroke()

        // Tiny secondary specular fleck
        ctx.beginPath()
        ctx.arc(s * 0.25, -s * 0.09, Math.max(0.75, s * 0.034), 0, Math.PI * 2)
        ctx.fillStyle = "rgba(255, 251, 235, 0.60)"
        ctx.fill()

        ctx.restore()

        // 3. Delicate warm polished rim
        tracePebble(ctx)
        ctx.strokeStyle = "rgba(254, 215, 170, 0.50)"
        ctx.lineWidth = Math.max(0.85, s * 0.042)
        ctx.stroke()
      } else {
        // Crisp monochrome tilted amber pebble for the Omarchy bar
        tracePebble(ctx)
        ctx.fillStyle = root.color
        ctx.fill()

        // Carve a clean curved polish arc + tiny glint dot inside the stone
        ctx.save()
        ctx.globalCompositeOperation = "destination-out"
        ctx.beginPath()
        ctx.moveTo(-s * 0.22, -s * 0.09)
        ctx.quadraticCurveTo(-s * 0.03, -s * 0.20, s * 0.15, -s * 0.12)
        ctx.strokeStyle = "rgba(0, 0, 0, 1)"
        ctx.lineWidth = Math.max(1.3, s * 0.10)
        ctx.stroke()
        ctx.restore()
      }

      ctx.restore()
    }
  }
}
