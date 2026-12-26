.pragma library

var DAY_TEMPERATURE = 6500
var NIGHT_TEMPERATURE = 3500
var MIN_TEMPERATURE = 1000
var MAX_TEMPERATURE = 6500
var MAX_CITY_QUERY_LENGTH = 100
var MAX_GEOCODE_RESPONSE_LENGTH = 65536
var MAX_IP_LOCATION_RESPONSE_LENGTH = 16384
var MAX_CITY_RESULTS = 5

function finiteNumber(value) {
  if (value === null || value === undefined || String(value).trim() === "") return null
  var number = Number(value)
  return isFinite(number) ? number : null
}

function boundedInteger(value, fallback, minimum, maximum) {
  var number = finiteNumber(value)
  if (number === null) return fallback
  return Math.max(minimum, Math.min(maximum, Math.round(number)))
}

function safeText(value, maximumLength) {
  if (typeof value !== "string") return ""
  return value.replace(/[\u0000-\u001f\u007f]/g, " ")
    .replace(/\s+/g, " ")
    .replace(/^\s+|\s+$/g, "")
    .slice(0, maximumLength)
}

function normalizeSettings(settings) {
  var source = settings || ({})
  var latitude = finiteNumber(source.latitude)
  var longitude = finiteNumber(source.longitude)
  var validLocation = latitude !== null && longitude !== null &&
    latitude >= -90 && latitude <= 90 && longitude >= -180 && longitude <= 180

  return {
    enabled: source.enabled !== false,
    auto: source.auto !== false,
    city: safeText(source.city, 160),
    latitude: validLocation ? latitude : null,
    longitude: validLocation ? longitude : null,
    dayTemperature: boundedInteger(source.dayTemperature, DAY_TEMPERATURE, MIN_TEMPERATURE, MAX_TEMPERATURE),
    nightTemperature: boundedInteger(source.nightTemperature, NIGHT_TEMPERATURE, MIN_TEMPERATURE, MAX_TEMPERATURE),
    manualTemperature: boundedInteger(source.manualTemperature, DAY_TEMPERATURE, MIN_TEMPERATURE, MAX_TEMPERATURE),
    fadeMinutes: boundedInteger(source.fadeMinutes, 45, 0, 180),
    snoozeUntil: boundedInteger(source.snoozeUntil, 0, 0, 8640000000000000)
  }
}

function snoozeRemainingMinutes(date, settings) {
  var config = normalizeSettings(settings)
  var targetDate = (date && typeof date.getTime === "function") ? date : new Date()
  if (config.snoozeUntil <= 0) return 0
  var diffMs = config.snoozeUntil - targetDate.getTime()
  if (diffMs <= 0) return 0
  return Math.max(1, Math.ceil(diffMs / 60000))
}

function isValidCityQuery(query) {
  if (typeof query !== "string") return false
  var text = query.replace(/^\s+|\s+$/g, "")
  return text.length >= 2 && text.length <= MAX_CITY_QUERY_LENGTH &&
    !/[\u0000-\u001f\u007f]/.test(text)
}

function isValidLocation(latitude, longitude) {
  var lat = finiteNumber(latitude)
  var lon = finiteNumber(longitude)
  return lat !== null && lon !== null &&
    lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180
}

function parseGeocodingResults(raw) {
  if (typeof raw !== "string" || raw.length > MAX_GEOCODE_RESPONSE_LENGTH)
    return { valid: false, results: [] }

  var data
  try {
    data = JSON.parse(raw)
  } catch (e) {
    return { valid: false, results: [] }
  }

  if (!data || typeof data !== "object" || Array.isArray(data))
    return { valid: false, results: [] }

  var candidates = Array.isArray(data.results) ? data.results.slice(0, 25) : []
  var results = []
  for (var i = 0; i < candidates.length && results.length < MAX_CITY_RESULTS; i++) {
    var candidate = candidates[i]
    if (!candidate || typeof candidate !== "object") continue

    var name = safeText(candidate.name, MAX_CITY_QUERY_LENGTH)
    var latitude = finiteNumber(candidate.latitude)
    var longitude = finiteNumber(candidate.longitude)
    if (!name || !isValidLocation(latitude, longitude)) continue

    var region = safeText(candidate.admin1, 100)
    var country = safeText(candidate.country, 100)
    var labelParts = [name]
    if (region && region !== name) labelParts.push(region)
    if (country && country !== name && country !== region) labelParts.push(country)
    results.push({
      name: name,
      label: safeText(labelParts.join(", "), 160),
      latitude: latitude,
      longitude: longitude
    })
  }

  return { valid: true, results: results }
}

