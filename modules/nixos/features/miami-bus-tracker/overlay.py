#!/usr/bin/env python3
"""Corner overlay: live map of the tracked route's buses approaching one stop."""
import datetime
import json
import os
import pathlib
import threading
import time
import urllib.request

import gi

gi.require_version("Gdk", "4.0")
gi.require_version("Gtk", "4.0")
gi.require_version("Shumate", "1.0")
gi.require_version("Gtk4LayerShell", "1.0")
from gi.repository import Gdk, GLib, Gtk, Gtk4LayerShell as LayerShell, Pango, Shumate  # noqa: E402

KEY = pathlib.Path(os.environ["MIAMI_BUS_KEY_FILE"]).read_text().strip()
ROUTE = os.environ["ROUTE_ID"]
DIR = os.environ["DIR"]
STOP = os.environ["STOP_ID"]
NOTIFY_MIN = int(os.environ.get("NOTIFY_MINUTES", "10"))
POLL = 10
# Shared with miami-bus-notify: today's date here means "not riding today".
SKIP = pathlib.Path.home() / ".local/state/miami-bus-tracker/skip"
MAX_AGE = 30 * 60
MAX_MISSES = 3

CSS = b"""
.bus-overlay { background: alpha(#1e1e2e, 0.94); color: #cdd6f4; border-radius: 12px; }
.bus-header { padding: 8px 10px; font-weight: bold; }
.bus-eta { padding: 0 10px 8px; font-family: monospace; }
.marker-stop { background: #f38ba8; border: 2px solid white; border-radius: 99px; min-width: 10px; min-height: 10px; }
.marker-bus { background: #f9e2af; color: #1e1e2e; border-radius: 6px; padding: 1px 4px; font-weight: bold; font-size: 11px; }
.marker-bus-other { background: alpha(#f9e2af, 0.5); border-radius: 6px; padding: 1px 3px; font-size: 11px; }
"""


def api(path):
    req = urllib.request.Request(f"https://api.goswift.ly/{path}", headers={"Authorization": KEY})
    with urllib.request.urlopen(req, timeout=20) as r:
        return json.load(r)["data"]


def predictions():
    data = api(f"real-time/miami/predictions?route={ROUTE}&stop={STOP}")["predictionsData"]
    dests = [d for p in data for d in p["destinations"] if d["directionId"] == DIR]
    return sorted(({**p, "headsign": d["headsign"]} for d in dests for p in d["predictions"]), key=lambda p: p["time"])


def vehicles():
    return {v["id"]: v for v in api(f"real-time/miami/vehicles?route={ROUTE}")["vehicles"]}


