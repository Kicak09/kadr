#!/usr/bin/env python3
"""Synthesise the Kadr starter audio pack (ambient loops, SFX, one soft piano bed).

Everything is computed from noise and sine waves, no recording is used, so the output is
released as CC0 1.0. Only the Python standard library is needed:

    python scripts/generate_starter_audio.py            # create missing files
    python scripts/generate_starter_audio.py --force    # create everything again

Output: Kadr/Resources/AudioLibrary/{Ambient,SFX,Music}/*.wav and catalog.json
"""
from __future__ import annotations

import argparse
import json
import math
import random
import sys
import wave
from array import array
from pathlib import Path

RATE = 44_100
OUT = Path(__file__).resolve().parent.parent / "Kadr" / "Resources" / "AudioLibrary"
TAU = 2 * math.pi
Samples = list  # list[float]


# --- Building blocks -----------------------------------------------------------------------

def noise(count: int, rng: random.Random) -> Samples:
    uniform = rng.uniform
    return [uniform(-1, 1) for _ in range(count)]


def lowpass(x: Samples, hz: float) -> Samples:
    a = 1 - math.exp(-TAU * hz / RATE)
    y, out = 0.0, []
    for v in x:
        y += a * (v - y)
        out.append(y)
    return out


def highpass(x: Samples, hz: float) -> Samples:
    return [v - low for v, low in zip(x, lowpass(x, hz))]


def bandpass(x: Samples, hz: float, q: float) -> Samples:
    """RBJ band-pass with 0 dB peak gain."""
    w = TAU * hz / RATE
    alpha = math.sin(w) / (2 * q)
    a0 = 1 + alpha
    b0, a1, a2 = alpha / a0, -2 * math.cos(w) / a0, (1 - alpha) / a0
    x1 = x2 = y1 = y2 = 0.0
    out = []
    for v in x:
        y = b0 * (v - x2) - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, v, y1, y
        out.append(y)
    return out


def mix(*parts: tuple[Samples, float]) -> Samples:
    out = [0.0] * max(len(p) for p, _ in parts)
    for part, gain in parts:
        for i, v in enumerate(part):
            out[i] += v * gain
    return out


def add_at(target: Samples, source: Samples, start: int, gain: float = 1.0, wrap: bool = False) -> None:
    size = len(target)
    for i, v in enumerate(source):
        position = start + i
        if position >= size:
            if not wrap:
                return
            position %= size
        target[position] += v * gain


def smooth_random(count: int, step_seconds: float, rng: random.Random, low: float, high: float) -> Samples:
    """Slow random curve (cosine interpolation) that returns to its first value, so it loops."""
    steps = max(2, round(count / RATE / step_seconds))
    points = [rng.uniform(low, high) for _ in range(steps)]
    out = []
    for i in range(count):
        position = i / count * steps
        k = int(position)
        t = (1 - math.cos(math.pi * (position - k))) / 2
        out.append(points[k % steps] * (1 - t) + points[(k + 1) % steps] * t)
    return out


def looped(x: Samples, fade: int) -> Samples:
    """Equal-power crossfade of the tail into the head: the file repeats without a seam."""
    size = len(x) - fade
    out = x[:size]
    for i in range(fade):
        t = i / fade * math.pi / 2
        out[i] = x[i] * math.sin(t) + x[size + i] * math.cos(t)
    return out


def decay(seconds: float, tau: float, attack: float = 0.002) -> Samples:
    return [min(1.0, i / RATE / attack) * math.exp(-i / RATE / tau) for i in range(int(seconds * RATE))]


def shaped(x: Samples, envelope: Samples) -> Samples:
    return [a * b for a, b in zip(x, envelope)]


def tone(hz: float, envelope: Samples, glide: float = 0.0) -> Samples:
    phase, out = 0.0, []
    for i, e in enumerate(envelope):
        phase += TAU * hz * (1 + glide * math.exp(-i / RATE / 0.02)) / RATE
        out.append(math.sin(phase) * e)
    return out


