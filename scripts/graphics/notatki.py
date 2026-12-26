"""Grounds for words, the pack "Notatki i ramki": ten looks, plain shapes, and the quiet lines and panels of spoken essays.

One unit of a drawing is one pixel of a film of 1080 lines. So corners, lines, margins and shadows are the same in every
form, and nothing is stretched: what covers the whole picture is drawn again for every format, white lines also in dark."""
import random

from .kit import *

GRAPHICS, graphic = catalogue()

INK, WHITE, CREAM, ACCENT = "#1B1C1F", "#FFFFFF", "#F4F1EA", "#E8C15A"
POP = {"entrance": "pop", "loop": "none", "exit": "fade", "length": .4, "strength": 1}
SOFT, FADE, DRAW = {**POP, "entrance": "soft"}, {**POP, "entrance": "fade"}, {**POP, "entrance": "drawRight", "length": .6}
MARGIN = 60  # room for the shadow around every form
TALL = 9 / 16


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
            points += [(at + 34, y + h), (at - 26, y + h + tail[2]), (at - 18, y + h)]
        if tail and tail[0] == "left" and start == 90:
            points += [(x, y + h / 2 + 20), (x - tail[2], y + h / 2), (x, y + h / 2 - 20)]
    return points


def round_line(points):
    """Soft line through the middles of all sides"""
    middle = [((a[0] + b[0]) / 2, (a[1] + b[1]) / 2) for a, b in zip(points, points[1:] + points[:1])]
    return f"M{middle[-1][0]:.1f} {middle[-1][1]:.1f}" + "".join(f"Q{p[0]:.1f} {p[1]:.1f} {m[0]:.1f} {m[1]:.1f}" for p, m in zip(points, middle)) + "Z"


def straight(points): return "M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in points) + "Z"
def moved(points, dx, dy): return [(x + dx, y + dy) for x, y in points]
def bounds(points): return min(p[0] for p in points), min(p[1] for p in points), max(p[0] for p in points), max(p[1] for p in points)


def wobbly(points, seed, size=2.4):
    """As drawn by a steady but human hand: long, smooth deviations"""
    points = spread(points, 12)
    phase, turn = random.Random(seed).uniform(0, 6), 2 * pi / len(points)
    return [(x + size * (sin(2 * i * turn + phase) + .6 * sin(5 * i * turn + 2 * phase)), y + size * (cos(3 * i * turn + phase) + .5 * sin(4 * i * turn + phase))) for i, (x, y) in enumerate(points)]


def torn(points, seed):
    """Two sizes of tears at the lower edge: a long wave and fine fibres. Returns the printed paper and its bare core."""
    noise, (_, _, _, high) = random.Random(seed), bounds(points)
    phase, face, core = noise.uniform(0, 6), [], []
    for x, y in spread(points, 5):
        if y <= high - 2:
            face.append((x, y)); core.append((x, y))
            continue
        wave_ = 6 * sin(x / 43 + phase) + 4 * sin(x / 17 + 2 * phase)
        fibre = noise.uniform(-1.6, 1.6)
        face.append((x, y + wave_ + fibre - 6))
        core.append((x, y + wave_ + fibre - 6 + max(0, 5 + 6 * sin(x / 61 + 3 * phase))))
    return face, core


def snipped(points, seed):
    """Cut out with scissors: straight, but never quite square"""
    noise, (x0, y0, x1, y1) = random.Random(seed), bounds(points)
    j = lambda: noise.uniform(-5, 5)
    return [(x0 + j(), y0 + j()), (lerp(x0, x1, .55), y0 + j() * .6), (x1 + j(), y0 + j()), (x1 + j(), y1 + j()), (lerp(x0, x1, .4), y1 + j() * .6), (x0 + j(), y1 + j())]


# MARK: Material

def soft(body, strength=.15):
    """The one shadow of all forms: where it touches the ground, and the room around it"""
    return shade(shade(body, 8, 17, strength), 1.5, 2, .12)


_grains = 0


def grain(body, amount=.05, scale=.8, tone=.02):
    """Paper: fine grain and slightly uneven tone, only where the body is"""
    global _grains
    _grains += 1
    return (f'<filter id="grain{_grains}" x="0" y="0" width="100%" height="100%" color-interpolation-filters="sRGB">'
            f'<feTurbulence type="fractalNoise" baseFrequency="{scale}" numOctaves="3" seed="{_grains}" result="fine"/><feTurbulence type="fractalNoise" baseFrequency=".006" numOctaves="2" seed="{_grains + 7}" result="wide"/>'
            f'<feColorMatrix in="fine" values="0 0 0 0 .25  0 0 0 0 .2  0 0 0 0 .12  {amount * 5:.3f} 0 0 0 {-amount * 1.9:.3f}" result="dots"/><feColorMatrix in="wide" values="0 0 0 0 .3  0 0 0 0 .22  0 0 0 0 .1  0 {tone * 6:.3f} 0 0 {-tone * 2.4:.3f}" result="tone"/>'
            f'<feMerge result="all"><feMergeNode in="SourceGraphic"/><feMergeNode in="tone"/><feMergeNode in="dots"/></feMerge><feComposite in="all" in2="SourceAlpha" operator="in"/></filter><g filter="url(#grain{_grains})">{body}</g>')


def tape(x, y, turn, w=118, h=32):
    """Clear tape: one tone, straight ends, a few folds"""
    folds = "".join(line(at * w, 0, at * w + 3, h, WHITE, 1, stroke_opacity=.28) for at in (.22, .57, .81))
    return group(shade(rect(0, 0, w, h, 0, "#E9DDB8", fill_opacity=.72), 1, 1.5, .16) + folds, x - w / 2, y - h / 2, turn, (w / 2, h / 2))


# MARK: Forms. Sizes of the bare form in pixels of a 1080p film; the drawing has MARGIN around it.

