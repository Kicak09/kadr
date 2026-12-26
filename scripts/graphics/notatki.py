"""Grounds for words, the pack "Notatki i ramki": ten looks, each with the same ten forms, and plain shapes.

A form is an outline (points); a look paints any outline and says which letters belong to it. So a card of one look can
be exchanged for that of another in the film, and the words stay."""
import random

from .kit import *

GRAPHICS, graphic = catalogue()

INK, WHITE, YELLOW = "#1B1C1F", "#FFFFFF", "#FFC93C"
POP = {"entrance": "pop", "loop": "none", "exit": "fade", "length": .4, "strength": 1}
SOFT, FADE, DRAW = {**POP, "entrance": "soft"}, {**POP, "entrance": "fade"}, {**POP, "entrance": "drawRight", "length": .6}


# MARK: Outlines

def spread(points, step=9):
    """Points at even distances along a closed line"""
    result, points = [], [*points, points[0]]
    for a, b in zip(points, points[1:]):
        count = max(1, round(math.dist(a, b) / step))
        result += [(lerp(a[0], b[0], i / count), lerp(a[1], b[1], i / count)) for i in range(count)]
    return result


def box(x, y, w, h, r, tail=None):
    """Rounded box; tail = (side, place along that side, length)"""
    r, points = min(r, w / 2, h / 2), []
    for cx, cy, start in ((x + w - r, y + r, -90), (x + w - r, y + h - r, 0), (x + r, y + h - r, 90), (x + r, y + r, 180)):
        points += [(cx + r * cos((start + a) * pi / 180), cy + r * sin((start + a) * pi / 180)) for a in range(0, 91, 6)]
        if tail and tail[0] == "bottom" and start == 0:
            at = x + w * tail[1]
            points += [(at + 46, y + h), (at - 34, y + h + tail[2]), (at - 26, y + h)]
        if tail and tail[0] == "left" and start == 90:
            points += [(x, y + h / 2 + 34), (x - tail[2], y + h / 2), (x, y + h / 2 - 34)]
    return points


def round_line(points):
    """Soft line through the middles of all sides"""
    middle = [((a[0] + b[0]) / 2, (a[1] + b[1]) / 2) for a, b in zip(points, points[1:] + points[:1])]
    return f"M{middle[-1][0]:.1f} {middle[-1][1]:.1f}" + "".join(f"Q{p[0]:.1f} {p[1]:.1f} {m[0]:.1f} {m[1]:.1f}" for p, m in zip(points, middle)) + "Z"


def straight(points): return "M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in points) + "Z"
def moved(points, x, y): return [(a + x, b + y) for a, b in points]


def wobbly(points, seed, size=4.0, step=34):
    """As drawn by a steady but human hand"""
    noise = random.Random(seed)
    return [(x + noise.uniform(-size, size), y + noise.uniform(-size, size)) for x, y in spread(points, step)]


def torn(points, seed, size=5.0, sides="bottom"):
    """Torn edge at the given sides, cut elsewhere"""
    noise, low, high = random.Random(seed), min(y for _, y in points), max(y for _, y in points)
    drift, result = 0.0, []
    for x, y in spread(points, 8):
        drift = clamp(drift + noise.uniform(-size, size) * .7, -size * 2, size * 2)
        edge = ("bottom" in sides and y > high - 3) or ("top" in sides and y < low + 3)
        result.append((x + noise.uniform(-2, 2), y + drift + noise.uniform(-size, size) * .5) if edge else (x, y))
    return result


# MARK: Forms
# id: name, width, height, outline, room for the words (x, y, w, h), sample, size, extra style, place and size in the film

LIST = {"side": "leading", "listMark": "dot", "lineDelay": .6, "lineSpacing": 1.35}
FORMS = {
    "card": ("Karta", 960, 600, box(50, 50, 860, 490, 38), (120, 110, 720, 370), "Twój tekst", .13, {}, dict(scale=.62)),
    "tall": ("Wysoka kartka", 660, 880, box(50, 50, 560, 770, 34), (110, 130, 440, 610), "Twoja\nnotatka", .12, {}, dict(scale=.34, x=.26)),
    "bar": ("Pasek tytułu", 1240, 270, box(50, 50, 1140, 160, 28), (110, 66, 1020, 128), "Tytuł rozdziału", .1, {}, dict(scale=.66, y=.3)),
    "pill": ("Pigułka", 760, 230, box(50, 50, 660, 120, 60), (110, 62, 540, 96), "Krótkie hasło", .08, {}, dict(scale=.36, y=.3)),
    "bubble": ("Dymek", 860, 620, box(50, 50, 760, 420, 70, ("bottom", .24, 88)), (120, 100, 620, 320), "Co o tym\nmyślisz?", .11, {}, dict(scale=.42, x=.24, y=-.12)),
    "quote": ("Cytat", 1060, 640, box(50, 50, 960, 530, 34), (150, 190, 760, 320), "Zdanie, które warto\nzapamiętać", .1, {}, dict(scale=.66)),
    "list": ("Lista punkt po punkcie", 860, 800, box(50, 50, 760, 690, 38), (130, 130, 610, 530), "Pierwszy punkt\nDrugi punkt\nTrzeci punkt", .085, LIST, dict(scale=.44, x=.22)),
    "badge": ("Znaczek", 460, 460, box(50, 50, 350, 350, 175), (100, 100, 250, 250), "1", .16, {}, dict(scale=.2, x=-.3, y=-.12)),
    "photo": ("Ramka na zdjęcie z podpisem", 960, 860, box(50, 50, 860, 750, 26), (110, 666, 740, 104), "Podpis zdjęcia", .07, {}, dict(scale=.5)),
    "callout": ("Podpis ze strzałką", 800, 270, box(110, 50, 640, 160, 26, ("left", 0, 62)), (150, 66, 560, 128), "Nazwa", .08, {}, dict(scale=.34, x=.2)),
}
HOLE = (96, 96, 768, 540)


