"""What every drawing of the packs is made with: SVG pieces, movement in time, and the files the app reads.

A drawing is a function of t (0…1) that returns svg(width, height, body). The kit draws all its pictures at once and
writes one PNG file: the drawing at rest, and in extra chunks the parts in which the other pictures differ."""
from __future__ import annotations

import io
import math
import re
import struct
import subprocess
import tempfile
import zlib
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass, field
from math import cos, exp, pi, sin
from pathlib import Path

import numpy as np
from PIL import Image

# First what is used every day, then pictures of a subject. "labels" only waits for its place in PLACES.
CATEGORIES = ("cards", "notes", "tags", "bubbles", "shapes", "frames", "arrows", "marks", "numbers", "charts", "cinema",
              "time", "paper", "screens", "objects", "people", "music", "nature", "travel", "holidays", "labels")
# Drawings whose place in the app differs from the group in which they were made
PLACES = {place: words.split() for place, words in {
    "cards": "definition_card",
    "tags": "place_label topic_tag parts_tag chapter_card verse_reference callout masking_tape_label",
    "bubbles": "question_answer typing_dots bubble_thought bubble_stack chat_answer",
    "frames": "negative_frame medium_format_frame deckle_frame slide_mount album_corners contact_sheet torn_paper_edge gate_weave_frame split_talk_frame portrait_round illuminated_corners phone_frame monitor_frame blueprint_frame corners split",
    "marks": "quote",
    "charts": "venn_circles mind_map flow_blocks percent_ring bar_chart line_chart pie_chart time_axis progress",
    "cinema": "analog_viewfinder light_leak film_burn film_dust hair_in_gate oval_vignette vhs_overlay halftone_dots spotlight rays",
    "objects": "spreading_crack flower_seventies rainbow_arc film_box_label bulb_sign ticket_stub open_neon",
    "nature": "frost_growth snowy_ledge", "travel": "boarding_pass signpost binoculars_view", "holidays": "gift_tag star", "screens": "key_cap pixel_grid"}.items()}
# Size of moving pictures: enough for a third of a 1080p film; those over the whole film are soft anyway
AREA, FULL_AREA, COLORS, GLOW_COLORS = 480 * 480, 720 * 405, 96, 256  # soft light needs more steps
RATE = {"once": 25, "loop": 18, "backForth": 18, "whole": 12}


# MARK: Time

def clamp(x, low=0.0, high=1.0): return max(low, min(high, x))
def seg(t, a, b): return clamp((t - a) / (b - a))
def lerp(a, b, t): return a + (b - a) * t
def out(t): return 1 - (1 - t) ** 3
def inout(t): return t * t * (3 - 2 * t)
def back(t, c=1.2): return 1 + (c + 1) * (t - 1) ** 3 + c * (t - 1) ** 2
def antic(t): return -.04 * sin(pi * seg(t, 0, .12))
def settle(t): return 1 - (1 - t) * exp(-5 * t) * cos(3 * pi * t)
def wave(t, n=1, p=0.0): return sin(2 * pi * (n * t + p))
def mix(a: str, b: str, t: float) -> str:
    """Colour between two #RRGGBB."""
    pair = [(int(a[i:i + 2], 16), int(b[i:i + 2], 16)) for i in (1, 3, 5)]
    return "#" + "".join(f"{round(lerp(x, y, clamp(t))):02X}" for x, y in pair)


# MARK: Pieces

def svg(width, height, body) -> str:
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">{body}</svg>'


def attributes(fill, stroke, width, more) -> str:
    line = f' stroke="{stroke}" stroke-width="{width:g}" stroke-linecap="round" stroke-linejoin="round"' if stroke else ""
    return f' fill="{fill or "none"}"{line}' + "".join(f' {k.replace("_", "-")}="{v}"' for k, v in more.items())


