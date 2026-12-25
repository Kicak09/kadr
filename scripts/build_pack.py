#!/usr/bin/env python3
"""Build the pack "Analog" (Packs/analog.kadrpack) for Kadr.

    python scripts/build_pack.py <folder with fonts> <saved CC0 search answer from Freesound>

Needs ffmpeg with libx264, numpy and Pillow. Colour tables and light effects are computed here, fonts are
OFL fonts from github.com/google/fonts, loops are CC0 recordings from Freesound.
A .kadrpack is a ZIP without compression: pack.json, luts/, fonts/, effects/, sounds/.
"""
from __future__ import annotations

import concurrent.futures
import json
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

import numpy as np
from PIL import Image

import fetch_cc0_audio as audio

ROOT = Path(__file__).resolve().parent.parent
FPS, SECONDS = 30, 8
WIDTH, HEIGHT = 960, 540  # light is soft; ffmpeg enlarges it to 1080p


# MARK: Colour tables

def smooth(low: float, high: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def film(rgb: np.ndarray, contrast=0.0, lift=(0, 0, 0), top=(1, 1, 1), shadows=(0, 0, 0), lights=(0, 0, 0), saturation=1.0,
         greens=0.0, blues=0.0, mono=None) -> np.ndarray:
    """Display values in, display values out. Skin (orange hues) is left alone by the hue shifts."""
    x = rgb.copy()
    luma = x @ np.array([0.2126, 0.7152, 0.0722])
    if mono is not None:
        x = np.repeat((x @ np.array(mono))[:, None], 3, axis=1)
    else:
        green = np.clip(x[:, 1] - np.maximum(x[:, 0], x[:, 2]), 0, 1)
        blue = np.clip(x[:, 2] - np.maximum(x[:, 0], x[:, 1]), 0, 1)
        x[:, 0] += green * greens * 0.6      # greens towards olive
        x[:, 1] -= green * greens * 0.25
        x[:, 1] += blue * blues * 0.7        # blues towards teal
        x[:, 2] -= blue * blues * 0.2
        grey = (x @ np.array([0.2126, 0.7152, 0.0722]))[:, None]
        x = grey + (x - grey) * saturation
    x = np.clip(x, 0, 1)
    curve = x * x * (3 - 2 * x)
    x = x + (curve - x) * contrast
    dark, bright = (1 - smooth(0.0, 0.55, luma))[:, None], smooth(0.45, 1.0, luma)[:, None]
    x = x + dark * np.array(shadows) + bright * np.array(lights)
    low, high = np.array(lift), np.array(top)
    return np.clip(low + x * (high - low), 0, 1)


LUTS = {
    "portrait": dict(contrast=0.25, lift=(0.03, 0.025, 0.02), top=(1, 0.985, 0.95), shadows=(0.0, 0.004, 0.012), lights=(0.02, 0.008, -0.02), saturation=0.92, greens=0.5, blues=0.25),
    "street": dict(contrast=0.45, lift=(0.015, 0.03, 0.025), top=(0.99, 0.99, 0.94), shadows=(-0.012, 0.012, 0.006), lights=(0.012, 0.012, -0.018), saturation=0.95, greens=0.35, blues=0.45),
    "slide": dict(contrast=0.75, lift=(0, 0, 0.008), top=(1, 0.995, 0.985), shadows=(-0.008, -0.004, 0.014), lights=(0.012, 0.004, -0.008), saturation=1.18, greens=0.15, blues=0.12),
    "faded": dict(contrast=0.05, lift=(0.10, 0.09, 0.095), top=(0.95, 0.93, 0.88), shadows=(0.012, 0, 0.016), lights=(0.012, 0.004, -0.016), saturation=0.72, greens=0.55, blues=0.4),
    "teal": dict(contrast=0.5, lift=(0.005, 0.02, 0.028), top=(1, 0.975, 0.93), shadows=(-0.035, 0.01, 0.028), lights=(0.04, 0.012, -0.035), saturation=0.95, greens=0.45, blues=0.7),
    "honey": dict(contrast=0.3, lift=(0.035, 0.022, 0.01), top=(1, 0.97, 0.87), shadows=(0.022, 0.006, -0.012), lights=(0.03, 0.012, -0.045), saturation=0.96, greens=0.75, blues=0.35),
    "moss": dict(contrast=0.3, lift=(0.02, 0.035, 0.025), top=(0.97, 0.97, 0.90), shadows=(-0.015, 0.014, -0.004), lights=(0.012, 0.01, -0.02), saturation=0.78, greens=0.85, blues=0.6),
    "dusk": dict(contrast=0.35, lift=(0.012, 0.015, 0.045), top=(0.96, 0.95, 0.98), shadows=(-0.012, -0.004, 0.035), lights=(0.03, 0.002, -0.004), saturation=0.86, greens=0.4, blues=0.1),
    "rose": dict(contrast=0.3, lift=(0.04, 0.015, 0.045), top=(1, 0.96, 0.97), shadows=(0.012, -0.012, 0.028), lights=(0.03, -0.004, 0.012), saturation=1.02, greens=0.2, blues=0.15),
    "instant": dict(contrast=0.12, lift=(0.055, 0.07, 0.075), top=(0.98, 0.96, 0.86), shadows=(-0.01, 0.012, 0.022), lights=(0.022, 0.018, -0.03), saturation=0.86, greens=0.4, blues=0.55),
    "silver": dict(contrast=0.75, lift=(0.012, 0.012, 0.014), top=(0.99, 0.985, 0.975), mono=(0.38, 0.52, 0.10)),
    "ash": dict(contrast=0.12, lift=(0.07, 0.068, 0.066), top=(0.93, 0.92, 0.90), mono=(0.30, 0.59, 0.11)),
}

LOOKS = [
    ("portrait", "Portret 160", dict(grain=0.16, halation=0.16)), ("street", "Ulica 400", dict(grain=0.30, halation=0.20, vignette=0.10)),
    ("slide", "Slajd", dict(grain=0.08)), ("faded", "Wyblakłe wakacje", dict(grain=0.26, bloom=0.18)),
    ("teal", "Kinowy turkus", dict(grain=0.12, vignette=0.14, halation=0.12)), ("honey", "Miód", dict(grain=0.18, bloom=0.22, halation=0.16)),
    ("moss", "Mech", dict(grain=0.20, vignette=0.12)), ("dusk", "Zmierzch", dict(grain=0.22, halation=0.26, vignette=0.16)),
    ("rose", "Neon i róż", dict(grain=0.14, bloom=0.28, halation=0.30)), ("instant", "Zdjęcie natychmiastowe", dict(grain=0.20, bloom=0.16, vignette=0.22)),
    ("silver", "Srebro", dict(grain=0.32, vignette=0.16, grainChroma=0.0)), ("ash", "Popiół", dict(grain=0.28, bloom=0.14, grainChroma=0.0)),
]


def table(name: str, size: int = 25) -> str:
    axis = np.linspace(0, 1, size)
    blue, green, red = np.meshgrid(axis, axis, axis, indexing="ij")  # red changes fastest
    values = film(np.stack([red.ravel(), green.ravel(), blue.ravel()], axis=1), **LUTS[name])
    return f'TITLE "{name}"\nLUT_3D_SIZE {size}\n' + "\n".join("%.5f %.5f %.5f" % tuple(v) for v in values) + "\n"


# MARK: Light effects. Every movement has a whole number of turns, so the end meets the start.

Y, X = np.mgrid[0:HEIGHT, 0:WIDTH].astype(np.float32)
X, Y = X / WIDTH, Y / HEIGHT


def blob(x, y, rx, ry, power=1.0):
    return np.exp(-(((X - x) / rx) ** 2 + ((Y - y) / ry) ** 2) * power)


def wave(t, turns, phase=0.0):
    return np.sin(2 * np.pi * (t * turns + phase))


def leak(colors, side):
    def frame(t, _):
        image = np.zeros((HEIGHT, WIDTH, 3), np.float32)
        for i, color in enumerate(colors):
            phase = i * 0.37
            x = (side + (0.10 + 0.13 * wave(t, 1, phase)) * (1 if side < 0.5 else -1))
            y = 0.5 + 0.38 * wave(t, 1, phase * 1.7)
            power = 0.42 + 0.30 * wave(t, 2, phase) + 0.12 * wave(t, 5, phase * 3)
            image += (blob(x, y, 0.16 + 0.07 * i, 0.55 + 0.1 * i) * max(power, 0))[..., None] * np.array(color, np.float32)
        return image
    return frame


def sweep(t, _):
    image = np.zeros((HEIGHT, WIDTH, 3), np.float32)
    tilt = X + (Y - 0.5) * 0.35
    for i, color in enumerate([(1, 0.35, 0.08), (1, 0.62, 0.25), (1, 0.18, 0.12)]):
        center = -0.6 + 2.2 * t + i * 0.10
        width = 0.16 + 0.05 * i
        image += (np.exp(-((tilt - center) / width) ** 2) * (0.85 - 0.18 * i))[..., None] * np.array(color, np.float32)
    return image


def prism(t, _):
    tilt = X * 0.9 + Y * 0.5 + 0.10 * wave(t, 1)
    image = np.stack([np.exp(-((tilt - 0.62 - shift) / 0.055) ** 2) + 0.5 * np.exp(-((tilt - 1.02 - shift * 1.6) / 0.08) ** 2)
                      for shift in (0.0, 0.045, 0.09)], axis=2)
    fade = 0.45 + 0.22 * wave(t, 1, 0.2)
    return (image * fade * (0.35 + 0.65 * blob(0.55 + 0.1 * wave(t, 1), 0.45, 0.5, 0.7))[..., None]).astype(np.float32)


def discs(count, colors, low, high, edge, strength, seed):
    random = np.random.default_rng(seed)
    items = [(random.random(), random.random(), random.uniform(low, high), colors[random.integers(len(colors))], random.random(), random.uniform(0.4, 1)) for _ in range(count)]

    def frame(t, _):
        image = np.zeros((HEIGHT, WIDTH, 3), np.float32)
        for x, y, radius, color, phase, power in items:
            cx, cy = x + 0.035 * wave(t, 1, phase), y + 0.03 * wave(t, 1, phase + 0.3)
            distance = np.sqrt(((X - cx) * WIDTH / HEIGHT) ** 2 + (Y - cy) ** 2)
            disc = np.clip((radius - distance) / (radius * edge), 0, 1)
            ring = 0.7 + 0.3 * np.clip(distance / radius, 0, 1) ** 4
            image += (disc * ring * power * strength * (0.6 + 0.4 * wave(t, 1 + int(phase * 2), phase)))[..., None] * np.array(color, np.float32)
        return image
    return frame


def stamp(image, x, y, radius, value, stretch=1.0, angle=0.0):
    reach = int(radius * max(stretch, 1) * 2.5) + 2
    x0, x1, y0, y1 = max(0, int(x) - reach), min(WIDTH, int(x) + reach + 1), max(0, int(y) - reach), min(HEIGHT, int(y) + reach + 1)
    if x0 >= x1 or y0 >= y1:
        return
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    dx, dy = xx - x, yy - y
    u, v = dx * np.cos(angle) + dy * np.sin(angle), -dx * np.sin(angle) + dy * np.cos(angle)
    image[y0:y1, x0:x1] += (value * np.exp(-((u / (radius * stretch)) ** 2 + (v / radius) ** 2)))[..., None]


def dust(t, index):
    random = np.random.default_rng(9000 + index // 2)  # new dirt on every second frame, like 16 mm film
    image = np.zeros((HEIGHT, WIDTH, 3), np.float32)
    for _ in range(random.poisson(16)):
        stamp(image, random.random() * WIDTH, random.random() * HEIGHT, random.uniform(0.9, 3.0), random.uniform(0.5, 1.1), random.uniform(1, 3), random.random() * 3.14)
    for _ in range(random.poisson(0.6)):  # hairs
        x, y, angle = random.random() * WIDTH, random.random() * HEIGHT, random.random() * 6.28
        bend = random.uniform(-0.09, 0.09)
        for _ in range(int(random.uniform(25, 60))):
            stamp(image, x, y, 1.0, 0.5)
            x, y, angle = x + 1.6 * np.cos(angle), y + 1.6 * np.sin(angle), angle + bend
    for lane in range(3):  # scratches that wander slowly
        gate = np.random.default_rng(500 + lane * 40 + index // 9).random()
        if gate > 0.62:
            x = (0.2 + 0.3 * lane) * WIDTH + 14 * wave(t, 2, lane * 0.3) + random.uniform(-0.8, 0.8)
            image += (np.exp(-((X * WIDTH - x) / 0.7) ** 2) * random.uniform(0.2, 0.5))[..., None]
    return image


def particles(count, color, rise, seed, size=(0.8, 2.6)):
    random = np.random.default_rng(seed)
    items = [(random.random(), random.random(), random.uniform(*size), random.integers(1, 3), random.random(), random.uniform(0.3, 1)) for _ in range(count)]

    def frame(t, _):
        image = np.zeros((HEIGHT, WIDTH, 3), np.float32)
        for x, y, radius, turns, phase, power in items:
            height = (y + rise * turns * t) % 1.0
            glow = power * (0.55 + 0.45 * wave(t, 2 + turns, phase)) * min(1, height * 8, (1 - height) * 8)
            stamp(image, (x + 0.02 * wave(t, turns, phase)) * WIDTH, height * HEIGHT, radius, 1.8 * max(glow, 0))
        return image * np.array(color, np.float32)
    return frame


EFFECTS = [
    ("leak_amber", "Prześwietlenie bursztyn", leak([(1, 0.42, 0.06), (1, 0.2, 0.05), (0.95, 0.65, 0.3)], 0.0), 8),
    ("leak_rose", "Prześwietlenie róż", leak([(1, 0.18, 0.28), (0.85, 0.12, 0.55), (1, 0.45, 0.3)], 1.0), 8),
    ("sweep", "Błysk na przejście", sweep, 1.2),
    ("prism", "Pryzmat", prism, 8),
    ("bokeh_warm", "Ciepły bokeh", discs(16, [(1, 0.6, 0.22), (1, 0.78, 0.45), (0.95, 0.4, 0.15)], 0.05, 0.13, 0.18, 0.80, 3), 8),
    ("bokeh_city", "Światła miasta", discs(20, [(0.25, 0.55, 1), (1, 0.3, 0.5), (1, 0.75, 0.4)], 0.035, 0.09, 0.14, 0.85, 8), 8),
    ("dust", "Kurz i rysy", dust, 8),
    ("gold", "Złote drobiny", particles(90, (1, 0.66, 0.24), -1, 21, (1.4, 4.6)), 8),
    ("snow", "Śnieg", particles(170, (0.95, 0.97, 1), 1, 33, (1.6, 5.0)), 8),
]


def effect(item, folder: Path) -> dict:
    name, title, draw, seconds = item
    frames = int(seconds * FPS)
    video, picture = folder / f"{name}.mp4", folder / f"{name}.jpg"
    encoder = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{WIDTH}x{HEIGHT}", "-r", str(FPS), "-i", "-",
                                "-vf", "scale=1920:1080:flags=bicubic:out_color_matrix=bt709", "-c:v", "libx264", "-threads", "2", "-preset", "medium", "-crf", "21",
                                "-pix_fmt", "yuv420p", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-tag:v", "avc1",
                                "-movflags", "+faststart", str(video)], stdin=subprocess.PIPE)
    noise = np.random.default_rng(1).uniform(-0.5, 0.5, (HEIGHT, WIDTH, 3)).astype(np.float32)  # against banding
    for index in range(frames):
        image = np.clip(draw(index / frames, index), 0, 1) * 255
        lit = np.where(image > 0.6, image + noise, 0)
        data = np.clip(lit + 0.5, 0, 255).astype(np.uint8)
        encoder.stdin.write(data.tobytes())
        if index == frames // 2:
            Image.fromarray(data).resize((480, 270)).save(picture, quality=85)
    encoder.stdin.close()
    if encoder.wait():
        raise RuntimeError(name)
    return {"id": name, "name": title, "file": f"effects/{name}.mp4", "picture": f"effects/{name}.jpg"}


# MARK: Fonts, loops, styles

FONTS = [("BebasNeue-Regular", "Bebas Neue", "sans"), ("Anton-Regular", "Anton", "sans"), ("Staatliches-Regular", "Staatliches", "sans"),
         ("PoiretOne-Regular", "Poiret One", "sans"), ("DMSerifDisplay-Regular", "DM Serif Display", "serif"), ("AbrilFatface-Regular", "Abril Fatface", "serif"),
         ("YesevaOne-Regular", "Yeseva One", "serif"), ("Limelight-Regular", "Limelight", "serif"), ("Lobster-Regular", "Lobster", "handwritten"),
         ("PatrickHand-Regular", "Patrick Hand", "handwritten"), ("AmaticSC-Bold", "Amatic SC", "handwritten"), ("MarckScript-Regular", "Marck Script", "handwritten"),
         ("BadScript-Regular", "Bad Script", "handwritten"), ("CourierPrime-Regular", "Courier Prime", "mono")]

SOUNDS = [(629155, "lofi_99", "Lo-fi 99 BPM", "Skupienie"), (629157, "lofi_space", "Lo-fi w przestrzeni", "Spokój"),
          (629176, "lofi_vinyl", "Winylowe pianino", "Ciepło i nostalgia"), (629152, "lofi_dusty", "Zakurzone lo-fi", "Ciepło i nostalgia"),
          (629165, "lofi_organ_88", "Organy 88 BPM", "Skupienie")]


def styles() -> list[dict]:
    colors = {name: film_look for name, _, film_look in LOOKS}
    names = {name: title for name, title, _ in LOOKS}

    def look(name):
        return {**colors[name], "lutFileName": f"luts/{name}.cube", "lutMix": 1}

    white, cream, amber = ({"red": r, "green": g, "blue": b, "alpha": 1} for r, g, b in [(0.97, 0.97, 0.96), (0.96, 0.92, 0.85), (0.93, 0.70, 0.36)])
    return [
        {"base": "nostalgia35", "id": "diary", "name": "Analogowy dziennik", "summary": f"Kolor {names['portrait']}, pismo odręczne i spokojne przejścia.",
         "look": look("portrait"), "musicSound": "dusty_rhodes",
         "captionStyle": {"fontID": "Courier Prime", "accentFontID": "Marck Script", "weight": 400, "size": 0.052, "textColor": cream, "accentColor": amber, "animation": "typewriterSoft"},
         "titleStyle": {"fontID": "Marck Script", "accentFontID": "Courier Prime", "weight": 400, "size": 0.12, "textColor": cream, "animation": "fadeLift"}},
        {"base": "productivity", "id": "poster", "name": "Plakat", "summary": f"Wielkie litery, kolor {names['slide']}, mocne cięcia.",
         "look": look("slide"), "musicSound": "jazz_band",
         "captionStyle": {"fontID": "Bebas Neue", "accentFontID": "Lobster", "weight": 400, "size": 0.092, "tracking": 0.02, "lineSpacing": 0.98, "maxWordsPerCue": 4, "textColor": white, "accentColor": amber, "animation": "activeWordGlow", "emphasis": "activeWord"},
         "titleStyle": {"fontID": "Anton", "accentFontID": "Lobster", "weight": 400, "size": 0.15, "tracking": 0, "lineSpacing": 1.0, "textColor": white, "animation": "baselineReveal"}},
        {"base": "essay", "id": "noir_jazz", "name": "Nocny klub", "summary": f"Kolor {names['silver']}, ozdobny szeryf i jazz.",
         "look": look("silver"), "musicSound": "noir",
         "captionStyle": {"fontID": "DM Serif Display", "accentFontID": "DM Serif Display", "weight": 400, "size": 0.058, "textColor": white, "accentColor": amber, "animation": "fadeLift"},
         "titleStyle": {"fontID": "Limelight", "accentFontID": "DM Serif Display", "weight": 400, "size": 0.09, "textColor": white, "animation": "trackingCollapse"}},
    ]


def main() -> int:
    fonts, search = Path(sys.argv[1]), json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))
    known = {sound["id"]: sound for sound in search}
    with tempfile.TemporaryDirectory() as temporary:
        folder = Path(temporary)
        for name in ("luts", "effects", "sounds", "fonts"):
            (folder / name).mkdir()
        for name in LUTS:
            (folder / "luts" / f"{name}.cube").write_text(table(name))
        for file, _, _ in FONTS:
            (folder / "fonts" / f"{file}.ttf").write_bytes((fonts / f"{file}.ttf").read_bytes())
            (folder / "fonts" / f"{file}.OFL.txt").write_bytes((fonts / f"{file}.OFL.txt").read_bytes())
        audio.CACHE.mkdir(parents=True, exist_ok=True)

        def loop(row):
            number, name, title, mood = row
            audio.download(known[number])
            audio.build("music", known[number], folder / "sounds" / f"{name}.m4a")
            return {"file": f"sounds/{name}.m4a", "title": title, "kind": "music", "category": "Lo-fi", "mood": mood, "license": "CC0-1.0",
                    "author": known[number]["username"], "source": f"https://freesound.org/s/{number}/"}

        with concurrent.futures.ThreadPoolExecutor(4) as pool:
            made = pool.map(lambda item: effect(item, folder / "effects"), EFFECTS)
            loops = pool.map(loop, SOUNDS)
            pack = {"id": "analog", "name": "Analog", "version": 1, "about": "Kolory filmu fotograficznego, światło, kurz i czcionki z plakatów.",
                    "looks": [{"id": n, "name": t, "look": {**v, "lutFileName": f"luts/{n}.cube", "lutMix": 1}} for n, t, v in LOOKS],
                    "styles": styles(), "fonts": [{"file": f"fonts/{f}.ttf", "name": n, "category": c} for f, n, c in FONTS],
                    "effects": list(made), "sounds": list(loops)}
        (folder / "pack.json").write_text(json.dumps(pack, ensure_ascii=False, indent=1), encoding="utf-8")
        target = ROOT / "Packs" / "analog.kadrpack"
        target.parent.mkdir(exist_ok=True)
        with zipfile.ZipFile(target, "w", zipfile.ZIP_STORED) as archive:
            for file in sorted(folder.rglob("*")):
                if file.is_file():
                    archive.write(file, file.relative_to(folder).as_posix())
        print(f"{target}: {target.stat().st_size / 1e6:.1f} MB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
