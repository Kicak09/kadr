"""The pack "Wykresy". Charts are drawn by the app from values that can be edited, and grow by themselves (field `chart`, see KINDS).
The picture here gives their size and colours, and is what an older version of the app shows. No labels in it: they are written by the app.
The diagrams at the end hold no data and move by themselves; a title can name them."""
import math
import re

from .kit import catalogue, circle, drawn, for_bright_films, inout, out, path, rect, seg, svg
from .lines import CREAM, HONEY, INK, OCHRE

GRAPHICS, graphic = catalogue()

W, LINE, HOLE = 13, 15, "#2B2A28"
SHOW = {"entrance": "fade", "loop": "none", "exit": "fade", "length": .4, "strength": 1}
BRIGHT = {CREAM: INK, HONEY: OCHRE, HOLE: "#F4F1EA"}
SIZES = {"number": (600, 600), "ring": (600, 600), "pie": (1000, 720), "bars": (1000, 720), "rows": (1000, 720), "line": (1000, 720), "progress": (1000, 260), "battery": (700, 600), "comparison": (1000, 520)}
TALL = {"pie": (800, 1000), "bars": (800, 1000), "rows": (800, 1000), "line": (800, 1000), "comparison": (800, 640), "progress": (800, 260)}
# One stroke in a field of 100 by 160
DIGITS = {"0": "M50 0C84 0 96 36 96 80S84 160 50 160S4 124 4 80S16 0 50 0Z", "1": "M22 32L58 0V160", "2": "M6 44C6 16 24 0 50 0S94 16 94 42C94 82 32 106 6 160H96",
          "3": "M8 24C16 8 30 0 50 0C76 0 92 16 92 38C92 62 72 76 42 76C76 76 96 92 96 116C96 142 76 160 50 160C26 160 10 148 4 130", "4": "M72 160V0L4 112H98",
          "5": "M88 0H20L12 70C22 62 36 58 50 58C78 58 96 78 96 108C96 138 76 160 48 160C26 160 10 148 4 132", "6": "M86 14C76 4 64 0 52 0C18 0 4 40 4 92C4 136 22 160 50 160S96 140 96 110S78 62 50 62S6 80 4 108",
          "7": "M4 0H96L40 160", "8": "M50 74C26 74 12 58 12 38S26 0 50 0S88 16 88 38S74 74 50 74C22 74 4 92 4 116S22 160 50 160S96 142 96 116S78 74 50 74Z",
          "9": "M14 146C24 156 36 160 48 160C82 160 96 120 96 68C96 24 78 0 50 0S4 20 4 50S22 98 50 98S94 80 96 52",
          "%": "M84 4L16 156M4 28A22 22 0 1 1 48 28A22 22 0 1 1 4 28ZM52 132A22 22 0 1 1 96 132A22 22 0 1 1 52 132Z", "-": "M14 84H86"}


def digits(words, x, y, high, color, anchor=.5, width=W):
    """Written in one line; y = middle, anchor 0 = begins at x, 1 = ends there"""
    size, words = high / 160, [sign for sign in str(words) if sign in DIGITS]
    left = x - anchor * (len(words) * 134 - 34) * size
    return "".join(f'<g transform="translate({left + i * 134 * size:.1f} {y - high / 2:.1f}) scale({size:.4f})">' + path(DIGITS[sign], None, color, width / size) + "</g>" for i, sign in enumerate(words))


def round_piece(x, y, r, a, b):
    (x1, y1), (x2, y2) = [(x + r * math.sin(math.radians(v)), y - r * math.cos(math.radians(v))) for v in (a, b)]
    return f"M{x1:.1f} {y1:.1f}A{r} {r} 0 {int(b - a > 180)} 1 {x2:.1f} {y2:.1f}"


# MARK: Pictures of values

class Page:
    """Room for a chart inside its card, and the colours that can be read there"""
    def __init__(self, chart, size):
        self.chart, (width, height), self.ground = chart, size, chart.get("ground", "none")
        self.main, self.accent = (INK, OCHRE) if self.ground == "light" else (CREAM, HONEY)
        edge = 70 if self.ground != "none" else 24
        self.left, self.top, self.right, self.bottom = edge, edge, width - edge, height - edge
        self.width, self.height = width - 2 * edge, height - 2 * edge
        self.values = [item["value"] if isinstance(item, dict) else item for item in chart["values"]]
        self.unit = chart.get("unit", "") if chart.get("unit") == "%" else ""
        self.marked = chart.get("highlight", 0 if chart["kind"] in ("pie", "rows", "comparison") else len(self.values) - 1)

    def color(self, i): return self.accent if i == self.marked else self.main
    def inside(self, i): return {"fill": self.accent if i == self.marked else None, "fill_opacity": .3}
    def words(self, i, *place, **more): return digits(f"{self.values[i]}{self.unit}", *place, **more)


