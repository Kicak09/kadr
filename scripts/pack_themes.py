"""Contents of the themed packs built by build_pack.py. Names and sample texts are general on purpose."""
from __future__ import annotations

import math
import random

WHITE, BLACK, YELLOW, GREEN = "#F7F7F5", "#111111", "#FFD400", "#C6F135"
ORANGE, STEEL, BLUEPRINT = "#FF6B1A", "#2A3138", "#8FC7FF"
GOLD, CREAM, WINE, NAVY = "#E3B565", "#F5EBD9", "#7A1F2B", "#15233F"
RED, FIR, ICE = "#C8202F", "#1F5B3C", "#D9ECFF"


def rgba(color: str) -> dict:
    value = int(color[1:], 16)
    return {"red": (value >> 16) / 255, "green": (value >> 8 & 255) / 255, "blue": (value & 255) / 255, "alpha": 1}


def text(font, size, color=WHITE, y=0.5, animation="fadeLift", weight=400, accent=None, accent_color=YELLOW, box=None, outline=None, upper=None, **more) -> dict:
    style = {"fontID": font, "accentFontID": accent or font, "weight": weight, "size": size, "textColor": rgba(color), "accentColor": rgba(accent_color),
             "verticalPosition": y, "animation": animation, "shadowOpacity": 0 if box else 0.35, **more}
    if box: style["boxColor"] = rgba(box)
    if outline: style["outline"] = outline
    if upper: style["isUppercase"] = True
    return style


# MARK: Drawings (SVG). A stroke drawn by hand: a smooth line with a slightly uneven width.

def svg(width, height, body) -> str:
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" viewBox="0 0 {width} {height}">{body}</svg>'


def brush(points, width, color, seed=1, taper=True) -> str:
    noise = random.Random(seed)
    dense = []
    ends = [points[0], *points, points[-1]]
    for a, b, c, d in zip(ends, ends[1:], ends[2:], ends[3:]):
        for step in range(24):
            t = step / 24
            dense.append(tuple(0.5 * (2 * b[i] + (c[i] - a[i]) * t + (2 * a[i] - 5 * b[i] + 4 * c[i] - d[i]) * t * t + (3 * b[i] - a[i] - 3 * c[i] + d[i]) * t ** 3) for i in (0, 1)))
    dense.append(points[-1])
    left, right, phase = [], [], noise.random() * 6
    for i, (x, y) in enumerate(dense):
        (x0, y0), (x1, y1) = dense[max(i - 1, 0)], dense[min(i + 1, len(dense) - 1)]
        length = math.hypot(x1 - x0, y1 - y0) or 1
        t = i / (len(dense) - 1)
        w = width / 2 * (1 + 0.13 * math.sin(phase + t * 11) + 0.07 * math.sin(phase * 2 + t * 27))
        if taper: w *= min(1, 0.45 + t * 5, 0.5 + (1 - t) * 6)
        nx, ny = -(y1 - y0) / length * w, (x1 - x0) / length * w
        left.append((x + nx, y + ny)); right.append((x - nx, y - ny))
    outline = " ".join(f"{x:.1f},{y:.1f}" for x, y in left + right[::-1])
    return f'<polygon points="{outline}" fill="{color}" stroke="{color}" stroke-width="{width * 0.18:.1f}" stroke-linejoin="round"/>'


def arrow(color, flip=False, straight=False, seed=3) -> str:
    curve = [(70, 90), (300, 110), (520, 230), (650, 420)] if not straight else [(60, 250), (360, 240), (700, 250)]
    (x, y), angle = curve[-1], math.atan2(curve[-1][1] - curve[-2][1], curve[-1][0] - curve[-2][0]) + (0.35 if not straight else 0)
    body = brush(curve, 34, color, seed)
    for side in (2.55, -2.55):
        body += brush([(x, y), (x + 95 * math.cos(angle + side), y + 95 * math.sin(angle + side)), (x + 185 * math.cos(angle + side * 0.97), y + 185 * math.sin(angle + side * 0.97))], 34, color, seed + 1)
    return svg(800, 500, f'<g transform="translate(800 0) scale(-1 1)">{body}</g>' if flip else body)


def scribble_circle(color, seed=5) -> str:
    noise = random.Random(seed)
    points = [(400 + (330 + noise.uniform(-14, 14) + i * 1.6) * math.cos(i / 22 * 2 * math.pi - 2.3), 250 + (180 + noise.uniform(-10, 10) + i) * math.sin(i / 22 * 2 * math.pi - 2.3)) for i in range(25)]
    return svg(800, 500, brush(points, 20, color, seed))


def underline(color, double=False) -> str:
    body = brush([(40, 90), (250, 70), (520, 78), (760, 62)], 26, color, 8)
    if double: body += brush([(110, 150), (330, 132), (690, 128)], 20, color, 9)
    return svg(800, 200, body)


def strokes(color, *lines, size=(500, 500), width=46) -> str:
    return svg(*size, "".join(brush(line, width, color, 10 + i) for i, line in enumerate(lines)))