def rect(x, y, w, h, r=0, fill=None, stroke=None, width=20, **more): return f'<rect x="{x:.2f}" y="{y:.2f}" width="{max(w, 0):.2f}" height="{max(h, 0):.2f}" rx="{r}"{attributes(fill, stroke, width, more)}/>'
def circle(x, y, r, fill=None, stroke=None, width=20, **more): return f'<circle cx="{x:.2f}" cy="{y:.2f}" r="{max(r, 0):.2f}"{attributes(fill, stroke, width, more)}/>'
def ellipse(x, y, a, b, fill=None, stroke=None, width=20, **more): return f'<ellipse cx="{x:.2f}" cy="{y:.2f}" rx="{max(a, 0):.2f}" ry="{max(b, 0):.2f}"{attributes(fill, stroke, width, more)}/>'
def path(d, fill=None, stroke=None, width=20, **more): return f'<path d="{d}"{attributes(fill, stroke, width, more)}/>'
def line(x1, y1, x2, y2, stroke, width=20, **more): return path(f"M{x1:.2f} {y1:.2f}L{x2:.2f} {y2:.2f}", None, stroke, width, **more)
def poly(points, fill=None, stroke=None, width=20, **more): return path("M" + "L".join(f"{x:.2f} {y:.2f}" for x, y in points) + "Z", fill, stroke, width, **more)


def drawn(d, part, stroke, width=20, **more) -> str:
    """A line of which the first part (0…1) is already drawn."""
    if part <= 0.002: return ""
    if part >= 0.998: return path(d, None, stroke, width, **more)
    return path(d, None, stroke, width, pathLength=1, stroke_dasharray=f"{part:.4f} 2", **more)


def group(body, x=0.0, y=0.0, turn=0.0, about=(0, 0), scale=1.0, opacity=1.0, stretch=None) -> str:
    """Moves, turns (degrees, clockwise) and scales around a point; stretch = (sx, sy)."""
    sx, sy = stretch or (scale, scale)
    ax, ay = about
    fade = f' opacity="{clamp(opacity):.3f}"' if opacity < 1 else ""
    return f'<g transform="translate({x + ax:.2f} {y + ay:.2f}) rotate({turn:.3f}) scale({sx:.4f} {sy:.4f}) translate({-ax:.2f} {-ay:.2f})"{fade}>{body}</g>'


_number = 0


def clip(shape, body) -> str:
    """Shows body only inside shape (any piece from above, with a fill)."""
    global _number
    _number += 1
    return f'<clipPath id="k{_number}">{shape}</clipPath><g clip-path="url(#k{_number})">{body}</g>'


def glow(x, y, r, color, strength=1.0) -> str:
    global _number
    _number += 1
    return (f'<radialGradient id="k{_number}"><stop offset="0" stop-color="{color}" stop-opacity="{clamp(strength):.3f}"/><stop offset="1" stop-color="{color}" stop-opacity="0"/></radialGradient>'
            f'<circle cx="{x:.2f}" cy="{y:.2f}" r="{r:.2f}" fill="url(#k{_number})"/>')


def shade(body, dy=14, blur=8, strength=.45) -> str:
    """Soft shadow, for paper only."""
    global _number
    _number += 1
    return f'<filter id="k{_number}" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="{dy}" stdDeviation="{blur}" flood-color="#000" flood-opacity="{strength}"/></filter><g filter="url(#k{_number})">{body}</g>'


def back_plate(body, width=16, strength=.35) -> str:
    """The same silhouette, wider and dark, behind white or thin drawings, so that they can be read on a bright film."""
    global _number
    _number += 1
    return (f'<filter id="k{_number}" x="-10%" y="-10%" width="120%" height="120%"><feMorphology in="SourceAlpha" operator="dilate" radius="{width / 2}"/><feComponentTransfer><feFuncA type="linear" slope="{strength}"/></feComponentTransfer></filter>'
            f'<g filter="url(#k{_number})">{body}</g>{body}')


def label(x, y, words, size, fill, anchor="middle", font="PackHeavy", **more) -> str:
    """Letters: PackHeavy (Archivo Black, with Polish letters) only; y = base line."""
    return f'<text x="{x:.2f}" y="{y:.2f}" font-family="{font}" font-size="{size:g}" text-anchor="{anchor}" fill="{fill}"' + "".join(f' {k.replace("_", "-")}="{v}"' for k, v in more.items()) + f">{words}</text>"


# MARK: Drawings

