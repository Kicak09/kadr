#!/usr/bin/env python3
"""Draws the scenes of the templates and reports drawings that cover a title or the captions, or lie under the buttons of a phone app;
and charts that the app cannot draw.

    python3 scripts/check_templates.py <folder for pictures> [theme …]
"""
import io
import json
import sys
import zipfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
SHAPES = {"wide": (960, 540, 0.05, 0.05), "tall": (540, 960, 0.06, 0.12)}
# What the buttons of the phone apps cover: top, bottom, left, right
SAFE = {"wide": (0, 1, 0, 1), "tall": (0.14, 0.80, 0.0, 0.88)}


def font(archive, pack, style, size):
    for item in pack["fonts"]:
        if item["name"] == style["fontID"]:
            result = ImageFont.truetype(io.BytesIO(archive.read(item["file"])), size)
            break
    else:
        file = ROOT / "Kadr/Resources/Fonts" / (style["fontID"].replace(" ", "") + ".ttf")
        result = ImageFont.truetype(str(file), size) if file.exists() else ImageFont.load_default(size)
    try:
        axes = result.get_variation_axes()
        names = [axis["name"].decode() if isinstance(axis["name"], bytes) else axis["name"] for axis in axes]
        result.set_variation_by_axes([style.get("weight", 400) if "eight" in name else axis["default"] for name, axis in zip(names, axes)])
    except (OSError, NotImplementedError):
        pass
    return result


def lines(draw, words, style, face, room):
    result = []
    for paragraph in words.split("\n"):
        line = ""
        for word in paragraph.split():
            if line and draw.textlength(f"{line} {word}", font=face) > room:
                result.append(line)
                line = word
            else:
                line = f"{line} {word}".strip()
        result.append(line)
    return result


def beside(archive, pack, template, graphic, size, wide, high):
    """OverlayClip.stand(beside:isLeading:in:_:) does the same in the app."""
    width, height, leading, trailing = size
    near = [t for t in template["titles"] if t["scene"] == graphic["scene"]]
    title = min(near, key=lambda t: abs(t["offset"] - graphic["offset"]))
    style = next(t["style"] for t in pack["titles"] if t["id"] == title["titleID"])
    points = style["size"] * min(width, height)
    face = font(archive, pack, style, max(6, int(points)))
    words = title["text"].upper() if style.get("isUppercase") else title["text"]
    draw = ImageDraw.Draw(Image.new("RGB", (8, 8)))
    rows = lines(draw, words, style, face, width * (1 - 2 * max(leading, trailing)) * style.get("wrapWidth", 0.92))
    long, tall, gap = max(draw.textlength(row, font=face) for row in rows), points * 1.15 * len(rows), 0.014 * min(width, height)
    is_leading = style.get("side") == "leading"
    first, middle = width * leading if is_leading else (width - long) / 2, style.get("verticalPosition", 0.7) * height
    if style.get("boxColor"): first, long = first - points * 0.2, long + points * 0.4
    left, top = first - gap - wide, middle - high / 2
    if height > width: top = max(top, 0.14 * height)
    if left < 0.02 * width:
        left, top = first if is_leading else (width - wide) / 2, middle - tall / 2 - gap - high
        if top < (0.14 if height > width else 0.03) * height: top = middle + tall / 2 + gap
    return left, top


