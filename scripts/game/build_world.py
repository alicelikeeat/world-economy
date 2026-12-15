#!/usr/bin/env python3
"""Build the 暗流 game's world assets from Natural Earth (public domain).

Usage:
  python3 scripts/game/build_world.py <natural-earth-dir> WorldEconomy/Resources/Game

Needs: shapely, pillow, numpy. Natural Earth files:
  ne_50m_admin_0_countries.geojson, ne_50m_land.geojson, ne_50m_lakes.geojson,
  ne_10m_populated_places_simple.geojson

Writes:
  world_countries.json   playable countries (id, names, ports, neighbours, economics)
  sea_lanes.json         sea lane graph (nodes, edges, chokepoints, port links)
  globe_ids.png          2048x1024 equirectangular map, pixel = country index (0 sea, 255 other land)
  globe_day_fallback.jpg / globe_night_fallback.jpg   procedural textures used when NASA imagery is absent

The economic figures written here are approximations; CI refreshes them from the
World Bank (scripts/game/refresh_world_data.py) before building the IPA.
"""
import json
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from shapely.geometry import LineString, Point, shape
from shapely.ops import unary_union
from shapely.prepared import prep

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from world_tables import (EXCLUDE, EXTRA, NAME_ZH, PORT_OVERRIDE, TARIFF,  # noqa: E402
                          TRADE, CUSTOMS, PROTECT, NO_PORT, AIR_HUB)
from sea_graph import CHOKEPOINTS, HELPERS  # noqa: E402

W, H = 2048, 1024
MIN_POP = 3_000_000


def load(ne, name):
    with open(os.path.join(ne, name + ".geojson"), encoding="utf-8") as f:
        return json.load(f)["features"]


def to_px(lon, lat):
    return ((lon + 180.0) / 360.0 * W, (90.0 - lat) / 180.0 * H)


def polys(geom):
    if geom.geom_type == "Polygon":
        return [geom]
    if geom.geom_type == "MultiPolygon":
        return list(geom.geoms)
    return []


def draw_geom(draw, geom, value):
    for p in polys(geom):
        draw.polygon([to_px(x, y) for x, y in p.exterior.coords], fill=value)
        for hole in p.interiors:
            draw.polygon([to_px(x, y) for x, y in hole.coords], fill=0)


def km(lat1, lon1, lat2, lon2):
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp, dl = p2 - p1, math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 6371 * 2 * math.asin(min(1, math.sqrt(a)))


def gc_points(lat1, lon1, lat2, lon2, step_km=60):
    """Points along the great circle (lat, lon)."""
    d = km(lat1, lon1, lat2, lon2)
    n = max(2, int(d / step_km))
    a1, o1, a2, o2 = map(math.radians, (lat1, lon1, lat2, lon2))
    v1 = np.array([math.cos(a1) * math.cos(o1), math.cos(a1) * math.sin(o1), math.sin(a1)])
    v2 = np.array([math.cos(a2) * math.cos(o2), math.cos(a2) * math.sin(o2), math.sin(a2)])
    om = math.acos(max(-1, min(1, float(v1 @ v2))))
    out = []
    for i in range(n + 1):
        t = i / n
        if om < 1e-6:
            v = v1
        else:
            v = (math.sin((1 - t) * om) * v1 + math.sin(t * om) * v2) / math.sin(om)
        out.append((math.degrees(math.asin(v[2])), math.degrees(math.atan2(v[1], v[0]))))
    return out