def strip(color, jagged=True, seed=4) -> str:
    noise = random.Random(seed)
    if jagged:
        right = [(770 + noise.uniform(-14, 14), 30 + i * 20) for i in range(8)]
        left = [(30 + noise.uniform(-14, 14), 170 - i * 20) for i in range(8)]
        points = " ".join(f"{x:.0f},{y:.0f}" for x, y in right + left)
        return svg(800, 200, f'<polygon points="{points}" fill="{color}"/>')
    return svg(800, 200, f'<rect x="20" y="25" width="760" height="150" rx="16" fill="{color}"/>')


def number(value, color, plate="#14161B") -> str:
    """A numeral in an open ring on a dark plate, readable on every picture"""
    return svg(400, 400, f'<circle cx="200" cy="200" r="164" fill="{plate}" fill-opacity=".82"/><circle cx="200" cy="200" r="182" fill="none" stroke="{color}" stroke-width="11" stroke-linecap="round" stroke-dasharray="960 184" transform="rotate(-62 200 200)"/><text x="200" y="266" font-family="PackHeavy" font-size="186" text-anchor="middle" fill="{color}">{value}</text>')


def sheet(kind, paper, ink) -> str:
    shadow = '<defs><filter id="s" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="14" stdDeviation="16" flood-opacity=".45"/></filter></defs>'
    lines = ""
    if kind == "grid":
        lines = "".join(f'<path d="M{70 + i * 44} 50V650M50 {70 + i * 44}H750" stroke="{ink}" stroke-width="2" opacity=".22" clip-path="inset(0)"/>' for i in range(14)) + f'<path d="M686 50V650M730 50V650" stroke="{ink}" stroke-width="2" opacity=".22"/>'
    elif kind == "lines":
        lines = "".join(f'<path d="M50 {150 + i * 62}H750" stroke="{ink}" stroke-width="3" opacity=".28"/>' for i in range(8)) + '<path d="M150 50V650" stroke="#D8505A" stroke-width="3" opacity=".6"/>'
    fold = '<path d="M750 560V650H50V50H750Z" fill="none"/>'
    return svg(800, 700, f'{shadow}<g filter="url(#s)"><path d="M50 50H750V650H50Z" fill="{paper}"/></g>{lines}{fold}')


def bubble(fill, ink) -> str:
    dots = "".join(f'<circle cx="{270 + i * 130}" cy="220" r="34" fill="{ink}"/>' for i in range(3))
    return svg(800, 540, f'<path d="M110 40H690Q760 40 760 110V330Q760 400 690 400H330L190 510 210 400H110Q40 400 40 330V110Q40 40 110 40Z" fill="{fill}"/>{dots}')


def corners(color) -> str:
    return svg(800, 500, f'<g fill="none" stroke="{color}" stroke-width="16" stroke-linecap="square"><path d="M30 140V30H140M660 30H770V140M770 360V470H660M140 470H30V360"/></g>')


def hazard() -> str:
    bars = "".join(f'<path d="M{i * 90} 150L{i * 90 + 75} 0H{i * 90 + 120}L{i * 90 + 45} 150Z" fill="{BLACK}"/>' for i in range(-1, 14))
    return svg(1200, 150, f'<rect width="1200" height="150" fill="#FFC20E"/>{bars}')


def gear(color) -> str:
    teeth = "".join(f'<rect x="222" y="20" width="56" height="100" rx="10" transform="rotate({i * 36} 250 250)"/>' for i in range(10))
    return svg(500, 500, f'<defs><mask id="m"><rect width="500" height="500" fill="#fff"/><circle cx="250" cy="250" r="78" fill="#000"/></mask></defs><g fill="{color}" mask="url(#m)">{teeth}<circle cx="250" cy="250" r="172"/></g>')


def ruler(color) -> str:
    ticks = "".join(f'<path d="M{40 + i * 36} 40V{110 if i % 5 == 0 else 80}" stroke="{color}" stroke-width="6"/>' for i in range(21))
    return svg(800, 160, f'<path d="M40 40H760M40 14V66M760 14V66" stroke="{color}" stroke-width="8"/>{ticks}')


def callout(color) -> str:
    return svg(800, 400, f'<g stroke="{color}" fill="none" stroke-width="8"><circle cx="110" cy="290" r="62"/><path d="M110 200V250M110 330V380M20 290H70M150 290H200M155 246L330 90H770"/></g><circle cx="110" cy="290" r="12" fill="{color}"/>')


def warning(fill, ink) -> str:
    return svg(500, 450, f'<path d="M250 40L460 410H40Z" fill="{fill}" stroke="{fill}" stroke-width="50" stroke-linejoin="round"/><path d="M250 150V290" stroke="{ink}" stroke-width="44" stroke-linecap="round"/><circle cx="250" cy="362" r="27" fill="{ink}"/>')


def stamp_ring(color) -> str:
    return svg(500, 500, f'<g fill="none" stroke="{color}"><circle cx="250" cy="250" r="225" stroke-width="16"/><circle cx="250" cy="250" r="190" stroke-width="6"/></g>' + brush([(140, 260), (225, 345), (370, 165)], 46, color, 4))