def mark(x, y, size, color, **more):
    """Opening quotation mark"""
    one = "M0 62C0 24 20 4 48 0V20C34 25 26 34 26 46H50V96H0Z"
    return group(path(one, color, **more) + group(path(one, color, **more), 64), x, y, scale=size / 96)


def tape(x, y, turn, color="#F1DFA8", w=170, h=48):
    teeth = "".join(f"L{w if i % 2 else w - 7} {h * i / 6:.1f}" for i in range(7)) + "".join(f"L{0 if i % 2 else 7} {h * i / 6:.1f}" for i in range(6, -1, -1))
    return group(path("M7 0" + teeth + "Z", color, fill_opacity=.86) + rect(8, 0, w - 16, h * .3, 0, "#FFFFFF", fill_opacity=.22), x - w / 2, y - h / 2, turn, (w / 2, h / 2))


def holed(d, form, look_radius=12):
    """The frame for a photo is open in the middle."""
    if form != "photo": return d, {}
    x, y, w, h = HOLE
    return d + straight(box(x, y, w, h, look_radius)[::-1]), {"fill_rule": "evenodd"}


# MARK: Looks

def clean(form, points, w, h):
    d, rule = holed(round_line(spread(points, 10)), form, 18)
    body = path(d, WHITE, **rule)
    if form == "bar": body += clip(path(d, "#000"), rect(50, 50, 22, 160, 0, YELLOW))
    if form == "card": body += rect(120, 88, 92, 10, 5, YELLOW)
    if form == "list": body += rect(130, 96, 92, 10, 5, YELLOW)
    if form == "quote": body += mark(150, 96, 74, YELLOW)
    if form == "badge": body = path(d, YELLOW)
    return shade(body, 12, 13, .28)


def paper(form, points, w, h):
    noise = random.Random(form)
    line = torn(points, form, 4, "bottom" if form not in ("bar", "pill", "badge") else "bottom top") if form != "badge" else wobbly(points, form, 3, 16)
    d, rule = holed(straight(line), form, 4)
    fibres = "".join(line_piece(noise, w, h) for _ in range(round(w * h / 5200)))
    ruled = "".join(rect(50, y, w - 100, 2.5, 0, "#C7B48C", fill_opacity=.4) for y in range(150, h - 70, 58)) if form in ("tall", "list") else ""
    edge = path(straight(moved(line, 0, 7)), "#DCCBA3", **({} if form != "photo" else {}))
    if form == "photo": edge = ""
    body = edge + path(d, "#F6ECD6", **rule) + clip(path(d, "#000", clip_rule="evenodd"), fibres + ruled)
    if form == "quote": body += mark(150, 98, 74, "#B4553A")
    body = shade(body, 10, 9, .34)
    if form in ("card", "quote", "photo", "tall"): body += tape(w / 2, 54, -3)
    if form == "list": body += tape(150, 62, -32, w=150) + tape(w - 150, 62, 30, w=150)
    return body


def line_piece(noise, w, h):
    x, y, turn, long = noise.uniform(40, w - 40), noise.uniform(40, h - 40), noise.uniform(0, 2 * pi), noise.uniform(6, 26)
    return line(x, y, x + long * cos(turn), y + long * sin(turn), noise.choice(("#C9B58B", "#FFFFFF", "#B59F74")), 1.6, stroke_opacity=.38)


def sticky(form, points, w, h, color="#FFE27A", dark="#EBC548"):
    """Paper that is glued at the top and lifts at the bottom"""
    if form in ("bubble", "callout", "badge", "pill"):
        d = straight(points)
        return shade(path(d, color) + clip(path(d, "#000"), rect(0, 50, w, 26, 0, dark, fill_opacity=.45)), 10, 9, .3)
    top, bottom, left, right = 50, h - 50, 50, w - 50
    d = f"M{left} {top}H{right}C{right - 2} {h * .5} {right - 4} {bottom - 60} {right - 10} {bottom - 22}C{w * .72} {bottom - 4} {w * .3} {bottom - 2} {left + 4} {bottom - 6}C{left - 2} {h * .6} {left} {h * .3} {left} {top}Z"
    under = path(f"M{left + 20} {bottom - 30}C{w * .4} {bottom + 8} {w * .8} {bottom + 16} {right - 2} {bottom + 4}L{right - 24} {bottom - 60}Z", "#000", fill_opacity=.13)
    global_blur = shade(under, 4, 12, .5) if form != "photo" else ""
    hole, rule = holed(d, form, 4)
    corner = path(f"M{right - 10} {bottom - 22}C{right - 60} {bottom - 14} {right - 90} {bottom - 10} {right - 120} {bottom - 9}C{right - 70} {bottom - 30} {right - 34} {bottom - 56} {right - 6} {bottom - 92}Z", dark)
    body = path(hole, color, **rule) + clip(path(hole, "#000", clip_rule="evenodd"), rect(left, top, w, 54, 0, dark, fill_opacity=.4) + corner)
    if form == "quote": body += mark(150, 122, 62, "#A87C00")
    return group(global_blur + shade(body, 5, 5, .22), 0, 0, {"card": -1.5, "tall": 1.6, "list": -1.2, "quote": 1, "photo": -1}.get(form, 0), (w / 2, h / 2))


