#!/usr/bin/env python3
"""Download the Kadr font palette (SIL OFL) from the Google Fonts repository.

Only the Python standard library is needed, so it runs on a clean Windows install:

    python scripts/fetch_fonts.py            # download what is missing + verify
    python scripts/fetch_fonts.py --force    # download everything again
    python scripts/fetch_fonts.py --check    # verify the files already on disk

Every font MUST contain all Polish diacritics. A font that fails is deleted, so the app
falls back to a system font instead of rendering empty boxes. A report is written to
Kadr/Resources/Fonts/fonts_report.json and the OFL licences to Fonts/Licenses/.
"""
from __future__ import annotations

import argparse
import json
import struct
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

POLISH = "ąćęłńóśźżĄĆĘŁŃÓŚŹŻ"
EXTRA = "„”–—…"  # Polish quotes and dashes: reported, not required
BASE = "https://raw.githubusercontent.com/google/fonts/main/ofl/"
ROOT = Path(__file__).resolve().parent.parent
FONT_DIR = ROOT / "Kadr" / "Resources" / "Fonts"

# family, repo folder, [(file in the repository, file name in the app bundle)]
FONTS = [
    # Serif / film
    ("Cormorant Garamond", "cormorantgaramond", [
        ("CormorantGaramond[wght].ttf", "CormorantGaramond.ttf"),
        ("CormorantGaramond-Italic[wght].ttf", "CormorantGaramond-Italic.ttf")]),
    ("EB Garamond", "ebgaramond", [
        ("EBGaramond[wght].ttf", "EBGaramond.ttf"),
        ("EBGaramond-Italic[wght].ttf", "EBGaramond-Italic.ttf")]),
    ("Playfair Display", "playfairdisplay", [
        ("PlayfairDisplay[wght].ttf", "PlayfairDisplay.ttf"),
        ("PlayfairDisplay-Italic[wght].ttf", "PlayfairDisplay-Italic.ttf")]),
    ("Libre Baskerville", "librebaskerville", [
        ("LibreBaskerville[wght].ttf", "LibreBaskerville.ttf"),
        ("LibreBaskerville-Italic[wght].ttf", "LibreBaskerville-Italic.ttf")]),
    ("Instrument Serif", "instrumentserif", [
        ("InstrumentSerif-Regular.ttf", "InstrumentSerif.ttf"),
        ("InstrumentSerif-Italic.ttf", "InstrumentSerif-Italic.ttf")]),
    ("Fraunces", "fraunces", [
        ("Fraunces[SOFT,WONK,opsz,wght].ttf", "Fraunces.ttf"),
        ("Fraunces-Italic[SOFT,WONK,opsz,wght].ttf", "Fraunces-Italic.ttf")]),
    ("Noto Serif", "notoserif", [("NotoSerif[wdth,wght].ttf", "NotoSerif.ttf")]),
    ("Vollkorn", "vollkorn", [
        ("Vollkorn[wght].ttf", "Vollkorn.ttf"),
        ("Vollkorn-Italic[wght].ttf", "Vollkorn-Italic.ttf")]),
    # Sans / modern
    ("Inter", "inter", [("Inter[opsz,wght].ttf", "Inter.ttf")]),
    ("Plus Jakarta Sans", "plusjakartasans", [("PlusJakartaSans[wght].ttf", "PlusJakartaSans.ttf")]),
    ("DM Sans", "dmsans", [("DMSans[opsz,wght].ttf", "DMSans.ttf")]),
    ("Space Grotesk", "spacegrotesk", [("SpaceGrotesk[wght].ttf", "SpaceGrotesk.ttf")]),
    ("Noto Sans", "notosans", [("NotoSans[wdth,wght].ttf", "NotoSans.ttf")]),
    # Handwritten
    ("Caveat", "caveat", [("Caveat[wght].ttf", "Caveat.ttf")]),
    # Mono
    ("JetBrains Mono", "jetbrainsmono", [("JetBrainsMono[wght].ttf", "JetBrainsMono.ttf")]),
    ("IBM Plex Mono", "ibmplexmono", [("IBMPlexMono-Medium.ttf", "IBMPlexMono.ttf")]),
]


def download(url: str, attempts: int = 4) -> bytes:
    for attempt in range(attempts):
        try:
            request = urllib.request.Request(url, headers={"User-Agent": "font-fetcher/1.0"})
            with urllib.request.urlopen(request, timeout=60) as response:
                return response.read()
        except urllib.error.HTTPError as error:
            if error.code == 404 or attempt == attempts - 1:
                raise
        except (urllib.error.URLError, TimeoutError, ConnectionError):
            if attempt == attempts - 1:
                raise
        time.sleep(2 ** attempt)
    raise RuntimeError("unreachable")


# --- Minimal sfnt reader -------------------------------------------------------------------

