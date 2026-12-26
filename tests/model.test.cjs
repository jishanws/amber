const assert = require("node:assert/strict")
const test = require("node:test")
const fs = require("node:fs")
const vm = require("node:vm")
const modelModule = { exports: {} }
const modelSource = fs.readFileSync(require.resolve("../Model.js"), "utf8").replace(/^\.pragma library\s*/, "")
vm.runInNewContext(modelSource, { module: modelModule })
const Model = modelModule.exports

test("validates coordinate bounds and normalizes incomplete locations", () => {
  assert.equal(Model.isValidLocation(90, 180), true)
  assert.equal(Model.isValidLocation(-90, -180), true)
  assert.equal(Model.isValidLocation(90.01, 0), false)
  assert.equal(Model.isValidLocation(0, "east"), false)
  assert.equal(Model.normalizeSettings({ latitude: 10 }).latitude, null)
})

test("validates bounded city queries", () => {
  assert.equal(Model.isValidCityQuery("Dhaka"), true)
  assert.equal(Model.isValidCityQuery("  "), false)
  assert.equal(Model.isValidCityQuery("x"), false)
  assert.equal(Model.isValidCityQuery("city\nname"), false)
  assert.equal(Model.isValidCityQuery("c".repeat(101)), false)
})

test("parses only valid, bounded geocoding results", () => {
  const response = Model.parseGeocodingResults(JSON.stringify({
    results: [
      { name: "Dhaka", admin1: "Dhaka Division", country: "Bangladesh", latitude: 23.8, longitude: 90.4 },
      { name: "Bad coordinates", latitude: 120, longitude: 0 },
      { name: "<img src=x>", latitude: "23", longitude: "90" }
    ]
  }))

  assert.equal(response.valid, true)
  assert.equal(response.results.length, 2)
  assert.equal(response.results[0].label, "Dhaka, Dhaka Division, Bangladesh")
  assert.equal(response.results[1].name, "<img src=x>")
  assert.equal(Model.parseGeocodingResults("{").valid, false)
  assert.equal(Model.parseGeocodingResults("x".repeat(65537)).valid, false)
})

test("parses only valid, bounded IP location responses", () => {
  const response = Model.parseIpLocationResult(JSON.stringify({
    city: "Sirajganj",
    region: "Rajshahi Division",
    country: "Bangladesh",
    latitude: "24.4556",
    longitude: "89.7109"
  }))

  assert.equal(response.valid, true)
  assert.equal(response.location.label, "Sirajganj, Rajshahi Division, Bangladesh")
  assert.equal(response.location.latitude, 24.4556)
  assert.equal(response.location.longitude, 89.7109)

  const partial = Model.parseIpLocationResult(JSON.stringify({
    city: "",
    region: "Dhaka",
    country: "Dhaka",
    latitude: 23.81,
    longitude: 90.41
  }))
  assert.equal(partial.valid, true)
  assert.equal(partial.location.label, "Dhaka")

  const markup = Model.parseIpLocationResult(JSON.stringify({
    city: "<img src=x>",
    latitude: "23.8",
    longitude: "90.4"
  }))
  assert.equal(markup.valid, true)
  assert.equal(markup.location.name, "<img src=x>")

  assert.equal(Model.parseIpLocationResult(JSON.stringify({ latitude: 95, longitude: 0 })).valid, false)
  assert.equal(Model.parseIpLocationResult(JSON.stringify({ latitude: "bad", longitude: 0 })).valid, false)
  assert.equal(Model.parseIpLocationResult("[]").valid, false)
  assert.equal(Model.parseIpLocationResult("{").valid, false)
  assert.equal(Model.parseIpLocationResult("x".repeat(16385)).valid, false)
})

test("normalizes temperature and fade settings to supported ranges", () => {
  const config = Model.normalizeSettings({
    dayTemperature: 9000,
    nightTemperature: "not a number",
    manualTemperature: 1234.6,
    fadeMinutes: -3
  })

  assert.equal(config.dayTemperature, 6500)
  assert.equal(config.nightTemperature, 3500)
  assert.equal(config.manualTemperature, 1235)
  assert.equal(config.fadeMinutes, 0)
})

