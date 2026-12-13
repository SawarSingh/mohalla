#!/usr/bin/env python3
"""Convert an OpenStreetMap .osm (XML) extract into the game's map JSON.

Usage:
    python3 tools/osm_to_game.py tools/data/area.osm game/data/area.json \
        --name "Dwarka Sector 19" --spawn 28.58387,77.04375

Coordinates are converted to metres around the spawn point:
  +x = east, -z = north (Godot convention), y = up.

Map data (c) OpenStreetMap contributors, ODbL 1.0.
"""
import argparse
import hashlib
import json
import math
import xml.etree.ElementTree as ET

# Road width in metres per OSM highway type. Types not listed are ignored.
ROAD_WIDTHS = {
    "motorway": 16, "trunk": 14, "primary": 14, "secondary": 12,
    "tertiary": 9, "unclassified": 7, "residential": 6, "living_street": 5,
    "service": 4, "secondary_link": 7, "tertiary_link": 6, "primary_link": 7,
    "pedestrian": 4, "footway": 2, "path": 1.5, "cycleway": 2.5, "track": 3,
}
# Which polygons to draw on the ground, and as what.
AREA_KINDS = [
    ("leisure", {"park", "garden", "playground", "pitch", "golf_course", "stadium"}, "park"),
    ("landuse", {"grass", "recreation_ground", "village_green", "forest", "meadow"}, "park"),
    ("natural", {"water"}, "water"),
    ("landuse", {"commercial", "retail"}, "commercial"),
    ("amenity", {"parking"}, "parking"),
    ("landuse", {"construction", "brownfield"}, "dirt"),
    ("landuse", {"residential"}, "residential"),
]


def stable_rand(seed, lo, hi):
    """Deterministic pseudo-random number, so the map is the same every build."""
    h = int(hashlib.md5(str(seed).encode()).hexdigest()[:8], 16) / 0xFFFFFFFF
    return lo + (hi - lo) * h


def building_height(way_id, tags):
    if "height" in tags:
        try:
            return float(tags["height"].split()[0])
        except ValueError:
            pass
    if "building:levels" in tags:
        try:
            return float(tags["building:levels"]) * 3.2
        except ValueError:
            pass
    kind = tags.get("building", "yes")
    if kind in ("apartments", "residential"):
        # Dwarka group-housing societies: mostly 4 to 10 floors.
        return round(stable_rand(way_id, 4, 10)) * 3.2
    if kind in ("commercial", "retail", "office", "hospital", "school"):
        return round(stable_rand(way_id, 2, 5)) * 3.6
    if kind in ("train_station",):
        return 14.0
    return round(stable_rand(way_id, 2, 4)) * 3.2


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("osm")
    ap.add_argument("out")
    ap.add_argument("--name", default="Unnamed area")
    ap.add_argument("--spawn", required=True, help="lat,lon of the player start")
    args = ap.parse_args()

    lat0, lon0 = (float(v) for v in args.spawn.split(","))
    kx = math.cos(math.radians(lat0)) * 111320.0
    kz = 110540.0

    def to_xz(lat, lon):
        return [round((lon - lon0) * kx, 2), round(-(lat - lat0) * kz, 2)]

    root = ET.parse(args.osm).getroot()
    nodes = {}
    labels = []
    for n in root.iter("node"):
        nodes[n.get("id")] = (float(n.get("lat")), float(n.get("lon")))

    roads, buildings, areas = [], [], []
    for w in root.iter("way"):
        tags = {t.get("k"): t.get("v") for t in w.findall("tag")}
        refs = [nd.get("ref") for nd in w.findall("nd")]
        pts = [to_xz(*nodes[r]) for r in refs if r in nodes]
        if len(pts) < 2:
            continue
        closed = refs[0] == refs[-1]
        name = tags.get("name:en") or tags.get("name")

        hw = tags.get("highway")
        if hw in ROAD_WIDTHS and tags.get("area") != "yes":
            width = ROAD_WIDTHS[hw]
            if "lanes" in tags:
                try:
                    width = max(width, float(tags["lanes"]) * 3.2)
                except ValueError:
                    pass
            roads.append({"type": hw, "width": width, "name": name or "",
                          "oneway": tags.get("oneway") == "yes", "pts": pts})
            continue

        if not closed or len(pts) < 4:
            continue
        poly = pts[:-1]

        if "building" in tags:
            buildings.append({"id": int(w.get("id")), "kind": tags["building"],
                              "h": round(building_height(w.get("id"), tags), 1),
                              "name": name or "", "poly": poly})
            if name:
                labels.append({"text": name, "pos": centroid(poly)})
            continue

        for key, values, kind in AREA_KINDS:
            if tags.get(key) in values:
                areas.append({"kind": kind, "name": name or "", "poly": poly})
                if name and kind != "residential":
                    labels.append({"text": name, "pos": centroid(poly)})
                break
        else:
            if name and tags.get("amenity"):
                labels.append({"text": name, "pos": centroid(poly)})

    buildings = drop_buildings_on_roads(buildings, roads)

    out = {
        "name": args.name,
        "attribution": "Map data (c) OpenStreetMap contributors, ODbL 1.0",
        "origin": {"lat": lat0, "lon": lon0},
        "roads": roads,
        "buildings": buildings,
        "areas": areas,
        "labels": labels,
    }
    with open(args.out, "w") as f:
        json.dump(out, f, separators=(",", ":"))
    print(f"{len(roads)} roads, {len(buildings)} buildings, {len(areas)} areas, "
          f"{len(labels)} labels -> {args.out}")


