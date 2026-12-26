import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Item {
  id: root

  property var config: Model.normalizeSettings({})
  property var currentDate: new Date()
  property var summary: Model.daySummary(currentDate, config)
  property var samples: Model.dayCurveSamples(currentDate, config, 97)
  property color foreground: Commons.Color.foreground
  property color background: Commons.Color.background
  property string fontFamily: Style.font.family

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // Scrubbing / 24h animation preview state
  property bool scrubbing: false
  property bool playingPreview: false
  property real previewMinutes: summary ? summary.nowMinutes : 720

  signal livePreviewTemperature(int kelvin)

  // Tracked orb position in card coordinates (updated by Canvas on paint)
  property real orbScreenX: width / 2
  property real orbScreenY: height / 2

  readonly property bool isInteractivePreview: scrubbing || playingPreview
  readonly property real activeMinutes: isInteractivePreview
    ? previewMinutes
    : (summary ? summary.nowMinutes : 720)

  readonly property var activeDate: {
    var base = (currentDate && typeof currentDate.getTime === "function") ? currentDate : new Date()
    var dayStart = new Date(base.getFullYear(), base.getMonth(), base.getDate())
    return new Date(dayStart.getTime() + Math.round(activeMinutes) * 60000)
  }

  readonly property var activeSummary: isInteractivePreview
    ? Model.daySummary(activeDate, {
        enabled: true,
        auto: config.auto,
        scheduleType: config.scheduleType,
        customStartMinutes: config.customStartMinutes,
        customEndMinutes: config.customEndMinutes,
        bedtimeEnabled: config.bedtimeEnabled,
        bedtimeMinutes: config.bedtimeMinutes,
        bedtimeTemperature: config.bedtimeTemperature,
        city: config.city,
        latitude: config.latitude,
        longitude: config.longitude,
        dayTemperature: config.dayTemperature,
        nightTemperature: config.nightTemperature,
        manualTemperature: config.manualTemperature,
        fadeMinutes: config.fadeMinutes
      })
    : summary

  readonly property int displayTemperature: {
    if (!activeSummary) return 0
    if (isInteractivePreview && !activeSummary.hasSchedule && config.auto) {
      if (samples && samples.length > 0) {
        var idx = Math.max(0, Math.min(samples.length - 1, Math.round((activeMinutes / 1440) * (samples.length - 1))))
        return samples[idx].temperature
      }
    }
    return activeSummary.temperature
  }

  readonly property var displayRgb: Model.kelvinToRgb(
    displayTemperature > 0
      ? displayTemperature
      : (config.auto ? config.dayTemperature : config.manualTemperature)
  )

  readonly property color kelvinColor: Qt.rgba(displayRgb.r / 255, displayRgb.g / 255, displayRgb.b / 255, 1)

  // 0 = cool daylight (6500K), 1 = deep amber/ember (<= 2800K)
  readonly property real warmthFactor: {
    if (!config.enabled && !isInteractivePreview) return 0
    var temp = displayTemperature > 0 ? displayTemperature : config.dayTemperature
    return Math.max(0, Math.min(1, (6500 - temp) / 3700))
  }

  // 0 = bright day, 1 = night
  readonly property real nightFactor: {
    if (!config.enabled && !isInteractivePreview) return 0.15
    if (!config.auto) return warmthFactor
    if (activeSummary && activeSummary.elevation !== null) {
      return Math.max(0, Math.min(1, (10 - activeSummary.elevation) / 22))
    }
    return warmthFactor
  }

  // Glow peaks during sunrise/sunset golden transitions
  readonly property real goldenFactor: {
    if (!config.enabled && !isInteractivePreview) return 0
    if (activeSummary && (activeSummary.phase === "sunrise" || activeSummary.phase === "sunset")) return 1.0
    if (activeSummary && activeSummary.elevation !== null) {
      var dist = Math.abs(activeSummary.elevation)
      return Math.max(0, Math.min(1, 1 - dist / 14))
    }
    return Math.sin(warmthFactor * Math.PI) * 0.7
  }

  readonly property bool isSnoozed: !isInteractivePreview && summary && summary.phase === "snoozed"
  readonly property bool isMuted: (!config.enabled || isSnoozed) && !isInteractivePreview

  implicitWidth: Style.space(356)
  implicitHeight: root.config.auto ? Style.space(200) : Style.space(168)

  function formatClock(dateObj) {
    if (!dateObj || typeof dateObj.getTime !== "function") return "--:--"
    var loc = Qt.locale(Commons.I18n.formatLocale)
    return dateObj.toLocaleTimeString(loc, "HH:mm")
  }

  function formatMinutesClock(mins) {
    var clamped = Math.max(0, Math.min(1439, Math.round(mins)))
    var h = Math.floor(clamped / 60)
    var m = clamped % 60
    return (h < 10 ? "0" : "") + h + ":" + (m < 10 ? "0" : "") + m
  }

  function formatDuration(mins) {
    var total = Math.max(1, Math.round(mins))
    var hours = Math.floor(total / 60)
    var rem = total % 60
    if (hours > 0 && rem > 0) return hours + "h " + rem + "m"
    if (hours > 0) return hours + "h"
    return rem + "m"
  }

  function formatCountdown(nextEv) {
    if (!nextEv) return ""
    var key, fallback
    if (nextEv.kind === "bedtime") {
      key = "hero.nextBedtime"
      fallback = "Bedtime in %1"
    } else if (config.scheduleType === "custom") {
      key = nextEv.kind === "sunrise" ? "hero.nextDaylight" : "hero.nextNight"
      fallback = nextEv.kind === "sunrise" ? "Daylight in %1" : "Night in %1"
    } else {
      key = nextEv.kind === "sunrise" ? "hero.nextSunrise" : "hero.nextSunset"
      fallback = nextEv.kind === "sunrise" ? "Sunrise in %1" : "Sunset in %1"
    }
    return strings.t(key, fallback).arg(formatDuration(nextEv.minutesUntil))
  }

  readonly property string phaseText: {
    if (!activeSummary) return ""
    switch (activeSummary.phase) {
      case "paused": return strings.t("hero.phasePaused", "Paused")
      case "snoozed": return strings.t("hero.phaseSnoozed", "Resumes in %1").arg(formatDuration(activeSummary.snoozeMinutes))
      case "locationNeeded": return strings.t("hero.phaseLocationNeeded", "Set a location to enable schedule")
      case "manual": return strings.t("hero.phaseManual", "Manual")
      case "sunrise": return config.scheduleType === "custom"
        ? strings.t("hero.phaseDay", "Daylight")
        : strings.t("hero.phaseSunrise", "Sunrise")
      case "sunset": return config.scheduleType === "custom"
        ? strings.t("hero.phaseNight", "Night")
        : strings.t("hero.phaseSunset", "Sunset")
      case "bedtime": return strings.t("hero.phaseBedtime", "Bedtime")
      case "day": return strings.t("hero.phaseDay", "Daylight")
      case "night": return config.bedtimeEnabled
        ? strings.t("hero.phaseEvening", "Evening")
        : strings.t("hero.phaseNight", "Night")
      case "polarDay": return strings.t("hero.phasePolarDay", "Polar day")
      case "polarNight": return strings.t("hero.phasePolarNight", "Polar night")
      default: return ""
    }
  }

  function startPreview() {
    if (playingPreview) {
      previewAnim.stop()
      playingPreview = false
      return
    }
    scrubbing = false
    playingPreview = true
    previewMinutes = 0
    previewAnim.restart()
  }

  function stopPreview() {
    previewAnim.stop()
    playingPreview = false
    scrubbing = false
  }

  NumberAnimation {
    id: previewAnim
    target: root
    property: "previewMinutes"
    from: 0
    to: 1439
    duration: Style.duration(4200) > 0 ? 4200 : 1
    easing.type: Easing.InOutSine
    onFinished: {
      root.playingPreview = false
    }
  }

  onSamplesChanged: curveCanvas.requestPaint()
  onActiveMinutesChanged: curveCanvas.requestPaint()
  onConfigChanged: curveCanvas.requestPaint()
  onIsMutedChanged: curveCanvas.requestPaint()
  onWarmthFactorChanged: curveCanvas.requestPaint()
  onWidthChanged: curveCanvas.requestPaint()
  onHeightChanged: curveCanvas.requestPaint()

  onIsInteractivePreviewChanged: {
    if (isInteractivePreview && displayTemperature > 0) {
      livePreviewTemperature(displayTemperature)
    } else {
      livePreviewTemperature(0)
    }
  }

  onDisplayTemperatureChanged: {
    if (isInteractivePreview && displayTemperature > 0) {
      livePreviewTemperature(displayTemperature)
    }
  }

  // Main rounded hero card
  Rectangle {
    id: card
    anchors.fill: parent
    radius: Math.max(Style.cornerRadius, Style.space(10))
    clip: true
    color: Qt.rgba(root.background.r, root.background.g, root.background.b, 0.55)
    border.width: 1
    border.color: root.isMuted
      ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.14)
      : Qt.rgba(
          0.96 * root.warmthFactor + root.foreground.r * (1 - root.warmthFactor),
          0.62 * root.warmthFactor + root.foreground.g * (1 - root.warmthFactor),
          0.18 * root.warmthFactor + root.foreground.b * (1 - root.warmthFactor),
          0.26 + root.goldenFactor * 0.22
        )

    Behavior on border.color { ColorAnimation { duration: Style.duration(220) } }

    // Subtle top inner resin catchlight (polished cabochon lens feel)
    Rectangle {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.leftMargin: card.radius
      anchors.rightMargin: card.radius
      height: 1
      opacity: root.isMuted ? 0.18 : 0.65
      gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0.0; color: "transparent" }
        GradientStop { position: 0.5; color: Qt.rgba(1.0, 0.85, 0.62, 0.45) }
        GradientStop { position: 1.0; color: "transparent" }
      }
    }

    // Atmospheric sky + amber horizon gradient backdrop
    Rectangle {
      anchors.fill: parent
      radius: card.radius
      gradient: Gradient {
        GradientStop {
          position: 0.0
          color: root.isMuted
            ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.03)
            : Qt.rgba(
                0.08 + root.goldenFactor * 0.12,
                0.10 + (1 - root.nightFactor) * 0.10,
                0.18 + (1 - root.nightFactor) * 0.14,
                0.38
              )
        }
        GradientStop {
          position: 0.58
          color: root.isMuted
            ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.02)
            : Qt.rgba(
                0.78 * root.goldenFactor + 0.42 * root.warmthFactor * (1 - root.goldenFactor) + 0.18 * (1 - root.warmthFactor),
                0.38 * root.goldenFactor + 0.22 * root.warmthFactor * (1 - root.goldenFactor) + 0.28 * (1 - root.warmthFactor),
                0.10 * root.goldenFactor + 0.06 * root.warmthFactor * (1 - root.goldenFactor) + 0.40 * (1 - root.warmthFactor),
                0.14 + root.goldenFactor * 0.18 + root.warmthFactor * 0.10
              )
        }
        GradientStop {
          position: 1.0
          color: root.isMuted
            ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.04)
            : Qt.rgba(
                0.92 * root.warmthFactor + 0.20 * (1 - root.warmthFactor),
                0.46 * root.warmthFactor + 0.28 * (1 - root.warmthFactor),
                0.08 * root.warmthFactor + 0.36 * (1 - root.warmthFactor),
                0.16 + root.warmthFactor * 0.18 + root.goldenFactor * 0.12
              )
        }
      }
    }

    // 24-hour f.lux sunrise/sunset curve canvas
    Canvas {
      id: curveCanvas
      anchors.fill: parent
      antialiasing: true

      readonly property var stars: [
        [0.09, 0.34, 1.1], [0.16, 0.26, 0.8], [0.24, 0.38, 1.0],
        [0.37, 0.28, 0.9], [0.48, 0.24, 1.2], [0.61, 0.30, 0.85],
        [0.72, 0.25, 1.1], [0.83, 0.35, 0.95], [0.91, 0.28, 1.0]
      ]

      onPaint: {
        var ctx = getContext("2d")
        var w = width
        var h = height
        if (w <= 0 || h <= 0) return

        ctx.reset()
        ctx.clearRect(0, 0, w, h)

        var padX = 16
        var topY = 62
        var bottomY = root.config.auto ? (h - 50) : (h - 18)
        var plotW = Math.max(10, w - padX * 2)
        var plotH = Math.max(20, bottomY - topY)
        var horizonY = topY + plotH * 0.62

        // 1. Subtle stars during twilight & night
        if (!root.isMuted && root.nightFactor > 0.28) {
          var starAlpha = Math.min(0.55, (root.nightFactor - 0.28) * 0.8)
          ctx.fillStyle = "rgba(255, 240, 210, " + starAlpha.toFixed(3) + ")"
          for (var s = 0; s < stars.length; s++) {
            var sx = stars[s][0] * w
            var sy = topY - 10 + stars[s][1] * (plotH * 0.55)
            ctx.beginPath()
            ctx.arc(sx, sy, stars[s][2], 0, Math.PI * 2)
            ctx.fill()
          }
        }

        // 2. Subtle vertical hour gridlines (Schedule mode only)
        if (root.config.auto) {
          ctx.strokeStyle = "rgba(255, 255, 255, 0.06)"
          ctx.lineWidth = 1
          var gridHours = [0.25, 0.5, 0.75]
          for (var g = 0; g < gridHours.length; g++) {
            var gx = padX + plotW * gridHours[g]
            ctx.beginPath()
            ctx.moveTo(gx, topY + 2)
            ctx.lineTo(gx, bottomY)
            ctx.stroke()
          }

          // 3. Delicate dashed horizon line (Schedule mode only)
          ctx.save()
          ctx.strokeStyle = root.isMuted
            ? "rgba(255, 255, 255, 0.10)"
            : "rgba(255, 198, 122, " + (0.14 + root.goldenFactor * 0.16).toFixed(3) + ")"
          ctx.lineWidth = 1
          ctx.setLineDash([3, 4])
          ctx.beginPath()
          ctx.moveTo(padX, horizonY)
          ctx.lineTo(padX + plotW, horizonY)
          ctx.stroke()
          ctx.restore()
        }

        var pts = root.samples || []
        if (pts.length < 2) return

        var minK = Model.MIN_TEMPERATURE
        var maxK = Model.MAX_TEMPERATURE
        function pointY(sample) {
          if (!root.config.auto) {
            var manualNorm = (sample.temperature - minK) / (maxK - minK)
            return bottomY - (0.14 + manualNorm * 0.72) * plotH
          }
          var tempNorm = (sample.temperature - minK) / (maxK - minK)
          var elevLift = Math.max(-1, Math.min(1, sample.elevation / 55)) * 0.14
          var combined = Math.max(0.08, Math.min(0.94, 0.18 + tempNorm * 0.62 + elevLift))
          return bottomY - combined * plotH
        }

        // Smooth coordinates to remove trapezoid kinks
        var rawY = []
        for (var i = 0; i < pts.length; i++) rawY.push(pointY(pts[i]))
        var coords = []
        for (var j = 0; j < pts.length; j++) {
          var yVal = rawY[j]
          if (root.config.auto && j > 1 && j < pts.length - 2) {
            yVal = (rawY[j - 2] + 2 * rawY[j - 1] + 3 * rawY[j] + 2 * rawY[j + 1] + rawY[j + 2]) / 9
          } else if (root.config.auto && j > 0 && j < pts.length - 1) {
            yVal = (rawY[j - 1] + 2 * rawY[j] + rawY[j + 1]) / 4
          }
          coords.push({
            x: padX + pts[j].progress * plotW,
            y: yVal,
            sample: pts[j]
          })
        }

        function traceSmoothCurve(pathCtx, list) {
          pathCtx.moveTo(list[0].x, list[0].y)
          for (var k = 1; k < list.length - 1; k++) {
            var midX = (list[k].x + list[k + 1].x) / 2
            var midY = (list[k].y + list[k + 1].y) / 2
            pathCtx.quadraticCurveTo(list[k].x, list[k].y, midX, midY)
          }
          var last = list[list.length - 1]
          pathCtx.lineTo(last.x, last.y)
        }

        // 4. Warm-to-cool horizontal gradient along the 24h curve
        var strokeGrad = ctx.createLinearGradient(padX, 0, padX + plotW, 0)
        var fillGrad = ctx.createLinearGradient(0, topY, 0, bottomY)

        if (root.isMuted) {
          strokeGrad.addColorStop(0, "rgba(180, 185, 195, 0.35)")
          strokeGrad.addColorStop(1, "rgba(180, 185, 195, 0.35)")
          fillGrad.addColorStop(0, "rgba(180, 185, 195, 0.10)")
          fillGrad.addColorStop(1, "rgba(180, 185, 195, 0.0)")
        } else {
          var stops = 8
          for (var st = 0; st <= stops; st++) {
            var f = st / stops
            var sIdx = Math.min(pts.length - 1, Math.round(f * (pts.length - 1)))
            var rgb = Model.kelvinToRgb(pts[sIdx].temperature)
            var k = pts[sIdx].temperature
            var warmBoost = Math.max(0, Math.min(1, (5600 - k) / 2600))
            var sr = Math.min(255, Math.round(rgb.r))
            var sg = Math.max(95, Math.round(rgb.g * (1 - warmBoost * 0.14)))
            var sb = Math.max(20, Math.round(rgb.b * (1 - warmBoost * 0.45)))
            strokeGrad.addColorStop(f, "rgba(" + sr + "," + sg + "," + sb + ", 0.95)")
          }

          var curRgb = root.displayRgb
          fillGrad.addColorStop(0, "rgba(" + curRgb.r + "," + Math.round(curRgb.g * 0.85) + "," + Math.round(curRgb.b * 0.6) + ", 0.24)")
          fillGrad.addColorStop(0.65, "rgba(245, 158, 11, 0.12)")
          fillGrad.addColorStop(1, "rgba(245, 158, 11, 0.0)")
        }

        // Fill area under curve
        ctx.beginPath()
        ctx.moveTo(coords[0].x, bottomY)
        ctx.lineTo(coords[0].x, coords[0].y)
        for (var c = 1; c < coords.length - 1; c++) {
          var fMidX = (coords[c].x + coords[c + 1].x) / 2
          var fMidY = (coords[c].y + coords[c + 1].y) / 2
          ctx.quadraticCurveTo(coords[c].x, coords[c].y, fMidX, fMidY)
        }
        ctx.lineTo(coords[coords.length - 1].x, coords[coords.length - 1].y)
        ctx.lineTo(coords[coords.length - 1].x, bottomY)
        ctx.closePath()
        ctx.fillStyle = fillGrad
        ctx.fill()

        // Glow under-stroke
        if (!root.isMuted) {
          ctx.save()
          ctx.beginPath()
          traceSmoothCurve(ctx, coords)
          ctx.strokeStyle = strokeGrad
          ctx.globalAlpha = 0.28
          ctx.lineWidth = 7
          ctx.lineCap = "round"
          ctx.lineJoin = "round"
          ctx.stroke()
          ctx.restore()
        }

        // Crisp main curve stroke
        ctx.beginPath()
        traceSmoothCurve(ctx, coords)
        ctx.strokeStyle = strokeGrad
        ctx.lineWidth = 2.4
        ctx.lineCap = "round"
        ctx.lineJoin = "round"
        ctx.stroke()

        // 5. Sunrise & sunset anchor markers
        if (root.config.auto && root.summary && root.summary.sunriseMinutes !== null) {
          var srFrac = root.summary.sunriseMinutes / 1440
          var srIdx = Math.max(0, Math.min(coords.length - 1, Math.round(srFrac * (coords.length - 1))))
          ctx.beginPath()
          ctx.arc(coords[srIdx].x, coords[srIdx].y, 3, 0, Math.PI * 2)
          ctx.fillStyle = root.isMuted ? "rgba(200,200,200,0.4)" : "rgba(255, 196, 107, 0.9)"
          ctx.fill()
        }
        if (root.config.auto && root.summary && root.summary.sunsetMinutes !== null) {
          var ssFrac = root.summary.sunsetMinutes / 1440
          var ssIdx = Math.max(0, Math.min(coords.length - 1, Math.round(ssFrac * (coords.length - 1))))
          ctx.beginPath()
          ctx.arc(coords[ssIdx].x, coords[ssIdx].y, 3, 0, Math.PI * 2)
          ctx.fillStyle = root.isMuted ? "rgba(200,200,200,0.4)" : "rgba(249, 134, 48, 0.95)"
          ctx.fill()
        }
        if (root.config.auto && root.summary && root.summary.bedtimeMinutes !== null) {
          var btFrac = root.summary.bedtimeMinutes / 1440
          var btIdx = Math.max(0, Math.min(coords.length - 1, Math.round(btFrac * (coords.length - 1))))
          ctx.beginPath()
          ctx.arc(coords[btIdx].x, coords[btIdx].y, 3, 0, Math.PI * 2)
          ctx.fillStyle = root.isMuted ? "rgba(200,200,200,0.4)" : "rgba(234, 88, 12, 0.95)"
          ctx.fill()
          ctx.beginPath()
          ctx.arc(coords[btIdx].x, coords[btIdx].y, 4.8, 0, Math.PI * 2)
          ctx.strokeStyle = root.isMuted ? "rgba(200,200,200,0.22)" : "rgba(251, 146, 60, 0.45)"
          ctx.lineWidth = 1
          ctx.stroke()
        }

        // 6. Active time marker & glowing sun/moon orb
        var nowFrac = root.config.auto
          ? Math.max(0, Math.min(1, root.activeMinutes / 1440))
          : 0.5
        var exactIdx = nowFrac * (coords.length - 1)
        var lo = Math.floor(exactIdx)
        var hi = Math.min(coords.length - 1, lo + 1)
        var frac = exactIdx - lo
        var orbX = coords[lo].x + (coords[hi].x - coords[lo].x) * frac
        var orbY = coords[lo].y + (coords[hi].y - coords[lo].y) * frac

        root.orbScreenX = orbX
        root.orbScreenY = orbY

        // Soft atmospheric sky bloom radiating behind the orb
        if (!root.isMuted) {
          var bloomR = 68 + root.goldenFactor * 24
          var bloomRgb = root.displayRgb
          var bloom = ctx.createRadialGradient(orbX, orbY, 4, orbX, orbY, bloomR)
          bloom.addColorStop(0.0, "rgba(" + bloomRgb.r + "," + Math.round(bloomRgb.g * 0.78) + "," + Math.round(bloomRgb.b * 0.42) + ", " + (0.16 + root.goldenFactor * 0.10).toFixed(3) + ")")
          bloom.addColorStop(0.55, "rgba(245, 158, 11, 0.06)")
          bloom.addColorStop(1.0, "rgba(245, 158, 11, 0.0)")
          ctx.beginPath()
          ctx.arc(orbX, orbY, bloomR, 0, Math.PI * 2)
          ctx.fillStyle = bloom
          ctx.fill()
        }

        // Vertical hairline from orb to timeline (Schedule mode only)
        if (root.config.auto) {
          ctx.beginPath()
          ctx.moveTo(orbX, orbY + 8)
          ctx.lineTo(orbX, bottomY)
          ctx.strokeStyle = root.isMuted
            ? "rgba(200, 200, 200, 0.22)"
            : (root.isInteractivePreview ? "rgba(255, 224, 178, 0.55)" : "rgba(255, 224, 178, 0.32)")
          ctx.lineWidth = 1
          ctx.stroke()
        }

        // Outer amber/sun radial corona
        var orbRgb = root.displayRgb
        var haloR = root.isMuted ? 11 : (18 + root.goldenFactor * 9)
        var halo = ctx.createRadialGradient(orbX, orbY, 2, orbX, orbY, haloR)
        if (root.isMuted) {
          halo.addColorStop(0, "rgba(190, 195, 205, 0.35)")
          halo.addColorStop(1, "rgba(190, 195, 205, 0.0)")
        } else {
          var hr = 255
          var hg = Math.round(orbRgb.g * 0.85)
          var hb = Math.round(orbRgb.b * 0.55)
          halo.addColorStop(0, "rgba(" + hr + "," + hg + "," + hb + ", 0.72)")
          halo.addColorStop(0.45, "rgba(245, 158, 11, 0.28)")
          halo.addColorStop(1, "rgba(245, 158, 11, 0.0)")
        }
        ctx.beginPath()
        ctx.arc(orbX, orbY, haloR, 0, Math.PI * 2)
        ctx.fillStyle = halo
        ctx.fill()

        // Crisp orb core (sun disc during day/twilight, clean crescent moon at deep night)
        var coreR = root.isInteractivePreview ? 6.2 : 5.6
        var isDeepNight = !root.isMuted && root.config.auto && root.nightFactor > 0.72
        if (isDeepNight) {
          ctx.save()
          ctx.beginPath()
          ctx.arc(orbX, orbY, coreR, 0.35 * Math.PI, 1.85 * Math.PI, false)
          ctx.arc(orbX + coreR * 0.42, orbY - coreR * 0.22, coreR * 0.78, 1.72 * Math.PI, 0.48 * Math.PI, true)
          ctx.closePath()
          ctx.fillStyle = "rgb(" + orbRgb.r + "," + orbRgb.g + "," + orbRgb.b + ")"
          ctx.fill()
          ctx.restore()
        } else {
          ctx.beginPath()
          ctx.arc(orbX, orbY, coreR, 0, Math.PI * 2)
          ctx.fillStyle = root.isMuted
            ? "rgba(200, 205, 215, 0.7)"
            : "rgb(" + orbRgb.r + "," + orbRgb.g + "," + orbRgb.b + ")"
          ctx.fill()

          if (!root.isMuted) {
            ctx.beginPath()
            ctx.arc(orbX - 1.2, orbY - 1.2, coreR * 0.42, 0, Math.PI * 2)
            ctx.fillStyle = "rgba(255, 255, 255, 0.75)"
            ctx.fill()
          }
        }
      }
    }

    // Floating time + temperature callout pill tracking the orb on hover / 24h preview
    Rectangle {
      id: hoverPill
      visible: root.isInteractivePreview
      opacity: root.isInteractivePreview ? 1 : 0
      width: hoverPillRow.implicitWidth + Style.space(12)
      height: Style.space(22)
      radius: height / 2
      x: Math.max(Style.space(8), Math.min(card.width - width - Style.space(8), root.orbScreenX - width / 2))
      y: Math.max(Style.space(48), root.orbScreenY - height - Style.space(11))
      color: Qt.rgba(root.background.r, root.background.g, root.background.b, 0.90)
      border.width: 1
      border.color: Qt.rgba(root.kelvinColor.r, root.kelvinColor.g, root.kelvinColor.b, 0.55)
      z: 5

      Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      Row {
        id: hoverPillRow
        anchors.centerIn: parent
        spacing: Style.space(5)

        Text {
          textFormat: Text.PlainText
          text: root.formatMinutesClock(root.activeMinutes)
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Math.max(10, Style.font.caption - 1)
          font.bold: true
          anchors.verticalCenter: parent.verticalCenter
        }

        Text {
          visible: root.displayTemperature > 0
          textFormat: Text.PlainText
          text: "·"
          color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.45)
          font.family: root.fontFamily
          font.pixelSize: Math.max(10, Style.font.caption - 1)
          anchors.verticalCenter: parent.verticalCenter
        }

        Text {
          visible: root.displayTemperature > 0
          textFormat: Text.PlainText
          text: Commons.I18n.formatNumber(root.displayTemperature) + "K"
          color: root.kelvinColor
          font.family: root.fontFamily
          font.pixelSize: Math.max(10, Style.font.caption - 1)
          font.bold: true
          anchors.verticalCenter: parent.verticalCenter
        }
      }
    }

    // Subtle 24-hour axis labels aligned with vertical gridlines (Schedule mode only)
    Item {
      visible: root.config.auto
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: footerDivider.top
      anchors.leftMargin: 16
      anchors.rightMargin: 16
      anchors.bottomMargin: Style.space(5)
      height: Style.space(13)

      Repeater {
        model: [
          { frac: 0.0, label: "00:00", align: 0 },
          { frac: 0.25, label: "06:00", align: 1 },
          { frac: 0.50, label: "12:00", align: 1 },
          { frac: 0.75, label: "18:00", align: 1 },
          { frac: 1.0, label: "24:00", align: 2 }
        ]

        Text {
          required property var modelData
          textFormat: Text.PlainText
          text: modelData.label
          color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.34)
          font.family: root.fontFamily
          font.pixelSize: Math.max(9, Style.font.caption - 2)
          anchors.verticalCenter: parent.verticalCenter
          x: modelData.align === 0
            ? 0
            : (modelData.align === 2
                ? parent.width - implicitWidth
                : parent.width * modelData.frac - implicitWidth / 2)
        }
      }
    }

    // Whisper-faint hairline separating the curve plot from the sunrise/sunset footer bar
    Rectangle {
      id: footerDivider
      visible: root.config.auto
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: footerRow.top
      anchors.leftMargin: 14
      anchors.rightMargin: 14
      anchors.bottomMargin: Style.space(6)
      height: 1
      color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.07)
    }

    // Top HUD: Live temperature readout + 24h Preview button
    Item {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.leftMargin: Style.space(14)
      anchors.rightMargin: Style.space(14)
      anchors.topMargin: Style.space(13)
      height: Style.space(44)

      Column {
        anchors.left: parent.left
        anchors.top: parent.top
        spacing: Style.space(3)

        Row {
          id: tempReadoutRow
          spacing: Style.space(8)

          // Miniature polished amber cabochon bead
          Rectangle {
            width: Style.space(10)
            height: Style.space(10)
            radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            color: root.isMuted ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.35) : root.kelvinColor
            border.width: 1
            border.color: root.isMuted
              ? Qt.rgba(1, 1, 1, 0.18)
              : Qt.rgba(1, 0.94, 0.82, 0.55)

            Behavior on color { ColorAnimation { duration: Style.duration(180) } }

            // Tiny cabochon specular highlight
            Rectangle {
              visible: !root.isMuted
              width: Style.space(3.5)
              height: width
              radius: width / 2
              x: Style.space(2)
              y: Style.space(1.5)
              color: Qt.rgba(1, 1, 1, 0.65)
            }
          }

          Row {
            spacing: Style.space(3)
            anchors.verticalCenter: parent.verticalCenter

            Text {
              id: tempDigits
              textFormat: Text.PlainText
              text: root.displayTemperature > 0
                ? Commons.I18n.formatNumber(root.displayTemperature)
                : (root.isSnoozed
                    ? strings.t("hero.snoozedShort", "Snoozed")
                    : (root.isMuted ? strings.t("hero.pausedShort", "Paused") : "—"))
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Math.round(Style.font.title * 1.18)
              font.bold: true
              font.letterSpacing: -0.4
            }

            Text {
              visible: root.displayTemperature > 0
              textFormat: Text.PlainText
              text: "K"
              color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.55)
              font.family: root.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
              anchors.baseline: tempDigits.baseline
            }
          }
        }

        Text {
          textFormat: Text.PlainText
          text: root.phaseText
          color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.66)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }
      }

      // Clean 24h preview play/stop pill optically aligned with temperature readout
      Rectangle {
        id: previewPill
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: Style.space(1)
        visible: root.config.auto
        width: previewRow.implicitWidth + Style.space(14)
        height: Style.space(23)
        radius: height / 2
        color: previewMouse.containsMouse || root.playingPreview
          ? Qt.rgba(0.96, 0.62, 0.14, 0.24)
          : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.08)
        border.width: 1
        border.color: root.playingPreview
          ? Qt.rgba(0.96, 0.62, 0.14, 0.65)
          : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.16)

        Behavior on color { ColorAnimation { duration: Style.duration(120) } }

        Row {
          id: previewRow
          anchors.centerIn: parent
          spacing: Style.space(4)

          Text {
            textFormat: Text.PlainText
            text: root.playingPreview ? "\udb81\udcdb" : "\udb81\udc0a"
            color: root.playingPreview ? "#f59e0b" : root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            anchors.verticalCenter: parent.verticalCenter
          }

          Text {
            textFormat: Text.PlainText
            text: root.playingPreview ? strings.t("hero.stopPreview", "Stop") : strings.t("hero.preview24h", "24h")
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Math.max(10, Style.font.caption - 1)
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        MouseArea {
          id: previewMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.startPreview()
        }
      }
    }

    // Bottom footer: Sunrise / Sunset times + next-event countdown (Schedule mode only)
    Item {
      id: footerRow
      visible: root.config.auto
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      anchors.leftMargin: Style.space(14)
      anchors.rightMargin: Style.space(14)
      anchors.bottomMargin: Style.space(8)
      height: Style.space(16)

      Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(10)
        visible: root.summary && root.summary.sunrise !== null && root.summary.sunset !== null

        Row {
          spacing: Style.space(4)
          Text {
            textFormat: Text.PlainText
            text: "\udb81\udd9c"
            color: root.isMuted ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.45) : "#fbbf24"
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            anchors.verticalCenter: parent.verticalCenter
          }
          Text {
            textFormat: Text.PlainText
            text: root.summary ? root.formatClock(root.summary.sunrise) : ""
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.78)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        Row {
          spacing: Style.space(4)
          Text {
            textFormat: Text.PlainText
            text: "\udb81\udd9b"
            color: root.isMuted ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.45) : "#f97316"
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            anchors.verticalCenter: parent.verticalCenter
          }
          Text {
            textFormat: Text.PlainText
            text: root.summary ? root.formatClock(root.summary.sunset) : ""
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.78)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            anchors.verticalCenter: parent.verticalCenter
          }
        }
      }

      Text {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        visible: root.config.auto
          ? (root.summary && root.summary.nextEvent !== null)
          : true
        textFormat: Text.PlainText
        text: root.config.auto
          ? (root.summary ? root.formatCountdown(root.summary.nextEvent) : "")
          : root.formatClock(root.currentDate)
        color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.62)
        font.family: root.fontFamily
        font.pixelSize: Math.max(10, Style.font.caption - 1)
      }
    }

    // Interactive scrub area across the curve plot region
    MouseArea {
      id: scrubArea
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.bottom: parent.bottom
      anchors.topMargin: Style.space(52)
      anchors.bottomMargin: Style.space(26)
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      enabled: root.config.auto

      function updateFromX(mx) {
        var padX = 14
        var plotW = Math.max(10, width - padX * 2)
        var frac = Math.max(0, Math.min(1, (mx - padX) / plotW))
        if (LayoutMirroring.enabled) frac = 1 - frac
        root.previewMinutes = frac * 1439
      }

      onPressed: function(mouse) {
        if (root.playingPreview) previewAnim.stop()
        root.playingPreview = false
        root.scrubbing = true
        updateFromX(mouse.x)
      }
      onPositionChanged: function(mouse) {
        if (pressed || containsMouse) {
          if (root.playingPreview) return
          root.scrubbing = true
          updateFromX(mouse.x)
        }
      }
      onExited: {
        if (!pressed && !root.playingPreview) {
          root.scrubbing = false
        }
      }
      onReleased: {
        if (!containsMouse && !root.playingPreview) {
          root.scrubbing = false
        }
      }
    }
  }
}
