"""Further themes, movements of the graphics, search words and film templates. Names and texts stay general."""
from __future__ import annotations

import math
from math import cos, pi, sin

from graphics.kit import back as spring, clip, group, inout, lerp, mix, moving, seg, settle, wave as swing
from pack_themes import (BLACK, CREAM, GOLD, GREEN, NAVY, ORANGE, RED, STEEL, WHITE, WINE, YELLOW, arrow, brush, bubble, callout, corners, divider,
                         number, pressed, quote, rays, scribble_circle, sheet, strip, strokes, svg, text, underline)

CYAN, VIOLET, INK, PAPER = "#4DE1FF", "#8B6CFF", "#0E1320", "#F4EAD2"
MUSTARD, RUST, TEAL, FOREST, SAND = "#E0A526", "#C8502B", "#2F7F7A", "#2F5D46", "#E9D9B8"
RECORD = "#FF3B30"


# MARK: Technology

def app_tile(color, glyph) -> str:
    return svg(500, 500, f'<defs><linearGradient id="g" x2="0" y2="1"><stop offset="0" stop-color="#fff" stop-opacity=".35"/><stop offset=".6" stop-color="#fff" stop-opacity="0"/></linearGradient></defs>'
               f'<rect x="40" y="40" width="420" height="420" rx="104" fill="{color}"/><rect x="40" y="40" width="420" height="420" rx="104" fill="url(#g)"/><g fill="none" stroke="#fff" stroke-width="30" stroke-linecap="round" stroke-linejoin="round">{glyph}</g>')


GLYPHS = {
    "code": '<path d="M190 180L115 250 190 320M310 180L385 250 310 320M275 150L225 350"/>',
    "spark": '<path d="M250 120Q260 240 380 250Q260 260 250 380Q240 260 120 250Q240 240 250 120Z" fill="#fff"/>',
    "chat": '<path d="M130 160H370Q395 160 395 185V290Q395 315 370 315H250L180 370V315H130Q105 315 105 290V185Q105 160 130 160Z"/>',
    "bolt": '<path d="M275 110L160 275H245L225 390 340 225H255Z" fill="#fff"/>',
    "chip": '<rect x="170" y="170" width="160" height="160" rx="18"/><path d="M210 170V115M290 170V115M210 385V330M290 385V330M170 210H115M170 290H115M385 210H330M385 290H330"/>',
}


def window(title_bar, body, content) -> str:
    dots = "".join(f'<circle cx="{74 + i * 34}" cy="72" r="11" fill="{c}"/>' for i, c in enumerate(("#FF5F57", "#FEBC2E", "#28C840")))
    return svg(900, 600, f'<defs><clipPath id="c"><rect x="30" y="30" width="840" height="540" rx="26"/></clipPath></defs><g clip-path="url(#c)"><rect x="30" y="30" width="840" height="540" fill="{body}"/><rect x="30" y="30" width="840" height="84" fill="{title_bar}"/></g>{dots}{content}')


def code_lines(t=1.0) -> str:
    """Seven lines, typed one after another."""
    widths = [(0, 220, VIOLET), (1, 340, CYAN), (1, 260, "#9FB1C9"), (2, 300, GREEN), (2, 190, "#9FB1C9"), (1, 120, CYAN), (0, 90, VIOLET)]
    whole, done, result = sum(w for _, w, _ in widths), 0, ""
    typed = whole * seg(t, .04, .9)
    for i, (d, w, c) in enumerate(widths):
        part = max(0, min(w, round((typed - done) / 20) * 20 if typed < done + w and t < .9 else w))
        if part > 0: result += f'<rect x="{84 + d * 52}" y="{162 + i * 54}" width="{part}" height="20" rx="10" fill="{c}"/>'
        if done <= typed <= done + w and t < .96: result += f'<rect x="{84 + d * 52 + part + 12}" y="{152 + i * 54}" width="12" height="40" rx="3" fill="{WHITE}"/>'
        done += w + .001
    return result


@moving("once", length=2.4)
def window_code(t=1.0) -> str:
    return window("#1B2233", INK, code_lines(t))


@moving("once")
def cursor(color, t=1.0) -> str:
    """Presses; a ring runs out from the point of the click."""
    down = inout(seg(t, .06, .22)) - spring(seg(t, .3, .52), 1.2)
    arrow_ = f'<path d="M60 40V340L135 270 185 390 245 364 194 248H300Z" fill="{color}" stroke="{BLACK}" stroke-width="20" stroke-linejoin="round"/>'
    if down: arrow_ = group(arrow_, about=(300, 420), scale=1 - .16 * down)
    wide = seg(t, .22, .74)
    point = (98, 101)
    ring_ = "".join(f'<circle cx="{point[0]}" cy="{point[1]}" r="{lerp(14, 78, 1 - (1 - wide) ** 2):.1f}" fill="none" stroke="{c}" stroke-width="{w * (1 - .4 * wide):.1f}" opacity="{1 - wide:.3f}"/>' for c, w in ((BLACK, 26), ("#4DE1FF", 15))) if 0 < wide < 1 else ""
    return svg(360, 460, ring_ + arrow_)


def progress(back, front, width=1200, height=40) -> str:
    return svg(width, height, (f'<rect width="{width}" height="{height}" rx="{height / 2}" fill="{back}"/>' if back else "") + f'<rect width="{width}" height="{height}" rx="{height / 2}" fill="{front}"/>')


@moving("whole", ways=("Napełnia się", "Opróżnia się"))
def loading(color, width=800, height=44, t=1.0) -> str:
    """A bar that fills from the left; behind it the same bar, faint, shows how much is missing."""
    full = f'<rect width="{width}" height="{height}" rx="{height / 2}" fill="{color}"/>'
    if t >= 1: return svg(width, height, full)
    reach = width * t
    return svg(width, height, f'<rect width="{width}" height="{height}" rx="{height / 2}" fill="{mix(color, "#0E1320", .55)}" opacity=".7"/>' + clip(full, f'<rect x="{reach - width:.1f}" width="{width}" height="{height}" rx="{height / 2}" fill="{color}"/>'))


@moving("loop", length=3)
def network(color, t=0.0) -> str:
    """Bright dots travel along the lines; a node lights up when they arrive."""
    points = [(110, 250), (260, 110), (270, 390), (450, 250), (620, 130), (640, 380), (760, 250)]
    lines = [(0, 1), (0, 2), (1, 3), (2, 3), (3, 4), (3, 5), (4, 6), (5, 6), (1, 4), (2, 5)]
    when = [.02, .24, .24, .46, .66, .66, .86]                      # the moment at which a node is reached
    dots = ""
    for a, b in lines:
        p = seg(t, when[a] + .03, when[b])
        if 0 < p < 1: dots += f'<circle cx="{lerp(points[a][0], points[b][0], p):.1f}" cy="{lerp(points[a][1], points[b][1], p):.1f}" r="15" fill="#fff" stroke="{color}" stroke-width="6"/>'
    def node(i, x, y):
        light = seg(t, when[i] - .02, when[i] + .02) * (1 - seg(t, when[i] + .03, min(when[i] + .2, 1)))
        r = 30 if i != 3 else 46
        return (f'<circle cx="{x}" cy="{y}" r="{r + 20 * light:.1f}" fill="{color}" opacity="{.35 * light:.3f}"/>' if light else "") + f'<circle cx="{x}" cy="{y}" r="{r * (1 + .12 * light):.1f}" fill="{mix(color, "#FFFFFF", .8 * light)}"/>'
    return svg(860, 500, f'<g stroke="{color}" stroke-width="7" opacity=".65">' + "".join(f'<path d="M{points[a][0]} {points[a][1]}L{points[b][0]} {points[b][1]}"/>' for a, b in lines) + "</g>"
               + dots + "".join(node(i, x, y) for i, (x, y) in enumerate(points)))


@moving("once", ways=("Włącza się", "Wyłącza się"))
def toggle(color, t=1.0) -> str:
    on = inout(seg(t, .12, .62))
    return svg(500, 280, f'<rect x="30" y="30" width="440" height="220" rx="110" fill="{mix("#7A7F85", color, on) if on < 1 else color}"/><ellipse cx="{140 + 220 * on:.1f}" cy="140" rx="{90 * (1 + .12 * sin(pi * on)):.1f}" ry="90" fill="#fff"/>')


@moving("whole", rest=.29, ways=("Rozładowuje się", "Ładuje się"))
def battery(color, t=.29) -> str:
    """Runs down from full to empty: green, amber below 40 %, red below 15 %. Four fifths full at rest."""
    level = 1 - seg(t, .12, .97)
    if level < .42: color = mix("#FFB020", color, (level - .38) / .04) if level > .17 else mix("#E5322D", "#FFB020", (level - .13) / .04)
    width = int(420 * level + .5)
    charge = f'<rect x="60" y="80" width="{width}" height="140" rx="20" fill="{color}"/>' if width >= 40 else clip('<rect x="60" y="80" width="420" height="140" rx="20" fill="#fff"/>', f'<rect x="{20 + width}" y="80" width="40" height="140" rx="20" fill="{color}"/>') if width else ""
    return svg(600, 300, f'<rect x="30" y="50" width="480" height="200" rx="40" fill="none" stroke="#fff" stroke-width="20"/><rect x="528" y="110" width="34" height="80" rx="12" fill="#fff"/>{charge}')