@dataclass
class Drawing:
    id: str
    name: str
    category: str
    draw: object
    play: str | None = None
    length: float = 1.2
    rest: float = 1.0
    ways: tuple[str, str] | None = None
    tags: list[str] = field(default_factory=list)
    more: dict = field(default_factory=dict)

    @property
    def count(self) -> int:
        return max(2, round(self.length * RATE[self.play])) if self.play else 1

    @property
    def times(self) -> list[float]:
        if not self.play: return [self.rest]
        return [i / (self.count if self.play == "loop" else self.count - 1) for i in range(self.count)]

    def entry(self) -> dict:
        category = next((place for place, ids in PLACES.items() if self.id in ids), self.category)
        assert category != "labels", self.id
        entry = {"id": self.id, "name": self.name, "file": f"graphics/{self.id}.png", "category": category, "tags": self.tags, "isColorful": True, "animation": {"entrance": "pop", "loop": "none", "exit": "fade", "length": 0.4, "strength": 1}, **self.more}
        if "forms" in self.more:
            entry["forms"] = [{**{k: v for k, v in form.items() if k not in ("draw", "suffix")}, "ratio": round(form["ratio"], 4), **({"file": f"graphics/{self.id}.{form['suffix']}.png"} if "draw" in form else {})} for form in self.more["forms"]]
        if self.play:
            entry["object"] = {"count": self.count, "rate": RATE[self.play], "play": self.play, "rest": round(self.rest, 3), **({"ways": list(self.ways)} if self.ways else {})}
        return entry


def for_bright_films(draw, colors: dict[str, str], tall: dict | None = None) -> list[dict]:
    """`forms` with the same drawing in dark lines; tall = place and size in a film for the phone"""
    def dark(t): return re.sub("|".join(colors), lambda found: colors[found[0]], draw(t))
    return [{"ratio": ratio, "isDark": True, "draw": dark, "suffix": "dark", **more} for ratio, more in ((16 / 9, {}), *([(9 / 16, tall)] if tall else []))] + ([{"ratio": 9 / 16, **tall}] if tall else [])


def with_forms(drawings: list[Drawing]) -> list[Drawing]:
    """The drawings and, as files of their own, their forms for other formats of the film"""
    result = []
    for drawing in drawings:
        result.append(drawing)
        seen = set()
        for form in drawing.more.get("forms", []):
            if "draw" not in form or form["suffix"] in seen: continue
            seen.add(form["suffix"])
            result.append(Drawing(f"{drawing.id}.{form['suffix']}", drawing.name, drawing.category, form["draw"], drawing.play, drawing.length, drawing.rest))
    return result


def catalogue():
    """`GRAPHICS, graphic = catalogue()` – every function under @graphic(…) is added to the list."""
    drawings: list[Drawing] = []

    def graphic(id, name, category, play=None, length=None, rest=None, ways=None, tags="", **more):
        assert category in CATEGORIES or category[:1].isupper(), category  # a name of your own, as the app shows it: "Święta"
        assert play in (None, *RATE), play
        def add(function):
            assert all(d.id != id for d in drawings), id
            drawings.append(Drawing(id, name, category, function, play, length or {"once": 1.2, "loop": 2, "backForth": 1.2, "whole": 3}.get(play, 0),
                                    rest if rest is not None else (0.0 if play == "loop" else 1.0), ways, tags.split(), more))
            return function
        return add
    return drawings, graphic


# MARK: Files

DRAW = """const {chromium} = require('playwright'); const fs = require('fs');
(async () => {
  const [folder, font, workers] = process.argv.slice(2);
  const heavy = fs.readFileSync(font).toString('base64');
  const jobs = fs.readdirSync(folder).filter(f => f.endsWith('.json')); const browser = await chromium.launch();
  await Promise.all([...Array(+workers)].map(async () => {
    const page = await browser.newPage();
    await page.setContent(`<style>@font-face{font-family:PackHeavy;src:url(data:font/ttf;base64,${heavy})}*{margin:0}body{line-height:0}svg{display:inline-block;vertical-align:top}</style><p style="font-family:PackHeavy">a</p><div id="all"></div>`);
    await page.evaluate(() => document.fonts.ready); await page.evaluate(() => document.querySelector('p').remove());
    for (let job; job = jobs.pop();) {
      const {width, height, columns, pictures} = JSON.parse(fs.readFileSync(folder + '/' + job, 'utf8'));
      const rows = Math.ceil(pictures.length / columns);
      await page.setViewportSize({width: width * columns, height: height * rows});
      await page.evaluate(([html, w]) => { const all = document.getElementById('all'); all.style.width = w + 'px'; all.innerHTML = html; }, [pictures.join(''), width * columns]);
      await page.screenshot({path: folder + '/' + job.replace('.json', '.png'), omitBackground: true});
    }
  }));
  await browser.close();
})();"""


