"""Contact sheet of drawings: python3 scripts/show_graphics.py <fonts folder> <target.png> <pack> [id…]
Each row: the drawing at rest on white, black and a busy ground, then six moments of its movement."""
import importlib
import sys
from pathlib import Path

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).parent))
from graphics import kit

SIDE = 150


def main() -> None:
    fonts, target, pack, wanted = Path(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4:]
    drawings = [d for d in importlib.import_module(f"graphics.{pack}").GRAPHICS if not wanted or d.id in wanted]
    moments = [0, .15, .3, .5, .7, 1]
    found = kit.pictures(drawings, fonts / "ArchivoBlack-Regular.ttf", moments)
    busy = Image.effect_noise((SIDE, SIDE), 90).convert("RGB").resize((SIDE // 6, SIDE // 6)).resize((SIDE, SIDE))
    grounds = [Image.new("RGB", (SIDE, SIDE), c) for c in ("white", "black")] + [busy] + [Image.new("RGB", (SIDE, SIDE), "#6F7B70")] * 6
    columns = 2 if len(drawings) > 8 else 1
    rows = -(-len(drawings) // columns)
    sheet = Image.new("RGB", (columns * (9 * SIDE + 20), rows * (SIDE + 22)), "#333333")
    pen = ImageDraw.Draw(sheet)
    for index, drawing in enumerate(drawings):
        left, top = index // rows * (9 * SIDE + 20), index % rows * (SIDE + 22)
        rest, others, _ = found[drawing.id]
        pen.text((left + 4, top + 4), f"{drawing.id}  {drawing.category}  {drawing.play or 'still'}", fill="white")
        for column, picture in enumerate([rest] * 3 + others):
            small = picture.copy()
            small.thumbnail((SIDE - 6, SIDE - 6))
            cell = grounds[column].copy()
            cell.paste(small, ((SIDE - small.width) // 2, (SIDE - small.height) // 2), small)
            sheet.paste(cell, (left + column * SIDE, top + 20))
    sheet.save(target)
    print(target, len(drawings), "drawings")


if __name__ == "__main__":
    main()
