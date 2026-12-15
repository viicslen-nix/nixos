# Miami bus tracker

## Swiftly, not the county API

The original XML feed at `miamidade.gov/transit/WebServices/BusTracker/` was
archived and 404s. The module then ran on the JSON API behind the county's own
tracker page (`miamidade.gov/apps/dtpw/transitapps/api/bus`), which worked with
the public key embedded in that page but was undocumented, sat behind a WAF
that 403'd Python-urllib's User-Agent, and named directions by string
(`Westbound`) while silently returning `[]` for the numeric ID. Its vehicles
feed was also not a superset of its predictions.

It now uses Swiftly, the county's AVL vendor, at `https://api.goswift.ly` with
agency key `miami` (the ID transitland lists for the county's feeds). The key
goes in a bare `Authorization` header and is per-agency: a Swiftly key that
passes `/test-key` can still 403 every `/info/miami` call, and the 403 is the
same for an agency that does not exist, so it cannot tell you the agency name
is wrong. The key is private, so it is an agenix secret read at runtime
(`apiKeyFile`), never interpolated into a store path.

- `info/miami/routes?route=<shortName>&verbose=true` — `directions[]`
  (`id` `"0"`/`"1"`, `title`, `stops[]` with `id`/`name`/`lat`/`lon`) and
  `shapes[]` already tagged with `directionId`.
- `real-time/miami/predictions?route=&stop=` — `predictionsData[].destinations[]`
  per `directionId`, each `predictions[]` with `time` (epoch), `sec`, `min`,
  `vehicleId`. No real-time/scheduled flag.
- `real-time/miami/vehicles?route=` — `id`, `loc.lat`/`loc.lon`, `directionId`.

Stop IDs are the same numbers the county API used. Buses on the map are matched
by `vehicleId == id`, and only predicted buses are drawn. Drawing every
same-direction bus (dimmed) was tried: the one on screen was usually a bus that
had already passed the stop, and it read as "the bus is way past me".

## Why the overlay is a user unit started by a root timer

The notify timer is a system service (it notifies every logged-in user via
`sudo -u`). The active window is checked by the script, not the unit: the
original module set `ConditionTime=`, which systemd does not have — the journal
says `Unknown key 'ConditionTime' in section [Unit], ignoring` — so the window
never existed and notifications fired all day once the API worked again. A Wayland window has to live in the
session, so the same loop runs `systemctl --user start miami-bus-overlay` with
the user's `XDG_RUNTIME_DIR`/`DBUS_SESSION_BUS_ADDRESS`, and the unit inherits
`WAYLAND_DISPLAY` from the user manager. Starting an already-running unit is a
no-op, so the 5-minute timer never stacks overlays; the overlay exits itself
after three polls with no bus inside `notifyMinutes`, or after 30 minutes.

## Basemap

OSM Mapnik (libshumate's default) drowns a 400px map in POI labels. CARTO's
dark basemap was the first replacement, but it now serves an "API KEY
REQUIRED" watermark without a key. Esri's World Dark Gray Base has no labels,
needs no key, and is what the county page itself renders on (ArcGIS). Its tile
path is `{z}/{y}/{x}`, not `{z}/{x}/{y}`, and libshumate templates use those
brace placeholders — `#Z#`-style ones from libchamplain silently 404 every
tile, which shows up as a transparent map, not an error. The license widget is
hidden and a short attribution sits in the title instead, because
`Shumate.License` wraps to three lines at this width.

Street names come from Esri's separate `World_Dark_Gray_Reference` tile layer,
stacked on the base as a second `Shumate.MapLayer`; it only carries them from
zoom 15 up, which is why the map opens at 15.

The overlay is GTK4 + libshumate (native OSM tiles, no browser engine) +
gtk4-layer-shell through PyGObject. The layer-shell library must be loaded
before `libwayland-client`, which gi cannot guarantee, so the wrapper
`LD_PRELOAD`s it; without that the window is an ordinary toplevel. Verified on
Hyprland (`hyprctl layers` shows namespace `gtk4-layer-shell` at the top level).

## `getent` has to be in the notify script's PATH

`miami-bus-notify` sets an explicit `PATH` via `makeBinPath`, so every binary it
shells out to must be listed. `getent` is the only way to a user's home
directory — `loginctl show-user` exposes `Name` but not `Home` — and the lookup
sits *after* the `mins -le NOTIFY_MINUTES` early exit. Missing, it therefore
never fired on a run with no bus due and died `status=127` on exactly the runs
that were about to notify, taking the overlay start on the next line with it.
One missing dependency, both symptoms, and a timer whose recent history reads
as healthy unless you happen to look during the active window.
