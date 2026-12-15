# Miami Bus Tracker Module

NixOS module that watches one Miami-Dade Transit bus stop, notifies you when the
next bus is close, and pops up a small corner map with the live bus position.

## Features

- Periodic check of arrival predictions for one route/direction/stop
- **Time-based checking** — only check during a window (e.g. after 5 PM)
- Desktop notification when a bus is within `notifyMinutes`
- **Corner map overlay** — a layer-shell window (bottom-right) with the next
  arrivals and a dark basemap with the route, the stop and the predicted buses,
  refreshed every 10 s; closes itself when no bus is imminent
- `miami-find-stop` to discover the stop ID, `miami-bus-tracker` for a manual check

## Configuration

```nix
{
  services.miami-bus-tracker = {
    enable = true;

    routeId = "836";         # default "836"
    direction = "1";         # Swiftly directionId; miami-find-stop shows it
    stopId = "590";          # use miami-find-stop
    apiKeyFile = config.age.secrets.swiftly-api-key.path;  # bare key, readable by every overlay user

    interval = "5min";       # systemd timer interval

    activeTimeStart = "17:00"; # empty = always; end < start crosses midnight
    activeTimeEnd = "23:00";

    notification = true;     # desktop notification
    notifyMinutes = 5;       # within this many minutes
    overlay = true;          # also show the map overlay (default true, needs notification)
  };
}
```

## Finding the stop ID

```bash
miami-find-stop "SW 1"     # searches both directions of the configured route
miami-find-stop            # lists every stop with its direction ID
```

## Usage

```bash
miami-bus-tracker          # next buses for the configured stop
miami-bus-tracker -v       # also dump the raw JSON
miami-bus-overlay          # preview the overlay by hand
```

```
=== Miami-Dade Transit Bus Tracker ===
Route: 836 To 836 - Dolphin Park & Ride   Stop: 590   Thu Sep 17 04:49:43 PM EDT 2026

1. 8 min (16:58)  bus 18158  → 836 - Dolphin Park & Ride
2. 18 min (17:08)  bus 18136  → 836 - Dolphin Park & Ride
```

Manual runs ignore the active-time window and never notify.

### Services

- `miami-bus-notify.timer` / `.service` (system) — the periodic check; exits
  outside the active window (local time) and notifies every logged-in user.
- `miami-bus-overlay.service` (user) — started by the check inside each user's
  session; exits on its own once the bus is gone, or via its × button.
- **Not today** — offered as an action on the notification and a button on
  the overlay. It writes today's date to `~/.local/state/miami-bus-tracker/skip`
  and the check stays silent for that user until the date changes; delete the
  file to undo it.

```bash
systemctl status miami-bus-notify.timer
systemctl start miami-bus-notify.service        # force a check now
journalctl -u miami-bus-notify.service -n 20
systemctl --user status miami-bus-overlay.service
```

## API

[Swiftly](https://www.goswift.ly/realtime-api-key), agency `miami`:

- **Base URL**: `https://api.goswift.ly`
- **Auth**: the key in a bare `Authorization` header; it must be granted for
  agency `miami` (`/test-key` passing is not enough)
- **Endpoints**: `info/miami/routes?verbose=true` (directions, stops, shapes),
  `real-time/miami/predictions`, `real-time/miami/vehicles`
- `direction` is Swiftly's `directionId` (`"0"`/`"1"`)

See `docs/context/modules/nixos/features/miami-bus-tracker.md` (repo root) for the history and the traps.

## Troubleshooting

- **Nothing happens during the day** — `activeTimeStart` gates the timer;
  `miami-bus-tracker` always runs.
- **No data / 403** — a 403 means the key is not granted for `miami`; check the stop with `miami-find-stop` and the raw response with
  `miami-bus-tracker -v`.
- **No notification / overlay** — `notification = true`, a Wayland session
  (`WAYLAND_DISPLAY` must be set in the user manager), D-Bus in the session.
- **Overlay opens as a normal window** — the layer-shell preload is missing;
  see `docs/context/modules/nixos/features/miami-bus-tracker.md`.