class Form:
    def __init__(self, name, w, h, room, sample, size, place, x=0.0, y=0.0, radius=28, tail=None, extra=None, second=None, tall=1.0, tall_x=0.0, tall_y=None, tags=""):
        self.name, self.w, self.h, self.room, self.sample, self.size, self.place = name, w, h, room, sample, size, place
        self.x, self.y, self.radius, self.tail, self.extra, self.second = x, y, radius, tail, extra or {}, second
        self.tall, self.tall_x, self.tall_y, self.tags = tall, tall_x, y if tall_y is None else tall_y, tags
        self.left = MARGIN + (tail[2] if tail and tail[0] == "left" else 0)
        self.width, self.height = w + self.left + MARGIN, h + 2 * MARGIN + (tail[2] if tail and tail[0] == "bottom" else 0)

    def points(self, factor): return box(self.left, MARGIN, self.w, self.h, self.radius * factor, self.tail)

    def scale(self, wide, high, grown=1.0):
        result = max(self.width * grown / wide, self.height * grown / high)
        assert self.height * grown / high <= .62 and result <= .96, (self.name, result, self.height * grown / high)
        return round(result, 4)


LEFT = {"side": "leading"}
LIST = {**LEFT, "listMark": "dot", "lineDelay": .6, "lineSpacing": 1.1}
HOLE, COVER = (28, 28, 704, 412), (36, 36, 232, 348)
FORMS = {
    "card": Form("Karta", 860, 340, (64, 48, 732, 244), "Jedna spokojna myśl", 88, "cards", tags="karta notatka tło pod tekst"),
    "quote": Form("Cytat z autorem", 1000, 400, (80, 56, 840, 288), "„Zdanie, które warto zapamiętać”\nautor, tytuł", 74, "cards", extra=LEFT, second=.56, tall=.9, tags="cytat myśl książka"),
    "list": Form("Lista punkt po punkcie", 720, 420, (64, 52, 600, 316), "Pierwszy punkt\nDrugi punkt\nTrzeci punkt", 66, "cards", x=.18, extra=LIST, tall=1.12, tags="lista punkty kroki"),
    "tall": Form("Wysoka kartka", 460, 540, (52, 52, 356, 436), "Notatka\nna marginesie filmu", 72, "cards", x=.28, extra=LEFT, second=.56, tall=1.4, tags="notatka kartka pionowa bok"),
    "number": Form("Duża liczba z opisem", 460, 380, (48, 40, 364, 300), "73%\nkrótkie wyjaśnienie", 170, "numbers", x=-.26, second=.225, tall=1.4, tags="liczba procent wynik dane"),
    "name": Form("Podpis osoby", 500, 160, (42, 24, 416, 112), "Imię i nazwisko\nrola albo miejsce", 54, "tags", x=-.31, y=.36, extra=LEFT, second=.72, radius=18, tall=1.4, tall_y=.2, tags="podpis osoby imię nazwisko belka dolny"),
    "bar": Form("Pasek tytułu", 720, 130, (56, 24, 608, 82), "Tytuł rozdziału", 66, "tags", y=.32, radius=18, tall=1.15, tall_y=.2, tags="pasek nagłówek tytuł rozdział"),
    "pill": Form("Pigułka", 440, 104, (52, 24, 336, 56), "Krótkie hasło", 44, "tags", y=.32, radius=52, tall=1.5, tall_y=.2, tags="etykieta hasło pigułka"),
    "badge": Form("Znaczek z numerem", 170, 170, (36, 36, 98, 98), "1", 78, "tags", x=-.36, y=-.1, radius=85, tall=1.35, tall_x=-.3, tags="numer krok kółko znaczek"),
    "bubble": Form("Dymek", 640, 260, (64, 44, 512, 172), "Co o tym myślisz?", 68, "bubbles", x=.22, y=-.14, radius=44, tail=("bottom", .24, 52), tall=1.2, tags="dymek pytanie rozmowa"),
    "callout": Form("Podpis ze strzałką", 290, 104, (36, 20, 218, 64), "Nazwa", 48, "tags", x=.2, radius=18, tail=("left", 0, 34), tall=1.4, tags="podpis strzałka wskazanie"),
    "photo": Form("Ramka na zdjęcie z podpisem", 760, 540, (28, 456, 704, 64), "Podpis zdjęcia", 42, "frames", x=.16, extra=LEFT, tall=1.12, tags="ramka zdjęcie zrzut ekranu podpis"),
    "book": Form("Karta książki albo źródła", 940, 420, (308, 44, 580, 332), "Tytuł książki\nautor, rok", 76, "cards", extra=LEFT, second=.56, tall=.93, tags="książka źródło okładka autor polecenie"),
}


def hole(form):
    """The part of a frame through which the photo below it is seen"""
    if form not in ("photo", "book"): return None
    x, y, w, h = HOLE if form == "photo" else COVER
    return x + MARGIN, y + MARGIN, w, h


def opened(d, form, radius=12):
    place = hole(form)
    return (d + straight(box(*place, radius)[::-1]), {"fill_rule": "evenodd"}) if place else (d, {})


# MARK: Looks

def clean(form, points):
    d, rule = opened(round_line(spread(points, 8)), form)
    return soft(path(d, WHITE, **rule))


def night(form, points):
    d, rule = opened(round_line(spread(points, 8)), form)
    return soft(path(d, "#14161C", **rule) + clip(path(d, "#000", clip_rule="evenodd"), path(d, None, WHITE, 3, stroke_opacity=.16)), .24)


def glass(form, points):
    d, rule = opened(round_line(spread(points, 8)), form)
    return path(d, "#14161C", fill_opacity=.58, **rule) + clip(path(d, "#000", clip_rule="evenodd"), path(d, None, WHITE, 4, stroke_opacity=.32))


def paper(form, points):
    (x0, y0, x1, y1), torn_ = bounds(points), form in ("card", "quote", "tall", "list", "number", "book")
    face, core = torn(points, form) if torn_ else (points, points)
    d, rule = opened(straight(face), form, 2)
    under = path(straight(core), "#FBF8F0") if torn_ and form != "book" else ""
    body = soft(under + grain(path(d, "#EFE6D3", **rule)), .2)
    if form in ("card", "photo"): body += tape(x1 - 16, y0 + 14, 40)
    return body


def elegant(form, points):
    gold, (x0, y0, x1, y1) = "#C9A968", bounds(points)
    d, rule = opened(straight(points), form, 0)
    body = path(d, "#141B2B", **rule)
    if form in ("card", "quote", "list", "tall", "number"): body += path(straight(box(x0 + 16, y0 + 16, x1 - x0 - 32, y1 - y0 - 32, 0)), None, gold, 1.5)
    elif form in ("name", "bar"): body += rect(x0, y0, 5, y1 - y0, 0, gold)
    return soft(body, .24)


