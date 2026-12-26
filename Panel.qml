import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Item {
  id: root

  property var bar: null
  property var settings: ({})
  property var anchorItem: null
  property var hostWidget: null
  property bool opened: false
  property bool popoutSwitchClosing: false

  property var currentDate: new Date()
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
  property bool _detectFailed: false
  property var cityResults: []

  readonly property var config: Model.normalizeSettings(settings)
  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color background: bar ? bar.background : Commons.Color.background
  LayoutMirroring.enabled: Commons.I18n.rightToLeft
  LayoutMirroring.childrenInherit: true

  function loadDrafts() {
    var current = Model.normalizeSettings(root.settings)
    cityQueryDraft = ""
    latitudeDraft = current.latitude === null ? "" : String(current.latitude)
    longitudeDraft = current.longitude === null ? "" : String(current.longitude)
    validationMessage = ""
  }

  function open() {
    root.popoutSwitchClosing = false
    root.currentDate = new Date()
    root.opened = true
    root.tuneExpanded = false
    root.locationExpanded = (root.config.auto && root.config.scheduleType !== "custom" && root.config.latitude === null)
    root.manualCoordinatesExpanded = false
    root.cityResults = []
    root.citySearchStatusKey = ""
    root.locationDetectStatusKey = ""
    root.loadDrafts()
  }

  function openFromHotkey() {
    root.open()
  }

  function clearPreview() {
    if (root.hostWidget && typeof root.hostWidget.setPreviewTemperature === "function") {
      root.hostWidget.setPreviewTemperature(0)
    }
  }

  function close() {
    root.popoutSwitchClosing = false
    root.opened = false
    root.clearPreview()
  }

  function closeForPopoutSwitch() {
    root.popoutSwitchClosing = true
    root.opened = false
    root.clearPreview()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function switchPanel(direction) {
    if (root.bar && root.hostWidget && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.hostWidget, direction)
    return false
  }

  function savePartial(changes) {
    if (root.hostWidget && typeof root.hostWidget.saveSettings === "function") {
      root.hostWidget.saveSettings(changes)
    }
  }

  function searchCities() {
    var query = String(root.cityQueryDraft).replace(/^\s+|\s+$/g, "")
    if (!Model.isValidCityQuery(query)) {
      root.cityResults = []
      root.citySearchStatusKey = "settings.cityQueryInvalid"
      return
    }

    if (geocodeProcess.running || detectLocationProcess.running) return
    root.searchingCities = true
    root.cityResults = []
    root.citySearchStatusKey = ""
    root.locationDetectStatusKey = ""
    geocodeProcess.command = [
      "curl", "-fsS", "--proto", "=https", "--connect-timeout", "4", "--max-time", "8",
      "--max-filesize", "65536", "--get", "https://geocoding-api.open-meteo.com/v1/search",
      "--data-urlencode", "name=" + query,
      "--data-urlencode", "count=5",
      "--data-urlencode", "language=en",
      "--data-urlencode", "format=json"
    ]
    geocodeProcess.running = true
  }

  function receiveCityResults(raw) {
    var response = Model.parseGeocodingResults(raw)
    if (!response.valid) {
      root.cityResults = []
      root.citySearchStatusKey = "settings.cityLookupInvalid"
      return
    }
    root.cityResults = response.results
    root.citySearchStatusKey = response.results.length > 0 ? "" : "settings.cityNoResults"
  }

  function detectLocation() {
    if (detectLocationProcess.running || geocodeProcess.running) return
    root._detectFailed = false
    root.detectingLocation = true
    root.cityResults = []
    root.citySearchStatusKey = ""
    root.locationDetectStatusKey = ""
    detectLocationProcess.command = [
      "curl", "-fsS", "--proto", "=https", "--connect-timeout", "4", "--max-time", "8",
      "--max-filesize", "16384", "https://get.geojs.io/v1/ip/geo.json"
    ]
    detectLocationProcess.running = true
  }

  function receiveDetectedLocation(raw) {
    var response = Model.parseIpLocationResult(raw)
    if (!response.valid || !response.location) {
      root.locationDetectStatusKey = "settings.detectLocationInvalid"
      return
    }
    root.selectCity(response.location)
  }

  function selectCity(location) {
    if (!location || !Model.isValidLocation(location.latitude, location.longitude)) return
    root.cityQueryDraft = ""
    root.latitudeDraft = String(location.latitude)
    root.longitudeDraft = String(location.longitude)
    root.cityResults = []
    root.citySearchStatusKey = ""
    root.locationDetectStatusKey = ""
    root.validationMessage = ""
    root.locationExpanded = false
    root.manualCoordinatesExpanded = false
    root.savePartial({
      city: location.label,
      latitude: location.latitude,
      longitude: location.longitude
    })
  }

  function saveCoordinates() {
    var latitudeEmpty = String(root.latitudeDraft).trim() === ""
    var longitudeEmpty = String(root.longitudeDraft).trim() === ""
    var latitude = latitudeEmpty ? null : Number(root.latitudeDraft)
    var longitude = longitudeEmpty ? null : Number(root.longitudeDraft)

    if (latitudeEmpty !== longitudeEmpty ||
      (!latitudeEmpty && !Model.isValidLocation(latitude, longitude))) {
      root.validationMessage = strings.t("settings.locationInvalid")
      return
    }

    root.validationMessage = ""
    root.locationDetectStatusKey = ""
    var sameLocation = !latitudeEmpty && !longitudeEmpty &&
      root.config.latitude === latitude && root.config.longitude === longitude
    root.locationExpanded = false
    root.manualCoordinatesExpanded = false
    root.savePartial({
      city: sameLocation ? root.config.city : "",
      latitude: latitude,
      longitude: longitude
    })
  }

  onOpenedChanged: if (!opened) clearPreview()
  onSettingsChanged: loadDrafts()
  Component.onCompleted: loadDrafts()

  // Live clock tick ONLY while panel is open
  Timer {
    interval: 30000
    repeat: true
    running: root.opened
    onTriggered: root.currentDate = new Date()
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.hostWidget || root
    bar: root.bar
    open: root.opened
    centerOnBar: false
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight, Style.space(620))

    content: PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      implicitHeight: panelContent.implicitHeight
      blocked: panelContent.textInputFocused
      onCloseRequested: root.close()
      onReturnRequested: panelContent.focusPrimary()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Flickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: panelContent.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        PanelContent {
          id: panelContent
          width: parent.width
          bar: root.bar
          config: root.config
          currentDate: root.currentDate
          foreground: root.foreground
          background: root.background
          fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
          tuneExpanded: root.tuneExpanded
          locationExpanded: root.locationExpanded
          manualCoordinatesExpanded: root.manualCoordinatesExpanded
          cityQueryDraft: root.cityQueryDraft
          latitudeDraft: root.latitudeDraft
          longitudeDraft: root.longitudeDraft
          validationMessage: root.validationMessage
          citySearchStatusKey: root.citySearchStatusKey
          searchingCities: root.searchingCities
          locationDetectStatusKey: root.locationDetectStatusKey
          detectingLocation: root.detectingLocation
          cityResults: root.cityResults
          applyError: root.hostWidget ? root.hostWidget.applyError : false

          onToggleEnabled: root.savePartial({ enabled: !root.config.enabled, snoozeUntil: 0 })
          onChangeMode: function(autoMode) { root.savePartial({ auto: autoMode, snoozeUntil: 0 }) }
          onUpdateSetting: function(changes) { root.savePartial(changes) }
          onPreviewTemperatureChanged: function(kelvin) {
            if (root.hostWidget && typeof root.hostWidget.setPreviewTemperature === "function") {
              root.hostWidget.setPreviewTemperature(kelvin)
            }
          }
          onSnoozeRequested: function(minutes) {
            var until = Date.now() + Math.max(1, minutes) * 60000
            root.currentDate = new Date()
            root.savePartial({ enabled: true, snoozeUntil: until })
          }
          onResumeSnooze: {
            root.currentDate = new Date()
            root.savePartial({ snoozeUntil: 0 })
          }
          onToggleTune: root.tuneExpanded = !root.tuneExpanded
          onToggleLocation: root.locationExpanded = !root.locationExpanded
          onToggleManualCoordinates: root.manualCoordinatesExpanded = !root.manualCoordinatesExpanded
          onEditCityQuery: function(text) {
            root.cityQueryDraft = text
            root.cityResults = []
            root.citySearchStatusKey = ""
            root.locationDetectStatusKey = ""
          }
          onSearchCities: root.searchCities()
          onDetectLocation: root.detectLocation()
          onSelectCity: function(location) { root.selectCity(location) }
          onEditLatitude: function(text) { root.latitudeDraft = text }
          onEditLongitude: function(text) { root.longitudeDraft = text }
          onSaveCoordinates: root.saveCoordinates()
        }
      }
    }
  }

  Process {
    id: geocodeProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.receiveCityResults(text)
    }
    onExited: function(exitCode) {
      root.searchingCities = false
      if (exitCode !== 0) {
        root.cityResults = []
        root.citySearchStatusKey = "settings.cityLookupFailed"
        console.warn("Amber: city lookup failed with exit code " + exitCode)
      }
    }
  }

  Process {
    id: detectLocationProcess
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: if (!root._detectFailed) root.receiveDetectedLocation(text)
    }
    onExited: function(exitCode) {
      root.detectingLocation = false
      if (exitCode !== 0) {
        root._detectFailed = true
        root.locationDetectStatusKey = "settings.detectLocationFailed"
        console.warn("Amber: IP location detection failed with exit code " + exitCode)
      }
    }
  }
}
