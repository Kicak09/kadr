#!/usr/bin/env python3
"""Build the packs of Kadr (Packs/*.kadrpack): "Analog" and the themes in pack_themes.py.

    python scripts/build_pack.py <folder with fonts> <saved CC0 search answer from Freesound> [analog nauka ...]

Needs ffmpeg with libx264, numpy, Pillow, imagequant, and node with Playwright for the drawings. Colour tables and light effects are computed here, fonts are
OFL fonts from github.com/google/fonts, loops are CC0 recordings from Freesound.
A .kadrpack is a ZIP without compression: pack.json, luts/, fonts/, effects/, graphics/, sounds/.
"""
from __future__ import annotations

import importlib
import json
import math
import os
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

import fetch_cc0_audio as audio
from graphics import kit
from pack_themes import GOLD, ORANGE, THEMES, YELLOW, rgba, text
from pack_themes_more import FIRST_TEMPLATES, MORE, details, fine_marks, line_arrow, template

ALL = {**THEMES, **MORE}

ROOT = Path(__file__).resolve().parent.parent
FPS, SECONDS = 30, 8
WIDTH, HEIGHT = 960, 540  # light is soft; ffmpeg enlarges it to 1080p


# MARK: Colour tables

# Titles without a movement of their own get one that suits the kind of text.
CALM = ("lower", "lower_box", "list", "pointer", "signed", "quote", "wish", "date", "source", "evening", "merry", "careful", "chapter", "wine")
WRITTEN = ("note", "marker", "side", "command", "shortcut", "pencil")
RISING = ("name", "role", "name_plate", "tag", "part", "term", "episode", "band", "song", "guide", "orange", "tape", "red_label", "green_label", "place", "diner", "postcard")
LOOPS = {"comic": "wiggle", "free": "pulse", "tilt": "wiggle", "neon_sign": "blink", "neon": "pulse", "swing": "sway"}


def moving(title) -> dict:
    style = title[3]
    if style.get("animation") != "fadeLift" or title[0] in CALM: return style
    kind = "typewriterSoft" if title[0] in WRITTEN else "baselineReveal" if title[0] in RISING else "popWord"
    return {**style, "animation": kind}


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


def table(name: str, recipe: dict, size: int = 25) -> str:
    axis = np.linspace(0, 1, size)
    blue, green, red = np.meshgrid(axis, axis, axis, indexing="ij")  # red changes fastest
    values = film(np.stack([red.ravel(), green.ravel(), blue.ravel()], axis=1), **recipe)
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


def tone(value, seed):
    """Slow clouds made of waves with whole numbers of turns."""
    random = np.random.default_rng(seed)
    waves = [(random.uniform(-5, 5), random.uniform(-4, 4), int(random.integers(1, 3)) * random.choice([-1, 1]), random.random()) for _ in range(value)]
    return lambda t: sum(np.sin(2 * np.pi * (X * a + Y * b + t * c + p)) / (1 + 0.35 * abs(a) + 0.35 * abs(b)) for a, b, c, p in waves) / value


def smoke(t, _, clouds=tone(14, 5)):
    body = np.clip(clouds(t) * 2.6 + 0.55, 0, 1) ** 1.6 * (0.35 + 0.65 * Y)
    return (body * 0.62)[..., None] * np.array((0.86, 0.90, 1), np.float32)


def god_rays(t, _):
    angle = np.arctan2(Y + 0.25, (X - 0.12) * WIDTH / HEIGHT)
    beams = sum(np.sin(angle * k + 2 * np.pi * (t * turn) + k) for k, turn in ((17, 1), (29, -1), (41, 1), (9, -1))) / 4
    distance = np.sqrt(((X - 0.12) * WIDTH / HEIGHT) ** 2 + (Y + 0.25) ** 2)
    light = np.clip(beams * 1.3 + 0.25, 0, 1) * np.exp(-distance * 0.95) * 1.25
    return light[..., None] * np.array((1, 0.86, 0.62), np.float32)


def candle_glow(t, _):
    flicker = 0.72 + 0.07 * wave(t, 5) + 0.05 * wave(t, 11, 0.3) + 0.04 * wave(t, 19, 0.6) + 0.06 * wave(t, 2, 0.1)
    return ((blob(0.18, 1.05, 0.30, 0.55) + 0.85 * blob(0.86, 1.08, 0.26, 0.48)) * flicker * 0.7)[..., None] * np.array((1, 0.56, 0.18), np.float32)


