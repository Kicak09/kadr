"""Contents of the themed packs built by build_pack.py. Names and sample texts are general on purpose."""
from __future__ import annotations

import math
import random
from math import cos, pi, sin

from graphics.kit import back, clip, drawn, group, inout, lerp, mix, moving, seg, wave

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
# Those under @moving have a movement of their own; t is the moment of it, and its default the drawing at rest.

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


@moving("once")
def sticky(paper, t=1.0) -> str:
    """An empty note is pressed on at its upper edge; the free corner curls and settles."""
    if t >= .9: return sheet("plain", paper, BLACK)
    fall, curl = lerp(.3, 1, inout(seg(t, .06, .5))), 190 * (1 - inout(seg(t, .3, .86)))
    low = 50 + 600 * fall
    flat = f"M50 50H750V{low - curl * fall:.1f}L{750 - curl:.1f} {low:.1f}H50Z"
    flap = f"M750 {low - curl * fall:.1f}Q{750 - curl * .62:.1f} {low - curl * fall * .95:.1f} {750 - curl * .92:.1f} {low - curl * fall * .86:.1f}Q{750 - curl * .86:.1f} {low - curl * fall * .4:.1f} {750 - curl:.1f} {low:.1f}Z" if curl > 2 else ""
    return svg(800, 700, f'<defs><filter id="s" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="14" stdDeviation="16" flood-opacity=".45"/></filter></defs><g filter="url(#s)" opacity="{seg(t, 0, .1):.3f}"><path d="{flat}" fill="{paper}"/><path d="{flap}" fill="{mix(paper, "#000000", .16)}"/></g>')


@moving("loop")
def bubble(fill, ink, t=0.0) -> str:
    """The three dots hop one after another."""
    dots = "".join(f'<circle cx="{270 + i * 130}" cy="{220 - 62 * sin(pi * seg(t, .06 + i * .16, .42 + i * .16)):.1f}" r="34" fill="{ink}"/>' for i in range(3))
    return svg(800, 540, f'<path d="M110 40H690Q760 40 760 110V330Q760 400 690 400H330L190 510 210 400H110Q40 400 40 330V110Q40 40 110 40Z" fill="{fill}"/>{dots}')


def corners(color) -> str:
    return svg(800, 500, f'<g fill="none" stroke="{color}" stroke-width="16" stroke-linecap="square"><path d="M30 140V30H140M660 30H770V140M770 360V470H660M140 470H30V360"/></g>')


@moving("loop")
def hazard(t=0.0) -> str:
    """The stripes run on by one."""
    bars = "".join(f'<path d="M{i * 90 + 90 * t:.2f} 150l75 -150h45l-75 150Z" fill="{BLACK}"/>' for i in range(-2, 14))
    return svg(1200, 150, f'<rect width="1200" height="150" fill="#FFC20E"/>{bars}')


@moving("loop")
def gear(color, t=0.0) -> str:
    """Turns by one tooth."""
    teeth = "".join(f'<rect x="222" y="20" width="56" height="100" rx="10" transform="rotate({(i + t) * 36:.2f} 250 250)"/>' for i in range(10))
    return svg(500, 500, f'<defs><mask id="m"><rect width="500" height="500" fill="#fff"/><circle cx="250" cy="250" r="78" fill="#000"/></mask></defs><g fill="{color}" mask="url(#m)">{teeth}<circle cx="250" cy="250" r="172"/></g>')


@moving("once", ways=("Mierzy", "Chowa się"))
def ruler(color, t=1.0) -> str:
    """The line runs out, ticks spring up behind it, the end locks."""
    reach = 40 + 720 * inout(seg(t, .08, .66))
    ticks = "".join(f'<path d="M{40 + i * 36} 40V{40 + (70 if i % 5 == 0 else 40) * back(seg(t, begin, begin + .14), 1.7):.1f}" stroke="{color}" stroke-width="6"/>'
                    for i in range(21) for begin in [.1 + .5 * i / 20 + .06] if t > begin)
    far = 26 * back(seg(t, .62, .8), 1.4)
    end = f'<path d="M760 {40 - far:.1f}V{40 + far:.1f}" stroke="{color}" stroke-width="8"/>' if far > 0 else ""
    return svg(800, 160, f'<path d="M40 40H{reach:.1f}M40 14V66" stroke="{color}" stroke-width="8"/>{end}{ticks}')