def sticky(form, points, color="#F6DE86", dark="#E3C660"):
    """Paper that is glued at the top and lifts a little at the lower corner"""
    x0, y0, x1, y1 = bounds(points)
    d = f"M{x0} {y0}H{x1}C{x1 - 1} {lerp(y0, y1, .5)} {x1 - 2} {y1 - 50} {x1 - 7} {y1 - 13}C{lerp(x0, x1, .7)} {y1 - 2} {lerp(x0, x1, .3)} {y1} {x0 + 2} {y1 - 2}Z"
    fold = path(f"M{x1 - 7} {y1 - 13}C{x1 - 40} {y1 - 8} {x1 - 60} {y1 - 6} {x1 - 78} {y1 - 5}C{x1 - 46} {y1 - 18} {x1 - 24} {y1 - 34} {x1 - 4} {y1 - 56}Z", dark, fill_opacity=.55)
    ramp_ = f'<linearGradient id="st" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{dark}" stop-opacity=".5"/><stop offset=".14" stop-color="{dark}" stop-opacity="0"/><stop offset="1" stop-color="#FFFFFF" stop-opacity=".16"/></linearGradient>'
    lifted = shade(path(f"M{x0 + 14} {y1 - 30}L{x1 - 14} {y1 - 40}L{x1 - 2} {y1 - 4}Q{lerp(x0, x1, .5)} {y1 + 4} {x0 + 8} {y1 - 2}Z", "#000", fill_opacity=.35), 8, 9, .35)
    return lifted + soft(grain(path(d, color) + ramp_ + path(d, "url(#st)"), .025, .9, .015) + clip(path(d, "#000"), fold), .12)


def news(form, points):
    x0, y0, x1, y1 = bounds(points)
    d, rule = opened(straight(snipped(points, form)), form, 0)
    rules = ""
    if form in ("card", "quote", "list", "book"): rules = rect(x0 + 44, y0 + 26, x1 - x0 - 88, 4, 0, "#262421") + rect(x0 + 44, y0 + 34, x1 - x0 - 88, 1.5, 0, "#262421")
    if form == "book": rules = ""
    # The scissors have left the first line of what stood below.
    if form in ("card", "quote"): rules += rect(x0 + 44, y1 - 40, x1 - x0 - 88, 1.5, 0, "#262421") + clip(path(d, "#000"), greek(x0 + 44, y1 - 24, (x1 - x0) / 2 - 62, 2, 20, len(form)) + greek((x0 + x1) / 2 + 18, y1 - 24, (x1 - x0) / 2 - 62, 2, 20, len(form) + 20))
    return soft(grain(path(d, "#E4DDCB", **rule) + rules, .075, .7, .02), .22)


def pastel(form, points):
    d, rule = opened(round_line(spread(points, 8)), form)
    return soft(path(d, "#D9E6DB", **rule), .1)


def doodle(form, points):
    first = round_line(wobbly(points, form, 1.5 if form in ("badge", "pill") else 2.4))
    d, rule = opened(first, form, 8)
    body = path(d, "#FFFDF6", **rule) + path(first, None, INK, 4)
    place = hole(form)
    return body + (path(straight(box(*place, 8)), None, INK, 4) if place else "")


def bold(form, points):
    """Seen at once on a phone: heavy letters on one flat colour, nothing more"""
    d, rule = opened(round_line(spread(points, 6)), form, 6)
    return path(d, "#FFE27A", **rule)


ALL_FORMS = tuple(FORMS)
FLAT = ("card", "quote", "list", "tall", "number")
# look: painter, name after the form, letters (font, weight, colour, size factor), second line (font, weight, colour), radius factor, entrance, words that find it, forms that exist in this material
LOOKS = {
    "clean": (clean, "czysta biel", ("Poppins Medium", 500, INK, .94), ("Poppins Medium", 500, "#565960"), 1, SOFT, "czysty minimalistyczny biały nowoczesny", ALL_FORMS),
    "night": (night, "grafit", ("Poppins Medium", 500, WHITE, .94), ("Poppins Medium", 500, "#A9ADB6"), 1, SOFT, "ciemny grafitowy minimalistyczny nowoczesny", ALL_FORMS),
    "glass": (glass, "matowe szkło", ("Poppins Medium", 500, WHITE, .94), ("Poppins Medium", 500, "#DCE0E6"), 1, FADE, "szkło przezroczysty matowy rozmyty nowoczesny", ALL_FORMS),
    "paper": (paper, "kremowy papier", ("DM Serif Display", 400, "#33281B", 1), ("Courier Prime", 400, "#5E4F3A"), .1, SOFT, "papier kremowy vintage dziennik esej", (*FLAT, "name", "bar", "photo", "book", "callout")),
    "elegant": (elegant, "granat i złoto", ("DM Serif Display", 400, "#F4EBD8", 1), ("DM Serif Display", 400, "#C9A968"), 0, FADE, "elegancki złoty granatowy klasyczny", ALL_FORMS),
    "news": (news, "wycinek z gazety", ("Playfair Display", 700, "#262421", .96), ("Courier Prime", 400, "#4A463D"), 0, SOFT, "gazeta wycinek nagłówek prasa esej", (*FLAT, "bar", "pill", "photo", "book")),
    "sticky": (sticky, "żółta karteczka", ("Caveat", 600, "#3A3115", 1.25), ("Caveat", 600, "#5A4710"), 0, POP, "karteczka przyklejana samoprzylepna żółta", FLAT),
    "pastel": (pastel, "delikatny pastel", ("League Spartan", 600, "#26382E", 1.05), ("League Spartan", 500, "#47604F"), 1.4, POP, "pastelowy miękki delikatny kolorowy", ALL_FORMS),
    "doodle": (doodle, "rysowane ręcznie", ("Caveat", 700, INK, 1.25), ("Caveat", 600, "#45474C"), 1, DRAW, "rysowany odręczny szkic flamaster", ALL_FORMS),
    "bold": (bold, "mocne litery do rolek", ("Archivo Black", 400, INK, .98), ("Archivo Black", 400, "#4A3D10"), .5, POP, "mocne duże litery wyrazisty rolka", ALL_FORMS),
}