def glass(form, points, w, h):
    global_id = f"g{form}"
    d, rule = holed(round_line(spread(points, 10)), form, 18)
    ramp = f'<linearGradient id="{global_id}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#FFFFFF" stop-opacity=".46"/><stop offset=".45" stop-color="#E6EEF8" stop-opacity=".26"/><stop offset="1" stop-color="#FFFFFF" stop-opacity=".36"/></linearGradient>'
    body = path(d, "#1B2431", fill_opacity=.34, **rule) + ramp + path(d, f"url(#{global_id})", **rule)
    sweep = path(f"M0 0H{w * .62}L{w * .3} {h}H0Z", WHITE, fill_opacity=.09)
    body += clip(path(d, "#000", clip_rule="evenodd"), sweep) + path(d, None, WHITE, 3.5, stroke_opacity=.8)
    if form == "quote": body += mark(150, 96, 74, WHITE, fill_opacity=.85)
    return body


def doodle(form, points, w, h):
    soft = 60 if form not in ("badge",) else 40
    first, second = wobbly(points, form + "a", 5, soft), wobbly(points, form + "b", 6, soft + 9)
    d, rule = holed(round_line(first), form, 4)
    body = path(d, "#FFFDF6", **rule) + path(round_line(first), None, INK, 7) + path(round_line(second), None, INK, 3.5, stroke_opacity=.75)
    if form == "photo": body += path(round_line(wobbly(box(*HOLE, 8), "hole", 4, 60)), None, INK, 6)
    if form == "quote": body += mark(150, 96, 74, "#E4572E")
    if form == "bar": body += path("M170 226C420 206 700 236 1060 214", None, "#E4572E", 9)
    if form == "card": body += "".join(line(*a, "#E4572E", 8) for a in ((872, 20, 886, 44), (916, 34, 904, 54), (944, 74, 922, 78)))
    if form == "badge": body += "".join(line(230 + 188 * cos(a), 230 + 188 * sin(a), 230 + 212 * cos(a), 230 + 212 * sin(a), "#E4572E", 8) for a in (-.95, -.7, -.45))
    return body


def pastel(form, points, w, h):
    color, deep = {"card": ("#CFE3D4", "#9CC4A8"), "tall": ("#F9D5C9", "#EBAA96"), "bar": ("#D9D3F0", "#B3A6E0"), "pill": ("#F9D5C9", "#EBAA96"), "bubble": ("#CBDFF2", "#97BEE2"), "quote": ("#F7E3B5", "#E8C46E"),
                   "list": ("#CBDFF2", "#97BEE2"), "badge": ("#F9D5C9", "#EBAA96"), "photo": ("#D9D3F0", "#B3A6E0"), "callout": ("#CFE3D4", "#9CC4A8")}[form]
    d, rule = holed(round_line(spread(points, 10)), form, 24)
    under = holed(round_line(spread(moved(points, 13, 15), 10)), form, 24)[0]
    body = path(under, deep, **rule) + path(d, color, **rule)
    if form == "quote": body += mark(150, 96, 74, deep)
    if form in ("card", "tall", "list"): body += clip(path(d, "#000"), circle(w - 80, 84, 120, deep, fill_opacity=.35) + circle(w - 190, 40, 56, WHITE, fill_opacity=.4))
    return body


def elegant(form, points, w, h):
    navy, gold = "#141B2B", "#D9B875"
    x0, y0, x1, y1 = min(p[0] for p in points), min(p[1] for p in points), max(p[0] for p in points), max(p[1] for p in points)
    inner = [(lerp(x, (x0 + x1) / 2, 28 / (x1 - x0)), lerp(y, (y0 + y1) / 2, 28 / (y1 - y0))) for x, y in points]
    d, rule = holed(straight(points), form, 0)
    body = path(d, navy, **rule) + path(straight(inner), None, gold, 3)
    if form == "photo": body += path(straight(box(HOLE[0] - 8, HOLE[1] - 8, HOLE[2] + 16, HOLE[3] + 16, 0)), None, gold, 2.5)
    if form in ("card", "tall", "quote", "list"):
        for x, y in ((x0 + 14, y0 + 14), (x1 - 14, y0 + 14), (x1 - 14, y1 - 14), (x0 + 14, y1 - 14)): body += circle(x, y, 19, navy) + path(f"M{x} {y - 13}L{x + 13} {y} {x} {y + 13} {x - 13} {y}Z", gold)
    if form == "quote": body += mark(w / 2 - 44, 104, 66, gold)
    return shade(body, 10, 11, .35)