# --- Ambient loops -------------------------------------------------------------------------

LOOP = 14 * RATE
FADE = 2 * RATE


def tape_hiss(rng):
    hiss = highpass(lowpass(noise(LOOP + FADE, rng), 9000), 900)
    flutter = smooth_random(LOOP + FADE, 0.8, rng, 0.85, 1.0)
    return looped(shaped(hiss, flutter), FADE)


def vinyl(rng):
    bed = looped(lowpass(highpass(noise(LOOP + FADE, rng), 40), 700), FADE)
    out = [v * 0.25 for v in bed]
    for _ in range(170):
        size = rng.choice([0.0006, 0.001, 0.002])
        crackle = shaped(noise(int(0.012 * RATE), rng), decay(0.012, size, 0.0001))
        add_at(out, crackle, rng.randrange(LOOP), rng.uniform(0.08, 0.5) ** 1.5, wrap=True)
    return out


def soft_rain(rng):
    n = noise(LOOP + FADE, rng)
    bed = mix((lowpass(highpass(n, 500), 6500), 0.5), (lowpass(noise(LOOP + FADE, rng), 350), 0.9))
    out = looped(shaped(bed, smooth_random(LOOP + FADE, 2.5, rng, 0.8, 1.0)), FADE)
    for _ in range(900):
        hz = rng.uniform(1400, 5200)
        drop = tone(hz, decay(0.03, rng.uniform(0.002, 0.006), 0.0005), 0.25)
        add_at(out, drop, rng.randrange(LOOP), rng.uniform(0.01, 0.09), wrap=True)
    return out


def warm_wind(rng):
    total = LOOP + FADE
    low = lowpass(lowpass(noise(total, rng), 420), 420)
    whistle = bandpass(noise(total, rng), 520, 3.5)
    gust = smooth_random(total, 2.2, rng, 0.25, 1.0)
    return looped([(a * 1.6 + b * 0.5 * g) * g for a, b, g in zip(low, whistle, gust)], FADE)


def room_tone(rng):
    total = LOOP + FADE
    air = lowpass(lowpass(noise(total, rng), 260), 1200)
    hum = [0.012 * math.sin(TAU * 100 * i / RATE) for i in range(total)]
    return looped(mix((air, 1.0), (hum, 1.0), (highpass(noise(total, rng), 5000), 0.012)), FADE)


def forest(rng):
    leaves = bandpass(noise(LOOP + FADE, rng), 2600, 0.6)
    out = looped(shaped(leaves, smooth_random(LOOP + FADE, 1.8, rng, 0.08, 0.35)), FADE)
    for _ in range(13):  # bird phrases
        start, base = rng.randrange(LOOP), rng.uniform(2300, 4300)
        gain = rng.uniform(0.03, 0.11)
        for syllable in range(rng.randint(2, 6)):
            length = int(rng.uniform(0.05, 0.12) * RATE)
            bend, phase, chirp = rng.uniform(-0.25, 0.3), 0.0, []
            for i in range(length):
                t = i / length
                phase += TAU * base * (1 + bend * t) / RATE
                chirp.append(math.sin(phase) * math.sin(math.pi * t) ** 2)
            add_at(out, chirp, start + int(syllable * rng.uniform(0.11, 0.16) * RATE), gain, wrap=True)
    return out


def cafe(rng):
    total = LOOP + FADE
    voices = [0.0] * total
    for _ in range(9):  # syllable-shaped formant noise: a murmur, never words
        band = bandpass(noise(total, rng), rng.uniform(260, 950), 2.2)
        talk = smooth_random(total, rng.uniform(0.16, 0.26), rng, -0.5, 1.0)
        turn = smooth_random(total, 2.4, rng, 0.0, 1.0)
        for i in range(total):
            level = talk[i] * turn[i]
            if level > 0:
                voices[i] += band[i] * level
    out = looped(mix((voices, 0.8), (lowpass(noise(total, rng), 300), 0.3)), FADE)
    for _ in range(9):  # cups
        hz = rng.uniform(1900, 3600)
        ring = mix((tone(hz, decay(0.25, 0.04)), 0.6), (tone(hz * 2.41, decay(0.25, 0.02)), 0.3))
        add_at(out, ring, rng.randrange(LOOP), rng.uniform(0.02, 0.07), wrap=True)
    return out