function parseIpLocationResult(raw) {
  if (typeof raw !== "string" || raw.length > MAX_IP_LOCATION_RESPONSE_LENGTH)
    return { valid: false, location: null }

  var data
  try {
    data = JSON.parse(raw)
  } catch (e) {
    return { valid: false, location: null }
  }

  if (!data || typeof data !== "object" || Array.isArray(data))
    return { valid: false, location: null }

  var latitude = finiteNumber(data.latitude)
  var longitude = finiteNumber(data.longitude)
  if (!isValidLocation(latitude, longitude))
    return { valid: false, location: null }

  var city = safeText(data.city, MAX_CITY_QUERY_LENGTH)
  var region = safeText(data.region, 100)
  var country = safeText(data.country, 100)
  var labelParts = []
  if (city) labelParts.push(city)
  if (region && region !== city) labelParts.push(region)
  if (country && country !== city && country !== region) labelParts.push(country)

  return {
    valid: true,
    location: {
      name: city || region || country || "",
      label: safeText(labelParts.join(", "), 160),
      latitude: latitude,
      longitude: longitude
    }
  }
}

function degreesToRadians(degrees) {
  return degrees * Math.PI / 180
}

function radiansToDegrees(radians) {
  return radians * 180 / Math.PI
}

function normalizeDegrees(degrees) {
  return (degrees % 360 + 360) % 360
}

function dayOfYear(date) {
  var start = new Date(date.getFullYear(), 0, 0)
  var today = new Date(date.getFullYear(), date.getMonth(), date.getDate())
  return Math.floor((today - start) / 86400000)
}

function solarEvent(date, latitude, longitude, sunrise) {
  var day = dayOfYear(date)
  var longitudeHour = longitude / 15
  var approximateTime = day + ((sunrise ? 6 : 18) - longitudeHour) / 24
  var meanAnomaly = 0.9856 * approximateTime - 3.289
  var trueLongitude = normalizeDegrees(
    meanAnomaly + 1.916 * Math.sin(degreesToRadians(meanAnomaly)) +
    0.020 * Math.sin(2 * degreesToRadians(meanAnomaly)) + 282.634
  )
  var rightAscension = normalizeDegrees(
    radiansToDegrees(Math.atan(0.91764 * Math.tan(degreesToRadians(trueLongitude))))
  )
  rightAscension += Math.floor(trueLongitude / 90) * 90 - Math.floor(rightAscension / 90) * 90
  rightAscension /= 15

  var sinDeclination = 0.39782 * Math.sin(degreesToRadians(trueLongitude))
  var cosDeclination = Math.cos(Math.asin(sinDeclination))
  var latitudeRadians = degreesToRadians(latitude)
  var cosineHourAngle = (
    Math.cos(degreesToRadians(90.833)) - sinDeclination * Math.sin(latitudeRadians)
  ) / (cosDeclination * Math.cos(latitudeRadians))

  if (cosineHourAngle > 1 || cosineHourAngle < -1) return null

  var hourAngle = sunrise
    ? 360 - radiansToDegrees(Math.acos(cosineHourAngle))
    : radiansToDegrees(Math.acos(cosineHourAngle))
  hourAngle /= 15

  var localMeanTime = hourAngle + rightAscension - 0.06571 * approximateTime - 6.622
  var utcHour = ((localMeanTime - longitudeHour) % 24 + 24) % 24
  return new Date(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()) + utcHour * 3600000)
}

