"""Retro and music: players, instruments, stage, film and paper of the seventies, each with its own movement."""
import random

from .kit import *

GRAPHICS, graphic = catalogue()

WHITE, BLACK, STEEL, RED = "#F7F7F5", "#1A1614", "#2A3138", "#FF3B30"
MUSTARD, RUST, TEAL, SAND, PAPER = "#E0A526", "#C8502B", "#2F7F7A", "#E9D9B8", "#F4EAD2"
WOOD, BARK, OCHRE = "#8A4F2A", "#5B3D26", "#B57F17"
STILL = {"entrance": "fade", "loop": "none", "exit": "fade", "length": 0.4, "strength": 1}


# MARK: Shared pieces

def polar(x, y, r, degrees): return x + r * cos(degrees * pi / 180), y + r * sin(degrees * pi / 180)
def dark(shape, strength=.18): return shape.replace('fill="none"', f'fill="#000" fill-opacity="{strength}"')
def light(shape, strength=.3): return shape.replace('fill="none"', f'fill="#FFF" fill-opacity="{strength}"')
def beat(t, n=2, p=0.0, sharp=3): return (.5 + .5 * cos(2 * pi * (n * t - p))) ** sharp
def bump(t, a, b): return sin(pi * seg(t, a, b)) ** 2


def ramp(shape, x1, y1, x2, y2, *stops) -> str:
    """A shape (drawn with fill="@") filled with a straight ramp of (place, colour, opacity)."""
    ramp.number = getattr(ramp, "number", 0) + 1
    name = f"r{ramp.number}"
    return (f'<linearGradient id="{name}" gradientUnits="userSpaceOnUse" x1="{x1:.1f}" y1="{y1:.1f}" x2="{x2:.1f}" y2="{y2:.1f}">' + "".join(f'<stop offset="{o}" stop-color="{c}" stop-opacity="{a:.3f}"/>' for o, c, a in stops)
            + "</linearGradient>" + shape.replace('"@"', f'"url(#{name})"'))


def sector(x, y, r, a, b, fill, **more) -> str:
    if b - a >= 359.9: return circle(x, y, r, fill, **more)
    (x1, y1), (x2, y2) = polar(x, y, r, a), polar(x, y, r, b)
    return path(f"M{x:.1f} {y:.1f}L{x1:.1f} {y1:.1f}A{r} {r} 0 {int(b - a > 180)} 1 {x2:.1f} {y2:.1f}Z", fill, **more)


def ringlet(x, y, a, b, fill) -> str:
    """Flat ring between radius a and b."""
    return circle(x, y, (a + b) / 2, None, fill, b - a)


def eighth(x, y, size, color, turn=0.0, opacity=1.0) -> str:
    """Eighth note; x, y = middle of the head."""
    return group(ellipse(0, 0, 25, 18, color, transform="rotate(-20)") + path("M15 -6V-92H25C28 -66 56 -62 48 -26C44 -44 34 -48 26 -50V-6Z", color), x, y, turn, (0, 0), size, opacity)


def record(x, y, r, label, turn, rim="#17130F") -> str:
    grooves = "".join(circle(x, y, r * k, None, "#FFFFFF", 3, stroke_opacity=o) for k, o in ((.9, .16), (.78, .28), (.66, .16), (.54, .28)))
    shine = light(path(f"M{x} {y}L{polar(x, y, r, -66)[0]:.1f} {polar(x, y, r, -66)[1]:.1f}A{r} {r} 0 0 1 {polar(x, y, r, -34)[0]:.1f} {polar(x, y, r, -34)[1]:.1f}Z") + path(f"M{x} {y}L{polar(x, y, r, 114)[0]:.1f} {polar(x, y, r, 114)[1]:.1f}A{r} {r} 0 0 1 {polar(x, y, r, 146)[0]:.1f} {polar(x, y, r, 146)[1]:.1f}Z"), .12)
    mark = group(path(f"M{x - r * .2:.1f} {y - r * .17:.1f}A{r * .26:.1f} {r * .26:.1f} 0 0 1 {x + r * .2:.1f} {y - r * .17:.1f}", None, PAPER, r * .07) + circle(x, y + r * .2, r * .045, PAPER), turn=turn, about=(x, y))
    return circle(x, y, r, rim) + grooves + shine + circle(x, y, r * .36, label) + mark + circle(x, y, r * .05, PAPER)


# MARK: Players

@graphic("turntable", "Gramofon", "music", "once", 2.4, ways=("Włącza się", "Zatrzymuje się"), tags="gramofon płyta winyl igła muzyka", scale=.28, x=.3)
def turntable(t):
    swing = 41 * (antic(t / 1.4) + inout(seg(t, .08, .38)))
    lift = 1 + .07 * (1 - inout(seg(t, .38, .5))) * inout(seg(t, 0, .08))
    turn = 210 * seg(t, .5, 1) ** 1.6
    px, py = 540, 118
    arm = line(px, py - 62, px, py + 190, STEEL, 26) + line(px, py - 40, px, py + 190, PAPER, 13) + rect(px - 26, py - 86, 52, 46, 10, STEEL) + group(rect(px - 19, py + 184, 38, 66, 9, MUSTARD) + rect(px - 7, py + 244, 14, 14, 4, BLACK), turn=20, about=(px, py + 184))
    lamp = mix("#6B2A17", "#FFE08A", seg(t, .02, .1))
    return svg(640, 500, rect(24, 26, 592, 448, 28, WOOD) + rect(44, 46, 552, 384, 16, SAND) + dark(rect(24, 446, 592, 28, 14))
               + circle(248, 238, 186, STEEL) + "".join(circle(*polar(248, 238, 179, i * 15 + turn), 4, PAPER) for i in range(24)) + record(248, 238, 168, RUST, turn)
               + circle(px, py, 54, STEEL) + dark(circle(px + 8, py + 10, 26)) + group(arm, turn=swing, about=(px, py), scale=lift) + circle(px, py, 21, PAPER)
               + circle(566, 390, 17, lamp) + rect(446, 376, 82, 28, 14, STEEL) + rect(lerp(450, 498, inout(seg(t, 0, .1))), 379, 26, 22, 11, MUSTARD))


@graphic("reel_recorder", "Magnetofon szpulowy", "music", "whole", rest=.35, ways=("Nagrywa", "Przewija wstecz"), tags="magnetofon szpula taśma nagranie dźwięk", scale=.26, x=.3)
def reel_recorder(t):
    full, small = 104, 50
    left, right = (full ** 2 - (full ** 2 - small ** 2) * t) ** .5, (small ** 2 + (full ** 2 - small ** 2) * t) ** .5
    def reel(x, pack, turn):
        flange = ringlet(x, 164, 104, 124, PAPER) + group("".join(path(f"M{x - 17} 164L{x - 30} 56H{x + 30}L{x + 17} 164Z", PAPER, transform=f"rotate({i * 120} {x} 164)") for i in range(3)), turn=turn, about=(x, 164))
        return circle(x, 164, 124, "#7A3218") + circle(x, 164, pack, "#2B1A12") + flange + circle(x, 164, 38, PAPER) + circle(x, 164, 22, RUST) + group(rect(x - 5, 136, 10, 18, 3, PAPER), turn=turn, about=(x, 164))
    tape = path(f"M{164 - left:.1f} 164L104 356Q110 372 130 372H470Q490 372 496 356L{436 + right:.1f} 164", None, "#2B1A12", 10)
    level = .55 + .3 * sin(31 * t) * sin(13 * t)
    lights = "".join(rect(64 + i * 26, 446, 18, 44, 5, (MUSTARD if i < 5 else RED) if i < level * 8 else "#4A5058") for i in range(7))
    keys = "".join(rect(286 + i * 66, 440, 54, 56, 10, RED if i == 0 else PAPER) + dark(rect(286 + i * 66, 482, 54, 14, 7)) for i in range(4))
    return svg(600, 550, rect(24, 24, 552, 502, 30, WOOD) + rect(42, 24, 516, 486, 24, RUST) + rect(42, 412, 516, 100, 20, STEEL) + tape + reel(164, left, -620 * t ** 1.15) + reel(436, right, -620 * (1 - (1 - t) ** 1.15))
               + rect(222, 326, 156, 76, 14, STEEL) + "".join(rect(240 + i * 42, 340, 30, 40, 6, PAPER if i != 1 else MUSTARD) for i in range(3)) + circle(118, 368, 17, PAPER) + circle(482, 368, 17, PAPER) + lights + keys)