def callout(color) -> str:
    return svg(800, 400, f'<g stroke="{color}" fill="none" stroke-width="8"><circle cx="110" cy="290" r="62"/><path d="M110 200V250M110 330V380M20 290H70M150 290H200M155 246L330 90H770"/></g><circle cx="110" cy="290" r="12" fill="{color}"/>')


@moving("loop")
def warning(fill, ink, t=0.0) -> str:
    """The exclamation mark blinks twice, the triangle stands."""
    on = .62 + .38 * max(-1, min(1, 1.6 * cos(4 * pi * t)))
    return svg(500, 450, f'<path d="M250 40L460 410H40Z" fill="{fill}" stroke="{fill}" stroke-width="50" stroke-linejoin="round"/><g opacity="{on:.3f}"><path d="M250 150V290" stroke="{ink}" stroke-width="44" stroke-linecap="round"/><circle cx="250" cy="362" r="27" fill="{ink}"/></g>')


def pressed(t, print_, block, centre) -> str:
    """A stamp seen from above comes down, leaves its ink and is lifted away."""
    if t >= .82: return print_
    height = 1 - inout(seg(t, .02, .34)) if t < .42 else inout(seg(t, .48, .8))
    size = lerp(.98, 1.12, height) - .03 * sin(pi * seg(t, .32, .46))
    there = min(seg(t, 0, .1), 1 - seg(t, .56, .8))
    return (print_ if t > .4 else "") + (group(block, *centre, scale=size, opacity=there) if there > 0 else "")


@moving("once", length=1.4)
def stamp_ring(color, t=1.0) -> str:
    print_ = f'<g fill="none" stroke="{color}"><circle cx="250" cy="250" r="225" stroke-width="16"/><circle cx="250" cy="250" r="190" stroke-width="6"/></g>' + brush([(140, 260), (225, 345), (370, 165)], 46, color, 4)
    block = ('<circle r="218" fill="#8A5A34"/><path d="M0 218A218 218 0 0 0 154 -154L86 -86A122 122 0 0 1 0 122Z" fill="#000" opacity=".16"/><circle r="194" fill="none" stroke="#fff" stroke-opacity=".18" stroke-width="10"/>'
             '<circle cx="8" cy="14" r="104" fill="#000" opacity=".25"/><circle r="100" fill="#C98B55"/><circle r="70" fill="#D9A06B"/><ellipse cx="-26" cy="-30" rx="24" ry="15" fill="#fff" opacity=".4" transform="rotate(-42 -26 -30)"/>')
    return svg(500, 500, pressed(t, print_, block, (250, 250)))


def divider(color) -> str:
    side = '<path d="M430 60H700" stroke-width="5"/><path d="M700 60q30 -28 60 0q-30 28 -60 0" stroke-width="5"/>'
    return svg(800, 120, f'<g fill="none" stroke="{color}">{side}<g transform="translate(800 0) scale(-1 1)">{side}</g></g><path d="M400 26L434 60 400 94 366 60Z" fill="{color}"/>')


@moving("once")
def quote(color, t=1.0) -> str:
    """The marks are drawn from the tail to the foot, the second a little later."""
    body = ""
    for i, shape in enumerate(("M60 350V210Q60 70 210 50V110Q140 130 138 200H210V350Z", "M280 350V210Q280 70 430 50V110Q360 130 358 200H430V350Z")):
        p, x = inout(seg(t, .04 + i * .22, .6 + i * .22)), i * 220
        if p >= 1: body += f'<path d="{shape}"/>'
        elif p > 0: body += f'<mask id="q{i}{t * 1000:.0f}" maskUnits="userSpaceOnUse" x="0" y="0" width="500" height="400">{drawn(f"M{x + 226} 78Q{x + 110} 100 {x + 116} 226V380", p, "#fff", 190, stroke_linecap="butt")}</mask><path d="{shape}" mask="url(#q{i}{t * 1000:.0f})"/>'
    return svg(500, 400, f'<g fill="{color}">{body}</g>')


def rays(color, count=24, inner=110) -> str:
    body = "".join(f'<path d="M250 {250 - inner}L{250 - 5} {20 if i % 2 == 0 else 70}H255Z" transform="rotate({i * 360 / count} 250 250)"/>' for i in range(count))
    return svg(500, 500, f'<g fill="{color}">{body}</g>')


def arch(color) -> str:
    return svg(600, 900, f'<g fill="none" stroke="{color}"><path d="M40 860V330Q60 130 300 40Q540 130 560 330V860Z" stroke-width="14"/><path d="M74 826V336Q94 160 300 78Q506 160 526 336V826Z" stroke-width="5"/></g>')