test("computes distinct daytime and nighttime temperatures for Dhaka", () => {
  const settings = { latitude: 23.8103, longitude: 90.4125, fadeMinutes: 0 }
  const morning = Model.temperatureAt(new Date("2026-03-20T04:00:00Z"), settings)
  const night = Model.temperatureAt(new Date("2026-03-20T18:00:00Z"), settings)

  assert.equal(morning, 6500)
  assert.equal(night, 3500)
})

test("fades monotonically through sunrise and sunset", () => {
  const settings = {
    latitude: 23.8103,
    longitude: 90.4125,
    dayTemperature: 6500,
    nightTemperature: 3000,
    fadeMinutes: 60
  }
  const sunrise = Model.solarEvent(new Date(2026, 2, 20), settings.latitude, settings.longitude, true)
  const sunset = Model.solarEvent(new Date(2026, 2, 20), settings.latitude, settings.longitude, false)

  const beforeSunrise = Model.temperatureAt(new Date(sunrise.getTime() - 15 * 60000), settings)
  const sunriseCenter = Model.temperatureAt(sunrise, settings)
  const afterSunrise = Model.temperatureAt(new Date(sunrise.getTime() + 15 * 60000), settings)
  const beforeSunset = Model.temperatureAt(new Date(sunset.getTime() - 15 * 60000), settings)
  const afterSunset = Model.temperatureAt(new Date(sunset.getTime() + 15 * 60000), settings)

  assert.ok(beforeSunrise < sunriseCenter)
  assert.ok(sunriseCenter < afterSunrise)
  assert.ok(beforeSunset > afterSunset)
  assert.equal(Model.temperatureAt(sunrise, { ...settings, fadeMinutes: 0 }), 6500)
})

test("uses a stable day/night fallback during polar day and polar night", () => {
  const summerDay = Model.temperatureAt(new Date("2026-06-21T12:00:00Z"), {
    latitude: 89,
    longitude: 0
  })
  const winterNight = Model.temperatureAt(new Date("2026-12-21T12:00:00Z"), {
    latitude: 89,
    longitude: 0
  })

  assert.equal(summerDay, 6500)
  assert.equal(winterNight, 3500)
})

test("does not schedule without valid coordinates", () => {
  assert.equal(Model.temperatureAt(new Date(), {}), null)
})