# Roads whose centre line must stay clear. OSM sometimes draws a building
# right across a street (bad alignment); such a building would block traffic.
CLEAR_ROADS = {"motorway", "trunk", "primary", "secondary", "tertiary", "unclassified",
               "residential", "living_street", "secondary_link", "tertiary_link"}


def drop_buildings_on_roads(buildings, roads, step=1.5, cell=20.0):
    grid = {}
    for r in roads:
        if r["type"] not in CLEAR_ROADS:
            continue
        pts = r["pts"]
        for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
            n = max(1, int(math.hypot(x1 - x0, z1 - z0) / step))
            for i in range(n + 1):
                x = x0 + (x1 - x0) * i / n
                z = z0 + (z1 - z0) * i / n
                # Keep the middle half of the carriageway clear (at most 1.6 m each side).
                clear = min(r["width"] * 0.25, 1.6)
                grid.setdefault((int(x // cell), int(z // cell)), []).append((x, z, clear))
    kept, dropped = [], 0
    for b in buildings:
        poly = b["poly"]
        xs = [p[0] for p in poly]
        zs = [p[1] for p in poly]
        hit = False
        for cx in range(int(min(xs) // cell), int(max(xs) // cell) + 1):
            for cz in range(int(min(zs) // cell), int(max(zs) // cell) + 1):
                for pt in grid.get((cx, cz), ()):
                    if point_in_poly(pt[:2], poly) or dist_to_poly(pt[:2], poly) < pt[2]:
                        hit = True
                        break
                if hit:
                    break
            if hit:
                break
        if hit:
            dropped += 1
        else:
            kept.append(b)
    print(f"dropped {dropped} buildings drawn across a road")
    return kept


def dist_to_poly(pt, poly):
    x, z = pt
    best = float("inf")
    for i in range(len(poly)):
        ax, az = poly[i - 1]
        bx, bz = poly[i]
        dx, dz = bx - ax, bz - az
        L = dx * dx + dz * dz
        t = 0.0 if L == 0 else max(0.0, min(1.0, ((x - ax) * dx + (z - az) * dz) / L))
        best = min(best, math.hypot(x - (ax + t * dx), z - (az + t * dz)))
    return best


def point_in_poly(pt, poly):
    x, z = pt
    inside = False
    for i in range(len(poly)):
        ax, az = poly[i]
        bx, bz = poly[i - 1]
        if (az > z) != (bz > z) and x < (bx - ax) * (z - az) / (bz - az) + ax:
            inside = not inside
    return inside


def centroid(poly):
    xs = [p[0] for p in poly]
    zs = [p[1] for p in poly]
    return [round(sum(xs) / len(xs), 1), round(sum(zs) / len(zs), 1)]


if __name__ == "__main__":
    main()