def soft_light(t, _):
    return ((blob(0.05 + 0.06 * wave(t, 1), 0.1, 0.42, 0.7) * (0.36 + 0.05 * wave(t, 2))))[..., None] * np.array((1, 0.95, 0.86), np.float32)


def frost_glow(t, _):
    edge = np.clip(np.maximum(np.abs(X - 0.5), np.abs(Y - 0.5)) * 2 - 0.45, 0, 1) ** 1.3
    return (edge * 1.5 * (0.62 + 0.06 * wave(t, 1)) * (0.8 + 0.5 * FROST(t)))[..., None] * np.array((0.62, 0.82, 1), np.float32)


FROST = tone(18, 12)


def flash(t, _):
    power = np.exp(-((t - 0.45) / 0.13) ** 2)
    return np.full((HEIGHT, WIDTH, 3), 1, np.float32) * power * (0.8 + 0.3 * blob(0.5, 0.5, 0.6, 0.7))[..., None] * np.array((1, 0.98, 0.94), np.float32)


def sparks(t, _):
    image = np.zeros((HEIGHT, WIDTH, 3), np.float32)
    random = np.random.default_rng(77)
    for _ in range(420):
        born, life = random.random(), random.uniform(0.09, 0.22)
        angle, speed = random.uniform(-2.6, -0.5), random.uniform(0.7, 2.6)
        age = ((t - born) % 1.0) / life
        if age >= 1: continue
        for back in range(7):  # a short tail
            a = max(age - back * 0.022, 0)
            x, y = 0.16 + speed * np.cos(angle) * a * 0.55, 0.92 + (speed * np.sin(angle) * a + 1.1 * a * a) * 0.62
            stamp(image, x * WIDTH, y * HEIGHT, 3.4 - back * 0.32, (1 - age) * (2.4 - back * 0.3))
    return image * np.array((1, 0.62, 0.22), np.float32) + (blob(0.16, 0.94, 0.12, 0.2) * (0.5 + 0.12 * wave(t, 23) + 0.1 * wave(t, 37)))[..., None] * np.array((1, 0.5, 0.15), np.float32)


def neon_grid(t, _):
    depth = np.clip(Y - 0.52, 1e-3, 1)
    rows = np.abs(((0.16 / depth + t * 6) % 1) - 0.5) * 2
    columns = np.abs((((X - 0.5) / depth * 1.6) % 1) - 0.5) * 2
    lines = np.exp(-((1 - rows) / 0.07) ** 2) + np.exp(-((1 - columns) / 0.05) ** 2)
    floor = np.where(Y > 0.52, np.clip(lines, 0, 1) * np.clip(depth * 4, 0, 1), 0) * 0.75
    horizon = np.exp(-((Y - 0.52) / 0.03) ** 2) * (0.55 + 0.08 * wave(t, 2))
    return floor[..., None] * np.array((0.30, 0.55, 1), np.float32) + horizon[..., None] * np.array((0.8, 0.25, 1), np.float32)


def light_sweep(t, _):
    place = -0.4 + 1.9 * ((t * 2) % 1)
    band = np.exp(-((X + Y * 0.35 - place) / 0.07) ** 2) * 0.55 + np.exp(-((X + Y * 0.35 - place + 0.14) / 0.02) ** 2) * 0.3
    return band[..., None] * np.array((1, 0.97, 0.92), np.float32)


def vhs(t, frame):
    random = np.random.default_rng(int(t * 200) + 1)
    lines = (np.sin(Y * HEIGHT * math.pi / 2) * 0.5 + 0.5) * 0.045
    noise = random.random((HEIGHT, WIDTH), np.float32) * 0.07
    bar = np.exp(-(((Y - (t * 3) % 1.2 + 0.1) / 0.035) ** 2)) * random.random((HEIGHT, 1), np.float32) * 0.45
    return (lines + noise + bar)[..., None] * np.array((0.9, 0.95, 1), np.float32)


RAIN = [(r.random(), r.random(), r.uniform(0.035, 0.085), int(r.integers(5, 9)), r.uniform(0.25, 0.8)) for r in [np.random.default_rng(8)] for _ in range(240)]