def colour(value): return {**{part: int(value[i:i + 2], 16) / 255 for part, i in (("red", 1), ("green", 3), ("blue", 5))}, "alpha": 1}


def words(w, h, room, sample, size, letters, extra=None, second=None, small=None, **more):
    """What the app has to know about the words of a drawing; size in pixels of a 1080p film"""
    font, weight, color, factor = letters
    x, y, width, height = room
    style = {"fontID": font, "accentFontID": font, "weight": weight, "textColor": colour(color), "accentColor": colour(color), "size": round(size * factor / 1080, 4), "tracking": 0, "lineSpacing": 1.05,
             "shadowOpacity": .4 if color == WHITE and more.get("followsTint") else 0, "backing": 0, "animation": "fadeLift", "emphasis": "keywords", **(extra or {})}
    if second: style["secondLine"] = {"fontID": small[0], "weight": small[1], "scale": round(second, 3), "textColor": colour(small[2])}
    return {"area": {"x": round(x / w, 4), "y": round(y / h, 4), "width": round(width / w, 4), "height": round(height / h, 4)}, "sample": sample, "style": style, **more}


# How far the thinner materials lie askew
TURN = {("sticky", "card"): -1.5, ("sticky", "tall"): 1.8, ("sticky", "list"): -1.2, ("sticky", "number"): -2, ("paper", "photo"): -1.2, ("news", "card"): -.8, ("news", "quote"): .7, ("news", "pill"): -1.2}


def add(look, key):
    paint, suffix, letters, small, factor, entrance, tags, _ = LOOKS[look]
    form = FORMS[key]
    w, h = form.width, form.height
    x, y, rw, rh = form.room
    if look == "news" and key in ("card", "quote", "list"): y, rh = y + 12, rh - 12
    if look == "news" and key in ("card", "quote"): y, rh = y - 4, rh - 28
    if letters[0] == "Caveat" and key in ("card", "bubble"): x, rw = x + 50, rw - 100
    if look == "clean" and key == "list": form_extra = {"accentColor": colour("#C98A1B")}
    else: form_extra = {}
    if letters[0] == "Caveat" and key == "number": x -= 24  # it leans to the right
    if letters[0] == "Caveat" and key in ("name", "bar", "photo", "badge", "callout", "pill"): letters = (*letters[:3], letters[3] * (1.6 if key == "badge" else 1.32))
    if (look, key) == ("news", "number"): letters = ("DM Serif Display", 400, letters[2], 1)  # figures of one height
    room = (x + form.left, y + MARGIN, rw, rh)
    def text(grown=1.0): return words(w, h, room, form.sample, form.size * grown, letters, {**form.extra, **form_extra}, form.second, small)
    graphic(f"{look}_{key}", f"{form.name}: {suffix}", form.place, animation=entrance, look=suffix, tags=f"{form.tags} {tags}", text=text(), scale=form.scale(1920, 1080), x=form.x, y=form.y,
            **({"isFrosted": True} if look == "glass" else {}), **({"turn": TURN[look, key]} if (look, key) in TURN else {}),
            forms=[{"ratio": TALL, "scale": form.scale(1080, 1920, form.tall), "x": form.tall_x, "y": form.tall_y, "text": text(form.tall)}])(lambda t: svg(w, h, paint(key, form.points(factor))))


for key in FORMS:
    for look in LOOKS:
        if key in LOOKS[look][7]: add(look, key)


# MARK: A single sheet

def sheet(key, name, place, w, h, room, sample, size, letters, body, tags, x=.2, y=0.0, tall=1.3, extra=None, second=None, small=None, turn=0.0, animation=SOFT):
    form = Form(name, w, h, room, sample, size, place, x, y, extra=extra, second=second, tall=tall)
    def text(grown=1.0): return words(form.width, form.height, (room[0] + MARGIN, room[1] + MARGIN, *room[2:]), sample, size * grown, letters, extra, second, small)
    graphic(key, name, place, animation=animation, tags=tags, text=text(), scale=form.scale(1920, 1080), x=x, y=y, **({"turn": turn} if turn else {}),
            forms=[{"ratio": TALL, "scale": form.scale(1080, 1920, tall), "x": 0.0, "y": y, "text": text(tall)}])(lambda t: svg(form.width, form.height, group(body(), MARGIN, MARGIN)))


HAND = ("Caveat", 600, INK, 1.25)
for key, name, color, dark, ink in (("note_rose", "Karteczka: przygaszony róż", "#EFC9C4", "#D9A7A0", "#4A2622"), ("note_sage", "Karteczka: szałwia", "#CBD9C3", "#A9BE9E", "#28351F"), ("note_sky", "Karteczka: jasny błękit", "#C6DAE6", "#9DBBCD", "#1D3340"), ("note_sand", "Karteczka: piasek", "#EADCC2", "#CFBB95", "#3D311C")):
    sheet(key, name, "notes", 420, 420, (48, 60, 324, 300), "Do zapamiętania", 76, ("Caveat", 600, ink, 1.25), lambda color=color, dark=dark: sticky("note", box(0, 0, 420, 420, 0), color, dark),
          "karteczka przyklejana notatka samoprzylepna kwadratowa", x=.28, tall=1.6, turn={"note_rose": 1.5, "note_sky": -2, "note_sand": 1}.get(key, -1))


def squared():
    d = straight(torn(box(0, 0, 500, 540, 4), "zeszyt")[0])
    grid = "".join(line(x, 0, x, 540, "#9DB7D8", 1.2, stroke_opacity=.6) for x in range(26, 500, 26)) + "".join(line(0, y, 500, y, "#9DB7D8", 1.2, stroke_opacity=.6) for y in range(26, 540, 26))
    return soft(grain(path(d, "#FCFBF7") + clip(path(d, "#000"), grid + line(78, 0, 78, 540, "#D98C8C", 1.6)), .02, .9, .015), .18)


def index():
    return soft(grain(rect(0, 0, 820, 420, 8, "#FDFBF4") + rect(0, 62, 820, 2.4, 0, "#C96A62"), .02, .9, .015), .18)