def branch(color) -> str:
    leaves = "".join(f'<path d="M0 0Q34 -40 96 -32Q62 14 0 0Z" transform="translate({120 + i * 66} {250 - 34 * math.sin(i / 8 * 3.1):.0f}) rotate({(-38 if i % 2 else 52)})"/>' for i in range(9))
    return svg(800, 400, f'<g fill="{color}">{leaves}</g><path d="M60 268Q380 160 730 250" stroke="{color}" stroke-width="9" fill="none" stroke-linecap="round"/>')


@moving("loop")
def candle(color, flame, t=0.0) -> str:
    """The tip of the flame bends, its light breathes."""
    lean, tall, side = 20 * wave(t) + 9 * wave(t, 3), 10 * wave(t, 2), 6 * wave(t, 2)
    return svg(300, 640, f'<defs><radialGradient id="g"><stop offset="0" stop-color="{flame}" stop-opacity=".75"/><stop offset="1" stop-color="{flame}" stop-opacity="0"/></radialGradient></defs><circle cx="150" cy="150" r="{148 * (.96 + .04 * cos(4 * pi * t)):.1f}" fill="url(#g)" opacity="{.88 + .12 * cos(4 * pi * t):.3f}"/>'
               f'<path d="M{150 + lean:.1f} {50 - tall:.1f}Q{205 + lean * .5 + side:.1f} 130 {184 + side * .4:.1f} 178Q170 210 150 210Q130 210 {116 + side * .4:.1f} 178Q{95 + lean * .5 + side:.1f} 130 {150 + lean:.1f} {50 - tall:.1f}Z" fill="{flame}"/>'
               f'<path d="M{150 + lean * .5:.1f} {120 - tall * .6:.1f}Q{172 + lean * .3:.1f} 160 162 184Q150 202 138 184Q{128 + lean * .3:.1f} 160 {150 + lean * .5:.1f} {120 - tall * .6:.1f}Z" fill="#FFF7DF"/><path d="M150 200V250" stroke="#2A211B" stroke-width="8"/><path d="M95 250Q150 232 205 250V610H95Z" fill="{color}"/>')


@moving("once", length=1.6, ways=("W przód", "W tył"))
def book(color, t=1.0) -> str:
    """One page turns over the spine, from right to left."""
    page, words = "M400 120Q540 40 740 80V420Q540 380 400 460Z", "M460 180Q560 140 680 152M460 250Q560 210 680 222M460 320Q560 280 680 292"
    half = f'<path d="{page}"/><path d="{words}"/>'
    both = f'{half}<g transform="translate(800 0) scale(-1 1)">{half}</g>'
    turn = cos(pi * inout(seg(t, .08, .88)))
    if abs(turn) < 1:
        # The free edge rises on its way; the page hides what lies behind it.
        up, bend, x = 52 * (1 - turn * turn), 34 * (1 - abs(turn)), lambda a: 400 + (a - 400) * turn
        leaf = f"M400 120Q{x(540) + bend:.1f} {40 - up * .3:.1f} {x(740):.1f} {80 - up:.1f}V{420 - up:.1f}Q{x(540) + bend:.1f} {380 - up * .3:.1f} 400 460Z"
        lines = "".join(f"M{x(460):.1f} {y - up * .2:.1f}Q{x(560) + bend * .6:.1f} {y - 40 - up * .5:.1f} {x(680):.1f} {y - 28 - up * .86:.1f}" for y in (180, 250, 320))
        name = f"p{t * 1000:.0f}"
        both = (f'<mask id="{name}" maskUnits="userSpaceOnUse" x="0" y="0" width="800" height="500"><rect width="800" height="500" fill="#fff" stroke="none"/><path d="{leaf}" fill="#000" stroke="none"/></mask><g mask="url(#{name})">{both}</g><path d="{leaf}"/>'
                + (f'<path d="{lines}"/>' if abs(turn) > .35 else ""))
    return svg(800, 500, f'<g fill="none" stroke="{color}" stroke-width="16" stroke-linejoin="round" stroke-linecap="round">{both}</g>')


