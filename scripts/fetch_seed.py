#!/usr/bin/env python3
"""Fetch World Bank indicators and write the app's bundled seed.json.

Usage: python3 scripts/fetch_seed.py WorldEconomy/Resources/seed.json
Keeps the existing (fallback) series for any indicator that fails to download.
"""
import datetime
import json
import os
import sys
import time
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from catalog import COUNTRIES, INDICATORS  # noqa: E402

BASE = "https://api.worldbank.org/v2/country/{codes}/indicator/{ind}?format=json&date=1990:2030&per_page=20000"


def fetch(ind):
    url = BASE.format(codes=";".join(COUNTRIES), ind=ind)
    for attempt in range(4):
        try:
            with urllib.request.urlopen(url, timeout=60) as r:
                data = json.load(r)
            if not isinstance(data, list) or len(data) < 2 or not isinstance(data[1], list):
                raise ValueError("unexpected payload: %r" % (data[:1],))
            out = {}
            for e in data[1]:
                code = e.get("countryiso3code") or (e.get("country") or {}).get("id")
                v = e.get("value")
                if not code or v is None:
                    continue
                try:
                    year = int(e.get("date"))
                except (TypeError, ValueError):
                    continue
                out.setdefault(code, []).append([year, float(v)])
            for k in out:
                out[k].sort()
            return out
        except Exception as ex:  # noqa: BLE001
            print(f"  {ind}: attempt {attempt + 1} failed: {ex}")
            time.sleep(3 * (attempt + 1))
    return None


def main(path):
    with open(path, encoding="utf-8") as f:
        seed = json.load(f)
    series = seed.get("series", {})
    ok = 0
    for ind in INDICATORS:
        print("fetching", ind)
        got = fetch(ind)
        if not got:
            continue
        ok += 1
        for code, pairs in got.items():
            series.setdefault(code, {})[ind] = pairs
    if ok == 0:
        print("no indicator downloaded; keeping fallback seed")
        return 1
    seed["series"] = series
    seed["isSample"] = False
    seed["source"] = "World Bank Open Data（构建时快照）"
    seed["updatedAt"] = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(seed, f, ensure_ascii=False, separators=(",", ":"))
    print(f"wrote {path}: {ok}/{len(INDICATORS)} indicators")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