function solarElevation(date, latitude, longitude) {
  var day = dayOfYear(date)
  var hour = date.getUTCHours() + date.getUTCMinutes() / 60 + date.getUTCSeconds() / 3600
  var fractionalYear = 2 * Math.PI / 365 * (day - 1 + (hour - 12) / 24)
  var equationOfTime = 229.18 * (
    0.000075 + 0.001868 * Math.cos(fractionalYear) - 0.032077 * Math.sin(fractionalYear) -
    0.014615 * Math.cos(2 * fractionalYear) - 0.040849 * Math.sin(2 * fractionalYear)
  )
  var declination = 0.006918 - 0.399912 * Math.cos(fractionalYear) +
    0.070257 * Math.sin(fractionalYear) - 0.006758 * Math.cos(2 * fractionalYear) +
    0.000907 * Math.sin(2 * fractionalYear) - 0.002697 * Math.cos(3 * fractionalYear) +
    0.00148 * Math.sin(3 * fractionalYear)
  var trueSolarMinutes = hour * 60 + equationOfTime + 4 * longitude
  var hourAngle = degreesToRadians(trueSolarMinutes / 4 - 180)
  var latitudeRadians = degreesToRadians(latitude)
  var sineElevation = Math.sin(latitudeRadians) * Math.sin(declination) +
    Math.cos(latitudeRadians) * Math.cos(declination) * Math.cos(hourAngle)
  return radiansToDegrees(Math.asin(Math.max(-1, Math.min(1, sineElevation))))
}

function localDateOffset(date, offset) {
  var result = new Date(date.getFullYear(), date.getMonth(), date.getDate())
  result.setDate(result.getDate() + offset)
  return result
}

function temperatureAt(date, settings) {
  var config = normalizeSettings(settings)
  if (!isValidLocation(config.latitude, config.longitude)) return null

  var events = []
  for (var offset = -2; offset <= 2; offset++) {
    var localDate = localDateOffset(date, offset)
    var sunrise = solarEvent(localDate, config.latitude, config.longitude, true)
    var sunset = solarEvent(localDate, config.latitude, config.longitude, false)
    if (sunrise) events.push({ time: sunrise.getTime(), kind: "sunrise" })
    if (sunset) events.push({ time: sunset.getTime(), kind: "sunset" })
  }
  events.sort(function(a, b) { return a.time - b.time })

  if (events.length === 0) {
    var noon = new Date(date.getFullYear(), date.getMonth(), date.getDate(), 12)
    return solarElevation(noon, config.latitude, config.longitude) > 0
      ? config.dayTemperature
      : config.nightTemperature
  }

  var now = date.getTime()
  var previous = null
  var next = null
  for (var i = 0; i < events.length; i++) {
    if (events[i].time <= now) previous = events[i]
    else if (!next) next = events[i]
  }

  var fadeMilliseconds = config.fadeMinutes * 60000
  for (var j = 0; j < events.length; j++) {
    var event = events[j]
    if (fadeMilliseconds > 0 &&
      now >= event.time - fadeMilliseconds / 2 &&
      now <= event.time + fadeMilliseconds / 2) {
      var progress = (now - (event.time - fadeMilliseconds / 2)) / fadeMilliseconds
      var fromTemperature = event.kind === "sunrise" ? config.nightTemperature : config.dayTemperature
      var toTemperature = event.kind === "sunrise" ? config.dayTemperature : config.nightTemperature
      return Math.round(fromTemperature + (toTemperature - fromTemperature) * progress)
    }
  }

  if (previous) return previous.kind === "sunrise" ? config.dayTemperature : config.nightTemperature
  if (next) return next.kind === "sunrise" ? config.nightTemperature : config.dayTemperature

  var localNoon = new Date(date.getFullYear(), date.getMonth(), date.getDate(), 12)
  return solarElevation(localNoon, config.latitude, config.longitude) > 0
    ? config.dayTemperature
    : config.nightTemperature
}

function isNightAt(date, latitude, longitude) {
  var temperature = temperatureAt(date, {
    latitude: latitude,
    longitude: longitude,
    dayTemperature: DAY_TEMPERATURE,
    nightTemperature: NIGHT_TEMPERATURE,
    fadeMinutes: 0
  })
  return temperature !== null && temperature < (DAY_TEMPERATURE + NIGHT_TEMPERATURE) / 2
}

