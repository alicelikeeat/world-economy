#!/usr/bin/env python3
"""Build step for 《暗流》 1.14: download public-domain planet maps (NASA / USGS) from Wikimedia Commons.

For each body it looks up a few known titles, then searches Commons, and keeps the first image that is
a 2:1 global map (equirectangular), at least 1024 px wide, and marked public domain. If nothing passes,
the app draws a procedural texture instead, so a miss never breaks the build.
Usage: fetch_planets.py <output dir>
"""
import json, os, subprocess, sys, time, urllib.error, urllib.parse, urllib.request

API = "https://commons.wikimedia.org/w/api.php"
UA = "WorldEconomyCI/1.0 (GitHub Actions build)"

BODIES = {
    "planet_moon": {
        "titles": ["Moon LRO LOLA global LDEM 1024.jpg", "Lunar Clementine UVVIS 750nm Global Mosaic 118m v2.jpg",
                   "Moonmap from clementine data.png"],
        "search": ["moon global mosaic clementine equirectangular", "moon LRO WAC global mosaic", "lunar global map"],
    },
    "planet_mars": {
        "titles": ["Mars Viking MDIM21 ClrMosaic global 1024.jpg", "Mars Viking MDIM21 ClrMosaic global 232m.jpg"],
        "search": ["Mars Viking MDIM21 color mosaic", "mars global color mosaic equirectangular", "mars global map viking"],
    },
    "planet_venus": {
        "titles": ["Venus Magellan C3-MDIR global mosaic.jpg"],
        "search": ["Venus Magellan global mosaic", "venus global radar map magellan", "venus surface map"],
    },
    "planet_ceres": {
        "titles": ["Ceres Dawn global mosaic.jpg"],
        "search": ["Ceres Dawn global mosaic", "Ceres global map Dawn", "Ceres surface map"],
    },
}


def get(url, timeout):
    """GET with polite pacing and backoff on HTTP 429 / 5xx (Wikimedia rate limits)."""
    delay = 3
    for attempt in range(6):
        time.sleep(1.5)
        try:
            req = urllib.request.Request(url, headers={"User-Agent": UA})
            with urllib.request.urlopen(req, timeout=timeout) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code in (429, 500, 502, 503, 504) and attempt < 5:
                wait = int(e.headers.get("Retry-After") or delay) if (e.headers.get("Retry-After") or "").isdigit() else delay
                print(f"  HTTP {e.code}, waiting {wait}s")
                time.sleep(min(wait, 60))
                delay *= 2
                continue
            raise


def api(params):
    params = dict(params, format="json", formatversion="2")
    return json.loads(get(API + "?" + urllib.parse.urlencode(params), 40))


def info(titles):
    if not titles:
        return []
    d = api({"action": "query", "prop": "imageinfo", "titles": "|".join("File:" + t if not t.startswith("File:") else t for t in titles),
             "iiprop": "url|size|mime|extmetadata", "iiurlwidth": "2048", "iiextmetadatafilter": "LicenseShortName|Artist"})
    out = []
    for p in d.get("query", {}).get("pages", []):
        ii = (p.get("imageinfo") or [None])[0]
        if ii:
            out.append((p["title"], ii))
    return out


def good(ii):
    w, h = ii.get("width", 0), ii.get("height", 1)
    lic = ii.get("extmetadata", {}).get("LicenseShortName", {}).get("value", "")
    ok_shape = w >= 1024 and 1.9 <= w / max(1, h) <= 2.1
    ok_lic = "public domain" in lic.lower() or lic.strip().upper().startswith("PD")
    ok_mime = ii.get("mime") in ("image/jpeg", "image/png")
    return ok_shape and ok_lic and ok_mime, lic


def fetch(name, spec, outdir):
    seen = set()
    batches = [spec["titles"]]
    for q in spec["search"]:
        try:
            r = api({"action": "query", "list": "search", "srsearch": q, "srnamespace": "6", "srlimit": "15"})
            batches.append([x["title"] for x in r.get("query", {}).get("search", [])])
        except Exception as e:
            print(f"{name}: search failed: {e}")
    for b in batches:
        b = [t for t in b if t not in seen]
        seen.update(b)
        try:
            cands = info(b)
        except Exception as e:
            print(f"{name}: imageinfo failed: {e}")
            continue
        for title, ii in cands:
            ok, lic = good(ii)
            if not ok:
                continue
            url = ii.get("thumburl") or ii["url"]
            tmp = f"/tmp/{name}.src"
            try:
                data = get(url, 120)
                with open(tmp, "wb") as f:
                    f.write(data)
            except Exception as e:
                print(f"{name}: download failed for {title}: {e}")
                continue
            out = os.path.join(outdir, name + ".jpg")
            rc = subprocess.call(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "80", "-z", "1024", "2048", tmp, "--out", out],
                                 stdout=subprocess.DEVNULL)
            if rc == 0 and os.path.exists(out):
                print(f"{name}: {title} ({ii['width']}x{ii['height']}, {lic}) -> {os.path.getsize(out)} bytes")
                return True
    print(f"{name}: no public-domain global map found, the app will draw one")
    return False


if __name__ == "__main__":
    outdir = sys.argv[1]
    os.makedirs(outdir, exist_ok=True)
    got = sum(fetch(n, s, outdir) for n, s in BODIES.items())
    print(f"planet textures: {got}/{len(BODIES)}")