def line_arrow(color, flip=False, straight=False) -> str:
    """A drawn line instead of a brush: thin, even, its tail fades away."""
    path, head = ("M60 250H700", "M600 150L712 250 600 350") if straight else ("M70 70C330 60 610 150 640 405", "M536 330L644 424 712 298")
    turn = ' transform="translate(800 0) scale(-1 1)"' if flip else ""
    return svg(800, 500, f'<defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="{0 if straight else 0.6}" gradientUnits="objectBoundingBox"><stop offset="0" stop-color="{color}" stop-opacity="0"/><stop offset=".45" stop-color="{color}"/></linearGradient>'
               f'<linearGradient id="h" gradientUnits="userSpaceOnUse" x1="60" y1="0" x2="700" y2="0"><stop offset="0" stop-color="{color}" stop-opacity="0"/><stop offset=".45" stop-color="{color}"/></linearGradient></defs>'
               f'<g{turn} fill="none" stroke-width="17" stroke-linecap="round" stroke-linejoin="round"><path d="{path}" stroke="url(#h)"/><path d="{head}" stroke="{color}"/></g>')


def focus_ring(color) -> str:
    """Two open arcs around a detail."""
    return svg(800, 500, f'<g fill="none" stroke="{color}" stroke-linecap="round"><ellipse cx="400" cy="250" rx="330" ry="196" stroke-width="13" stroke-dasharray="1180 520" transform="rotate(-8 400 250)"/><ellipse cx="400" cy="250" rx="362" ry="226" stroke-width="5" opacity=".7" stroke-dasharray="420 1500" stroke-dashoffset="-300"/></g>')


# MARK: One family of thin lines for every theme

def fine_marks(main, second=WHITE) -> list:
    """The same line as in the interface of a good channel: even, thin, round ends."""
    def drawn(width, height, body, color=main, line=15) -> str:
        return svg(width, height, f'<g fill="none" stroke="{color}" stroke-width="{line}" stroke-linecap="round" stroke-linejoin="round">{body}</g>')

    ends = "".join(f'<circle cx="{x}" cy="{y}" r="17"/><circle cx="{x}" cy="{y}" r="5" fill="{main}"/>' for x, y in ((40, 250), (760, 60)))
    return [("fine_arrow", "Cienka strzałka", line_arrow(second)), ("fine_arrow_left", "Cienka strzałka w lewo", line_arrow(second, flip=True)), ("fine_ring", "Cienkie zaznaczenie", focus_ring(main)),
            ("fine_check", "Cienki znak: dobrze", drawn(400, 400, '<path d="M196 40A160 160 0 1 0 356 178" stroke-width="9" opacity=".8"/><path d="M124 196L188 262 330 96"/>', "#45C98A", 20)),
            ("fine_cross", "Cienki znak: źle", drawn(400, 400, '<circle cx="200" cy="200" r="160" stroke-width="9" opacity=".8" stroke-dasharray="900 106" transform="rotate(-70 200 200)"/><path d="M142 142L258 258M258 142L142 258"/>', "#F0574B", 20)),
            ("fine_link", "Linia łącząca", drawn(800, 310, f'{ends}<path d="M60 250H330Q400 250 400 180V130Q400 60 470 60H740" stroke-width="9"/>')),
            ("fine_brace", "Klamra", drawn(200, 700, '<path d="M150 30Q90 30 90 100V280Q90 350 40 350Q90 350 90 420V600Q90 670 150 670"/>', second)),
            ("fine_marker", "Zakreślacz", svg(800, 140, f'<rect x="20" y="24" width="760" height="92" rx="10" fill="{main}" fill-opacity=".42"/>'))]


# MARK: Conversation

@moving("loop")
def microphone(color, t=0.0) -> str:
    """The level of the voice falls and rises inside the capsule."""
    level = 1 - .5 * (1 - cos(2 * pi * t)) * (.74 + .2 * cos(6 * pi * t))
    quiet = clip('<rect x="120" y="40" width="160" height="290" rx="80" fill="#fff"/>', f'<rect x="120" y="40" width="160" height="{290 * (1 - level):.1f}" fill="#101216" opacity=".62"/>') if level < .999 else ""
    return svg(400, 600, f'<rect x="120" y="40" width="160" height="290" rx="80" fill="{color}"/>{quiet}<g fill="none" stroke="{color}" stroke-width="26" stroke-linecap="round"><path d="M60 230V260Q60 400 200 400Q340 400 340 260V230M200 400V520M110 540H290"/></g>')


@moving("loop")
def waveform(color, bars=31, t=0.0) -> str:
    """Every bar swings between loud and quiet, each from where it stands."""
    result = ""
    for i in range(bars):
        envelope = sin((i + 1) / (bars + 1) * pi)
        rest = 30 + 190 * abs(sin(i * 0.9) * cos(i * 0.37)) * envelope
        top, low = 60 + 165 * envelope, 24.0
        phase = math.asin(max(-1, min(1, 2 * (rest - low) / (top - low) - 1)))
        if i * 7 % 5 % 2: phase = pi - phase
        h = low + (top - low) * (1 + sin(phase + 2 * pi * (1 + i % 2) * t)) / 2
        result += f'<rect x="{18 + i * 28}" y="{130 - h / 2:.0f}" width="14" height="{h:.0f}" rx="7" fill="{color}"/>'
    return svg(900, 260, result)


@moving("loop")
def on_air(t=0.0) -> str:
    """The red lamp fades and comes back; one ring spreads from it."""
    ring_ = f'<circle cx="96" cy="110" r="{lerp(30, 62, t):.1f}" fill="none" stroke="{RECORD}" stroke-width="{12 * (1 - .5 * t):.1f}" opacity="{(1 - t) * min(1, t * 8):.3f}"/>' if 0 < t < 1 else ""
    return svg(700, 220, f'<rect x="20" y="20" width="660" height="180" rx="34" fill="{BLACK}"/>{ring_}<circle cx="96" cy="110" r="30" fill="{RECORD}" opacity="{.65 + .35 * cos(2 * pi * t):.3f}"/><text x="400" y="140" font-family="PackHeavy" font-size="84" text-anchor="middle" fill="#fff">NA ŻYWO</text>')


def person_plate(color, accent) -> str:
    return svg(1000, 200, f'<rect x="20" y="20" width="16" height="160" fill="{accent}"/><rect x="48" y="20" width="930" height="160" rx="8" fill="{color}"/>')


def frame_line(color, width=1600, height=900) -> str:
    return svg(width, height, f'<rect x="40" y="40" width="{width - 80}" height="{height - 80}" rx="10" fill="none" stroke="{color}" stroke-width="10"/>')


# MARK: Retro

@moving("loop", length=3)
def vinyl(label, t=0.0) -> str:
    """Disc and label turn, the light on the grooves stays. Two short marks on the label show the turning."""
    rings = "".join(f'<circle cx="300" cy="300" r="{r}" fill="none" stroke="#fff" stroke-opacity=".{'16' if r % 40 else '28'}" stroke-width="3"/>' for r in range(130, 280, 16))
    marks = '<path d="M268 254H332M280 236H320" stroke="#fff" stroke-opacity=".85" stroke-width="9" stroke-linecap="round"/><path d="M284 350H316" stroke="#fff" stroke-opacity=".6" stroke-width="7" stroke-linecap="round"/>'
    scratches = "".join(f'<path d="M{300 + r * cos(a):.1f} {300 + r * sin(a):.1f}A{r} {r} 0 0 1 {300 + r * cos(a + .5):.1f} {300 + r * sin(a + .5):.1f}" fill="none" stroke="#fff" stroke-opacity=".2" stroke-width="5"/>' for r, a in ((154, .4), (218, 2.6), (250, 4.4)))
    return svg(600, 600, f'<circle cx="300" cy="300" r="285" fill="#131313"/>{rings}<g transform="rotate({360 * t:.2f} 300 300)">{scratches}</g><path d="M300 300L430 60A272 272 0 0 1 520 140Z" fill="#fff" opacity=".10"/><path d="M300 300L170 540A272 272 0 0 1 80 460Z" fill="#fff" opacity=".10"/><circle cx="300" cy="300" r="104" fill="{label}"/><circle cx="300" cy="300" r="78" fill="none" stroke="#fff" stroke-opacity=".6" stroke-width="4"/><g transform="rotate({360 * t:.2f} 300 300)">{marks}</g><circle cx="300" cy="300" r="13" fill="#F4EAD2"/>')


def sunburst(a, b, count=16) -> str:
    wedges = "".join(f'<path d="M450 450L{450 + 640 * math.cos((i - .5) * 2 * math.pi / count):.0f} {450 + 640 * math.sin((i - .5) * 2 * math.pi / count):.0f}L{450 + 640 * math.cos((i + .5) * 2 * math.pi / count):.0f} {450 + 640 * math.sin((i + .5) * 2 * math.pi / count):.0f}Z" fill="{a if i % 2 else b}"/>' for i in range(count))
    return svg(900, 900, f'<defs><clipPath id="c"><circle cx="450" cy="450" r="430"/></clipPath></defs><g clip-path="url(#c)">{wedges}</g>')


def stripes(*colors) -> str:
    return svg(1000, 60 * len(colors) + 40, "".join(f'<path d="M20 {50 + i * 60}H700Q820 {50 + i * 60} 980 {20 + i * 60}" stroke="{c}" stroke-width="44" fill="none"/>' for i, c in enumerate(colors)))


@moving("loop")
def cassette(body, label, t=0.0) -> str:
    """Both reels turn the same way, by one tooth."""
    wheel = lambda x: f'<circle cx="{x}" cy="235" r="46" fill="{BLACK}"/><circle cx="{x}" cy="235" r="30" fill="#EDE3CC"/>' + "".join(f'<rect x="{x - 5}" y="200" width="10" height="18" fill="{BLACK}" transform="rotate({(i - t) * 60:.2f} {x} 235)"/>' for i in range(6))
    return svg(800, 520, f'<rect x="30" y="30" width="740" height="460" rx="34" fill="{body}"/><rect x="90" y="80" width="620" height="260" rx="18" fill="{label}"/><rect x="90" y="140" width="620" height="16" fill="{RUST}"/><rect x="220" y="180" width="360" height="110" rx="55" fill="{STEEL}"/>{wheel(290)}{wheel(510)}<path d="M200 490L240 390H560L600 490Z" fill="{BLACK}" opacity=".45"/>')