def bold(form, points, w, h):
    color = {"card": "#FFD23F", "tall": "#7CC6FE", "bar": "#FF6B4A", "pill": "#8CE99A", "bubble": WHITE, "quote": "#FFB3D1", "list": WHITE, "badge": "#FF6B4A", "photo": "#FFD23F", "callout": "#8CE99A"}[form]
    d, rule = holed(straight(points), form, 0)
    under = holed(straight(moved(points, 18, 20)), form, 0)[0]
    body = path(under, INK, **rule) + path(d, color, INK, 9, **rule)
    if form == "quote": body += mark(150, 96, 74, INK)
    if form == "list": body += clip(path(d, "#000"), rect(50, 50, 760, 58, 0, "#FFD23F")) + line(50, 108, 810, 108, INK, 9) + "".join(circle(86 + 36 * i, 80, 9, INK) for i in range(3)) + path(d, None, INK, 9)
    return body


def news(form, points, w, h):
    noise, x0, x1 = random.Random(form + "n"), min(p[0] for p in points), max(p[0] for p in points)
    line_ = torn(points, form + "n", 6, "bottom top") if form != "badge" else torn(points, form + "n", 5, "")
    d, rule = holed(straight(line_), form, 0)
    grain = "".join(rect(noise.uniform(40, w - 40), noise.uniform(40, h - 40), noise.uniform(2, 4), noise.uniform(1.5, 3), 0, "#6E6A60", fill_opacity=.3) for _ in range(round(w * h / 3800)))
    # What was printed around the cut-out: grey lines at the edge
    column = "".join(rect(x, y, noise.uniform(20, 34), 6, 0, "#57534A", fill_opacity=.28) for x in (x0 + 6, x1 - 36) for y in range(66, h - 60, 20)) if form in ("card", "quote", "list", "tall") else ""
    body = path(straight(moved(line_, 0, 6)), "#FFFFFF") if form != "photo" else ""
    body += path(d, "#E9E4D6", **rule) + clip(path(d, "#000", clip_rule="evenodd"), grain + column)
    if form == "card": body += rect(120, 92, 720, 5, 0, INK) + rect(120, 101, 720, 2, 0, INK) + rect(120, 496, 720, 3, 0, INK)
    if form == "bar": body += rect(110, 66, 1020, 4, 0, INK) + rect(110, 192, 1020, 4, 0, INK)
    if form == "quote": body += mark(150, 96, 74, "#B3261E")
    return shade(body, 9, 8, .34)


def night(form, points, w, h):
    d, rule = holed(round_line(spread(points, 10)), form, 18)
    ramp = f'<linearGradient id="n{form}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#7C5CFF"/><stop offset=".5" stop-color="#3FA9F5"/><stop offset="1" stop-color="#3DE0C0"/></linearGradient>'
    body = ramp + path(d, "#14161C", **rule) + path(d, None, f"url(#n{form})", 6)
    if form in ("card", "list"): body += "".join(circle(100 + 34 * i, 92, 9, c) for i, c in enumerate(("#FF5F57", "#FEBC2E", "#28C840")))
    if form == "quote": body += mark(150, 96, 74, f"url(#n{form})")
    if form == "badge": body = ramp + path(d, f"url(#n{form})")
    return shade(body, 10, 12, .4)


# look: painter, name after the form, letters (font, weight, colour, size factor), radius factor, entrance, words that find it
LOOKS = {
    "clean": (clean, "czysta biel", ("Poppins SemiBold", 600, INK, .92), 1, POP, "czysty minimalistyczny biały nowoczesny"),
    "paper": (paper, "kremowy papier", ("Courier Prime", 600, "#3A2E22", .95), .12, SOFT, "papier kremowy vintage dziennik"),
    "sticky": (sticky, "żółta karteczka", ("Patrick Hand", 500, "#3A3115", 1.2), .1, POP, "karteczka przyklejana samoprzylepna żółta"),
    "glass": (glass, "szkło", ("Poppins SemiBold", 600, WHITE, .92), 1.1, FADE, "szkło przezroczysty matowy nowoczesny"),
    "doodle": (doodle, "rysowane ręcznie", ("Patrick Hand", 500, INK, 1.2), .8, DRAW, "rysowany odręczny szkic flamaster"),
    "pastel": (pastel, "pastele", ("League Spartan", 700, "#2E3440", 1.05), 1.5, POP, "pastelowy miękki delikatny kolorowy"),
    "elegant": (elegant, "granat i złoto", ("DM Serif Display", 500, "#F6E9CC", 1), 0, FADE, "elegancki złoty granatowy klasyczny"),
    "bold": (bold, "mocny kontur", ("Archivo Black", 800, INK, .88), 0, POP, "mocny kontur komiks wyrazisty"),
    "news": (news, "wycinek z gazety", ("Abril Fatface", 700, INK, .98), 0, SOFT, "gazeta wycinek nagłówek prasa"),
    "night": (night, "ciemny ekran", ("Montserrat", 700, WHITE, .92), 1, SOFT, "ciemny ekran technologia gradient"),
}
WORDS = {"card": "karta notatka tło pod tekst", "tall": "notatka kartka pionowa", "bar": "pasek nagłówek tytuł rozdział", "pill": "etykieta hasło pigułka", "bubble": "dymek pytanie rozmowa", "quote": "cytat myśl",
         "list": "lista punkty kroki", "badge": "numer krok kółko znaczek", "photo": "ramka zdjęcie podpis", "callout": "podpis strzałka wskazanie"}


PLACE = {"photo": "frames", "bar": "tags", "pill": "tags", "callout": "tags", "badge": "tags", "bubble": "bubbles"}


def colour(value):
    return {**{part: int(value[i:i + 2], 16) / 255 for part, i in (("red", 1), ("green", 3), ("blue", 5))}, "alpha": 1}