function clamp(value, minimum, maximum) {
  return Math.max(minimum, Math.min(maximum, value))
}

function toHexByte(value) {
  var clamped = clamp(Math.round(value), 0, 255)
  var hex = clamped.toString(16)
  return hex.length < 2 ? "0" + hex : hex
}

// Physically-inspired blackbody RGB approximation (1000K..6500K)
// adapted from Tanner Helland's algorithm, tuned so 6500K reads clean white-blue
// and 1000K..3500K glows rich amber/ember.
function kelvinToRgb(kelvin) {
  var k = clamp(finiteNumber(kelvin) !== null ? Number(kelvin) : DAY_TEMPERATURE, MIN_TEMPERATURE, MAX_TEMPERATURE)
  var temp = k / 100
  var r, g, b

  if (temp <= 66) {
    r = 255
    g = 99.4708025861 * Math.log(temp) - 161.1195681661
    if (temp <= 19) {
      b = 0
    } else {
      b = 138.5177312231 * Math.log(temp - 10) - 305.0447927307
    }
  } else {
    r = 329.698727446 * Math.pow(temp - 60, -0.1332047592)
    g = 288.1221695283 * Math.pow(temp - 60, -0.0755148492)
    b = 255
  }

  r = clamp(Math.round(r), 0, 255)
  g = clamp(Math.round(g), 0, 255)
  b = clamp(Math.round(b), 0, 255)

  return {
    r: r,
    g: g,
    b: b,
    hex: "#" + toHexByte(r) + toHexByte(g) + toHexByte(b)
  }
}

function minutesSinceMidnight(date, referenceDayStart) {
  return (date.getTime() - referenceDayStart.getTime()) / 60000
}

function collectSolarEvents(date, latitude, longitude) {
  var events = []
  for (var offset = -2; offset <= 2; offset++) {
    var localDate = localDateOffset(date, offset)
    var sunrise = solarEvent(localDate, latitude, longitude, true)
    var sunset = solarEvent(localDate, latitude, longitude, false)
    if (sunrise) events.push({ time: sunrise.getTime(), date: sunrise, kind: "sunrise" })
    if (sunset) events.push({ time: sunset.getTime(), date: sunset, kind: "sunset" })
  }
  events.sort(function(a, b) { return a.time - b.time })
  return events
}

function daySummary(date, settings) {
  var config = normalizeSettings(settings)
  var targetDate = (date && typeof date.getTime === "function") ? date : new Date()
  var dayStart = new Date(targetDate.getFullYear(), targetDate.getMonth(), targetDate.getDate())
  var nowMinutes = clamp(minutesSinceMidnight(targetDate, dayStart), 0, 1440)
  var hasLocation = isValidLocation(config.latitude, config.longitude)

  var sunriseDate = null
  var sunsetDate = null
  var sunriseMinutes = null
  var sunsetMinutes = null
  var nextEvent = null
  var elevation = null
  var activeTransition = null

  if (hasLocation) {
    elevation = solarElevation(targetDate, config.latitude, config.longitude)
    var events = collectSolarEvents(targetDate, config.latitude, config.longitude)
    var dayStartMs = dayStart.getTime()
    var dayEndMs = dayStartMs + 86400000
    var nowMs = targetDate.getTime()
    var fadeMs = config.fadeMinutes * 60000

    for (var i = 0; i < events.length; i++) {
      var ev = events[i]
      if (ev.time >= dayStartMs && ev.time < dayEndMs) {
        if (ev.kind === "sunrise" && !sunriseDate) {
          sunriseDate = ev.date
          sunriseMinutes = clamp((ev.time - dayStartMs) / 60000, 0, 1440)
        } else if (ev.kind === "sunset" && !sunsetDate) {
          sunsetDate = ev.date
          sunsetMinutes = clamp((ev.time - dayStartMs) / 60000, 0, 1440)
        }
      }
      if (!nextEvent && ev.time > nowMs) {
        nextEvent = {
          kind: ev.kind,
          time: ev.date,
          minutesUntil: Math.max(1, Math.round((ev.time - nowMs) / 60000))
        }
      }
      if (fadeMs > 0 && nowMs >= ev.time - fadeMs / 2 && nowMs <= ev.time + fadeMs / 2) {
        activeTransition = ev.kind
      }
    }
  }

  var temperature = 0
  var phase = "paused"
  var snoozeMinutes = snoozeRemainingMinutes(targetDate, config)

  if (!config.enabled) {
    phase = "paused"
    temperature = 0
  } else if (snoozeMinutes > 0) {
    phase = "snoozed"
    temperature = 0
  } else if (!config.auto) {
    phase = "manual"
    temperature = config.manualTemperature
  } else if (!hasLocation) {
    phase = "locationNeeded"
    temperature = 0
  } else {
    temperature = temperatureAt(targetDate, config)
    if (activeTransition === "sunrise") {
      phase = "sunrise"
    } else if (activeTransition === "sunset") {
      phase = "sunset"
    } else if (!sunriseDate && !sunsetDate) {
      phase = (elevation !== null && elevation > 0) ? "polarDay" : "polarNight"
    } else if (elevation !== null && elevation > 0) {
      phase = "day"
    } else {
      phase = "night"
    }
  }

  return {
    nowMinutes: nowMinutes,
    progress: nowMinutes / 1440,
    sunrise: sunriseDate,
    sunset: sunsetDate,
    sunriseMinutes: sunriseMinutes,
    sunsetMinutes: sunsetMinutes,
    nextEvent: nextEvent,
    elevation: elevation,
    temperature: temperature,
    phase: phase,
    snoozeMinutes: snoozeMinutes,
    hasLocation: hasLocation,
    rgb: kelvinToRgb(temperature > 0 ? temperature : (config.auto ? config.dayTemperature : config.manualTemperature))
  }
}