@moving("loop")
def film_frame(t=0.0) -> str:
    """The perforation runs on by one hole, the window stands."""
    holes = "".join(f'<rect x="{34 + i * 74 + 74 * t:.2f}" y="{y}" width="42" height="32" rx="7" fill="#000"/>' for i in range(-1, 16) for y in (18, 750) if 34 + i * 74 + 74 * t > -38)
    name = f"m{t * 1000:.0f}"
    return svg(1200, 800, f'<defs><mask id="{name}"><rect width="1200" height="800" fill="#fff"/><rect x="60" y="76" width="1080" height="648" rx="18" fill="#000"/>{holes}</mask></defs><rect width="1200" height="800" fill="#141210" mask="url(#{name})"/>')


def photo_frame() -> str:
    return svg(700, 820, '<defs><filter id="s" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dx="0" dy="12" stdDeviation="14" flood-opacity=".5"/></filter></defs><path fill-rule="evenodd" filter="url(#s)" d="M40 40H660V780H40ZM85 85V610H615V85Z" fill="#F8F4EA"/>')


def tape(color) -> str:
    return svg(500, 160, f'<path d="M20 30L34 44 20 58 34 72 20 86 34 100 20 114 30 130H470L484 116 470 102 484 88 470 74 484 60 470 46 480 30Z" fill="{color}" opacity=".78"/>')


@moving("loop")
def note(color, t=0.0) -> str:
    """The two heads hop in turn, the beam stands."""
    a, b = 46 * sin(pi * seg(t, 0, .5)), 46 * sin(pi * seg(t, .5, 1))
    return svg(500, 560, f'<g fill="{color}"><ellipse cx="135" cy="{450 - a:.1f}" rx="88" ry="64" transform="rotate(-18 135 {450 - a:.1f})"/><ellipse cx="385" cy="{400 - b:.1f}" rx="88" ry="64" transform="rotate(-18 385 {400 - b:.1f})"/><path d="M196 {440 - a:.1f}V120L450 60V{390 - b:.1f}H424V160L222 208V{440 - a:.1f}Z"/></g>')


# MARK: Thumbnails

@moving("once")
def versus(t=1.0) -> str:
    """Two halves collide, the letters land, a spark flies."""
    shape = "M250 20L308 100 405 78 410 178 490 235 425 312 440 410 342 415 285 490 225 420 125 440 118 340 25 285 85 208 60 112 160 105Z"
    star_ = f'<path d="{shape}" fill="{RECORD}" stroke="#fff" stroke-width="16" stroke-linejoin="round"/>'
    letters = '<text x="250" y="318" font-family="PackHeavy" font-size="180" text-anchor="middle" fill="#fff">VS</text>'
    if t >= .8: return svg(500, 500, star_ + letters)
    near = seg(t, .04, .32) ** 2
    if near < 1:
        # Smaller far apart: so both halves stay inside the picture.
        size = lerp(.62, 1, near)
        halves = "".join(f'<g transform="translate({x} 250) scale({size:.4f}) translate({-x} -250)">{clip(f"<path d={chr(34)}{cut}{chr(34)}/>", star_)}</g>' for x, cut in ((16, "M0 0H290L210 500H0Z"), (496, "M290 0H500V500H210Z")))
        return svg(500, 500, f'<g opacity="{seg(t, 0, .08):.3f}">{halves}</g>')
    hit = seg(t, .32, .62)
    sparks = "".join(f'<path d="M0 {-lerp(70, 176, hit):.1f}V{-lerp(110, 214, hit):.1f}" stroke="#FFD400" stroke-width="{15 * (1 - hit):.1f}" stroke-linecap="round" transform="translate(250 250) rotate({i * 36 + 9})"/>' for i in range(10)) if 0 < hit < 1 else ""
    land = seg(t, .34, .52)
    words = group(letters, about=(250, 255), scale=lerp(1.4, 1, land ** 2) - .05 * sin(pi * seg(t, .52, .7)), opacity=min(1, land * 2.5)) if land else ""
    return svg(500, 500, group(star_, about=(250, 250), scale=1 - .05 * sin(pi * seg(t, .32, .5))) + sparks + words)


def split_line(color) -> str:
    return svg(1920, 1080, f'<path d="M990 0L930 1080" stroke="{BLACK}" stroke-opacity=".35" stroke-width="30"/><path d="M990 0L930 1080" stroke="{color}" stroke-width="14"/>')


@moving("loop")
def burst(color, t=0.0) -> str:
    """Turns by one point; stands still in the middle for the words above it."""
    points = " ".join(f"{300 + (285 if i % 2 == 0 else 225) * math.cos((i + 2 * t) * math.pi / 14):.{0 if t in (0, 1) else 1}f},{300 + (285 if i % 2 == 0 else 225) * math.sin((i + 2 * t) * math.pi / 14):.{0 if t in (0, 1) else 1}f}" for i in range(28))
    return svg(600, 600, f'<polygon points="{points}" fill="{color}"/>')


def big_arrow(fill, border=WHITE) -> str:
    return svg(700, 460, f'<path d="M60 160H380V50L650 230 380 410V300H60Z" fill="{fill}" stroke="{border}" stroke-width="26" stroke-linejoin="round"/>')


def ring(color) -> str:
    return svg(600, 600, f'<circle cx="300" cy="300" r="260" fill="none" stroke="#fff" stroke-width="54"/><circle cx="300" cy="300" r="260" fill="none" stroke="{color}" stroke-width="34"/>')


def spotlight() -> str:
    return svg(1600, 900, '<defs><radialGradient id="g" cx=".5" cy=".5" r=".6"><stop offset=".25" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity=".86"/></radialGradient></defs><rect width="1600" height="900" fill="url(#g)"/>')


# MARK: Travel

@moving("once", ways=("Wbija się", "Odrywa się"))
def pin(color, t=1.0) -> str:
    """Drops, gives way a little on landing, a ring spreads on the ground."""
    shape = f'<path d="M200 530Q60 330 60 200A140 140 0 0 1 340 200Q340 330 200 530Z" fill="{color}"/><circle cx="200" cy="200" r="60" fill="#fff"/>'
    if t >= .86: return svg(400, 560, shape)
    fall = seg(t, .04, .36) ** 2
    size, soft = lerp(.52, 1, fall), .09 * sin(pi * seg(t, .34, .54)) - .03 * sin(pi * seg(t, .54, .7))
    wide = seg(t, .36, .8)
    ring_ = f'<ellipse cx="200" cy="524" rx="{lerp(20, 176, 1 - (1 - wide) ** 2):.1f}" ry="{lerp(4, 25, 1 - (1 - wide) ** 2):.1f}" fill="none" stroke="{color}" stroke-width="{14 - 6 * wide:.1f}" opacity="{1 - wide:.3f}"/>' if 0 < wide < 1 else ""
    return svg(400, 560, ring_ + group(shape, 0, lerp(-232, 0, fall), about=(200, 530), stretch=(size * (1 + soft), size * (1 - soft)), opacity=seg(t, 0, .1)))


@moving("whole", ways=("Tam", "Z powrotem"))
def route(color, line=((40, 380), (190, 180), (360, 300), (520, 330), (640, 120), (820, 200), (960, 60)), t=1.0) -> str:
    """The dotted line grows behind a dot; the goal is a ring until it is reached."""
    dense = []
    ends = [line[0], *line, line[-1]]
    for a, b, c, d in zip(ends, ends[1:], ends[2:], ends[3:]):
        for step in range(40):
            u = step / 40
            dense.append(tuple(0.5 * (2 * b[i] + (c[i] - a[i]) * u + (2 * a[i] - 5 * b[i] + 4 * c[i] - d[i]) * u * u + (3 * b[i] - a[i] - 3 * c[i] + d[i]) * u ** 3) for i in (0, 1)))
    way = [(round(x), round(y)) for x, y in dense]
    p, dot = seg(t, .03, .95), ""
    goal = f'<circle cx="{line[-1][0]}" cy="{line[-1][1]}" r="24" fill="{color}"/>'
    if p < 1:
        lengths = [math.dist(a, b) for a, b in zip(way, way[1:])]
        left, kept = p * sum(lengths), way[:1]
        for a, b, size in zip(way, way[1:], lengths):
            if left < size:
                kept.append((lerp(a[0], b[0], left / size), lerp(a[1], b[1], left / size)))
                break
            left -= size
            kept.append(b)
        way = kept
        dot = f'<circle cx="{way[-1][0]:.1f}" cy="{way[-1][1]:.1f}" r="21" fill="{color}"/><circle cx="{way[-1][0]:.1f}" cy="{way[-1][1]:.1f}" r="9" fill="{BLACK if color == WHITE else WHITE}"/>'
        goal = f'<circle cx="{line[-1][0]}" cy="{line[-1][1]}" r="18" fill="none" stroke="{color}" stroke-width="12"/>'
    path = "M" + "L".join(f"{x:.4g} {y:.4g}" for x, y in way)
    return svg(1000, 440, f'<path d="{path}" fill="none" stroke="{color}" stroke-width="15" stroke-linecap="round" stroke-dasharray="4 34"/><circle cx="{line[0][0]}" cy="{line[0][1]}" r="24" fill="{color}"/>{goal}{dot}')