def words(w, h, room, sample, size, letters, extra, **more):
    """What the app has to know about the words of a drawing"""
    font, weight, color, factor = letters
    x, y, width, height = room
    style = {"fontID": font, "accentFontID": font, "weight": weight, "textColor": colour(color), "accentColor": colour(color), "size": round(size * factor, 4), "tracking": 0, "lineSpacing": 1.05,
             "shadowOpacity": 0, "backing": 0, "animation": "fadeLift", "emphasis": "keywords", **extra}
    return {"area": {"x": round(x / w, 4), "y": round(y / h, 4), "width": round(width / w, 4), "height": round(height / h, 4)}, "sample": sample, "style": style, **more}


def outline(form, factor):
    """The form with rounder or sharper corners"""
    x, y, w, h = {"badge": (50, 50, 350, 350), "callout": (110, 50, 640, 160)}.get(form, (50, 50, FORMS[form][1] - 100, {"bubble": 420}.get(form, FORMS[form][2] - 110)))
    radius = {"card": 38, "tall": 34, "bar": 28, "pill": 60, "bubble": 70, "quote": 34, "list": 38, "badge": 175, "photo": 26, "callout": 26}[form]
    keeps = form in ("badge", "pill") and factor > 0 or form == "badge"
    return box(x, y, w, h, radius if keeps else radius * factor, {"bubble": ("bottom", .24, 88), "callout": ("left", 0, 62)}.get(form))


def add(look, form):
    paint, suffix, letters, factor, entrance, tags = LOOKS[look]
    name, w, h, _, room, sample, size, extra, place = FORMS[form]
    points = outline(form, factor)
    if form == "badge" and look in ("clean", "night"): letters = (*letters[:2], INK if look == "clean" else WHITE, letters[3])
    if form == "bubble" and look == "elegant": points = outline(form, .3)
    graphic(f"{look}_{form}", f"{name}: {suffix}", PLACE.get(form, "cards"), animation=entrance, look=suffix, tags=f"{WORDS[form]} {tags}",
            text=words(w, h, room, sample, size, letters, extra), **place)(lambda t: svg(w, h, paint(form, points, w, h)))


for form in FORMS:
    for look in LOOKS: add(look, form)


# MARK: More notes to stick on

def note(key, name, color, dark, ink, pin=None, turn=0.0):
    def draw(t):
        body = sticky("tall", [], 620, 620, color, dark)
        if pin == "tape": body += tape(310, 56, -4, "#F4F1E4", 190, 52)
        if pin == "pin": body += ellipse(318, 84, 26, 9, "#000", fill_opacity=.25) + circle(310, 66, 27, "#D63A2F") + circle(301, 57, 9, WHITE, fill_opacity=.6)
        if pin == "clip": body += path("M286 112V38a24 24 0 0 1 48 0V128a34 34 0 0 1 -34 0", None, "#8A929C", 9)
        return svg(620, 620, group(body, 0, 0, turn, (310, 310)))
    graphic(key, name, "notes", animation=POP, tags="karteczka przyklejana notatka samoprzylepna kolorowa kwadratowa", scale=.3, x=.26, y=-.05,
            text=words(620, 620, (100, 140, 420, 370), "Zapamiętaj", .13, ("Patrick Hand", 500, ink, 1.1), {}))(draw)


note("note_pink", "Różowa karteczka", "#FFB5CB", "#E88CA8", "#4A1F2E", None, 1)
note("note_blue", "Błękitna karteczka z taśmą", "#A9D8F5", "#7CB8DE", "#173247", "tape", -2)
note("note_green", "Zielona karteczka z pinezką", "#C4E8A6", "#98C776", "#24380F", "pin", 1.5)
note("note_orange", "Pomarańczowa karteczka", "#FFC58F", "#EDA05C", "#4A2A0A", None, -2.5)
note("note_white", "Biała karteczka ze spinaczem", "#FBFAF4", "#DEDACB", "#2B2B28", "clip", 1)


@graphic("squared_note", "Kartka z zeszytu w kratkę", "notes", animation=SOFT, tags="zeszyt kratka szkoła notatka kartka pod tekst", scale=.4, x=.2,
         text=words(760, 900, (150, 130, 510, 640), "Notatka\nz lekcji", .12, ("Caveat Brush", 500, "#23408F", 1.1), {"side": "leading"}))
def squared_note(t):
    sheet = straight(torn(box(50, 50, 660, 790, 6), "zeszyt", 4, "bottom"))
    grid = "".join(line(x, 40, x, 860, "#A9C3E6", 2) for x in range(74, 720, 36)) + "".join(line(40, y, 720, y, "#A9C3E6", 2) for y in range(74, 860, 36))
    holes = "".join(circle(82, y, 13, "#000") for y in range(110, 800, 76))
    mask = f'<mask id="holes"><rect width="760" height="900" fill="#fff"/>{holes}</mask>'
    return svg(760, 900, mask + shade(f'<g mask="url(#holes)">{path(sheet, "#FDFDFB")}{clip(path(sheet, "#000"), grid + line(122, 40, 122, 860, "#E98A8A", 3))}</g>', 9, 9, .32))


@graphic("index_card", "Fiszka", "notes", animation=SOFT, tags="fiszka nauka linie definicja notatka", scale=.5,
         text=words(960, 600, (110, 190, 740, 300), "Pojęcie i jego\nkrótkie znaczenie", .09, ("Patrick Hand", 500, INK, 1.15), {}))
