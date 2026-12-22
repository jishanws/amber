import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Item {
  id: root

  property int value: 3500
  property int minimum: Model.MIN_TEMPERATURE
  property int maximum: Model.MAX_TEMPERATURE
  property int step: 100
  property bool dragging: false
  property int liveValue: value
  property color foreground: Commons.Color.foreground
  property color background: Commons.Color.background

  onValueChanged: if (!dragging) liveValue = value

  signal moved(int kelvin)
  signal released(int kelvin)

  readonly property real range: Math.max(1, maximum - minimum)
  readonly property real progress: Math.max(0, Math.min(1, (liveValue - minimum) / range))
  readonly property bool mirrored: LayoutMirroring.enabled
  readonly property bool hot: mouseArea.containsMouse || dragging
  readonly property var currentRgb: Model.kelvinToRgb(liveValue)
  readonly property color knobFill: Qt.rgba(currentRgb.r / 255, currentRgb.g / 255, currentRgb.b / 255, 1)

  readonly property real trackHeight: Math.max(6, Style.space(7))
  readonly property real knobSize: Math.max(15, Style.space(16))

  implicitWidth: Style.space(260)
  implicitHeight: Math.max(Style.space(24), knobSize + Style.space(8))

  function trackX(fraction) {
    return track.x + track.width * (root.mirrored ? 1 - fraction : fraction)
  }

  function snap(raw) {
    var snapped = Math.round(raw / root.step) * root.step
    return Math.max(root.minimum, Math.min(root.maximum, snapped))
  }

  // True blackbody Kelvin spectrum track (1000K ember -> 3500K amber -> 6500K daylight)
  Rectangle {
    id: track
    anchors.verticalCenter: parent.verticalCenter
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: root.knobSize / 2
    anchors.rightMargin: root.knobSize / 2
    height: root.trackHeight
    radius: height / 2
    border.width: 1
    border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.16)

    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop { position: 0.00; color: "#ff5c1a" } // 1000K deep ember
      GradientStop { position: 0.25; color: "#ff9933" } // 2375K candlelight
      GradientStop { position: 0.48; color: "#ffc470" } // 3640K warm amber
      GradientStop { position: 0.72; color: "#ffe3be" } // 4960K soft golden
      GradientStop { position: 1.00; color: "#eef5ff" } // 6500K crisp daylight
    }
  }

  // Soft glow halo behind the thumb
  Rectangle {
    width: root.knobSize + Style.space(10)
    height: width
    radius: width / 2
    anchors.verticalCenter: track.verticalCenter
    x: root.trackX(root.progress) - width / 2
    color: Qt.rgba(root.knobFill.r, root.knobFill.g, root.knobFill.b, root.hot ? 0.36 : 0.18)

    Behavior on x {
      enabled: !root.dragging
      NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
    }
    Behavior on color { ColorAnimation { duration: Style.duration(140) } }
  }

  // Crisp glowing amber-bead thumb
  Rectangle {
    id: knob
    width: root.knobSize
    height: root.knobSize
    radius: width / 2
    anchors.verticalCenter: track.verticalCenter
    x: root.trackX(root.progress) - width / 2
    color: root.knobFill
    border.width: 2
    border.color: root.background
    scale: root.hot ? 1.14 : 1.0

    // Subtle cabochon specular glint
    Rectangle {
      width: Math.max(4, parent.width * 0.30)
      height: width
      radius: width / 2
      x: parent.width * 0.24
      y: parent.height * 0.20
      color: Qt.rgba(1, 1, 1, 0.55)
    }

    Behavior on x {
      enabled: !root.dragging
      NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
    }
    Behavior on scale {
      NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic }
    }
  }

  MouseArea {
    id: mouseArea
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor

    function kelvinFromX(mx) {
      if (track.width <= 0) return root.minimum
      var frac = Math.max(0, Math.min(1, (mx - track.x) / track.width))
      if (root.mirrored) frac = 1 - frac
      return root.snap(root.minimum + frac * root.range)
    }

    onPressed: function(mouse) {
      root.dragging = true
      var next = kelvinFromX(mouse.x)
      root.liveValue = next
      root.moved(next)
    }
    onPositionChanged: function(mouse) {
      if (!root.dragging) return
      var next = kelvinFromX(mouse.x)
      if (next !== root.liveValue) {
        root.liveValue = next
        root.moved(next)
      }
    }
    onReleased: {
      if (!root.dragging) return
      root.dragging = false
      root.released(root.liveValue)
    }
    onCanceled: {
      if (!root.dragging) return
      root.dragging = false
      root.liveValue = root.value
    }
    onWheel: function(wheel) {
      if (wheel.angleDelta.y === 0) return
      var delta = wheel.angleDelta.y > 0 ? root.step : -root.step
      var next = root.snap(root.liveValue + delta)
      if (next !== root.liveValue) {
        root.liveValue = next
        root.moved(next)
        root.released(next)
      }
    }
  }
}