def room_drone(rng):
    total = LOOP
    out = [0.0] * total
    for ratio, gain in ((1, 1.0), (1.5, 0.45), (2, 0.4), (3, 0.14)):
        for detune in (-1, 1):
            # Whole number of cycles per loop: the sines meet at the seam.
            cycles = round(55 * ratio * total / RATE) + detune
            offset = rng.uniform(0, TAU)
            for i in range(total):
                out[i] += gain * math.sin(TAU * cycles * i / total + offset)
    air = looped(lowpass(noise(LOOP + FADE, rng), 180), FADE)
    swell = smooth_random(total, 3.5, rng, 0.6, 1.0)
    return [(v * 0.2 + a * 1.2) * s for v, a, s in zip(out, air, swell)]


def night_crickets(rng):
    out = [v * 0.5 for v in looped(lowpass(noise(LOOP + FADE, rng), 220), FADE)]
    for _ in range(4):
        hz, period = rng.uniform(3900, 4900), rng.uniform(0.55, 0.95)
        gain, count = rng.uniform(0.015, 0.05), int(LOOP / RATE / period)
        for k in range(count):
            for pulse in range(3):
                length = int(0.022 * RATE)
                chirp = [math.sin(TAU * hz * i / RATE) * math.sin(math.pi * i / length) for i in range(length)]
                add_at(out, chirp, int((k * LOOP / count) + pulse * 0.034 * RATE), gain, wrap=True)
    return out


# --- SFX -----------------------------------------------------------------------------------

def click(rng):
    return mix((shaped(noise(int(0.05 * RATE), rng), decay(0.05, 0.0015, 0.0002)), 0.5),
               (tone(1900, decay(0.05, 0.004, 0.0003)), 0.7))


def soft_pop(rng):
    return tone(330, decay(0.16, 0.028, 0.002), 0.9)


def keyboard(rng):
    out = [0.0] * int(1.1 * RATE)
    at = 0.02
    for _ in range(7):
        body = mix((bandpass(noise(int(0.06 * RATE), rng), rng.uniform(1500, 2600), 1.4), 1.0),
                   (tone(rng.uniform(170, 230), decay(0.06, 0.012)), 0.25))
        add_at(out, shaped(body, decay(0.06, 0.008, 0.0004)), int(at * RATE), rng.uniform(0.5, 1.0))
        at += rng.uniform(0.09, 0.18)
    return out


def paper_rustle(rng):
    size = int(0.75 * RATE)
    grain = highpass(lowpass(noise(size, rng), 8500), 1300)
    crumple = smooth_random(size, 0.025, rng, -0.6, 1.0)
    return [v * max(0.0, c) * math.sin(math.pi * i / size) ** 0.8
            for i, (v, c) in enumerate(zip(grain, crumple))]


def pencil(rng):
    size = int(0.6 * RATE)
    scratch = bandpass(noise(size, rng), 3400, 1.1)
    texture = smooth_random(size, 0.006, rng, 0.35, 1.0)
    return [v * t * math.sin(math.pi * min(1.0, i / size)) ** 0.5
            for i, (v, t) in enumerate(zip(scratch, texture))]


def shutter(rng):
    out = [0.0] * int(0.22 * RATE)
    for at, hz, gain in ((0.0, 2600, 1.0), (0.07, 1900, 0.75)):
        hit = mix((bandpass(noise(int(0.05 * RATE), rng), hz, 1.2), 1.0), (tone(240, decay(0.05, 0.01)), 0.2))
        add_at(out, shaped(hit, decay(0.05, 0.009, 0.0005)), int(at * RATE), gain)
    return out