def index_card(t):
    body = rect(50, 50, 860, 490, 12, "#FFFEFA") + "".join(rect(50, y, 860, 2.5, 0, "#A8C4DC") for y in range(212, 530, 52)) + rect(50, 150, 860, 4, 0, "#E0605A")
    return svg(960, 600, shade(group(body, 0, 0, -1, (480, 300)), 9, 9, .32))


@graphic("clipboard", "Podkładka z klipsem", "notes", animation=SOFT, tags="podkładka klips plan lista zadania", scale=.36, x=.24,
         text=words(700, 900, (150, 210, 420, 540), "Plan dnia\nZadanie\nZadanie", .09, ("Poppins SemiBold", 600, INK, .9), LIST))
def clipboard(t):
    body = rect(50, 70, 600, 770, 34, "#B98350") + rect(50, 70, 600, 770, 34, None, "#8E5F34", 6) + rect(96, 130, 508, 664, 8, "#FDFCF8") + rect(96, 130, 508, 20, 0, "#000", fill_opacity=.1)
    clamp_ = path("M228 146V104Q228 86 246 86H292C292 34 408 34 408 86H454Q472 86 472 104V146Z", "#5E6670") + rect(228, 128, 244, 22, 6, "#434A53") + circle(350, 80, 16, "#B98350")
    return svg(700, 900, shade(body + clamp_, 10, 10, .35))


@graphic("polaroid_note", "Zdjęcie natychmiastowe z miejscem na podpis", "frames", animation=POP, tags="polaroid zdjęcie ramka podpis wspomnienie", scale=.34, x=.24,
         text=words(680, 800, (90, 590, 500, 130), "Podpis", .09, ("Marck Script", 500, "#2F3440", 1.1), {}))
def polaroid_note(t):
    d = straight(box(50, 50, 580, 690, 10)) + straight(box(90, 90, 500, 490, 2)[::-1])
    return svg(680, 800, group(shade(path(d, "#FBFAF6", fill_rule="evenodd"), 9, 10, .35) + rect(90, 90, 500, 490, 2, None, "#000", 3, stroke_opacity=.15), 0, 0, -2, (340, 400)))


@graphic("film_title_frame", "Ramka tytułowa na cały kadr", "frames", animation=FADE, tags="ramka tytuł kadr linia rozdział", isFullscreen=True,
         text=words(1600, 900, (300, 330, 1000, 240), "Tytuł rozdziału", .13, ("DM Serif Display", 500, WHITE, 1), {"shadowOpacity": .35}, followsTint=True))
def film_title_frame(t):
    return svg(1600, 900, back_plate(rect(70, 70, 1460, 760, 0, None, WHITE, 5) + "".join(line(*a, WHITE, 12) for a in ((70, 70, 170, 70), (70, 70, 70, 170), (1530, 70, 1430, 70), (1530, 70, 1530, 170), (70, 830, 170, 830), (70, 830, 70, 730), (1530, 830, 1430, 830), (1530, 830, 1530, 730))), 6, .3))


# MARK: Plain shapes

def star(n, big, small, turn=-90):
    return [(300 + (big if i % 2 == 0 else small) * cos((turn + 180 * i / n) * pi / 180), 300 + (big if i % 2 == 0 else small) * sin((turn + 180 * i / n) * pi / 180)) for i in range(2 * n)]


def many(n, r=236, turn=-90): return [(300 + r * cos((turn + 360 * i / n) * pi / 180), 300 + r * sin((turn + 360 * i / n) * pi / 180)) for i in range(n)]


HEART = "M300 520C120 400 60 310 60 214C60 128 126 74 196 74C244 74 282 100 300 138C318 100 356 74 404 74C474 74 540 128 540 214C540 310 480 400 300 520Z"
CLOUD = "M170 470C90 470 50 416 50 360C50 304 92 262 146 258C146 176 208 126 280 126C340 126 386 158 406 210C484 204 550 256 550 338C550 416 494 470 424 470Z"
BLOB = round_line([(300 + (232 + 17 * sin(2 * a + .6) + 13 * sin(3 * a)) * cos(a), 300 + (228 + 17 * sin(2 * a + .6) + 13 * sin(3 * a)) * sin(a)) for a in (2 * pi * i / 60 for i in range(60))])
SHAPES = {
    "circle": ("Koło", round_line(many(60, 242)), (125, 170, 350, 260)), "square": ("Kwadrat", round_line(box(64, 64, 472, 472, 40)), (110, 110, 380, 380)),
    "triangle": ("Trójkąt", round_line(spread([(300, 60), (556, 510), (44, 510)], 60)), (190, 300, 220, 170)), "hexagon": ("Sześciokąt", straight(many(6, 246, 0)), (140, 150, 320, 300)),
    "star": ("Gwiazda pięcioramienna", straight(star(5, 252, 122)), (195, 215, 210, 170)), "burst": ("Gwiaździsta odznaka", straight(star(18, 250, 218)), (130, 170, 340, 260)),
    "heart": ("Serce", HEART, (150, 160, 300, 190)), "cloud": ("Chmurka", CLOUD, (130, 220, 340, 200)), "blob": ("Miękka plama", BLOB, (120, 170, 350, 260)),
    "diamond": ("Romb", straight(many(4, 252)), (180, 210, 240, 180)), "shield": ("Tarcza", "M300 48C370 96 450 112 528 112V290C528 420 420 510 300 556C180 510 72 420 72 290V112C150 112 230 96 300 48Z", (130, 170, 340, 230)),
}