def slices(shares, x, y, r, gap):
    """Around one centre; the sides keep the same distance everywhere."""
    result, a, shift = [], 0, math.degrees(math.asin(gap / r))
    for share in shares:
        b = a + 360 * share / sum(shares)
        half, middle = math.radians((b - a) / 2), math.radians((a + b) / 2)
        result.append(round_piece(x, y, r, a + shift, b - shift) + f"L{x + gap / math.sin(half) * math.sin(middle):.1f} {y - gap / math.sin(half) * math.cos(middle):.1f}Z")
        a = b
    return result


def number(p):
    words = f"{p.values[0]}{p.unit}"
    return digits(words, p.left + p.width / 2, p.top + p.height / 2, min(300, p.width / (len(words) * 134 - 34) * 160), p.accent, width=22 if len(words) == 1 else LINE)


def ring(p):
    x, y, r = p.left + p.width / 2, p.top + p.height / 2, p.width / 2 - 20
    return circle(x, y, r, None, p.main, LINE, stroke_opacity=.3) + path(round_piece(x, y, r, 0, 3.6 * p.values[0]), None, p.accent, 26) + p.words(0, x, y, r * .48, p.main)


def pie(p):
    is_tall, count = p.height > p.width, len(p.values)
    r = min(p.width / 2 - 20, p.height * .32) if is_tall else p.height / 2 - 20
    x, y = p.left + (p.width / 2 if is_tall else r + 10), p.top + r + 10
    step = min(110, (p.height * .3 if is_tall else p.height * .8) / count)
    body = ""
    for i, d in enumerate(slices(p.values, x, y, r, 15)):
        at = (p.left + p.width * .3, p.bottom - step * (count - i - .5)) if is_tall else (x + r + 90, y + step * (i - (count - 1) / 2))
        body += path(d, stroke=p.color(i), width=LINE, **p.inside(i)) + circle(*at, 14, p.color(i)) + p.words(i, at[0] + 48, at[1], min(60, step * .6), p.color(i), 0, 9)
    return body


def lines_behind(p, low, high):
    return "".join(path(f"M{p.left} {y:.1f}H{p.right}", None, p.main, 5, stroke_opacity=.3) for y in (low + (high - low) * k / 3 for k in (1, 2, 3))) if p.chart.get("grid") else ""


def bars(p):
    base, top, step = p.bottom - 60, p.top + 90, p.width / len(p.values)
    body = lines_behind(p, base, top) + path(f"M{p.left} {base}H{p.right}", None, p.main, LINE)
    for i, v in enumerate(p.values):
        x, wide, h = p.left + step * (i + .17), step * .66, (base - top) * v / max(p.values)
        body += path(f"M{x:.1f} {base}V{base - h:.1f}h{wide:.1f}V{base}", stroke=p.color(i), width=LINE, **p.inside(i)) + p.words(i, x + wide / 2, base - h - 50, min(54, step * .42), p.color(i), width=8)
    return body


def rows(p, thick=.5):
    body, step = "", p.height / len(p.values)
    for i, v in enumerate(p.values):
        y, long, high = p.top + step * (i + .5), (p.width - 260) * v / max(p.values), min(130, step * thick)
        body += rect(p.left + 8, y - high / 2, long, high, 16, stroke=p.color(i), width=LINE, **p.inside(i)) + p.words(i, p.left + long + 50, y, min(66, high * .8), p.color(i), 0, 9)
    return body


def comparison(p): return rows(p, .62)