def soft_whoosh(rng):
    size = int(0.85 * RATE)
    source, out, low, low2 = noise(size, rng), [], 0.0, 0.0
    for i, v in enumerate(source):
        bell = math.sin(math.pi * i / size) ** 2.2
        a = 1 - math.exp(-TAU * (180 + 1700 * bell) / RATE)
        low += a * (v - low)
        low2 += a * (low - low2)
        out.append(low2 * bell)
    return highpass(out, 90)


def warm_bell(rng):
    parts = [(tone(523.25 * r, decay(2.2, tau, 0.004)), g)
             for r, tau, g in ((1, 0.7, 1.0), (2.0, 0.45, 0.35), (2.76, 0.25, 0.16), (5.4, 0.08, 0.07))]
    return mix(*parts)


def cup(rng):
    parts = [(tone(hz, decay(0.4, tau, 0.0006)), g)
             for hz, tau, g in ((1480, 0.05, 0.7), (3170, 0.03, 0.4), (4630, 0.018, 0.2), (210, 0.03, 0.6))]
    parts.append((shaped(noise(int(0.02 * RATE), rng), decay(0.02, 0.002, 0.0002)), 0.3))
    return mix(*parts)


def sweep(seconds, low, high, q, rng, peak_at=0.6, power=1.6):
    """Filtered noise whose pitch rises to a peak and falls again: the body of every whoosh."""
    count = int(seconds * RATE)
    x = noise(count, rng)
    y1 = y2 = 0.0
    out = []
    for i in range(count):
        t = i / count
        shape = (t / peak_at) ** power if t < peak_at else ((1 - t) / (1 - peak_at)) ** power
        f = 2 * math.sin(math.pi * min(low * (high / low) ** shape, RATE / 7) / RATE)
        y1 += f * y2
        y2 += f * (x[i] - y1 - q * y2)
        out.append(y2 * shape)
    return out


def boom(seconds, hz, drop, tau):
    """Falling sine: the weight below a hit."""
    phase, out = 0.0, []
    for i, e in enumerate(decay(seconds, tau, 0.003)):
        phase += TAU * hz * (1 + drop * math.exp(-i / RATE / 0.045)) / RATE
        out.append(math.tanh(1.6 * math.sin(phase)) * e)
    return out


def swipe(rng): return sweep(0.28, 500, 5200, 0.7, rng, 0.45)
def fast_whoosh(rng): return sweep(0.42, 260, 4200, 0.6, rng, 0.6, 2.2)
def deep_whoosh(rng): return mix((sweep(0.95, 90, 1100, 0.6, rng, 0.62, 1.8), 1.0), (sweep(0.95, 60, 260, 0.5, rng, 0.62, 1.4), 0.9))
def whip(rng): return mix((sweep(0.24, 700, 7600, 0.5, rng, 0.75, 3.0), 1.0), (shaped(noise(int(0.24 * RATE), rng), [0.0] * int(0.17 * RATE) + decay(0.07, 0.012, 0.0004)), 0.35))
def reverse_swell(rng): return [v * (i / (1.1 * RATE)) ** 2 for i, v in enumerate(sweep(1.1, 180, 5200, 0.8, rng, 0.98, 1.2))]


def riser(rng):
    count = int(2.0 * RATE)
    phase, tones = 0.0, []
    for i in range(count):
        t = i / count
        phase += TAU * 140 * 2 ** (2.2 * t) / RATE
        tones.append((math.sin(phase) + 0.4 * math.sin(2.003 * phase)) * t ** 2.2)
    return mix((sweep(2.0, 200, 6800, 0.6, rng, 0.985, 1.3), 1.0), (tones, 0.22))