test("maps Kelvin temperatures to warm-to-cool RGB colors", () => {
  const ember = Model.kelvinToRgb(1500)
  const amber = Model.kelvinToRgb(3500)
  const daylight = Model.kelvinToRgb(6500)

  assert.equal(ember.r, 255)
  assert.equal(ember.b, 0)
  assert.ok(amber.r === 255 && amber.g > ember.g && amber.b > 0)
  assert.ok(daylight.r >= 250 && daylight.g >= 245 && daylight.b >= 240)
  assert.match(amber.hex, /^#[0-9a-f]{6}$/)
})

test("computes daySummary phases, sunrise/sunset, and nextEvent", () => {
  const settings = {
    enabled: true,
    auto: true,
    latitude: 23.8103,
    longitude: 90.4125,
    dayTemperature: 6500,
    nightTemperature: 3500,
    fadeMinutes: 60
  }
  const sunset = Model.solarEvent(new Date(2026, 2, 20), settings.latitude, settings.longitude, false)
  const sunsetSummary = Model.daySummary(sunset, settings)
  assert.equal(sunsetSummary.phase, "sunset")
  assert.ok(sunsetSummary.sunrise && typeof sunsetSummary.sunrise.getTime === "function")
  assert.ok(sunsetSummary.sunset && typeof sunsetSummary.sunset.getTime === "function")
  assert.ok(sunsetSummary.nextEvent && sunsetSummary.nextEvent.kind === "sunrise")
  assert.ok(sunsetSummary.temperature > 3500 && sunsetSummary.temperature < 6500)

  const paused = Model.daySummary(sunset, { ...settings, enabled: false })
  assert.equal(paused.phase, "paused")
  assert.equal(paused.temperature, 0)

  const manual = Model.daySummary(sunset, { ...settings, auto: false, manualTemperature: 2700 })
  assert.equal(manual.phase, "manual")
  assert.equal(manual.temperature, 2700)

  const noLoc = Model.daySummary(sunset, { enabled: true, auto: true })
  assert.equal(noLoc.phase, "locationNeeded")
  assert.equal(noLoc.hasLocation, false)
})

test("generates bounded 24-hour curve samples", () => {
  const samples = Model.dayCurveSamples(new Date(2026, 2, 20, 12, 0), {
    latitude: 23.8103,
    longitude: 90.4125,
    dayTemperature: 6500,
    nightTemperature: 3500,
    fadeMinutes: 45
  }, 49)

  assert.equal(samples.length, 49)
  assert.equal(samples[0].minute, 0)
  assert.equal(samples[48].minute, 1440)
  const temps = samples.map(s => s.temperature)
  assert.ok(Math.max(...temps) === 6500)
  assert.ok(Math.min(...temps) === 3500)
})

test("handles active and expired snooze windows", () => {
  const now = new Date("2026-12-18T14:00:00Z")
  const settings = {
    enabled: true,
    auto: true,
    latitude: 23.8103,
    longitude: 90.4125,
    snoozeUntil: now.getTime() + 30 * 60000
  }

  const snoozed = Model.daySummary(now, settings)
  assert.equal(snoozed.phase, "snoozed")
  assert.equal(snoozed.temperature, 0)
  assert.equal(snoozed.snoozeMinutes, 30)

  const afterExpiry = Model.daySummary(new Date(now.getTime() + 31 * 60000), settings)
  assert.notEqual(afterExpiry.phase, "snoozed")
  assert.equal(afterExpiry.snoozeMinutes, 0)
  assert.ok(afterExpiry.temperature > 0)
})

test("supports custom fixed-hours schedule without a location", () => {
  const settings = {
    enabled: true,
    auto: true,
    scheduleType: "custom",
    customStartMinutes: 21 * 60,
    customEndMinutes: 7 * 60,
    dayTemperature: 6500,
    nightTemperature: 3500,
    fadeMinutes: 0
  }

  const midday = new Date(2026, 2, 20, 12, 0)
  const lateNight = new Date(2026, 2, 20, 23, 0)
  const earlyMorning = new Date(2026, 2, 20, 5, 0)

  assert.equal(Model.temperatureAt(midday, settings), 6500)
  assert.equal(Model.temperatureAt(lateNight, settings), 3500)
  assert.equal(Model.temperatureAt(earlyMorning, settings), 3500)

  const summary = Model.daySummary(midday, settings)
  assert.equal(summary.hasSchedule, true)
  assert.equal(summary.hasLocation, false)
  assert.equal(summary.phase, "day")
  assert.equal(summary.sunriseMinutes, 7 * 60)
  assert.equal(summary.sunsetMinutes, 21 * 60)
  assert.equal(summary.nextEvent.kind, "sunset")
})

test("supports 3-stage Day -> Evening -> Bedtime schedule with smooth transitions", () => {
  const settings = {
    enabled: true,
    auto: true,
    scheduleType: "custom",
    customStartMinutes: 19 * 60,
    customEndMinutes: 7 * 60,
    dayTemperature: 6500,
    nightTemperature: 3800,
    bedtimeEnabled: true,
    bedtimeMinutes: 22 * 60 + 30,
    bedtimeTemperature: 2400,
    fadeMinutes: 60
  }

  const afternoon = new Date(2026, 2, 20, 14, 0)
  const evening = new Date(2026, 2, 20, 20, 30)
  const bedtimeFade = new Date(2026, 2, 20, 22, 30)
  const deepBedtime = new Date(2026, 2, 20, 23, 30)
  const afterMidnight = new Date(2026, 2, 21, 3, 0)

  assert.equal(Model.temperatureAt(afternoon, settings), 6500)
  assert.equal(Model.temperatureAt(evening, settings), 3800)
  assert.equal(Model.temperatureAt(bedtimeFade, settings), 3100)
  assert.equal(Model.temperatureAt(deepBedtime, settings), 2400)
  assert.equal(Model.temperatureAt(afterMidnight, settings), 2400)

  const eveningSummary = Model.daySummary(evening, settings)
  assert.equal(eveningSummary.phase, "night")
  assert.equal(eveningSummary.nextEvent.kind, "bedtime")
  assert.equal(eveningSummary.bedtimeMinutes, 22 * 60 + 30)

  const bedSummary = Model.daySummary(deepBedtime, settings)
  assert.equal(bedSummary.phase, "bedtime")
  assert.equal(bedSummary.nextEvent.kind, "sunrise")
})