@moving("once", length=1.8)
def compass(color, needle, t=1.0) -> str:
    """The needle swings and settles on north."""
    ticks = "".join(f'<path d="M300 52V{92 if i % 6 == 0 else 74}" stroke="{color}" stroke-width="{10 if i % 6 == 0 else 5}" transform="rotate({i * 15} 300 300)"/>' for i in range(24))
    turn = 70 * (1 - settle(min(1, t / .9)))
    return svg(600, 600, f'<circle cx="300" cy="300" r="265" fill="none" stroke="{color}" stroke-width="16"/>{ticks}<g transform="rotate({turn:.2f} 300 300)"><path d="M300 110L345 300H255Z" fill="{needle}"/><path d="M300 490L345 300H255Z" fill="{color}"/></g><circle cx="300" cy="300" r="20" fill="{BLACK}"/>')


def mountains(color, snow) -> str:
    return svg(1000, 460, f'<path d="M20 440L290 110 430 280 600 60 980 440Z" fill="{color}"/><path d="M290 110L352 185 318 210 292 180 262 214 230 184ZM600 60L690 150 646 178 604 136 566 184 528 154Z" fill="{snow}"/>')


@moving("loop", length=3)
def tree(color, t=0.0) -> str:
    """Sways in the wind, the top most and last; the trunk stands."""
    def at(x, y):
        h = (480 - y) / 450
        return f"{x + 20 * h ** 1.4 * swing(t) + 7 * h ** 3 * swing(t, 2):.1f} {y}"
    outline = [(200, 30), (300, 190), (250, 190), (340, 330), (275, 330), (375, 480), (25, 480), (125, 330), (60, 330), (150, 190), (100, 190)]
    return svg(400, 560, f'<path d="M{"L".join(at(x, y) for x, y in outline)}Z" fill="{color}"/><rect x="176" y="478" width="48" height="60" fill="#5B3D26"/>')


@moving("loop")
def sun(color, t=0.0) -> str:
    """The rays turn by one step and are long and short in turn."""
    beams = "".join(f'<path d="M250 {40 - (-1) ** i * 20 * sin(2 * pi * t):.1f}V95" transform="rotate({(i + t) * 30:.2f} 250 250)"/>' for i in range(12))
    return svg(500, 500, f'<circle cx="250" cy="250" r="110" fill="{color}"/><g stroke="{color}" stroke-width="24" stroke-linecap="round">{beams}</g>')


@moving("once", length=1.4)
def stamp(color, word, t=1.0) -> str:
    print_ = f'<g transform="rotate(-7 350 210)" fill="none" stroke="{color}"><rect x="50" y="80" width="600" height="260" rx="24" stroke-width="18"/><rect x="78" y="108" width="544" height="204" rx="12" stroke-width="6"/><text x="350" y="252" font-family="PackHeavy" font-size="{int(500 / max(len(word), 4) * 1.2)}" text-anchor="middle" fill="{color}" stroke="none">{word}</text></g>'
    block = ('<g transform="rotate(-7)"><rect x="-296" y="-126" width="592" height="252" rx="26" fill="#8A5A34"/><path d="M-296 66H296V100Q296 126 270 126H-270Q-296 126 -296 100Z" fill="#000" opacity=".18"/><rect x="-274" y="-106" width="548" height="10" rx="5" fill="#fff" opacity=".2"/>'
             '<rect x="-160" y="-38" width="336" height="100" rx="50" fill="#000" opacity=".25"/><rect x="-168" y="-52" width="336" height="100" rx="50" fill="#C98B55"/><rect x="-140" y="-36" width="280" height="22" rx="11" fill="#fff" opacity=".28"/></g>')
    return svg(700, 420, pressed(t, print_, block, (350, 210)))


def lut(contrast, lift, top, saturation, shadows=(0, 0, 0), lights=(0, 0, 0), greens=0.3, blues=0.3) -> dict:
    return dict(contrast=contrast, lift=lift, top=top, saturation=saturation, shadows=shadows, lights=lights, greens=greens, blues=blues)