@graphic("boombox", "Radiomagnetofon", "music", "loop", rest=0, tags="radiomagnetofon głośniki muzyka kaseta impreza", scale=.3, x=.28)
def boombox(t):
    def speaker(x, p):
        k = 1 + .18 * beat(t, 4, p)
        return circle(x, 314, 122, PAPER) + circle(x, 314, 106, BLACK) + group(circle(x, 314, 84, STEEL) + circle(x, 314, 60, None, "#59636D", 10) + circle(x, 314, 34, RUST) + light(circle(x - 9, 304, 10)), about=(x, 314), scale=k)
    def hub(x): return circle(x, 338, 24, PAPER) + group("".join(rect(x - 4, 316, 8, 14, 2, BLACK, transform=f"rotate({i * 60} {x} 338)") for i in range(6)), turn=120 * t, about=(x, 338))
    lit = 3 + 5 * beat(t, 4, 0, 1.5) * (.75 + .25 * cos(2 * pi * t))
    lights = "".join(rect(304 + i * 25, 214, 17, 34, 5, (MUSTARD if i < 5 else RED) if i < lit else "#4A3A1C") for i in range(8))
    keys = "".join(rect(306 + i * 50, 104 + (8 if i == 1 else 0), 40, 40, 8, RED if i == 0 else PAPER) for i in range(4))
    return svg(800, 480, path("M108 150V66Q108 44 130 44H670Q692 44 692 66V150", None, STEEL, 28) + path("M108 150V66Q108 44 130 44H670Q692 44 692 66V150", None, "#59636D", 10) + keys + rect(24, 126, 752, 330, 34, MUSTARD) + dark(path("M24 420H776V422A34 34 0 0 1 742 456H58A34 34 0 0 1 24 422Z"))
               + speaker(164, 0) + speaker(636, 0) + rect(290, 146, 220, 50, 10, PAPER) + "".join(line(312 + i * 25, 160, 312 + i * 25, 174 if i % 2 else 182, BLACK, 5) for i in range(8)) + rect(404, 150, 9, 42, 4, RED)
               + rect(290, 206, 220, 50, 10, BLACK) + lights + rect(290, 270, 220, 160, 14, STEEL) + rect(308, 288, 184, 100, 12, RUST) + rect(334, 306, 132, 64, 32, BLACK) + hub(368) + hub(432) + rect(360, 402, 80, 14, 7, PAPER))


@graphic("pocket_player", "Przenośny odtwarzacz", "music", "loop", rest=.4, tags="odtwarzacz kaseta słuchawki muzyka przenośny", scale=.24, x=.32)
def pocket_player(t):
    press = seg(t, .02, .1) * (1 - seg(t, .9, .98))
    turn = 360 * inout(seg(t, .1, .9))
    def hub(x): return circle(x, 338, 27, PAPER) + group("".join(rect(x - 5, 313, 10, 15, 3, BLACK, transform=f"rotate({i * 60} {x} 338)") for i in range(6)), turn=turn, about=(x, 338))
    def pad(x, side): return rect(x - 13, 176, 26, 74, 12, SAND) + rect(x - 24 + side * 15, 196, 48, 96, 24, RUST) + dark(rect(x - 24 + side * 15, 250, 48, 42, 20))
    cable = path("M462 290V420Q462 508 384 508", None, BLACK, 20) + path("M462 290V420Q462 508 384 508", None, SAND, 10)
    return svg(500, 560, path("M58 220V206A192 176 0 0 1 442 206V220", None, SAND, 18) + path("M96 128A170 150 0 0 1 404 128", None, RUST, 30) + cable
               + rect(166, 164 + 16 * press, 48, 40, 8, MUSTARD) + rect(226, 164, 48, 40, 8, PAPER) + rect(286, 164, 48, 40, 8, PAPER)
               + rect(126, 188, 248, 346, 28, TEAL) + dark(path("M126 494H374V506A28 28 0 0 1 346 534H154A28 28 0 0 1 126 506Z")) + rect(150, 214, 200, 30, 8, PAPER)
               + rect(150, 262, 200, 152, 16, STEEL) + rect(166, 278, 168, 120, 10, MUSTARD) + rect(180, 304, 140, 68, 34, BLACK) + hub(215) + hub(285)
               + rect(150, 434, 200, 12, 6, PAPER) + rect(150, 456, 200, 12, 6, MUSTARD) + rect(150, 478, 200, 12, 6, RUST) + pad(58, 1) + pad(442, -1))


@graphic("radio_tuning", "Stare radio", "music", "backForth", 2, rest=.6, tags="radio strojenie stacja fale audycja", scale=.28, x=.3)
def radio_tuning(t):
    p = inout(t)
    x = lerp(386, 606, p)
    warm = .45 + .55 * abs(cos(2.5 * pi * p))
    grille = clip(rect(68, 88, 262, 284, 90, "#000"), rect(68, 88, 262, 284, 0, SAND) + "".join(rect(68, 96 + i * 34, 262, 16, 0, BARK) for i in range(9)))
    ticks = "".join(line(388 + i * 24, 118, 388 + i * 24, 146 if i % 3 else 160, BARK, 6) for i in range(10)) + rect(380, 176, 232, 10, 5, RUST)
    def knob(cx, turn): return circle(cx, 314, 54, BARK) + circle(cx, 314, 40, MUSTARD) + group(rect(cx - 6, 276, 12, 32, 6, BARK), turn=turn, about=(cx, 314))
    return svg(700, 470, rect(96, 412, 70, 34, 10, BARK) + rect(534, 412, 70, 34, 10, BARK) + rect(24, 36, 652, 390, 76, WOOD) + light(path("M100 50H600Q650 54 660 100Q640 74 596 72H104Q60 74 40 100Q50 54 100 50Z"), .22) + dark(path("M24 350V350A76 76 0 0 0 100 426H600A76 76 0 0 0 676 350V332A76 76 0 0 1 600 400H100A76 76 0 0 1 24 332Z"))
               + rect(54, 74, 290, 312, 100, BARK) + grille + rect(362, 84, 268, 132, 22, BARK) + rect(374, 96, 244, 108, 14, mix("#C9A25A", "#FFE9A8", warm)) + ticks + rect(x - 5, 100, 10, 100, 5, RED) + knob(430, -120 + 240 * p) + knob(564, 40))


@graphic("jukebox", "Szafa grająca", "music", "loop", rest=.45, tags="szafa grająca muzyka bar płyty światła", scale=.24, x=.32)
def jukebox(t):
    rise = inout(seg(t, .04, .3)) * (1 - inout(seg(t, .74, .98)))
    colors = (MUSTARD, RUST, TEAL)
    route = []
    for i in range(21):
        if i < 6: route.append((62, 556 - i * 56, 0))
        elif i < 15: a = 180 + (i - 5.5) * 20; route.append((*polar(240, 230, 178, a), a + 180 if a < 270 else a))
        else: route.append((418, 276 + (i - 15) * 56, 0))
    tube = path("M62 576V230A178 178 0 0 1 418 230V576", None, BARK, 64) + path("M62 576V230A178 178 0 0 1 418 230V576", None, "#4A1E10", 40)
    cells = ""
    for i, (x, y, a) in enumerate(route):
        glowing = .5 + .5 * cos(2 * pi * (i / 7 - 2 * t))
        c = colors[i % 3]
        cells += rect(x - 14, y - 23, 28, 46, 13, mix(mix(c, "#2B120A", .55), mix(c, "#FFFFFF", .45), glowing ** 1.6), transform=f"rotate({a:.1f} {x:.1f} {y:.1f})")
    window = clip(path("M112 336V230A128 128 0 0 1 368 230V336Z", "#000"), rect(100, 90, 280, 260, 0, "#3B1A10") + glow(240, 250, 190, "#FFC24B", .75) + record(240, 400 - 172 * rise, 88, MUSTARD, 720 * seg(t, .2, .84)) + rect(100, 306, 280, 40, 0, PAPER) + "".join(rect(120 + i * 62, 316, 50, 12, 4, RUST if i % 2 else TEAL) for i in range(4)))
    grille = "".join(rect(132 + i * 36, 420, 18, 130, 9, MUSTARD) for i in range(7))
    return svg(480, 640, rect(58, 580, 80, 40, 10, BLACK) + rect(342, 580, 80, 40, 10, BLACK) + path("M30 596V230A210 210 0 0 1 450 230V596Z", RUST) + tube + cells + path("M96 596V230A144 144 0 0 1 384 230V596Z", WOOD) + window
               + rect(96, 346, 288, 48, 0, STEEL) + "".join(circle(130 + i * 32, 370, 11, PAPER if i != 3 else RED) for i in range(6)) + rect(326, 356, 40, 28, 6, MUSTARD) + rect(112, 408, 256, 154, 18, "#3B1A10") + grille + rect(24, 572, 432, 36, 14, BARK))