def pictures(drawings: list[Drawing], font: Path, times=None) -> dict[str, tuple[Image.Image, list[Image.Image], int]]:
    """Drawing at rest, all pictures and the number of colours of every drawing."""
    import json
    result = {}
    with tempfile.TemporaryDirectory() as temporary:
        folder, sizes = Path(temporary), {}
        for drawing in drawings:
            moments = [drawing.rest, *((times or drawing.times) if drawing.play else [])]
            # All pictures stand on one page, so names inside them must differ.
            bodies = [re.sub(r'(\bid="|url\(#)', rf'\g<1>p{i}', drawing.draw(t)) for i, t in enumerate(moments)]
            width, height = map(int, re.search(r'width="(\d+)" height="(\d+)"', bodies[0]).groups())
            limit = FULL_AREA if drawing.more.get("isFullscreen") else AREA
            if drawing.play and width * height > limit:
                factor = math.sqrt(limit / (width * height))
                size, (width, height) = f'width="{width}" height="{height}"', (round(width * factor), round(height * factor))
                bodies = [body.replace(size, f'width="{width}" height="{height}"', 1) for body in bodies]
            columns = max(1, min(len(bodies), 4000 // width))
            sizes[drawing.id] = (width, height, columns, len(bodies), GLOW_COLORS if any("Gradient" in body for body in bodies) else COLORS)
            (folder / f"{drawing.id}.json").write_text(json.dumps({"width": width, "height": height, "columns": columns, "pictures": bodies}), encoding="utf-8")
        script = folder / "draw.js"
        script.write_text(DRAW, encoding="utf-8")
        subprocess.run(["node", str(script), str(folder), str(font), "3"], check=True)
        for name, (width, height, columns, count, colors) in sizes.items():
            sheet = Image.open(folder / f"{name}.png").convert("RGBA")
            cells = [sheet.crop((x := i % columns * width, y := i // columns * height, x + width, y + height)) for i in range(count)]
            result[name] = (cells[0], cells[1:], colors)
    return result


def save(rest: Image.Image, others: list[Image.Image], colors: int, target: Path) -> None:
    """Pictures that move share one palette: half the size, and what stands still stays exactly the same."""
    if not others:
        rest.save(target, "PNG", optimize=True)
        return
    import imagequant
    width, height = rest.size
    sheet = Image.new("RGBA", (width, height * (len(others) + 1)))
    for index, picture in enumerate([rest, *others]): sheet.paste(picture, (0, index * height))
    sheet = imagequant.quantize_pil_image(sheet, dithering_level=0, max_colors=colors, min_quality=0, max_quality=100).convert("RGBA")
    rest, *others = [sheet.crop((0, i * height, width, (i + 1) * height)) for i in range(len(others) + 1)]
    plain = io.BytesIO()
    rest.save(plain, "PNG", optimize=True)
    data = plain.getvalue()
    still, chunks = np.asarray(rest), b""
    for picture in others:
        rows, columns = np.where((np.asarray(picture) != still).any(2))
        body = struct.pack(">HH", 0, 0)
        if len(rows):
            left, top = int(columns.min()), int(rows.min())
            part = io.BytesIO()
            picture.crop((left, top, int(columns.max()) + 1, int(rows.max()) + 1)).save(part, "WEBP", lossless=True, quality=70, method=4)
            body = struct.pack(">HH", left, top) + part.getvalue()
        chunks += struct.pack(">I", len(body)) + b"kaDf" + body + struct.pack(">I", zlib.crc32(b"kaDf" + body))
    end = data.rindex(b"IEND") - 4
    target.write_bytes(data[:end] + chunks + data[end:])


def write(found: dict, folder: Path) -> None:
    """All files, on all processors"""
    with ProcessPoolExecutor() as pool:
        for job in [pool.submit(save, *parts, folder / f"{name}.png") for name, parts in found.items()]: job.result()


class Moving:
    """An older drawing of pack_themes that has learned to move: moving(play, …)(function)(colours…) → callable with t."""
    def __init__(self, function, arguments, options): (self.function, self.arguments, self.options) = (function, arguments, options)
    def __call__(self, t): return self.function(*self.arguments[0], t=t, **self.arguments[1])


def moving(play, length=None, rest=None, ways=None):
    """@moving("loop") above `def gear(color, t=0.0) -> str`: the call gear(STEEL) then gives a drawing that moves."""
    assert play in RATE, play
    def change(function):
        def make(*arguments, **more): return Moving(function, (arguments, more), {"play": play, "length": length or {"once": 1.2, "loop": 2, "backForth": 1.2, "whole": 3}[play], "rest": rest if rest is not None else (0.0 if play == "loop" else 1.0), "ways": ways})
        make.plain = function
        return make
    return change