def trend(p):
    second = p.chart.get("second", [])
    low, high = min(0, *p.values, *second), max(*p.values, *second)
    base, top = p.bottom - 60, p.top + 100
    def at(i, v): return p.left + 30 + (p.width - 60) * i / (len(p.values) - 1), base - (base - top) * (v - low) / (high - low)
    points, zero = [at(i, v) for i, v in enumerate(p.values)], at(0, 0)[1]
    way = "M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in points)
    body = lines_behind(p, base, top) + path(f"M{p.left} {zero:.1f}H{p.right}", None, p.main, 9, stroke_opacity=.3)
    if p.chart.get("area"): body += path(f"{way}V{zero:.1f}H{points[0][0]:.1f}Z", p.accent, fill_opacity=.18)
    if second: body += path("M" + "L".join("%.1f %.1f" % at(i, v) for i, v in enumerate(second)), None, p.main, LINE, stroke_opacity=.55)
    body += path(way, None, p.accent, LINE) + "".join(circle(x, y, 20 if i == p.marked else 13, p.accent) for i, (x, y) in enumerate(points))
    x, y = points[p.marked]
    return body + p.words(p.marked, min(x, p.right - 60), y - 66, 60, p.accent, width=9)


def progress(p):
    y = p.bottom - 45
    return p.words(0, p.right, p.top + 45, 72, p.main, 1, 10) + rect(p.left, y - 32, p.width, 64, 32, None, p.main, LINE) + rect(p.left, y - 32, p.width * p.values[0] / 100, 64, 32, p.accent)


def battery(p):
    wide, high = p.width - 70, p.height * .5
    return (rect(p.left + 8, p.top + 30, wide, high, 44, None, p.main, LINE) + path(f"M{p.right - 20} {p.top + 30 + high * .33:.1f}V{p.top + 30 + high * .67:.1f}", None, p.main, LINE)
            + rect(p.left + 42, p.top + 64, (wide - 68) * p.values[0] / 100, high - 68, 22, p.accent) + p.words(0, p.left + 8 + wide / 2, p.bottom - 80, 110, p.main))


DRAWINGS = {"number": number, "ring": ring, "pie": pie, "bars": bars, "rows": rows, "line": trend, "progress": progress, "battery": battery, "comparison": comparison}


def picture(chart, tall=False) -> str:
    kind = chart["kind"]
    width, height = TALL.get(kind, SIZES[kind]) if tall else SIZES[kind]
    card = {"dark": INK, "light": CREAM}.get(chart.get("ground"))
    return svg(width, height, (rect(0, 0, width, height, 44, card) if card else "") + DRAWINGS[kind](Page(chart, (width, height))))


def valued(id, name, kind, values, tags, scale=None, tall_scale=None, x=None, y=None, **fields):
    """A graphic that the app draws from values: "Dom 45, Praca 30"; _ stands for a space in a label."""
    values = [{"value": int(value), **({"label": " ".join(label).replace("_", " ")} if label else {})} for *label, value in (item.split() for item in values.split(", "))]
    chart = {"kind": kind, "values": values, **fields}
    wide, narrow = {"number": (.26, .5), "ring": (.22, .46), "battery": (.24, .46), "progress": (.42, .82)}.get(kind, (.42, .84))
    place = {"x": 0.0, "y": .3} if kind == "progress" else {"x": .24, "y": 0.0}
    place = {"scale": scale or wide, **place, **({"x": x} if x is not None else {}), **({"y": y} if y is not None else {})}
    tall = {"scale": tall_scale or narrow, "x": 0.0, "y": -.14}
    forms = []
    for is_dark in (False, True):
        if is_dark and "ground" in fields: break  # a card brings its own ground
        for ratio, more in ((16 / 9, {}), (9 / 16, tall)):
            is_tall = ratio < 1 and kind in TALL
            if not is_dark and ratio > 1: continue
            form = {"ratio": ratio, **({"isDark": True} if is_dark else {}), **more}
            if is_dark or is_tall:
                def draw(_, is_dark=is_dark, is_tall=is_tall):
                    found = picture(chart, is_tall)
                    return re.sub("|".join(BRIGHT), lambda color: BRIGHT[color[0]], found) if is_dark else found
                form.update(draw=draw, suffix="_".join(["tall"] * is_tall + ["dark"] * is_dark))
            forms.append(form)
    graphic(id, name, "charts", tags=f"{tags} wykres liczba dane wartość", animation=SHOW, look="spokojne linie", chart=chart, forms=forms, **place)(lambda _: picture(chart))


# MARK: Bars

