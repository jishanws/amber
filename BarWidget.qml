import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

BarWidget {
  id: root
  moduleName: "jishan.amber"

  property int currentTemperature: 0
  property bool hasAppliedFilter: false
  property int appliedTemperature: 0
  property bool applyPending: false
  property bool pendingIdentity: false
  property int pendingTemperature: 0
  property bool inFlightIdentity: false
  property int inFlightTemperature: 0
  property bool applyError: false
  property string statusKey: "status.locationNeeded"
  property string currentPhase: "locationNeeded"
  property int previewTemperature: 0
  property int _queuedPreviewTemperature: 0

  readonly property var config: Model.normalizeSettings(settings)
  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    target.bar = root.bar
    target.settings = root.settings
    target.anchorItem = button
    target.hostWidget = root
  }

  function saveSettings(changes) {
    var entry = { id: root.moduleName }
    for (var key in root.settings) {
      if (key !== "id") entry[key] = root.settings[key]
    }
    for (var changedKey in changes) entry[changedKey] = changes[changedKey]
    root.settings = entry
    if (root.bar && root.bar.shell && typeof root.bar.shell.updateEntryInline === "function")
      root.bar.shell.updateEntryInline(root.moduleName, entry)
    Qt.callLater(root.updateSchedule)
  }

  function requestFilter(temperature, identity) {
    if (applyProcess.running) {
      if (root.inFlightIdentity === identity &&
        (identity || root.inFlightTemperature === temperature)) {
        root.applyPending = false
        return
      }
      root.applyPending = true
      root.pendingIdentity = identity
      root.pendingTemperature = temperature
      return
    }

    if (identity && !root.hasAppliedFilter) return
    if (!identity && root.hasAppliedFilter && root.appliedTemperature === temperature) return
    root.runFilter(temperature, identity)
  }

  function runFilter(temperature, identity) {
    root.inFlightIdentity = identity
    root.inFlightTemperature = temperature
    if (identity) {
      applyProcess.command = [
        "bash", "-lc",
        "pgrep -x hyprsunset >/dev/null || setsid uwsm-app -- hyprsunset >/dev/null 2>&1 & " +
        "for _ in 1 2 3 4 5; do hyprctl hyprsunset identity >/dev/null 2>&1 && exit 0; sleep 0.25; done; " +
        "exec hyprctl hyprsunset identity"
      ]
    } else {
      applyProcess.command = [
        "bash", "-lc",
        "pgrep -x hyprsunset >/dev/null || setsid uwsm-app -- hyprsunset >/dev/null 2>&1 & " +
        "for _ in 1 2 3 4 5; do hyprctl hyprsunset temperature \"$1\" >/dev/null 2>&1 && exit 0; sleep 0.25; done; " +
        "exec hyprctl hyprsunset temperature \"$1\"",
        "amber", String(temperature)
      ]
    }
    applyProcess.running = true
  }

  function setPreviewTemperature(kelvin) {
    var k = Number(kelvin)
    if (!isFinite(k) || k <= 0) {
      previewThrottleTimer.stop()
      root._queuedPreviewTemperature = 0
      if (root.previewTemperature !== 0) {
        root.previewTemperature = 0
        root.updateSchedule()
      }
      return
    }
    var snapped = Math.max(
      Model.MIN_TEMPERATURE,
      Math.min(Model.MAX_TEMPERATURE, Math.round(k / 50) * 50)
    )
    if (root.previewTemperature === snapped && !previewThrottleTimer.running) return
    root._queuedPreviewTemperature = snapped
    if (!previewThrottleTimer.running) {
      root.previewTemperature = snapped
      root.requestFilter(snapped, false)
      previewThrottleTimer.start()
    }
  }

  function updateSchedule() {
    var now = new Date()
    var current = Model.normalizeSettings(root.settings)
    var summary = Model.daySummary(now, current)
    root.currentPhase = summary.phase

    // Do not clobber an active live hover/slider preview
    if (root.previewTemperature > 0) return

    if (!current.enabled) {
      root.currentTemperature = 0
      root.statusKey = "status.paused"
      root.requestFilter(0, true)
      return
    }

    if (summary.snoozeMinutes > 0) {
      root.currentTemperature = 0
      root.statusKey = "status.snoozed"
      root.requestFilter(0, true)
      return
    }

    // Clear expired snoozeUntil once elapsed
    if (current.snoozeUntil > 0 && summary.snoozeMinutes === 0) {
      root.saveSettings({ snoozeUntil: 0 })
      return
    }

    var target
    if (current.auto) {
      if (!Model.hasScheduleConfig(current)) {
        root.currentTemperature = 0
        root.statusKey = "status.locationNeeded"
        root.requestFilter(0, true)
        return
      }
      target = Model.temperatureAt(now, current)
    } else {
      target = current.manualTemperature
    }

    if (target === null || target === undefined) {
      root.currentTemperature = 0
      root.statusKey = "status.scheduleUnavailable"
      root.requestFilter(0, true)
      return
    }

    root.currentTemperature = target
    root.statusKey = current.auto ? "status.automatic" : "status.manual"
    root.requestFilter(target, false)
  }

  function togglePanel() {
    if (panelLoader.item) panelLoader.item.toggle()
  }

  function nudgeTemperature(delta) {
    var step = Number(delta)
    if (!isFinite(step) || step === 0) return
    var base = root.currentTemperature > 0 ? root.currentTemperature : root.config.manualTemperature
    var next = Math.max(
      Model.MIN_TEMPERATURE,
      Math.min(Model.MAX_TEMPERATURE, Math.round((base + step) / 50) * 50)
    )
    root.saveSettings({
      enabled: true,
      auto: false,
      snoozeUntil: 0,
      manualTemperature: next
    })
  }

  function snoozeFor(minutes) {
    var parsed = Number(minutes)
    var mins = (isFinite(parsed) && parsed > 0) ? Math.max(1, Math.min(1440, Math.round(parsed))) : 60
    root.saveSettings({
      enabled: true,
      snoozeUntil: Date.now() + mins * 60000
    })
  }

  readonly property bool opened: panelLoader.item ? panelLoader.item.opened : false

  function open() {
    if (panelLoader.item) panelLoader.item.openFromHotkey()
  }

  function close() {
    if (panelLoader.item) panelLoader.item.close()
  }

  function closeForPopoutSwitch() {
    if (panelLoader.item) panelLoader.item.closeForPopoutSwitch()
  }

  readonly property bool popoutSwitchClosing: panelLoader.item
    ? panelLoader.item.popoutSwitchClosing
    : false

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onBarChanged: injectPanel()
  onSettingsChanged: {
    injectPanel()
    Qt.callLater(updateSchedule)
  }

  Component.onCompleted: Qt.callLater(updateSchedule)

  Timer {
    id: previewThrottleTimer
    interval: 65
    repeat: false
    onTriggered: {
      if (root._queuedPreviewTemperature > 0 && root._queuedPreviewTemperature !== root.previewTemperature) {
        root.previewTemperature = root._queuedPreviewTemperature
        root.requestFilter(root._queuedPreviewTemperature, false)
        previewThrottleTimer.start()
      }
    }
  }

  Timer {
    interval: 60000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: root.updateSchedule()
  }

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }

  Process {
    id: applyProcess
    onExited: function(exitCode) {
      if (exitCode === 0) {
        root.applyError = false
        root.hasAppliedFilter = !root.inFlightIdentity
        root.appliedTemperature = root.inFlightTemperature
      } else {
        root.applyError = true
        console.warn("Amber: hyprsunset command failed with exit code " + exitCode)
      }

      if (root.applyPending) {
        var nextIdentity = root.pendingIdentity
        var nextTemperature = root.pendingTemperature
        root.applyPending = false
        root.requestFilter(nextTemperature, nextIdentity)
      }
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    slotSize: Style.bar.statusSlot
    active: false
    tooltipText: root.applyError
      ? strings.t("status.applyError", "Could not apply hyprsunset temperature")
      : root.currentTemperature > 0
        ? strings.t("status.currentTemperature", "Amber · %1 K").arg(Commons.I18n.formatNumber(root.currentTemperature))
        : strings.t(root.statusKey, "Amber")

    iconComponent: Component {
      AmberIcon {
        implicitWidth: Style.bar.iconSize
        implicitHeight: Style.bar.iconSize
        color: button.foreground
        warm: false
        muted: !root.config.enabled || root.currentPhase === "snoozed"
      }
    }

    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.saveSettings({ enabled: !root.config.enabled, snoozeUntil: 0 })
      } else if (mouseButton === Qt.MiddleButton) {
        if (root.currentPhase === "snoozed") {
          root.saveSettings({ enabled: true, snoozeUntil: 0 })
        } else {
          root.snoozeFor(60)
        }
      } else {
        root.togglePanel()
      }
    }

    WheelHandler {
      acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
      onWheel: function(event) {
        if (event.angleDelta.y > 0) root.nudgeTemperature(200)
        else if (event.angleDelta.y < 0) root.nudgeTemperature(-200)
      }
    }
  }

  ShellIpc {
    target: "jishan.amber"

    function toggle(): void {
      root.saveSettings({ enabled: !root.config.enabled, snoozeUntil: 0 })
    }

    function pause(): void {
      root.saveSettings({ enabled: false, snoozeUntil: 0 })
    }

    function resume(): void {
      root.saveSettings({ enabled: true, snoozeUntil: 0 })
    }

    function snooze(minutes: string): void {
      root.snoozeFor(minutes)
    }

    function schedule(): void {
      root.saveSettings({ enabled: true, auto: true, snoozeUntil: 0 })
    }

    function setTemp(kelvin: string): void {
      var k = Number(kelvin)
      if (!isFinite(k)) return
      var clamped = Math.max(Model.MIN_TEMPERATURE, Math.min(Model.MAX_TEMPERATURE, Math.round(k / 50) * 50))
      root.saveSettings({ enabled: true, auto: false, snoozeUntil: 0, manualTemperature: clamped })
    }

    function nudge(delta: string): void {
      root.nudgeTemperature(delta)
    }

    function status(): string {
      var summary = Model.daySummary(new Date(), root.config)
      return JSON.stringify({
        enabled: root.config.enabled,
        auto: root.config.auto,
        scheduleType: root.config.scheduleType,
        phase: summary.phase,
        temperature: root.currentTemperature,
        snoozeMinutes: summary.snoozeMinutes
      })
    }
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }
}