sheet("squared_note", "Kartka z zeszytu w kratkę", "notes", 500, 540, (104, 50, 350, 440), "Notatka\nna marginesie", 76, ("Caveat", 600, "#23408F", 1.25), squared, "zeszyt kratka szkoła notatka kartka pod tekst", x=.26, tall=1.35, extra=LEFT, second=.62, small=("Caveat", 600, "#4B62A3"), turn=1)
sheet("index_card", "Fiszka: pojęcie i znaczenie", "notes", 820, 420, (56, 84, 708, 300), "Pojęcie\njego krótkie znaczenie w jednym zdaniu", 60, HAND, index, "fiszka nauka linie definicja notatka", x=0, tall=1.08, extra=LEFT, second=.72, small=("Caveat", 600, "#4A4C52"), turn=-1)


def greek(x, y, w, rows, step, seed, color="#3A372F", high=7, strength=.42):
    """Lines of print too small and too soft to be read"""
    noise = random.Random(seed)
    body = ""
    for i in range(rows):
        at, end = x, x + w * (noise.uniform(.94, 1) if i % 6 != 5 else noise.uniform(.35, .7))
        while at < end - high:
            word = min(noise.uniform(1.4, 7) * high, end - at)
            body += rect(at, y + i * step, word, high, 1, color, fill_opacity=strength)
            if noise.random() < .5: body += rect(at + word * noise.uniform(.1, .7), y + i * step - high * .45, high * .35, high * .6, 1, color, fill_opacity=strength)
            if noise.random() < .3: body += rect(at + word * noise.uniform(.1, .7), y + i * step + high * .8, high * .35, high * .6, 1, color, fill_opacity=strength)
            at += word + high * .7
    return f'<filter id="b{seed}"><feGaussianBlur stdDeviation="1.1"/></filter><g filter="url(#b{seed})">{body}</g>'


def article():
    page = straight(torn(box(0, 0, 900, 540, 0), "artykul")[0])
    body = path(page, "#F7F3E9") + rect(56, 44, 788, 4, 0, INK) + rect(56, 53, 788, 1.5, 0, INK) + greek(56, 78, 520, 2, 26, 4, INK, 13, .6)
    body += greek(56, 150, 370, 5, 20, 1) + greek(474, 150, 370, 5, 20, 2) + greek(56, 420, 370, 6, 20, 5) + greek(474, 420, 370, 6, 20, 6)
    return soft(grain(body, .04, .8, .03) + path("M50 296C240 289 540 292 846 287L853 318 847 371C600 377 260 372 54 379L48 340Z", "#F2D15C", fill_opacity=.78), .22)


def document():
    page = straight(box(0, 0, 420, 540, 0))
    body = path(page, "#F6F1E4") + greek(48, 52, 150, 2, 20, 7, INK, 8, .5) + greek(48, 116, 324, 6, 22, 8) + greek(48, 396, 324, 6, 22, 9)
    body += rect(150, 156, 130, 16, 1, "#17171A") + rect(48, 414, 96, 16, 1, "#17171A") + rect(210, 458, 118, 16, 1, "#17171A") + line(0, 272, 420, 270, "#8A7F66", 1.4, stroke_opacity=.3)
    # One turn of a pen that does not meet its own beginning
    ring = [(210 + (172 + 9 * i / 46) * cos(a), 316 + (43 + 6 * i / 46) * sin(a)) for i in range(47) for a in [2.5 + 2 * pi * i / 42]]
    pen = f"M{ring[0][0]:.1f} {ring[0][1]:.1f}" + "".join(f"Q{p[0]:.1f} {p[1]:.1f} {(p[0] + q[0]) / 2:.1f} {(p[1] + q[1]) / 2:.1f}" for p, q in zip(ring[1:], ring[2:]))
    return soft(grain(body, .04, .8, .035) + path(pen, None, "#B3352B", 4), .22)


sheet("article_page", "Artykuł z zakreślonym zdaniem", "notes", 900, 540, (72, 284, 756, 92), "Najważniejsze zdanie artykułu", 50, ("Playfair Display", 700, INK, 1), article, "artykuł gazeta źródło prasa zakreślenie dowód esej", x=0, tall=.98, extra=LEFT)
sheet("document_page", "Dokument z zaznaczonym wierszem", "notes", 420, 540, (60, 286, 300, 60), "ważny fragment", 34, ("Courier Prime", 700, INK, 1), document, "dokument maszynopis akta źródło dowód esej", x=.27, tall=1.5, turn=-1)


def polaroid():
    d = straight(box(0, 0, 470, 540, 6)) + straight(box(28, 28, 414, 398, 2)[::-1])
    return soft(path(d, "#FAF8F3", fill_rule="evenodd") + rect(28, 28, 414, 398, 2, None, "#000", 1.5, stroke_opacity=.12), .2)


sheet("polaroid_note", "Zdjęcie natychmiastowe z miejscem na podpis", "frames", 470, 540, (28, 436, 414, 84), "Miejsce, rok", 54, ("Caveat", 600, "#2F3440", 1.2), polaroid, "polaroid zdjęcie ramka podpis wspomnienie", x=.26, tall=1.5, turn=-2, animation=POP)


# MARK: Lines that are white on a dark film and dark on a bright one

def readable(body, color):
    """Lines keep a soft edge of the opposite tone, for the part of the film that is like them."""
    return shade(shade(body, 0, 4, .4), 0, 12, .5) if color == WHITE else shade(shade(body, 0, 4, .7), 0, 12, .8).replace('flood-color="#000"', 'flood-color="#FFF"')


# Falls like light, without an edge
FALL = [(i / 12, round(math.exp(-4.5 * (i / 12) ** 2) * (1 - (i / 12) ** 4), 3)) for i in range(13)]


def dusk(f, kind, color):
    """The film gets darker where white words will stand, and brighter below dark ones, so gradually that nobody sees where it begins"""
    tone, strength = ("#0B0D12", .5) if color == WHITE else ("#F3EEE4", .45)
    stops = lambda values: "".join(f'<stop offset="{at:.3f}" stop-color="{tone}" stop-opacity="{s * strength:.3f}"/>' for at, s in values)
    if kind == "corner":
        reach = f.w * (1.1 if f.w <= f.h else .62)
        return f'<radialGradient id="dusk">{stops(FALL)}</radialGradient>' + ellipse(0, f.low, reach, reach * .62, "url(#dusk)")
    if kind == "side" and f.w > f.h: return f'<linearGradient id="dusk" x1="0" y1="0" x2="1" y2="0">{stops(FALL)}</linearGradient>' + rect(0, 0, f.w, f.h, 0, "url(#dusk)")
    # Between two lines a face is right behind it: no wider than needed.
    reach = 3.4 if kind == "strip" else 2
    both = [(.5 - at / reach, s) for at, s in reversed(FALL)] + [(.5 + at / reach, s) for at, s in FALL[1:]]
    return f'<linearGradient id="dusk" x1="0" y1="0" x2="0" y2="1">{stops(both)}</linearGradient>' + rect(0, 0, f.w, f.h, 0, "url(#dusk)")