def divider(color) -> str:
    side = '<path d="M430 60H700" stroke-width="5"/><path d="M700 60q30 -28 60 0q-30 28 -60 0" stroke-width="5"/>'
    return svg(800, 120, f'<g fill="none" stroke="{color}">{side}<g transform="translate(800 0) scale(-1 1)">{side}</g></g><path d="M400 26L434 60 400 94 366 60Z" fill="{color}"/>')


def quote(color) -> str:
    return svg(500, 400, f'<g fill="{color}"><path d="M60 350V210Q60 70 210 50V110Q140 130 138 200H210V350Z"/><path d="M280 350V210Q280 70 430 50V110Q360 130 358 200H430V350Z"/></g>')


def rays(color, count=24, inner=110) -> str:
    body = "".join(f'<path d="M250 {250 - inner}L{250 - 5} {20 if i % 2 == 0 else 70}H255Z" transform="rotate({i * 360 / count} 250 250)"/>' for i in range(count))
    return svg(500, 500, f'<g fill="{color}">{body}</g>')


def arch(color) -> str:
    return svg(600, 900, f'<g fill="none" stroke="{color}"><path d="M40 860V330Q60 130 300 40Q540 130 560 330V860Z" stroke-width="14"/><path d="M74 826V336Q94 160 300 78Q506 160 526 336V826Z" stroke-width="5"/></g>')


def branch(color) -> str:
    leaves = "".join(f'<path d="M0 0Q34 -40 96 -32Q62 14 0 0Z" transform="translate({120 + i * 66} {250 - 34 * math.sin(i / 8 * 3.1):.0f}) rotate({(-38 if i % 2 else 52)})"/>' for i in range(9))
    return svg(800, 400, f'<g fill="{color}">{leaves}</g><path d="M60 268Q380 160 730 250" stroke="{color}" stroke-width="9" fill="none" stroke-linecap="round"/>')


def candle(color, flame) -> str:
    return svg(300, 640, f'<defs><radialGradient id="g"><stop offset="0" stop-color="{flame}" stop-opacity=".75"/><stop offset="1" stop-color="{flame}" stop-opacity="0"/></radialGradient></defs><circle cx="150" cy="150" r="148" fill="url(#g)"/>'
               f'<path d="M150 50Q205 130 184 178Q170 210 150 210Q130 210 116 178Q95 130 150 50Z" fill="{flame}"/><path d="M150 120Q172 160 162 184Q150 202 138 184Q128 160 150 120Z" fill="#FFF7DF"/><path d="M150 200V250" stroke="#2A211B" stroke-width="8"/><path d="M95 250Q150 232 205 250V610H95Z" fill="{color}"/>')


def book(color) -> str:
    half = '<path d="M400 120Q540 40 740 80V420Q540 380 400 460Z"/><path d="M460 180Q560 140 680 152M460 250Q560 210 680 222M460 320Q560 280 680 292"/>'
    return svg(800, 500, f'<g fill="none" stroke="{color}" stroke-width="16" stroke-linejoin="round" stroke-linecap="round">{half}<g transform="translate(800 0) scale(-1 1)">{half}</g></g>')


def star(color, rays_too=True) -> str:
    glow = f'<defs><radialGradient id="g"><stop offset="0" stop-color="{color}" stop-opacity=".8"/><stop offset="1" stop-color="{color}" stop-opacity="0"/></radialGradient></defs><circle cx="250" cy="250" r="240" fill="url(#g)" opacity=".6"/>' if rays_too else ""
    return svg(500, 500, glow + f'<path d="M250 20Q262 214 480 250Q262 286 250 480Q238 286 20 250Q238 214 250 20Z" fill="{color}"/><path d="M250 130Q262 238 370 250Q262 262 250 370Q238 262 130 250Q238 238 250 130Z" fill="#FFFBEF" transform="rotate(45 250 250)"/>')


def snowflake(color) -> str:
    arm = '<path d="M250 250V40M250 110L205 65M250 110L295 65M250 170L195 115M250 170L305 115"/>'
    return svg(500, 500, f'<g fill="none" stroke="{color}" stroke-width="16" stroke-linecap="round">' + "".join(f'<g transform="rotate({i * 60} 250 250)">{arm}</g>' for i in range(6)) + "</g>")


def garland() -> str:
    body, colors = '<path d="M0 40Q300 210 600 80Q900 200 1200 30" fill="none" stroke="#20352A" stroke-width="9"/>', ["#FFC24B", "#E8413C", "#54B36B", "#5DA8FF"]
    for i in range(12):
        t = (i + 0.5) / 12
        if t < 0.5: u = t * 2; y = (1 - u) ** 2 * 40 + 2 * u * (1 - u) * 210 + u * u * 80
        else: u = (t - 0.5) * 2; y = (1 - u) ** 2 * 80 + 2 * u * (1 - u) * 200 + u * u * 30
        x, color = t * 1200, colors[i % 4]
        body += f'<g transform="translate({x:.0f} {y:.0f}) rotate({(-1) ** i * 9})"><ellipse cx="0" cy="52" rx="44" ry="52" fill="{color}" opacity=".28"/><rect x="-11" y="0" width="22" height="22" rx="4" fill="#20352A"/><path d="M0 92Q-28 62 -20 34Q0 14 20 34Q28 62 0 92Z" fill="{color}"/><path d="M-8 40Q-14 56 -6 68" stroke="#fff" stroke-width="5" fill="none" opacity=".7" stroke-linecap="round"/></g>'
    return svg(1200, 260, body)