@graphic("vu_meter", "Wskazówka poziomu", "music", "loop", rest=.08, tags="wskaźnik poziom dźwięk wskazówka wzmacniacz", scale=.24, x=.32)
def vu_meter(t):
    level = clamp(.56 + .3 * wave(t, 2, -.1) + .2 * wave(t, 3, .15) + .1 * wave(t, 5), .06, .97)
    a = lerp(-46, 46, level)
    def tick(p, r1, r2, c, w): return line(*polar(300, 380, r1, p - 90), *polar(300, 380, r2, p - 90), c, w)
    def arc(p, q, c): return path("M%.1f %.1fA250 250 0 0 1 %.1f %.1f" % (*polar(300, 380, 250, p - 90), *polar(300, 380, 250, q - 90)), None, c, 16, stroke_linejoin="miter")
    scale = arc(-46, 20, BLACK) + arc(23, 46, RED) + "".join(tick(-46 + i * 11.5, 264, 300 if i % 2 == 0 else 286, BLACK if i < 6 else RED, 10) for i in range(9))
    peak = seg(level, .72, .8)
    return svg(600, 440, rect(24, 24, 552, 392, 34, STEEL) + rect(48, 48, 504, 300, 16, "#F6E6BC") + dark(path("M48 64A16 16 0 0 1 64 48H536A16 16 0 0 1 552 64V68H48Z"), .14)
               + clip(rect(48, 48, 504, 300, 16, "#000"), scale + group(path("M294 380L297 118H303L306 380Z", BLACK, BLACK, 4), turn=a, about=(300, 380))) + path("M48 348H552V318H400Q376 318 366 300Q300 236 234 300Q224 318 200 318H48Z", STEEL) + circle(300, 340, 26, "#59636D") + rect(286, 335, 28, 10, 5, BLACK)
               + circle(96, 366, 20, mix("#5A1F1A", "#FF5A4A", peak)) + rect(440, 356, 96, 20, 10, MUSTARD))


@graphic("equalizer_bars", "Słupki dźwięku", "music", "loop", rest=.1, tags="korektor słupki muzyka dźwięk rytm", scale=.26, x=.3)
def equalizer_bars(t):
    body = rect(20, 20, 640, 420, 30, STEEL)
    noise = random.Random(12)
    for i in range(8):
        n, p, q = (2, 3, 4)[i % 3], noise.random(), noise.random()
        value = clamp(.55 + .1 * sin(i * 1.3) + .3 * wave(t, n, p) + .16 * wave(t, n + 3, q), .08, 1) * 8
        for k in range(8):
            lit = clamp(value - k)
            color = mix(MUSTARD, RED, clamp((k - 2) / 5))
            body += rect(54 + i * 73, 378 - k * 43, 58, 30, 7, mix("#434C55", color, 1 if lit > .4 else 0))
    return svg(680, 460, body)


@graphic("metronome", "Metronom", "music", "loop", rest=.2, tags="metronom rytm tempo takt ćwiczenie", scale=.24, x=.32)
def metronome(t):
    a = 25 * wave(t, 1)
    rod = line(220, 440, 220, 62, "#77828C", 12) + path("M186 168H254L244 232H196Z", MUSTARD) + dark(path("M220 168H254L244 232H220Z"))
    ticks = "".join(line(220 - (30 if i % 2 else 44), 190 + i * 36, 220 + (30 if i % 2 else 44), 190 + i * 36, BARK, 8) for i in range(7))
    return svg(440, 580, rect(60, 526, 60, 30, 10, BLACK) + rect(320, 526, 60, 30, 10, BLACK) + path("M160 92Q164 76 180 76H260Q276 76 280 92L384 520H56Z", WOOD, WOOD, 20) + dark(path("M262 72H270Q284 74 288 90L394 520V530H330Z"))
               + path("M176 130H264L312 452H128Z", SAND, SAND, 16) + ticks + group(rod, turn=a, about=(220, 440)) + rect(40, 440, 360, 96, 16, BARK) + rect(40, 440, 360, 20, 10, WOOD) + circle(220, 492, 22, MUSTARD) + rect(214, 476, 12, 32, 5, BARK))


# MARK: Instruments and stage

@graphic("electric_guitar", "Gitara elektryczna", "music", "loop", rest=.1, tags="gitara rock koncert struny muzyka", scale=.3, x=.3)
def electric_guitar(t):
    outline = "M44 4C38 -62 66 -120 130 -122C176 -123 196 -92 226 -92C252 -92 268 -128 306 -142C334 -151 350 -130 336 -108C318 -82 304 -62 304 -34V34C304 56 312 68 324 88C336 110 318 128 292 118C262 107 252 92 226 94C196 96 178 126 130 126C70 126 48 72 44 4Z"
    body = path(outline, RUST) + clip(path(outline, "#000"), dark(path("M30 60C110 120 240 40 340 70V150H30Z")))
    guard = path("M160 -44C196 -70 236 -58 268 -84C290 -100 300 -92 292 -78C280 -58 282 -34 282 -20V52C262 64 232 58 214 70C196 82 176 78 170 60Z", PAPER)
    neck = rect(280, -23, 330, 46, 6, BARK) + "".join(rect(314 + i * (34 - i * 1.4), -23, 7, 46, 0, SAND) for i in range(10)) + "".join(circle(337 + i * 60, 0, 6, PAPER) for i in range(4))
    head = path("M604 -26L650 -46Q716 -62 728 -36Q732 -18 706 -10L700 20Q690 38 660 34L604 24Z", MUSTARD) + "".join(circle(640 + i * 28, -56 - i * 2, 11, STEEL) + rect(636 + i * 28, -52, 8, 20, 0, STEEL) for i in range(3))
    parts = rect(196, -34, 22, 68, 9, BLACK) + rect(246, -34, 22, 68, 9, BLACK) + rect(104, -36, 26, 72, 8, STEEL) + circle(178, 92, 13, MUSTARD) + circle(214, 78, 12, MUSTARD)
    strings = ""
    for i, y in enumerate((-20, -7, 7, 20)):
        swing = 9 * sin(2 * pi * (6 + i % 2) * t + i) * (.55 + .45 * cos(4 * pi * t))
        strings += path(f"M117 {y}Q370 {y + 2 * swing:.1f} 622 {y * .8:.1f}", None, WHITE, 5)
    sparks = ""
    for i, (x, y, a) in enumerate(((140, -150, -100), (64, -124, -120), (226, -126, -70), (236, 122, 80), (140, 128, 100))):
        p = (2 * t + (i % 2) * .5) % 1
        sparks += group(path("M0 -9L22 9 44 -9 66 9", None, MUSTARD, 13), *polar(x, y, 22 * out(p), a), a, opacity=sin(pi * p) ** .6)
    return svg(720, 500, group(body + guard + neck + head + parts + strings + sparks, 66, 350, -25, scale=.88))


@graphic("drum_kit", "Perkusja", "music", "loop", rest=.22, tags="perkusja bębny rytm pałeczki koncert", scale=.3, x=.28)
def drum_kit(t):
    hit = lambda a: exp(-14 * ((t - a) % .5)) * min(1, ((t - a) % .5) * 60)
    snare, cymbal = hit(.0), hit(.25)
    kick = 1 + .035 * hit(.0)
    def drum(x, y, w, h, c): return rect(x, y, w, h, 12, c) + dark(rect(x + w * .72, y, w * .28, h, 12)) + "".join(rect(x + w * k - 5, y + 20, 10, h - 40, 5, PAPER) for k in (.2, .5, .8)) + rect(x - 8, y - 6, w + 16, 20, 10, SAND) + rect(x - 8, y + h - 12, w + 16, 20, 10, SAND)
    def stick(p, a, side):
        down = cos(2 * pi * (2 * t - 2 * a))
        return group(line(0, 0, side * 168, 0, SAND, 15) + circle(side * 172, 0, 12, SAND) + line(0, 0, side * 40, 0, WOOD, 17), *p, side * (24 - 30 * (.5 + .5 * down)))
    metal = "#77828C"
    stands = line(606, 160, 606, 480, metal, 14) + line(606, 420, 556, 508, metal, 14) + line(606, 420, 656, 508, metal, 14) + line(124, 372, 124, 470, metal, 14) + line(124, 440, 72, 508, metal, 14) + line(124, 440, 176, 508, metal, 14)
    plate = group(path("M500 158Q560 150 582 134H630Q652 150 712 158Q606 178 500 158Z", MUSTARD, MUSTARD, 10) + light(path("M524 156Q572 150 592 140H606Q590 152 560 162Z"), .35) + circle(606, 126, 10, STEEL), turn=-5 + 13 * cymbal * cos(2 * pi * 8 * (t % .5)), about=(606, 150))
    bass = ringlet(352, 346, 136, 164, RUST) + circle(352, 346, 138, PAPER) + group(circle(352, 346, 92, None, SAND, 12) + circle(352, 346, 46, MUSTARD), about=(352, 346), scale=kick) + "".join(rect(342, 172, 20, 40, 6, STEEL, transform=f"rotate({22.5 + i * 45} 352 346)") for i in range(8))
    ripple = path(f"M64 288Q124 {288 + 22 * snare:.1f} 184 288", None, WHITE, 10)
    return svg(740, 530, stands + line(306, 470, 270, 508, metal, 16) + line(398, 470, 434, 508, metal, 16) + drum(250, 98, 204, 96, RUST) + bass + drum(48, 294, 152, 86, TEAL) + ripple + plate + stick((292, 214), 0, -1) + stick((430, 62), .25, 1))