@moving("loop")
def star(color, rays_too=True, t=0.0) -> str:
    """Long and short rays trade their length."""
    trade = sin(pi * t) ** 2
    long, short = 230 - 66 * trade, 120 + 58 * trade
    glow = f'<defs><radialGradient id="g"><stop offset="0" stop-color="{color}" stop-opacity=".8"/><stop offset="1" stop-color="{color}" stop-opacity="0"/></radialGradient></defs><circle cx="250" cy="250" r="240" fill="url(#g)" opacity="{.6 + .3 * trade:.3f}"/>' if rays_too else ""
    def four(r, a, b): return f"M250 {250 - r:.1f}Q{250 + a} {250 - b} {250 + r:.1f} 250Q{250 + a} {250 + b} 250 {250 + r:.1f}Q{250 - a} {250 + b} {250 - r:.1f} 250Q{250 - a} {250 - b} 250 {250 - r:.1f}Z"
    # The control points of the long rays lie closer to the upright axis.
    main = f"M250 {250 - long:.1f}Q262 214 {250 + long:.1f} 250Q262 286 250 {250 + long:.1f}Q238 286 {250 - long:.1f} 250Q238 214 250 {250 - long:.1f}Z"
    return svg(500, 500, glow + f'<path d="{main}" fill="{color}"/><path d="{four(short, 12, 12)}" fill="#FFFBEF" transform="rotate(45 250 250)"/>')


@moving("loop", length=3)
def snowflake(color, t=0.0) -> str:
    """Turns by one arm; the tips glint in turn."""
    arm = '<path d="M250 250V40M250 110L205 65M250 110L295 65M250 170L195 115M250 170L305 115"/>'
    def glint(i):
        r = 22 * sin(pi * seg(t, .04 + i * .13, .27 + i * .13))
        return f'<path d="M250 {40 - r:.1f}Q253 37 {250 + r:.1f} 40Q253 43 250 {40 + r:.1f}Q247 43 {250 - r:.1f} 40Q247 37 250 {40 - r:.1f}Z" fill="#fff" stroke="#fff" stroke-width="9"/>' if r > 1 else ""
    return svg(500, 500, f'<g fill="none" stroke="{color}" stroke-width="16" stroke-linecap="round" stroke-linejoin="round">' + "".join(f'<g transform="rotate({(i + t) * 60:.2f} 250 250)">{arm}{glint(i * 5 % 6)}</g>' for i in range(6)) + "</g>")


@moving("loop", length=3)
def garland(t=0.0) -> str:
    """The four colours light up in turn; the others dim a little."""
    body, colors = '<path d="M0 40Q300 210 600 80Q900 200 1200 30" fill="none" stroke="#20352A" stroke-width="9"/>', ["#FFC24B", "#E8413C", "#54B36B", "#5DA8FF"]
    night = inout(min(1, t / .08, (1 - t) / .08))
    for i in range(12):
        at = (i + 0.5) / 12
        if at < 0.5: u = at * 2; y = (1 - u) ** 2 * 40 + 2 * u * (1 - u) * 210 + u * u * 80
        else: u = (at - 0.5) * 2; y = (1 - u) ** 2 * 80 + 2 * u * (1 - u) * 200 + u * u * 30
        lit = sin(pi * seg(t, .02 + (i % 4) * .23, .29 + (i % 4) * .23)) ** 1.5
        x, plain = at * 1200, colors[i % 4]
        color = mix(mix(plain, "#1C2420", .45 * night * (1 - lit)), "#FFFFFF", .3 * lit)
        body += f'<g transform="translate({x:.0f} {y:.0f}) rotate({(-1) ** i * 9})"><ellipse cx="0" cy="52" rx="44" ry="52" fill="{plain}" opacity="{.28 - .2 * night * (1 - lit) + .4 * lit:.3f}"/><rect x="-11" y="0" width="22" height="22" rx="4" fill="#20352A"/><path d="M0 92Q-28 62 -20 34Q0 14 20 34Q28 62 0 92Z" fill="{color}"/><path d="M-8 40Q-14 56 -6 68" stroke="#fff" stroke-width="5" fill="none" opacity=".7" stroke-linecap="round"/></g>'
    return svg(1200, 260, body)