def bauble(color, gold) -> str:
    return svg(400, 540, f'<defs><radialGradient id="g" cx=".35" cy=".3"><stop offset="0" stop-color="#fff" stop-opacity=".75"/><stop offset=".35" stop-color="#fff" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".4"/></radialGradient></defs><path d="M200 0V90" stroke="{gold}" stroke-width="6"/><rect x="165" y="80" width="70" height="48" rx="8" fill="{gold}"/><circle cx="200" cy="310" r="190" fill="{color}"/>'
               f'<path d="M16 270Q200 340 384 270L390 320Q200 392 11 320Z" fill="{gold}"/><circle cx="200" cy="310" r="190" fill="url(#g)"/>')


def fir(color) -> str:
    """Twig with side twigs; single needles stay visible."""
    def twig(x, y, angle, length, needle):
        dx, dy, body = math.cos(angle), math.sin(angle), ""
        for i in range(int(length / 13)):
            t = i * 13 / length
            size = needle * (0.55 + 0.45 * math.sin(math.pi * min(1, t + 0.25)))
            for side in (0.75, -0.75):
                px, py = x + dx * t * length, y + dy * t * length
                body += f'M{px:.0f} {py:.0f}l{size * math.cos(angle + side):.0f} {size * math.sin(angle + side):.0f}'
        return body, f'M{x:.0f} {y:.0f}l{dx * length:.0f} {dy * length:.0f}'

    twigs = [twig(40, 230, -0.12, 690, 60)] + [twig(40 + d, 230 - d * 0.12, -0.12 + a, n, 44) for d, a, n in ((150, -0.55, 230), (210, 0.55, 210), (340, -0.55, 200), (400, 0.55, 170))]
    return svg(800, 400, f'<path d="{"".join(w for _, w in twigs)}" stroke="#5B3D26" stroke-width="10" stroke-linecap="round"/><path d="{"".join(n for n, _ in twigs)}" stroke="{color}" stroke-width="6" stroke-linecap="round"/>')


def gift(box, ribbon) -> str:
    return svg(500, 520, f'<rect x="60" y="210" width="380" height="280" rx="12" fill="{box}"/><rect x="36" y="150" width="428" height="84" rx="12" fill="{box}"/><rect x="36" y="214" width="428" height="20" fill="#000" opacity=".18"/><rect x="215" y="150" width="70" height="340" fill="{ribbon}"/><path d="M250 150Q120 160 120 80Q130 10 200 50Q240 80 250 150Q260 80 300 50Q370 10 380 80Q380 160 250 150Z" fill="none" stroke="{ribbon}" stroke-width="34" stroke-linejoin="round"/>')


# MARK: Packs

def common_marks(main, second) -> list:
    return [("arrow", "Strzałka", arrow(main)), ("arrow_left", "Strzałka w lewo", arrow(main, flip=True)), ("arrow_straight", "Strzałka prosta", arrow(second, straight=True)),
            ("circle", "Zakreślenie", scribble_circle(second)), ("underline", "Podkreślenie", underline(main))]