def rain(t, _):
    image = Image.new("F", (WIDTH, HEIGHT), 0)
    pen = ImageDraw.Draw(image)
    for x, y, length, turns, power in RAIN:
        top = (y + t * turns) % 1.15 - 0.1
        left = (x - 0.06 * top) * WIDTH
        pen.line((left, top * HEIGHT, left - 0.05 * length * HEIGHT, (top + length) * HEIGHT), fill=power, width=1 + (power > 0.6))
    return np.asarray(image)[..., None] * np.array((0.72, 0.82, 0.95), np.float32) * 0.75


def fairy_lights(t, _):
    image = np.zeros((HEIGHT, WIDTH, 3), np.float32)
    colors = [(1, 0.72, 0.32), (1, 0.55, 0.2), (1, 0.82, 0.5)]
    for row in range(3):
        for i in range(15):
            x = (i + 0.5 * (row % 2)) / 14.5
            y = 0.09 + row * 0.12 + 0.05 * np.sin(x * 9 + row * 2)
            power = 0.75 + 0.25 * wave(t, 1 + (i * 7 + row) % 3, i * 0.37 + row * 0.2)
            image += ((blob(x, y, 0.009, 0.016) * 1.3 + blob(x, y, 0.034, 0.06) * 0.45) * power)[..., None] * np.array(colors[(i + row) % 3], np.float32)
    return image


MORE_EFFECTS = {name: (name, *rest) for name, *rest in [
    ("flash", "Biały błysk", flash, 0.8), ("soft_light", "Miękkie światło z boku", soft_light, 8), ("sparks", "Iskry", sparks, 8), ("smoke", "Dym i mgła", smoke, 8),
    ("neon_grid", "Neonowa siatka", neon_grid, 8), ("light_sweep", "Przebłysk", light_sweep, 6), ("vhs", "Stara taśma wideo", vhs, 6), ("rain", "Deszcz", rain, 6),
    ("god_rays", "Smugi światła", god_rays, 8), ("candle_glow", "Blask ognia", candle_glow, 8), ("dust_gold", "Złoty pył", particles(190, (1.6, 1.2, 0.62), -1, 40, (1.6, 5.0)), 8),
    ("snow_soft", "Miękki śnieg", particles(210, (0.95, 0.97, 1), 1, 51, (1.4, 6.0)), 8), ("fairy_lights", "Lampki", fairy_lights, 8), ("frost_glow", "Mroźna ramka", frost_glow, 8)]}


def effect(item, folder: Path) -> dict:
    name, title, draw, seconds = item
    frames = int(seconds * FPS)
    video, picture = folder / f"{name}.mp4", folder / f"{name}.jpg"
    # Effects that are already drawn, for faster rebuilding: KADR_EFFECTS=<folder>
    ready = Path(os.environ.get("KADR_EFFECTS", "-"))
    if (ready / picture.name).is_file():
        video.write_bytes((ready / video.name).read_bytes())
        picture.write_bytes((ready / picture.name).read_bytes())
        return {"id": name, "name": title, "file": f"effects/{name}.mp4", "picture": f"effects/{name}.jpg"}
    encoder = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{WIDTH}x{HEIGHT}", "-r", str(FPS), "-i", "-",
                                "-vf", "scale=1920:1080:flags=bicubic:out_color_matrix=bt709", "-c:v", "libx264", "-threads", "2", "-preset", "medium", "-crf", "33" if name == "vhs" else "21",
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


# Group in the list of all graphics, by the first word of the name
GROUPS = {"arrows": "arrow link underline double divider route", "marks": "circle ring corners frame brace split spotlight rays burst marker", "numbers": "number check cross versus warning star stamp",
          "labels": "callout strip plate bubble quote tape hazard", "time": "progress loading", "paper": "sheet sticky paper card photo map", "screens": "battery toggle window cursor tile network on",
          "objects": "gear ruler book compass", "music": "vinyl cassette note wave microphone film stripes sunburst", "nature": "sun tree mountains branch fir snowflake", "travel": "pin", "holidays": "candle garland bauble gift arch"}


