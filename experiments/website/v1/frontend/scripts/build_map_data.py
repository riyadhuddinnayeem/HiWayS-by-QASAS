#!/usr/bin/env python3
"""Builds src/data/bangladeshGeo.js: the map used by the hero animation.

It is a one-off build step. The generated file is committed, so the website does not need
Python or internet to build. Run it again only to change the map:

    python3 -m venv .venv-map && .venv-map/bin/pip install shapely
    .venv-map/bin/python scripts/build_map_data.py --cache /tmp/hiways-mapdata

Data (downloaded once into --cache):
  * Divisions and districts: geoBoundaries (simplified), CC BY 3.0 IGO, https://www.geoboundaries.org
  * Rivers (Ganges/Padma, Brahmaputra/Jamuna, Teesta), railways and neighbouring countries:
    Natural Earth, public domain, https://www.naturalearthdata.com
  * The Meghna, Surma and Karnaphuli are hand-drawn (Natural Earth does not carry them).
Roads are not taken from here: the animation draws its own road network (src/data/network.js),
which is exactly what the cars drive on.

Everything is projected with the same function as src/data/bangladesh.js, so both line up.
"""

from __future__ import annotations

import argparse
import json
import urllib.request
import warnings
from pathlib import Path

from shapely.geometry import MultiLineString, MultiPolygon, Polygon, box, shape
from shapely.ops import transform, unary_union

warnings.filterwarnings('ignore', category=DeprecationWarning)

LON0, LAT0, KX, KY = 87.8, 26.85, 92.0, 100.0  # keep identical to src/data/bangladesh.js
OUT = Path(__file__).resolve().parent.parent / "src" / "data" / "bangladeshGeo.js"

NE = "https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson"
GB = "https://github.com/wmgeolab/geoBoundaries/raw/9469f09/releaseData/gbOpen/BGD"
SOURCES = {
    "adm1": f"{GB}/ADM1/geoBoundaries-BGD-ADM1_simplified.geojson",
    "adm2": f"{GB}/ADM2/geoBoundaries-BGD-ADM2_simplified.geojson",
    "rivers": f"{NE}/ne_10m_rivers_lake_centerlines.geojson",
    "rail": f"{NE}/ne_10m_railroads.geojson",
    "countries": f"{NE}/ne_50m_admin_0_countries.geojson",
}

# The data spells some names differently from what people expect
RENAME = {
    "Barisal": "Barishal", "Chittagong": "Chattogram", "Rajshani": "Rajshahi", "Bogra": "Bogura", "Comilla": "Cumilla",
    "Jessore": "Jashore", "Brahamanbaria": "Brahmanbaria", "Maulvibazar": "Moulvibazar", "Nawabganj": "Chapai Nawabganj",
    "Khagrachhari": "Khagrachari", "Netrakona": "Netrokona", "Jhalokati": "Jhalakathi", "Lalmonirhat": "Lalmonirhat",
}

# Rivers Natural Earth lacks, as lon/lat points (approximate, for a light map)
HAND_RIVERS = [
    ("Padma", 3.4, [(89.75, 23.76), (89.95, 23.62), (90.12, 23.52), (90.26, 23.45), (90.45, 23.35), (90.65, 23.23)]),
    ("Meghna", 3.6, [(91.00, 24.05), (90.85, 23.80), (90.72, 23.55), (90.65, 23.23), (90.72, 23.00), (90.80, 22.75),
                     (90.95, 22.48), (91.02, 22.20), (90.97, 21.95), (90.95, 21.70)]),
    ("Surma", 2.0, [(92.20, 24.90), (91.87, 24.87), (91.60, 24.80), (91.40, 24.62), (91.20, 24.30), (91.00, 24.05)]),
    ("Karnaphuli", 1.6, [(92.30, 22.60), (92.12, 22.50), (91.95, 22.37), (91.85, 22.27), (91.80, 22.21)]),
    ("Padma lower", 2.0, [(90.65, 23.23), (90.55, 23.05), (90.50, 22.75)]),
]


def fetch(name: str, cache: Path) -> dict:
    cache.mkdir(parents=True, exist_ok=True)
    path = cache / f"{name}.geojson"
    if not path.exists() or path.stat().st_size == 0:
        print(f"downloading {name} ...")
        req = urllib.request.Request(SOURCES[name], headers={"User-Agent": "HiWayS map build"})
        with urllib.request.urlopen(req, timeout=300) as resp, open(path, "wb") as fh:
            fh.write(resp.read())
    return json.loads(path.read_text())


def proj(x, y, z=None):
    return ((x - LON0) * KX, (LAT0 - y) * KY)


def px(geom):
    return transform(proj, geom)


def num(v: float) -> str:
    s = f"{v:.1f}"
    return s[:-2] if s.endswith(".0") else s


def ring_path(coords) -> str:
    pts = list(coords)[:-1]  # the closing point is implied by Z
    return "M" + "L".join(f"{num(x)} {num(y)}" for x, y in pts) + "Z"