THEMES = {
    "nauka": {
        "name": "Nauka i praca", "about": "Czytelne tytuły, żółty marker, kartki i strzałki do filmów, które coś tłumaczą.",
        "looks": [
            ("studio", "Czyste studio", dict(contrast=0.22, lift=(0.012, 0.012, 0.014), top=(1, 1, 1), saturation=1.02, greens=0.1, blues=0.1), dict()),
            ("daylight", "Biurko przy oknie", dict(contrast=0.18, lift=(0.02, 0.022, 0.03), top=(1, 1, 0.985), shadows=(-0.004, 0, 0.012), lights=(0.012, 0.008, -0.006), saturation=0.95, greens=0.25, blues=0.15), dict(bloom=0.10)),
            ("focus", "Skupienie", dict(contrast=0.42, lift=(0.012, 0.016, 0.022), top=(0.99, 0.985, 0.97), shadows=(-0.012, 0.002, 0.016), lights=(0.014, 0.008, -0.012), saturation=0.86, greens=0.4, blues=0.35), dict(vignette=0.18)),
            ("evening", "Wieczór z książką", dict(contrast=0.3, lift=(0.03, 0.02, 0.012), top=(1, 0.965, 0.88), shadows=(0.014, 0.004, -0.004), lights=(0.022, 0.008, -0.03), saturation=0.92, greens=0.5, blues=0.3), dict(vignette=0.14, halation=0.10, grain=0.08)),
        ],
        "fonts": [("ArchivoBlack-Regular", "Archivo Black", "sans"), ("Poppins-ExtraBold", "Poppins ExtraBold", "sans"), ("Poppins-SemiBold", "Poppins SemiBold", "sans"),
                  ("Montserrat", "Montserrat", "sans"), ("LeagueSpartan", "League Spartan", "sans"), ("CaveatBrush-Regular", "Caveat Brush", "handwritten"), ("PatrickHand-Regular", "Patrick Hand", "handwritten")],
        "styles": [
            {"base": "productivity", "id": "explain", "name": "Krok po kroku", "summary": "Mocny biały tekst z obrysem, wyróżnione słowa na żółto.", "look": "studio", "musicSound": "lofi_70",
             "captionStyle": text("Poppins ExtraBold", 0.064, y=0.72, animation="popWord", accent="Caveat Brush", outline=0.05, maxWordsPerCue=4),
             "titleStyle": text("Archivo Black", 0.105, y=0.24, animation="baselineReveal", accent="Caveat Brush", outline=0.04)},
            {"base": "productivity", "id": "label", "name": "Żółta etykieta", "summary": "Czarny tekst na żółtym pasku, dobrze widoczny na każdym tle.", "look": "focus", "musicSound": "lofi_scoop",
             "captionStyle": text("Montserrat", 0.056, BLACK, y=0.74, weight=800, box=YELLOW, maxWordsPerCue=5), "titleStyle": text("Montserrat", 0.085, BLACK, y=0.26, weight=800, box=YELLOW, upper=True)},
            {"base": "essay", "id": "quiet", "name": "Spokojny wykład", "summary": "Małe, jasne litery i dużo oddechu.", "look": "evening", "musicSound": "calm_piano",
             "captionStyle": text("Poppins SemiBold", 0.046, y=0.80, maxWordsPerCue=8), "titleStyle": text("League Spartan", 0.095, y=0.42, weight=600, animation="trackingCollapse", tracking=-0.02)},
        ],
        "titles": [
            ("headline", "Mocny nagłówek", "Twój tytuł", text("Archivo Black", 0.12, y=0.22, outline=0.05, animation="baselineReveal")),
            ("tape", "Żółty pasek", "Najważniejsza myśl", text("Montserrat", 0.075, BLACK, y=0.30, weight=800, box=YELLOW, upper=True)),
            ("lime", "Limonkowe słowo", "Zapamiętaj to", text("Poppins ExtraBold", 0.10, GREEN, y=0.28, outline=0.05, animation="activeWordGlow")),
            ("clean", "Czysty biały", "Główna myśl", text("League Spartan", 0.12, y=0.32, weight=700, tracking=-0.03)),
            ("note", "Odręczna notatka", "zwróć uwagę", text("Caveat Brush", 0.095, YELLOW, y=0.36, animation="typewriterSoft")),
            ("step", "Krok", "Krok 1", text("Poppins ExtraBold", 0.075, y=0.16, box=BLACK)),
            ("question", "Pytanie", "Czy to ma sens?", text("Archivo Black", 0.10, y=0.45, outline=0.04, animation="editorialItalicSwap", accent="Caveat Brush")),
            ("term", "Pojęcie", "Definicja", text("Poppins SemiBold", 0.055, BLACK, y=0.66, box=WHITE)),
        ],
        "graphics": lambda: common_marks(YELLOW, "#E8362D") + [
            ("double_underline", "Podwójne podkreślenie", underline("#E8362D", True)), ("check", "Dobrze", strokes("#35C46A", [(70, 270), (190, 400), (440, 90)], width=62)),
            ("cross", "Źle", strokes("#E8362D", [(90, 90), (250, 250), (415, 415)], [(415, 85), (250, 245), (85, 415)], width=62)), ("strip", "Pasek pod tekst", strip(YELLOW)),
            ("bubble", "Dymek", bubble(WHITE, BLACK)), ("corners", "Ramka na szczegół", corners(YELLOW)), ("sheet_grid", "Kartka w kratkę", sheet("grid", "#FBFAF5", "#5B7DB8")),
            ("sheet_lines", "Kartka w linie", sheet("lines", "#FFFDF3", "#5B7DB8")), ("sticky", "Żółta karteczka", sheet("plain", "#FFE66B", BLACK))] + [(f"number_{i}", f"Numer {i}", number(i, YELLOW)) for i in range(1, 6)],
        "effects": ["flash", "soft_light"],
    },
    "warsztat": {
        "name": "Warsztat", "about": "Stal, iskry i oznaczenia techniczne do filmów o budowaniu, naprawach i sprzęcie.",
        "looks": [
            ("steel", "Stal", dict(contrast=0.55, lift=(0.008, 0.014, 0.02), top=(0.99, 0.985, 0.96), shadows=(-0.018, 0.002, 0.022), lights=(0.018, 0.008, -0.016), saturation=0.80, greens=0.5, blues=0.5), dict(vignette=0.18, grain=0.10)),
            ("rust", "Rdza", dict(contrast=0.5, lift=(0.022, 0.014, 0.008), top=(1, 0.965, 0.90), shadows=(0.012, 0, -0.006), lights=(0.03, 0.006, -0.034), saturation=0.95, greens=0.8, blues=0.6), dict(vignette=0.16, grain=0.14)),
            ("lamp", "Lampa warsztatowa", dict(contrast=0.6, lift=(0.004, 0.008, 0.016), top=(1, 0.96, 0.86), shadows=(-0.016, -0.002, 0.018), lights=(0.04, 0.014, -0.04), saturation=0.92, greens=0.5, blues=0.55), dict(vignette=0.30, halation=0.22, grain=0.12)),
            ("trail", "Wyprawa", dict(contrast=0.42, lift=(0.014, 0.022, 0.02), top=(0.985, 0.98, 0.94), shadows=(-0.010, 0.008, 0.008), lights=(0.016, 0.008, -0.018), saturation=0.88, greens=0.7, blues=0.45), dict(vignette=0.12, grain=0.10)),
        ],
        "fonts": [("BarlowCondensed-Bold", "Barlow Condensed Bold", "sans"), ("BarlowCondensed-ExtraBoldItalic", "Barlow Condensed ExtraBold Italic", "sans"), ("BlackOpsOne-Regular", "Black Ops One", "sans"),
                  ("SairaStencilOne-Regular", "Saira Stencil One", "sans"), ("Audiowide-Regular", "Audiowide", "sans"), ("Teko", "Teko", "sans"), ("Oswald", "Oswald", "sans"), ("Kalam-Bold", "Kalam Bold", "handwritten")],
        "styles": [
            {"base": "deskCraft", "id": "build", "name": "Budowa", "summary": "Wąskie wielkie litery, pomarańczowe akcenty i chłodna stal.", "look": "steel", "musicSound": "coffee_band",
             "captionStyle": text("Barlow Condensed Bold", 0.078, y=0.76, animation="activeWordGlow", accent_color=ORANGE, outline=0.04, upper=True, maxWordsPerCue=5),
             "titleStyle": text("Saira Stencil One", 0.12, ORANGE, y=0.28, animation="baselineReveal", upper=True)},
            {"base": "deskCraft", "id": "service", "name": "Etykieta serwisowa", "summary": "Napisy jak taśma z drukarki etykiet.", "look": "lamp", "musicSound": "funk_jam",
             "captionStyle": text("Oswald", 0.056, y=0.78, weight=500, box=STEEL, maxWordsPerCue=6), "titleStyle": text("Oswald", 0.095, BLACK, y=0.24, weight=700, box=ORANGE, upper=True)},
        ],
        "titles": [
            ("stencil", "Szablon", "Projekt", text("Saira Stencil One", 0.14, ORANGE, y=0.28, upper=True, animation="baselineReveal")),
            ("ops", "Mocny blok", "Test sprzętu", text("Black Ops One", 0.11, y=0.24, outline=0.03, upper=True)),
            ("orange", "Pomarańczowa taśma", "Uwaga", text("Barlow Condensed Bold", 0.10, BLACK, y=0.28, box=ORANGE, upper=True)),
            ("tilt", "Pochylony", "Zrobione ręcznie", text("Barlow Condensed ExtraBold Italic", 0.115, YELLOW, y=0.24, outline=0.05, upper=True), -4),
            ("tech", "Elektronika", "Wersja 2.0", text("Audiowide", 0.075, GREEN, y=0.20)),
            ("part", "Nazwa części", "Część A", text("Oswald", 0.052, y=0.62, weight=500, box=STEEL)),
            ("measure", "Wymiar", "120 mm", text("Teko", 0.09, BLUEPRINT, y=0.55, weight=500)),
            ("marker", "Pisane markerem", "tu wiercić", text("Kalam Bold", 0.08, y=0.42, animation="typewriterSoft")),
        ],
        "graphics": lambda: common_marks(ORANGE, YELLOW) + [
            ("hazard", "Taśma ostrzegawcza", hazard()), ("gear", "Zębatka", gear(ORANGE)), ("gear_light", "Zębatka jasna", gear("#E8E8E4")), ("ruler", "Wymiar", ruler(WHITE)), ("callout", "Wskaźnik części", callout(WHITE)),
            ("callout_orange", "Wskaźnik pomarańczowy", callout(ORANGE)), ("warning", "Ostrzeżenie", warning("#FFC20E", BLACK)), ("stamp", "Pieczątka", stamp_ring("#35C46A")), ("corners", "Celownik", corners(WHITE)),
            ("plate", "Ciemna tabliczka", strip(STEEL, False)), ("plate_orange", "Pomarańczowa tabliczka", strip(ORANGE, False))] + [(f"number_{i}", f"Etap {i}", number(i, ORANGE)) for i in range(1, 6)],
        "effects": ["sparks", "smoke", "flash"],
    },
    "swiatlo": {
        "name": "Światło i cisza", "about": "Ciepłe światło, klasyczne litery i spokojne tło do rozważań, czytań, wykładów i wspomnień.",
        "looks": [
            ("candle", "Blask świec", dict(contrast=0.38, lift=(0.022, 0.014, 0.008), top=(1, 0.96, 0.86), shadows=(0.012, 0.002, -0.004), lights=(0.03, 0.01, -0.036), saturation=0.92, greens=0.5, blues=0.3), dict(vignette=0.26, halation=0.22, bloom=0.16)),
            ("fresco", "Stare malowidło", dict(contrast=0.12, lift=(0.06, 0.05, 0.042), top=(0.97, 0.945, 0.88), shadows=(0.008, 0.002, 0), lights=(0.012, 0.004, -0.018), saturation=0.74, greens=0.6, blues=0.35), dict(grain=0.16, vignette=0.12)),
            ("dawn", "Świt", dict(contrast=0.16, lift=(0.03, 0.03, 0.046), top=(1, 0.975, 0.95), shadows=(-0.002, 0, 0.018), lights=(0.022, 0.006, -0.008), saturation=0.88, greens=0.35, blues=0.1), dict(bloom=0.26)),
            ("stone", "Kamień", dict(contrast=0.35, lift=(0.02, 0.021, 0.024), top=(0.975, 0.97, 0.955), shadows=(-0.004, 0, 0.008), lights=(0.006, 0.004, -0.008), saturation=0.55, greens=0.5, blues=0.4), dict(vignette=0.16, grain=0.10)),
        ],
        "fonts": [("Cinzel", "Cinzel", "serif"), ("DMSerifDisplay-Regular", "DM Serif Display", "serif"), ("YesevaOne-Regular", "Yeseva One", "serif"), ("GreatVibes-Regular", "Great Vibes", "handwritten"),
                  ("Parisienne-Regular", "Parisienne", "handwritten"), ("MarckScript-Regular", "Marck Script", "handwritten"), ("PoiretOne-Regular", "Poiret One", "sans")],
        "styles": [
            {"base": "essay", "id": "reading", "name": "Czytanie z komentarzem", "summary": "Klasyczny szeryf, kremowe litery, powolne przejścia.", "look": "candle", "musicSound": "calm_score",
             "captionStyle": text("EB Garamond", 0.060, CREAM, y=0.76, weight=500, accent="Great Vibes", accent_color=GOLD, maxWordsPerCue=8), "titleStyle": text("Cinzel", 0.085, CREAM, y=0.42, weight=500, animation="trackingCollapse", tracking=0.04, upper=True)},
            {"base": "essay", "id": "talk", "name": "Rozmowa i wykład", "summary": "Biały tekst na spokojnym granatowym pasku.", "look": "stone", "musicSound": "soft_piano",
             "captionStyle": text("Plus Jakarta Sans", 0.048, y=0.80, weight=600, box=NAVY, maxWordsPerCue=7), "titleStyle": text("DM Serif Display", 0.095, y=0.28)},
            {"base": "cinematicEssay", "id": "night_story", "name": "Opowieść na dobranoc", "summary": "Cienkie litery, granat i dużo ciszy.", "look": "dawn", "musicSound": "music_box",
             "captionStyle": text("Poiret One", 0.056, y=0.72, maxWordsPerCue=7), "titleStyle": text("Poiret One", 0.12, y=0.36, animation="trackingCollapse", tracking=0.06, upper=True)},
        ],
        "titles": [
            ("inscription", "Inskrypcja", "Tytuł", text("Cinzel", 0.12, GOLD, y=0.40, weight=600, animation="trackingCollapse", tracking=0.06, upper=True)),
            ("wish", "Życzenia", "Wszystkiego dobrego", text("Great Vibes", 0.15, y=0.40, animation="fadeLift")),
            ("quote", "Cytat", "Tutaj wpisz cytat", text("EB Garamond", 0.075, CREAM, y=0.48, weight=500, italic=True)),
            ("chapter", "Rozdział", "Rozdział I", text("Yeseva One", 0.09, CREAM, y=0.44)),
            ("date", "Data", "25 grudnia", text("Poiret One", 0.06, y=0.56, tracking=0.12, upper=True)),
            ("name_plate", "Podpis osoby", "Imię i nazwisko", text("Plus Jakarta Sans", 0.042, y=0.82, weight=600, box=NAVY)),
            ("wine", "Winna etykieta", "Myśl na dziś", text("DM Serif Display", 0.07, CREAM, y=0.30, box=WINE)),
            ("big_back", "Wielki napis za osobą", "Cisza", text("DM Serif Display", 0.22, CREAM, y=0.32, animation="behindSpeakerChapter")),
        ],
        "graphics": lambda: [
            ("divider", "Ozdobna linia", divider(GOLD)), ("divider_white", "Ozdobna linia biała", divider(WHITE)), ("quote", "Cudzysłów", quote(GOLD)), ("rays", "Promienie", rays(GOLD)), ("arch", "Łuk", arch(GOLD)), ("arch_white", "Łuk biały", arch(WHITE)),
            ("branch", "Gałązka", branch(GOLD)), ("branch_green", "Gałązka zielona", branch("#7E9A6B")), ("candle", "Świeca", candle(CREAM, "#FFB347")), ("book", "Otwarta księga", book(WHITE)), ("book_gold", "Księga złota", book(GOLD)),
            ("star", "Gwiazda", star(GOLD)), ("plate_navy", "Granatowy pasek", strip(NAVY, False)), ("plate_wine", "Winny pasek", strip(WINE, False)), ("paper", "Karta", sheet("plain", CREAM, BLACK))],
        "effects": ["god_rays", "candle_glow", "dust_gold", "smoke"],
    },
    "zima": {
        "name": "Zima i święta", "about": "Śnieg, lampki, złoto i odręczne życzenia.",
        "looks": [
            ("frost", "Mróz", dict(contrast=0.32, lift=(0.012, 0.022, 0.042), top=(0.98, 0.995, 1), shadows=(-0.012, 0, 0.026), lights=(-0.004, 0.004, 0.012), saturation=0.82, greens=0.4, blues=0.1), dict(bloom=0.18)),
            ("fireside", "Przy kominku", dict(contrast=0.36, lift=(0.03, 0.016, 0.008), top=(1, 0.95, 0.83), shadows=(0.018, 0.002, -0.008), lights=(0.036, 0.01, -0.044), saturation=1.0, greens=0.3, blues=0.3), dict(vignette=0.24, halation=0.26, bloom=0.18)),
            ("market", "Jarmark", dict(contrast=0.48, lift=(0.012, 0.012, 0.03), top=(1, 0.97, 0.90), shadows=(-0.008, 0, 0.024), lights=(0.034, 0.012, -0.03), saturation=1.10, greens=0.2, blues=0.2), dict(halation=0.30, bloom=0.20)),
            ("card", "Stara pocztówka", dict(contrast=0.08, lift=(0.08, 0.066, 0.06), top=(0.97, 0.94, 0.86), shadows=(0.014, 0.002, 0.004), lights=(0.012, 0.006, -0.02), saturation=0.78, greens=0.35, blues=0.4), dict(grain=0.24, vignette=0.16)),
        ],
        "fonts": [("GreatVibes-Regular", "Great Vibes", "handwritten"), ("BerkshireSwash-Regular", "Berkshire Swash", "handwritten"), ("Pacifico-Regular", "Pacifico", "handwritten"), ("KaushanScript-Regular", "Kaushan Script", "handwritten"),
                  ("AmaticSC-Bold", "Amatic SC", "handwritten"), ("Limelight-Regular", "Limelight", "serif"), ("Cinzel", "Cinzel", "serif"), ("Righteous-Regular", "Righteous", "sans")],
        "styles": [
            {"base": "nostalgia35", "id": "wishes", "name": "Świąteczne życzenia", "summary": "Złote pismo odręczne i ciepło kominka.", "look": "fireside", "musicSound": "music_box",
             "captionStyle": text("EB Garamond", 0.060, CREAM, y=0.78, weight=600, accent="Great Vibes", accent_color=GOLD), "titleStyle": text("Great Vibes", 0.16, GOLD, y=0.36)},
            {"base": "morningVlog", "id": "winter_vlog", "name": "Zimowy vlog", "summary": "Lekkie pismo i mroźne powietrze.", "look": "frost", "musicSound": "quiet_ukulele",
             "captionStyle": text("Amatic SC", 0.090, y=0.76, outline=0.02, maxWordsPerCue=5), "titleStyle": text("Pacifico", 0.115, y=0.30)},
        ],
        "titles": [
            ("merry", "Wesołych Świąt", "Wesołych Świąt", text("Great Vibes", 0.17, GOLD, y=0.38)), ("new_year", "Nowy Rok", "Szczęśliwego Nowego Roku", text("Limelight", 0.095, GOLD, y=0.40, animation="trackingCollapse")),
            ("bold_script", "Mocne pismo", "Dobrych świąt", text("Pacifico", 0.13, y=0.34, outline=0.03)), ("red_label", "Czerwona etykieta", "Kalendarz adwentowy", text("Righteous", 0.07, y=0.26, box=RED)),
            ("green_label", "Zielona etykieta", "Domowy przepis", text("Berkshire Swash", 0.075, CREAM, y=0.28, box=FIR)), ("snow_note", "Odręcznie", "pierwszy śnieg", text("Amatic SC", 0.14, y=0.40, animation="typewriterSoft")),
            ("evening", "Uroczysty", "Wigilia", text("Cinzel", 0.13, CREAM, y=0.40, weight=500, animation="trackingCollapse", tracking=0.08, upper=True)), ("swing", "Z rozmachem", "Zapraszam do stołu", text("Kaushan Script", 0.11, GOLD, y=0.36), -5)],
        "graphics": lambda: [
            ("garland", "Girlanda z lampkami", garland()), ("star", "Gwiazda", star(GOLD)), ("star_white", "Gwiazda biała", star(ICE)), ("snowflake", "Płatek śniegu", snowflake(WHITE)), ("snowflake_blue", "Płatek błękitny", snowflake("#9CCBFF")),
            ("bauble_red", "Czerwona bombka", bauble(RED, GOLD)), ("bauble_green", "Zielona bombka", bauble(FIR, GOLD)), ("bauble_blue", "Granatowa bombka", bauble("#27477F", "#D9DDE6")), ("fir", "Gałąź świerku", fir("#2F7A4F")),
            ("gift", "Prezent", gift(RED, GOLD)), ("gift_green", "Zielony prezent", gift(FIR, CREAM)), ("candle", "Świeca", candle(RED, "#FFB347")), ("divider", "Ozdobna linia", divider(GOLD)), ("plate_red", "Czerwony pasek", strip(RED, False)), ("card", "Kartka", sheet("plain", CREAM, BLACK))],
        "effects": ["snow_soft", "fairy_lights", "dust_gold", "frost_glow"],
    },
}
