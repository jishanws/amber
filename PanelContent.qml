import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Column {
  id: root

  property var bar: null
  property var config: Model.normalizeSettings({})
  property var currentDate: new Date()
  property color foreground: Commons.Color.foreground
  property color background: Commons.Color.background
  property string fontFamily: Style.font.family

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // Drawer & form state owned by Panel.qml (or defaulted for preview)
  property bool tuneExpanded: false
  property bool locationExpanded: false
  property bool manualCoordinatesExpanded: false
  property string cityQueryDraft: ""
  property string latitudeDraft: ""
  property string longitudeDraft: ""
  property string validationMessage: ""
  property string citySearchStatusKey: ""
  property bool searchingCities: false
  property string locationDetectStatusKey: ""
  property bool detectingLocation: false
  property var cityResults: []
  property bool applyError: false

  // Focus tracking so PanelKeyCatcher knows when a text input has focus
  readonly property bool textInputFocused: cityField.activeFocus ||
    latitudeField.activeFocus || longitudeField.activeFocus

  signal toggleEnabled()
  signal changeMode(bool autoMode)
  signal updateSetting(var changes)
  signal previewTemperatureChanged(int kelvin)
  signal snoozeRequested(int minutes)
  signal resumeSnooze()
  signal toggleTune()
  signal toggleLocation()
  signal toggleManualCoordinates()
  signal editCityQuery(string text)
  signal searchCities()
  signal detectLocation()
  signal selectCity(var location)
  signal editLatitude(string text)
  signal editLongitude(string text)
  signal saveCoordinates()

  // Live preview config while dragging sliders so the curve & glow react in real time
  readonly property var liveConfig: ({
    enabled: config.enabled,
    auto: config.auto,
    scheduleType: config.scheduleType,
    customStartMinutes: config.customStartMinutes,
    customEndMinutes: config.customEndMinutes,
    bedtimeEnabled: config.bedtimeEnabled,
    bedtimeMinutes: config.bedtimeMinutes,
    bedtimeTemperature: bedtimeSlider.dragging ? bedtimeSlider.liveValue : config.bedtimeTemperature,
    city: config.city,
    latitude: config.latitude,
    longitude: config.longitude,
    dayTemperature: daySlider.dragging ? daySlider.liveValue : config.dayTemperature,
    nightTemperature: nightSlider.dragging ? nightSlider.liveValue : config.nightTemperature,
    manualTemperature: manualSlider.dragging ? manualSlider.liveValue : config.manualTemperature,
    fadeMinutes: fadeSlider.dragging ? Math.round(fadeSlider.liveValue) : config.fadeMinutes,
    snoozeUntil: config.snoozeUntil
  })

  readonly property var summary: Model.daySummary(currentDate, liveConfig)
  readonly property var samples: Model.dayCurveSamples(currentDate, liveConfig, 97)
  readonly property bool isSnoozed: summary && summary.phase === "snoozed"

  function formatSnoozeRemaining(mins) {
    var total = Math.max(1, Math.round(mins))
    var h = Math.floor(total / 60)
    var m = total % 60
    if (h > 0 && m > 0) return h + "h " + m + "m"
    if (h > 0) return h + "h"
    return m + "m"
  }

  function formatMinutesClock(mins) {
    var wrapped = ((Math.round(mins) % 1440) + 1440) % 1440
    var h = Math.floor(wrapped / 60)
    var m = wrapped % 60
    return (h < 10 ? "0" : "") + h + ":" + (m < 10 ? "0" : "") + m
  }

  function stepMinutes(current, delta) {
    return ((Math.round(current) + delta) % 1440 + 1440) % 1440
  }

  function stopPreview() {
    amberCurve.stopPreview()
  }

  function focusPrimary() {
    scheduleModeBtn.forceActiveFocus()
  }

  function colorForKelvin(k) {
    var rgb = Model.kelvinToRgb(k)
    return Qt.rgba(rgb.r / 255, rgb.g / 255, rgb.b / 255, 1)
  }

  function warmthToneLabel(kelvin) {
    if (kelvin <= 2200) return strings.t("manual.toneCandle", "Candlelight")
    if (kelvin <= 3100) return strings.t("manual.toneEmber", "Deep ember")
    if (kelvin <= 4200) return strings.t("manual.toneAmber", "Warm amber")
    if (kelvin <= 5500) return strings.t("manual.toneSoft", "Soft white")
    return strings.t("manual.toneDay", "Daylight")
  }

  spacing: Style.space(12)

  // ── 1. Header: Brand + Enable ToggleSwitch ──────────────────────────────
  Item {
    width: parent.width
    height: Math.max(headerLeft.implicitHeight, enableSwitch.implicitHeight)

    Row {
      id: headerLeft
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      spacing: Style.space(9)

      // Organic Baltic Amber stone emblem
      AmberIcon {
        width: Style.space(24)
        height: Style.space(24)
        anchors.verticalCenter: parent.verticalCenter
        color: root.foreground
        warm: root.config.enabled && !root.isSnoozed
        muted: !root.config.enabled || root.isSnoozed
      }

      Text {
        textFormat: Text.PlainText
        text: strings.t("panel.title", "Amber")
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Math.round(Style.font.subtitle * 1.1)
        font.bold: true
        font.letterSpacing: 0.3
        anchors.verticalCenter: parent.verticalCenter
      }
    }

    ToggleSwitch {
      id: enableSwitch
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      checked: root.config.enabled
      foreground: root.foreground
      accent: "#f59e0b"
      onToggled: root.toggleEnabled()
    }
  }

  // ── 2. Hero: Live 24-Hour Sunrise / Sunset Amber Curve ──────────────────
  AmberCurve {
    id: amberCurve
    width: parent.width
    config: root.liveConfig
    currentDate: root.currentDate
    summary: root.summary
    samples: root.samples
    foreground: root.foreground
    background: root.background
    fontFamily: root.fontFamily
    onLivePreviewTemperature: function(kelvin) {
      root.previewTemperatureChanged(kelvin)
    }
  }

  // ── 3. Unified Amber Segmented Mode Switcher (Schedule / Manual) ────────
  Rectangle {
    id: modeGroup
    width: parent.width
    height: Style.space(34)
    radius: Math.max(Style.cornerRadius, Style.space(7))
    color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.05)
    border.width: 1
    border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.12)

    readonly property real pad: Style.space(3)
    readonly property real segWidth: (width - pad * 2) / 2

    // Smooth sliding active amber-glass pill
    Rectangle {
      id: activeSegment
      x: root.config.auto
        ? (LayoutMirroring.enabled ? modeGroup.pad + modeGroup.segWidth : modeGroup.pad)
        : (LayoutMirroring.enabled ? modeGroup.pad : modeGroup.pad + modeGroup.segWidth)
      y: modeGroup.pad
      width: modeGroup.segWidth
      height: modeGroup.height - modeGroup.pad * 2
      radius: Math.max(Style.cornerRadius, Style.space(5))
      color: Qt.rgba(0.96, 0.62, 0.14, 0.18)
      border.width: 1
      border.color: Qt.rgba(0.98, 0.72, 0.24, 0.45)

      Behavior on x { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
    }

    Item {
      id: scheduleModeBtn
      activeFocusOnTab: true
      x: modeGroup.pad
      y: modeGroup.pad
      width: modeGroup.segWidth
      height: modeGroup.height - modeGroup.pad * 2

      Keys.onReturnPressed: if (!root.config.auto) root.changeMode(true)
      Keys.onSpacePressed: if (!root.config.auto) root.changeMode(true)

      Row {
        anchors.centerIn: parent
        spacing: Style.space(6)

        Text {
          textFormat: Text.PlainText
          text: "\udb81\udd9b"
          color: root.config.auto
            ? "#fbbf24"
            : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.58)
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          anchors.verticalCenter: parent.verticalCenter
        }

        Text {
          textFormat: Text.PlainText
          text: strings.t("panel.modeSchedule", "Schedule")
          color: root.config.auto
            ? root.foreground
            : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.66)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: root.config.auto
          anchors.verticalCenter: parent.verticalCenter
        }
      }

      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: if (!root.config.auto) root.changeMode(true)
      }
    }

    Item {
      id: manualModeBtn
      activeFocusOnTab: true
      x: modeGroup.pad + modeGroup.segWidth
      y: modeGroup.pad
      width: modeGroup.segWidth
      height: modeGroup.height - modeGroup.pad * 2

      Keys.onReturnPressed: if (root.config.auto) root.changeMode(false)
      Keys.onSpacePressed: if (root.config.auto) root.changeMode(false)

      Row {
        anchors.centerIn: parent
        spacing: Style.space(6)

        Text {
          textFormat: Text.PlainText
          text: "\udb81\ude2e"
          color: !root.config.auto
            ? "#fbbf24"
            : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.58)
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          anchors.verticalCenter: parent.verticalCenter
        }

        Text {
          textFormat: Text.PlainText
          text: strings.t("panel.modeManual", "Manual")
          color: !root.config.auto
            ? root.foreground
            : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.66)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: !root.config.auto
          anchors.verticalCenter: parent.verticalCenter
        }
      }

      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: if (root.config.auto) root.changeMode(false)
      }
    }
  }

  // ── 4A. Manual Mode: Clean Resin-Glass Warmth Control Card ──────────────
  Rectangle {
    visible: !root.config.auto
    width: parent.width
    height: manualCol.implicitHeight + Style.space(28)
    radius: Math.max(Style.cornerRadius, Style.space(8))
    color: Qt.rgba(0.96, 0.62, 0.14, 0.04)
    border.width: 1
    border.color: Qt.rgba(0.96, 0.62, 0.14, 0.16)

    Column {
      id: manualCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.margins: Style.space(14)
      spacing: Style.space(12)

      // Top row: Dynamic warmth tone label + precision -/+ steppers
      Item {
        width: parent.width
        height: Style.space(24)

        Row {
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(7)

          Rectangle {
            width: Style.space(8)
            height: Style.space(8)
            radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            color: root.colorForKelvin(manualSlider.liveValue)
          }

          Text {
            textFormat: Text.PlainText
            text: root.warmthToneLabel(manualSlider.liveValue)
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        // Precision -100K / +100K steppers
        Row {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(5)

          Rectangle {
            width: Style.space(26)
            height: Style.space(24)
            radius: Math.max(Style.cornerRadius, Style.space(5))
            opacity: root.config.manualTemperature > Model.MIN_TEMPERATURE ? 1.0 : 0.35
            color: minusMouse.containsMouse
              ? Qt.rgba(0.96, 0.62, 0.14, 0.18)
              : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.06)
            border.width: 1
            border.color: minusMouse.containsMouse
              ? Qt.rgba(0.96, 0.62, 0.14, 0.45)
              : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.14)

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "−"
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
            }

            MouseArea {
              id: minusMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              enabled: root.config.manualTemperature > Model.MIN_TEMPERATURE
              onClicked: root.updateSetting({
                manualTemperature: Math.max(Model.MIN_TEMPERATURE, root.config.manualTemperature - 100)
              })
            }
          }

          Rectangle {
            width: Style.space(26)
            height: Style.space(24)
            radius: Math.max(Style.cornerRadius, Style.space(5))
            opacity: root.config.manualTemperature < Model.MAX_TEMPERATURE ? 1.0 : 0.35
            color: plusMouse.containsMouse
              ? Qt.rgba(0.96, 0.62, 0.14, 0.18)
              : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.06)
            border.width: 1
            border.color: plusMouse.containsMouse
              ? Qt.rgba(0.96, 0.62, 0.14, 0.45)
              : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.14)

            Text {
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: "+"
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
            }

            MouseArea {
              id: plusMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              enabled: root.config.manualTemperature < Model.MAX_TEMPERATURE
              onClicked: root.updateSetting({
                manualTemperature: Math.min(Model.MAX_TEMPERATURE, root.config.manualTemperature + 100)
              })
            }
          }
        }
      }

      // Kelvin spectrum slider + aligned min/max scale anchors
      Column {
        width: parent.width
        spacing: Style.space(3)

        KelvinSlider {
          id: manualSlider
          width: parent.width
          value: root.config.manualTemperature
          foreground: root.foreground
          background: root.background
          onMoved: function(kelvin) {
            if (root.config.enabled) root.previewTemperatureChanged(kelvin)
          }
          onReleased: function(kelvin) {
            root.previewTemperatureChanged(0)
            root.updateSetting({ manualTemperature: kelvin })
          }
          onDraggingChanged: {
            if (!dragging) root.previewTemperatureChanged(0)
          }
        }

        Item {
          width: parent.width
          height: Style.space(12)

          Text {
            anchors.left: parent.left
            anchors.leftMargin: Style.space(8)
            textFormat: Text.PlainText
            text: "1000K"
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.38)
            font.family: root.fontFamily
            font.pixelSize: Math.max(9, Style.font.caption - 2)
          }

          Text {
            anchors.right: parent.right
            anchors.rightMargin: Style.space(8)
            textFormat: Text.PlainText
            text: "6500K"
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.38)
            font.family: root.fontFamily
            font.pixelSize: Math.max(9, Style.font.caption - 2)
          }
        }
      }

      // 4 quick warmth preset chips
      Row {
        width: parent.width
        spacing: Style.space(6)

        Repeater {
          model: [
            { key: "preset.candle", fallback: "Candle", kelvin: 2200 },
            { key: "preset.ember", fallback: "Ember", kelvin: 3000 },
            { key: "preset.warm", fallback: "Warm", kelvin: 3800 },
            { key: "preset.day", fallback: "Daylight", kelvin: 6500 }
          ]

          Rectangle {
            required property var modelData
            readonly property bool selected: Math.abs(root.config.manualTemperature - modelData.kelvin) <= 100
            width: (parent.width - parent.spacing * 3) / 4
            height: Style.space(28)
            radius: Math.max(Style.cornerRadius, Style.space(5))
            color: selected
              ? Qt.rgba(0.96, 0.62, 0.14, 0.22)
              : (presetMouse.containsMouse
                  ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.10)
                  : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.04))
            border.width: 1
            border.color: selected
              ? Qt.rgba(0.96, 0.62, 0.14, 0.65)
              : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.12)

            Behavior on color { ColorAnimation { duration: Style.duration(120) } }

            Row {
              anchors.centerIn: parent
              spacing: Style.space(4)

              Rectangle {
                width: Style.space(6)
                height: Style.space(6)
                radius: width / 2
                anchors.verticalCenter: parent.verticalCenter
                color: root.colorForKelvin(modelData.kelvin)
              }

              Text {
                textFormat: Text.PlainText
                text: strings.t(modelData.key, modelData.fallback)
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Math.max(10, Style.font.caption - 1)
                font.bold: selected
                anchors.verticalCenter: parent.verticalCenter
              }
            }

            MouseArea {
              id: presetMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.updateSetting({ manualTemperature: modelData.kelvin })
            }
          }
        }
      }
    }
  }

  // ── 4B. Automatic Mode: Snooze Controls + Expandable Tune Drawer ────────
  Column {
    visible: root.config.auto
    width: parent.width
    spacing: Style.space(10)

    Item {
      width: parent.width
      height: Style.space(30)

      // Default state: Snooze chips (30m / 1h / 2h)
      Row {
        visible: !root.isSnoozed
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(6)

        Row {
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(5)
          rightPadding: Style.space(2)

          Text {
            textFormat: Text.PlainText
            text: "\udb81\udcb2"
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.62)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            anchors.verticalCenter: parent.verticalCenter
          }
          Text {
            textFormat: Text.PlainText
            text: strings.t("snooze.label", "Snooze")
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.72)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        Repeater {
          model: [
            { label: "30m", minutes: 30 },
            { label: "1h", minutes: 60 },
            { label: "2h", minutes: 120 }
          ]

          Rectangle {
            required property var modelData
            height: Style.space(28)
            width: snoozeChipTxt.implicitWidth + Style.space(16)
            radius: Math.max(Style.cornerRadius, Style.space(5))
            color: snoozeMouse.containsMouse
              ? Qt.rgba(0.96, 0.62, 0.14, 0.18)
              : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.05)
            border.width: 1
            border.color: snoozeMouse.containsMouse
              ? Qt.rgba(0.96, 0.62, 0.14, 0.52)
              : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.14)

            Behavior on color { ColorAnimation { duration: Style.duration(120) } }

            Text {
              id: snoozeChipTxt
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: modelData.label
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            MouseArea {
              id: snoozeMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.snoozeRequested(modelData.minutes)
            }
          }
        }
      }

      // Active snooze state: remaining badge + Resume button
      Row {
        visible: root.isSnoozed
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(8)

        Rectangle {
          height: Style.space(26)
          width: activeSnoozeRow.implicitWidth + Style.space(14)
          radius: Math.max(Style.cornerRadius, Style.space(5))
          color: Qt.rgba(0.96, 0.62, 0.14, 0.14)
          border.width: 1
          border.color: Qt.rgba(0.96, 0.62, 0.14, 0.42)

          Row {
            id: activeSnoozeRow
            anchors.centerIn: parent
            spacing: Style.space(5)
            Text {
              textFormat: Text.PlainText
              text: "\udb81\udcb2"
              color: "#fbbf24"
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              anchors.verticalCenter: parent.verticalCenter
            }
            Text {
              textFormat: Text.PlainText
              text: strings.t("snooze.active", "%1 left").arg(root.formatSnoozeRemaining(root.summary ? root.summary.snoozeMinutes : 0))
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              anchors.verticalCenter: parent.verticalCenter
            }
          }
        }

        Button {
          anchors.verticalCenter: parent.verticalCenter
          text: strings.t("snooze.resume", "Resume")
          active: true
          focusable: true
          foreground: root.foreground
          fontFamily: root.fontFamily
          fontSize: Style.font.caption
          onClicked: root.resumeSnooze()
        }
      }

      // Unified Tune / Done chip matching the Snooze controls
      Rectangle {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: Style.space(28)
        width: tuneBtnRow.implicitWidth + Style.space(16)
        radius: Math.max(Style.cornerRadius, Style.space(5))
        color: root.tuneExpanded
          ? Qt.rgba(0.96, 0.62, 0.14, 0.20)
          : (tuneBtnMouse.containsMouse
              ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.10)
              : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.05))
        border.width: 1
        border.color: root.tuneExpanded
          ? Qt.rgba(0.98, 0.72, 0.24, 0.55)
          : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.14)

        Behavior on color { ColorAnimation { duration: Style.duration(120) } }

        Row {
          id: tuneBtnRow
          anchors.centerIn: parent
          spacing: Style.space(5)

          Text {
            visible: !root.tuneExpanded
            textFormat: Text.PlainText
            text: "\udb81\ude2e"
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.78)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            anchors.verticalCenter: parent.verticalCenter
          }

          Text {
            textFormat: Text.PlainText
            text: root.tuneExpanded ? strings.t("schedule.done", "Done") : strings.t("schedule.tune", "Tune")
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: root.tuneExpanded
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        MouseArea {
          id: tuneBtnMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.toggleTune()
        }
      }
    }

    // Expandable tactile sliders for Day, Night, and Fade
    Rectangle {
      visible: root.tuneExpanded
      width: parent.width
      height: tuneCol.implicitHeight + Style.space(28)
      radius: Math.max(Style.cornerRadius, Style.space(8))
      color: Qt.rgba(0.96, 0.62, 0.14, 0.04)
      border.width: 1
      border.color: Qt.rgba(0.96, 0.62, 0.14, 0.16)

      Column {
        id: tuneCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.space(14)
        spacing: Style.space(12)

        // Schedule source switcher: Solar vs Custom fixed hours
        Item {
          width: parent.width
          height: Style.space(26)

          Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: strings.t("settings.scheduleType", "Timing")
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.78)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }

          Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(5)

            Repeater {
              model: [
                { id: "solar", key: "settings.scheduleSolar", fallback: "Solar" },
                { id: "custom", key: "settings.scheduleCustom", fallback: "Custom" }
              ]

              Rectangle {
                required property var modelData
                readonly property bool selected: root.config.scheduleType === modelData.id
                height: Style.space(24)
                width: schedChipTxt.implicitWidth + Style.space(16)
                radius: Math.max(Style.cornerRadius, Style.space(5))
                color: selected
                  ? Qt.rgba(0.96, 0.62, 0.14, 0.22)
                  : (schedChipMouse.containsMouse
                      ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.10)
                      : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.04))
                border.width: 1
                border.color: selected
                  ? Qt.rgba(0.96, 0.62, 0.14, 0.60)
                  : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.14)

                Behavior on color { ColorAnimation { duration: Style.duration(120) } }

                Text {
                  id: schedChipTxt
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: strings.t(modelData.key, modelData.fallback)
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: selected
                }

                MouseArea {
                  id: schedChipMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: if (!selected) root.updateSetting({ scheduleType: modelData.id })
                }
              }
            }
          }
        }

        // Custom fixed hours steppers (visible in Custom mode)
        Row {
          visible: root.config.scheduleType === "custom"
          width: parent.width
          spacing: Style.space(8)

          // Day starts (customEndMinutes)
          Column {
            width: (parent.width - parent.spacing) / 2
            spacing: Style.space(4)

            Text {
              textFormat: Text.PlainText
              text: strings.t("settings.customDayStarts", "Day starts")
              color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.72)
              font.family: root.fontFamily
              font.pixelSize: Math.max(10, Style.font.caption - 1)
            }

            Rectangle {
              width: parent.width
              height: Style.space(26)
              radius: Math.max(Style.cornerRadius, Style.space(5))
              color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.05)
              border.width: 1
              border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.14)

              Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Style.space(26)
                radius: parent.radius
                color: dayMinusMouse.containsMouse ? Qt.rgba(0.96, 0.62, 0.14, 0.18) : "transparent"
                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: "−"
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                }
                MouseArea {
                  id: dayMinusMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.updateSetting({ customEndMinutes: root.stepMinutes(root.config.customEndMinutes, -15) })
                }
              }

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: root.formatMinutesClock(root.config.customEndMinutes)
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Style.space(26)
                radius: parent.radius
                color: dayPlusMouse.containsMouse ? Qt.rgba(0.96, 0.62, 0.14, 0.18) : "transparent"
                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: "+"
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                }
                MouseArea {
                  id: dayPlusMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.updateSetting({ customEndMinutes: root.stepMinutes(root.config.customEndMinutes, 15) })
                }
              }
            }
          }

          // Night starts (customStartMinutes)
          Column {
            width: (parent.width - parent.spacing) / 2
            spacing: Style.space(4)

            Text {
              textFormat: Text.PlainText
              text: strings.t("settings.customNightStarts", "Night starts")
              color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.72)
              font.family: root.fontFamily
              font.pixelSize: Math.max(10, Style.font.caption - 1)
            }

            Rectangle {
              width: parent.width
              height: Style.space(26)
              radius: Math.max(Style.cornerRadius, Style.space(5))
              color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.05)
              border.width: 1
              border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.14)

              Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Style.space(26)
                radius: parent.radius
                color: nightMinusMouse.containsMouse ? Qt.rgba(0.96, 0.62, 0.14, 0.18) : "transparent"
                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: "−"
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                }
                MouseArea {
                  id: nightMinusMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.updateSetting({ customStartMinutes: root.stepMinutes(root.config.customStartMinutes, -15) })
                }
              }

              Text {
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: root.formatMinutesClock(root.config.customStartMinutes)
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Style.space(26)
                radius: parent.radius
                color: nightPlusMouse.containsMouse ? Qt.rgba(0.96, 0.62, 0.14, 0.18) : "transparent"
                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: "+"
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                }
                MouseArea {
                  id: nightPlusMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.updateSetting({ customStartMinutes: root.stepMinutes(root.config.customStartMinutes, 15) })
                }
              }
            }
          }
        }

        // Day temp slider
        Column {
          width: parent.width
          spacing: Style.space(4)

          Item {
            width: parent.width
            height: dayLabelTxt.implicitHeight
            Text {
              id: dayLabelTxt
              anchors.left: parent.left
              textFormat: Text.PlainText
              text: strings.t("settings.dayTemperature", "Daytime")
              color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.78)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
            Row {
              anchors.right: parent.right
              spacing: Style.space(2)
              Text {
                textFormat: Text.PlainText
                text: Commons.I18n.formatNumber(daySlider.liveValue)
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }
              Text {
                textFormat: Text.PlainText
                text: "K"
                color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.55)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
          }

          KelvinSlider {
            id: daySlider
            width: parent.width
            value: root.config.dayTemperature
            foreground: root.foreground
            background: root.background
            onMoved: function(kelvin) { root.previewTemperatureChanged(kelvin) }
            onReleased: function(kelvin) {
              root.previewTemperatureChanged(0)
              root.updateSetting({ dayTemperature: kelvin })
            }
            onDraggingChanged: {
              if (!dragging) root.previewTemperatureChanged(0)
            }
          }
        }

        // Night temp slider
        Column {
          width: parent.width
          spacing: Style.space(4)

          Item {
            width: parent.width
            height: nightLabelTxt.implicitHeight
            Text {
              id: nightLabelTxt
              anchors.left: parent.left
              textFormat: Text.PlainText
              text: root.config.bedtimeEnabled
                ? strings.t("settings.eveningTemperature", "Evening")
                : strings.t("settings.nightTemperature", "Nighttime")
              color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.78)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
            Row {
              anchors.right: parent.right
              spacing: Style.space(2)
              Text {
                textFormat: Text.PlainText
                text: Commons.I18n.formatNumber(nightSlider.liveValue)
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }
              Text {
                textFormat: Text.PlainText
                text: "K"
                color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.55)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
          }

          KelvinSlider {
            id: nightSlider
            width: parent.width
            value: root.config.nightTemperature
            foreground: root.foreground
            background: root.background
            onMoved: function(kelvin) { root.previewTemperatureChanged(kelvin) }
            onReleased: function(kelvin) {
              root.previewTemperatureChanged(0)
              root.updateSetting({ nightTemperature: kelvin })
            }
            onDraggingChanged: {
              if (!dragging) root.previewTemperatureChanged(0)
            }
          }
        }

        // Optional 3rd stage: Bedtime deep amber
        Column {
          width: parent.width
          spacing: Style.space(6)

          Item {
            width: parent.width
            height: Math.max(bedtimeLabelTxt.implicitHeight, bedtimeSwitch.implicitHeight)

            Text {
              id: bedtimeLabelTxt
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: strings.t("settings.bedtime", "Bedtime")
              color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.78)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            ToggleSwitch {
              id: bedtimeSwitch
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              checked: root.config.bedtimeEnabled
              foreground: root.foreground
              accent: "#f59e0b"
              onToggled: root.updateSetting({ bedtimeEnabled: !root.config.bedtimeEnabled })
            }
          }

          Column {
            visible: root.config.bedtimeEnabled
            width: parent.width
            spacing: Style.space(4)

            Item {
              width: parent.width
              height: Style.space(24)

              // Bedtime start time stepper
              Rectangle {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(102)
                height: Style.space(24)
                radius: Math.max(Style.cornerRadius, Style.space(5))
                color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.05)
                border.width: 1
                border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.14)

                Rectangle {
                  anchors.left: parent.left
                  anchors.top: parent.top
                  anchors.bottom: parent.bottom
                  width: Style.space(24)
                  radius: parent.radius
                  color: bedMinusMouse.containsMouse ? Qt.rgba(0.96, 0.62, 0.14, 0.18) : "transparent"
                  Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: "−"
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  MouseArea {
                    id: bedMinusMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.updateSetting({ bedtimeMinutes: root.stepMinutes(root.config.bedtimeMinutes, -15) })
                  }
                }

                Text {
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: root.formatMinutesClock(root.config.bedtimeMinutes)
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }

                Rectangle {
                  anchors.right: parent.right
                  anchors.top: parent.top
                  anchors.bottom: parent.bottom
                  width: Style.space(24)
                  radius: parent.radius
                  color: bedPlusMouse.containsMouse ? Qt.rgba(0.96, 0.62, 0.14, 0.18) : "transparent"
                  Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: "+"
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  MouseArea {
                    id: bedPlusMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.updateSetting({ bedtimeMinutes: root.stepMinutes(root.config.bedtimeMinutes, 15) })
                  }
                }
              }

              Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(2)
                Text {
                  textFormat: Text.PlainText
                  text: Commons.I18n.formatNumber(bedtimeSlider.liveValue)
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }
                Text {
                  textFormat: Text.PlainText
                  text: "K"
                  color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.55)
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                }
              }
            }

            KelvinSlider {
              id: bedtimeSlider
              width: parent.width
              value: root.config.bedtimeTemperature
              foreground: root.foreground
              background: root.background
              onMoved: function(kelvin) { root.previewTemperatureChanged(kelvin) }
              onReleased: function(kelvin) {
                root.previewTemperatureChanged(0)
                root.updateSetting({ bedtimeTemperature: kelvin })
              }
              onDraggingChanged: {
                if (!dragging) root.previewTemperatureChanged(0)
              }
            }
          }
        }

        // Fade duration slider (native PanelSlider)
        Column {
          width: parent.width
          spacing: Style.space(4)

          Item {
            width: parent.width
            height: fadeLabelTxt.implicitHeight
            Text {
              id: fadeLabelTxt
              anchors.left: parent.left
              textFormat: Text.PlainText
              text: strings.t("settings.fadeMinutes", "Transition")
              color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.78)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
            Text {
              anchors.right: parent.right
              textFormat: Text.PlainText
              text: strings.t("settings.fadeMinutesValue", "%1 min").arg(Commons.I18n.formatNumber(Math.round(fadeSlider.liveValue)))
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }
          }

          PanelSlider {
            id: fadeSlider
            width: parent.width
            bar: root.bar
            minimum: 0
            maximum: 180
            step: 5
            integer: true
            value: root.config.fadeMinutes
            fillColor: "#f59e0b"
            knobColor: "#fbbf24"
            onReleased: function(val) {
              var snapped = Math.round(val / 5) * 5
              root.updateSetting({ fadeMinutes: Math.max(0, Math.min(180, snapped)) })
            }
          }
        }

        // Reset defaults row
        Item {
          readonly property bool isDefault:
            root.config.scheduleType === "solar" &&
            root.config.customStartMinutes === Model.DEFAULT_CUSTOM_START_MINUTES &&
            root.config.customEndMinutes === Model.DEFAULT_CUSTOM_END_MINUTES &&
            !root.config.bedtimeEnabled &&
            root.config.bedtimeMinutes === Model.DEFAULT_BEDTIME_MINUTES &&
            root.config.bedtimeTemperature === Model.BEDTIME_TEMPERATURE &&
            root.config.dayTemperature === Model.DAY_TEMPERATURE &&
            root.config.nightTemperature === Model.NIGHT_TEMPERATURE &&
            root.config.fadeMinutes === 45
          width: parent.width
          height: resetBtn.implicitHeight

          Button {
            id: resetBtn
            anchors.right: parent.right
            text: strings.t("schedule.resetDefaults", "Reset defaults")
            enabled: !parent.isDefault
            opacity: parent.isDefault ? 0.45 : 1.0
            bordered: true
            focusable: true
            foreground: root.foreground
            fontFamily: root.fontFamily
            fontSize: Style.font.caption
            onClicked: root.updateSetting({
              scheduleType: "solar",
              customStartMinutes: Model.DEFAULT_CUSTOM_START_MINUTES,
              customEndMinutes: Model.DEFAULT_CUSTOM_END_MINUTES,
              bedtimeEnabled: false,
              bedtimeMinutes: Model.DEFAULT_BEDTIME_MINUTES,
              bedtimeTemperature: Model.BEDTIME_TEMPERATURE,
              dayTemperature: Model.DAY_TEMPERATURE,
              nightTemperature: Model.NIGHT_TEMPERATURE,
              fadeMinutes: 45
            })
          }
        }
      }
    }
  }

  PanelSeparator {
    visible: !(root.config.auto && root.config.scheduleType === "custom")
    foreground: root.foreground
  }

  // ── 5. Compact Location Bar & Expandable Search Drawer ──────────────────
  Column {
    visible: !(root.config.auto && root.config.scheduleType === "custom")
    width: parent.width
    spacing: Style.space(8)

    Item {
      width: parent.width
      height: Math.max(locLeft.implicitHeight, locBtn.implicitHeight)

      Item {
        id: locLeft
        anchors.left: parent.left
        anchors.right: locBtn.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        implicitHeight: locLeftRow.implicitHeight
        height: implicitHeight

        Row {
          id: locLeftRow
          width: parent.width
          spacing: Style.space(6)

          Text {
            textFormat: Text.PlainText
            text: "\udb80\udf4e"
            color: root.config.latitude !== null ? "#f59e0b" : Commons.Color.warning
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            anchors.verticalCenter: parent.verticalCenter
          }

          Text {
            width: parent.width - Style.space(22)
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: root.config.latitude !== null
              ? (root.config.city !== ""
                  ? root.config.city
                  : strings.t("settings.selectedCoordinates", "%1°, %2°")
                      .arg(Commons.I18n.formatNumber(root.config.latitude, 4))
                      .arg(Commons.I18n.formatNumber(root.config.longitude, 4)))
              : strings.t("settings.locationUnset", "No location set")
            color: root.config.latitude !== null
              ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.85)
              : Commons.Color.warning
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: root.toggleLocation()
        }
      }

      // Unified Change / Set location / Done chip
      Rectangle {
        id: locBtn
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: Style.space(26)
        width: locBtnTxt.implicitWidth + Style.space(16)
        radius: Math.max(Style.cornerRadius, Style.space(5))
        color: (root.locationExpanded || root.config.latitude === null)
          ? Qt.rgba(0.96, 0.62, 0.14, 0.20)
          : (locBtnMouse.containsMouse
              ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.10)
              : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.05))
        border.width: 1
        border.color: (root.locationExpanded || root.config.latitude === null)
          ? Qt.rgba(0.98, 0.72, 0.24, 0.55)
          : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.14)

        Behavior on color { ColorAnimation { duration: Style.duration(120) } }

        Text {
          id: locBtnTxt
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: root.locationExpanded
            ? strings.t("schedule.done", "Done")
            : (root.config.latitude !== null ? strings.t("action.change", "Change") : strings.t("action.setLocation", "Set location"))
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: root.locationExpanded || root.config.latitude === null
        }

        MouseArea {
          id: locBtnMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.toggleLocation()
        }
      }
    }

    // Location search & manual coordinate drawer
    Rectangle {
      visible: root.locationExpanded
      width: parent.width
      height: locCol.implicitHeight + Style.space(28)
      radius: Math.max(Style.cornerRadius, Style.space(8))
      color: Qt.rgba(0.96, 0.62, 0.14, 0.04)
      border.width: 1
      border.color: Qt.rgba(0.96, 0.62, 0.14, 0.16)

      Column {
        id: locCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Style.space(14)
        spacing: Style.space(10)

        Row {
          width: parent.width
          spacing: Style.space(8)

          TextField {
            id: cityField
            width: parent.width - citySearchBtn.implicitWidth - parent.spacing
            enabled: !root.searchingCities && !root.detectingLocation
            text: root.cityQueryDraft
            placeholderText: strings.t("settings.cityPlaceholder", "Search city")
            foreground: root.foreground
            font.family: root.fontFamily
            onTextEdited: root.editCityQuery(text)
            onAccepted: root.searchCities()
          }

          Button {
            id: citySearchBtn
            height: cityField.height
            text: root.searchingCities ? strings.t("action.searching", "Searching…") : strings.t("action.search", "Search")
            enabled: !root.searchingCities && !root.detectingLocation
            bordered: true
            focusable: true
            foreground: root.foreground
            fontFamily: root.fontFamily
            fontSize: Style.font.caption
            onClicked: root.searchCities()
          }
        }

        Text {
          visible: root.searchingCities || root.detectingLocation ||
            root.citySearchStatusKey !== "" || root.locationDetectStatusKey !== ""
          width: parent.width
          textFormat: Text.PlainText
          text: root.searchingCities
            ? strings.t("action.searching", "Searching…")
            : root.detectingLocation
              ? strings.t("action.detectingLocation", "Detecting…")
              : root.locationDetectStatusKey !== ""
                ? strings.t(root.locationDetectStatusKey, root.locationDetectStatusKey)
                : strings.t(root.citySearchStatusKey, root.citySearchStatusKey)
          color: root.citySearchStatusKey === "settings.cityLookupInvalid" ||
            root.citySearchStatusKey === "settings.cityLookupFailed" ||
            root.locationDetectStatusKey === "settings.detectLocationInvalid" ||
            root.locationDetectStatusKey === "settings.detectLocationFailed"
            ? Commons.Color.urgent
            : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.7)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
        }

        // Styled city search results list
        Rectangle {
          visible: root.cityResults.length > 0
          width: parent.width
          height: resultsCol.implicitHeight + Style.space(4)
          radius: Math.max(Style.cornerRadius, Style.space(6))
          color: Qt.rgba(root.background.r, root.background.g, root.background.b, 0.55)
          border.width: 1
          border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.14)
          clip: true

          Column {
            id: resultsCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Style.space(2)
            spacing: Style.space(1)

            Repeater {
              model: root.cityResults

              Rectangle {
                required property var modelData
                width: parent.width
                height: Style.space(30)
                radius: Math.max(Style.cornerRadius, Style.space(4))
                color: resultMouse.containsMouse
                  ? Qt.rgba(0.96, 0.62, 0.14, 0.16)
                  : "transparent"

                Behavior on color { ColorAnimation { duration: Style.duration(100) } }

                Row {
                  anchors.fill: parent
                  anchors.leftMargin: Style.space(8)
                  anchors.rightMargin: Style.space(8)
                  spacing: Style.space(7)

                  Text {
                    textFormat: Text.PlainText
                    text: "\udb80\udf4e"
                    color: resultMouse.containsMouse ? "#fbbf24" : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.45)
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    anchors.verticalCenter: parent.verticalCenter
                  }

                  Text {
                    width: parent.width - Style.space(22)
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    text: modelData.label
                    color: root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    anchors.verticalCenter: parent.verticalCenter
                  }
                }

                MouseArea {
                  id: resultMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.selectCity(modelData)
                }
              }
            }
          }
        }

        // Manual coordinates disclosure toggle + on-demand IP location detection
        Item {
          width: parent.width
          height: Math.max(coordToggleRow.implicitHeight + Style.space(2), detectLocationBtn.implicitHeight)

          Item {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: coordToggleRow.implicitWidth
            height: coordToggleRow.implicitHeight + Style.space(2)

            Row {
              id: coordToggleRow
              anchors.verticalCenter: parent.verticalCenter
              spacing: Style.space(5)

              Text {
                textFormat: Text.PlainText
                text: root.manualCoordinatesExpanded ? "▾" : "▸"
                color: coordToggleMouse.containsMouse
                  ? "#fbbf24"
                  : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.45)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                anchors.verticalCenter: parent.verticalCenter
              }

              Text {
                id: coordToggleLink
                textFormat: Text.PlainText
                text: root.manualCoordinatesExpanded
                  ? strings.t("action.hideCoordinates", "Hide coordinates")
                  : strings.t("action.enterCoordinates", "Manual coordinates")
                color: coordToggleMouse.containsMouse
                  ? "#fbbf24"
                  : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.58)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                anchors.verticalCenter: parent.verticalCenter

                Behavior on color { ColorAnimation { duration: Style.duration(120) } }
              }
            }

            MouseArea {
              id: coordToggleMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.toggleManualCoordinates()
            }
          }

          Button {
            id: detectLocationBtn
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.detectingLocation
              ? strings.t("action.detectingLocation", "Detecting…")
              : strings.t("action.detectLocation", "Detect now")
            enabled: !root.detectingLocation && !root.searchingCities
            bordered: true
            focusable: true
            foreground: root.foreground
            fontFamily: root.fontFamily
            fontSize: Style.font.caption
            onClicked: root.detectLocation()
          }
        }

        Column {
          visible: root.manualCoordinatesExpanded
          width: parent.width
          spacing: Style.space(6)

          Row {
            width: parent.width
            spacing: Style.space(8)

            Column {
              width: (parent.width - parent.spacing) / 2
              spacing: Style.space(3)
              Text {
                textFormat: Text.PlainText
                text: strings.t("settings.latitude", "Latitude")
                color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.8)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
              TextField {
                id: latitudeField
                width: parent.width
                text: root.latitudeDraft
                placeholderText: strings.t("settings.latitude", "Latitude")
                foreground: root.foreground
                font.family: root.fontFamily
                onTextEdited: root.editLatitude(text)
              }
            }

            Column {
              width: (parent.width - parent.spacing) / 2
              spacing: Style.space(3)
              Text {
                textFormat: Text.PlainText
                text: strings.t("settings.longitude", "Longitude")
                color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.8)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
              TextField {
                id: longitudeField
                width: parent.width
                text: root.longitudeDraft
                placeholderText: strings.t("settings.longitude", "Longitude")
                foreground: root.foreground
                font.family: root.fontFamily
                onTextEdited: root.editLongitude(text)
              }
            }
          }

          Text {
            visible: root.validationMessage !== ""
            width: parent.width
            textFormat: Text.PlainText
            text: root.validationMessage
            color: Commons.Color.urgent
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }

          Item {
            width: parent.width
            height: saveCoordBtn.implicitHeight

            Button {
              id: saveCoordBtn
              anchors.right: parent.right
              text: strings.t("action.saveCoordinates", "Save")
              active: true
              bordered: true
              focusable: true
              foreground: root.foreground
              fontFamily: root.fontFamily
              fontSize: Style.font.caption
              onClicked: root.saveCoordinates()
            }
          }
        }
      }
    }
  }

  // Apply error banner (only shown if hyprsunset fails)
  Text {
    visible: root.applyError
    width: parent.width
    textFormat: Text.PlainText
    text: strings.t("status.applyError", "Could not apply hyprsunset temperature")
    color: Commons.Color.urgent
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
    wrapMode: Text.WordWrap
  }
}