def draw(name: str, graphics: list, folder: Path, font: Path) -> list[dict]:
    """The older drawings of a pack and those of scripts/graphics/<pack>.py"""
    file = ROOT / "scripts/graphics" / f"{name}.py"
    drawings = list(importlib.import_module(f"graphics.{name}").GRAPHICS) if file.exists() else []
    taken = {drawing.id for drawing in drawings}
    entries = [drawing.entry() for drawing in drawings]
    for key, title, picture in graphics:
        assert key not in taken, f"{name}: {key} twice"
        more = details(key)
        category = next((group for group, words in GROUPS.items() if key.removeprefix("fine_").split("_")[0] in words.split()), None)
        assert category, key
        options = picture.options if isinstance(picture, kit.Moving) else {}
        drawing = kit.Drawing(key, title, category, picture if options else (lambda t, picture=picture: picture), options.get("play"), options.get("length", 0), options.get("rest", 0), options.get("ways"), more.pop("tags", []), more)
        drawings.append(drawing)
        # The turning of the whole picture gives way to that of the object.
        entry = {**drawing.entry(), "isColorful": more.get("isColorful", False)}
        if options and entry["animation"]["loop"] in ("spin", "pulse", "heartbeat", "blink", "sway", "progress"): entry["animation"] = {**entry["animation"], "loop": "none", **({"entrance": "pop"} if entry["animation"]["entrance"] == "none" else {})}
        entries.append(entry)
    kit.write(kit.pictures(kit.with_forms(drawings), font), folder)
    return entries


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


# Fonts and colours of the texts that every theme has: name with role, list, pointer, quote with its author
ADDED = {
    "nauka": ("League Spartan", 700, "Poppins SemiBold", YELLOW), "warsztat": ("Barlow Condensed Bold", 400, "Oswald", ORANGE), "swiatlo": ("DM Serif Display", 400, "Cinzel", GOLD),
    "zima": ("Cinzel", 700, "Righteous", "#F2C879"), "technologia": ("League Spartan", 700, "Poppins SemiBold", "#5BE7FF"), "rozmowa": ("League Spartan", 700, "Poppins SemiBold", "#FFC928"),
    "retro": ("Abril Fatface", 400, "Righteous", "#E2A63B"), "miniatury": ("Montserrat", 800, "Montserrat", YELLOW), "podroze": ("Staatliches", 400, "Oswald", "#FFC24B"),
}
QUOTES = {"nauka": "League Spartan", "warsztat": "Oswald", "zima": "Great Vibes", "technologia": "League Spartan", "miniatury": "Oswald", "podroze": "League Spartan", "retro": "Limelight"}


def additions(name: str) -> list:
    if name not in ADDED: return []
    font, weight, second, accent = ADDED[name]

    def below(color, scale, box=None):
        return {"fontID": second, "weight": 500, "scale": scale, "textColor": rgba(color), **({"boxColor": rgba(box)} if box else {})}

    dark = "#16181C"
    return [
        ("lower", "Podpis osoby", "Imię i nazwisko\nrola albo miejsce", text(font, 0.062, y=0.80, weight=weight, animation="baselineReveal", side="leading", secondLine=below(accent, 0.58), shadowOpacity=0.5, lineSpacing=1.0)),
        ("lower_box", "Podpis na pasku", "Imię i nazwisko\nrola albo miejsce", text(font, 0.054, y=0.80, weight=weight, animation="baselineReveal", box=dark, side="leading", secondLine=below(dark, 0.62, accent), lineSpacing=1.0)),
        ("list", "Lista po kolei", "Pierwsza rzecz\nDruga rzecz\nTrzecia rzecz", text(font, 0.075, y=0.45, weight=weight, side="leading", lineDelay=0.8, lineSpacing=1.1, listMark="number", accent_color=accent)),
        ("pointer", "Opis z linią", "Nazwa części", text(font, 0.052, y=0.34, weight=weight, accent_color=accent, leader={"x": 0.36, "y": 0.62})),
        ("signed", "Cytat z autorem", "Zdanie, które warto zapamiętać\nautor, tytuł", text(QUOTES.get(name, "DM Serif Display"), 0.085, y=0.44, weight=600, wrapWidth=0.8, secondLine=below(accent, 0.42), lineSpacing=1.0)),
    ]