def shape(key, name, d, room, is_filled):
    def draw(t):
        body = path(d, "#4F7CFF") if is_filled else back_plate(path(d, None, WHITE, 14), 8, .3)
        return svg(600, 600, body)
    graphic(f"shape_{key}" if is_filled else f"outline_{key}", name if is_filled else f"{name}: sam kontur", "shapes", animation=POP if is_filled else DRAW, isColorful=False, tags="kształt figura prosty kolor tło pod tekst " + ("pełny" if is_filled else "kontur obrys linia"),
            scale=.26, x=.26, y=-.05, text=words(600, 600, room, "Tekst", .1, ("League Spartan", 700, WHITE, 1), {}, **({} if is_filled else {"followsTint": True})))(draw)


for key, (name, d, room) in SHAPES.items():
    shape(key, name, d, room, True)
    shape(key, name, d, room, False)


@graphic("ribbon", "Wstęga na tytuł", "tags", animation=POP, isColorful=False, tags="wstęga szarfa baner tytuł kształt", scale=.5, y=-.2,
         text=words(1000, 280, (190, 72, 620, 112), "Tytuł", .09, ("League Spartan", 700, WHITE, 1), {}))
def ribbon(t):
    tails = path("M40 104H220V244H40L84 174Z", "#3559C9") + path("M960 104H780V244H960L916 174Z", "#3559C9")
    folds = path("M160 200H220V244Z", "#1F3787") + path("M840 200H780V244Z", "#1F3787")
    return svg(1000, 280, shade(tails + folds + rect(160, 56, 680, 144, 4, "#4F7CFF"), 7, 7, .3))


# MARK: Quiet elements of spoken essays: lines, panels and shades, drawn over the whole picture

ESSAY = "esej kino spokojny minimalistyczny"
SERIF, SANS = ("DM Serif Display", 500, WHITE, 1), ("Poppins SemiBold", 600, WHITE, .92)
LEFT = {"side": "leading"}


def whole(key, name, place, body, room, sample, size, letters, extra=None, tags="", animation=FADE, **more):
    """An element with its place in the whole picture"""
    graphic(key, name, place, animation=animation, isFullscreen=True, look="cienkie linie", tags=f"{ESSAY} {tags}", text=words(1600, 900, room, sample, size, letters, {"shadowOpacity": .3, **(extra or {})}, **more))(lambda t: svg(1600, 900, body))


def ramp(key, stops, x1=0, y1=0, x2=0, y2=1):
    return f'<linearGradient id="{key}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}">' + "".join(f'<stop offset="{at}" stop-color="{color}" stop-opacity="{strength}"/>' for at, color, strength in stops) + "</linearGradient>"


def thin(*parts): return back_plate("".join(parts), 5, .28)


whole("shade_bottom", "Przyciemnienie od dołu", "cinema", ramp("sb", ((0, "#000", 0), (.5, "#000", .3), (1, "#000", .82))) + rect(0, 380, 1600, 520, 0, "url(#sb)"), (160, 640, 1280, 180), "Jedno spokojne zdanie", .07, SERIF, tags="cień gradient napis dół czytelny")
whole("shade_left", "Przyciemnienie od lewej", "cinema", ramp("sl", ((0, "#000", .85), (.55, "#000", .5), (1, "#000", 0)), 0, 0, 1, 0) + rect(0, 0, 1000, 900, 0, "url(#sl)"), (110, 220, 620, 460), "Myśl obok\nrozmówcy", .1, SERIF, LEFT, tags="cień gradient bok tekst obok twarzy")
whole("shade_right", "Przyciemnienie od prawej", "cinema", ramp("sr", ((0, "#000", 0), (.45, "#000", .5), (1, "#000", .85)), 0, 0, 1, 0) + rect(600, 0, 1000, 900, 0, "url(#sr)"), (880, 220, 620, 460), "Myśl obok\nrozmówcy", .1, SERIF, LEFT, tags="cień gradient bok tekst obok twarzy")
whole("dim_all", "Ciemna zasłona na cały kadr", "cinema", rect(0, 0, 1600, 900, 0, "#0B0D12", fill_opacity=.68), (200, 270, 1200, 360), "Najważniejsze\npytanie", .15, SERIF, tags="zasłona przyciemnienie tytuł pytanie")
whole("letterbox", "Kinowe pasy z napisem", "cinema", rect(0, 0, 1600, 112, 0, "#000") + rect(0, 788, 1600, 112, 0, "#000"), (200, 806, 1200, 76), "Krótki podpis sceny", .045, SERIF, tags="pasy kinowe format czarne panorama")
whole("line_quote", "Cytat z pionową linią", "marks", thin(rect(190, 270, 8, 360, 4, WHITE)), (236, 270, 1120, 360), "Zdanie, przy którym\nwarto się zatrzymać", .1, SERIF, LEFT, "cytat linia pionowa", DRAW, followsTint=True)
whole("line_chapter", "Rozdział z cienką linią", "marks", thin(rect(620, 560, 360, 4, 2, WHITE), circle(800, 562, 9, WHITE)), (240, 330, 1120, 190), "Rozdział pierwszy", .12, SERIF, None, "rozdział linia tytuł", FADE, followsTint=True)
whole("line_lower", "Dolny podpis z linią", "marks", thin(rect(110, 690, 6, 104, 3, YELLOW)), (140, 690, 700, 104), "Imię i nazwisko", .055, SANS, LEFT, "podpis osoby dolny belka imię", SOFT)
whole("line_two", "Tytuł między dwiema liniami", "marks", thin(rect(420, 300, 760, 3, 1, WHITE), rect(420, 597, 760, 3, 1, WHITE)), (300, 330, 1000, 240), "Pytanie dnia", .13, SERIF, None, "tytuł linie góra dół", DRAW, followsTint=True)
whole("line_note", "Dopisek z linią do rogu", "marks", thin(path("M1010 330L1120 230H1490", None, WHITE, 4), circle(1010, 330, 11, WHITE)), (1130, 140, 360, 80), "Krótki dopisek", .045, SANS, None, "wskazanie linia opis punkt", DRAW, followsTint=True)
for key, name, paint, edge, letters in (("white", "biały", "#FFFFFF", None, ("Poppins SemiBold", 600, INK, .92)), ("dark", "ciemny", "#14161C", None, SANS), ("paper", "kremowy", "#F6ECD6", "#DCCBA3", ("DM Serif Display", 500, "#3A2E22", 1))):
    whole(f"panel_{key}", f"Panel z boku: {name}", "cards", rect(960, 0, 640, 900, 0, paint) + (rect(960, 0, 8, 900, 0, edge) if edge else rect(960, 0, 8, 900, 0, YELLOW)), (1040, 150, 490, 600), "Pierwszy krok\nDrugi krok\nTrzeci krok", .065, letters, {**LIST, "shadowOpacity": 0}, "panel bok pół ekranu lista notatki", SOFT)