@graphic("trumpet_play", "Trąbka", "music", "loop", rest=.3, tags="trąbka jazz orkiestra melodia instrument", scale=.28, x=.3)
def trumpet_play(t):
    def pipe(d): return path(d, None, OCHRE, 28) + path(d, None, MUSTARD, 18)
    valves = ""
    for i in range(3):
        x, down = 286 + i * 58, 26 * bump(t, .02 + i * .31, .34 + i * .31)
        valves += rect(x - 7, 118 + down, 14, 60, 0, SAND) + rect(x - 20, 106 + down, 40, 18, 9, RUST) + rect(x - 22, 166, 44, 158, 12, MUSTARD) + dark(rect(x + 6, 166, 16, 158, 8)) + rect(x - 26, 166, 52, 16, 8, OCHRE) + rect(x - 26, 308, 52, 20, 10, OCHRE)
    bell = path("M470 202C560 202 610 180 654 122V322C610 262 560 238 470 238Z", MUSTARD) + dark(path("M470 226C570 226 612 246 654 304V322C610 262 560 238 470 238Z")) + ellipse(654, 222, 20, 106, OCHRE) + ellipse(657, 222, 9, 88, BARK)
    notes = ""
    for i, (y, c) in enumerate(((-70, RUST), (5, PAPER), (62, TEAL))):
        p = (t - i / 3) % 1
        notes += eighth(622 + 128 * p, 240 + y * 1.7 * p + 10, .5 + .5 * out(p), c, 10 * sin(2 * pi * p), min(1, p * 8) * min(1, (1 - p) * 4))
    return svg(800, 420, group(pipe("M96 220H500") + pipe("M250 292H214Q160 292 160 256Q160 220 214 220") + pipe("M260 292H470Q528 292 528 256Q528 220 480 220") + valves + bell + path("M30 196Q44 214 72 212H104V230H72Q44 228 30 246Z", SAND, SAND, 8) + path("M430 330Q452 352 470 330V312", None, OCHRE, 12), about=(20, 230), scale=.88) + back_plate(notes, 10))


@graphic("piano_keys", "Klawisze pianina", "music", "loop", rest=.44, tags="pianino fortepian klawisze melodia muzyka", scale=.28, x=.3)
def piano_keys(t):
    def at(u, v): return 390 + (u - 3.5) * lerp(86, 100, v), lerp(96, 336, v)
    def key(i, down): return bump(t, .02 + i * .12, .02 + i * .12 + .22) * down
    body = rect(22, 24, 736, 74, 18, RUST) + rect(66, 84, 648, 18, 0, "#6B1F14")
    fronts = ""
    for i in range(7):
        d = key(i, 1)
        a, b, c, e = at(i + .03, 0), at(i + .97, 0), at(i + .97, 1), at(i + .03, 1)
        drop = 20 * d
        color = mix(PAPER, MUSTARD, d)
        fronts += poly([a, b, (c[0], c[1] + drop), (e[0], e[1] + drop)], color) + rect(e[0], e[1] + drop, c[0] - e[0], 40 - drop * .6, 5, mix("#CDBE9A", OCHRE, d))
    blacks = ""
    for i in (1, 2, 4, 5, 6):
        (x1, y1), (x2, y2) = at(i - .29, 0), at(i + .29, 0)
        (x3, y3), (x4, y4) = at(i + .29, .6), at(i - .29, .6)
        blacks += poly([(x1, y1), (x2, y2), (x3, y3 + 14), (x4, y4 + 14)], BLACK, BLACK, 6) + poly([(x1 + 9, y1), (x2 - 9, y2), (x3 - 11, y3 - 12), (x4 + 11, y4 - 12)], "#4A4644")
    cheeks = path("M22 60H88L38 396H22Q16 396 16 388Z", RUST) + path("M758 60H692L742 396H758Q764 396 764 388Z", RUST) + dark(path("M758 60H728L754 396H758Q764 396 764 388Z"))
    return svg(780, 420, path("M80 90H700L748 396H32Z", "#2B1A12") + fronts + blacks + body + cheeks + rect(22, 24, 736, 26, 13, "#D9694A"))