def theme(name: str) -> dict:
    """The same description for every pack."""
    if name == "analog":
        return {"name": "Analog", "about": "Kolory filmu fotograficznego, światło, kurz i czcionki z plakatów.", "looks": [(n, t, LUTS[n], v) for n, t, v in LOOKS],
                "fonts": FONTS, "styles": styles(), "titles": [], "graphics": lambda: [], "effects": EFFECTS, "sounds": SOUNDS}
    if name == "notatki":
        poppins, serif = "Poppins Medium", "DM Serif Display"

        def small(scale, font=poppins, color="#F1EFEA"): return {"fontID": font, "weight": 500, "scale": scale, "textColor": rgba(color)}

        return {"name": "Notatki i ramki", "about": "Karty, karteczki, listy, ramki i cienkie linie. Tekst sam dopasowuje się do kartki, a układ do formatu filmu.", "looks": [], "styles": [], "graphics": lambda: [], "effects": [], "sounds": [],
                "titles": [
                    ("hook", "Pierwsze zdanie rolki", "Trzy rzeczy, które zmieniły mój dzień", text(poppins, 0.105, y=0.3, weight=500, side="leading", backing=0.6, lineSpacing=1.0, wrapWidth=0.95)),
                    ("hook_label", "Pierwsze zdanie na jasnym pasku", "To zdanie ma zatrzymać widza", text(poppins, 0.075, "#1B1C1F", y=0.3, weight=500, box="#F4F1EA", side="leading", lineSpacing=1.0)),
                    ("big_number", "Duża liczba bez tła", "73%\nkrótkie wyjaśnienie", text(serif, 0.26, y=0.45, side="leading", backing=0.6, secondLine=small(0.2), lineSpacing=0.95), 0, None, True),
                    ("person", "Podpis osoby bez tła", "Imię i nazwisko\nrola albo miejsce", text(poppins, 0.05, y=0.82, weight=500, side="leading", backing=0.6, secondLine=small(0.6))),
                    ("source", "Źródło w rogu", "Źródło: tytuł, rok", text(poppins, 0.034, "#F1EFEA", y=0.9, weight=500, side="leading", backing=0.6)),
                    ("chapter", "Rozdział: numer i tytuł", "01\nTytuł rozdziału", text(poppins, 0.052, "#E8C15A", y=0.5, weight=500, side="leading", backing=0.6, secondLine=small(2.5, serif, "#FFFFFF"))),
                    ("steps", "Lista narastająca bez tła", "Pierwsza myśl\nDruga myśl\nTrzecia myśl", text(poppins, 0.068, y=0.48, weight=500, side="leading", backing=0.6, lineDelay=0.9, lineSpacing=1.1, listMark="number", accent_color="#FFFFFF")),
                ],
                "fonts": [("Poppins-Medium", poppins, "sans"), ("LeagueSpartan", "League Spartan", "sans"), ("ArchivoBlack-Regular", "Archivo Black", "sans"), ("DMSerifDisplay-Regular", serif, "serif"), ("CourierPrime-Regular", "Courier Prime", "mono")]}
    chosen = {**ALL[name]}
    chosen["templates"] = [template(item) for item in FIRST_TEMPLATES.get(name, chosen.get("templates", []))]
    values = {n: {**v, "lutFileName": f"luts/{n}.cube", "lutMix": 1} for n, _, _, v in chosen["looks"]}
    chosen["styles"] = [{**style, "look": values[style["look"]]} for style in chosen["styles"]]
    chosen["effects"] = [MORE_EFFECTS[n] for n in chosen["effects"]]
    drawings = chosen["graphics"]
    accent = ADDED[name][3]
    known = {"technologia": ("fine_arrow", "fine_arrow_left", "fine_ring")}.get(name, ())  # it has them under names of its own
    def marks() -> list:
        """One generation of arrows: the thin ones take the place of those drawn with a thick brush."""
        own = drawings()
        if not known: own = [("arrow_straight", mark[1], line_arrow(accent, straight=True), *mark[3:]) if mark[0] == "arrow_straight" else mark for mark in own if mark[0] not in ("arrow", "arrow_left")]
        return [mark for mark in fine_marks(accent) if mark[0] not in known] + own
    chosen["graphics"] = marks
    return {**chosen, "sounds": []}