MORE = {
    "technologia": {
        "name": "Technologia i AI", "about": "Kafelki aplikacji, okna z kodem, kursor i neon do filmów o programach, sprzęcie i sztucznej inteligencji.",
        "looks": [
            ("screen", "Czysty ekran", lut(0.24, (0.010, 0.012, 0.016), (1, 1, 1), 1.04, greens=0.1, blues=0.05), dict()),
            ("neon", "Neonowa noc", lut(0.5, (0.014, 0.010, 0.036), (0.99, 0.97, 1), 1.12, (0.004, -0.006, 0.034), (0.016, -0.004, 0.018), 0.4, 0.05), dict(halation=0.24, bloom=0.20, vignette=0.20)),
            ("desk", "Biurko po zmroku", lut(0.45, (0.008, 0.012, 0.022), (1, 0.975, 0.93), 0.92, (-0.012, 0, 0.022), (0.024, 0.008, -0.022)), dict(vignette=0.24, halation=0.12)),
            ("paper_white", "Jasna prezentacja", lut(0.14, (0.018, 0.018, 0.02), (1, 1, 1), 0.98, greens=0.1, blues=0.1), dict(bloom=0.10)),
        ],
        "fonts": [("Audiowide-Regular", "Audiowide", "sans"), ("Poppins-ExtraBold", "Poppins ExtraBold", "sans"), ("Poppins-SemiBold", "Poppins SemiBold", "sans"), ("LeagueSpartan", "League Spartan", "sans"), ("Montserrat", "Montserrat", "sans"), ("Righteous-Regular", "Righteous", "sans")],
        "styles": [
            {"base": "productivity", "id": "demo", "name": "Pokaz programu", "summary": "Czysty obraz, krótkie napisy na ciemnej etykiecie.", "look": "screen", "musicSound": "lofi_scoop",
             "captionStyle": text("Poppins SemiBold", 0.048, y=0.82, box=INK, maxWordsPerCue=6), "titleStyle": text("League Spartan", 0.11, y=0.28, weight=700, tracking=-0.03)},
            {"base": "productivity", "id": "night_code", "name": "Kod nocą", "summary": "Neon, błękitne wyróżnienia i ciemne tło.", "look": "neon", "musicSound": "lofi_70",
             "captionStyle": text("Space Grotesk", 0.058, y=0.76, weight=700, animation="activeWordGlow", accent_color=CYAN, maxWordsPerCue=4), "titleStyle": text("Audiowide", 0.09, CYAN, y=0.26)},
        ],
        "titles": [
            ("command", "Polecenie", "/nowy-projekt", text("JetBrains Mono", 0.075, y=0.30, weight=700, animation="typewriterSoft", box=INK)), ("huge", "Wielkie słowo", "Automatyzacja", text("League Spartan", 0.13, y=0.24, weight=700, tracking=-0.04)),
            ("neon", "Neon", "Nowa wersja", text("Audiowide", 0.09, CYAN, y=0.26)), ("guide", "Plakietka", "Pełny poradnik", text("Poppins SemiBold", 0.06, y=0.30, box=VIOLET)),
            ("result", "Wynik w procentach", "87%", text("Poppins ExtraBold", 0.20, GREEN, y=0.38), 0, None, True), ("shortcut", "Skrót", "Ctrl + K", text("JetBrains Mono", 0.06, BLACK, y=0.62, weight=700, box=WHITE)),
            ("free", "Za darmo", "Za darmo", text("Montserrat", 0.09, BLACK, y=0.30, weight=800, box=GREEN), -4), ("side", "Uwaga na marginesie", "to działa bez internetu", text("Poppins SemiBold", 0.046, CYAN, y=0.66))],
        "graphics": lambda: [("arrow", "Strzałka", line_arrow(CYAN)), ("arrow_left", "Strzałka w lewo", line_arrow(CYAN, flip=True)), ("arrow_straight", "Strzałka prosta", line_arrow(WHITE, straight=True)), ("circle", "Zaznaczenie", focus_ring(CYAN)), ("underline", "Podkreślenie", underline(VIOLET)),
            ("tile_code", "Kafelek: kod", app_tile("#2563EB", GLYPHS["code"])), ("tile_spark", "Kafelek: iskra AI", app_tile("#D97745", GLYPHS["spark"])), ("tile_chat", "Kafelek: rozmowa", app_tile("#16A36F", GLYPHS["chat"])), ("tile_bolt", "Kafelek: szybkość", app_tile("#8B5CF6", GLYPHS["bolt"])), ("tile_chip", "Kafelek: procesor", app_tile("#1F2937", GLYPHS["chip"])),
            ("window_code", "Okno z kodem", window_code()), ("window_empty", "Puste okno", window("#E8E8EC", WHITE, "")), ("cursor", "Kursor", cursor(WHITE)), ("network", "Sieć połączeń", network(CYAN)), ("toggle", "Przełącznik", toggle("#34C759")), ("battery", "Bateria", battery("#34C759")),
            ("corners", "Ramka na szczegół", corners(CYAN)), ("progress", "Pasek postępu filmu", progress(None, CYAN)), ("loading", "Ładowanie", loading(VIOLET))],
        "effects": ["neon_grid", "light_sweep", "flash"],
        "templates": [
            {"id": "tool", "name": "Pokaz narzędzia", "about": "Efekt, instalacja, trzy kroki, podsumowanie.", "styleID": "demo", "scenes": [("Efekt końcowy", 5), ("Zapowiedź", 8), ("Krok 1", 0), ("Krok 2", 0), ("Krok 3", 0), ("Podsumowanie", 10)],
             "titles": [("huge", "Zrób to w 5 minut", 0, 0.3, 4), ("guide", "Pełny poradnik", 1, 0.5, 4), ("command", "krok 1", 2, 0.3, 3), ("command", "krok 2", 3, 0.3, 3), ("command", "krok 3", 4, 0.3, 3), ("free", "Wypróbuj", 5, 1, 5)], "graphics": [("progress", 0, 0, 0), ("cursor", 1, 2, 4, 0.18, 0.12, 0.14)]},
            {"id": "compare", "name": "Porównanie dwóch rzeczy", "about": "Pytanie, dwie próby i wynik w procentach.", "styleID": "night_code", "scenes": [("Pytanie", 6), ("Pierwsza próba", 0), ("Druga próba", 0), ("Wynik", 8)],
             "titles": [("neon", "Co jest szybsze?", 0, 0.4, 4), ("shortcut", "Próba A", 1, 0.3, 3), ("shortcut", "Próba B", 2, 0.3, 3), ("result", "87%", 3, 0.8, 5)], "graphics": [("progress", 0, 0, 0)]}],
    },
    "rozmowa": {
        "name": "Rozmowa i podcast", "about": "Podpisy osób, cytaty, fala dźwięku i spokojne obrazy do rozmów, wykładów i homilii.",
        "looks": [
            ("studio_warm", "Ciepłe studio", lut(0.34, (0.018, 0.013, 0.010), (1, 0.98, 0.94), 0.94, (0.004, 0, 0.002), (0.018, 0.006, -0.018)), dict(vignette=0.18)),
            ("dark_set", "Ciemny plan", lut(0.5, (0.006, 0.007, 0.010), (0.99, 0.975, 0.95), 0.86, (-0.008, 0, 0.012), (0.014, 0.004, -0.012)), dict(vignette=0.32)),
            ("mono", "Czarno-biały portret", lut(0.42, (0.014, 0.014, 0.014), (0.98, 0.98, 0.98), 0.0), dict(grain=0.16, vignette=0.20)),
            ("soft_day", "Jasne wnętrze", lut(0.16, (0.026, 0.025, 0.026), (1, 0.995, 0.98), 0.94), dict(bloom=0.12)),
        ],
        "fonts": [("DMSerifDisplay-Regular", "DM Serif Display", "serif"), ("LeagueSpartan", "League Spartan", "sans"), ("Montserrat", "Montserrat", "sans"), ("Poppins-SemiBold", "Poppins SemiBold", "sans"), ("BarlowCondensed-Bold", "Barlow Condensed Bold", "sans"), ("Kalam-Bold", "Kalam Bold", "handwritten")],
        "styles": [
            {"base": "essay", "id": "interview", "name": "Wywiad", "summary": "Biały tekst z wyróżnianym słowem, ciepły obraz.", "look": "studio_warm", "musicSound": "soft_piano",
             "captionStyle": text("Montserrat", 0.058, y=0.74, weight=700, animation="activeWordGlow", accent_color=YELLOW, outline=0.03, maxWordsPerCue=4), "titleStyle": text("DM Serif Display", 0.10, y=0.28)},
            {"base": "essay", "id": "yellow_band", "name": "Żółte pasy", "summary": "Wielkie litery na żółtych pasach, wers po wersie.", "look": "dark_set", "musicSound": None,
             "captionStyle": text("Montserrat", 0.050, BLACK, y=0.80, weight=800, box="#FFC928", maxWordsPerCue=5), "titleStyle": text("Montserrat", 0.085, BLACK, y=0.34, weight=800, box="#FFC928", upper=True, wrapWidth=0.6)},
        ],
        "titles": [
            
            ("bands", "Tytuł na pasach", "Tytuł w trzech wersach", text("Montserrat", 0.085, BLACK, y=0.36, weight=800, box="#FFC928", upper=True, wrapWidth=0.6)), ("quote", "Cytat", "Zdanie, które warto zapamiętać", text("DM Serif Display", 0.085, CREAM, y=0.46)),
            ("source", "Źródło cytatu", "autor, tytuł", text("Poppins SemiBold", 0.034, GOLD, y=0.62)), ("episode", "Numer odcinka", "Odcinek 12", text("Barlow Condensed Bold", 0.06, y=0.14, box=RED, upper=True)),
            ("question", "Pytanie do gościa", "Od czego zacząć?", text("DM Serif Display", 0.095, y=0.30)), ("chapter", "Temat rozmowy", "Temat 1", text("Barlow Condensed Bold", 0.075, YELLOW, y=0.18, upper=True))],
        "graphics": lambda: [("quote", "Cudzysłów", quote("#FFC928")), ("quote_white", "Cudzysłów biały", quote(WHITE)), ("microphone", "Mikrofon", microphone(WHITE)), ("microphone_yellow", "Mikrofon żółty", microphone("#FFC928")), ("wave", "Fala dźwięku", waveform("#FFC928")), ("wave_white", "Fala dźwięku biała", waveform(WHITE)),
            ("on_air", "Na żywo", on_air()), ("plate_navy", "Pasek podpisu granatowy", person_plate(NAVY, GOLD)), ("plate_white", "Pasek podpisu biały", person_plate(WHITE, RED)), ("plate_black", "Pasek podpisu czarny", person_plate(BLACK, "#FFC928")), ("bubble", "Dymek", bubble(WHITE, BLACK)), ("bubble_yellow", "Dymek żółty", bubble("#FFC928", BLACK)),
            ("frame", "Cienka ramka", frame_line(WHITE)), ("underline", "Podkreślenie", underline("#FFC928")), ("divider", "Ozdobna linia", divider(GOLD)), ("progress", "Pasek postępu filmu", progress(None, "#FFC928"))],
        "effects": ["soft_light", "dust_gold"],
        "templates": [
            {"id": "talk", "name": "Rozmowa z gościem", "about": "Mocne zdanie na start, podpis, rozmowa, zakończenie.", "styleID": "interview", "scenes": [("Najmocniejsze zdanie", 12), ("Powitanie", 10), ("Rozmowa", 0), ("Zakończenie", 10)],
             "titles": [("question", "Od czego zacząć?", 0, 0.5, 5), ("lower_box", "Imię i nazwisko\ngość odcinka", 1, 1, 6), ("signed", "Zdanie, które warto zapamiętać\nimię gościa", 3, 0.5, 7)], "graphics": [("progress", 0, 0, 0)]},
            {"id": "short_word", "name": "Krótkie słowo", "about": "Pionowy film z jedną myślą: tytuł na pasach, treść, cytat.", "aspect": "reels", "styleID": "yellow_band", "scenes": [("Zdanie na początek", 6), ("Treść", 0), ("Zdanie na koniec", 8)],
             "titles": [("bands", "Jedna myśl na dziś", 0, 0.3, 5), ("signed", "Zdanie na koniec\nźródło", 2, 0.4, 6)], "graphics": [("progress", 0, 0, 0)]}],
    },
    "retro": {
        "name": "Retro i muzyka", "about": "Plakaty z lat siedemdziesiątych, winyle, kasety, taśma filmowa i ciepłe kolory.",
        "looks": [
            ("seventies", "Lata siedemdziesiąte", lut(0.2, (0.056, 0.036, 0.022), (0.985, 0.945, 0.84), 0.84, (0.012, 0.003, -0.004), (0.026, 0.008, -0.036), 0.8, 0.6), dict(grain=0.24, halation=0.14, vignette=0.16)),
            ("album", "Okładka płyty", lut(0.4, (0.030, 0.024, 0.022), (0.99, 0.955, 0.88), 0.88, (0.006, 0, 0.004), (0.022, 0.006, -0.024), 0.6, 0.5), dict(grain=0.18, vignette=0.22)),
            ("tape_home", "Kaseta wideo", lut(0.1, (0.05, 0.05, 0.062), (0.96, 0.955, 0.95), 0.80, (0.004, 0, 0.014), (0.008, 0, 0.004), 0.3, 0.2), dict(grain=0.30, bloom=0.22)),
            ("stage", "Koncert", lut(0.6, (0.012, 0.006, 0.020), (1, 0.96, 0.90), 1.14, (0.004, -0.006, 0.026), (0.034, 0.004, -0.016), 0.4, 0.1), dict(halation=0.34, bloom=0.22, vignette=0.24)),
        ],
        "fonts": [("Shrikhand-Regular", "Shrikhand", "serif"), ("Righteous-Regular", "Righteous", "sans"), ("Monoton-Regular", "Monoton", "sans"), ("Limelight-Regular", "Limelight", "serif"), ("Lobster-Regular", "Lobster", "handwritten"), ("BebasNeue-Regular", "Bebas Neue", "sans"), ("AbrilFatface-Regular", "Abril Fatface", "serif"), ("Bangers-Regular", "Bangers", "sans")],
        "styles": [
            {"base": "nostalgia35", "id": "poster", "name": "Plakat z 1977", "summary": "Gruby szeryf, musztarda i rdza.", "look": "seventies", "musicSound": "funk_jam",
             "captionStyle": text("Righteous", 0.062, PAPER, y=0.77, accent_color=MUSTARD, outline=0.03, maxWordsPerCue=5), "titleStyle": text("Shrikhand", 0.13, MUSTARD, y=0.30)},
            {"base": "nostalgia35", "id": "jazz_club", "name": "Klub jazzowy", "summary": "Przydymione światło i elegancki plakat.", "look": "album", "musicSound": "coffee_band",
             "captionStyle": text("Abril Fatface", 0.056, PAPER, y=0.78, maxWordsPerCue=6), "titleStyle": text("Limelight", 0.105, PAPER, y=0.34, animation="trackingCollapse", tracking=0.03)},
        ],
        "titles": [
            ("poster", "Plakat", "Lato 1977", text("Shrikhand", 0.15, MUSTARD, y=0.32)), ("neon_sign", "Szyld neonowy", "Na scenie", text("Monoton", 0.12, "#FF6A5C", y=0.32)),
            ("band", "Nazwa zespołu", "Nazwa zespołu", text("Abril Fatface", 0.11, PAPER, y=0.70)), ("song", "Tytuł utworu", "Strona A, utwór 1", text("Righteous", 0.05, BLACK, y=0.82, box=MUSTARD)),
            ("comic", "Komiks", "Uwaga!", text("Bangers", 0.15, YELLOW, y=0.34, outline=0.05), -6), ("year", "Wielki rok", "1977", text("Bebas Neue", 0.26, PAPER, y=0.34, animation="behindSpeakerChapter")),
            ("cinema", "Początek filmu", "Kadr przedstawia", text("Limelight", 0.075, PAPER, y=0.46, animation="trackingCollapse")), ("diner", "Zaproszenie", "Zapraszamy", text("Lobster", 0.13, PAPER, y=0.36), -5)],
        "graphics": lambda: [("vinyl", "Płyta winylowa", vinyl(RUST)), ("vinyl_teal", "Płyta z morską etykietą", vinyl(TEAL)), ("cassette", "Kaseta", cassette("#D9C9A3", PAPER)), ("cassette_dark", "Kaseta ciemna", cassette("#2B2622", MUSTARD)), ("sunburst", "Promienie plakatu", sunburst(MUSTARD, RUST)), ("sunburst_teal", "Promienie morskie", sunburst(TEAL, PAPER)),
            ("stripes", "Paski", stripes(MUSTARD, RUST, TEAL)), ("film", "Klatka filmu", film_frame()), ("photo", "Ramka zdjęcia", photo_frame()), ("tape", "Taśma klejąca", tape("#EADFB8")), ("note", "Nuta", note(MUSTARD)), ("note_white", "Nuta biała", note(WHITE)), ("microphone", "Mikrofon", microphone(PAPER)), ("burst", "Gwiazdka z gazety", burst(RUST)),
            ("wave", "Fala dźwięku", waveform(MUSTARD)), ("divider", "Ozdobna linia", divider(PAPER))],
        "effects": ["vhs", "smoke", "soft_light"],
        "templates": [
            {"id": "music_clip", "name": "Występ muzyczny", "about": "Plansza, wejście, utwór, podziękowanie.", "styleID": "jazz_club", "scenes": [("Miejsce", 5), ("Muzycy z bliska", 5), ("Utwór", 0), ("Ukłon", 6)],
             "titles": [("cinema", "Kadr przedstawia", 0, 0.5, 4), ("band", "Nazwa zespołu", 1, 0.5, 4), ("song", "Tytuł utworu", 2, 1, 6), ("diner", "Dziękujemy", 3, 0.6, 5)], "graphics": [("vinyl", 0, 0.5, 4.5, 0, 0.18, 0.18)]},
            {"id": "memory", "name": "Wspomnienie", "about": "Stare zdjęcia i filmy, rok na wielkiej planszy.", "styleID": "poster", "scenes": [("Miejsce dziś", 5), ("Stare ujęcie 1", 5), ("Stare ujęcie 2", 5), ("Stare ujęcie 3", 5), ("Zakończenie", 7)],
             "titles": [("poster", "Jak to było", 0, 0.4, 4), ("year", "1977", 1, 0.2, 4), ("diner", "Do zobaczenia", 4, 1, 5)], "graphics": [("film", 1, 0, 14)]}],
    },
    "miniatury": {
        "name": "Mocne otwarcia", "about": "Wielkie tytuły z obrysem, porównania, czerwone strzałki i pieczęcie na pierwsze sekundy filmu i na miniaturę.",
        "looks": [
            ("punch", "Mocny kontrast", lut(0.6, (0.004, 0.004, 0.006), (1, 1, 1), 1.16, (-0.004, 0, 0.008), (0.012, 0.004, -0.010), 0.2, 0.1), dict(vignette=0.16)),
            ("drama", "Dramat", lut(0.7, (0.004, 0.008, 0.012), (0.99, 0.975, 0.94), 0.78, (-0.014, 0.002, 0.016), (0.016, 0.006, -0.016), 0.5, 0.5), dict(vignette=0.34, grain=0.10)),
            ("candy", "Żywe kolory", lut(0.3, (0.010, 0.010, 0.014), (1, 1, 0.99), 1.28, greens=0.0, blues=0.0), dict(bloom=0.10)),
        ],
        "fonts": [("Anton-Regular", "Anton", "sans"), ("ArchivoBlack-Regular", "Archivo Black", "sans"), ("BebasNeue-Regular", "Bebas Neue", "sans"), ("BarlowCondensed-ExtraBoldItalic", "Barlow Condensed ExtraBold Italic", "sans"), ("Bangers-Regular", "Bangers", "sans"), ("Montserrat", "Montserrat", "sans"), ("Oswald", "Oswald", "sans")],
        "styles": [
            {"base": "productivity", "id": "loud", "name": "Na cały głos", "summary": "Duże żółte słowa z grubym obrysem.", "look": "punch", "musicSound": "funk_jam",
             "captionStyle": text("Anton", 0.085, y=0.72, animation="popWord", accent_color=YELLOW, outline=0.06, upper=True, maxWordsPerCue=3), "titleStyle": text("Anton", 0.16, YELLOW, y=0.24, outline=0.05, upper=True)},
            {"base": "cinematicEssay", "id": "serious", "name": "Poważna historia", "summary": "Zimny obraz, wąskie litery, dużo napięcia.", "look": "drama", "musicSound": "calm_score",
             "captionStyle": text("Oswald", 0.058, y=0.78, weight=600, outline=0.02, maxWordsPerCue=5), "titleStyle": text("Bebas Neue", 0.17, y=0.34, animation="trackingCollapse", upper=True)},
        ],
        "titles": [
            ("shout", "Krzyk", "Nie rób tego!", text("Anton", 0.16, YELLOW, y=0.24, outline=0.06, upper=True)), ("white_shout", "Biały krzyk", "Tego nikt nie mówi", text("Anton", 0.14, y=0.74, outline=0.06, upper=True)),
            ("before", "Przed", "Przed", text("Archivo Black", 0.08, y=0.14, box=RED, upper=True)), ("after", "Po", "Po", text("Archivo Black", 0.08, BLACK, y=0.14, box=GREEN, upper=True)),
            ("speed", "Pęd", "W 24 godziny", text("Barlow Condensed ExtraBold Italic", 0.14, YELLOW, y=0.26, outline=0.05, upper=True), -4), ("count", "Licznik", "1000 zł", text("Anton", 0.20, GREEN, y=0.40, outline=0.05), 0, None, True),
            ("boring", "Spokojna ironia", "nudne, ale działa", text("Montserrat", 0.085, BLACK, y=0.16, weight=700, box=WHITE)), ("story", "Tytuł historii", "Dzień, w którym wszystko się zmieniło", text("Bebas Neue", 0.13, y=0.42, animation="trackingCollapse"))],
        "graphics": lambda: [("arrow_red", "Czerwona strzałka", big_arrow(RECORD)), ("arrow_yellow", "Żółta strzałka", big_arrow(YELLOW, BLACK)), ("arrow", "Strzałka rysowana", arrow(RECORD)), ("arrow_left", "Strzałka rysowana w lewo", arrow(RECORD, flip=True)), ("ring", "Czerwone kółko", ring(RECORD)), ("circle", "Zakreślenie", scribble_circle(YELLOW)),
            ("versus", "VS", versus()), ("split", "Linia przed i po", split_line(WHITE)), ("split_yellow", "Linia przed i po, żółta", split_line(YELLOW)), ("burst_red", "Pieczęć czerwona", burst(RECORD)), ("burst_yellow", "Pieczęć żółta", burst(YELLOW)), ("spotlight", "Skupienie na środku", spotlight()),
            ("underline", "Podkreślenie", underline(RECORD, True)), ("strip", "Pasek pod tekst", strip(YELLOW)), ("progress", "Pasek postępu filmu", progress(None, RECORD))]
            + [(f"number_{i}", f"Numer {i}", number(i, RECORD)) for i in range(1, 4)],
        "effects": ["flash", "light_sweep", "smoke"],
        "templates": [
            {"id": "before_after", "name": "Przed i po", "about": "Stan na początku, praca w skrócie, efekt.", "styleID": "loud", "scenes": [("Efekt na zachętę", 3), ("Przed", 6), ("Praca 1", 5), ("Praca 2", 5), ("Praca 3", 5), ("Po", 8)],
             "titles": [("shout", "Zobacz to!", 0, 0.1, 2.6), ("before", "Przed", 1, 0.2, 5), ("speed", "W 24 godziny", 2, 0.3, 4), ("after", "Po", 5, 0.2, 7)], "graphics": [("progress", 0, 0, 0), ("fine_arrow", 5, 1, 3)]},
            {"id": "three", "name": "Trzy powody", "about": "Zaczepka i trzy krótkie punkty z numerami.", "aspect": "reels", "styleID": "loud", "scenes": [("Zaczepka", 4), ("Powód 1", 8), ("Powód 2", 8), ("Powód 3", 8), ("Co dalej", 5)],
             "titles": [("white_shout", "Trzy powody", 0, 0.1, 3.5), ("boring", "powód pierwszy", 1, 0.3, 4), ("boring", "powód drugi", 2, 0.3, 4), ("boring", "powód trzeci", 3, 0.3, 4), ("shout", "Spróbuj!", 4, 0.3, 4)], "graphics": [("number_1", 1, 0.2, 3, -0.4, -0.32, 0.12), ("number_2", 2, 0.2, 3, -0.4, -0.32, 0.12), ("number_3", 3, 0.2, 3, -0.4, -0.32, 0.12), ("progress", 0, 0, 0)]}],
    },
    "podroze": {
        "name": "Podróże i przyroda", "about": "Trasa rysowana na mapie, pinezki, kompas, stemple i kolory lasu, gór i wody.",
        "looks": [
            ("forest", "Las", lut(0.38, (0.012, 0.020, 0.014), (0.99, 0.985, 0.94), 0.94, (-0.010, 0.006, 0.002), (0.014, 0.010, -0.020), 0.55, 0.4), dict(vignette=0.14)),
            ("alpine", "Góry rano", lut(0.3, (0.014, 0.022, 0.034), (0.99, 0.995, 1), 0.96, (-0.010, 0.002, 0.020), (0.010, 0.004, -0.004), 0.4, 0.05), dict(bloom=0.10)),
            ("golden", "Złota godzina", lut(0.32, (0.024, 0.016, 0.014), (1, 0.965, 0.87), 1.06, (0.008, 0, 0.004), (0.034, 0.012, -0.036), 0.5, 0.3), dict(halation=0.18, bloom=0.20)),
            ("river", "Rzeka", lut(0.42, (0.008, 0.020, 0.026), (0.985, 0.995, 0.98), 1.02, (-0.014, 0.006, 0.014), (0.010, 0.006, -0.010), 0.4, 0.4), dict(vignette=0.10)),
        ],
        "fonts": [("AmaticSC-Bold", "Amatic SC", "handwritten"), ("Kalam-Bold", "Kalam Bold", "handwritten"), ("Oswald", "Oswald", "sans"), ("Staatliches-Regular", "Staatliches", "sans"), ("Pacifico-Regular", "Pacifico", "handwritten"), ("LeagueSpartan", "League Spartan", "sans"), ("SairaStencilOne-Regular", "Saira Stencil One", "sans")],
        "styles": [
            {"base": "morningVlog", "id": "trip", "name": "Dziennik z podróży", "summary": "Pismo odręczne i złote światło.", "look": "golden", "musicSound": "quiet_ukulele",
             "captionStyle": text("Kalam Bold", 0.058, y=0.77, outline=0.02, maxWordsPerCue=6), "titleStyle": text("Amatic SC", 0.17, y=0.32)},
            {"base": "cinematicEssay", "id": "expedition", "name": "Wyprawa", "summary": "Szerokie plany, surowe litery, kolor lasu.", "look": "forest", "musicSound": "calm_score",
             "captionStyle": text("Oswald", 0.054, y=0.80, weight=500, maxWordsPerCue=6), "titleStyle": text("Staatliches", 0.15, y=0.38, animation="trackingCollapse", tracking=0.05)},
        ],
        "titles": [
            ("place", "Nazwa miejsca", "Dolina o świcie", text("Staatliches", 0.14, y=0.38, animation="trackingCollapse", tracking=0.05)), ("day", "Dzień wyprawy", "Dzień 1", text("Amatic SC", 0.17, y=0.32)),
            ("height", "Wysokość", "1894 m n.p.m.", text("Oswald", 0.09, y=0.44, weight=600), 0, None, True), ("distance", "Odległość", "24 km", text("Saira Stencil One", 0.13, SAND, y=0.42), 0, None, True),
            ("tag", "Etykieta", "Obozowisko", text("Oswald", 0.052, y=0.70, weight=500, box=FOREST)), ("postcard", "Pocztówka", "Pozdrowienia z drogi", text("Pacifico", 0.12, y=0.36), -4),
            ("careful", "Cytat z drogi", "„Tylko ostrożnie.”", text("Kalam Bold", 0.085, y=0.26, outline=0.02)), ("time", "Godzina", "5:40", text("League Spartan", 0.12, SAND, y=0.20, weight=600))],
        "graphics": lambda: [("route", "Trasa", route(WHITE)), ("route_red", "Trasa czerwona", route(RECORD)), ("route_straight", "Trasa prosta", route(WHITE, ((40, 220), (340, 180), (660, 240), (960, 200)))), ("pin", "Pinezka", pin(RECORD)), ("pin_green", "Pinezka zielona", pin(FOREST)), ("compass", "Kompas", compass(WHITE, RECORD)), ("mountains", "Góry", mountains(FOREST, WHITE)), ("mountains_white", "Góry białe", mountains(WHITE, "#B9C7D4")),
            ("tree", "Świerk", tree(FOREST)), ("sun", "Słońce", sun("#FFC24B")), ("stamp_road", "Stempel: w drodze", stamp(RUST, "W DRODZE")), ("stamp_done", "Stempel: zdobyte", stamp("#F3EEDF", "ZDOBYTE")), ("photo", "Ramka zdjęcia", photo_frame()), ("tape", "Taśma klejąca", tape("#EADFB8")), ("map", "Kartka mapy", sheet("grid", SAND, FOREST)), ("arrow", "Strzałka", arrow(WHITE)), ("callout", "Wskaźnik", callout(WHITE)),
            ("progress", "Pasek postępu filmu", progress(None, SAND))],
        "effects": ["rain", "god_rays", "snow_soft"],
        "templates": [
            {"id": "one_day", "name": "Jeden dzień w drodze", "about": "Poranek, trasa, trzy miejsca i wieczór.", "styleID": "trip", "scenes": [("Poranek", 5), ("Droga", 7), ("Miejsce 1", 6), ("Miejsce 2", 6), ("Miejsce 3", 6), ("Wieczór", 7)],
             "titles": [("day", "Dzień 1", 0, 0.4, 4), ("distance", "24 km", 1, 1, 4), ("tag", "Miejsce 1", 2, 0.4, 4), ("tag", "Miejsce 2", 3, 0.4, 4), ("tag", "Miejsce 3", 4, 0.4, 4), ("postcard", "Do jutra", 5, 1, 5)], "graphics": [("route", 1, 0.5, 6, 0, -0.2, 0.42)]},
            {"id": "summit", "name": "Droga na szczyt", "about": "Zapowiedź, podejście, trudne miejsce, szczyt.", "styleID": "expedition", "scenes": [("Szczyt w oddali", 5), ("Podejście", 8), ("Trudne miejsce", 0), ("Szczyt", 9)],
             "titles": [("place", "Droga na szczyt", 0, 0.5, 4), ("careful", "„Tylko ostrożnie.”", 2, 1, 4), ("height", "1894 m n.p.m.", 3, 0.8, 5)], "graphics": [("compass", 0, 0.5, 4), ("stamp_done", 3, 4, 4)]}],
    },
}