def soft_hit(rng): return mix((boom(0.7, 62, 1.6, 0.16), 1.0), (lowpass(shaped(noise(int(0.12 * RATE), rng), decay(0.12, 0.02, 0.001)), 1800), 0.5))
def deep_hit(rng): return mix((boom(1.6, 42, 2.4, 0.42), 1.0), (lowpass(shaped(noise(int(0.5 * RATE), rng), decay(0.5, 0.09, 0.001)), 900), 0.7))
def drum_hit(rng): return mix((boom(0.45, 88, 1.1, 0.10), 1.0), (bandpass(shaped(noise(int(0.2 * RATE), rng), decay(0.2, 0.035, 0.0005)), 1900, 0.8), 0.6))
def sub_drop(rng): return [math.sin(TAU * (34 * i / RATE + 62 * 0.5 * (1 - math.exp(-i / RATE / 0.5)))) * e for i, e in enumerate(decay(1.8, 0.7, 0.02))]


def bubble(hz, seconds, rise):
    phase, out = 0.0, []
    envelope = decay(seconds, seconds / 4, 0.002)
    for i, e in enumerate(envelope):
        phase += TAU * hz * (1 + rise * i / len(envelope)) / RATE
        out.append(math.sin(phase) * e)
    return out


def bubble_pop(rng): return bubble(520, 0.13, 1.6)
def low_pop(rng): return bubble(260, 0.16, 1.1)


def double_pop(rng):
    out = [0.0] * int(0.30 * RATE)
    add_at(out, bubble(470, 0.12, 1.4), 0, 0.8)
    add_at(out, bubble(640, 0.13, 1.5), int(0.11 * RATE))
    return out


def notes(steps, gap, ring):
    out = [0.0] * int((gap * (len(steps) - 1) + ring * 3) * RATE)
    for index, note in enumerate(steps):
        hz = 440 * 2 ** ((note - 69) / 12)
        add_at(out, mix((tone(hz, decay(ring * 3, ring, 0.004)), 1.0), (tone(hz * 2.76, decay(ring, ring / 4, 0.002)), 0.18)), int(index * gap * RATE))
    return out


def success(rng): return notes((76, 81, 85), 0.09, 0.28)
def notify(rng): return notes((81, 76), 0.13, 0.22)
def gentle_no(rng): return lowpass(notes((62, 57), 0.15, 0.16), 1800)
def sparkle(rng): return notes([88 + rng.choice((0, 3, 5, 7, 10, 12, 15)) for _ in range(9)], 0.055, 0.16)


def tick(rng): return mix((bandpass(shaped(noise(int(0.05 * RATE), rng), decay(0.05, 0.004, 0.0002)), 3400, 1.4), 1.0), (tone(1900, decay(0.05, 0.006, 0.0003)), 0.4))


def clock(rng):
    out = [0.0] * int(2.0 * RATE)
    for index in range(4): add_at(out, bandpass(shaped(noise(int(0.06 * RATE), rng), decay(0.06, 0.006, 0.0002)), 2600 if index % 2 else 3300, 2.0), int(index * 0.5 * RATE))
    return out


def counter(rng):
    """Fast ticks for a number that runs up; they slow down like the number does."""
    out, time = [0.0] * int(1.6 * RATE), 0.0
    for index in range(26):
        add_at(out, tone(2100 + index * 14, decay(0.03, 0.005, 0.0003)), int(time * RATE), 0.9)
        time = 1.45 * (1 - (1 - (index + 1) / 26) ** 0.45)
    return out


def glitch(rng):
    out = [0.0] * int(0.42 * RATE)
    for _ in range(9):
        length = rng.uniform(0.012, 0.045)
        hz = rng.choice((90, 180, 740, 1480, 2960))
        piece = [math.copysign(0.6, math.sin(TAU * hz * i / RATE)) for i in range(int(length * RATE))] if rng.random() < 0.6 else noise(int(length * RATE), rng)
        add_at(out, piece, int(rng.uniform(0, 0.36) * RATE), rng.uniform(0.3, 0.9))
    return highpass(out, 120)