def lined(key, name, place, w, h, body, wide, tall, tags, text=None, animation=DRAW, **more):
    """A framed element of lines. body(color) → pieces; wide and tall = width in the film in pixels"""
    def entry(color, grown=1.0): return {"text": text(color, grown)} if text else {}
    def scale(width, W, H): return round(max(width / W, width * h / w / H), 4)
    def draw(color): return svg(w, h, readable(body(color), color))
    forms = [{"ratio": TALL, "scale": scale(tall, 1080, 1920), "x": 0.0, **entry(WHITE, tall / wide)}]
    for ratio, size in ((16 / 9, scale(wide, 1920, 1080)), (TALL, scale(tall, 1080, 1920))):
        forms.append({"ratio": ratio, "isDark": True, "scale": size, **({"x": 0.0} if ratio == TALL else {}), **entry(INK, 1 if ratio > 1 else tall / wide), "draw": lambda t: draw(INK), "suffix": "dark"})
    graphic(key, name, place, animation=animation, isColorful=False, look="cienkie linie", tags=tags, scale=scale(wide, 1920, 1080), forms=forms, **entry(WHITE), **more)(lambda t: draw(WHITE))


# MARK: Plain shapes in the quiet proportions of today

SHAPES = {  # name, width, height, outline, room, width in the film
    "circle": ("Koło", 600, 600, round_line(spread(box(40, 40, 520, 520, 260), 12)), (118, 170, 364, 260), 360), "square": ("Kwadrat", 600, 600, round_line(spread(box(40, 40, 520, 520, 36), 10)), (88, 88, 424, 424), 360),
    "rectangle": ("Prostokąt", 900, 520, round_line(spread(box(40, 40, 820, 440, 36), 10)), (100, 90, 700, 340), 560), "oval": ("Owal", 900, 520, round_line([(450 + 410 * cos(2 * pi * i / 80), 260 + 220 * sin(2 * pi * i / 80)) for i in range(80)]), (190, 130, 520, 260), 560),
    "arch": ("Łuk", 600, 760, "M40 720V300A260 260 0 0 1 560 300V720Z", (100, 220, 400, 420), 340), "ring": ("Pigułka", 900, 340, round_line(spread(box(40, 40, 820, 260, 130), 10)), (120, 80, 660, 180), 480),
}
for key, (name, w, h, d, room, wide) in SHAPES.items():
    def filled(grown=1.0, w=w, h=h, room=room): return words(w, h, room, "Tekst", 64 * grown, ("Poppins Medium", 500, INK, 1))
    size = lambda width, W, H, w=w, h=h: round(max(width / W, width * h / w / H), 4)
    graphic(f"shape_{key}", name, "shapes", animation=POP, isColorful=False, tags="kształt figura prosty kolor tło pod tekst pełny", scale=size(wide, 1920, 1080), x=.24, text=filled(),
            forms=[{"ratio": TALL, "scale": size(wide * 1.5, 1080, 1920), "x": 0.0, "text": filled(1.5)}])(lambda t, w=w, h=h, d=d: svg(w, h, path(d, CREAM)))
    lined(f"outline_{key}", f"{name}: sam kontur", "shapes", w, h, lambda color, d=d, k=w / wide: path(d, None, color, 5 * k), wide, wide * 1.5, "kształt figura prosty kontur obrys linia", x=.24,
          text=lambda color, grown, w=w, h=h, room=room: words(w, h, room, "Tekst", 64 * grown, ("Poppins Medium", 500, color, 1), {"backing": .6} if color == WHITE else None, followsTint=True))


# MARK: Quiet elements of spoken essays: lines, panels and shades, drawn for every format of the film

ESSAY = "esej kino spokojny minimalistyczny"
SERIF, SANS = ("DM Serif Display", 400), ("Poppins Medium", 500)
FORMATS = {"wide": (1920, 1080), "tall": (1080, 1920), "square": (1080, 1080), "portrait": (1080, 1350), "classic": (1440, 1080), "cinema": (2520, 1080)}


class Frame:
    """A film format and the part in which words may stand: a phone covers the edges of an upright film."""
    def __init__(self, key):
        self.key, (self.w, self.h) = key, FORMATS[key]
        self.is_tall = key == "tall"
        self.left, self.right = (72, 150) if self.is_tall else (110, 110)
        self.top, self.bottom = (270, 460) if self.is_tall else (100, 90)
        self.width, self.low = self.w - self.left - self.right, self.h - self.bottom
        self.middle = (self.left, self.w - self.left - self.right)


def whole(key, name, place, body, sample, size, font, color=WHITE, extra=None, tags="", animation=FADE, second=None, small=None, adapts=False, ground=None, title=None, **more):
    """body(frame, color) → pieces, room for the words, size factor"""
    def text(frame, ink):
        _, room, factor = body(frame, ink)
        return words(frame.w, frame.h, room, sample, size * factor, (*font, ink if adapts else color, 1), extra, second, (*(small or font), (ink if adapts else title or color)) if second else None, **more)
    def draw(frame, ink):
        drawn = body(frame, ink)[0]
        if not adapts: return svg(frame.w, frame.h, drawn)
        return svg(frame.w, frame.h, (dusk(frame, ground, ink) if ground else "") + readable(drawn, ink))
    frames = {key: Frame(key) for key in FORMATS}
    forms = [{"ratio": f.w / f.h, "text": text(f, WHITE), "draw": lambda t, f=f: draw(f, WHITE), "suffix": k} for k, f in frames.items() if k != "wide"]
    if adapts: forms += [{"ratio": f.w / f.h, "isDark": True, "text": text(f, INK), "draw": lambda t, f=f: draw(f, INK), "suffix": f"{k}_dark"} for k, f in frames.items()]
    graphic(key, name, place, animation=animation, isFullscreen=True, look="cienkie linie", tags=f"{ESSAY} {tags}", text=text(frames["wide"], WHITE), forms=forms)(lambda t: draw(frames["wide"], WHITE))