@moving("loop")
def bauble(color, gold, t=0.0) -> str:
    """Swings from its hook, a little away from the viewer at both ends; the highlight stays where the light is."""
    turn = 3.6 * wave(t)
    size = 1 - .075 * sin(2 * pi * t) ** 2
    x, y = 200 - 310 * size * sin(math.radians(turn)), 310 * size * cos(math.radians(turn))
    return svg(400, 540, f'<defs><radialGradient id="g" cx=".35" cy=".3"><stop offset="0" stop-color="#fff" stop-opacity=".75"/><stop offset=".35" stop-color="#fff" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".4"/></radialGradient></defs>'
               f'<g transform="translate(200 0) rotate({turn:.3f}) scale({size:.4f}) translate(-200 0)"><path d="M200 0V90" stroke="{gold}" stroke-width="6"/><rect x="165" y="80" width="70" height="48" rx="8" fill="{gold}"/><circle cx="200" cy="310" r="190" fill="{color}"/>'
               f'<path d="M16 270Q200 340 384 270L390 320Q200 392 11 320Z" fill="{gold}"/></g><circle cx="{x:.2f}" cy="{y:.2f}" r="{190 * size:.2f}" fill="url(#g)"/>')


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


@moving("once", length=1.6, rest=0.0, ways=("Otwiera się", "Zamyka się"))
def gift(box, ribbon, t=0.0) -> str:
    """Closed at rest. The lid jumps and tilts back, a star rises out of the box."""
    front = f'<rect x="60" y="210" width="380" height="280" rx="12" fill="{box}"/>'
    lid = f'<rect x="36" y="150" width="428" height="84" rx="12" fill="{box}"/><rect x="36" y="214" width="428" height="20" fill="#000" opacity=".18"/>'
    bow = f'<path d="M250 150Q120 160 120 80Q130 10 200 50Q240 80 250 150Q260 80 300 50Q370 10 380 80Q380 160 250 150Z" fill="none" stroke="{ribbon}" stroke-width="34" stroke-linejoin="round"/>'
    if t <= 0: return svg(500, 520, f'{front}{lid}<rect x="215" y="150" width="70" height="340" fill="{ribbon}"/>{bow}')
    # The whole parcel crouches first, which makes room for the jump.
    crouch = inout(seg(t, 0, .2))
    fly, rise = back(seg(t, .2, .56), 1.0), back(seg(t, .3, .72), 1.3)
    size = lerp(1, .7, crouch)
    star_ = "".join(f"{250 + r * sin(i * pi / 5):.1f},{-r * cos(i * pi / 5):.1f} " for i in range(10) for r in [96 if i % 2 == 0 else 44])
    top = f'<g transform="translate({-62 * fly:.1f} {-184 * fly:.1f}) rotate({-17 * fly:.2f} 250 190)">{lid}<rect x="215" y="150" width="70" height="84" fill="{ribbon}"/>{bow}</g>'
    inside = f'<path d="M72 214H428V250H72Z" fill="{mix(box, "#000000", .55)}"/>'
    rays_ = "".join(f'<path d="M0 -122V{-122 - 34 * seg(t, .5, .8):.1f}" stroke="#FFE39A" stroke-width="13" stroke-linecap="round" transform="translate(282 {lerp(330, 128, rise):.1f}) rotate({a})"/>' for a in (24, 62, 100)) if t > .5 else ""
    shine = f'{rays_}<g transform="translate(282 {lerp(330, 128, rise):.1f}) rotate({lerp(-60, 10, rise):.1f}) scale({lerp(.5, 1, rise):.3f}) translate(-250 0)"><polygon points="{star_}" fill="#FFC83D" stroke="#FFC83D" stroke-width="18" stroke-linejoin="round"/></g>' if t > .26 else ""
    body = f'{inside if fly > 0 else ""}{shine}{front}<rect x="215" y="210" width="70" height="280" fill="{ribbon}"/>{top}'
    squash = .05 * sin(pi * seg(t, .08, .26))
    return svg(500, 520, f'<g transform="translate(250 490) scale({size * (1 + squash):.4f} {size * (1 - squash):.4f}) translate({-250} -490)">{body}</g>')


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
            ("double_underline", "Podwójne podkreślenie", underline("#E8362D", True)),
            ("strip", "Pasek pod tekst", strip(YELLOW)),
            ("bubble", "Dymek", bubble(WHITE, BLACK)), ("corners", "Ramka na szczegół", corners(YELLOW)), ("sheet_grid", "Kartka w kratkę", sheet("grid", "#FBFAF5", "#5B7DB8")),
            ("sheet_lines", "Kartka w linie", sheet("lines", "#FFFDF3", "#5B7DB8")), ("sticky", "Żółta karteczka", sticky("#FFE66B"))] + [(f"number_{i}", f"Numer {i}", number(i, YELLOW)) for i in range(1, 6)],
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
