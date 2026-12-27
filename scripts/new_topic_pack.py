#!/usr/bin/env python3
"""One call makes a topic pack that is imported by hand on the iPad: Packs/dodatkowe/<id>.kadrpack

    python3 scripts/new_topic_pack.py <folder with fonts> <id> "<Name>" "<Category>" <drawings.py | folder with .svg/.png> ["<About>"]

Category: any words, shown in the app under exactly this name ("Święta").
A module of drawings is written like those in scripts/graphics: `from graphics.kit import *`, `GRAPHICS, graphic = catalogue()`,
@graphic(id, name, category, …) above a function of t that returns svg(…). A category with a capital letter stays; known ones ("objects") become the category of this call.
In a folder the file name is the name in the app: "Choinka z lampkami.svg"."""
import base64
import importlib.util
import re
import sys
import unicodedata
from pathlib import Path

from PIL import Image

import build_pack
from graphics import kit


def from_module(file: Path) -> list[kit.Drawing]:
    spec = importlib.util.spec_from_file_location(file.stem, file)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module.GRAPHICS


def from_folder(folder: Path, category: str) -> list[kit.Drawing]:
    result = []
    for file in sorted(folder.iterdir()):
        name = unicodedata.normalize("NFC", file.stem)
        if file.suffix.lower() == ".svg":
            picture = file.read_text(encoding="utf-8")
            picture = picture[picture.index("<svg"):]
            head = picture[:picture.index(">")]
            if not re.search(r' width="\d+" height="\d+"', head):
                box = re.search(r'viewBox="[\d.-]+[ ,]+[\d.-]+[ ,]+([\d.]+)[ ,]+([\d.]+)"', head)
                assert box, f"{file.name}: no viewBox"
                scale = 800 / max(float(box[1]), float(box[2]))
                picture = re.sub(r'\s(width|height)="[^"]*"', "", head).replace("<svg", f'<svg width="{round(float(box[1]) * scale)}" height="{round(float(box[2]) * scale)}"', 1) + picture[len(head):]
        elif file.suffix.lower() == ".png":
            width, height = Image.open(file).size
            picture = kit.svg(width, height, f'<image width="{width}" height="{height}" href="data:image/png;base64,{base64.b64encode(file.read_bytes()).decode()}"/>')
        else: continue
        plain = unicodedata.normalize("NFKD", name.lower().replace("ł", "l")).encode("ascii", "ignore").decode()
        result.append(kit.Drawing(re.sub(r"\W+", "_", plain).strip("_"), name, category, lambda t, picture=picture: picture, tags=name.lower().split(), more={"scale": .28}))
    return result


def main() -> None:
    fonts, id, name, category, source = Path(sys.argv[1]), *sys.argv[2:5], Path(sys.argv[5])
    assert re.fullmatch(r"[a-z0-9_]+", id) and id not in build_pack.BASE, "id: small letters, digits and _, and not that of a pack of the app"
    drawings = from_folder(source, category) if source.is_dir() else from_module(source)
    assert drawings, f"nothing to draw in {source}"
    items = [(drawing, build_pack.softly({**drawing.entry(), **({} if drawing.category[:1].isupper() else {"category": category})})) for drawing in drawings]
    print(build_pack.topic_pack(id, name, sys.argv[6] if len(sys.argv) > 6 else f"Grafiki na temat: {category}.", items, fonts))


if __name__ == "__main__":
    main()