def main():
    ne, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    feats = load(ne, "ne_50m_admin_0_countries")
    land_feats = load(ne, "ne_50m_land")
    lakes = load(ne, "ne_50m_lakes")
    places = load(ne, "ne_10m_populated_places_simple")

    land = unary_union([shape(f["geometry"]).buffer(0) for f in land_feats])
    land_p = prep(land)
    coast = land.boundary

    chosen = []
    for f in feats:
        p = f["properties"]
        a3 = p["ADM0_A3"]
        if a3 in EXCLUDE:
            continue
        if p["POP_EST"] >= MIN_POP or a3 in EXTRA:
            chosen.append(f)
    chosen.sort(key=lambda f: -f["properties"]["GDP_MD"])
    print("countries:", len(chosen))
    if len(chosen) > 254:
        raise SystemExit("too many countries")

    # --- country index raster ---
    img = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(img)
    for f in land_feats:
        draw_geom(d, shape(f["geometry"]), 255)
    geoms = {}
    for i, f in enumerate(chosen, start=1):
        g = shape(f["geometry"]).buffer(0)
        geoms[f["properties"]["ADM0_A3"]] = g
        draw_geom(d, g, i)
    for f in lakes:
        if f["properties"].get("scalerank", 9) <= 1:
            draw_geom(d, shape(f["geometry"]), 0)
    ids = np.array(img)
    # small countries must own at least a few pixels so they can be tapped
    for i, f in enumerate(chosen, start=1):
        if not (ids == i).any():
            p = f["properties"]
            x, y = to_px(p["LABEL_X"], p["LABEL_Y"])
            d.ellipse([x - 2, y - 2, x + 2, y + 2], fill=i)
    img.save(os.path.join(out, "globe_ids.png"), optimize=True)
    with open(os.path.join(out, "globe_ids.bin"), "wb") as f:  # raw bytes, read by the app
        f.write(np.asarray(img, dtype=np.uint8).tobytes())
    ids = np.array(img)

    # --- places by country ---
    by_cty = {}
    for f in places:
        p = f["properties"]
        by_cty.setdefault(p.get("adm0_a3"), []).append(p)

    countries = []
    for i, f in enumerate(chosen, start=1):
        p = f["properties"]
        a3 = p["ADM0_A3"]
        g = geoms[a3]
        cands = sorted(by_cty.get(a3, []), key=lambda q: -(q.get("pop_max") or 0))
        capital = next((q for q in cands if q.get("adm0cap") == 1), cands[0] if cands else None)
        big = cands[0] if cands else capital
        if a3 in PORT_OVERRIDE:
            pname, plat, plon = PORT_OVERRIDE[a3]
            port = {"name": pname, "lat": plat, "lon": plon}
        elif a3 in NO_PORT:
            port = None
        else:
            port = None
            for q in cands[:40]:
                if coast.distance(Point(q["longitude"], q["latitude"])) < 0.25:
                    port = {"name": q.get("name"), "lat": q["latitude"], "lon": q["longitude"]}
                    break
        air = big or capital
        lx, ly = p["LABEL_X"], p["LABEL_Y"]
        region = p["REGION_WB"]
        income = p["INCOME_GRP"][0]  # '1'..'5'
        countries.append({
            "id": a3,
            "index": i,
            "name": NAME_ZH.get(a3, p["NAME_ZH"]),
            "nameEn": p["NAME_EN"],
            "region": region,
            "income": int(income),
            "label": [round(ly, 3), round(lx, 3)],
            "population": int(p["POP_EST"]),
            "gdpPerCapita": round(p["GDP_MD"] * 1e6 / max(1, p["POP_EST"]), 0),
            "tariff": TARIFF.get(a3),
            "tradeShare": TRADE.get(a3),
            "customs": CUSTOMS.get(a3),
            "protection": PROTECT.get(a3),
            "airHub": AIR_HUB.get(a3, 0),
            "port": None if port is None else {"name": port["name"], "lat": round(port["lat"], 3), "lon": round(port["lon"], 3)},
            "airport": {"lat": round(air["latitude"], 3), "lon": round(air["longitude"], 3)} if air else {"lat": round(ly, 3), "lon": round(lx, 3)},
            "neighbors": [],
        })

    # defaults for anything the tables leave out
    for c in countries:
        inc = c["income"]
        if c["tariff"] is None:
            c["tariff"] = {1: 1.8, 2: 3.5, 3: 5.0, 4: 7.5, 5: 9.5}[inc]
        if c["tradeShare"] is None:
            pop = c["population"]
            c["tradeShare"] = 90 if pop < 10e6 else (65 if pop < 50e6 else 45)
        if c["customs"] is None:
            c["customs"] = {1: 0.62, 2: 0.55, 3: 0.48, 4: 0.40, 5: 0.32}[inc]
        if c["protection"] is None:
            c["protection"] = {1: 0.45, 2: 0.40, 3: 0.55, 4: 0.60, 5: 0.50}[inc]

    # neighbours by shared land border
    keys = [c["id"] for c in countries]
    buf = {k: geoms[k].buffer(0.05) for k in keys}
    for a in range(len(keys)):
        for b in range(a + 1, len(keys)):
            if buf[keys[a]].intersects(geoms[keys[b]]):
                countries[a]["neighbors"].append(keys[b])
                countries[b]["neighbors"].append(keys[a])

    # --- sea lanes: ocean grid with carved straits and canals ---
    sea = build_sea_grid(ids, countries, out)

    with open(os.path.join(out, "world_countries.json"), "w", encoding="utf-8") as f:
        json.dump({"version": 1, "source": "Natural Earth + 近似经济数据", "countries": countries}, f, ensure_ascii=False, separators=(",", ":"))
    with open(os.path.join(out, "sea_lanes.json"), "w", encoding="utf-8") as f:
        json.dump(sea, f, ensure_ascii=False, separators=(",", ":"))

    make_textures(ids, places, out)
    print("ports:", sum(1 for c in countries if c["port"]), "landlocked/no port:", [c["id"] for c in countries if not c["port"]])