def scene(archive, pack, template, graphic, size):
    """- Returns: the picture and the share of the drawing that lies on words"""
    width, height, leading, trailing = size
    picture = Image.new("RGB", (width, height), (92, 98, 104))
    draw = ImageDraw.Draw(picture)
    item = {g["id"]: g for g in pack["graphics"]}[graphic["graphicID"]]
    scale, x, y = (graphic.get(key, item.get(key, usual)) for key, usual in (("scale", 0.4), ("x", 0), ("y", 0)))
    drawing = Image.open(io.BytesIO(archive.read(item["file"]))).convert("RGBA")
    if item.get("isFullscreen"):
        box = (0, 0, width, height)
    else:
        aspect = drawing.width / drawing.height
        wide = min(width * scale, height * min(scale, 0.62) * aspect)
        high = wide / aspect
        left, top = (width - wide) / 2 + x * width, max(height * 0.42 - high / 2, height * 0.06) + y * height
        if height > width and graphic["graphicID"] != "garland" and scale < 0.9:
            # OverlayClip.keepClear(of:_:) does the same in the app.
            left += max(min(0, 0.88 * width - wide - left), 0.02 * width - left)
            top += max(min(0, 0.80 * height - high - top), 0.14 * height - top)
        if graphic.get("isBesideTitle"): left, top = beside(archive, pack, template, graphic, size, wide, high)
        box = (left, top, left + wide, top + high)
    fitted = drawing.resize((max(1, int(box[2] - box[0])), max(1, int(box[3] - box[1]))))
    layer = Image.new("RGBA", picture.size)
    layer.paste(fitted, (int(box[0]), int(box[1])))
    ink = layer.getchannel("A").point(lambda value: 255 if value > 60 else 0)
    picture.paste(layer, (0, 0), layer)
    covered = 0
    styles = {t["id"]: t["style"] for t in pack["titles"]}
    end = graphic["offset"] + (graphic["duration"] or 999)
    for title in template["titles"]:
        if title["scene"] != graphic["scene"] or title["offset"] >= end or graphic["offset"] >= title["offset"] + title["duration"]: continue
        style = styles[title["titleID"]]
        points = style["size"] * min(width, height)
        face = font(archive, pack, style, max(6, int(points)))
        words = title["text"].upper() if style.get("isUppercase") else title["text"]
        rows = lines(draw, words, style, face, width * (1 - 2 * max(leading, trailing)) * style.get("wrapWidth", 0.92))
        step = points * 1.15
        middle = style.get("verticalPosition", 0.7) * height
        for index, row in enumerate(rows):
            long = draw.textlength(row, font=face)
            left = width * leading if style.get("side") == "leading" else (width - long) / 2
            top = middle - step * len(rows) / 2 + step * index
            place = (left, top, left + long, top + step)
            if not item.get("isFullscreen"):
                part = ink.crop(tuple(int(v) for v in place))
                covered = max(covered, sum(part.histogram()[200:]) / max(1, part.width * part.height))
            color = tuple(int(style["textColor"][key] * 255) for key in ("red", "green", "blue"))
            if style.get("boxColor"): draw.rectangle(place, fill=tuple(int(style["boxColor"][key] * 255) for key in ("red", "green", "blue")))
            draw.text((left, top), row, font=face, fill=color)
    # The captions of the style belong to every scene.
    recipe = next((style for style in pack["styles"] if style["id"] == template.get("styleID")), None)
    under = 0
    if recipe and not item.get("isFullscreen"):
        style = recipe["captionStyle"]
        points = style["size"] * min(width, height)
        wide = width * (1 - 2 * max(leading, trailing)) * style.get("wrapWidth", 0.92)
        middle = style.get("verticalPosition", 0.7) * height
        place = ((width - wide) / 2, middle - points * 1.25, (width + wide) / 2, middle + points * 1.25)
        part = ink.crop(tuple(int(v) for v in place))
        under = sum(part.histogram()[200:]) / max(1, part.width * part.height)
        draw.rectangle(place, outline=(240, 200, 60))
    outside = not item.get("isFullscreen") and graphic["graphicID"] != "garland" and (box[0] < 0 or box[1] < 0 or box[2] > width or box[3] > height)
    safe = SAFE["tall" if height > width else "wide"]
    seen = ink.getbbox() or (0, 0, 0, 0)
    is_hidden = not item.get("isFullscreen") and graphic["graphicID"] != "garland" and (seen[1] < safe[0] * height - 2 or seen[3] > safe[1] * height + 2 or seen[2] > safe[3] * width + 2)
    return picture, covered, outside, under, is_hidden