@graphic("disco_ball", "Kula dyskotekowa", "music", "loop", rest=.2, tags="dyskoteka kula taniec impreza światła", scale=.26, x=.3)
def disco_ball(t):
    spots = ""
    for i, (y, c, size) in enumerate(((70, MUSTARD, 26), (150, RUST, 20), (232, TEAL, 24), (330, MUSTARD, 22), (420, RUST, 26), (486, TEAL, 20))):
        for k in range(3):
            p = ((k + i * .37) / 3 + t / 3) % 1
            spots += ellipse(30 + 640 * p, y + 24 * sin(pi * p), size * (.55 + .45 * abs(cos(pi * p))), size * .72, c, opacity=f"{min(1, 5 * p, 5 * (1 - p)):.3f}")
    cells, rows, columns = "", 9, 24
    noise = random.Random(4)
    tone = [[noise.choice((0, .25, .5, .8, 1)) for _ in range(4)] for _ in range(rows)]
    for r in range(rows):
        a, b = -90 + r * 180 / rows, -90 + (r + 1) * 180 / rows
        ya, yb, ra, rb = 184 * sin(a * pi / 180), 184 * sin(b * pi / 180), 184 * cos(a * pi / 180), 184 * cos(b * pi / 180)
        for k in range(-1, columns // 2 + 4):
            l1 = -90 + (k + 4 * t - 3.5) * 360 / columns; l2 = l1 + 360 / columns
            if l2 <= -90 or l1 >= 90: continue
            s1, s2 = sin(max(l1, -90) * pi / 180), sin(min(l2, 90) * pi / 180)
            middle = (l1 + l2) / 2
            lamp = clamp(.62 + .5 * cos((middle + 38) * pi / 180) * cos((a + 40) * pi / 180) - .32)
            value = tone[r][k % 4]
            color = mix(mix("#5B4A2E", SAND, lamp), WHITE if value > .7 else MUSTARD, value * .7 * (.4 + .6 * lamp))
            cells += poly([(350 + ra * s1, 306 + ya), (350 + ra * s2, 306 + ya), (350 + rb * s2, 306 + yb), (350 + rb * s1, 306 + yb)], color, "#2B2118", 4)
    spark = beat(t, 2)
    star = group(path("M0 -46Q5 -5 46 0Q5 5 0 46Q-5 5 -46 0Q-5 -5 0 -46Z", WHITE), 276, 226, 0, scale=.5 + .7 * spark)
    return svg(700, 530, spots + line(350, 0, 350, 96, "#77828C", 10) + rect(324, 88, 52, 40, 10, STEEL) + circle(350, 306, 188, "#2B2118") + clip(circle(350, 306, 184, "#000"), cells) + star)


@graphic("stage_lights", "Reflektory sceny", "music", "backForth", 2, rest=.75, tags="scena reflektory koncert światło występ", scale=.8, animation=STILL)
def stage_lights(t):
    p = inout(t)
    def lamp(x, a, color):
        beam = ramp(path("M-34 66L-104 420H104L34 66Z", "@"), 0, 60, 0, 380, (0, color, .85), (.55, color, .42), (1, color, 0))
        head = path("M-34 -30Q0 -56 34 -30L44 62H-44Z", STEEL, STEEL, 8) + dark(path("M8 -46Q26 -40 34 -30L44 62H14Z")) + rect(-52, 56, 104, 20, 10, "#59636D") + ellipse(0, 78, 40, 9, "#FFF3C9") + "".join(rect(-24, -14 + i * 18, 48, 7, 3, "#59636D") for i in range(3))
        return group(beam, x, 92, a), path(f"M{x - 60} 92V40H{x + 60}V92", None, "#77828C", 12) + group(head, x, 92, a) + circle(x - 58, 92, 12, MUSTARD) + circle(x + 58, 92, 12, MUSTARD)
    left, right = lamp(190, lerp(9, -46, p), MUSTARD), lamp(610, lerp(-9, 46, p), "#F0603A")
    truss = rect(20, 14, 760, 12, 6, "#77828C") + rect(20, 44, 760, 12, 6, "#77828C") + path("M30 50" + "".join(f"L{30 + 37 * (i + 1)} {20 if i % 2 == 0 else 50}" for i in range(20)), None, "#77828C", 8)
    return svg(800, 480, left[0] + right[0] + truss + left[1] + right[1])


@graphic("tv_old", "Stary telewizor", "screens", "once", 2, ways=("Włącza się", "Gubi obraz"), tags="telewizor ekran szum ramka program", scale=.75)
def tv_old(t):
    screen = "M112 158Q270 142 428 158Q458 162 462 192Q474 300 462 408Q458 438 428 442Q270 458 112 442Q82 438 78 408Q66 300 78 192Q82 162 112 158Z"
    snow = ""
    clear = seg(t, .55, .85)
    if clear < 1:
        noise = random.Random(int(t * 49) * 7 + 1)
        cells = "".join(rect(66 + i * 14, 140 + k * 14, 14.5, 14.5, 0, mix("#1D1B1A", "#DAD6CC", noise.random() ** 1.3)) for i in range(29) for k in range(23) if noise.random() > clear * 1.05)
        y = 120 + 380 * ((t * 2.2) % 1)
        snow = clip(path(screen, "#000"), (rect(60, 130, 420, 330, 0, "#5C5853") if clear == 0 else "") + cells + rect(60, y, 420, 54, 0, "#F7F7F5", opacity=f"{.75 * (1 - clear):.2f}") + rect(60, y + 54, 420, 14, 0, "#111111", opacity=f"{.7 * (1 - clear):.2f}"))
    frame = path(f"M50 112H610A36 36 0 0 1 646 148V452A36 36 0 0 1 610 488H50A36 36 0 0 1 14 452V148A36 36 0 0 1 50 112Z{screen}", WOOD, fill_rule="evenodd")
    ringed = path("M112 140Q270 124 428 140Q476 144 480 192Q492 300 480 408Q476 456 428 460Q270 476 112 460Q64 456 60 408Q48 300 60 192Q64 144 112 140Z" + screen, PAPER, fill_rule="evenodd")
    turn = 90 * inout(seg(t, .5, .8))
    def knob(y, a): return circle(566, y, 38, BARK) + circle(566, y, 28, MUSTARD) + group(rect(561, y - 28, 10, 26, 5, BARK), turn=a, about=(566, y))
    slits = "".join(rect(526, 356 + i * 24, 80, 11, 5, BARK) for i in range(4))
    aerial = line(330, 100, 204, 18, "#77828C", 10) + line(330, 100, 470, 18, "#77828C", 10) + circle(204, 18, 11, RUST) + circle(470, 18, 11, RUST) + path("M276 116A54 40 0 0 1 384 116Z", STEEL)
    return svg(660, 530, aerial + rect(90, 470, 56, 46, 8, BARK) + rect(514, 470, 56, 46, 8, BARK) + snow + frame + dark(path("M14 446V452A36 36 0 0 0 50 488H610A36 36 0 0 0 646 452V446A36 36 0 0 1 610 474H50A36 36 0 0 1 14 446Z")) + ringed + rect(510, 140, 112, 320, 18, SAND) + knob(196, -40 + turn) + knob(292, 30) + slits)


# MARK: Things of the past

@graphic("roller_skate", "Wrotka", "objects", "loop", rest=.2, tags="wrotki retro zabawa lata 80 ruch", scale=.22, x=.32)
def roller_skate(t):
    roll = 26 * wave(t, 1)
    def wheel(x): return circle(x, 430, 54, RUST) + dark(sector(x, 430, 54, 20, 160, None)) + circle(x, 430, 27, PAPER) + group("".join(circle(*polar(x, 430, 17, i * 72), 5, BARK) for i in range(5)) + rect(x - 5, 384, 10, 16, 4, PAPER), turn=roll / 54 * 180 / pi * 2.2, about=(x, 430)) + circle(x, 430, 7, STEEL)
    boot = "M118 52Q190 34 262 52L270 176Q276 214 330 224L392 236Q446 248 448 306V318H112Q104 250 116 190Z"
    stripes = clip(path(boot, "#000"), path("M100 262Q220 262 300 320", None, TEAL, 20) + path("M100 226Q240 226 340 320", None, MUSTARD, 20) + path("M100 190Q260 190 380 320", None, RUST, 20) + dark(path("M104 292H460V330H104Z"), .12))
    laces = "".join(line(214 + i * 6, 96 + i * 34, 262 + i * 9, 90 + i * 34, BARK, 11) for i in range(4))
    body = path(boot, PAPER) + stripes + rect(108, 38, 164, 34, 14, RUST) + path("M212 74Q216 180 268 218Q284 230 322 226", None, "#D2BE93", 10) + laces
    return svg(560, 510, group(rect(104, 314, 350, 26, 8, BARK) + path("M150 340H238L216 420H172Z", STEEL) + path("M334 340H422L400 420H356Z", STEEL) + rect(180, 346, 214, 18, 6, "#59636D") + path("M424 338H474L466 376Q444 392 424 376Z", MUSTARD) + body + wheel(194) + wheel(378), roll, 0))


@graphic("film_countdown", "Odliczanie filmowe", "time", "once", 3, rest=.13, tags="odliczanie start trzy dwa jeden kino film", scale=.45)
def film_countdown(t):
    k = min(2, int(t * 3)); p = t * 3 - k if t < 1 else 1
    face = rect(20, 20, 600, 440, 0, "#B9B2A3")
    sweep = clip(rect(20, 20, 600, 440, 24, "#000"), face + (sector(320, 240, 420, -90, -90 + 360 * p, "#8B8576") if .003 < p < 1 else ""))
    hand = line(320, 240, *polar(320, 240, 196, -90 + 360 * p), BLACK, 10) if p < 1 else ""
    pop = 1 + .12 * (1 - out(seg(p, 0, .2)))
    return svg(640, 480, sweep + line(30, 240, 610, 240, BLACK, 8, stroke_opacity=.7) + line(320, 30, 320, 450, BLACK, 8, stroke_opacity=.7) + circle(320, 240, 196, None, PAPER, 14) + circle(320, 240, 162, None, PAPER, 14) + hand
               + group(label(320, 336, 3 - k, 270, BLACK), about=(320, 240), scale=pop) + rect(24, 24, 592, 432, 22, None, BLACK, 12))


def pixels(rows, x, y, size, color) -> str:
    return "".join(rect(x + i * size, y + k * size, size + .4, size + .4, 0, color) for k, row in enumerate(rows) for i, c in enumerate(row) if c == "#")


@graphic("arcade_machine", "Automat do gier", "objects", "loop", rest=.18, tags="gra automat salon gier retro zabawa piksele rozrywka", scale=.26, x=.32)
def arcade_machine(t):
    ship = 240 + 62 * wave(t, 1)
    game = rect(110, 158, 260, 214, 0, "#12201F")
    hits = {1: .42, 3: .12, 5: .8}
    for i in range(8):
        x, y = 132 + i % 4 * 60, 178 + i // 4 * 42
        blast = seg(t, hits[i], hits[i] + .1) if i in hits else 0
        again = seg(t, .93, 1) if i in hits else 0
        x += 8 * wave(t, 2)
        if blast < 1: game += group(pixels((".####.", "##..##", "######", "#.##.#"), x, y, 6, (MUSTARD, RUST)[i // 4]), about=(x + 18, y + 12), scale=1 + .5 * blast, opacity=1 - blast)
        elif again: game += group(pixels((".####.", "##..##", "######", "#.##.#"), x, y, 6, (MUSTARD, RUST)[i // 4]), opacity=again)
    for start in (.0, .3, .68):
        q = seg(t, start, start + .13)
        if 0 < q < 1: game += rect(240 + 62 * wave(start, 1) - 4, 320 - 118 * q, 8, 22, 0, WHITE)
    game += pixels(("...##...", "..####..", "########", "##.##.##"), ship - 24, 334, 6, "#7FD6CC")
    lean = 20 * wave(t, 1, .25)
    stick = group(line(168, 440, 168, 398, "#77828C", 12) + circle(168, 392, 21, RED), turn=lean, about=(168, 440))
    keys = "".join(ellipse(262 + i * 46, 436 + (6 if bump(t, a, a + .1) > .3 else 0), 18, 12, mix(c, "#FFFFFF", .6 * bump(t, a, a + .16))) for i, (c, a) in enumerate(((MUSTARD, 0), (RUST, .3), (PAPER, .68))))
    glare = .55 + .45 * beat(t, 2, .1, 1)
    return svg(480, 660, path("M56 42Q56 24 74 24H406Q424 24 424 42V132L404 156V384L448 470V636H32V470L76 384V156L56 132Z", TEAL) + dark(path("M404 156V384L448 470V636H420V476L380 390V156Z")) + rect(76, 42, 328, 80, 12, mix("#B8841A", "#FFD774", glare)) + rect(76, 42, 328, 80, 12, None, BARK, 10)
               + rect(92, 140, 296, 248, 18, BLACK) + clip(rect(110, 158, 260, 214, 12, "#000"), game + light(path("M110 158H200L110 290Z"), .08))
               + path("M76 398H404L442 470H38Z", STEEL) + ellipse(168, 440, 34, 13, BLACK) + stick + keys + rect(32, 468, 416, 22, 8, MUSTARD) + rect(156, 512, 168, 104, 12, STEEL) + "".join(rect(182 + i * 66, 530, 48, 50, 8, "#59636D") + rect(202 + i * 66, 540, 8, 28, 3, MUSTARD) for i in range(2)) + rect(32, 626, 416, 20, 6, BLACK))


@graphic("movie_camera", "Stara kamera", "music", "loop", rest=.06, tags="kamera film nagrywanie kino operator", scale=.25, x=.32)
def movie_camera(t):
    def reel(x, y, r, turn): return circle(x, y, r, STEEL) + circle(x, y, r - 14, MUSTARD) + group("".join(circle(*polar(x, y, r * .5, i * 72), r * .2, STEEL) for i in range(5)), turn=turn, about=(x, y)) + circle(x, y, r * .15, PAPER)
    crank = group(line(218, 322, 218, 384, PAPER, 16) + circle(218, 388, 17, RUST), turn=360 * t, about=(218, 322))
    lamp = .5 + .5 * cos(4 * pi * t)
    legs = line(268, 436, 150, 606, WOOD, 24) + line(268, 436, 386, 606, WOOD, 24) + line(268, 436, 268, 606, BARK, 24) + rect(214, 408, 108, 38, 12, STEEL)
    return svg(600, 640, legs + reel(162, 128, 98, 144 * t) + reel(342, 112, 82, 144 * t) + rect(82, 216, 356, 200, 26, TEAL) + dark(path("M82 370H438V390A26 26 0 0 1 412 416H108A26 26 0 0 1 82 390Z")) + rect(28, 240, 66, 42, 12, STEEL)
               + rect(432, 262, 48, 98, 8, STEEL) + rect(474, 276, 36, 70, 6, "#77828C") + path("M506 268L576 232V390L506 354Z", STEEL) + path("M556 242L576 232V390L556 380Z", MUSTARD) + rect(292, 250, 112, 60, 10, PAPER) + "".join(rect(308 + i * 30, 264, 14, 32, 4, RUST) for i in range(3))
               + circle(218, 322, 26, STEEL) + crank + circle(396, 350, 17, mix("#5A1F1A", "#FF4A3C", lamp)) + rect(110, 240, 60, 18, 9, PAPER))


@graphic("rotary_phone", "Telefon z tarczą", "objects", "once", 1.8, tags="telefon tarcza dzwonienie dawniej słuchawka", scale=.24, x=.32)
def rotary_phone(t):
    turn = 225 * (inout(seg(t, .04, .42)) - seg(t, .48, .9) ** .9)
    coil = ""
    points = []
    for i in range(181):
        u = i / 180
        x = 78 - 40 * sin(pi * u) + 30 * u; y = 152 + 262 * u
        a = 2 * pi * 9 * u
        points.append((x + 17 * cos(a), y + 13 * sin(a)))
    coil = path("M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in points) + "Q124 436 170 430", None, BARK, 11)
    body = "M196 168H404Q430 168 440 194L510 416Q520 456 480 456H120Q80 456 90 416L160 194Q170 168 196 168Z"
    holes = "".join(circle(*polar(300, 322, 78, -62 - i * 28), 15.5, BARK) for i in range(10))
    dial = circle(300, 322, 108, PAPER) + "".join(circle(*polar(300, 322, 78, -62 - i * 28), 6, RUST) for i in range(10)) + group(circle(300, 322, 108, None, "#CDBE9A", 0) + "".join(ringlet(*polar(300, 322, 78, -62 - i * 28), 14, 21, STEEL) for i in range(10)), turn=turn, about=(300, 322))
    dial = circle(300, 322, 112, STEEL) + circle(300, 322, 100, PAPER) + group(holes + rect(296, 262, 0, 0), turn=turn, about=(300, 322)) + circle(300, 322, 50, MUSTARD) + group(rect(294, 280, 12, 24, 6, BARK), turn=turn, about=(300, 322)) + path("M372 384L396 402", None, "#77828C", 16)
    handset = path("M58 128Q56 60 130 46Q300 12 470 46Q544 60 542 128Q542 152 520 152H434Q414 152 412 130Q410 106 384 102Q300 92 216 102Q190 106 188 130Q186 152 166 152H80Q58 152 58 128Z", "#A53C1E") + light(path("M86 84Q110 62 150 56Q300 30 450 56Q420 62 300 58Q160 60 86 84Z"), .25) + rect(62, 134, 122, 28, 10, BARK) + rect(416, 134, 122, 28, 10, BARK)
    return svg(600, 490, coil + rect(206, 118, 30, 62, 8, STEEL) + rect(364, 118, 30, 62, 8, STEEL) + path(body, RUST) + dark(path("M100 390L90 416Q80 456 120 456H480Q520 456 510 416L502 390Q500 424 464 424H136Q100 424 100 390Z")) + dial + handset + rect(130, 450, 60, 18, 8, BLACK) + rect(410, 450, 60, 18, 8, BLACK))


@graphic("typewriter", "Maszyna do pisania", "objects", "loop", 3, rest=.72, tags="maszyna do pisania tekst list pisarz litery", scale=.26, x=.32)
def typewriter(t):
    words, n = "OPOWIEŚĆ", 8
    step = .09
    typed = sum(t >= .03 + i * step + .03 for i in range(n)) if t < .96 else 0
    moved = sum(inout(seg(t, .03 + i * step + .03, .03 + i * step + .07)) for i in range(n))
    home = inout(seg(t, .8, .95))
    x = 96 - 24 * moved * (1 - home)
    feed = inout(seg(t, .84, .98))
    strike = max(bump(t, .03 + i * step, .03 + i * step + .07) for i in range(n))
    lines = "".join(rect(236, 62 + i * 38 - 38 * feed, 192, 12, 6, "#B9A67C", opacity=f"{1 - feed if i == 0 else 1:.2f}") for i in range(3))
    line_now = "".join(label(248 + i * 24, 188 - 38 * feed, words[i], 28, mix(BLACK, "#B9A67C", feed)) for i in range(n) if t < .96 and i < sum(t >= .03 + j * step + .03 for j in range(n)))
    if feed > .5: line_now = group(line_now, opacity=2 - 2 * feed) + rect(236, 176 - 38 * feed, 192, 12, 6, "#B9A67C", opacity=f"{2 * feed - 1:.2f}")
    sheet = clip(rect(200, 24, 264, 190, 6, "#000"), rect(200, 24, 264, 190, 6, PAPER) + lines + line_now)
    carriage = group(shade(sheet, 0, 5, .5) + rect(130, 196, 404, 46, 14, STEEL) + rect(98, 204, 40, 30, 8, MUSTARD) + rect(526, 204, 40, 30, 8, MUSTARD) + path("M112 206L78 172", None, "#77828C", 12) + circle(74, 168, 11, RUST), x - 96 + 112)
    order = (13, 4, 22, 8, 17, 2, 25, 10)
    keys = ""
    for r in range(3):
        for i in range(9):
            index = r * 9 + i
            down = max([bump(t, .03 + k * step, .03 + k * step + .08) for k, o in enumerate(order) if o == index] or [0])
            cx, cy = 176 + i * 46 + (r - 1) * 10, 392 + r * 40 + 10 * down
            keys += circle(cx, cy + 4, 17, BARK) + circle(cx, cy, 17, mix(PAPER, MUSTARD, down))
    arm = path(f"M360 330L360 {lerp(300, 226, strike):.1f}", None, "#C9CED2", 11) if strike > .05 else ""
    return svg(780, 580, group(carriage + path("M150 232H570L604 352V520Q604 552 572 552H148Q116 552 116 520V352Z", TEAL) + dark(path("M116 500H604V520Q604 552 572 552H148Q116 552 116 520Z")) + path("M224 252H496L520 336H200Z", "#1E4F4B") + "".join(line(300 + i * 24, 330, 324 + i * 14.5, 282, "#77828C", 8) for i in range(6)) + arm
               + rect(142, 362, 436, 134, 22, STEEL) + keys + rect(250, 512, 220, 22, 11, PAPER) + circle(150, 318, 15, RUST) + circle(570, 318, 15, RUST), 44))


@graphic("bulb_sign", "Szyld z żarówkami", "labels", "loop", rest=0, tags="szyld żarówki neon kino reklama", scale=.6)
def bulb_sign(t):
    places = []
    width, height, corner = 640, 300, 70
    side, arc = (width - 2 * corner, height - 2 * corner), corner * pi / 2
    total, count = 2 * sum(side) + 4 * arc, 32
    for i in range(count):
        d, a = i * total / count + 14, 0
        x, y = 70 + corner, 70
        for k, long in enumerate((side[0], arc, side[1], arc, side[0], arc, side[1], arc)):
            h = k // 2 * 90
            if d > long and k < 7: d -= long
            else: long = None
            cx, cy = ((710 - corner, 70 + corner), (710 - corner, 370 - corner), (70 + corner, 370 - corner), (70 + corner, 70 + corner))[k // 2]
            if long is None:
                if k % 2: places.append(polar(cx, cy, corner, h - 90 + d / arc * 90))
                else: places.append(((70 + corner + d, 70), (710, 70 + corner + d), (710 - corner - d, 370), (70, 370 - corner - d))[k // 2])
                break
    bulbs = ""
    for i, (x, y) in enumerate(places):
        on = (.5 + .5 * cos(2 * pi * (i / 4 - 2 * t))) ** 1.5
        bulbs += (glow(x, y, 34, "#FFD774", .8 * on) if on > .05 else "") + circle(x, y, 15, mix("#8A5A1C", "#FFF3C4", on)) + circle(x, y, 15, None, "#5E1E0E", 5)
    return svg(780, 440, rect(24, 24, 732, 392, 112, "#8E3219") + rect(24, 24, 732, 378, 108, RUST) + rect(110, 110, 560, 220, 40, BLACK) + rect(118, 118, 544, 204, 34, PAPER) + bulbs)


@graphic("flip_calendar", "Kalendarz ścienny", "time", "loop", 2.4, rest=.12, tags="kalendarz data dni mijający czas wspomnienie", scale=.24, x=.32)
def flip_calendar(t):
    days = (29, 30, 31)
    k = min(2, int(t * 3)); p = t * 3 - k
    def page(day): return rect(70, 190, 360, 316, 14, PAPER) + label(250, 430, day, 210, BLACK) + rect(110, 462, 280, 14, 7, "#D2BE93")
    q = seg(p, .3, 1)
    lift = inout(seg(q, 0, .45))
    fly = seg(q, .3, 1) ** 1.6
    loose = group(shade(group(page(days[k]), about=(250, 190), stretch=(1 - .1 * lift, 1 - .55 * lift)), 10, 8, .4 * min(1, 6 * q)), 90 * fly, -150 * fly, 22 * fly, (250, 190), opacity=1 - seg(q, .72, .98))
    rings = "".join(circle(x, 134, 15, BLACK) + rect(x - 8, 62, 16, 78, 8, "#C9CED2") for x in (140, 250, 360))
    return svg(540, 560, rect(50, 96, 400, 430, 28, "#8E3219") + rect(70, 190, 360, 322, 14, "#CDBE9A") + page(days[(k + 1) % 3]) + path("M50 190V124A28 28 0 0 1 78 96H422A28 28 0 0 1 450 124V190Z", RUST) + rings + (loose if q < 1 else ""))


@graphic("flip_year", "Licznik lat", "time", "once", 2.6, ways=("Cofa się", "Wraca do dziś"), tags="rok data lata cofanie historia", scale=.5)
def flip_year(t):
    body = rect(20, 20, 760, 260, 30, WOOD) + dark(path("M20 238V250A30 30 0 0 0 50 280H750A30 30 0 0 0 780 250V238A30 30 0 0 1 750 262H50A30 30 0 0 1 20 238Z"))
    def card(x, digit, half):
        window = rect(x, 48, 162, 100, 0, "#000") if half == "top" else rect(x, 152, 162, 100, 0, "#000")
        return clip(window, rect(x, 48, 162, 204, 16, STEEL if half == "top" else "#363F48") + label(x + 81, 211, digit, 176, PAPER))
    for i, (first, steps) in enumerate(((2, 1), (0, 1), (2, 5), (6, 12))):
        x = 44 + i * 184
        begin, end = ((.55, .72), (.45, .66), (.12, .8), (.03, .9))[i]
        value = steps * (1 - (1 - seg(t, begin, end)) ** 1.35)
        k = min(int(value + 1e-6), steps); p = inout(value - k) if k < steps else 0
        now, next_ = (first - k) % 10, (first - k - 1) % 10
        body += rect(x - 6, 42, 174, 216, 20, BLACK)
        if p <= .001: body += card(x, now, "top") + card(x, now, "bottom")
        else:
            body += card(x, next_, "top") + card(x, now, "bottom")
            if p < .5: body += group(card(x, now, "top") + dark(rect(x, 48, 162, 100, 14), .5 * p), about=(x + 81, 150), stretch=(1, max(.02, cos(p * pi))))
            else: body += group(card(x, next_, "bottom"), about=(x + 81, 150), stretch=(1, max(.02, -cos(p * pi))))
        body += rect(x - 6, 128, 12, 44, 5, MUSTARD) + rect(x + 156, 128, 12, 44, 5, MUSTARD)
    return svg(800, 300, body)


@graphic("yo_yo", "Jojo", "objects", "loop", rest=.42, tags="jojo zabawka retro dzieciństwo zabawa", scale=.24, x=.3)
def yo_yo(t):
    fall = seg(t, .03, .38) ** 1.7 if t < .4 else 1 - inout(seg(t, .58, .97))
    y = 176 + 316 * fall
    turn = 1440 * t
    sway = 5 * sin(2 * pi * t) * fall
    star = path("M" + "L".join("%.1f %.1f" % polar(180, y, 66 if i % 2 == 0 else 30, i * 36 - 90) for i in range(10)) + "Z", PAPER, PAPER, 8)
    disc = circle(180, y, 116, "#8E3219") + circle(180, y, 104, RUST) + ringlet(180, y, 78, 92, MUSTARD) + group(star, turn=turn, about=(180, y)) + circle(180, y, 15, TEAL) + path("M%.1f %.1fA98 98 0 0 1 %.1f %.1f" % (*polar(180, y, 98, 205), *polar(180, y, 98, 250)), None, "#F0967A", 10)
    string = path(f"M180 62V{y:.1f}", None, BLACK, 14, stroke_opacity=.3) + path(f"M180 62V{y:.1f}", None, SAND, 9)
    return svg(360, 640, circle(180, 42, 24, None, BLACK, 16, stroke_opacity=.3) + circle(180, 42, 24, None, SAND, 11) + group(string + disc, turn=sway, about=(180, 62)))


@graphic("lava_lamp", "Lampa z bąblami", "objects", "loop", 3, rest=.15, tags="lampa retro lata 70 światło klimat", scale=.24, x=.34)
def lava_lamp(t):
    glass = "M136 132H244L300 424Q304 452 276 452H104Q76 452 80 424Z"
    blobs = ellipse(190, 462, 104, 44 + 6 * wave(t), RUST) + ellipse(190, 128, 56, 18 - 4 * wave(t), RUST)
    for x, y, a, r, p, side in ((168, 300, 128, 36, 0, 10), (214, 296, 140, 27, .36, 14), (188, 310, 120, 21, .62, 26), (196, 282, 110, 15, .84, 34)):
        height = cos(2 * pi * (t + p))
        blobs += group(circle(0, 0, r, RUST), x + side * wave(t, 1, p + .1) * .8, y + a * height, stretch=(1 - .1 * sin(2 * pi * (t + p)) ** 2, 1 + .22 * sin(2 * pi * (t + p)) ** 2))
    goo = ('<filter id="goo" x="-20%" y="-20%" width="140%" height="140%" color-interpolation-filters="sRGB"><feGaussianBlur stdDeviation="9"/><feColorMatrix values="1 0 0 0 0 0 1 0 0 0 0 0 1 0 0 0 0 0 22 -9"/></filter>' + f'<g filter="url(#goo)">{blobs}</g>')
    liquid = ramp(path(glass, "@"), 0, 120, 0, 460, (0, "#E0A526", 1), (1, "#FFD774", 1))
    return svg(380, 640, glow(190, 290, 188, "#FFB53C", .5 + .06 * wave(t)) + liquid + clip(path(glass, "#000"), goo + light(path("M150 146H170L128 440H100Z"), .32))
               + path("M144 136L156 44Q158 28 174 28H206Q222 28 224 44L236 136Z", TEAL) + dark(path("M206 28Q222 28 224 44L236 136H206Z")) + path("M72 440H308L276 540H104Z", TEAL) + path("M104 536H276L312 612H68Z", TEAL) + dark(path("M250 440H308L276 540L312 612H252L228 538Z")) + rect(100, 528, 180, 16, 8, MUSTARD) + rect(136, 124, 108, 16, 8, MUSTARD) + rect(66, 432, 248, 16, 8, MUSTARD))


@graphic("old_car", "Stary samochód", "travel", "loop", rest=.1, tags="samochód auto dawniej jazda podróż", scale=.28, x=.28)
def old_car(t):
    bounce = 5 * wave(t, 3)
    def wheel(x): return circle(x, 318, 58, BLACK) + circle(x, 318, 37, PAPER) + circle(x, 318, 28, "#C9CED2") + group("".join(rect(x - 5, 294, 10, 17, 4, STEEL, transform=f"rotate({i * 72} {x} 318)") for i in range(5)), turn=288 * t, about=(x, 318)) + circle(x, 318, 9, RUST)
    shell = "M88 244C82 206 98 186 142 178L214 166C254 106 288 74 352 68H452C512 70 556 108 602 162C686 170 756 184 774 214Q786 240 780 280Q778 300 758 300H112Q92 300 90 282Z"
    cabin = path("M246 164C276 118 304 98 352 94H386V164Z", "#CFE3E0") + path("M410 94H450C494 98 526 126 556 164H410Z", "#CFE3E0") + light(path("M330 98L290 164H320L362 94H352Z") + path("M450 94L414 160V164H440L480 104Q466 96 450 94Z"), .5)
    car = path(shell, TEAL) + clip(path(shell, "#000"), path("M226 60H640V150Q600 170 560 166H226Z", PAPER)) + clip(path(shell, "#000"), dark(path("M80 262H790V310H80Z"))) + cabin + path("M398 172V286", None, "#1E5450", 7) + rect(420, 192, 40, 12, 6, MUSTARD) + rect(258, 192, 40, 12, 6, MUSTARD) + rect(96, 226, 684, 14, 7, PAPER)
    car += rect(88, 188, 22, 34, 8, RED) + circle(756, 208, 23, PAPER) + circle(756, 208, 15, "#FFE9A8") + rect(740, 262, 54, 26, 13, "#C9CED2") + rect(74, 262, 54, 26, 13, "#C9CED2") + rect(66, 296, 50, 13, 6, "#77828C") + sector(238, 312, 74, 180, 360, BLACK) + sector(632, 312, 74, 180, 360, BLACK)
    puffs = ""
    for i in range(3):
        q = (t + i / 3) % 1
        puffs += circle(60 - 36 * q, 306 - 46 * q, 7 + 17 * q, "#A9A39A", opacity=f"{min(1, q * 8) * (1 - q):.3f}")
    return svg(800, 390, group(puffs + group(car, 0, bounce) + wheel(238) + wheel(632), 14, 0, about=(400, 376), scale=.94))


@graphic("ticket_stub", "Bilet wstępu", "labels", "once", 1.4, tags="bilet wstęp koncert kino wejście", scale=.4)
def ticket_stub(t):
    pull = antic(t) * .5 + back(seg(t, .3, .68), 1.0)
    rip = seg(t, .08, .4)
    def teeth(side): return "".join(f"L{524 + (5 if (i % 2) else -5)} {52 + i * 14}" for i in (range(1, 18) if side else range(17, 0, -1)))
    star = lambda x, y, r, c: path("M" + "L".join("%.1f %.1f" % polar(x, y, r if i % 2 == 0 else r * .45, i * 36 - 90) for i in range(10)) + "Z", c, c, 6)
    main = path("M56 52H524" + teeth(1) + "L524 304H56Q40 304 40 288V214A36 36 0 0 0 40 142V68Q40 52 56 52Z", MUSTARD) + rect(98, 80, 398, 196, 14, None, RUST, 10) + star(158, 178, 38, RUST) + rect(222, 116, 240, 40, 10, PAPER) + rect(222, 176, 240, 22, 8, PAPER) + rect(222, 218, 150, 22, 8, PAPER)
    stub = path("M524 52H704Q720 52 720 68V142A36 36 0 0 0 720 214V288Q720 304 704 304H524" + teeth(0) + "Z", RUST) + star(590, 112, 21, PAPER) + star(640, 112, 21, PAPER) + "".join(rect(568 + x, 158, w, 104, 2, PAPER) for x, w in ((0, 12), (20, 6), (34, 14), (56, 8), (72, 16), (96, 6), (108, 10)))
    holes = "".join(circle(524, 66 + i * 28, 5, "#7A3218") for i in range(9) if i / 9 >= rip)
    return svg(800, 380, group(main, 0, 10) + (group(holes, 0, 10) if t < .4 else "") + group(stub, 26 * pull, 10 - 4 * pull, 9 * pull, (524, 304)))


@graphic("vhs_overlay", "Stare nagranie wideo", "marks", "whole", rest=.3, tags="wideo nagranie kaseta wideo zakłócenia licznik", isFullscreen=True, scale=1, animation=STILL)
def vhs_overlay(t):
    step = int(t * 35)
    noise = random.Random(100 + step)
    def tear(y, h, n, strength): return "".join(rect(noise.uniform(-60, 900), y + noise.uniform(0, h), noise.uniform(30, 260), noise.choice((3, 4, 6)), 0, noise.choice((WHITE, WHITE, "#4DE1FF", "#FF5A8A")), opacity=f"{noise.uniform(.3, .95) * strength:.2f}") for _ in range(n))
    y = 560 - 640 * t
    seconds = 14 * 60 + 7 + int(t * 2.99)
    band = rect(0, y, 960, 52, 0, WHITE, opacity=".16") + tear(y, 52, 34, 1)
    shift = noise.choice((0, 0, 0, 3)) if step % 5 == 0 else 0
    words = label(66, 92, "PLAY", 46, WHITE, "start") + path("M214 56L250 75L214 94Z", WHITE) + label(894, 92, f"0:{seconds // 60:02d}:{seconds % 60:02d}", 46, WHITE, "end")
    fringe = group(label(66, 92, "PLAY", 46, "#FF2F6D", "start") + path("M214 56L250 75L214 94Z", "#FF2F6D") + label(894, 92, f"0:{seconds // 60:02d}:{seconds % 60:02d}", 46, "#FF2F6D", "end"), -4 - shift, opacity=.85) + group(label(66, 92, "PLAY", 46, "#21D4FF", "start") + label(894, 92, f"0:{seconds // 60:02d}:{seconds % 60:02d}", 46, "#21D4FF", "end"), 4 + shift, opacity=.85)
    edge = rect(0, 494, 960, 46, 0, BLACK, opacity=".35") + tear(496, 40, 46, 1) + tear(0, 10, 12, .8)
    return svg(960, 540, edge + band + back_plate(fringe + words, 10, .6))


@graphic("newspaper_front", "Strona gazety", "paper", tags="gazeta nagłówek wiadomości artykuł druk", scale=.62, animation=STILL)
def newspaper_front(t):
    ink, soft = "#2B2622", "#8D8370"
    page = path("M40 30H440V566L428 574 410 566 392 575 372 567 350 574 330 566 306 575 284 567 262 574 238 566 214 574 190 567 168 575 146 566 122 574 98 567 74 575 56 566 40 572ZM214 236V424H416V236Z", "#EFE4C8", fill_rule="evenodd")
    def column(x, y, w, n, last=.6): return "".join(rect(x, y + i * 16, w * (last if i == n - 1 else 1 - .06 * ((i * 7) % 3 == 0)), 7, 2, soft) for i in range(n))
    marks = rect(64, 52, 60, 12, 3, soft) + rect(356, 52, 60, 12, 3, soft) + rect(148, 46, 184, 24, 4, ink) + rect(64, 82, 352, 6, 0, ink) + rect(64, 92, 352, 3, 0, ink)
    field = rect(64, 108, 352, 72, 6, "#FBF5E4") + rect(64, 108, 352, 72, 6, None, soft, 3) + rect(64, 194, 260, 14, 3, ink) + rect(64, 218, 352, 3, 0, ink)
    return svg(480, 610, shade(page + marks + field + rect(212, 234, 206, 192, 0, None, ink, 5) + column(64, 238, 130, 12) + column(214, 438, 94, 7) + column(322, 438, 94, 7, .4) + column(64, 438, 130, 7, .8) + path("M205 236V550M315 438V550", None, soft, 2), 12, 7))


@graphic("flower_seventies", "Kwiaty z lat 70.", "marks", tags="kwiaty lata siedemdziesiąte wzór plakat ozdoba", scale=.32)
def flower_seventies(t):
    def flower(x, y, r, outer, inner, heart, n, turn):
        def petals(k, color): return "".join(ellipse(x, y - r * .56 * k, r * .36 * k, r * .46 * k, color, transform=f"rotate({turn + i * 360 / n:.1f} {x} {y})") for i in range(n)) + circle(x, y, r * .5 * k, color)
        return petals(1.13, PAPER) + petals(1, outer) + petals(.68, inner) + circle(x, y, r * .27, PAPER) + circle(x, y, r * .17, heart)
    return svg(640, 560, back_plate(flower(424, 384, 146, "#6E3A1F", MUSTARD, RUST, 6, 0) + flower(208, 204, 172, "#E2742B", RUST, "#6E3A1F", 6, 12) + flower(482, 142, 104, MUSTARD, "#E2742B", "#6E3A1F", 6, 20), 8, .3))


@graphic("rainbow_arc", "Łuk z pasów", "marks", "once", 1.4, ways=("Rysuje się", "Znika"), tags="łuk tęcza pasy róg ozdoba", scale=.42, x=-.29, y=.2, animation=STILL)
def rainbow_arc(t):
    body = ""
    for i, color in enumerate((MUSTARD, "#E2742B", RUST, "#7A1F2B")):
        r, p = 446 - i * 74, inout(seg(t, i * .1, .5 + i * .1))
        if p > 0: body += path(f"M0 {500 - r}A{r} {r} 0 0 1 {r} 500", None, color, 74 if i else 72, pathLength=1, stroke_dasharray=f"{p:.4f} 2").replace('stroke-linecap="round"', 'stroke-linecap="butt"')
    return svg(500, 500, body)


@graphic("halftone_dots", "Kropki z druku", "marks", tags="kropki raster druk tekstura komiks", scale=.45, x=-.27, y=-.2, animation=STILL)
def halftone_dots(t):
    body, pitch = "", 46
    for k in range(24):
        for i in range(-1, 13):
            x, y = i * pitch + (k % 2) * pitch / 2, k * pitch / 2
            r = 25 * (1 - (x + y) / 560)
            if r > 2.5: body += circle(x, y, r, RUST)
    return svg(560, 560, body)
