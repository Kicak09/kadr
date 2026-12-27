"""The pack "Wykresy". Charts are drawn by the app from values that can be edited, and grow by themselves (field `chart`, see KINDS).
The picture here gives their size and colours, and is what an older version of the app shows. No labels in it: they are written by the app.
The schemes at the end have words instead of values."""
import math
import re

from .kit import catalogue, circle, path, rect, svg
from .lines import CREAM, HONEY, INK, OCHRE

GRAPHICS, graphic = catalogue()

W, LINE, HOLE = 13, 15, "#2B2A28"
SHOW = {"entrance": "fade", "loop": "none", "exit": "fade", "length": .4, "strength": 1}
BRIGHT = {CREAM: INK, HONEY: OCHRE, HOLE: "#F4F1EA"}
SIZES = {"number": (600, 600), "ring": (600, 600), "pie": (1000, 720), "bars": (1000, 720), "rows": (1000, 720), "line": (1000, 720), "progress": (1000, 260), "battery": (700, 600), "comparison": (1000, 520),
         "axis": (1200, 420), "steps": (1200, 300), "map": (1000, 720), "venn": (1000, 720)}
TALL = {"pie": (800, 1000), "bars": (800, 1000), "rows": (800, 1000), "line": (800, 1000), "comparison": (800, 640), "progress": (800, 260), "axis": (800, 1000), "steps": (800, 1000), "map": (800, 1000), "venn": (800, 1000)}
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
        self.marked = chart.get("highlight", 0 if chart["kind"] in ("pie", "rows", "comparison", "map") else len(self.values) - 1)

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


def axis(p):
    is_tall, count = p.height > p.width, len(p.values)
    x, y = (p.left + 32, 0) if is_tall else (0, p.top + 40)
    body = path(f"M{x} {p.top}V{p.bottom}" if is_tall else f"M{p.left} {y}H{p.right}M{p.right - 30} {y - 30}L{p.right} {y}L{p.right - 30} {y + 30}", None, p.main, W)
    long = p.height if is_tall else p.width - 40
    for i in range(count):
        at = long * (i + .5) / count
        body += circle(x if is_tall else p.left + at, p.top + at if is_tall else y, 24, p.color(i))
    return body


def steps(p):
    is_tall, count, gap = p.height > p.width, len(p.values), 80
    long = ((p.height if is_tall else p.width) - gap * (count - 1)) / count
    body = ""
    for i in range(count):
        at = (long + gap) * i
        x, y, wide, high = (p.left + 70, p.top + at, p.width - 140, long) if is_tall else (p.left + at, p.top, long, p.height)
        body += rect(x, y, wide, high, 28, stroke=p.color(i), width=LINE, **p.inside(i))
        if i + 1 < count:
            a, b = (x + wide / 2, y + high) if is_tall else (x + wide, y + high / 2)
            body += path(f"M{a} {b + 16}V{b + 64}M{a - 20} {b + 44}L{a} {b + 64}L{a + 20} {b + 44}" if is_tall else f"M{a + 16} {b}H{a + 64}M{a + 44} {b - 20}L{a + 64} {b}L{a + 44} {b + 20}", None, p.main, 12)
    return body


def mind(p):
    others, x, y = len(p.values) - 1, p.left + p.width / 2, p.top + p.height / 2
    side, core, body = p.width * .3, p.width * .28, ""
    for i in range(others):
        sign, count = (1, (others + 1) // 2) if i % 2 == 0 else (-1, others // 2)
        at, high = p.top + p.height / count * (i // 2 + .5), min(150, p.height / count - 30)
        edge = p.right - side if sign > 0 else p.left + side
        body += path(f"M{x + sign * core / 2:.1f} {y:.1f}C{(x + sign * core / 2 + edge) / 2:.1f} {y:.1f} {(x + sign * core / 2 + edge) / 2:.1f} {at:.1f} {edge:.1f} {at:.1f}", None, p.main, 10) + rect(edge if sign > 0 else p.left, at - high / 2, side, high, 24, None, p.main, W)
    return body + rect(x - core / 2, y - 100, core, 200, 40, p.accent, p.accent, LINE, fill_opacity=.25)


def venn(p):
    is_tall = p.height > p.width
    long, across = (p.height, p.width) if is_tall else (p.width, p.height)
    r = min(across / 2, long / 3.12) - 8
    half, x, y = r * .56, p.left + p.width / 2, p.top + p.height / 2
    high = math.sqrt(r * r - half * half)
    (a, b), (c, d) = ((x - high, y), (x + high, y)) if is_tall else ((x, y - high), (x, y + high))
    lens = path(f"M{a:.1f} {b:.1f}A{r:.1f} {r:.1f} 0 0 1 {c:.1f} {d:.1f}A{r:.1f} {r:.1f} 0 0 1 {a:.1f} {b:.1f}Z", p.accent, fill_opacity=.35)
    return lens + "".join(circle(x if is_tall else x + sign * half, y + sign * half if is_tall else y, r, None, p.main, LINE) for sign in (-1, 1))


DRAWINGS = {"axis": axis, "steps": steps, "map": mind, "venn": venn, "number": number, "ring": ring, "pie": pie, "bars": bars, "rows": rows, "line": trend, "progress": progress, "battery": battery, "comparison": comparison}


def picture(chart, tall=False) -> str:
    kind = chart["kind"]
    width, height = TALL.get(kind, SIZES[kind]) if tall else SIZES[kind]
    card = {"dark": INK, "light": CREAM}.get(chart.get("ground"))
    return svg(width, height, (rect(0, 0, width, height, 44, card) if card else "") + DRAWINGS[kind](Page(chart, (width, height))))


def valued(id, name, kind, values, tags, scale=None, tall_scale=None, x=None, y=None, about="wykres liczba dane wartość", **fields):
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
    graphic(id, name, "charts", tags=f"{tags} {about}", animation=SHOW, look="spokojne linie", chart=chart, forms=forms, **place)(lambda _: picture(chart))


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


# MARK: Schemes

def scheme(id, name, kind, words, tags, **place):
    """Words at every place, no values: "Zaplanuj, Nagraj"; the app writes and draws them (ChartSpec.isScheme)."""
    valued(id, name, kind, ", ".join(f"{word.strip().replace(' ', '_')} 0" for word in words.split(",")), tags, about="wykres schemat spokojne", **place)


scheme("venn_circles", "Część wspólna", "venn", "Pasja, Praca, Powołanie", "zbiory wspólne porównanie różnice", scale=.42)
scheme("mind_map", "Mapa myśli", "map", "Mój film, Temat, Widz, Scenariusz, Muzyka, Obraz, Napisy", "myśli pomysły gałęzie skojarzenia temat", scale=.5, tall_scale=.9, x=.2)
scheme("time_axis", "Oś czasu", "axis", "1957 Sputnik, 1961 Gagarin, 1969 Księżyc, 1998 Stacja ISS", "czas historia etapy kolejność daty", scale=.6, x=0.0, y=.2)
scheme("flow_blocks", "Trzy kroki po kolei", "steps", "Zaplanuj, Nagraj, Opublikuj", "proces schemat kroki etapy kolejność", scale=.6, x=0.0, y=.2)
