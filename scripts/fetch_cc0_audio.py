#!/usr/bin/env python3
"""Download real CC0 recordings from the official Freesound.org API (optional).

1. Create a free account and an API key: https://freesound.org/apiv2/apply/
2. Set the key ONLY in your local terminal. Never write it to a file in this repository:

       PowerShell:   $env:FREESOUND_API_KEY = "your key"
       cmd.exe:      set FREESOUND_API_KEY=your key

3. python scripts/fetch_cc0_audio.py --per-category 4

Only sounds licensed "Creative Commons 0" are requested, and the licence of every result is
checked again before the download. The files are Freesound's high quality MP3 previews (the
originals need an OAuth login). They go to Kadr/Resources/AudioLibrary and into catalog.json
with their source URL, and the next app build contains them.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

API = "https://freesound.org/apiv2/search/text/"
OUT = Path(__file__).resolve().parent.parent / "Kadr" / "Resources" / "AudioLibrary"
FOLDERS = {"ambient": "Ambient", "sfx": "SFX"}
# kind, category in the app, query, minimum and maximum length in seconds
QUERIES = [
    ("ambient", "Natura", "soft rain loop", 15, 120),
    ("ambient", "Natura", "forest birds ambience", 15, 120),
    ("ambient", "Natura", "gentle wind trees", 15, 120),
    ("ambient", "Wnętrza", "room tone quiet", 10, 120),
    ("ambient", "Wnętrza", "cafe ambience", 15, 120),
    ("ambient", "Wnętrza", "fireplace crackling", 15, 120),
    ("ambient", "Szum i taśma", "vinyl crackle", 8, 90),
    ("sfx", "Biurko (foley)", "keyboard typing", 0.3, 5),
    ("sfx", "Biurko (foley)", "paper page turn", 0.2, 3),
    ("sfx", "Biurko (foley)", "pencil writing", 0.3, 4),
    ("sfx", "Biurko (foley)", "cup on table", 0.1, 3),
    ("sfx", "Kamera", "camera shutter", 0.1, 2),
    ("sfx", "Przejścia", "soft whoosh", 0.2, 3),
    ("sfx", "Interfejs", "soft pop", 0.05, 1.5),
]


def open_url(url: str, key: str | None = None):
    headers = {"User-Agent": "cc0-audio-fetcher/1.0"}
    if key:
        headers["Authorization"] = f"Token {key}"
    return urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=60)


def search(key: str, query: str, low: float, high: float, count: int) -> list[dict]:
    parameters = urllib.parse.urlencode({
        "query": query,
        "filter": f'license:"Creative Commons 0" duration:[{low} TO {high}]',
        "fields": "id,name,username,license,duration,previews,url",
        "sort": "rating_desc",
        "page_size": count,
    })
    with open_url(f"{API}?{parameters}", key) as response:
        return json.load(response)["results"]


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--per-category", type=int, default=3, help="sounds per query (default 3)")
    args = parser.parse_args()
    key = os.environ.get("FREESOUND_API_KEY", "").strip()
    if not key:
        print("Brak klucza. Ustaw zmienną FREESOUND_API_KEY w terminalu (instrukcja: --help).", file=sys.stderr)
        return 2

    catalog_path = OUT / "catalog.json"
    catalog = json.loads(catalog_path.read_text(encoding="utf-8")) if catalog_path.exists() else []
    known = {entry["id"] for entry in catalog}
    added = 0
    for kind, category, query, low, high in QUERIES:
        print(f"\n[{category}] {query}")
        try:
            results = search(key, query, low, high, args.per_category)
        except urllib.error.HTTPError as error:
            if error.code in (401, 403):
                print("  Freesound odrzucił klucz API.", file=sys.stderr)
                return 2
            print(f"  ! HTTP {error.code}, pomijam")
            continue
        except urllib.error.URLError as error:
            print(f"  ! {error.reason}, pomijam")
            continue
        for sound in results:
            identifier = f"freesound_{sound['id']}"
            if identifier in known or "publicdomain/zero" not in sound["license"]:
                continue
            slug = re.sub(r"[^a-z0-9]+", "_", sound["name"].lower()).strip("_")[:40] or "sound"
            relative = f"{FOLDERS[kind]}/fs{sound['id']}_{slug}.mp3"
            target = OUT / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            try:
                with open_url(sound["previews"]["preview-hq-mp3"]) as response:
                    target.write_bytes(response.read())
            except (urllib.error.URLError, KeyError) as error:
                print(f"  ! {sound['name']}: {error}")
                continue
            catalog.append({"id": identifier, "file": relative, "title": Path(sound["name"]).stem[:48],
                            "kind": kind, "category": category, "license": "CC0-1.0",
                            "source": sound["url"], "author": sound["username"]})
            known.add(identifier)
            added += 1
            print(f"  + {sound['name']} ({sound['duration']:.1f} s, {sound['username']})")
            time.sleep(0.4)  # stay far below the API rate limit
    catalog_path.parent.mkdir(parents=True, exist_ok=True)
    catalog_path.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"\nDodano {added} nagrań CC0.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