GW, GH = 720, 360  # 0.5 degree sea grid


def cell(lat, lon):
    x = int((lon + 180.0) / 360.0 * GW) % GW
    y = min(GH - 1, max(0, int((90.0 - lat) / 180.0 * GH)))
    return x, y


def line_cells(pts):
    """4-connected grid cells along a polyline of (lat, lon) points."""
    out = []
    last = None
    for (a, b) in zip(pts, pts[1:]):
        for (la, lo) in gc_points(a[0], a[1], b[0], b[1], step_km=8):
            c = cell(la, lo)
            if last is not None and c != last and c[0] != last[0] and c[1] != last[1]:
                out.append((c[0], last[1]))
            if c != last:
                out.append(c)
            last = c
    return out


def build_sea_grid(ids, countries, out):
    # land if most of the cell is land on the 2048x1024 raster
    land = (ids > 0).astype(np.float32)
    small = np.array(Image.fromarray((land * 255).astype(np.uint8)).resize((GW, GH), Image.BOX)) / 255.0
    grid = (small > 0.5).astype(np.uint8)  # 1 = land
    # carve straits and canals
    carved = {}
    for ch in CHOKEPOINTS:
        cells = []
        pts = ch["path"]
        for (x, y) in line_cells(pts):
            grid[y, x] = 0
            if [x, y] not in cells:
                cells.append([x, y])
        carved[ch["id"]] = cells
    # sea ice: no shipping in the high Arctic or near Antarctica
    for y in range(GH):
        la = 90.0 - (y + 0.5) * 180.0 / GH
        if la > 68.0 or la < -58.5:
            grid[y, :] = 1
        elif la < -50.0:
            for x in range(GW):
                lo = -180.0 + (x + 0.5) * 360.0 / GW
                if not (-80.0 < lo < -55.0):
                    grid[y, x] = 1
    for pts in HELPERS:
        for (x, y) in line_cells(pts):
            grid[y, x] = 0
    # keep only the world ocean (largest sea component); everything else counts as land
    from collections import deque
    comp = np.full(grid.shape, -1, np.int32)
    sizes = []
    for y0 in range(GH):
        for x0 in range(GW):
            if grid[y0, x0] == 0 and comp[y0, x0] < 0:
                cid = len(sizes)
                q = deque([(x0, y0)])
                comp[y0, x0] = cid
                n = 0
                while q:
                    x, y = q.popleft()
                    n += 1
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = (x + dx) % GW, y + dy
                        if 0 <= ny < GH and grid[ny, nx] == 0 and comp[ny, nx] < 0:
                            comp[ny, nx] = cid
                            q.append((nx, ny))
                sizes.append(n)
    main = int(np.argmax(sizes))
    grid[comp != main] = 1
    # every carved cell must be in the world ocean
    for k, cells in carved.items():
        dead = [c for c in cells if grid[c[1], c[0]] == 1]
        if dead:
            print("CARVE OUTSIDE OCEAN:", k, len(dead))
    Image.fromarray((grid * 255).astype(np.uint8)).save(os.path.join(out, "sea_grid.png"), optimize=True)
    with open(os.path.join(out, "sea_grid.bin"), "wb") as f:  # raw bytes, 1 = land
        f.write(grid.astype(np.uint8).tobytes())

    # port cells: nearest ocean cell
    ports = {}
    for c in countries:
        if not c["port"]:
            continue
        px, py = cell(c["port"]["lat"], c["port"]["lon"])
        best = None
        for r in range(0, 8):
            for dy in range(-r, r + 1):
                for dx in range(-r, r + 1):
                    if max(abs(dx), abs(dy)) != r:
                        continue
                    x, y = (px + dx) % GW, py + dy
                    if 0 <= y < GH and grid[y, x] == 0:
                        dd = dx * dx + dy * dy
                        if best is None or dd < best[0]:
                            best = (dd, x, y)
            if best:
                break
        if not best:
            print("NO SEA CELL NEAR PORT:", c["id"], c["port"])
            c["port"] = None
            continue
        ports[c["id"]] = [best[1], best[2]]
    print("sea cells:", int((grid == 0).sum()), "components:", len(sizes))
    return {"width": GW, "height": GH,
            "chokepoints": [{"id": ch["id"], "name": ch["name"], "cells": carved[ch["id"]]} for ch in CHOKEPOINTS],
            "portCells": ports}