def ramp(key, stops, x1=0, y1=0, x2=0, y2=1):
    return f'<linearGradient id="{key}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}">' + "".join(f'<stop offset="{at}" stop-color="#000" stop-opacity="{strength}"/>' for at, strength in stops) + "</linearGradient>"


# Eased, so that no edge of the shade is seen
EASED = [(i / 10, round(.82 * (i / 10) ** 2 * (3 - 2 * i / 10), 3)) for i in range(11)]


def shade_bottom(f, _):
    start = f.h * (.42 if f.is_tall else .45)
    part = (f.low - start) / (f.h - start) if f.is_tall else 1
    return ramp("sb", [(at * part, s) for at, s in EASED]) + rect(0, start, f.w, f.h - start, 0, "url(#sb)"), (f.left, f.low - 220, f.width, 220), 1


def shade_side(is_left):
    def body(f, _):
        if f.is_tall:  # beside a person there is no room in an upright film: above
            if is_left: return ramp("st", [(1 - at, s) for at, s in reversed(EASED)]) + rect(0, 0, f.w, f.h * .7, 0, "url(#st)"), (f.left, f.top, f.width, 340), 1
            return ramp("ss", [(at * .72, s) for at, s in EASED], 0, 0, 1, 0) + rect(0, 0, f.w, f.h, 0, "url(#ss)"), (f.w * .4, f.h * .34, f.w * .6 - f.right, 420), .85
        reach, room = f.w * .74, f.w * .4 - f.left * .3
        stops = [(1 - at, s) for at, s in reversed(EASED)] if is_left else EASED
        return ramp("ss", stops, 0, 0, 1, 0) + rect(0 if is_left else f.w - reach, 0, reach, f.h, 0, "url(#ss)"), (f.left if is_left else f.w - f.left - room, f.h * .28, room, f.h * .44), 1
    return body


def dim_all(f, _): return rect(0, 0, f.w, f.h, 0, "#0B0D12", fill_opacity=.68), (f.left, f.h * .32, f.width, f.h * .34), 1


def letterbox(f, _):
    high = {"tall": 420, "cinema": 80}.get(f.key, f.h * .125)
    # A phone covers the lower bar, so the words go to the upper one.
    if f.is_tall: return rect(0, 0, f.w, high, 0, "#000") + rect(0, f.h - high, f.w, high, 0, "#000"), (72, high - 128, f.w - 144, 80), 1.1
    return rect(0, 0, f.w, high, 0, "#000") + rect(0, f.h - high, f.w, high, 0, "#000"), (f.left, f.h - high + high * .22, f.width, high * .56), 1


def line_quote(f, color):
    high, width = 300, min(f.width - 40, 1180)
    top = (f.h - high) / 2
    return rect(f.left, top - 14, 4, high + 28, 0, color), (f.left + 40, top, width, high), 1


def line_chapter(f, color):
    y = f.h * .5
    return rect(f.left, y + 104, 120, 4, 0, color), (f.left, y - 130, min(f.width, 1000), 200), 1


def line_lower(f, color): return rect(f.left, f.low - 116, 4, 116, 0, color), (f.left + 30, f.low - 112, min(760, f.width - 30), 108), 1


def line_two(f, color):
    width = min(f.width, 1000)
    x, y = f.left + (f.width - width) / 2, f.h * .5
    return rect(x, y - 140, width, 3, 0, color) + rect(x, y + 137, width, 3, 0, color), (x, y - 108, width, 216), 1


def line_note(f, color):
    width = min(480, f.width * .62)
    right, y = f.w - f.right, f.h * (.3 if f.is_tall else .26)
    x = right - width
    return path(f"M{x - 130} {y + 120}L{x - 10} {y}H{right}", None, color, 3.5) + circle(x - 130, y + 120, 11, color), (x + 4, y - 74, width - 8, 62), 1


def frame_thin(f, color):
    m = 44
    return rect(m, m, f.w - 2 * m, f.h - 2 * m, 0, None, color, 3), (f.left + (38 if f.is_tall else 0), f.low - 90, 460, 70), 1


def panel(paint, material=False):
    def body(f, _):
        if f.w / f.h <= 1:  # a narrow film keeps its upper part
            top = f.h * (.55 if f.is_tall else .56)
            ground, room = rect(0, top, f.w, f.h - top, 0, paint), (f.left, top + 60, f.width, (f.low if f.is_tall else f.h - 60) - top - 80)
        else:
            width = max(f.w * .36, 560)
            ground, room = rect(f.w - width, 0, width, f.h, 0, paint), (f.w - width + 84, f.h * .22, width - 84 - 72, f.h * .56)
        return (grain(ground, .035, .8, .008) if material else ground), room, 1.05 if f.is_tall else 1
    return body


def frame_card(paint):
    def body(f, _):
        side = 40 if f.is_tall else 60
        top, low = (100, f.low - 130) if f.is_tall else (54, f.h - 150)
        d = f"M0 0H{f.w}V{f.h}H0Z" + round_line(spread(box(side, top, f.w - 2 * side, low - top, 28), 8)[::-1])
        return path(d, paint, fill_rule="evenodd"), (side + 4, low + (36 if f.is_tall else 32), f.w - 2 * side - (f.right if f.is_tall else 8), 72), 1.05 if f.is_tall else 1
    return body


def chapter(paint, material=False):
    def body(f, _):
        ground = rect(0, 0, f.w, f.h, 0, paint)
        return (grain(ground, .035, .8, .008) if material else ground), (f.left, f.h * .5 - 150, min(f.width, 1300), 340), 1
    return body