function dayCurveSamples(date, settings, sampleCount) {
  var config = normalizeSettings(settings)
  var targetDate = (date && typeof date.getTime === "function") ? date : new Date()
  var count = Math.max(12, Math.min(288, Math.round(sampleCount || 97)))
  var dayStart = new Date(targetDate.getFullYear(), targetDate.getMonth(), targetDate.getDate())
  var hasLocation = isValidLocation(config.latitude, config.longitude)
  var samples = []

  for (var i = 0; i < count; i++) {
    var progress = i / (count - 1)
    var minute = progress * 1440
    var sampleDate = new Date(dayStart.getTime() + minute * 60000)
    var temp
    var elevation = 0

    if (!config.auto) {
      temp = config.manualTemperature
      elevation = hasLocation ? solarElevation(sampleDate, config.latitude, config.longitude) : 0
    } else if (hasLocation) {
      temp = temperatureAt(sampleDate, config)
      elevation = solarElevation(sampleDate, config.latitude, config.longitude)
    } else {
      // Gentle illustrative curve when no location is set yet (06:00 sunrise, 18:00 sunset)
      var angle = (progress - 0.25) * 2 * Math.PI
      elevation = Math.sin(angle) * 45
      var blend = clamp((elevation + 6) / 12, 0, 1)
      temp = Math.round(config.nightTemperature + (config.dayTemperature - config.nightTemperature) * blend)
    }

    samples.push({
      minute: minute,
      progress: progress,
      temperature: temp,
      elevation: elevation
    })
  }

  return samples
}

if (typeof module !== "undefined") {
  module.exports = {
    DAY_TEMPERATURE: DAY_TEMPERATURE,
    NIGHT_TEMPERATURE: NIGHT_TEMPERATURE,
    MIN_TEMPERATURE: MIN_TEMPERATURE,
    MAX_TEMPERATURE: MAX_TEMPERATURE,
    normalizeSettings: normalizeSettings,
    isValidCityQuery: isValidCityQuery,
    isValidLocation: isValidLocation,
    parseGeocodingResults: parseGeocodingResults,
    parseIpLocationResult: parseIpLocationResult,
    solarEvent: solarEvent,
    solarElevation: solarElevation,
    temperatureAt: temperatureAt,
    isNightAt: isNightAt,
    kelvinToRgb: kelvinToRgb,
    snoozeRemainingMinutes: snoozeRemainingMinutes,
    daySummary: daySummary,
    dayCurveSamples: dayCurveSamples
  }
}