class Overlay(Gtk.Application):
    def __init__(self):
        super().__init__(application_id="dev.dostov.miami-bus-overlay")
        self.started = time.monotonic()
        self.misses = 0

    def do_activate(self):
        css = Gtk.CssProvider()
        css.load_from_data(CSS)
        Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), css, 800)

        route = api(f"info/miami/routes?route={ROUTE}&verbose=true")["routes"][0]
        self.stop = next(s for d in route["directions"] if d["id"] == DIR for s in d["stops"] if s["id"] == STOP)
        win = Gtk.ApplicationWindow(application=self, default_width=420, default_height=320)
        win.add_css_class("bus-overlay")
        LayerShell.init_for_window(win)
        LayerShell.set_layer(win, LayerShell.Layer.TOP)
        for edge in (LayerShell.Edge.BOTTOM, LayerShell.Edge.RIGHT):
            LayerShell.set_anchor(win, edge, True)
            LayerShell.set_margin(win, edge, 16)

        header = Gtk.Box()
        title = Gtk.Label(xalign=0, hexpand=True, use_markup=True)
        title.set_markup(f"🚌 {ROUTE} · {GLib.markup_escape_text(self.stop['name'])}")
        title.add_css_class("bus-header")
        title.set_ellipsize(Pango.EllipsizeMode.END)
        close = Gtk.Button(icon_name="window-close-symbolic", has_frame=False)
        close.connect("clicked", lambda *_: win.close())
        header.append(title)
        header.append(close)

        self.eta = Gtk.Label(label="fetching…", xalign=0, hexpand=True, ellipsize=Pango.EllipsizeMode.END)
        self.eta.add_css_class("bus-eta")
        skip = Gtk.Button(label="Not today", has_frame=False, valign=Gtk.Align.START, margin_end=6)
        skip.set_tooltip_text("Silence alerts for the rest of today")
        skip.connect("clicked", lambda *_: self._skip(win))
        eta_row = Gtk.Box()
        eta_row.append(self.eta)
        eta_row.append(skip)

        self.map = Shumate.SimpleMap()
        # Esri's dark canvas keeps labels in a separate Reference layer (street names from zoom 15). Path order is z/y/x.
        esri = lambda layer: Shumate.RasterRenderer.new_full_from_url(  # noqa: E731
            f"esri-{layer}", f"Esri World Dark Gray {layer}", "Esri, HERE, Garmin, © OpenStreetMap contributors",
            "https://www.esri.com/en-us/legal/terms/full-master-agreement", 0, 16, 256, Shumate.MapProjection.MERCATOR,
            f"https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_{layer}/MapServer/tile/{{z}}/{{y}}/{{x}}",
        )
        self.map.set_map_source(esri("Base"))
        self.map.set_vexpand(True)
        self.map.set_show_zoom_buttons(False)
        self.map.get_scale().set_visible(False)
        self.map.get_license().set_visible(False)
        viewport = self.map.get_viewport()
        viewport.set_zoom_level(15)
        viewport.set_location(self.stop["lat"], self.stop["lon"])
        self.map.add_overlay_layer(Shumate.MapLayer.new(esri("Reference"), viewport))
        color = Gdk.RGBA()
        color.parse("#fe640b")
        for shape in (s for s in route["shapes"] if s["directionId"] == DIR):
            path = Shumate.PathLayer.new(viewport)
            path.set_stroke_width(4)
            path.set_stroke_color(color)
            for p in shape["locs"]:
                path.add_node(Shumate.Coordinate.new_full(p["lat"], p["lon"]))
            self.map.add_overlay_layer(path)

        self.markers = Shumate.MarkerLayer.new(viewport)
        self.map.add_overlay_layer(self.markers)
        self.markers.add_marker(self._marker("marker-stop", "", f"Stop {STOP}: {self.stop['name']}", self.stop["lat"], self.stop["lon"]))

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        box.append(header)
        credit = Gtk.Label(use_markup=True, halign=Gtk.Align.END, valign=Gtk.Align.END, margin_end=6, margin_bottom=4)
        credit.set_markup("<small><span alpha='55%'>© Esri · OSM</span></small>")
        map_overlay = Gtk.Overlay(child=self.map)
        map_overlay.add_overlay(credit)

        box.append(eta_row)
        box.append(map_overlay)
        win.set_child(box)
        win.present()

        threading.Thread(target=self._poll, daemon=True).start()

    def _skip(self, win):
        SKIP.parent.mkdir(parents=True, exist_ok=True)
        SKIP.write_text(datetime.date.today().isoformat())
        win.close()

    def _marker(self, css, text, tooltip, lat, lon):
        m = Shumate.Marker()
        label = Gtk.Label(label=text, tooltip_text=tooltip)
        label.add_css_class(css)
        m.set_child(label)
        m.set_location(lat, lon)
        return m

    def _poll(self):
        while True:
            try:
                arrivals, buses = predictions(), vehicles()
            except Exception as e:  # ponytail: transient API errors just skip a tick
                GLib.idle_add(self.eta.set_text, f"API error: {e}")
                arrivals, buses = [], {}
            GLib.idle_add(self._render, arrivals, buses)
            time.sleep(POLL)

    def _render(self, arrivals, buses):
        imminent = any(a["sec"] <= NOTIFY_MIN * 60 for a in arrivals)
        self.misses = 0 if imminent else self.misses + 1
        if self.misses >= MAX_MISSES or time.monotonic() - self.started > MAX_AGE:
            self.quit()
            return False

        lines = [
            f"{a['min']:>3} min  {datetime.datetime.fromtimestamp(a['time']):%H:%M}  bus {a['vehicleId']}"
            for a in arrivals[:3]
        ] or ["no buses predicted"]
        self.eta.set_text("\n".join(lines))

        for m in list(self.markers.get_markers())[1:]:
            self.markers.remove_marker(m)
        eta = {a["vehicleId"]: a for a in arrivals}
        for vid, v in buses.items():
            a = eta.get(vid)
            if a:
                self.markers.add_marker(self._marker("marker-bus", f"🚌 {a['min']}m", f"Bus {vid} → {a['headsign']}", v["loc"]["lat"], v["loc"]["lon"]))
            elif v.get("directionId") == DIR:
                self.markers.add_marker(self._marker("marker-bus-other", "🚌", f"Bus {vid}", v["loc"]["lat"], v["loc"]["lon"]))
        return False


if __name__ == "__main__":
    Overlay().run(None)