# How the captions of a style live. The quiet ones and those on labels stay quiet.
LIVELY = {("miniatury", "serious"): "activeWordUnderline", ("podroze", "trip"): "handDrawnUnderline", ("podroze", "expedition"): "activeWordGlow", ("retro", "poster"): "popWord",
          ("technologia", "demo"): "markerHighlight", ("zima", "winter_vlog"): "handDrawnUnderline", ("swiatlo", "talk"): "activeWordUnderline", ("nauka", "quiet"): "activeWordUnderline"}


def build(name: str, fonts: Path, known: dict) -> str:
    chosen = theme(name)
    with tempfile.TemporaryDirectory() as temporary:
        folder = Path(temporary)
        for part in ("luts", "effects", "sounds", "fonts", "graphics"):
            (folder / part).mkdir()
        for key, _, recipe, _ in chosen["looks"]:
            (folder / "luts" / f"{key}.cube").write_text(table(key, recipe))
        for file, _, _ in chosen["fonts"]:
            (folder / "fonts" / f"{file}.ttf").write_bytes((fonts / f"{file}.ttf").read_bytes())
            (folder / "fonts" / f"{file}.OFL.txt").write_bytes((fonts / f"{file}.OFL.txt").read_bytes())
        audio.CACHE.mkdir(parents=True, exist_ok=True)

        def loop(row):
            number, key, title, mood = row
            audio.download(known[number])
            audio.build(audio.Row("music", mood, "Lo-fi beat", key, str(number), title), known[number], folder / "sounds" / f"{key}.m4a")
            return {"file": f"sounds/{key}.m4a", "title": title, "kind": "music", "category": "Lo-fi beat", "mood": mood, "license": "CC0-1.0",
                    "author": known[number]["username"], "source": f"https://freesound.org/s/{number}/"}

        graphics = chosen["graphics"]()
        pack = {"id": name, "name": chosen["name"], "version": 8, "about": chosen["about"],
                "looks": [{"id": n, "name": t, "look": {**v, "lutFileName": f"luts/{n}.cube", "lutMix": 1}} for n, t, _, v in chosen["looks"]],
                "styles": [{**style, "captionStyle": {**style["captionStyle"], **({"animation": LIVELY[name, style["id"]]} if (name, style["id"]) in LIVELY else {})}} for style in chosen["styles"]], "fonts": [{"file": f"fonts/{f}.ttf", "name": n, "category": c} for f, n, c in chosen["fonts"]],
                "titles": [{"id": t[0], "name": t[1], "text": t[2], "style": moving(t), **({"rotation": t[4]} if len(t) > 4 and t[4] else {}), **({"loop": t[5]} if len(t) > 5 and t[5] else {"loop": LOOPS[t[0]]} if t[0] in LOOPS else {}), **({"countsUp": True} if len(t) > 6 else {})} for t in [*additions(name), *chosen["titles"]]],
                "templates": chosen.get("templates", []),
                "graphics": draw(name, graphics, folder / "graphics", fonts / "ArchivoBlack-Regular.ttf"),
                "effects": [effect(item, folder / "effects") for item in chosen["effects"]], "sounds": [loop(row) for row in chosen["sounds"]]}
        (folder / "pack.json").write_text(json.dumps(pack, ensure_ascii=False, indent=1), encoding="utf-8")
        target = ROOT / "Packs" / f"{name}.kadrpack"
        target.parent.mkdir(exist_ok=True)
        with zipfile.ZipFile(target, "w", zipfile.ZIP_STORED) as archive:
            for file in sorted(folder.rglob("*")):
                if file.is_file():
                    archive.write(file, file.relative_to(folder).as_posix())
        return f"{target.name}: {target.stat().st_size / 1e6:.1f} MB, {len(pack['looks'])} looks, {len(pack['titles'])} titles, {len(pack['graphics'])} graphics ({sum('object' in g for g in pack['graphics'])} moving), {len(pack['effects'])} effects"


def main() -> int:
    fonts, search = Path(sys.argv[1]), json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))
    known = {sound["id"]: sound for sound in search}
    for name in sys.argv[3:] or ["notatki", "analog", *ALL]:
        print(build(name, fonts, known), flush=True)
    # Nothing leaves the workshop with a drawing over the words.
    return 0 if os.environ.get("KADR_UNCHECKED") else subprocess.run([sys.executable, str(ROOT / "scripts/check_templates.py"), tempfile.gettempdir()]).returncode


if __name__ == "__main__":
    sys.exit(main())