def poly_path(geom) -> str:
    polys = geom.geoms if isinstance(geom, MultiPolygon) else [geom]
    out = []
    for p in polys:
        if p.is_empty or p.area < 0.6:  # drop specks smaller than a pixel or so
            continue
        out.append(ring_path(p.exterior.coords))
        out.extend(ring_path(r.coords) for r in p.interiors)
    return "".join(out)


def line_path(geom) -> str:
    lines = geom.geoms if hasattr(geom, "geoms") else [geom]
    out = []
    for ln in lines:
        if ln.geom_type != "LineString" or ln.length < 1.5:
            continue
        out.append("M" + "L".join(f"{num(x)} {num(y)}" for x, y in ln.coords))
    return "".join(out)


def flatten_lines(geom):
    if geom.is_empty:
        return []
    if geom.geom_type == "LineString":
        return [geom]
    if geom.geom_type in ("MultiLineString", "GeometryCollection"):
        return [g for part in geom.geoms for g in flatten_lines(part)]
    return []


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--cache", default=str(Path.cwd() / ".map-cache"))
    args = ap.parse_args()
    cache = Path(args.cache)

    adm1, adm2 = fetch("adm1", cache), fetch("adm2", cache)

    divisions = []
    for f in adm1["features"]:
        name = RENAME.get(f["properties"]["shapeName"], f["properties"]["shapeName"])
        divisions.append({"name": name, "geom": px(shape(f["geometry"])).buffer(0)})

    # four tones so that neighbouring divisions look different (greedy colouring)
    for i, d in enumerate(divisions):
        used = {o["tone"] for o in divisions[:i] if "tone" in o and o["geom"].distance(d["geom"]) < 0.5}
        d["tone"] = next(t for t in range(4) if t not in used)

    land = unary_union([d["geom"] for d in divisions]).buffer(0.4).buffer(-0.4)
    outline = land.simplify(0.35)

    districts = []
    for f in adm2["features"]:
        name = RENAME.get(f["properties"]["shapeName"], f["properties"]["shapeName"])
        g = px(shape(f["geometry"])).buffer(0)
        c = g.representative_point()
        division = next((d["name"] for d in divisions if d["geom"].contains(c)), "")
        districts.append({"name": name, "division": division, "path": poly_path(g.simplify(0.35)), "c": [round(c.x, 1), round(c.y, 1)]})

    div_out = []
    for d in divisions:
        c = d["geom"].representative_point()
        div_out.append({"name": d["name"], "tone": d["tone"], "path": poly_path(d["geom"].simplify(0.35)), "label": [round(c.x, 1), round(c.y, 1)]})

    # rivers: Natural Earth for the Ganges (the Padma in Bangladesh), Brahmaputra (the Jamuna) and Teesta
    clip = land.buffer(5)
    rivers = []
    ne_names = {"Ganges": ("Padma", 3.4), "Brahmaputra": ("Jamuna", 4.2), "Tista": ("Teesta", 1.8)}
    for f in fetch("rivers", cache)["features"]:
        n = f["properties"].get("name")
        if n in ne_names:
            part = px(shape(f["geometry"])).intersection(clip)
            for ln in flatten_lines(part):
                if ln.length < 28:  # tiny distributary fragments only add noise
                    continue
                p = line_path(ln.simplify(0.4))
                if p:
                    rivers.append({"name": ne_names[n][0], "w": ne_names[n][1], "path": p})
    for name, w, pts in HAND_RIVERS:
        ln = px(MultiLineString([pts]))
        rivers.append({"name": name, "w": w, "path": line_path(ln.intersection(clip).simplify(0.3))})

    rail_lines = []
    for f in fetch("rail", cache)["features"]:
        g = shape(f["geometry"])
        if g.intersects(box(87.5, 20.3, 93.0, 27.0)):
            rail_lines.extend(flatten_lines(px(g).intersection(land.buffer(1.5))))
    rail = line_path(MultiLineString([ln.simplify(0.45) for ln in rail_lines]))

    neighbours = []
    bbox = box(-30, -30, 520, 700)
    for f in fetch("countries", cache)["features"]:
        if f["properties"].get("NAME") in ("India", "Myanmar"):
            g = px(shape(f["geometry"])).intersection(bbox).simplify(0.9)
            if not g.is_empty:
                neighbours.append(poly_path(g))

    geo = {
        "outline": poly_path(outline),
        "neighbours": neighbours,
        "divisions": div_out,
        "districts": districts,
        "rivers": rivers,
        "rail": rail,
    }
    body = json.dumps(geo, separators=(",", ":"), ensure_ascii=False)
    OUT.write_text(
        "// GENERATED by scripts/build_map_data.py. Do not edit by hand.\n"
        "// Divisions and districts: geoBoundaries (CC BY 3.0 IGO). Rivers, rail, neighbours: Natural Earth (public domain).\n"
        f"export const GEO = {body}\n"
        "export const GEO_CREDIT = 'Boundaries: geoBoundaries (CC BY 3.0 IGO). Rivers and rail: Natural Earth.'\n"
    )
    print(f"wrote {OUT} ({OUT.stat().st_size / 1024:.0f} KB): {len(div_out)} divisions, {len(districts)} districts, {len(rivers)} river parts, rail {len(rail) // 1024} KB")


if __name__ == "__main__":
    main()