def make_textures(ids, places, out):
    rng = np.random.default_rng(7)
    land = ids > 0
    lat = np.linspace(90, -90, H)[:, None] * np.ones((1, W))
    alat = np.abs(lat)
    noise = rng.normal(0, 1, (H // 8, W // 8)).astype(np.float32)
    noise = np.array(Image.fromarray(noise).resize((W, H), Image.BICUBIC))
    fine = rng.normal(0, 1, (H // 2, W // 2)).astype(np.float32)
    fine = np.array(Image.fromarray(fine).resize((W, H), Image.BICUBIC))
    n = noise * 0.7 + fine * 0.3

    # ocean: deep blue, a little lighter near coasts
    coastblur = np.array(Image.fromarray((land * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(10))) / 255.0
    ocean = np.stack([8 + 18 * coastblur, 28 + 40 * coastblur, 62 + 50 * coastblur], -1)
    # land biomes by latitude
    green = np.array([46, 82, 40])
    forest = np.array([28, 62, 30])
    desert = np.array([176, 150, 106])
    steppe = np.array([120, 118, 78])
    tundra = np.array([110, 108, 98])
    ice = np.array([230, 236, 240])
    desert_w = np.clip(1 - np.abs(alat - 24) / 10, 0, 1) * np.clip(0.6 + 0.4 * n, 0, 1)
    tropic_w = np.clip(1 - alat / 14, 0, 1)
    tundra_w = np.clip((alat - 58) / 10, 0, 1)
    ice_w = np.clip((alat - 70) / 6, 0, 1)
    base = green[None, None, :] * (1 - tropic_w[..., None]) + forest[None, None, :] * tropic_w[..., None]
    base = base * (1 - desert_w[..., None]) + desert[None, None, :] * desert_w[..., None]
    base = base * (1 - 0.35 * np.clip(n, 0, 1)[..., None]) + steppe[None, None, :] * 0.35 * np.clip(n, 0, 1)[..., None]
    base = base * (1 - tundra_w[..., None]) + tundra[None, None, :] * tundra_w[..., None]
    base = base * (1 - ice_w[..., None]) + ice[None, None, :] * ice_w[..., None]
    base = base * (0.9 + 0.1 * n[..., None])
    day = np.where(land[..., None], base, ocean)
    day = np.clip(day, 0, 255).astype(np.uint8)
    Image.fromarray(day).filter(ImageFilter.GaussianBlur(0.8)).save(os.path.join(out, "globe_day_fallback.jpg"), quality=82)

    # night: faint land, glowing cities
    glow = np.zeros((H, W), np.float32)
    for f in places:
        p = f["properties"]
        pop = p.get("pop_max") or 0
        if pop < 150_000:
            continue
        x, y = to_px(p["longitude"], p["latitude"])
        xi, yi = int(x) % W, int(y)
        if 0 <= yi < H:
            glow[yi, xi] += math.sqrt(pop) / 400.0
    g8 = Image.fromarray(np.clip(glow * 255, 0, 255).astype(np.uint8))
    g1 = np.array(g8.filter(ImageFilter.GaussianBlur(1.2))) / 255.0
    g2 = np.array(g8.filter(ImageFilter.GaussianBlur(5))) / 255.0
    lum = np.clip(g1 * 3.5 + g2 * 6.0, 0, 1)
    night = np.zeros((H, W, 3), np.float32)
    night += np.where(land[..., None], np.array([10, 12, 18]), np.array([2, 4, 10]))
    night += lum[..., None] * np.array([255, 200, 120])
    Image.fromarray(np.clip(night, 0, 255).astype(np.uint8)).save(os.path.join(out, "globe_night_fallback.jpg"), quality=82)


if __name__ == "__main__":
    main()