# Kinds that the app can draw from values, and how many values each takes (ChartSpec.swift)
CHARTS = {"number": (1, 1), "ring": (1, 1), "progress": (1, 1), "battery": (1, 1), "pie": (2, 8), "bars": (2, 8), "rows": (2, 8), "line": (2, 8), "comparison": (2, 4),
          "axis": (2, 8), "steps": (2, 5), "map": (3, 7), "venn": (2, 3)}


def wrong_chart(graphic) -> str | None:
    """What the app could not draw"""
    chart = graphic.get("chart")
    if chart is None: return None
    if chart.get("kind") not in CHARTS: return f"unknown kind {chart.get('kind')!r}"
    low, high = CHARTS[chart["kind"]]
    values = [item["value"] if isinstance(item, dict) else item for item in chart.get("values", [])]
    if not low <= len(values) <= high: return f"{len(values)} values"
    if chart["kind"] not in ("line", "bars") and min(values) < 0: return "below zero"
    if "second" in chart and (chart["kind"] != "line" or len(chart["second"]) != len(values)): return "second line does not fit"
    if chart.get("highlight", 0) not in range(-1, len(values)): return "highlight outside of the values"
    if chart.get("ground", "none") not in ("none", "dark", "light"): return f"unknown ground {chart['ground']!r}"
    return "has a baked movement as well" if "object" in graphic else None


def main() -> int:
    target = Path(sys.argv[1])
    problems = 0
    for name in sys.argv[2:] or [p.stem for p in sorted((ROOT / "Packs").glob("*.kadrpack"))]:
        archive = zipfile.ZipFile(ROOT / "Packs" / f"{name}.kadrpack")
        pack = json.loads(archive.read("pack.json"))
        for graphic in pack["graphics"]:
            if wrong := wrong_chart(graphic):
                problems += 1
                print(f"{name} {graphic['id']}: {wrong}")
        for template in pack.get("templates", []):
            for missing in {place["graphicID"] for place in template["graphics"]} - {graphic["id"] for graphic in pack["graphics"]}:
                problems += 1
                print(f"{name} {template['id']}: no graphic {missing}")
        cells = []
        for template in pack.get("templates", []):
            for graphic in template["graphics"]:
                if graphic["graphicID"] == "progress": continue
                for shape in (["tall"] if template.get("aspect") == "reels" else ["wide", "tall"]):
                    picture, covered, outside, under, is_hidden = scene(archive, pack, template, graphic, SHAPES[shape])
                    if covered > 0.02 or outside or under > 0.002 or is_hidden:
                        problems += 1
                        print(f"{name} {template['id']} {graphic['graphicID']} {shape}: {covered:.0%} of the words covered{', outside of the picture' if outside else ''}{f', {under:.0%} of the captions' if under > 0.002 else ''}{', under the buttons of the phone' if is_hidden else ''}")
                    if graphic.get("isBesideTitle"):
                        # The step gets a real name.
                        renamed = {**template, "titles": [{**t, "text": "Wybór suchego drewna"} if t["scene"] == graphic["scene"] else t for t in template["titles"]]}
                        named, hidden, away, _, _ = scene(archive, pack, renamed, graphic, SHAPES[shape])
                        if hidden > 0.02 or away:
                            problems += 1
                            print(f"{name} {template['id']} {graphic['graphicID']} {shape}, long name: {hidden:.0%} of the words covered")
                        cells.append(named.resize((named.width // 3, named.height // 3)))
                    cells.append(picture.resize((picture.width // 3, picture.height // 3)))
        if cells:
            sheet = Image.new("RGB", (4 * 328, -(-len(cells) // 4) * 328), "black")
            for index, cell in enumerate(cells): sheet.paste(cell, (index % 4 * 328, index // 4 * 328))
            sheet.save(target / f"scenes-{name}.png")
    print(problems, "problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