whole("line_lower", "Podpis osoby z cienką linią", "tags", line_lower, "Imię i nazwisko\nrola albo miejsce", 52, SANS, extra=LEFT, tags="podpis osoby dolny belka imię rola", animation=SOFT, second=.72, ground="corner", adapts=True, followsTint=True)
whole("line_quote", "Cytat z pionową linią", "marks", line_quote, "Zdanie, przy którym warto się zatrzymać\nautor, tytuł", 92, SERIF, extra=LEFT, tags="cytat linia pionowa", animation=DRAW, ground="side", second=.42, small=SANS, adapts=True, followsTint=True)
whole("line_chapter", "Rozdział z krótką linią", "marks", line_chapter, "Tytuł rozdziału", 128, SERIF, extra=LEFT, tags="rozdział linia tytuł", ground="side", adapts=True, followsTint=True)
whole("line_two", "Tytuł między dwiema liniami", "marks", line_two, "Pytanie dnia", 124, SERIF, tags="tytuł linie góra dół", ground="strip", animation=DRAW, adapts=True, followsTint=True)
whole("line_note", "Dopisek z linią do punktu", "marks", line_note, "Krótki dopisek", 46, SANS, extra=LEFT, tags="wskazanie linia opis punkt", animation=DRAW, adapts=True, followsTint=True)
whole("chapter_cream", "Plansza rozdziału: krem", "cards", chapter("#F3EEE3", True), "01\nTytuł rozdziału", 76, SERIF, "#98763C", LEFT, "rozdział plansza tytuł numer papier", second=1.8, title="#2A2620")
whole("chapter_dark", "Plansza rozdziału: grafit", "cards", chapter("#101216"), "01\nTytuł rozdziału", 76, SERIF, ACCENT, LEFT, "rozdział plansza tytuł numer ciemna", second=1.8, title="#F4F1EA")
whole("shade_bottom", "Przyciemnienie od dołu", "cinema", shade_bottom, "Jedno spokojne zdanie", 78, SERIF, tags="cień gradient napis dół czytelny")
whole("shade_left", "Przyciemnienie od lewej", "cinema", shade_side(True), "Myśl obok rozmówcy", 104, SERIF, extra=LEFT, tags="cień gradient bok tekst obok twarzy")
whole("shade_right", "Przyciemnienie od prawej", "cinema", shade_side(False), "Myśl obok rozmówcy", 104, SERIF, extra=LEFT, tags="cień gradient bok tekst obok twarzy")
whole("dim_all", "Ciemna zasłona na cały kadr", "cinema", dim_all, "Najważniejsze pytanie", 150, SERIF, tags="zasłona przyciemnienie tytuł pytanie")
whole("letterbox", "Kinowe pasy z napisem", "cinema", letterbox, "Krótki podpis sceny", 46, SERIF, tags="pasy kinowe format czarne panorama")
for key, name, paint, letters, ink, material in (("white", "biel", "#FFFFFF", SANS, INK, False), ("dark", "grafit", "#14161C", SANS, WHITE, False), ("paper", "krem", "#F3EEE3", SERIF, "#33281B", True)):
    whole(f"panel_{key}", f"Panel z listą: {name}", "cards", panel(paint, material), "Pierwszy krok\nDrugi krok\nTrzeci krok", 62, letters, ink, {**LIST, "lineSpacing": 1.25}, "panel bok pół ekranu lista notatki", SOFT)
whole("frame_thin", "Cienka ramka na cały kadr", "frames", frame_thin, "Miejsce i czas", 48, SERIF, extra=LEFT, tags="ramka cienka linia", adapts=True, followsTint=True)
for key, name, paint, ink in (("white", "biel", "#FFFFFF", INK), ("cream", "krem", "#F3EEE3", "#33281B"), ("black", "grafit", "#0F1013", WHITE)):
    whole(f"frame_card_{key}", f"Film w ramce z podpisem: {name}", "frames", frame_card(paint), "Podpis pod filmem", 46, SERIF, ink, LEFT, "ramka zaokrąglona film w środku podpis passepartout")


# MARK: One word that matters. The letters grow until they fill the mark.

def marked(font, room): return lambda color, grown: words(760, 200, room, "ważne słowo", 128 * grown, (*font, color, 1), followsTint=True)


HIGHLIGHT = "M44 38C240 32 540 35 712 30L721 66 713 102 724 165C500 171 240 166 40 173L34 132 42 96Z"
graphic("word_marker", "Słowo w zakreślaczu", "marks", animation=DRAW, isColorful=False, look="cienkie linie", tags=f"{ESSAY} zakreślacz słowo kluczowe marker wyróżnienie", scale=.33, text=words(760, 200, (52, 24, 656, 150), "ważne słowo", 128, (*SERIF, INK, 1)),
        forms=[{"ratio": TALL, "scale": .8, "text": words(760, 200, (52, 24, 656, 150), "ważne słowo", 170, (*SERIF, INK, 1))}])(lambda t: svg(760, 200, path(HIGHLIGHT, "#F2D15C", fill_opacity=.9)))
lined("word_underline", "Słowo z podkreśleniem", "marks", 760, 200, lambda color: path("M70 170C240 160 500 160 690 166", None, color, 7), 630, 860, f"{ESSAY} podkreślenie słowo kluczowe linia", text=marked(SERIF, (52, 16, 656, 136)))
lined("word_box", "Słowo w ramce", "marks", 760, 200, lambda color: rect(24, 24, 712, 152, 0, None, color, 5), 630, 860, f"{ESSAY} ramka słowo pojęcie prostokąt", text=marked(SANS, (66, 44, 628, 112)))


# MARK: Arrows without a style of their own

def arrow(key, name, line_, head, size=(700, 400)):
    wide = 330 * size[0] / 700
    lined(key, name, "arrows", *size, lambda color: path(line_, None, color, 13) + path(head, None, color, 13), wide, wide * 1.35, "strzałka wskazanie prosta czysta kierunek", x=.1, y=-.05)


arrow("arrow_clean", "Czysta strzałka", "M60 100H630", "M578 48L632 100 578 152", (700, 200))
arrow("arrow_curve", "Strzałka łukiem", "M60 330C120 130 360 60 610 150", "M540 82L616 152 522 190")
arrow("arrow_down", "Strzałka w dół", "M150 50V530", "M90 470L150 532 210 470", (300, 600))
arrow("arrow_turn", "Strzałka z zakrętem", "M60 70H470Q540 70 540 140V320", "M480 268L540 330 600 268")
arrow("arrow_back", "Strzałka powrotu", "M620 320V170Q620 100 550 100H90", "M142 48L88 100 142 152")
arrow("arrow_both", "Strzałka w obie strony", "M66 100H634", "M118 48L64 100 118 152M582 48L636 100 582 152", (700, 200))