def rewind(rng):
    count = int(0.8 * RATE)
    phase, out = 0.0, []
    for i in range(count):
        t = i / count
        phase += TAU * (420 + 1500 * t + 260 * math.sin(TAU * 17 * t)) / RATE
        out.append(math.sin(phase) * 0.5 * min(1, t * 20) * min(1, (1 - t) * 14))
    return mix((out, 0.7), (bandpass(noise(count, rng), 2400, 0.7), 0.35))


# --- Music ---------------------------------------------------------------------------------

def soft_piano(rng):
    """24 s felt-piano style progression (Am7 - Fmaj7 - C - G6), 60 BPM, wraps around."""
    size = 24 * RATE
    out = [0.0] * size
    chords = [(45, 57, 60, 64, 67), (41, 57, 60, 64, 65), (48, 55, 60, 64, 67), (43, 55, 59, 62, 64)]
    for bar in range(8):
        chord = chords[bar // 2 % 4]
        pattern = (0, 2, 3, 4, 3, 2) if bar % 2 == 0 else (1, 3, 4)
        for k, index in enumerate(pattern):
            hz = 440 * 2 ** ((chord[index] - 69) / 12)
            note = mix((tone(hz, decay(2.8, 0.85, 0.012)), 1.0),
                       (tone(hz * 2.001, decay(1.6, 0.4, 0.01)), 0.22),
                       (tone(hz * 3.003, decay(0.8, 0.18, 0.008)), 0.07))
            start = bar * 3 + k * (0.5 if len(pattern) == 6 else 1.0) + rng.uniform(0, 0.018)
            add_at(out, note, int(start * RATE), rng.uniform(0.6, 0.95) * (0.9 if index else 1.1), wrap=True)
    return lowpass(out + out, 2600)[size:]  # second pass only: the filter state meets at the seam


CATALOG = [
    # kind, category, id, Polish title, peak, renderer
    ("ambient", "Szum i taśma", "tape_hiss", "Szum taśmy", 0.30, tape_hiss),
    ("ambient", "Szum i taśma", "vinyl", "Trzask winylu", 0.45, vinyl),
    ("ambient", "Natura", "soft_rain", "Miękki deszcz", 0.50, soft_rain),
    ("ambient", "Natura", "warm_wind", "Ciepły wiatr", 0.55, warm_wind),
    ("ambient", "Natura", "forest", "Las i ptaki", 0.45, forest),
    ("ambient", "Natura", "night_crickets", "Nocne świerszcze", 0.40, night_crickets),
    ("ambient", "Wnętrza", "room_tone", "Ton pokoju", 0.30, room_tone),
    ("ambient", "Wnętrza", "cafe", "Kawiarnia (gwar)", 0.45, cafe),
    ("ambient", "Wnętrza", "room_drone", "Ciemny dron", 0.45, room_drone),
    ("sfx", "Interfejs", "click", "Kliknięcie", 0.60, click),
    ("sfx", "Interfejs", "soft_pop", "Miękki pop", 0.60, soft_pop),
    ("sfx", "Interfejs", "warm_bell", "Ciepły dzwonek", 0.55, warm_bell),
    ("sfx", "Biurko (foley)", "keyboard", "Klawiatura", 0.55, keyboard),
    ("sfx", "Biurko (foley)", "paper_rustle", "Szelest papieru", 0.55, paper_rustle),
    ("sfx", "Biurko (foley)", "pencil", "Pociągnięcie ołówka", 0.50, pencil),
    ("sfx", "Biurko (foley)", "cup", "Odstawiony kubek", 0.55, cup),
    ("sfx", "Kamera", "shutter", "Delikatna migawka", 0.55, shutter),
    ("sfx", "Przejścia", "soft_whoosh", "Cichy whoosh", 0.55, soft_whoosh),
    ("sfx", "Przejścia", "swipe", "Przesunięcie", 0.55, swipe),
    ("sfx", "Przejścia", "fast_whoosh", "Szybki whoosh", 0.60, fast_whoosh),
    ("sfx", "Przejścia", "deep_whoosh", "Głęboki whoosh", 0.65, deep_whoosh),
    ("sfx", "Przejścia", "whip", "Smagnięcie", 0.60, whip),
    ("sfx", "Przejścia", "reverse_swell", "Narastanie od tyłu", 0.60, reverse_swell),
    ("sfx", "Napięcie", "riser", "Narastanie 2 s", 0.60, riser),
    ("sfx", "Napięcie", "sub_drop", "Opadający bas", 0.80, sub_drop),
    ("sfx", "Uderzenia", "soft_hit", "Miękkie uderzenie", 0.75, soft_hit),
    ("sfx", "Uderzenia", "deep_hit", "Głębokie uderzenie", 0.80, deep_hit),
    ("sfx", "Uderzenia", "drum_hit", "Krótkie uderzenie", 0.75, drum_hit),
    ("sfx", "Interfejs", "bubble_pop", "Bąbelek", 0.60, bubble_pop),
    ("sfx", "Interfejs", "low_pop", "Niski pop", 0.65, low_pop),
    ("sfx", "Interfejs", "double_pop", "Podwójny pop", 0.60, double_pop),
    ("sfx", "Interfejs", "success", "Udało się", 0.50, success),
    ("sfx", "Interfejs", "notify", "Powiadomienie", 0.50, notify),
    ("sfx", "Interfejs", "gentle_no", "Błąd", 0.55, gentle_no),
    ("sfx", "Interfejs", "sparkle", "Iskierki", 0.45, sparkle),
    ("sfx", "Interfejs", "tick", "Tyknięcie", 0.60, tick),
    ("sfx", "Interfejs", "counter", "Rosnąca liczba", 0.50, counter),
    ("sfx", "Interfejs", "clock", "Zegar", 0.55, clock),
    ("sfx", "Cyfrowe", "glitch", "Zakłócenie", 0.50, glitch),
    ("sfx", "Cyfrowe", "rewind", "Przewijanie", 0.50, rewind),
    ("music", "Spokojne", "soft_piano", "Delikatne pianino", 0.60, soft_piano),
]
FOLDERS = {"ambient": "Ambient", "sfx": "SFX", "music": "Music"}


def write_wav(path: Path, samples: Samples, peak: float) -> None:
    mean = sum(samples) / len(samples)
    top = max(abs(v - mean) for v in samples) or 1.0
    scale = peak * 32767 / top
    data = array("h", (int(round((v - mean) * scale)) for v in samples))
    if sys.byteorder == "big":
        data.byteswap()
    with wave.open(str(path), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(data.tobytes())


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--force", action="store_true", help="render again even if the file exists")
    args = parser.parse_args()
    entries = []
    catalog = OUT / "catalog.json"
    previous = json.loads(catalog.read_text(encoding="utf-8")) if catalog.exists() else []
    recorded = {entry["id"] for entry in previous if "author" in entry}
    for kind, category, name, title, peak, render in CATALOG:
        if name in recorded:  # a real recording has replaced this sound
            continue
        folder = OUT / FOLDERS[kind]
        folder.mkdir(parents=True, exist_ok=True)
        path = folder / f"{name}.wav"
        if args.force or not path.exists():
            samples = render(random.Random(f"kadr-{name}"))
            if kind == "sfx":  # click-free end
                tail = min(400, len(samples))
                for i in range(tail):
                    samples[-1 - i] *= i / tail
            write_wav(path, samples, peak)
        with wave.open(str(path)) as check:
            seconds = check.getnframes() / check.getframerate()
        entries.append({"id": name, "file": f"{FOLDERS[kind]}/{name}.wav", "title": title, "kind": kind,
                        "category": category, "license": "CC0-1.0", "source": "generate_starter_audio.py"})
        print(f"{FOLDERS[kind] + '/' + name + '.wav':<30}{seconds:6.2f} s  {title}")
    own = {entry["id"] for entry in entries}
    entries = [entry for entry in previous if entry["id"] not in own] + entries
    catalog.write_text(json.dumps(entries, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"\nGotowe: {len(entries)} plików CC0 w {OUT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