whole("frame_thin", "Cienka ramka na cały kadr", "frames", thin(rect(56, 56, 1488, 788, 0, None, WHITE, 4)), (240, 700, 1120, 90), "Miejsce i czas", .045, SERIF, None, "ramka cienka linia", FADE, followsTint=True)
for key, name, paint, ink in (("white", "biała", "#FFFFFF", INK), ("cream", "kremowa", "#F3E8D2", "#3A2E22"), ("black", "czarna", "#0F1013", WHITE)):
    d = "M0 0H1600V900H0Z" + round_line(spread(box(70, 60, 1460, 690, 34), 10)[::-1])
    whole(f"frame_card_{key}", f"Film w ramce z podpisem: {name}", "frames", path(d, paint, fill_rule="evenodd"), (240, 772, 1120, 96), "Podpis pod filmem", .05, ("DM Serif Display", 500, ink, 1), {"shadowOpacity": 0}, "ramka zaokrąglona film w środku podpis passepartout")


def marker(key, name, body, letters, tags):
    graphic(key, name, "marks", animation=DRAW, isColorful=False, look="cienkie linie", tags=f"{ESSAY} {tags}", scale=.5, text=words(1000, 260, (90, 50, 820, 140), "ważne słowo", .1, letters, {}))(lambda t: svg(1000, 260, body))


marker("word_marker", "Słowo w zakreślaczu", path("M52 62C300 44 700 52 952 46L958 128C955 160 960 182 948 200C700 206 320 198 60 212C46 170 58 110 52 62Z", YELLOW, fill_opacity=.92), ("DM Serif Display", 500, INK, 1), "zakreślacz słowo kluczowe marker wyróżnienie")
marker("word_underline", "Słowo z podkreśleniem", thin(path("M92 214C320 190 640 192 908 204C700 206 480 212 330 228", None, YELLOW, 11)), ("DM Serif Display", 500, WHITE, 1), "podkreślenie słowo kluczowe linia")
marker("word_box", "Słowo w ramce", thin(rect(40, 36, 920, 172, 0, None, WHITE, 6)), ("Poppins SemiBold", 600, WHITE, .92), "ramka słowo pojęcie prostokąt")


# MARK: Arrows without a style of their own

def arrow(key, name, line_, head, size=(700, 400), width=13):
    graphic(key, name, "arrows", animation=DRAW, isColorful=False, look="cienkie linie", tags="strzałka wskazanie prosta czysta kierunek", scale=.26, x=.1, y=-.05)(lambda t: svg(*size, thin(path(line_, None, WHITE, width), path(head, None, WHITE, width))))


arrow("arrow_clean", "Czysta strzałka", "M60 100H630", "M560 36L632 100 560 164", (700, 200))
arrow("arrow_curve", "Strzałka łukiem", "M60 330C120 130 360 60 610 150", "M526 68L616 152 500 196")
arrow("arrow_down", "Strzałka w dół", "M150 50V530", "M70 450L150 532 230 450", (300, 600))
arrow("arrow_turn", "Strzałka z zakrętem", "M60 70H470Q540 70 540 140V320", "M462 250L540 330 618 250")
arrow("arrow_back", "Strzałka powrotu", "M620 320V170Q620 100 550 100H90", "M160 34L86 100 160 166")
arrow("arrow_both", "Strzałka w obie strony", "M66 100H634", "M136 36L64 100 136 164M564 36L636 100 564 164", (700, 200))
arrow("arrow_loop", "Strzałka z pętlą", "M50 270C180 330 340 300 360 180C374 90 260 80 262 170C266 300 480 300 630 170", "M530 160L634 166 606 266")
