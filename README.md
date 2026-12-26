# Amber

Amber is an Omarchy shell plugin that automatically warms your display color temperature from sunrise to sunset using `hyprsunset`. Inspired by f.lux, it brings a live 24-hour sunrise/sunset curve, interactive live display preview, quick snooze, and tactile Kelvin controls natively to Hyprland on Omarchy.

![Amber preview](preview.png)

## Features

- **Live 24-hour sunrise/sunset curve:** Visualizes your day's daylight-to-amber transition with an atmospheric glow, sunrise/sunset times, and next-event countdown.
- **Interactive live preview:** Hover or drag along the curve—or press **24h**—to preview temperature changes live on your display and restore automatically when done. Dragging any Kelvin slider also previews warmth in real time.
- **Quick Snooze:** Temporarily restore normal display colors for `30m`, `1h`, or `2h` with automatic resume (or cancel early with **Resume**).
- **Manual warmth mode:** Tactile blackbody Kelvin spectrum slider (`1000 K – 6500 K`), precision `−`/`+` steppers, and one-click presets (**Candle**, **Ember**, **Warm**, **Daylight**).
- **Schedule tuning:** Switch between **Solar** sunrise/sunset and **Custom** fixed hours (no location needed), enable an optional **3-stage Bedtime** deep-amber schedule (Day → Evening → Bedtime), and customize temperatures and transition duration with one-click **Reset defaults**.
- **Offline scheduling:** Calculates sunrise, sunset, and polar day/night fallbacks on-device from local coordinates.
- **Bar quick controls:** Left-click the Amber stone icon to open the panel, right-click to pause or resume, middle-click to snooze 1h (or resume), and scroll to nudge warmth ±200 K.
- **IPC & Hyprland keybinds:** Control Amber directly from scripts or `hyprland.conf` via `omarchy-shell jishan.amber <command>`.

## Requirements

- Omarchy with shell plugin support.
- Hyprland and `hyprsunset` (included in Omarchy).
- `curl` for optional, on-demand city search and location detection.

## Install

```sh
omarchy plugin add https://github.com/jishanws/amber.git --enable
omarchy bar move jishan.amber --section right
```

Click the Amber stone icon in the bar, open **Change** / **Set location**, and click **Detect now**, search for your city, or enter decimal coordinates manually.

City search queries the [Open-Meteo Geocoding API](https://open-meteo.com/en/docs/geocoding-api) (GeoNames data, CC BY 4.0) only when you press **Search**, and **Detect now** queries [GeoJS](https://www.geojs.io/) over HTTPS only when you click it. Amber never runs background location lookups; selected coordinates are stored locally in `~/.config/omarchy/shell.json` and all sunrise/sunset calculations run offline. Open-Meteo's free API is for non-commercial use; see its [terms](https://open-meteo.com/en/terms) and [licence](https://open-meteo.com/en/licence).

### Local development

Copy or link this directory into `~/.config/omarchy/plugins/jishan.amber`, validate the source checkout, and restart the shell:

```sh
omarchy plugin validate .
omarchy plugin enable jishan.amber
omarchy restart shell
```

## Remove

```sh
omarchy plugin remove jishan.amber
```

If display warmth was active before removing Amber, reset `hyprsunset` to neutral with:

```sh
hyprctl hyprsunset identity
```

## Keybinds & IPC

Control Amber from the terminal or bind shortcuts in `~/.config/hypr/bindings.conf`:

```sh
omarchy-shell shell toggle jishan.amber    # Open/close the Amber panel
omarchy-shell jishan.amber toggle          # Pause / resume Amber
omarchy-shell jishan.amber snooze 60       # Snooze for 60 minutes
omarchy-shell jishan.amber resume          # Resume from pause or snooze
omarchy-shell jishan.amber schedule        # Return to automatic schedule
omarchy-shell jishan.amber setTemp 3500    # Switch to manual 3500 K
omarchy-shell jishan.amber nudge -200      # Warm display by 200 K
omarchy-shell jishan.amber status          # Print current JSON status
```

## Notes

- Amber manages `hyprsunset` while enabled. Avoid running Omarchy's built-in Night Light toggle or another `hyprsunset` controller simultaneously.
- Pausing or snoozing Amber restores `hyprsunset`'s identity matrix.

## Development

Run the unit tests with Node.js:

```sh
node --test tests/model.test.cjs
```

Validate the plugin manifest and entry points:

```sh
omarchy plugin validate .
```

## License

MIT. See [LICENSE](LICENSE).