def tables(data: bytes) -> dict[str, tuple[int, int]]:
    if data[:4] not in (b"\x00\x01\x00\x00", b"OTTO", b"true"):
        raise ValueError("not a TTF/OTF file")
    count = struct.unpack(">H", data[4:6])[0]
    out = {}
    for i in range(count):
        tag, _, offset, length = struct.unpack(">4sIII", data[12 + i * 16:28 + i * 16])
        out[tag.decode("latin-1")] = (offset, length)
    return out


def glyph_index(data: bytes, code: int) -> int:
    """Glyph index of a code point (0 = missing), from cmap formats 4 and 12."""
    base = tables(data)["cmap"][0]
    count = struct.unpack(">H", data[base + 2:base + 4])[0]
    for i in range(count):
        _, _, relative = struct.unpack(">HHI", data[base + 4 + i * 8:base + 12 + i * 8])
        sub = base + relative
        fmt = struct.unpack(">H", data[sub:sub + 2])[0]
        glyph = 0
        if fmt == 4:
            glyph = _format4(data, sub, code)
        elif fmt == 12:
            groups = struct.unpack(">I", data[sub + 12:sub + 16])[0]
            for g in range(groups):
                start, end, first = struct.unpack(">III", data[sub + 16 + g * 12:sub + 28 + g * 12])
                if start <= code <= end:
                    glyph = first + code - start
                    break
        if glyph:
            return glyph
    return 0


def _format4(data: bytes, sub: int, code: int) -> int:
    seg = struct.unpack(">H", data[sub + 6:sub + 8])[0] // 2
    ends = sub + 14
    starts = ends + seg * 2 + 2
    deltas = starts + seg * 2
    offsets = deltas + seg * 2

    def u16(position: int) -> int:
        return struct.unpack(">H", data[position:position + 2])[0]

    for s in range(seg):
        if code <= u16(ends + s * 2):
            start = u16(starts + s * 2)
            if code < start:
                return 0
            delta = u16(deltas + s * 2)
            relative = u16(offsets + s * 2)
            if relative == 0:
                return (code + delta) & 0xFFFF
            glyph = u16(offsets + s * 2 + relative + (code - start) * 2)
            return (glyph + delta) & 0xFFFF if glyph else 0
    return 0


def name_record(data: bytes, wanted: int) -> str:
    base = tables(data)["name"][0]
    count, strings = struct.unpack(">HH", data[base + 2:base + 6])
    for i in range(count):
        platform, _, _, name_id, length, offset = struct.unpack(
            ">HHHHHH", data[base + 6 + i * 12:base + 18 + i * 12])
        if name_id == wanted and platform == 3:
            start = base + strings + offset
            return data[start:start + length].decode("utf-16-be")
    return ""


# --- Main ----------------------------------------------------------------------------------

def main() -> int:
    for stream in (sys.stdout, sys.stderr):  # Windows consoles often default to cp1250
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--force", action="store_true", help="download again even if the file exists")
    parser.add_argument("--check", action="store_true", help="do not download, only verify")
    args = parser.parse_args()

    licenses = FONT_DIR / "Licenses"
    licenses.mkdir(parents=True, exist_ok=True)
    report, failed = [], 0
    print(f"{'Czcionka':<34}{'Rozmiar':>10}  Polskie znaki")
    for family, folder, files in FONTS:
        license_path = licenses / f"{folder}-OFL.txt"
        if not args.check and (args.force or not license_path.exists()):
            try:
                license_path.write_bytes(download(f"{BASE}{folder}/OFL.txt"))
            except Exception as error:  # noqa: BLE001 - reported below, never fatal
                print(f"  ! licencja {family}: {error}")
        for remote, local in files:
            path = FONT_DIR / local
            entry = {"family": family, "file": local, "ok": False}
            report.append(entry)
            try:
                if not args.check and (args.force or not path.exists()):
                    path.write_bytes(download(BASE + folder + "/" + urllib.parse.quote(remote)))
                data = path.read_bytes()
                missing = [c for c in POLISH if not glyph_index(data, ord(c))]
                entry.update({
                    "ok": not missing,
                    "bytes": len(data),
                    "familyName": name_record(data, 16) or name_record(data, 1),
                    "postScriptName": name_record(data, 6),
                    "missingPolish": "".join(missing),
                    "missingPunctuation": "".join(c for c in EXTRA if not glyph_index(data, ord(c))),
                })
                if missing:
                    path.unlink()
                    status = "BRAK: " + "".join(missing) + " (plik usunięty)"
                else:
                    status = "OK  " + POLISH[:9]
                print(f"{local:<34}{len(data) // 1024:>7} KB  {status}")
            except Exception as error:  # noqa: BLE001 - one bad font must not stop the rest
                entry["error"] = str(error)
                print(f"{local:<34}{'-':>10}  BŁĄD: {error}")
            failed += not entry["ok"]
    (FONT_DIR / "fonts_report.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"\nGotowe: {len(report) - failed}/{len(report)} plików z pełnym zestawem polskich znaków.")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