FIRST_TEMPLATES = {
    "nauka": [{"id": "lesson", "name": "Lekcja w trzech krokach", "about": "Pytanie, trzy kroki, podsumowanie.", "styleID": "explain", "scenes": [("Pytanie", 7), ("Krok 1", 0), ("Krok 2", 0), ("Krok 3", 0), ("Podsumowanie", 10)],
               "titles": [("question", "Czy to ma sens?", 0, 0.4, 5), ("step", "Krok 1", 1, 0.3, 4), ("step", "Krok 2", 2, 0.3, 4), ("step", "Krok 3", 3, 0.3, 4), ("list", "Pierwsza rzecz\nDruga rzecz\nTrzecia rzecz", 4, 0.5, 8)], "graphics": [("number_1", 1, 0.2, 3, -0.2, -0.255, 0.12), ("number_2", 2, 0.2, 3, -0.2, -0.255, 0.12), ("number_3", 3, 0.2, 3, -0.2, -0.255, 0.12)]},
              {"id": "myth", "name": "Mit i prawda", "about": "Pionowy film: co się mówi, a jak jest.", "aspect": "reels", "styleID": "label", "scenes": [("Mit", 7), ("Dlaczego nie", 0), ("Prawda", 8)],
               "titles": [("headline", "Mit", 0, 0.2, 5), ("lime", "Prawda", 2, 0.2, 6)], "graphics": [("fine_cross", 0, 1, 4), ("fine_check", 2, 1, 4, 0.33, -0.225, 0.2)]}],
    "warsztat": [{"id": "build", "name": "Budowa krok po kroku", "about": "Gotowy projekt, części, etapy pracy, próba.", "styleID": "build", "scenes": [("Gotowy projekt", 5), ("Części na stole", 8), ("Etap 1", 0), ("Etap 2", 0), ("Etap 3", 0), ("Próba", 12)],
                  "titles": [("stencil", "Projekt", 0, 0.3, 4), ("part", "Części", 1, 0.5, 5), *[("part", f"Etap {i}", i + 1, 0.3, 3) for i in (1, 2, 3)], ("tilt", "Zrobione ręcznie", 5, 1, 5)], "graphics": [("gear", 0, 0.3, 4), ("number_1", 2, 0.2, 3, -0.13, 0.19, 0.1), ("number_2", 3, 0.2, 3, -0.13, 0.19, 0.1), ("number_3", 4, 0.2, 3, -0.13, 0.19, 0.1), ("stamp", 5, 5, 4)]},
                 {"id": "gear_test", "name": "Test sprzętu", "about": "Pierwsze wrażenie, wymiary, próba, ocena.", "styleID": "service", "scenes": [("Sprzęt z bliska", 6), ("Wymiary i szczegóły", 10), ("Próba w terenie", 0), ("Ocena", 12)],
                  "titles": [("ops", "Test sprzętu", 0, 0.3, 5), ("measure", "120 mm", 1, 1, 4), ("pointer", "Nazwa części", 1, 5.2, 4.5), ("orange", "Ocena", 3, 0.4, 6)], "graphics": [("ruler", 1, 1, 4), ("hazard", 2, 0, 3)]}],
    "swiatlo": [{"id": "reading", "name": "Czytanie z komentarzem", "about": "Tytuł, tekst, komentarz i zdanie na koniec.", "styleID": "reading", "scenes": [("Spokojne ujęcie", 7), ("Czytanie", 0), ("Komentarz", 0), ("Zakończenie", 9)],
                 "titles": [("inscription", "Tytuł", 0, 0.6, 5.5), ("wine", "Myśl na dziś", 2, 0.5, 6), ("signed", "Zdanie na koniec\nźródło", 3, 0.6, 7)], "graphics": [("divider", 0, 1.4, 4.7, 0, 0.13, 0.34), ("candle", 3, 0.5, 8)]},
                {"id": "wishes", "name": "Życzenia", "about": "Pionowy film z życzeniami od jednej osoby.", "aspect": "reels", "styleID": "talk", "scenes": [("Powitanie", 5), ("Życzenia", 0), ("Pożegnanie", 6)],
                 "titles": [("lower", "Imię i nazwisko\npozdrowienia z domu", 0, 0.6, 4), ("wish", "Wszystkiego dobrego", 2, 0.4, 5)], "graphics": [("star", 2, 0.4, 5)]}],
    "zima": [{"id": "winter_day", "name": "Zimowy dzień", "about": "Śnieg, dom, stół i życzenia.", "styleID": "winter_vlog", "scenes": [("Śnieg za oknem", 5), ("Przygotowania", 6), ("Przy stole", 6), ("Światła", 5), ("Życzenia", 8)],
              "titles": [("snow_note", "pierwszy śnieg", 0, 0.4, 4), ("swing", "Zapraszam do stołu", 2, 0.4, 5), ("merry", "Wesołych Świąt", 4, 0.8, 6)], "graphics": [("garland", 3, 0, 5), ("snowflake", 0, 0.3, 4)]},
             {"id": "greeting", "name": "Kartka z życzeniami", "about": "Krótki pionowy film ze złotym pismem.", "aspect": "reels", "styleID": "wishes", "scenes": [("Choinka albo świeca", 6), ("Osoba z życzeniami", 0), ("Ostatnie ujęcie", 6)],
              "titles": [("evening", "Wigilia", 0, 0.5, 5), ("merry", "Wesołych Świąt", 2, 0.4, 5)], "graphics": [("star", 0, 0.5, 5), ("divider", 2, 0.8, 5, 0, 0.17, 0.4)]}],
}