DAYS, YEARS = "Pn 12, Wt 19, Śr 16, Czw 24, Pt 31", "2022 12, 2023 19, 2024 16, 2025 31"
valued("bar_chart", "Wykres słupkowy", "bars", YEARS, "słupki wyniki lata")
valued("bars_three", "Trzy słupki", "bars", "Maj 14, Czerwiec 22, Lipiec 30", "słupki porównanie miesiące")
valued("bars_week", "Słupki: dni tygodnia", "bars", DAYS, "słupki tydzień dni", grid=True)
valued("bars_peak", "Słupki z wyróżnionym", "bars", "Pn 12, Wt 19, Śr 34, Czw 24, Pt 21", "słupki tydzień rekord najlepszy wyróżnienie", highlight=2)
valued("bars_dark", "Słupki na ciemnej karcie", "bars", YEARS, "słupki karta ciemna", ground="dark")
valued("bars_light", "Słupki na jasnej karcie", "bars", YEARS, "słupki karta jasna", ground="light")
valued("rows_chart", "Paski z nazwami", "rows", "Sen 33, Praca 30, Dom 21, Dojazdy 16", "poziome ranking lista udział", unit="%")
valued("rows_dark", "Paski na ciemnej karcie", "rows", "Sen 33, Praca 30, Dom 21, Dojazdy 16", "poziome ranking karta ciemna", unit="%", ground="dark")

# MARK: Lines

WEEK = "Pn 4, Wt 9, Śr 7, Czw 15, Pt 21"
valued("line_chart", "Wykres liniowy", "line", WEEK, "trend rośnie spada")
valued("line_area", "Linia z polem", "line", WEEK, "trend rośnie obszar wypełnienie", area=True)
valued("line_two", "Dwie linie", "line", "Sty 12, Lut 18, Mar 26, Kwi 40", "trend porównanie dwie serie", second=[10, 13, 15, 22], names=["Ten rok", "Poprzedni"], grid=True)
valued("line_dark", "Linia na ciemnej karcie", "line", WEEK, "trend karta ciemna", area=True, ground="dark")
valued("line_light", "Linia na jasnej karcie", "line", WEEK, "trend karta jasna", area=True, ground="light")

# MARK: Shares

valued("pie_chart", "Wykres kołowy", "pie", "Dom 45, Praca 30, Reszta 25", "udział procent podział", unit="%")
valued("pie_dark", "Koło na ciemnej karcie", "pie", "Dom 45, Praca 30, Reszta 25", "udział procent karta ciemna", unit="%", ground="dark")
valued("percent_ring", "Pierścień z procentem", "ring", "75", "procent postęp udział", unit="%")
valued("progress_value", "Pasek z procentem", "progress", "Postęp 60", "postęp procent wypełnienie", unit="%")
valued("battery", "Bateria", "battery", "80", "bateria energia zasięg siły ładowanie", unit="%")
valued("comparison", "Porównanie dwóch wartości", "comparison", "Przed 800, Po 1200", "porównanie przed po różnica więcej mniej", highlight=1)
valued("comparison_light", "Porównanie na jasnej karcie", "comparison", "Przed 800, Po 1200", "porównanie przed po karta jasna", highlight=1, ground="light")

# MARK: Numbers

valued("counter", "Rosnąca liczba", "number", "widzów 1850", "licznik wynik statystyka")
valued("counter_money", "Kwota w złotych", "number", "oszczędności 2400", "pieniądze kwota cena koszt", unit="zł")
valued("counter_percent", "Duży procent", "number", "osób 73", "procent wynik statystyka", unit="%")
valued("counter_km", "Liczba kilometrów", "number", "dystans 24", "kilometry droga dystans trasa", unit="km")


def plain(color, size): return {"fontID": "Plus Jakarta Sans", "accentFontID": "Plus Jakarta Sans", "weight": 600, "textColor": color, "accentColor": color, "size": size, "tracking": 0, "lineSpacing": 1.0, "shadowOpacity": 0, "backing": 0, "animation": "fadeLift", "emphasis": "keywords"}


def in_ring(rgb, size): return {"area": {"x": .26, "y": .26, "width": .48, "height": .48}, "sample": "1", "style": plain({**dict(zip(("red", "green", "blue"), rgb)), "alpha": 1}, size)}


def ring_alone(color): return svg(400, 400, path("M250 47A161 161 0 1 1 200 39", None, color, W))


LIGHT_INK, DARK_INK = (.961, .922, .851), (.106, .110, .122)
graphic("number_circle", "Numer w kółku", "charts", tags="numer krok etap punkt cyfra kółko", animation={**SHOW, "entrance": "drawAround", "length": .6}, look="spokojne linie", scale=.13, x=-.36, y=-.3, text=in_ring(LIGHT_INK, .062),
        forms=[{"ratio": 9 / 16, "scale": .24, "x": -.3, "y": -.24, "text": in_ring(LIGHT_INK, .085)}, {"ratio": 16 / 9, "isDark": True, "draw": lambda _: ring_alone(INK), "suffix": "dark", "text": in_ring(DARK_INK, .062)},
               {"ratio": 9 / 16, "isDark": True, "scale": .24, "x": -.3, "y": -.24, "draw": lambda _: ring_alone(INK), "suffix": "dark", "text": in_ring(DARK_INK, .085)}])(lambda _: ring_alone(CREAM))



