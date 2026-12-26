#!/usr/bin/env python3
"""Draws the scenes of the templates and reports drawings that cover a title.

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
    outside = not item.get("isFullscreen") and graphic["graphicID"] != "garland" and (box[0] < 0 or box[1] < 0 or box[2] > width or box[3] > height)
    return picture, covered, outside


def main() -> int:
    target = Path(sys.argv[1])
    problems = 0
    for name in sys.argv[2:] or [p.stem for p in sorted((ROOT / "Packs").glob("*.kadrpack"))]:
        archive = zipfile.ZipFile(ROOT / "Packs" / f"{name}.kadrpack")
        pack = json.loads(archive.read("pack.json"))
        cells = []
        for template in pack.get("templates", []):
            for graphic in template["graphics"]:
                if graphic["graphicID"] == "progress": continue
                for shape in (["tall"] if template.get("aspect") == "reels" else ["wide", "tall"]):
                    picture, covered, outside = scene(archive, pack, template, graphic, SHAPES[shape])
                    if covered > 0.02 or outside:
                        problems += 1
                        print(f"{name} {template['id']} {graphic['graphicID']} {shape}: {covered:.0%} of the words covered{', outside of the picture' if outside else ''}")
                    cells.append(picture.resize((picture.width // 3, picture.height // 3)))
        if cells:
            sheet = Image.new("RGB", (4 * 328, -(-len(cells) // 4) * 328), "black")
            for index, cell in enumerate(cells): sheet.paste(cell, (index % 4 * 328, index // 4 * 328))
            sheet.save(target / f"scenes-{name}.png")
    print(problems, "problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