# MARK: Movement, place and search words by the name of a drawing

DRAWN = ("arrow", "arrow_left", "arrow_straight", "circle", "underline", "double_underline", "check", "cross")


def details(name: str) -> dict:
    def move(entrance, loop="none", exit="fade", length=0.5, strength=1) -> dict:
        return {"entrance": entrance, "loop": loop, "exit": exit, "length": length, "strength": strength}

    base = name.split("_")[1 if name.startswith("fine_") else 0]
    result: dict = {"animation": move("pop")}
    if name == "progress":
        return {"animation": move("none", "progress", "none"), "isWholeFilm": True, "scale": 1, "y": 0.565, "tags": ["postęp", "czas", "pasek", "linia"]}
    if name == "loading": result["animation"] = move("none", "progress")
    if name.startswith("fine_"):
        entrance = {"fine_arrow_left": "drawLeft", "fine_ring": "drawAround", "fine_check": "drawAround", "fine_cross": "drawAround", "fine_brace": "drawUp"}.get(name, "drawRight")
        result["animation"] = move(entrance, length=0.45)
    if name in DRAWN: result["animation"] = move("drawLeft" if name == "arrow_left" else "drawAround" if name == "circle" else "drawRight", "wiggle", strength=0.6)
    if name in ("arrow_red", "arrow_yellow"): result["animation"] = move("slideLeft", "pulse")
    if base in ("divider", "hazard", "ruler", "callout", "strip", "plate", "tape", "stripes", "branch"): result["animation"] = move("drawRight", length=0.6)
    if base == "route": result.update(animation=move("none", "progress", "fade"), scale=0.8)
    if base in ("gear", "vinyl", "sunburst", "snowflake", "rays"): result["animation"] = move("grow", "spin", "grow", strength={"vinyl": 1.6, "sunburst": 0.2, "rays": 0.2}.get(base, 0.6))
    if base == "garland": result.update(animation=move("drop", "sway", length=0.8, strength=0.15), scale=1, y=-0.33)
    if base in ("bauble", "note", "compass"): result["animation"] = move("drop", "sway", length=0.8)
    if base in ("star", "sun", "bubble", "ring", "microphone"): result["animation"] = move("pop", "pulse")
    if base in ("candle", "tree", "mountains", "arch", "book", "battery", "wave"): result["animation"] = move("drawUp" if base != "wave" else "drawRight", "none", length=0.8)
    if base in ("sheet", "sticky", "paper", "card", "photo", "map", "window", "cassette"): result["animation"] = move("slideUp", "none", "slideUp")
    if base in ("corners", "versus", "burst", "warning"): result["animation"] = move("pop", "heartbeat")
    if base == "on": result["animation"] = move("fade", "blink", strength=0.35)
    if base in ("spotlight", "film", "frame", "split"): result.update(animation=move("fade"), scale=1)
    if base in ("spotlight", "film", "frame", "split"): result["isFullscreen"] = True
    # What moves by itself is not turned, swung or beaten from outside as well, and what draws itself only fades in.
    if base in ("loading", "route", "gear", "vinyl", "snowflake", "garland", "bauble", "note", "compass", "star", "sun", "bubble", "microphone", "versus", "burst", "warning", "on"): result["animation"]["loop"] = "none"
    if base in ("ruler", "book", "pin", "stamp", "sticky", "quote", "versus", "compass", "cursor"): result["animation"] = move("fade", length=0.2)
    # Small drawings stand beside the speaker, not on the face.
    beside = {"number": (0.15, -0.36, -0.30), "check": (0.22, 0.32, -0.18), "cross": (0.22, 0.32, -0.18), "gear": (0.20, 0.35, 0.06), "star": (0.18, 0.36, -0.30), "snowflake": (0.18, 0.36, -0.30),
              "compass": (0.20, 0.36, -0.26), "candle": (0.13, -0.38, 0.05), "stamp": (0.28, 0.30, 0.10), "bauble": (0.14, 0.38, -0.28), "gift": (0.20, 0.35, 0.10), "sticky": (0.24, 0.33, -0.15)}
    if base in beside: result.update(zip(("scale", "x", "y"), beside[base]))
    if base == "cursor": result["animation"] = move("slideRight", "none", length=0.8)
    if base in ("stamp",): result["animation"] = move("grow", length=0.25)
    if base in ("garland", "bauble", "gift", "candle", "hazard", "fir", "vinyl", "cassette", "sunburst", "stripes", "mountains", "tree", "window", "tile", "sheet", "photo", "film", "battery", "toggle", "versus", "spotlight", "on", "map", "paper", "card"):
        result["isColorful"] = True
    words = {"arrow": "wskaż pokaż kierunek", "circle": "kółko zaznacz okrąg", "ring": "kółko zaznacz okrąg", "underline": "podkreśl linia", "double": "podkreśl linia", "check": "ptaszek tak ok zgoda", "cross": "krzyżyk nie błąd iks", "link": "połączenie schemat diagram", "brace": "nawias grupa razem", "marker": "podkreśl zaznacz tło", "strip": "etykieta tło", "plate": "etykieta tło podpis belka lower third",
             "bubble": "rozmowa czat komentarz", "corners": "celownik zaznacz szczegół", "sheet": "papier notatka zeszyt", "sticky": "papier notatka", "number": "cyfra krok etap punkt", "gear": "mechanizm ustawienia", "ruler": "miara długość linijka", "callout": "część opis szczegół", "warning": "uwaga wykrzyknik",
             "quote": "cytat zdanie", "divider": "ornament", "star": "błysk", "candle": "światło ogień", "book": "czytanie książka pismo", "arch": "okno ramka", "route": "mapa droga linia podróż", "pin": "mapa miejsce", "compass": "kierunek podróż", "vinyl": "muzyka jazz gramofon", "cassette": "muzyka taśma", "note": "muzyka jazz dźwięk",
             "wave": "muzyka głos podcast", "microphone": "podcast głos muzyka", "tile": "aplikacja ikona program", "window": "program komputer ekran", "cursor": "myszka klik", "versus": "porównanie kontra", "split": "porównanie podział", "burst": "gwiazdka promocja naklejka", "spotlight": "winieta przyciemnienie", "photo": "polaroid zdjęcie",
             "film": "kino klisza", "garland": "święta choinka światełka", "bauble": "święta choinka", "gift": "święta podarunek", "fir": "święta choinka", "snowflake": "śnieg zima święta", "stamp": "pieczątka", "on": "transmisja live"}.get(base)
    if words: result["tags"] = words.split()
    return result


def template(item: dict) -> dict:
    return {"id": item["id"], "name": item["name"], "about": item["about"], **({"aspect": item["aspect"]} if "aspect" in item else {}), "styleID": item["styleID"],
            "scenes": [{"hint": hint, "duration": seconds} for hint, seconds in item["scenes"]],
            "titles": [{"titleID": i, "text": t, "scene": s, "offset": o, "duration": d} for i, t, s, o, d in item["titles"]],
            "graphics": [{"graphicID": i, "scene": s, "offset": o, "duration": d, **({"x": place[0], "y": place[1], "scale": place[2]} if place else {}), **({"isBesideTitle": True} if place and i.startswith("number") else {})} for i, s, o, d, *place in item["graphics"]]}