# MARK: Diagrams

def diagram(id, name, tags, ways=None, length=1.5, **place):
    def add(function):
        return graphic(id, name, "charts", "once", length=length, tags=f"{tags} wykres schemat spokojne", ways=ways, animation=SHOW, look="spokojne linie",
                       forms=for_bright_films(function, BRIGHT, {"scale": min(.9, place.get("scale", .3) * 1.8), "x": 0.0, "y": -.12 if place.get("y", 0) == 0 else place["y"]}), **{"scale": .3, "x": .25, "y": 0.0, **place})(function)
    return add


@diagram("venn_circles", "Część wspólna", "zbiory wspólne porównanie różnice", ("Schodzą się", "Rozchodzą się"))
def venn(t):
    p, q = inout(seg(t, 0, .7)), inout(seg(t, .6, 1))
    a, b, r = 230 + 70 * p, 570 - 70 * p, 190
    half = (b - a) / 2
    high = math.sqrt(max(r * r - half * half, 0))
    lens = path(f"M400 {250 - high:.1f}A{r} {r} 0 0 1 400 {250 + high:.1f}A{r} {r} 0 0 1 400 {250 - high:.1f}Z", HONEY, fill_opacity=round(.55 * q, 3)) if q > .01 and half < r else ""
    return svg(800, 500, lens + circle(a, 250, r, None, CREAM, W) + circle(b, 250, r, None, CREAM, W))


@diagram("mind_map", "Mapa myśli", "myśli pomysły gałęzie skojarzenia temat", ("Rozrasta się", "Zwija się"), scale=.36)
def mind(t):
    body = ""
    for i, (x, y) in enumerate(((150, 110), (650, 110), (110, 300), (690, 300), (150, 490), (650, 490))):
        p, side = inout(seg(t, .15 + .07 * i, .5 + .07 * i)), 1 if x > 400 else -1
        body += drawn(f"M{400 + 92 * side} 300C{400 + 170 * side} 300 {x - 130 * side} {y} {x - 50 * side} {y}", p, CREAM, W)
        q = out(seg(t, .42 + .07 * i, .62 + .07 * i))
        if q > .02: body += circle(x, y, 44 * q, None, CREAM, W)
    q = out(seg(t, 0, .25))
    return svg(800, 600, body + (circle(400, 300, 86 * q, HONEY, HONEY, W, fill_opacity=.25) if q > .02 else ""))


@diagram("time_axis", "Oś czasu", "czas historia etapy kolejność daty", ("Rysuje się", "Znika"), scale=.6, x=0.0, y=.2)
def axis(t):
    p = inout(seg(t, 0, .8))
    body = drawn("M50 110H1130", p, CREAM, W) + drawn("M1096 72L1136 110L1096 148", seg(t, .78, 1), CREAM, W)
    for i in range(4):
        x = 170 + 260 * i
        q = out(seg(p, (x - 50) / 1080, (x - 50) / 1080 + .12))
        if q > .02: body += circle(x, 110, 26 * q, HONEY if i == 3 else HOLE, HONEY if i == 3 else CREAM, W)
    return svg(1200, 220, body)


@diagram("flow_blocks", "Trzy kroki po kolei", "proces schemat kroki etapy kolejność", ("Rysuje się", "Znika"), scale=.6, x=0.0, y=.2)
def flow(t):
    body = ""
    for i in range(3):
        left, color = 40 + 410 * i, HONEY if i == 2 else CREAM
        body += drawn(f"M{left + 24} 40H{left + 256}Q{left + 280} 40 {left + 280} 64V196Q{left + 280} 220 {left + 256} 220H{left + 24}Q{left} 220 {left} 196V64Q{left} 40 {left + 24} 40Z", inout(seg(t, .3 * i, .3 * i + .34)), color, W)
        if i < 2: body += drawn(f"M{left + 312} 130H{left + 376}M{left + 350} 102L{left + 378} 130L{left + 350} 158", inout(seg(t, .3 * i + .24, .3 * i + .42)), CREAM, W)
    return svg(1180, 260, body)
