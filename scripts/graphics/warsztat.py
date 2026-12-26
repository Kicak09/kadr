"""Drawings of the pack "Warsztat": tools at work, measuring, machines and repairs."""
import random

from .kit import *

GRAPHICS, graphic = catalogue()

WHITE, BLACK, YELLOW, ORANGE, STEEL, BLUEPRINT = "#F7F7F5", "#111111", "#FFC20E", "#FF6B1A", "#2A3138", "#8FC7FF"
DARK, MID, LIGHT, PALE = "#4A5560", "#8C98A4", "#C4CDD5", "#E3E8EC"
FALL = [random.Random(3 + i).random() for i in range(40)]
RUST, BRASS, BRASS_DARK, RED, GREEN = "#D94F06", "#E2B04A", "#B5842A", "#E0342B", "#35C46A"
WOOD, WOOD_DARK, WOOD_LIGHT = "#D39C5E", "#A66F38", "#EBC48F"
SKIN, SKIN_DARK, HAIR, WATER = "#F2B78F", "#D58E66", "#5C3A28", "#3FA3F0"
FADE = {"entrance": "fade", "loop": "none", "exit": "fade", "length": 0.4, "strength": 1}


# MARK: Shared pieces

def butt(piece): return piece.replace('stroke-linecap="round"', 'stroke-linecap="butt"')
def dim(x, y, w, h, r=0, strength=.18): return rect(x, y, w, h, r, "#000", fill_opacity=strength)
def dark(d, strength=.18): return path(d, "#000", fill_opacity=strength)
def shine(d, width=12, strength=.45): return path(d, None, "#FFFFFF", width, stroke_opacity=strength)
def open_line(points): return "M" + "L".join(f"{x:.2f} {y:.2f}" for x, y in points)
def at(x, y, r, turn): return x + r * sin(turn * pi / 180), y - r * cos(turn * pi / 180)


def arc(x, y, r, a, b):
    """Part of a circle; degrees clockwise from the top."""
    (x1, y1), (x2, y2) = at(x, y, r, a), at(x, y, r, min(b, a + 359.9))
    return f"M{x1:.2f} {y1:.2f}A{r} {r} 0 {int(b - a > 180)} 1 {x2:.2f} {y2:.2f}"


def hexagon(x, y, r, turn=0): return [at(x, y, r, turn + 60 * i) for i in range(6)]


def joint(a, b, first, second, side=1):
    """Elbow between shoulder a and hand b."""
    d = min(math.dist(a, b), first + second - .01) or 1
    turn = math.atan2(b[1] - a[1], b[0] - a[0]) + side * math.acos(clamp((first ** 2 + d ** 2 - second ** 2) / (2 * first * d), -1, 1))
    return a[0] + first * cos(turn), a[1] + first * sin(turn)


def board(x, y, w, h, r=10, seed=1, color=WOOD, grain=WOOD_DARK):
    """A plank from the side with a few long lines of grain."""
    noise, lines = random.Random(seed), ""
    for i in range(max(1, int(h // 34))):
        yy, a, b = y + (i + .6) * h / max(1, int(h // 34)), x + noise.uniform(.04, .3) * w, x + noise.uniform(.55, .95) * w
        bend = noise.uniform(-9, 9)
        lines += path(f"M{a:.1f} {yy:.1f}Q{(a + b) / 2:.1f} {yy + bend:.1f} {b:.1f} {yy:.1f}", None, grain, 7, stroke_opacity=.55)
    return rect(x, y, w, h, r, color) + lines + rect(x, y, w, 12, 6, "#FFFFFF", fill_opacity=.25)


def threads(x, y, w, h, pitch, phase, body=LIGHT, groove=MID, lean=8):
    """Vertical threaded rod; phase 0…1 moves the thread by one pitch."""
    lines = "".join(line(x - 8, y + pitch * (i + phase) + lean, x + w + 8, y + pitch * (i + phase) - lean, groove, 7) for i in range(-1, int(h / pitch) + 2))
    return clip(rect(x, y, w, h, 3, "#000"), rect(x, y, w, h, 3, body) + lines + dim(x + w * .68, y, w * .32, h, 0, .16))


def smoke(x, y, t, height=110, color="#C9D0D6"):
    body = ""
    for i in range(2):
        p, s = (t + i / 2) % 1, 1 if i else -1
        a = y - height * .55 * p
        body += path(f"M{x} {a}C{x + 26 * s} {a - 16} {x - 26 * s} {a - 34} {x + 6 * s} {a - 52}", None, color, 13, opacity=f"{.85 * sin(pi * p):.2f}")
    return body


# MARK: Tools at work

@graphic("hammer_nail", "Młotek i gwóźdź", "objects", "once", length=1.8, tags="młotek gwóźdź przybić uderzyć drewno", ways=("Wbija", "Wyciąga"), scale=.27, x=.28, y=.1)
def hammer_nail(t):
    strikes, high = (.2, .46, .72), 26
    done = sum(t >= s for s in strikes)
    before = [0, *strikes, 1.0]
    f = (t - before[done]) / (before[done + 1] - before[done])
    if done == 0: lift = 16 + 10 * sin(pi / 2 * seg(f, 0, .6)) if f < .6 else high * (1 - seg(f, .6, 1) ** 2)
    elif done < 3: lift = high * out(seg(f, .06, .55)) if f < .6 else high * (1 - seg(f, .6, 1) ** 2)
    else: lift = 20 * out(seg(f, .1, .7))
    depth = 38 * done
    top = 266 + depth
    nail = rect(141, top + 8, 18, 170, 4, LIGHT) + rect(152, top + 8, 7, 170, 3, "#000", fill_opacity=.2) + rect(124, top, 52, 15, 7, PALE)
    head = path("M118 -112C112 -178 160 -214 214 -212C188 -190 182 -150 184 -112Z", MID) + path("M116 -118H184V-54L176 -34V-8Q176 0 168 0H132Q124 0 124 -8V-34L116 -54Z", LIGHT) + rect(124, -34, 52, 34, 7, PALE) + path("M160 -118H184V-54L176 -34V0H160Z", "#000", fill_opacity=.16)
    handle = path("M180 -104H330Q400 -112 456 -106Q470 -104 470 -86Q470 -66 456 -64Q400 -60 330 -68H180Z", WOOD) + path("M322 -105Q400 -112 456 -106Q470 -104 470 -86Q470 -66 456 -64Q400 -60 322 -68Z", ORANGE) + path("M180 -80H330Q400 -74 468 -78Q466 -64 456 -64Q400 -60 330 -68H180Z", "#000", fill_opacity=.16)
    hit = ""
    if 0 < done and f < .3: hit = "".join(line(*at(150, top + 4, 52, a), *at(150, top + 4, 52 + 34 * f / .3, a), YELLOW, 11, opacity=f"{1 - f / .3:.2f}") for a in (-105, -75, 75, 105))
    return svg(500, 560, group(clip(rect(0, 0, 500, 430, 0, "#000"), nail) + board(26, 396, 448, 80, 12, 4) + hit + group(handle + head, 0, top, turn=lift, about=(466, -86)), 0, 60))


@graphic("hand_saw", "Piła ręczna", "objects", "once", length=2.4, rest=.62, tags="piła ciąć deska drewno trociny", ways=("Piłuje", "Cofa się"), scale=.32, x=.24, y=.08)
def hand_saw(t):
    p = seg(t, .02, .94)
    stroke, cut = 56 * sin(2 * pi * 3 * p), 20 + 78 * p
    x0, y0, w, h = 96, 292, 300, 150
    wood = rect(x0, y0, w, h, 10, WOOD_LIGHT) + clip(rect(x0, y0, w, h, 10, "#000"), "".join(circle(250, 560, r, None, WOOD, 9) for r in (140, 176, 212, 248, 284)))
    slot = clip(rect(x0, y0, w, h, 10, "#000"), group(rect(-400, -300, 1200, 300, 0, WOOD_DARK), 246, y0 + cut, turn=-9))
    teeth = [(-236, 0)] + [q for i in range(26) for q in ((-236 + 18 * i + 9, 12), (-236 + 18 * i + 18, 0))]
    blade = poly([(-236, -44), *teeth, (232, -112)], LIGHT) + poly([(-236, -44), (232, -112), (232, -92), (-236, -26)], PALE) + shine("M-150 -26L120 -56", 9, .5)
    grip = path("M214 -128C250 -140 282 -132 312 -112C330 -100 330 -82 318 -70C332 -44 330 -14 312 12C296 24 262 22 214 10Z", ORANGE) + path("M246 -86C266 -92 288 -86 290 -70C290 -48 288 -30 280 -16C264 -10 252 -12 246 -18Z", "#7A3205") + "".join(circle(230, y, 7, WHITE) for y in (-100, -14))
    saw = group(blade + grip, 246 + stroke * cos(.157), y0 + cut - stroke * sin(.157), turn=-9)
    noise, dust = random.Random(5), ""
    for i in range(14):
        a = (p * 3 + noise.random()) % 1
        side = i % 2
        if 0 < p < 1: dust += circle((x0 - 8, x0 + w + 8)[side] + (-1, 1)[side] * 26 * a * noise.random(), min(436, y0 + cut * .7 + 20 + 130 * a * a), 7 + 3 * noise.random(), WOOD_LIGHT, opacity=f"{min(1, 3 * (1 - a)):.2f}")
    heap = "".join(path(f"M{c - 44 * p:.1f} 446Q{c} {446 - 44 * p:.1f} {c + 44 * p:.1f} 446Z", WOOD) for c in (66, 432))
    return svg(740, 500, group(wood + slot + rect(-20, 442, 560, 26, 10, DARK) + heap + dust + saw, 66, 8))


@graphic("power_drill", "Wiertarka", "objects", "once", length=1.8, rest=.75, tags="wiertarka wiercić otwór ściana wiertło", ways=("Wierci", "Wycofuje się"), scale=.32, x=.2, y=.06)
def power_drill(t):
    p = inout(seg(t, .1, .8))
    x, spin = 100 * p, t * 8 * (1 - .5 * t)
    jitter = 1.6 * sin(2 * pi * 11 * t) * (0 < t < .85)
    wall = rect(500, 30, 116, 440, 12, "#C4573A") + clip(rect(500, 30, 116, 440, 12, "#000"), "".join(line(500, y, 620, y, "#E9D9C8", 9) for y in (104, 178, 252, 326, 400)) + "".join(line(562 + 24 * (i % 2), 104 + 74 * i - 74, 562 + 24 * (i % 2), 104 + 74 * i, "#E9D9C8", 9) for i in range(6))) + rect(488, 30, 26, 440, 8, PALE)
    tip = 474 + x
    hole = rect(488, 138, max(0, tip - 492), 28, 0, STEEL) if tip > 492 else ""
    bit = clip(path(f"M300 139H{tip - 24}L{tip} 152 {tip - 24} 165H300Z", "#000"), rect(300, 134, 300, 36, 0, LIGHT) + "".join(line(300 + 26 * (i + spin % 1), 172, 318 + 26 * (i + spin % 1), 132, MID, 9) for i in range(-2, 13)))
    chuck = path("M286 108H330L362 128V176L330 196H286Z", DARK) + clip(path("M286 108H330L362 128V176L330 196H286Z", "#000"), "".join(line(292, 152 + 46 * cos(2 * pi * (spin / 2 + i / 6)), 356, 152 + 34 * cos(2 * pi * (spin / 2 + i / 6)), MID, 7) for i in range(6) if sin(2 * pi * (spin / 2 + i / 6)) > 0))
    body = path("M124 190L98 372H186L214 200Z", ORANGE) + path("M180 200H214L186 372H156Z", "#000", fill_opacity=.18) + path("M210 206C232 214 232 246 208 252L200 250L206 206Z", STEEL) + rect(62, 364, 150, 66, 16, DARK) + rect(62, 364, 150, 18, 8, MID)
    body += path("M70 92H270Q292 92 292 114V190Q292 212 270 212H98Q34 212 34 152Q34 92 70 92Z", ORANGE) + path("M40 178Q56 212 98 212H270Q292 212 292 190V178Z", "#000", fill_opacity=.18) + "".join(line(74 + 24 * i, 128, 74 + 24 * i, 172, RUST, 11) for i in range(4)) + rect(196, 92, 60, 16, 6, STEEL) + shine("M84 108H180", 10, .5)
    noise, chips = random.Random(2), ""
    if .24 < t < .92:
        for i in range(12):
            a, r = (t * 4 + noise.random()) % 1, noise.random()
            chips += circle(482 - 80 * a * (.3 + r), 160 + 180 * a * a + 20 * r, 6 + 4 * r, "#E08A62" if i % 2 else PALE, opacity=f"{min(1, 3 * (1 - a)) * seg(t, .24, .34) * (1 - seg(t, .8, .92)):.2f}")
    return svg(640, 500, wall + hole + bit + chips + group(chuck + body, x, jitter))


@graphic("screw_driving", "Wkręcanie śruby", "objects", "once", length=1.8, rest=.45, tags="wkręt śrubokręt przykręcić odkręcić montaż", ways=("Wkręca się", "Wykręca się"), scale=.34, x=.3)
def screw_driving(t):
    p = inout(seg(t, .06, .8))
    y, turns = 236 + 144 * p, 5 * p
    wood = board(40, 380, 320, 92, 10, 2) + board(40, 476, 320, 98, 10, 9, "#BF8748", "#8F5C2B")
    bore = rect(182, 380, 36, 176, 6, "#7E5226") if p < .999 else ""
    seat = path("M156 380H244L218 414H182Z", "#7E5226")
    screw = path(f"M184 {y + 30}H216V{y + 142}L200 {y + 174} 184 {y + 142}Z", LIGHT)
    screw += clip(path(f"M172 {y + 34}H228V{y + 142}L200 {y + 176} 172 {y + 142}Z", "#000"), "".join(line(174, y + 40 + 24 * (i + turns % 1) + 7, 226, y + 40 + 24 * (i + turns % 1) - 7, MID, 9) for i in range(-1, 6)))
    screw += path(f"M156 {y}H244L217 {y + 34}H183Z", PALE) + dark(f"M206 {y}H244L217 {y + 34}H206Z", .16)
    wide = 8 + 14 * abs(cos(pi * turns))
    driver = rect(191, y - 98, 18, 88, 0, LIGHT) + path(f"M191 {y - 26}H209L{200 + wide:.1f} {y - 8}V{y + 6}H{200 - wide:.1f}V{y - 8}Z", MID)
    grip = f"M182 {y - 92}H218L238 {y - 112}V{y - 176}Q238 {y - 206} 200 {y - 206}Q162 {y - 206} 162 {y - 176}V{y - 112}Z"
    ribs = "".join(line(200 + 38 * sin(a), y - 178, 200 + 38 * sin(a), y - 114, RUST, 10 * cos(a) + 2) for i in range(6) for a in [2 * pi * (turns + i / 6)] if cos(a) > .1)
    driver += path(grip, ORANGE) + clip(path(grip, "#000"), ribs + dim(222, y - 210, 30, 130, 0, .16)) + rect(180, y - 100, 40, 14, 5, STEEL)
    return svg(400, 600, wood + seat + bore + screw + driver)


@graphic("wrench_nut", "Klucz i nakrętka", "objects", "loop", rest=.2, tags="klucz nakrętka dokręcić śruba naprawa", scale=.28, x=.27)
def wrench_nut(t):
    turn = -30 + 60 * inout(seg(t, .06, .46)) - 60 * inout(seg(t, .6, .86))
    off = 66 * (inout(seg(t, .47, .59)) - inout(seg(t, .87, .99)))
    nut = 60 * inout(seg(t, .06, .46))
    cx, cy = 150, 250
    plate = circle(cx, cy, 112, DARK) + circle(cx, cy, 90, STEEL)
    nuts = poly(hexagon(cx, cy, 70, nut + 30), BRASS, BRASS, 8) + clip(poly(hexagon(cx, cy, 72, nut + 30), "#000"), path(arc(cx, cy, 57, 0, 359.9), None, "#F2CB74", 10)) + circle(cx, cy, 36, BRASS_DARK) + circle(cx, cy, 29, LIGHT) + path(arc(cx, cy, 17, 0, 359.9), None, MID, 7)
    jaw = "M8 -65H-62C-76 -65 -84 -76 -78 -88C-56 -122 30 -140 74 -92C94 -70 104 -40 146 -32H286C296 -60 326 -66 346 -48C362 -30 362 30 346 48C326 66 296 60 286 32H146C104 40 94 70 74 92C30 140 -56 122 -78 88C-84 76 -76 65 -62 65H8C28 65 66 40 66 0C66 -40 28 -65 8 -65Z"
    spanner = path(jaw, LIGHT) + path("M146 6H290V32H146C104 40 94 70 74 92C30 140 -56 122 -78 88C-30 104 40 100 66 62C88 30 110 8 146 6Z", "#000", fill_opacity=.15) + circle(324, 0, 19, STEEL) + rect(164, -13, 104, 26, 13, ORANGE)
    return svg(610, 540, group(plate + nuts + group(group(spanner, off), cx, cy, turn=turn), 0, 20))


@graphic("angle_grinder", "Szlifierka i iskry", "objects", "loop", rest=.3, tags="szlifierka iskry cięcie stal metal", scale=.34, x=.22, y=.08)
def angle_grinder(t):
    cx, cy, noise = 300, 212, random.Random(11)
    bar = rect(150, 312, 460, 70, 8, MID) + rect(150, 312, 460, 16, 8, LIGHT) + rect(cx - 9, 306, 18, 32, 4, STEEL)
    disc = circle(cx, cy, 112, "#5D6873") + circle(cx, cy, 112, None, "#39434D", 10) + "".join(path(arc(cx, cy, 82, a + 60 * t, a + 60 * t + 26), None, "#7E8994", 12) for a in range(0, 360, 60)) + circle(cx, cy, 52, YELLOW) + "".join(butt(path(arc(cx, cy, 40, a + 60 * t, a + 60 * t + 30), None, STEEL, 14)) for a in range(0, 360, 60)) + circle(cx, cy, 24, LIGHT) + poly(hexagon(cx, cy, 13, 60 * t), DARK)
    guard = path("M" + "%.1f %.1f" % at(cx, cy, 128, -70) + "A128 128 0 0 1 " + "%.1f %.1f" % at(cx, cy, 128, 92) + "L" + "%.1f %.1f" % at(cx, cy, 78, 92) + "A78 78 0 0 0 " + "%.1f %.1f" % at(cx, cy, 78, -70) + "Z", DARK) + shine(arc(cx, cy, 112, -58, -8), 9, .35)
    body = path("M352 170H398L420 154H560Q604 154 604 206Q604 258 560 258H420L398 246H352Z", ORANGE) + path("M352 224H604Q596 258 560 258H420L398 246H352Z", "#000", fill_opacity=.18) + "".join(line(500 + 24 * i, 184, 500 + 24 * i, 216, RUST, 10) for i in range(3)) + rect(424, 144, 58, 18, 8, STEEL) + rect(596, 192, 32, 28, 8, STEEL) + rect(384, 160, 20, 92, 5, STEEL)
    sparks = glow(cx - 6, 316, 74, "#FFD36B", .9)
    for i in range(30):
        p, turn, speed = (t + noise.random()) % 1, noise.uniform(2, 38) * pi / 180, noise.uniform(220, 344)
        spot = lambda q: (cx - 10 - speed * q * cos(turn), 314 - speed * q * sin(turn) * .55 + 96 * q * q * (1 + .5 * FALL[i]))
        (x1, y1), (x2, y2) = spot(max(0, p - .18)), spot(p)
        sparks += line(x1, y1, x2, y2, mix("#FFF3C4", ORANGE, p * 1.1), 12 - 6 * p, opacity=f"{min(1, 4 * (1 - p)):.2f}")
    return svg(740, 470, group(bar + disc + guard + body + sparks, 84, 10))


@graphic("welding_arc", "Spawanie", "objects", "whole", rest=.6, tags="spawanie spaw łuk łączyć stal", ways=("Spawa", "Cofa się"), scale=.34, x=.2, y=.06)
def welding_arc(t):
    x, y = lerp(96, 470, t), 340
    flick = .5 + .28 * sin(2 * pi * 13 * t) + .22 * sin(2 * pi * 23 * t + 1)
    plates = rect(30, 238, 520, 100, 10, MID) + rect(30, 238, 520, 14, 7, LIGHT) + rect(30, 342, 520, 116, 10, DARK) + "".join(circle(a, b, 13, STEEL) for a, b in ((70, 420), (510, 420), (510, 284)))
    bead = "".join(ellipse(a, y, 15, 22, mix(mix("#B6C0C9", ORANGE, 1 - (x - a) / 110), "#FFF0B8", 1 - (x - a) / 34), mix("#75808B", RUST, 1 - (x - a) / 110), 5) for a in range(86, int(x) + 1, 14))
    torch = group(path("M-15 -34L-24 -104H24L15 -34Z", BRASS) + path("M4 -34L7 -104H24L15 -34Z", "#000", fill_opacity=.18) + rect(-6, -40, 12, 22, 3, ORANGE) + rect(-30, -184, 60, 88, 14, STEEL) + rect(-30, -184, 18, 88, 9, DARK) + path("M0 -178C0 -236 28 -262 84 -266", None, ORANGE, 42) + path("M84 -266H112", None, STEEL, 30), x, y, turn=14)
    arc_ = glow(x, y, 104 + 30 * flick, "#9FE0FF", .95) + "".join(line(*at(x, y, 26, a + 40 * flick), *at(x, y, 50 + 34 * ((i * .37 + 5 * t) % 1), a + 40 * flick), YELLOW if i % 2 else WHITE, 9) for i, a in enumerate((-150, -105, -66, -20, 66, 105, 150))) + circle(x, y - 2, 22 + 9 * flick, "#FFFFFF")
    return svg(690, 490, plates + bead + torch + arc_)


@graphic("soldering_iron", "Lutownica", "objects", "once", length=2, rest=.6, tags="lutownica cyna elektronika połączenie kabel", scale=.3, x=.26, y=.06)
def soldering_iron(t):
    come, melt, leave = inout(seg(t, 0, .2)), inout(seg(t, .22, .62)), inout(seg(t, .7, .92))
    away = (1 - come) * 60 + leave * 52
    pcb = rect(40, 398, 480, 66, 12, "#1F7A4D") + rect(40, 398, 480, 14, 7, "#38A06B") + "".join(rect(x, 388, 60, 14, 5, BRASS) for x in (74, 426)) + rect(202, 386, 156, 16, 6, BRASS)
    pin = rect(268, 300, 24, 190, 8, LIGHT) + rect(282, 300, 10, 190, 5, "#000", fill_opacity=.18)
    hot = seg(t, .22, .4) * (1 - .75 * seg(t, .72, .95))
    w, h = 14 + 62 * melt, 84 * melt
    solder = path(f"M{280 - w} 388C{280 - w * .5} {384 - h * .1} {280 - 14} {388 - h * .55} {280 - 12} {388 - h}H{280 + 12}C{280 + 14} {388 - h * .55} {280 + w * .5} {384 - h * .1} {280 + w} 388Z", mix("#DCE4EA", "#FFC48A", .35 * hot)) + (shine(f"M{280 - w * .55} 376Q{280 - 26} {388 - h * .3} {280 - 22} {388 - h * .6}", 9, .95) if melt > .3 else "") if melt > .02 else ""
    iron = group(path("M0 0L-13 -26V-84H13V-26Z", BRASS) + rect(-22, -150, 44, 70, 6, LIGHT) + dim(8, -150, 14, 70, 4) + rect(-34, -166, 68, 22, 8, STEEL) + path("M-30 -164L-24 -300Q-22 -318 0 -318Q22 -318 24 -300L30 -164Z", ORANGE) + path("M8 -164L8 -318Q22 -318 24 -300L30 -164Z", "#000", fill_opacity=.18), 256 - away, 378 - away * .7, turn=-50)
    end = (306 + 60 * leave + 50 * (1 - come), 372 - 40 * leave - 40 * (1 - come))
    wire = path(f"M{end[0]:.1f} {end[1]:.1f}C{end[0] + 60:.1f} {end[1] - 60:.1f} {end[0] + 50:.1f} {end[1] - 150:.1f} 440 {170 + 20 * melt:.1f}S520 110 500 50", None, LIGHT, 14)
    fume = group(smoke(330, 296, 2 * t, 150), opacity=seg(t, .26, .36) * (1 - seg(t, .8, .95))) if .26 < t < .95 else ""
    return svg(620, 500, group(pin + pcb + solder + wire + iron + fume, 60))


@graphic("wood_plane", "Strug i wiór", "objects", "once", length=1.8, tags="strug heblować wiór gładko stolarka", ways=("Struga", "Cofa się"), scale=.36, x=.2, y=.12)
def wood_plane(t):
    p = inout(seg(t, .06, .86))
    x = lerp(262, 62, p)
    cut = x + 147
    plank = board(30, 340, 640, 84, 10, 8) + (rect(cut, 338, 670 - cut, 16, 5, WOOD_LIGHT))
    base = path("M0 -34Q0 -46 12 -46H88L104 -34H214L240 -46H300Q316 -46 316 -30V0H0Z", MID) + rect(0, -14, 316, 14, 4, LIGHT) + path("M96 -40C130 -96 206 -92 236 -40Z", DARK)
    knob = path("M34 -46C36 -66 18 -76 22 -98C26 -118 70 -118 74 -98C78 -76 60 -66 62 -46Z", ORANGE) + path("M52 -46C54 -70 62 -84 56 -112C72 -108 78 -96 72 -84C66 -72 60 -64 62 -46Z", "#000", fill_opacity=.18)
    iron = path("M112 -10L186 -150 212 -136 140 -10Z", LIGHT) + path("M142 -52L186 -134 206 -124 164 -48Z", BRASS)
    tote = path("M222 -44C230 -84 218 -112 206 -132C214 -156 244 -156 254 -138C262 -118 276 -96 270 -44Z", ORANGE) + path("M250 -44C258 -86 246 -116 240 -148C250 -146 252 -142 254 -138C262 -118 276 -96 270 -44Z", "#000", fill_opacity=.18)
    curl = ""
    if p > .02:
        spots, length = [(120, -14), (114, -50), (108, -104)], 60 + 560 * p
        r0, a, r = 16, 0.0, 58.0 * min(1, .35 + p)
        cx, cy = 108 - r, -104
        walked = 60
        while walked < length and r > 11:
            a += .16
            r -= .52
            walked += r * .16
            spots.append((cx + r * cos(-a), cy + r * sin(-a)))
        curl = path(open_line(spots), None, WOOD_DARK, 19) + path(open_line(spots), None, WOOD_LIGHT, 12)
    return svg(700, 460, plank + group(tote + iron + base + curl + knob, x, 340, scale=1.25))


@graphic("sanding_block", "Szlifowanie papierem", "objects", "backForth", length=1.8, rest=.6, tags="papier ścierny szlifować gładkie wykończenie pył", scale=.34, x=.2)
def sanding_block(t):
    x, noise = lerp(40, 412, inout(t)), random.Random(6)
    rough = rect(30, 90, 580, 320, 18, "#A87646")
    marks = "".join(line(a, b, a + noise.uniform(20, 70), b + noise.uniform(-14, 14), ("#7E5229", "#C99A68")[i % 2], 8) for i in range(46) for a, b in [(noise.uniform(46, 520), noise.uniform(112, 388))])
    grain = "".join(path(d, None, "#D9A768", 9) for d in ("M30 150C180 130 300 176 610 146", "M30 208C120 214 190 176 300 200S500 226 610 204", "M30 296C200 316 240 268 380 290S540 300 610 288", "M30 354C200 340 380 372 610 350")) + ellipse(212, 250, 46, 17, None, "#D9A768", 9) + ellipse(212, 250, 16, 5, "#D9A768")
    smooth = clip(rect(30, 90, max(0, x + 80 - 30), 320, 18, "#000"), rect(30, 90, 580, 320, 18, "#EFC58C") + grain + path("M60 90H130L60 250H30V150Z", "#FFF", fill_opacity=.35))
    dust = "".join(circle(x + 178 + 34 * noise.random() * abs(sin(3 * pi * t + i)), 130 + 240 * noise.random(), 6 + 5 * noise.random(), "#F6DDB4") for i in range(9))
    block = rect(x, 122, 168, 256, 10, "#8B4A24") + rect(x + 8, 114, 152, 256, 18, ORANGE) + rect(x + 112, 114, 48, 256, 18, "#000", fill_opacity=.15) + "".join(rect(x + 30, yy, 108, 18, 9, RUST) for yy in (186, 232, 278)) + shine(f"M{x + 30} 138H{x + 96}", 12, .5)
    return svg(640, 500, rough + clip(rect(30, 90, 580, 320, 18, "#000"), marks) + smooth + dust + block)


@graphic("paint_roller", "Wałek malarski", "objects", "once", length=1.6, tags="wałek malować farba ściana kolor", ways=("Maluje", "Zmywa"), scale=.6, y=.1)
def paint_roller(t):
    p = inout(seg(t, .04, .86))
    x, noise = lerp(64, 666, p), random.Random(9)
    edge = [(34 + noise.uniform(-12, 14), 44 + 17 * i) for i in range(10)]
    upper = [(a, 40 + 5 * sin(a / 37) + 3 * sin(a / 11)) for a in range(46, int(x), 12)]
    band = poly([*upper, (x, 40), (x, 200), *[(a, 200 + 5 * sin(a / 29) + 3 * sin(a / 13)) for a, _ in upper[::-1]], *edge[::-1]], ORANGE) if p > .01 else ""
    streaks = "".join(line(70 + d, y, max(70 + d, x - 40 - d), y, RUST, 7, stroke_opacity=.4) for y, d in ((84, 30), (126, 90), (168, 10)) if x > 190)
    frame = path(f"M{x} 30V22Q{x} 14 {x + 10} 14H{x + 60}Q{x + 74} 14 {x + 74} 28V208Q{x + 74} 222 {x + 60} 226L{x + 30} 236Q{x + 16} 242 {x + 16} 256V280", None, MID, 15)
    sleeve = rect(x - 38, 30, 76, 180, 14, "#FF8A47")
    nap = "".join(line(x + 38 * sin(a), 44, x + 38 * sin(a), 196, RUST, 9 * cos(a) + 1, stroke_opacity=.55) for i in range(7) for a in [2 * pi * (i / 7 + 2.4 * p)] if cos(a) > .12)
    roll = sleeve + clip(rect(x - 38, 30, 76, 180, 14, "#000"), nap + dim(x + 14, 30, 24, 180)) + rect(x - 30, 22, 60, 14, 6, STEEL) + rect(x - 30, 204, 60, 14, 6, STEEL)
    handle = path(f"M{x + 2} 268H{x + 30}L{x + 38} 372Q{x + 38} 390 {x + 16} 390Q{x - 6} 390 {x - 6} 372Z", STEEL) + path(f"M{x + 8} 286H{x + 14}L{x + 12} 366", None, MID, 9)
    return svg(800, 410, band + streaks + frame + roll + handle)


@graphic("paint_brush", "Pędzel i lakier", "objects", "once", length=1.6, tags="pędzel lakier olej malowanie drewno", ways=("Maluje", "Cofa się"), scale=.38, x=.18, y=.08)
def paint_brush(t):
    p = inout(seg(t, .04, .88))
    x = lerp(120, 540, p)
    grain = lambda c: "".join(path(d, None, c, 9) for d in ("M52 318C200 300 300 336 706 312", "M52 360C160 372 230 340 330 358S600 380 706 360", "M52 406C240 424 420 392 706 410"))
    plank = rect(40, 280, 680, 160, 14, "#E3BC88") + grain("#C99A60")
    noise = random.Random(4)
    ends = [(x - 6 + noise.uniform(-10, 12), 296 + 13 * i) for i in range(10)]
    wet = clip(poly([(66, 294), (54, 340), (62, 380), (56, 420), *ends[::-1]], "#000"), rect(40, 280, 680, 160, 14, "#9A4F1C") + grain("#6F3510") + rect(40, 300, 680, 14, 7, "#FFF", fill_opacity=.5) + rect(40, 322, 300, 7, 3, "#FFF", fill_opacity=.35))
    bristle = path("M-50 -96H50L44 -30C36 -8 14 2 -18 4C-44 6 -66 2 -78 -4C-60 -30 -52 -60 -50 -96Z", "#4B3524") + path("M-78 -4C-68 -18 -61 -34 -57 -50C-20 -34 20 -34 46 -46L44 -30C36 -8 14 2 -18 4C-44 6 -66 2 -78 -4Z", "#8A4315") + path("M-24 -90L-36 -24M6 -90L0 -22M30 -90L26 -30", None, "#6B4E37", 7)
    brush = bristle + rect(-58, -150, 116, 60, 6, LIGHT) + dim(22, -150, 36, 60, 6) + line(-52, -132, 52, -132, MID, 7) + path("M-52 -150C-50 -186 -22 -190 -20 -226L-16 -298Q-14 -316 0 -316Q14 -316 16 -298L20 -226C22 -190 50 -186 52 -150Z", ORANGE) + path("M10 -150C14 -200 6 -260 6 -315Q14 -314 16 -298L20 -226C22 -190 50 -186 52 -150Z", "#000", fill_opacity=.18) + circle(0, -290, 7, STEEL)
    return svg(760, 470, plank + (wet if p > .01 else "") + group(brush, x + 10, 372 - 6 * sin(3 * pi * p), turn=16))


@graphic("glue_bottle", "Klejenie", "objects", "once", length=2.2, rest=.36, tags="klej skleić łączenie stolarka spoina", ways=("Skleja się", "Rozkleja się"), scale=.32, x=.24, y=.06)
def glue_bottle(t):
    lay, close, squeeze = inout(seg(t, .04, .48)), inout(seg(t, .56, .76)), out(seg(t, .74, .9))
    x = lerp(84, 402, lay) + 134 * inout(seg(t, .46, .58))
    lower = board(40, 376, 400, 84, 10, 3)
    top = lerp(36, 292, close)
    upper = board(40, top, 400, 84, 10, 12, "#C98F50", "#94602F")
    thick = lerp(22, 5, seg(t, .7, .78))
    bead = ""
    if lay > .01:
        end = min(lerp(84, 402, lay), 402)
        bead = path(f"M76 377Q{70} {377 - thick} {84} {377 - thick}" + "".join(f"q9 {-5 if i % 2 else 3} 18 0" for i in range(int((end - 84) / 18))) + f"H{end}Q{end + 14} {377 - thick} {end + 6} 377Z", "#F8E2A4")
    drops = ""
    if squeeze > 0: drops += rect(46, 370, 388, 11, 5, "#F8E2A4") + "".join(path(f"M{c - 15} 374H{c + 15}C{c + 13} {374 + 26 * squeeze * k:.1f} {c + 11} {374 + 44 * squeeze * k:.1f} {c} {376 + 46 * squeeze * k:.1f}C{c - 11} {374 + 44 * squeeze * k:.1f} {c - 13} {374 + 26 * squeeze * k:.1f} {c - 15} 374Z", "#F8E2A4") for c, k in ((132, .7), (250, 1.1), (352, .5)))
    lift = 26 * inout(seg(t, .46, .56))
    bottle = path("M0 0L-9 -8L-20 -58H20L9 -8Z", RED) + rect(-34, -80, 68, 28, 8, RED) + dim(12, -80, 22, 28, 6) + path("M-34 -80H34C38 -104 64 -108 64 -136V-214Q64 -236 42 -236H-42Q-64 -236 -64 -214V-136C-64 -108 -38 -104 -34 -80Z", YELLOW) + path("M30 -84L34 -80C38 -104 64 -108 64 -136V-214Q64 -236 42 -236H30Z", "#000", fill_opacity=.15) + rect(-64, -206, 128, 62, 0, WHITE) + path("M0 -148C-10 -148 -18 -156 -18 -166C-18 -178 -4 -186 0 -200C4 -186 18 -178 18 -166C18 -156 10 -148 0 -148Z", ORANGE) + shine("M-46 -120V-136", 10, .6)
    return svg(670, 500, bead + lower + (upper if close == 0 else "") + group(bottle, x, 352 - lift, turn=12) + (upper if close > 0 else "") + drops)


@graphic("bench_vise", "Imadło", "objects", "once", length=1.6, tags="imadło zacisnąć trzymać docisk stół", ways=("Zaciska", "Luzuje"), scale=.3, x=.26, y=.1)
def bench_vise(t):
    p = inout(seg(t, .06, .8))
    gap = 62 * (1 - p)
    bench = rect(30, 424, 580, 44, 12, WOOD) + rect(30, 424, 580, 12, 6, WOOD_LIGHT)
    base = path("M328 424V398H350C366 380 366 360 360 340H508V352C506 372 516 384 530 398H552V424Z", DARK) + "".join(rect(a, 384, 30, 18, 6, LIGHT) for a in (334, 516))
    fixed = path("M330 196H396V240C396 262 412 268 450 268H512Q540 268 540 296V322Q540 350 512 350H330Z", ORANGE) + path("M330 318H540V322Q540 350 512 350H330Z", "#000", fill_opacity=.2) + rect(330, 184, 24, 82, 4, PALE) + shine("M424 288H500", 11, .45)
    slide = rect(196 - gap, 286, 150 + gap, 44, 6, MID) + rect(196 - gap, 286, 150 + gap, 12, 5, LIGHT)
    moving = path("M224 196H160V240C160 262 148 270 132 280Q120 288 120 300V326Q120 350 144 350H224Z", ORANGE) + path("M124 326H224V350H144Q124 350 124 326Z", "#000", fill_opacity=.2) + rect(200, 184, 24, 82, 4, PALE)
    screw = rect(72, 294, 52, 30, 0, LIGHT) + "".join(line(80 + 14 * i, 296, 86 + 14 * i, 322, MID, 6) for i in range(4)) + rect(52, 284, 32, 50, 10, DARK)
    a = 2 * pi * 2 * p + .35
    long, side = 104 * cos(a), .5 + .5 * sin(a)
    bar = line(68, 309 - long, 68, 309 + long, mix(MID, LIGHT, side), 15) + circle(68, 309 - long, 15, mix(DARK, MID, side)) + circle(68, 309 + long, 15, mix(DARK, MID, side))
    piece = rect(224, 96, 106, 190, 6, WOOD_LIGHT) + path("M250 104V276M282 104C276 150 288 220 282 276M308 104V276", None, WOOD, 8) + rect(224, 96, 106, 12, 5, "#FFF", fill_opacity=.4)
    return svg(680, 500, group(bench + slide + base + piece + fixed + group(moving + screw + bar, -gap), 36))


# MARK: Measuring

@graphic("tape_measure", "Miarka zwijana", "objects", "once", tags="miarka zmierzyć długość centymetr wymiar", ways=("Wysuwa się", "Zwija się"), scale=.42, y=.15)
def tape_measure(t):
    p = back(seg(t, .1, .7), .7) if t > .1 else 0
    end = 280 + 470 * p
    blade = clip(rect(230, 200, 560, 60, 0, "#000"), rect(200, 208, end - 200, 46, 4, YELLOW) + dim(200, 242, end - 200, 12, 0, .15) + "".join(line(end - 12 * i, 210, end - 12 * i, 238 if i % 10 == 0 else 228 if i % 5 == 0 else 219, BLACK if i % 10 else RED, 5) for i in range(1, 44)) + "".join(label(end - 120 * i - 8, 249, i * 10, 25, BLACK, "end") for i in range(1, 5)))
    hook = rect(end - 26, 204, 32, 14, 4, LIGHT) + rect(end - 4, 204, 14, 78, 5, LIGHT)
    case = path("M40 116Q40 34 122 34H176Q250 34 250 108V200H262V262H72Q40 262 40 230Z", ORANGE) + path("M40 222V230Q40 262 72 262H262V222Z", "#000", fill_opacity=.2) + path("M72 120Q72 62 128 62H168Q220 62 220 114V196Q220 214 202 214H90Q72 214 72 196Z", STEEL)
    turn = -200 * p
    coil = circle(146, 138, 56, YELLOW) + circle(146, 138, 41, None, "#C98F00", 6) + group("".join(line(146, 138, *at(146, 138, 27, a), STEEL, 11) for a in (0, 120, 240)), turn=turn, about=(146, 138)) + circle(146, 138, 11, STEEL)
    return svg(800, 300, blade + hook + case + coil + rect(180, 24, 52, 18, 8, STEEL) + shine("M58 130Q58 52 120 50", 9, .5))


@graphic("caliper", "Suwmiarka", "objects", "once", tags="suwmiarka pomiar dokładnie średnica milimetr", ways=("Zaciska się", "Rozsuwa się"), scale=.36, x=.18)
def caliper(t):
    p = inout(seg(t, .08, .72))
    x = 262 + 118 * (1 - p)
    beam = rect(60, 118, 610, 64, 6, LIGHT) + rect(60, 118, 610, 14, 5, WHITE, fill_opacity=.7) + "".join(line(140 + 13 * i, 180, 140 + 13 * i, 148 if i % 10 == 0 else 156 if i % 5 == 0 else 164, STEEL, 5) for i in range(40))
    fixed = path("M60 118H132V330C132 374 118 398 100 410C92 340 60 320 60 260Z", LIGHT) + path("M112 182H132V330C132 374 118 398 100 410C110 340 112 250 112 182Z", "#000", fill_opacity=.18) + path("M84 118L112 40L124 118Z", LIGHT)
    s = x - 132
    slider = path("M132 104H310V206H232C216 218 212 250 212 280C212 340 176 340 164 410C146 398 132 374 132 330Z", ORANGE) + path("M132 206H232C216 218 212 250 212 280C212 340 176 340 164 410C158 340 156 250 156 206Z", "#000", fill_opacity=.14) + path("M140 104L152 40L182 104Z", ORANGE) + rect(150, 142, 142, 46, 4, PALE) + "".join(line(162 + 11.8 * i, 186, 162 + 11.8 * i, 160 if i % 5 == 0 else 170, STEEL, 5) for i in range(11)) + rect(240, 84, 38, 24, 8, STEEL) + path("M254 206H300Q300 232 276 232Q256 232 254 206Z", STEEL)
    c, y = 197, 292
    part = circle(c, y, 65, BRASS) + circle(c, y, 50, None, "#F0C976", 10) + circle(c, y, 26, STEEL)
    return svg(700, 440, back_plate(beam + fixed, 8) + part + group(slider, s))


@graphic("spirit_level", "Poziomica", "objects", "once", length=1.6, tags="poziomica równo prosto bąbelek krzywo", ways=("Poziomuje się", "Przechyla się"), scale=.42)
def spirit_level(t):
    turn = -11 * (1 - (settle(seg(t, .08, .78)) if t > .08 else 0))
    slow = -11 * (1 - (settle(seg(t, .14, .9)) if t > .14 else 0))
    bubble = 400 + clamp(-slow * 7, -60, 60)
    body = rect(30, 150, 740, 104, 14, YELLOW) + rect(30, 150, 740, 20, 8, "#FFDB6B") + rect(30, 234, 740, 20, 8, "#C98F00") + "".join(rect(a, 150, 26, 104, 8, STEEL) for a in (30, 744)) + "".join(circle(a, 202, 36, STEEL) + circle(a, 202, 25, "#B8F03A") for a in (140, 660))
    body += "".join(circle(a + 4, 194, 9, "#F2FFD0") for a in (140, 660))
    vial = rect(296, 148, 208, 84, 14, STEEL) + rect(312, 164, 176, 52, 26, "#B8F03A") + rect(312, 194, 176, 22, 11, "#000", fill_opacity=.12) + ellipse(bubble, 188, 29, 17, "#F4FFDC") + ellipse(bubble - 9, 183, 9, 5, WHITE) + line(364, 166, 364, 214, STEEL, 7) + line(436, 166, 436, 214, STEEL, 7)
    ok = seg(t, .84, .92)
    return svg(800, 400, group(body + vial, turn=turn, about=(400, 202)))


@graphic("pressure_gauge", "Manometr", "objects", "once", length=1.8, tags="ciśnienie manometr wskaźnik za dużo pompa", ways=("Rośnie", "Spada"), scale=.24, x=.3)
def pressure_gauge(t):
    p, q = inout(seg(t, .06, .58)), seg(t, .55, .9)
    turn = lerp(-128, 104, p) + 7 * sin(2 * pi * 7 * q) * (1 - q) * (0 < q < 1)
    body = rect(216, 410, 68, 30, 6, BRASS_DARK) + poly([(204, 436), (296, 436), (296, 462), (278, 476), (222, 476), (204, 462)], BRASS) + rect(262, 410, 22, 60, 0, "#000", fill_opacity=.15)
    body += circle(250, 228, 200, DARK) + butt(path(arc(250, 228, 188, 45, 215), None, "#000", 24, stroke_opacity=.2)) + circle(250, 228, 166, WHITE)
    body += butt(path(arc(250, 228, 134, -130, 24), None, GREEN, 30) + path(arc(250, 228, 134, 24, 72), None, YELLOW, 30) + path(arc(250, 228, 134, 72, 130), None, RED, 30))
    body += "".join(line(*at(250, 228, 112, a), *at(250, 228, 92 if i % 2 == 0 else 100, a), STEEL, 9) for i, a in enumerate(range(-130, 131, 26)))
    needle = group(path("M241 262L245 108Q250 96 255 108L259 262Z", STEEL), turn=turn, about=(250, 228))
    return svg(500, 500, body + needle + circle(250, 228, 23, ORANGE) + circle(250, 228, 8, WHITE) + shine(arc(250, 228, 183, -66, -24), 13, .45))


@graphic("multimeter", "Miernik elektryczny", "objects", "once", length=1.8, tags="miernik napięcie prąd pomiar sprawdzić", scale=.3, x=.26)
def multimeter(t):
    touch = inout(seg(t, .08, .34))
    value = "0.00" if t < .36 else "18.3" if t < .42 else "9.61" if t < .48 else "13.8" if t < .54 else "11.9" if t < .62 else "12.6"
    away = 1 - touch
    body = rect(40, 40, 250, 420, 34, ORANGE) + rect(58, 58, 214, 384, 22, STEEL) + rect(78, 78, 174, 104, 12, "#CFE3B4" if t < .36 else "#D9F5B0") + label(238, 156, value, 64, "#22301A", "end")
    dial = circle(165, 280, 66, DARK) + "".join(line(*at(165, 280, 80, a), *at(165, 280, 88, a), WHITE if a else YELLOW, 9) for a in range(-120, 121, 40)) + group(rect(151, 222, 28, 116, 14, MID) + line(165, 232, 165, 252, ORANGE, 9), about=(165, 280))
    ports = circle(118, 402, 18, RED) + circle(212, 402, 18, BLACK) + circle(212, 402, 18, None, MID, 6)
    # the battery that is measured
    cell = rect(382, 356, 212, 104, 14, DARK) + rect(382, 356, 212, 34, 12, YELLOW) + rect(410, 334, 36, 26, 5, LIGHT) + rect(530, 334, 36, 26, 5, LIGHT) + path("M416 424H440M428 412V436M536 424H560", None, WHITE, 9)
    probes = ""
    for x, color, shadow, dx, tilt in ((428, RED, "#A9201A", -26, -14), (548, "#5D6873", "#39434D", 26, 14)):
        px, py = x + dx * away * 1.2, 334 - 54 * away
        probe = path("M-5 -40H5L2 0H-2Z", LIGHT) + rect(-5, -52, 10, 44, 3, LIGHT) + rect(-20, -62, 40, 14, 6, shadow) + path("M-14 -62L-17 -160Q-16 -172 0 -172Q16 -172 17 -160L14 -62Z", color) + dark("M4 -62V-172Q16 -170 17 -160L14 -62Z")
        ex, ey = px + 172 * sin(tilt * pi / 180), py - 172 * cos(tilt * pi / 180)
        start = (118, 402) if color == RED else (212, 402)
        lead = f"M{start[0]} {start[1]}C{start[0] + (60 if color == RED else 90)} {474 if color == RED else 440} 330 {470 if color == RED else 430} 330 {300 if color == RED else 330}S{ex - 40:.1f} {ey - 90:.1f} {ex:.1f} {ey:.1f}" if color == RED else f"M212 402C300 420 352 330 340 220S{ex - 60:.1f} {ey - 110:.1f} {ex:.1f} {ey:.1f}"
        probes = path(lead, None, color, 13) + probes + group(probe, px, py, turn=tilt)
    return svg(640, 500, body + dial + ports + cell + probes)


# MARK: Water, current and machines

@graphic("dripping_tap", "Cieknący kran", "objects", "loop", rest=.42, tags="kran kapie przeciek hydraulik woda", scale=.25, x=.3, y=-.05)
def dripping_tap(t):
    body = rect(20, 112, 34, 156, 10, LIGHT) + rect(42, 112, 12, 156, 5, "#000", fill_opacity=.15)
    pipe = "M50 156H250C332 156 368 196 368 262V292H290V270C290 242 276 230 246 230H50Z"
    body += path(pipe, BRASS) + path("M50 208H250C304 208 322 236 322 292H290V270C290 242 276 230 246 230H50Z", "#000", fill_opacity=.18) + shine("M72 174H244C296 174 330 194 344 232", 11, .55) + rect(278, 284, 102, 28, 9, BRASS_DARK)
    body += path("M150 156L160 112H220L230 156Z", BRASS_DARK) + rect(178, 74, 24, 48, 4, BRASS) + rect(156, 104, 68, 18, 8, BRASS) + rect(92, 46, 196, 32, 16, ORANGE) + circle(98, 62, 24, ORANGE) + circle(282, 62, 24, ORANGE) + rect(168, 36, 44, 46, 14, RUST) + shine("M104 54H156", 9, .5)
    grow, fall, splash = inout(seg(t, .0, .5)), seg(t, .5, .74) ** 2, seg(t, .74, 1)
    def drop(x, y, s): return path(f"M{x} {y - 34 * s}C{x + 8 * s} {y - 16 * s} {x + 22 * s} {y - 4 * s} {x + 22 * s} {y + 12 * s}A{22 * s} {22 * s} 0 0 1 {x - 22 * s} {y + 12 * s}C{x - 22 * s} {y - 4 * s} {x - 8 * s} {y - 16 * s} {x} {y - 34 * s}Z", WATER) + circle(x - 8 * s, y + 10 * s, 6 * s, "#D6EEFF")
    water = ""
    if t < .5 and grow > .02: water = clip(rect(250, 311, 160, 90, 0, "#000"), drop(329, 306 + 34 * grow, .45 + .65 * grow))
    elif .5 <= t < .74: water = drop(329, 340 + 104 * fall, 1.1)
    pool = ellipse(329, 456, 104, 16, WATER) + ellipse(329, 452, 74, 7, "#A9D8FF")
    if splash > 0 and splash < 1:
        pool += ellipse(329, 454, 30 + 74 * splash, 5 + 11 * splash, None, WHITE, 7, opacity=f"{1 - splash:.2f}")
        pool += "".join(circle(329 + dx * splash, 446 - 4 * h * splash * (1 - splash), 11 * (1 - .5 * splash), WATER, opacity=f"{min(1, 4 * (1 - splash)):.2f}") for dx, h in ((-84, 62), (-36, 92), (38, 84), (86, 56)))
    return svg(500, 500, pool + water + body)


@graphic("pipe_valve", "Zawór", "objects", "once", length=2, tags="zawór odkręcić przepływ rura zakręcić", ways=("Otwiera się", "Zamyka się"), scale=.27, x=.28)
def pipe_valve(t):
    p = inout(seg(t, .06, .6))
    flow = inout(seg(t, .3, .72))
    lift = 92 * p
    pipe = rect(24, 326, 452, 132, 0, MID) + rect(24, 326, 452, 20, 0, LIGHT) + rect(24, 438, 452, 20, 0, DARK) + rect(24, 346, 452, 92, 0, STEEL)
    house = path("M188 332V262Q188 236 214 236H286Q312 236 312 262V332Z", MID) + rect(212, 260, 76, 90, 0, STEEL) + rect(294, 266, 18, 66, 0, "#000", fill_opacity=.18)
    water = rect(24, 346, 214, 92, 0, WATER)
    front = 262 + 214 * flow
    if flow > 0: water += rect(236, 346 + 92 * (1 - min(1, 3 * p)), front - 236, 92 * min(1, 3 * p), 0, WATER)
    span = front if flow > 0 else 238
    ripples = clip(rect(24, 346, span - 24, 92, 0, "#000"), "".join(path(f"M{(a + 240 * max(0, t - .3)) % 520 - 60} {y}q18 -9 36 0t36 0", None, "#BFE3FF", 9) for a, y in ((0, 372), (180, 396), (330, 374), (90, 416), (430, 414))))
    gate = path(f"M222 {346 - lift}H278V{438 - lift}Q250 {452 - lift} 222 {438 - lift}Z", BRASS) + dim(262, 346 - lift, 16, 92 , 0, .2)
    gate = clip(rect(212, 240, 76, 206, 0, "#000"), gate + rect(243, 180, 14, 168 - lift, 0, LIGHT))
    flanges = "".join(rect(a, 308, 30, 168, 8, DARK) + rect(a, 308, 10, 168, 5, MID) for a in (52, 418)) + "".join(rect(a - 6, y, 42, 16, 5, LIGHT) for a in (52, 418) for y in (326, 442))
    stem = rect(238, 120, 24, 130, 4, LIGHT) + rect(204, 220, 92, 30, 8, DARK)
    spokes = "".join(line(250, 122, *at(250, 122, 84, 72 * i), "#B9241C", 17) for i in range(5))
    wheel = group(spokes + circle(250, 122, 88, None, RED, 25) + "".join(circle(*at(250, 122, 88, 72 * i), 16, RED) for i in range(5)), turn=-216 * p, about=(250, 122)) + circle(250, 122, 22, RED) + poly(hexagon(250, 122, 11), LIGHT)
    return svg(500, 500, stem + pipe + house + water + ripples + gate + flanges + wheel + shine(arc(250, 122, 90, -62, -26), 8, .45))


@graphic("blown_fuse", "Bezpiecznik", "objects", "once", length=1.6, tags="bezpiecznik zwarcie prąd awaria przepalony", ways=("Przepala się", "Wraca"), scale=.34, x=.2)
def blown_fuse(t):
    hot, broken, soot = inout(seg(t, .06, .44)), seg(t, .46, .66), inout(seg(t, .5, .84))
    y = 140
    tube = rect(120, 72, 400, 136, 20, mix("#CFE0EA", "#8E8D89", soot), fill_opacity=.72)
    wire = mix(mix("#6D7780", "#FF3B14", min(1, 1.6 * hot)), "#FFE9A0", seg(hot, .6, 1))
    if t > .46: wire = mix("#FFE9A0", "#4A4F55", seg(t, .5, .74))
    left, right = f"M130 {y}H206C236 {y} 236 {y + 26} 262 {y + 20}", f"M510 {y}H434C404 {y} 404 {y - 26} 378 {y - 20}"
    middle = f"C292 {y + 10} 348 {y - 10} 378 {y - 20}"
    inside = glow(320, y, 170, "#FF8A2A", .85 * hot * (1 - broken)) if hot > 0 and broken < 1 else ""
    if broken == 0: inside += path(left + middle, None, wire, 13) + path(right, None, wire, 13)
    else:
        gap = 40 * out(broken)
        inside += clip(rect(120, 60, 190 - gap * .5, 160, 0, "#000") , path(left, None, wire, 13)) + path(right, None, wire, 13) + circle(262, y + 20, 12, wire) + circle(378, y - 20, 12, wire)
        inside += group(glow(0, 0, 100, "#141312", soot), 320, y - 6, stretch=(1.7, .9))
        if broken < 1: inside += circle(320, y, 74 * sin(pi * broken) + 4, "#FFFFFF", opacity=f"{1 - broken:.2f}") + "".join(line(*at(320, y, 20 + 30 * broken, a), *at(320, y, 34 + 60 * broken, a), YELLOW, 10, opacity=f"{1 - broken:.2f}") for a in (50, 80, 110, 230, 260, 290))
    caps = "".join(rect(a, 56, 104, 168, 16, LIGHT) + rect(a, 172, 104, 52, 14, "#000", fill_opacity=.18) + rect(b, 56, 16, 168, 6, MID) + shine(f"M{a + 20} 82H{a + 70}", 12, .8) for a, b in ((32, 120), (504, 504)))
    return svg(640, 280, back_plate(clip(rect(110, 72, 420, 136, 20, "#000"), tube + inside), 8) + shine("M160 92H470", 11, .7 - .35 * soot) + caps)


@graphic("power_plug", "Wtyczka i gniazdko", "objects", "once", tags="wtyczka podłączyć prąd gniazdko odłączyć", ways=("Podłącza się", "Odłącza się"), scale=.32, x=.22)
def power_plug(t):
    p = back(seg(t, .1, .6), .8) if t > .1 else antic(t) * 2
    x, lit = 118 * p, inout(seg(t, .6, .72))
    wall = rect(430, 30, 36, 340, 8, WOOD_LIGHT) + rect(456, 30, 10, 340, 4, WOOD) + rect(462, 66, 146, 268, 18, DARK) + rect(396, 40, 38, 292, 12, PALE) + rect(396, 40, 10, 292, 5, WHITE)
    holes = "".join(rect(400, y - 15, 176, 30, 6, STEEL) + rect(474, y - 20, 84, 40, 6, BRASS) + rect(474, y - 11, 84, 22, 4, STEEL) for y in (156, 244))
    lamp = glow(415, 82, 60, "#5CFF9A", .8 * lit) + circle(415, 82, 12, mix("#7C8790", "#22C765", lit), DARK, 6)
    pins = "".join(rect(262, y - 10, 122, 20, 8, LIGHT) + rect(262, y - 10, 44, 20, 0, STEEL) + rect(306, y + 2, 70, 8, 3, "#000", fill_opacity=.18) for y in (156, 244))
    plug = path("M-140 200H70", None, STEEL, 28) + path("M-140 194H70", None, DARK, 10) + path("M60 180Q60 168 74 166L128 156V244L74 234Q60 232 60 220Z", DARK) + "".join(line(78 + 18 * i, 176, 78 + 18 * i, 224, STEEL, 7) for i in range(3)) + path("M122 150C130 122 160 106 190 106H250Q272 106 272 128V272Q272 294 250 294H190C160 294 130 278 122 250Z", ORANGE) + path("M124 240H272V272Q272 294 250 294H190C160 294 130 278 124 240Z", "#000", fill_opacity=.18) + "".join(line(196 + 24 * i, 160, 196 + 24 * i, 240, RUST, 11) for i in range(3)) + shine("M168 128Q180 124 196 124H240", 11, .5)
    return svg(640, 400, clip(rect(24, 0, 616, 400, 0, "#000"), back_plate(wall, 10) + holes + group(pins + plug, x)) + lamp)


@graphic("engine_piston", "Tłok silnika", "objects", "loop", length=1.6, rest=.0, tags="tłok silnik napęd mechanika spalanie", scale=.34, x=.3)
def engine_piston(t):
    a, r, l, cx, cy = 2 * pi * t, 62, 180, 200, 470
    px, py = cx + r * sin(a), cy - r * cos(a)
    y = py - math.sqrt(l * l - (px - cx) ** 2)
    fire = max(0, 1 - min(t, 1 - t) * 7) if t > .5 or t < .15 else 0
    block = path("M76 110H324V360H288V146H112V360H76Z", MID) + path("M288 146H324V360H288Z", "#000", fill_opacity=.18) + "".join(rect(a_, 170 + 38 * i, 26, 18, 6, DARK) for i in range(5) for a_ in (54, 320)) + rect(76, 92, 248, 32, 8, DARK)
    case = path("M76 360H324C366 400 366 540 300 574H100C34 540 34 400 76 360Z", DARK) + path("M112 356H288V372C330 408 330 516 280 546H120C70 516 70 408 112 372Z", STEEL)
    gas = rect(112, 124, 176, 260, 0, "#39434D") + rect(112, 124, 176, max(0, y - 40 - 124), 0, mix("#5B6670", "#FF8A2A", fire)) + clip(rect(112, 124, 176, max(1, y - 160), 0, "#000"), glow(200, 130, 100, "#FFE27A", fire))
    plug = rect(186, 26, 28, 40, 6, WHITE) + rect(174, 60, 52, 26, 6, LIGHT) + rect(188, 84, 24, 46, 3, LIGHT) + path("M200 128V138", None, STEEL, 9)
    if fire > .05: plug += path("M200 126L188 148 206 150 194 172", None, WHITE, 9, opacity=f"{fire:.2f}")
    piston = rect(114, y - 42, 172, 104, 12, LIGHT) + rect(242, y - 42, 44, 104, 10, "#000", fill_opacity=.16) + "".join(rect(112, y - 28 + 22 * i, 176, 9, 3, DARK) for i in range(2)) + circle(cx, y + 26, 22, DARK)
    web = group(path("M-30 -66A30 30 0 0 1 30 -66L40 10C60 20 66 48 50 66H-50C-66 48 -60 20 -40 10Z", MID) + circle(0, 0, 26, LIGHT) + circle(0, 0, 11, STEEL), cx, cy, turn=360 * t)
    angle = math.atan2(px - cx, py - y) * -180 / pi
    rod = group(path("M-16 0L-24 180H24L16 0Z", ORANGE) + path("M4 0L6 180H24L16 0Z", "#000", fill_opacity=.18) + circle(0, 0, 25, ORANGE) + circle(0, 0, 12, STEEL) + circle(0, 180, 36, ORANGE) + circle(0, 180, 19, STEEL) + circle(0, 180, 11, LIGHT), cx, y + 26 - 26, turn=angle)
    return svg(400, 600, case + gas + clip(rect(112, 124, 176, 260, 0, "#000"), group(piston, 0, -26)) + block + web + rod + plug)


@graphic("chain_drive", "Łańcuch i zębatki", "objects", "loop", tags="łańcuch przekładnia rower napęd smarowanie", scale=.36, x=.18)
def chain_drive(t):
    pitch, n1, n2, links = 36, 24, 12, 40
    r1, r2 = pitch * n1 / (2 * pi), pitch * n2 / (2 * pi)
    low, high = 100.0, 700.0
    for _ in range(40):
        c = (low + high) / 2
        b = math.asin((r1 - r2) / c)
        if 2 * c * cos(b) + pi * (r1 + r2) + 2 * b * (r1 - r2) < links * pitch: low = c
        else: high = c
    x1, x2, y = 34 + r1 + 4, 34 + r1 + 4 + c, 200
    run = c * cos(b)
    big, small = r1 * (pi + 2 * b), r2 * (pi - 2 * b)
    def spot(s):
        """Along the chain: upper run to the right, small sprocket, lower run back, large sprocket."""
        s %= links * pitch
        if s < run: return x1 + r1 * sin(b) + s * cos(b), y - r1 * cos(b) + s * sin(b)
        s -= run
        if s < small: q = b + s / r2; return x2 + r2 * sin(q), y - r2 * cos(q)
        s -= small
        if s < run: return x2 + r2 * sin(b) - s * cos(b), y + r2 * cos(b) + s * sin(b)
        s -= run
        q = pi - b + s / r1
        return x1 + r1 * sin(q), y - r1 * cos(q)
    move = 4 * pitch * t
    def sprocket(x, r, n, first, color):
        points = []
        for i in range(n):
            for d, h in ((0, -13), (.18, -9), (.36, 9), (.5, 14), (.64, 9), (.82, -9)): points.append(at(x, y, r + h, first + (i + d) * 360 / n))
        body = poly(points, color, color, 4)
        return body
    turn1 = (pi - b + (-(2 * run + small)) / r1 + move / r1) * 180 / pi
    turn2 = (b + (-run) / r2 + move / r2) * 180 / pi
    body = sprocket(x1, r1, n1, turn1, ORANGE) + "".join(group(path("M-17 -96Q0 -106 17 -96L13 -52Q0 -47 -13 -52Z", STEEL), x1, y, turn=turn1 + 60 * i) for i in range(6)) + circle(x1, y, 36, RUST) + circle(x1, y, 19, LIGHT)
    body += sprocket(x2, r2, n2, turn2, YELLOW) + "".join(circle(*at(x2, y, 36, turn2 + 120 * i), 10, STEEL) for i in range(3)) + circle(x2, y, 17, LIGHT) + circle(x2, y, 7, STEEL)
    spots = [spot(i * pitch + move) for i in range(links)]
    outer = inner = pins = ""
    for i in range(links):
        a, b_ = spots[i], spots[(i + 1) % links]
        if i % 2: inner += line(*a, *b_, MID, 17)
        else: outer += line(*a, *b_, DARK, 22) + line(*a, *b_, "#66727D", 12)
    pins = "".join(circle(x, yy, 6, PALE) for x, yy in spots)
    return svg(math.ceil(x2 + r2 + 38), 400, back_plate(body + inner + outer, 6) + pins)


@graphic("coil_spring", "Sprężyna", "objects", "backForth", length=1, rest=.2, tags="sprężyna nacisk amortyzator siła odbicie", ways=("Ściska się", "Odpycha"), scale=.27, x=.3)
def coil_spring(t):
    p = inout(t)
    top, bottom, turns = lerp(120, 288, p), 494, 6
    step = (bottom - top) / turns
    back_ = front = ""
    for i in range(turns + 1):
        y = top + step * (i - .5)
        if i < turns: front += path(f"M92 {y + step * .5 + 2:.1f}C110 {y + step * .5 + 26 :.1f} 290 {y + step + 14:.1f} 308 {y + step:.1f}", None, LIGHT, 27) + path(f"M112 {y + step * .5 + 12:.1f}C150 {y + step * .5 + 22:.1f} 200 {y + step * .8 + 10:.1f} 240 {y + step * .85 + 11:.1f}", None, WHITE, 8, stroke_opacity=.8)
        if i > 0: back_ += path(f"M308 {y:.1f}C280 {y - 14:.1f} 130 {y + step * .5 - 22:.1f} 92 {y + step * .5:.1f}", None, "#74808C", 25)
    plate = lambda y: rect(44, y, 312, 44, 12, ORANGE) + rect(44, y + 28, 312, 16, 8, "#000", fill_opacity=.18) + shine(f"M72 {y + 13}H190", 9, .5)
    rod = rect(172, 24, 56, top - 50, 8, DARK) + rect(172, 24, 18, top - 50, 8, MID)
    inside = clip(rect(40, top - 6, 320, bottom - top + 12, 0, "#000"), back_ + front)
    return svg(400, 600, inside + rod + plate(top - 40) + plate(bottom - 4) + rect(20, 532, 360, 28, 10, DARK))


@graphic("pulley_lift", "Bloczek z ciężarem", "objects", "once", length=2, tags="bloczek podnieść ciężar lina wielokrążek", ways=("Podnosi", "Opuszcza"), scale=.34, x=.3)
def pulley_lift(t):
    p = inout(seg(t, .05, .9))
    h = 150 * p
    y1, y2, r = 122, 352 - h, 44
    def wheel(x, y, turn, color): return circle(x, y, r + 8, color) + circle(x, y, r - 8, "#000", fill_opacity=.18) + "".join(circle(*at(x, y, 22, turn + 90 * i), 8, STEEL) for i in range(4)) + circle(x, y, 10, LIGHT)
    rope = "#E9CF9C"
    xm, xf = 160, 160 + 2 * r
    ropes = path(f"M{xm - r} 50V{y2}", None, rope, 15) + path(f"M{xm + r} {y2}V{y1}", None, rope, 15) + path(f"M{xf + r} {y1}V{284 + 2 * h * .84:.1f}", None, rope, 15)
    end = 284 + 2 * h * .84
    hold = path(f"M{xf + r - 17} {end}A17 17 0 1 0 {xf + r + 17} {end}A17 17 0 1 0 {xf + r - 17} {end}", None, ORANGE, 13)
    beam = rect(40, 26, 320, 36, 8, DARK) + rect(40, 26, 320, 12, 6, MID) + rect(xm - r - 16, 54, 32, 18, 6, LIGHT)
    straps = rect(xf - 11, 56, 22, y1 - 56, 6, LIGHT)
    low = wheel(xm, y2, 60 + 195 * p, YELLOW) + butt(path(f"M{xm - r} {y2}A{r} {r} 0 0 0 {xm + r} {y2}", None, rope, 15)) + rect(xm - 11, y2 - 8, 22, 80, 8, LIGHT) + circle(xm, y2, 9, STEEL) + path(f"M{xm} {y2 + 72}L{xm - 66} {y2 + 112}M{xm} {y2 + 72}L{xm + 66} {y2 + 112}", None, MID, 11)
    cy = y2 + 108
    crate = rect(xm - 88, cy, 176, 112, 8, WOOD) + path(f"M{xm - 70} {cy + 96}L{xm + 70} {cy + 18}", None, WOOD_DARK, 20) + rect(xm - 88, cy, 176, 24, 6, WOOD_LIGHT) + rect(xm - 88, cy + 88, 176, 24, 6, WOOD_LIGHT) + rect(xm - 88, cy, 24, 112, 6, WOOD_LIGHT) + rect(xm + 64, cy, 24, 112, 6, WOOD_LIGHT) + "".join(circle(xm + a, cy + b, 5, WOOD_DARK) for a in (-76, 76) for b in (12, 100))
    high = wheel(xf, y1, 390 * p, YELLOW) + butt(path(f"M{xf - r} {y1}A{r} {r} 0 0 1 {xf + r} {y1}", None, rope, 15))
    return svg(400, 600, ropes + low + crate + high + straps + circle(xf, y1, 9, STEEL) + beam + hold)


@graphic("exploded_parts", "Rozłożone części", "objects", "once", length=1.6, tags="części budowa rozłożyć złożyć schemat", ways=("Rozkłada się", "Składa się"), scale=.46)
def exploded_parts(t):
    p = back(seg(t, .08, .72), .8) if t > .08 else 0
    y = 170
    put = lambda closed, apart: lerp(closed, apart, p)
    axis = "".join(line(a, y, a + 26, y, BLUEPRINT, 7) for a in range(30, 760, 44))
    x = put(190, 34)
    bolt = path(f"M{x} {y - 40}Q{x} {y - 52} {x + 12} {y - 52}H{x + 46}V{y + 52}H{x + 12}Q{x} {y + 52} {x} {y + 40}Z", LIGHT) + dim(x + 4, y + 20, 42, 32, 0) + line(x + 6, y - 18, x + 42, y - 18, MID, 6) + line(x + 6, y + 20, x + 42, y + 20, MID, 6) + rect(x + 46, y - 22, 280, 44, 4, LIGHT) + rect(x + 46, y + 8, 280, 14, 3, "#000", fill_opacity=.18) + clip(rect(x + 216, y - 22, 110, 44, 4, "#000"), "".join(line(x + 216 + 15 * i, y - 24, x + 224 + 15 * i, y + 24, MID, 6) for i in range(9)))
    x = put(238, 388)
    washer = rect(x, y - 66, 22, 132, 6, YELLOW) + rect(x, y + 24, 22, 42, 6, "#000", fill_opacity=.18)
    x = put(262, 434)
    housing = path(f"M{x} {y - 104}Q{x} {y - 116} {x + 12} {y - 116}H{x + 88}Q{x + 100} {y - 116} {x + 100} {y - 104}V{y - 80}H{x + 122}V{y + 80}H{x + 100}V{y + 104}Q{x + 100} {y + 116} {x + 88} {y + 116}H{x + 12}Q{x} {y + 116} {x} {y + 104}Z", ORANGE) + path(f"M{x} {y + 60}H{x + 122}V{y + 80}H{x + 100}V{y + 104}Q{x + 100} {y + 116} {x + 88} {y + 116}H{x + 12}Q{x} {y + 116} {x} {y + 104}Z", "#000", fill_opacity=.18) + "".join(line(x + 20, y + d, x + 80, y + d, RUST, 11) for d in (-84, -52, -20, 20, 52, 84)) + shine(f"M{x + 18} {y - 102}H{x + 70}", 8, .5)
    x = put(386, 594)
    bearing = rect(x, y - 76, 52, 152, 8, LIGHT) + rect(x, y - 30, 52, 60, 0, MID) + "".join(rect(x, y + d - 20, 52, 40, 0, DARK) + circle(x + 26, y + d, 18, PALE) for d in (-50, 50))
    x = put(440, 690)
    nut = rect(x, y - 54, 62, 108, 10, BRASS) + rect(x, y - 24, 62, 48, 0, "#F0C976") + dim(x, y + 24, 62, 30, 8)
    return svg(784, 340, axis + bolt + washer + housing + bearing + nut)


@graphic("toolbox", "Skrzynka z narzędziami", "objects", "once", length=1.6, tags="skrzynka narzędzia potrzebne zestaw otworzyć", ways=("Otwiera się", "Zamyka się"), scale=.34, x=.22, y=.08)
def toolbox(t):
    p = back(seg(t, .1, .7), .7) if t > .1 else 0
    q = max(p, 0)
    body = path("M176 330H464V452Q464 472 444 472H196Q176 472 176 452Z", RED) + rect(176, 440, 288, 32, 14, "#000", fill_opacity=.2) + rect(284, 382, 72, 34, 8, LIGHT) + rect(300, 392, 40, 14, 5, STEEL)
    tools = ""
    if q > .02:
        up = 120 * (1 - min(1, q * 1.1))
        spanner = path("M-13 0V-128C-40 -140 -46 -176 -26 -196V-166L0 -152L26 -166V-196C46 -176 40 -140 13 -128V0Z", LIGHT)
        driver = path("M-7 0V-92H7V0Z", LIGHT) + path("M-20 -90V-164Q-20 -182 0 -182Q20 -182 20 -164V-90Q0 -78 -20 -90Z", ORANGE) + line(-6, -160, -6, -108, RUST, 7)
        hammer = rect(-9, -150, 18, 150, 4, WOOD) + path("M-42 -186H22Q42 -186 52 -160L22 -150H-42Z", LIGHT) + rect(-50, -190, 18, 44, 5, MID)
        tools = clip(rect(100, 60, 440, 274, 0, "#000"), group(group(spanner, 236, 336, -6) + group(driver, 296, 336, 0) + group(hammer, 370, 340, 5), 0, up))
    inside = rect(176, 318, 288, 20, 0, "#7E1712")
    trays = ""
    arms = ""
    # two trays on each side, carried by pairs of arms
    for side in (-1, 1):
        for k in (2, 1):
            cx = 320 + side * (72 + (50 * k + 18) * q)
            top = 330 - 62 * k - (14 * k) * q
            box = rect(cx - 72, top, 144, 63, 8, RED if k == 1 else ORANGE) + dim(cx - 72, top + 47, 144, 16, 8, .2)
            if q > .3:
                rise = min(1, (q - .3) / .5)
                goods = "".join(circle(cx + a, top - 2, 15 * rise, BRASS) for a in (-46, -16)) if k == 1 else rect(cx - 52, top - 18 * rise, 24, 26, 5, YELLOW) + rect(cx - 18, top - 26 * rise, 18, 34, 5, LIGHT) + rect(cx + 10, top - 16 * rise, 44, 24, 5, BLUEPRINT)
                if k == 1: goods += poly(hexagon(cx + 26, top - 2, 19 * rise), MID)
                box = goods + box
            trays += box
        base, far = 320 + side * 116, 320 + side * (72 + 118 * q) + side * 44
        for shift in (0, -40):
            arms += line(base + side * shift, 352, far + side * shift, 330 - 124 - 28 * q + 32, MID, 12)
        arms += circle(base, 352, 9, PALE) + circle(base - 40 * side, 352, 9, PALE)
    lids = ""
    for side in (-1, 1):
        cx = 320 + side * (144 + 118 * q)
        top = 206 - 28 * q
        lids += group(path("M0 0H144V-22Q144 -34 132 -34H24Q0 -34 0 0Z", RED) + rect(118, -44, 26, 20, 8, STEEL), stretch=(-side, 1), x=cx, y=top, turn=side * 97 * q)
    handle = ""
    if q < .98: handle = group(path("M262 172V146Q262 128 280 128H360Q378 128 378 146V172", None, STEEL, 20), opacity=1 - min(1, 3 * q), y=0)
    return svg(720, 500, group(inside + tools + body + trays + arms + lids + handle, 40, 6))


# MARK: People

@graphic("safety_goggles", "Okulary ochronne", "people", "once", tags="okulary bezpieczeństwo ochrona oczy bhp", ways=("Zakłada", "Zdejmuje"), scale=.28, x=.28)
def safety_goggles(t):
    p = back(seg(t, .1, .62), .6) if t > .1 else antic(t) * 2
    body = path("M60 476C64 404 110 388 168 372H262C300 384 336 404 344 476Z", ORANGE) + dark("M262 372C300 384 336 404 344 476H296C296 420 284 396 262 372Z")
    body += path("M156 300H262V376Q214 412 156 380Z", SKIN_DARK)
    # head in profile, looking right
    body += path("M118 200C112 110 170 62 248 66C326 68 366 112 368 172C370 186 366 196 372 208C384 232 402 248 404 262C404 272 392 274 382 276C384 286 390 292 386 302C390 310 384 318 382 324C388 352 366 364 330 362C290 360 262 350 240 332C180 330 122 290 118 200Z", SKIN)
    body += path("M112 236C76 150 116 40 236 40C300 36 344 62 356 100C320 108 280 106 252 104C252 140 244 160 226 172C230 190 222 200 212 208C204 190 180 190 178 216C178 240 190 250 204 256C200 274 190 284 176 290C140 280 120 262 112 236Z", HAIR)
    body += path("M182 224C178 194 216 188 218 216C218 236 210 252 198 252C188 250 184 238 182 224Z", SKIN_DARK) + path("M384 304Q362 308 348 302", None, "#A4553C", 9) + ellipse(338, 206, 9, 13, "#33241D") + path("M314 172Q336 158 358 170", None, HAIR, 13)
    x, y, turn = lerp(-26, 0, p), lerp(-92, 0, p), lerp(-14, 0, p)
    strap = path("M286 212C230 206 170 200 116 190", None, STEEL, 24)
    frame = "M284 174Q286 160 302 160H366Q386 160 388 178L392 226Q392 244 374 244H350Q340 244 334 238Q326 246 312 246H300Q284 246 284 230Z"
    glass = path(frame, "#7FD0FF", fill_opacity=.45) + path(frame, None, YELLOW, 15)
    shineline = seg(t, .64, .86)
    glint = clip(path(frame, "#000"), path(f"M{lerp(250, 410, shineline):.1f} 150l26 0l-34 104l-26 0Z", "#FFF", fill_opacity=.95)) if 0 < shineline < 1 else ""
    glint += shine("M306 184L302 204", 9, .9)
    return svg(500, 500, body + group(strap + glass + glint, x, y, turn, about=(250, 200)))


@graphic("worker_at_bench", "Osoba przy warsztacie", "people", "loop", length=1.4, tags="rzemieślnik praca pilnik warsztat majsterkowanie", scale=.34, x=.22, y=.08)
def worker_at_bench(t):
    move = 34 * sin(2 * pi * t)
    lean = 2.2 * sin(2 * pi * t)
    bench = rect(268, 330, 342, 34, 8, WOOD) + rect(268, 330, 342, 11, 5, WOOD_LIGHT) + rect(300, 364, 30, 112, 4, WOOD_DARK) + rect(556, 364, 30, 112, 4, WOOD_DARK) + rect(322, 420, 240, 18, 5, WOOD_DARK)
    vise = path("M404 330V300H420V258H452V300H468V258H500V300H516V330Z", DARK) + rect(448, 226, 24, 74, 4, LIGHT) + line(516, 304, 548, 304, MID, 12) + line(548, 282, 548, 326, LIGHT, 12)
    legs = path("M150 316L138 456", None, "#33475F", 46) + path("M188 316L200 456", None, "#3E5674", 46) + path("M124 470H156M190 470H224", None, "#5C3A28", 22)
    shoulder, hand = (186, 180), (330 + move, 214)
    body = path("M118 214C118 176 140 158 176 158C212 158 228 178 228 214L224 336H122Z", "#4F86C6") + dark("M190 160C216 164 228 182 228 214L224 336H198C206 280 206 210 190 160Z")
    apron = path("M170 204H226L236 390Q236 396 230 396H140Q130 396 132 386L150 262Z", ORANGE) + dark("M206 204H226L236 390Q236 396 230 396H208Z") + path("M176 204C168 186 166 172 170 160", None, RUST, 10) + rect(160, 304, 56, 42, 8, RUST) + path("M138 262H128", None, RUST, 12)
    head = rect(162, 124, 36, 48, 10, SKIN_DARK) + path("M140 96C140 60 220 58 222 98C224 104 232 112 234 118C234 124 226 124 222 126C222 146 208 158 186 158C158 158 140 136 140 96Z", SKIN) + circle(206, 104, 6, "#33241D") + path("M210 138Q218 140 222 136", None, "#A4553C", 6) + circle(166, 110, 10, SKIN_DARK) + path("M132 98C126 60 146 36 182 36C212 36 226 54 226 76L254 82Q258 92 246 92H160L156 110H140Z", STEEL) + path("M150 90H228", None, DARK, 8)
    file_ = rect(hand[0] - 10, 206, 60, 20, 8, WOOD_DARK) + rect(hand[0] + 46, 208, 170, 17, 3, MID) + "".join(line(hand[0] + 58 + 15 * i, 209, hand[0] + 66 + 15 * i, 224, DARK, 4) for i in range(10))
    e1 = joint(shoulder, hand, 92, 92, 1)
    arm = path(open_line([shoulder, e1]), None, "#6E9FD8", 38) + path(open_line([e1, hand]), None, SKIN, 27) + path(open_line([e1, (lerp(e1[0], hand[0], .3), lerp(e1[1], hand[1], .3))]), None, "#6E9FD8", 34) + circle(*hand, 18, SKIN)
    noise, dust = random.Random(8), ""
    for i in range(9):
        a, r = (t + noise.random()) % 1, noise.random()
        dust += circle(462 + 44 * (r - .5) + 16 * a, 236 + 90 * a * a, 5 + 3 * r, YELLOW, opacity=f"{min(1, 4 * a, 3 * (1 - a)):.2f}")
    return svg(640, 500, legs + bench + group(body + apron + head, turn=lean, about=(170, 330)) + vise + dust + file_ + arm)


# MARK: Marks, frame, label

@graphic("spreading_crack", "Pęknięcie", "marks", "once", tags="pęknięcie zepsute uszkodzenie słaby punkt awaria", ways=("Pęka", "Znika"), scale=.4)
def spreading_crack(t):
    main = [(268, 24), (246, 88), (286, 138), (232, 206), (264, 262), (216, 330), (248, 388), (222, 474)]
    side = [((286, 138), [(340, 164), (372, 146), (430, 188), (474, 178)], .24, 20), ((232, 206), [(176, 214), (146, 254), (92, 248), (28, 286)], .34, 22), ((264, 262), [(318, 290), (336, 334), (396, 352), (430, 408)], .44, 22), ((216, 330), [(160, 352), (142, 400), (92, 424)], .54, 18), ((146, 254), [(134, 306), (96, 330)], .5, 12), ((372, 146), [(392, 104), (440, 84)], .42, 12)]
    def crack(points, part, wide):
        if part <= 0: return []
        lengths = [math.dist(a, b) for a, b in zip(points, points[1:])]
        left, kept = part * sum(lengths), [points[0]]
        for a, b, l in zip(points, points[1:], lengths):
            if left >= l: kept.append(b); left -= l
            else:
                if left > 1: kept.append((lerp(a[0], b[0], left / l), lerp(a[1], b[1], left / l)))
                break
        if len(kept) < 2: return []
        one, two = [], []
        for i, (x, y) in enumerate(kept):
            (x0, y0), (x1, y1) = kept[max(0, i - 1)], kept[min(len(kept) - 1, i + 1)]
            d = math.hypot(x1 - x0, y1 - y0) or 1
            w = wide / 2 * (1 - i / (len(kept) - 1)) * (1.25 if i % 2 else .85 if i else .45) * min(1, .4 + part)
            one.append((x - (y1 - y0) / d * w, y + (x1 - x0) / d * w)); two.append((x + (y1 - y0) / d * w, y - (x1 - x0) / d * w))
        return one + two[::-1]
    shapes = [crack(main, out(seg(t, .04, .5)), 40)] + [crack([a, *b], out(seg(t, s, s + .3)), w) for a, b, s, w in side]
    shapes = [s for s in shapes if s]
    light = "".join(poly([(x + 5, y + 6) for x, y in s], WHITE, WHITE, 11) for s in shapes)
    return svg(500, 500, light + "".join(poly(s, "#1C1F23", "#1C1F23", 6) for s in shapes))


@graphic("blueprint_frame", "Rama rysunku", "marks", tags="projekt rysunek plan ramka techniczny", scale=1, isFullscreen=True, animation=FADE)
def blueprint_frame(t):
    c = BLUEPRINT
    body = rect(18, 18, 924, 504, 0, None, c, 4) + rect(44, 44, 872, 452, 0, None, c, 7)
    for i in range(1, 6): body += line(44 + 872 * i / 6, 18, 44 + 872 * i / 6, 44, c, 3) + line(44 + 872 * i / 6, 496, 44 + 872 * i / 6, 522, c, 3)
    for i in range(1, 4): body += line(18, 44 + 113 * i, 44, 44 + 113 * i, c, 3) + line(916, 44 + 113 * i, 942, 44 + 113 * i, c, 3)
    body += path("M480 44V62M480 496V478M44 270H62M916 270H898", None, c, 6)
    table = rect(610, 398, 306, 98, 0, "#17324F", fill_opacity=.6) + path("M610 496V398H916M610 430H916M610 463H790M790 398V496M700 430V496M790 463H916", None, c, 4)
    return svg(960, 540, back_plate(body + table, 4, .5))


@graphic("parts_tag", "Zawieszka części", "labels", tags="zawieszka część opis materiał cena", scale=.42, x=.2, y=.15)
def parts_tag(t):
    shape = "M178 62H560Q584 62 584 86V314Q584 338 560 338H178Q166 338 158 330L92 262Q84 254 84 244V156Q84 146 92 138L158 70Q166 62 178 62Z"
    card = path(shape, "#D9A868") + path("M178 62H560Q584 62 584 86V94H140L158 70Q166 62 178 62Z", "#FFF", fill_opacity=.22) + path("M116 288H584V314Q584 338 560 338H178Q166 338 158 330Z", "#000", fill_opacity=.08)
    lines = "".join(rect(216, y, w, 10, 5, "#8A5D2C") for y, w in ((146, 330), (204, 330), (262, 210)))
    eye = circle(144, 200, 34, BRASS_DARK) + circle(144, 200, 28, BRASS) + circle(144, 200, 14, STEEL)
    wire = path("M144 200C96 190 60 150 34 100C20 70 40 46 62 58C84 72 60 104 28 128", None, DARK, 11) + path("M144 200C104 206 64 182 40 142", None, MID, 11)
    return svg(620, 400, shade(card, 10, 6, .4) + lines + eye + wire)


# MARK: More

BRICKS, SOIL, SOIL_DARK, SOIL_LIGHT, LEAF, LEAF_DARK = ("#C4573A", "#D26A4B", "#B14A30"), "#6B4630", "#4A2E1E", "#8A5F43", "#4FAE57", "#2E7D3E"
BLUE, BLUE_DARK, BLUE_LIGHT = "#4F86C6", "#33619A", "#8DB7E6"


def pencil(x, y, turn=30):
    """Pencil whose tip stands on (x, y)."""
    return group(path("M0 0L-17 -46H17Z", WOOD_LIGHT) + path("M0 0L-7 -19H7Z", STEEL) + rect(-17, -226, 34, 184, 2, YELLOW) + rect(-17, -226, 11, 184, 2, "#FFDD75") + rect(6, -226, 11, 184, 2, "#D99A00") + path("M-17 -46L-11 -36L-5.5 -46L0 -36L5.5 -46L11 -36L17 -46Z", WOOD_LIGHT) + rect(-17, -250, 34, 26, 2, LIGHT) + dim(6, -250, 11, 26, 0) + rect(-17, -276, 34, 30, 9, "#F0808A"), x, y, turn)


@graphic("hard_hat", "Kask budowlany", "objects", "once", length=1.4, tags="kask budowa bhp ochrona głowa bezpieczeństwo", scale=.3, x=.26, y=.06)
def hard_hat(t):
    hit = .3
    q = seg(t, hit, .62)
    squash = .07 * sin(pi * seg(t, hit, hit + .14)) - .03 * sin(pi * seg(t, hit + .14, hit + .3))
    if t < hit: nx, ny, turn = 268, lerp(34, 128, (t / hit) ** 2), 40 * t / hit
    elif q < 1: nx, ny, turn = lerp(268, 560, q), 128 - 190 * q + 484 * q * q, 40 + 300 * q
    else:
        r = seg(t, .62, .84)
        nx, ny, turn = lerp(560, 604, out(r)), 422 - 34 * sin(pi * r), 340 + 80 * out(r)
    shell = "M68 418C60 268 140 168 262 168C384 168 456 262 456 418Z"
    ribs = path("M150 246C176 196 214 160 268 156C326 158 372 200 392 252L364 262C342 220 310 194 266 194C226 196 198 222 178 260Z", "#FFD65C") + path("M268 156C326 158 372 200 392 252L364 262C342 220 310 194 266 194Z", "#FFC93A")
    hat = path(shell, YELLOW) + clip(path(shell, "#000"), path("M330 150C400 230 396 330 372 430H480V150Z", "#E09E00") + path("M60 380H480V430H60Z", "#000", fill_opacity=.1)) + ribs + path("M118 356C116 300 128 268 146 240", None, "#FFF1BF", 15) + "".join(line(a, 330, b, 372, "#C98A00", 11) for a, b in ((214, 210), (246, 244), (278, 278)))
    brim = path("M58 404H452Q520 408 554 436Q560 452 540 452H76Q44 452 44 426Q44 406 58 404Z", "#FFD65C") + path("M44 430H552Q560 452 540 452H76Q44 452 44 430Z", "#D29200")
    nut = group(poly(hexagon(0, 0, 25), MID, MID, 6) + poly(hexagon(-2, -3, 21), LIGHT) + circle(0, 0, 11, STEEL), nx, ny, turn)
    rays = "".join(line(*at(268, 150, 40 + 22 * h, a), *at(268, 150, 62 + 34 * h, a), ORANGE, 11, opacity=f"{1 - h ** 3:.2f}") for h in [seg(t, hit, hit + .2)] for a in (-74, -46, 46, 74)) if hit < t < hit + .2 else ""
    return svg(670, 540, rect(20, 450, 630, 40, 10, WOOD) + rect(20, 450, 630, 13, 6, WOOD_LIGHT) + rect(20, 478, 630, 12, 6, WOOD_DARK) + group(hat + brim, about=(262, 452), stretch=(1 + squash * .6, 1 - squash)) + rays + nut)


@graphic("wall_painter", "Osoba na drabinie", "people", "loop", length=2, rest=.1, tags="malowanie ściana drabina remont wałek mieszkanie", scale=.36, x=.24, y=.04)
def wall_painter(t):
    up = .5 + .5 * cos(2 * pi * t)
    ry = lerp(262, 96, up)
    hand = (424, ry + 96)
    wall = rect(24, 24, 572, 540, 10, "#EFE7D8") + rect(24, 24, 572, 10, 5, WHITE)
    paint = path("M24 34H372C364 60 380 84 372 112C382 150 366 190 374 226C364 262 380 300 368 336C376 372 362 400 340 408C300 402 280 424 236 416C190 408 160 430 118 420C84 414 60 428 24 420Z", ORANGE) + path("M40 60C140 76 260 52 352 70M36 372C120 356 220 384 340 366M44 210C90 222 150 206 200 214", None, "#FF8A47", 9, stroke_opacity=.7)
    strip = path("M372 64H476C472 100 480 150 474 200C480 230 474 270 478 306C450 316 400 308 372 312Z", ORANGE) + rect(388, min(ry + 20, 290), 76, max(0, 296 - ry - 20), 8, "#FF9A5E", fill_opacity=.75)
    floor = rect(24, 546, 572, 20, 0, PALE) + rect(14, 562, 592, 34, 8, WOOD) + rect(14, 562, 592, 10, 5, WOOD_LIGHT)
    rail = lambda y: 58 * (596 - y) / 340
    ladder = line(168, 566, 214, 270, "#6B7680", 14) + line(392, 566, 346, 270, "#6B7680", 14)
    ladder += "".join(rect(178 + rail(y), y, 204 - 2 * rail(y), 20, 4, LIGHT) + rect(178 + rail(y), y + 13, 204 - 2 * rail(y), 7, 3, MID) for y in (536, 474, 412, 350, 300))
    ladder += path("M168 590L226 252M392 590L334 252", None, YELLOW, 21) + path("M174 590L232 252M398 590L340 252", None, "#D99A00", 7) + rect(156, 580, 32, 18, 6, STEEL) + rect(376, 580, 32, 18, 6, STEEL) + rect(214, 240, 132, 22, 6, ORANGE)
    bucket = path("M154 300Q183 236 211 300", None, MID, 7) + path("M150 300H214L206 366H158Z", PALE) + dark("M190 300H214L206 366H186Z") + ellipse(182, 300, 32, 9, "#D94F06") + path("M154 304Q160 332 168 308Z", ORANGE)
    lean = 2.4 * cos(2 * pi * t)
    legs = path("M256 330L252 462", None, BLUE_DARK, 44) + path("M304 330L308 462", None, BLUE, 44) + path("M242 474H258M304 474H320", None, "#5C3A28", 24)
    shoulder, left = (322, 218), (183, 268)
    e = joint(shoulder, hand, 82, 84, 1)
    l = joint((238, 218), left, 44, 44, -1)
    arm2 = path(open_line([(240, 216), l, left]), None, "#D9DEE3", 33) + circle(*left, 17, SKIN)
    body = path("M220 230Q222 192 258 188H302Q338 192 340 230L334 350H226Z", WHITE) + dark("M302 188Q338 192 340 230L334 350H304C318 290 318 230 302 188Z", .13)
    body += path("M226 300H334L336 354Q334 372 316 372H244Q226 372 224 354Z", BLUE) + path("M240 306L262 190M320 306L298 190M250 250H310", None, BLUE, 17) + rect(258, 238, 44, 26, 5, BLUE_DARK) + rect(288, 322, 34, 34, 5, BLUE_DARK)
    # the head looks at the roller
    tail = group(path("M246 108C206 98 186 128 196 172C200 190 192 204 184 212C214 212 234 194 232 164C230 146 238 136 252 132Z", "#7A4F37") + path("M236 122Q208 126 212 168", None, HAIR, 6), turn=6 * sin(2 * pi * t), about=(246, 118))
    head = rect(258, 146, 38, 52, 10, SKIN_DARK) + tail + path("M236 118C236 80 316 78 318 120C320 126 328 134 330 140C330 146 322 146 318 148C318 168 304 180 282 180C254 180 236 158 236 118Z", SKIN) + path("M236 116C236 148 242 160 256 168C262 150 262 134 272 116Z", HAIR) + circle(264, 136, 10, SKIN_DARK) + circle(302, 126, 6, "#33241D") + path("M306 161Q314 163 318 158", None, "#A4553C", 6)
    head += path("M230 116C228 62 316 56 322 108Q280 100 230 116Z", RED) + path("M230 116Q280 98 322 108L321 98Q278 86 231 102Z", "#A9201A") + path("M234 108L206 96 212 116 204 132Z", RED) + shine("M252 84Q268 74 288 76", 8, .4)
    tool = path(f"M{hand[0]} {hand[1] + 26:.1f}V{ry + 52:.1f}H{490}V{ry:.1f}H476", None, MID, 11) + rect(hand[0] - 11, hand[1] - 24, 22, 66, 9, STEEL) + rect(376, ry - 22, 98, 44, 12, "#FF8A47") + rect(376, ry + 6, 98, 16, 8, RUST) + rect(382, ry - 16, 80, 8, 4, "#FFC09A") + rect(372, ry - 14, 9, 28, 4, STEEL)
    arm = path(open_line([shoulder, e]), None, WHITE, 37) + path(open_line([e, hand]), None, SKIN, 26) + path(open_line([e, (lerp(e[0], hand[0], .25), lerp(e[1], hand[1], .25))]), None, "#D9DEE3", 33) + circle(*hand, 17, SKIN)
    return svg(620, 620, wall + clip(rect(24, 24, 572, 540, 10, "#000"), paint + strip) + floor + ladder + legs + bucket + arm2 + group(body + head, turn=lean, about=(280, 350)) + tool + arm)


@graphic("house_plan", "Plan domu", "paper", "once", length=1.4, tags="projekt dom rzut plan budowa mieszkanie", ways=("Rozkłada się", "Składa się"), scale=.46, y=.06)
def house_plan(t):
    a, b = -cos(pi * inout(seg(t, .04, .46))), -cos(pi * inout(seg(t, .46, .92)))
    ink, thin, sheet, back_ = "#F4F9FF", "#9CC6F2", "#1E5AA0", "#D6E4F2"
    plan = rect(40, 40, 640, 440, 4, sheet) + "".join(line(x, 44, x, 476, "#2F6DB6", 3) for x in range(80, 680, 40)) + "".join(line(44, y, 676, y, "#2F6DB6", 3) for y in range(80, 480, 40))
    plan += path("M150 110H570V410H150ZM350 110V218M350 290V410M150 270H222M290 270H430M500 270H570", None, ink, 15)
    plan += "".join(line(*q, sheet, 15) + line(*q, thin, 6) for q in ((210, 110, 290, 110), (420, 110, 510, 110), (150, 320, 150, 370), (400, 410, 520, 410)))
    plan += butt(path("M222 270V338A68 68 0 0 0 290 270M430 270V200A70 70 0 0 1 500 270", None, thin, 5)) + line(250, 410, 312, 410, sheet, 17) + path("M250 410V348A62 62 0 0 1 312 410", None, thin, 5)
    plan += path("M176 136H262V196H176ZM176 160H262M382 140H424V230H382ZM403 140V230M470 316H540V372H470Z", None, thin, 6) + circle(505, 344, 14, None, thin, 6) + circle(200, 380, 0, thin) + path("M178 300H210V338H178Z", None, thin, 6) + circle(530, 160, 17, None, thin, 6)
    plan += path("M150 72H570M150 60V84M570 60V84M350 60V84M620 110V410M608 110H632M608 410H632M608 270H632", None, YELLOW, 6)
    half = lambda y: clip(rect(36, y, 648, 220, 0, "#000"), plan)
    cover = rect(360, 40, 320, 220, 4, "#C3D6EA") + path("M520 84L606 154H586V216H454V154H434Z", sheet) + rect(504, 170, 32, 46, 0, "#C3D6EA") + rect(382, 62, 276, 176, 6, None, "#8FB0D2", 6)
    shadow = lambda x, y, w, h, k: rect(x, y, w, h, 4, "#000", fill_opacity=f"{.34 * (1 - abs(k)):.3f}")
    if b <= -.999:
        body = rect(40, 40, 320, 220, 4, back_)
        # a cover turned over is seen from its other side
        body += group((group(cover, about=(520, 0), stretch=(-1, 1)) if a < 0 else rect(360, 40, 320, 220, 4, back_)) + shadow(360, 40, 320, 220, a), about=(360, 0), stretch=(a, 1))
    else:
        flap = (half(260) if b > 0 else rect(40, 260, 640, 220, 4, back_) + line(360, 262, 360, 478, "#B4C8DD", 5)) + shadow(40, 260, 640, 220, b)
        body = half(40) + group(flap, about=(0, 260), stretch=(1, b))
        body += line(360, 42, 360, 258, "#143F73", 4, stroke_opacity=.6) + (line(360, 262, 360, 260 + 218 * b, "#143F73", 4, stroke_opacity=.6) + line(42, 260, 678, 260, "#143F73", 4, stroke_opacity=.6) if b > .1 else "")
    return svg(720, 530, shade(group(body, 80 * (1 - a) , 55 * (1 - b)), 9, 7, .35))


@graphic("concrete_mixer", "Betoniarka", "objects", "loop", length=1.6, tags="betoniarka beton budowa cement mieszać", scale=.32, x=.24, y=.06)
def concrete_mixer(t):
    rings = ((-158, 84), (-40, 142), (34, 142), (118, 74))
    drum = "M-84 -158L-142 -40V34L-74 118Q0 140 74 118L142 34V-40L84 -158Z"
    skin = path(drum, ORANGE) + path("M-142 -40Q0 -4 142 -40V34Q0 76 -142 34Z", "#FF8238")
    for i in range(6):
        a = 2 * pi * (t + i) / 6
        if cos(a) > .05: skin += path("M" + "L".join(f"{r * sin(a):.1f} {y + r * .2 * cos(a):.1f}" for y, r in rings), None, RUST, 5 + 9 * cos(a))
    gear = path("M-146 18Q0 62 146 18V46Q0 92 -146 46Z", DARK) + "".join(line(146 * sin(b), 20 + 22 * cos(b), 146 * sin(b), 46 + 22 * cos(b), LIGHT, 3 + 8 * cos(b)) for i in range(20) for b in [2 * pi * (i + 2 * t) / 20] if cos(b) > .08)
    lit = clip(path(drum, "#000"), path("M60 -170L92 -30V60L40 140H160V-170Z", "#000", fill_opacity=.18) + path("M-78 -120L-116 -36V20", None, "#FFB184", 13))
    mouth = ellipse(0, -158, 90, 34, PALE) + ellipse(0, -156, 76, 25, "#39434D")
    flow = path("M-90 -120C-60 -178 -10 -150 24 -168S70 -172 90 -190V-100H-90Z", "#A9B1B8") + "".join(path(f"M{-70 + 34 * i} {-140 + 5 * sin(2 * pi * (t + i / 4)):.1f}q16 {-16 * sin(2 * pi * (t + i / 4)):.1f} 32 0", None, "#D5DBE0" if i % 2 else "#7D878F", 8) for i in range(4))
    blade = "".join(path(f"M{62 * sin(b):.1f} {-156 + 20 * cos(b):.1f}L{24 * sin(b):.1f} {-152 + 8 * cos(b):.1f}", None, MID, 11) for i in range(3) for b in [2 * pi * (t + i) / 3])
    top = mouth + clip(ellipse(0, -156, 76, 25, "#000"), blade + flow)
    legs = path("M196 330L128 520M196 330L330 520M344 330L330 520", None, DARK, 24) + line(110, 520, 420, 520, STEEL, 22) + path("M150 470H300", None, MID, 13)
    yoke = path("M142 250L176 368Q270 420 372 344", None, STEEL, 26)
    wheel = circle(150, 510, 46, STEEL) + circle(150, 510, 27, LIGHT) + circle(150, 510, 9, DARK)
    motor = rect(60, 300, 122, 100, 14, YELLOW) + dim(60, 370, 122, 30, 12) + "".join(line(84 + 22 * i, 322, 84 + 22 * i, 356, "#D99A00", 10) for i in range(4)) + circle(88, 384, 8, RED) + circle(116, 384, 8, GREEN)
    shake = 2 * sin(4 * pi * t)
    return svg(560, 580, legs + wheel + group(motor, y=shake) + yoke + group(skin + gear + lit + top, 280, 262 + shake, turn=36) + circle(196, 330, 20, LIGHT) + circle(196, 330, 8, STEEL))


@graphic("brick_wall", "Mur z cegieł", "objects", "once", length=1.4, tags="mur cegły budowa murować ściana zaprawa", ways=("Rośnie", "Rozbiera się"), scale=.38, x=.2, y=.08)
def brick_wall(t):
    w, h, gap, left, floor = 106, 54, 9, 40, 484
    bricks = []
    for row in range(6):
        x, first = left, row % 2
        for k in range(5 if first else 4):
            size = (w - gap) / 2 if first and k in (0, 4) else w
            bricks.append((x, floor - (row + 1) * (h + gap) + gap, size, row, k))
            x += size + gap
    wide, n = 4 * w + 3 * gap, len(bricks)
    body, last = "", (left, floor - h)
    for i, (x, y, size, row, k) in enumerate(bricks):
        q = seg(t, .02 + .76 * i / n, .02 + .76 * i / n + .085)
        if q <= 0: break
        land = q * q
        if q > .8: last = (x + size, y)
        tone = BRICKS[(i * 7 + row) % 3]
        body = rect(x - gap * (k > 0), y - 1, size + gap * (k > 0), h + gap + 1, 2, "#D8D2C6") + body if q > .7 else body
        body += group(rect(x, y, size, h, 5, tone) + rect(x, y, size, 11, 5, "#FFF", fill_opacity=.22) + rect(x, y + h - 13, size, 13, 5, "#000", fill_opacity=.17) + "".join(ellipse(x + size * a, y + 28 + b, 5, 3, "#000", fill_opacity=.18) for a, b in ((.24, -4), (.52, 5), (.8, -2))), y=-64 * (1 - land), turn=(8 if i % 2 else -8) * (1 - land), about=(x + size / 2, y + h / 2), opacity=min(1, q * 4))
    ground = rect(16, floor, wide + 48, 30, 8, DARK) + rect(16, floor, wide + 48, 10, 5, MID)
    p = seg(t, .82, .98)
    tx, ty = lerp(clamp(last[0], 146, 376), 330, inout(p)), lerp(last[1] - 6, floor - 6 * (h + gap) + gap - 3, inout(p))
    mortar = path("M-104 -6Q-84 -34 -50 -26Q-24 -34 -8 -6Z", "#D8D2C6", opacity=f"{1 - p:.2f}")
    trowel = path("M-132 -2L-30 -16Q-6 -16 4 -6V0H-126Z", LIGHT) + path("M-132 -2L4 -4V0H-126Z", MID) + path("M-6 -8Q24 -10 30 -44H48", None, DARK, 11) + rect(42, -58, 96, 27, 12, ORANGE) + rect(42, -42, 96, 11, 6, RUST)
    return svg(520, 540, ground + body + group(mortar + trowel, tx, ty, turn=-6 * (1 - p) * sin(26 * t), scale=.92))


@graphic("axe_log", "Siekiera i pień", "nature", "once", length=1.3, rest=.44, tags="siekiera rąbać drewno pień opał drwal", scale=.36, x=.2, y=.05)
def axe_log(t):
    strike = seg(t, .16, .34) ** 2
    lift = 42 + 10 * sin(pi / 2 * seg(t, 0, .16)) if t < .16 else 52 * (1 - strike)
    q = seg(t, .28, .72)
    cx, top = 380, 420
    bark, bark_dark, bark_light, inner = "#7A5233", "#573721", "#96694A", "#EBC48F"
    stump = path(f"M246 {top}L230 556Q226 572 246 574H514Q534 572 530 556L514 {top}Z", bark) + clip(path(f"M246 {top}L230 556Q226 572 246 574H514Q534 572 530 556L514 {top}Z", "#000"), "".join(path(f"M{x} {top}Q{x - 8} 500 {x + 4} 580", None, bark_dark, 10) for x in range(260, 520, 38)) + dim(450, top, 90, 160, 0, .2))
    stump += ellipse(cx, top, 134, 34, WOOD) + ellipse(cx, top - 2, 118, 27, inner) + "".join(ellipse(cx, top - 2, a, b, None, WOOD, 5) for a, b in ((86, 19), (52, 11), (20, 4)))
    def half(k):
        """One half of the log; its foot is at (0, 0), the cut on the inner side."""
        face = min(1, 3 * q)
        d = f"M0 0H{62 * k}Q{70 * k} -10 {66 * k} -100Q{62 * k} -170 {66 * k} -206H0Z"
        body = path(d, bark) + clip(path(d, "#000"), "".join(path(f"M{x * k} 0Q{(x + 5) * k} -100 {x * k} -206", None, c, 8) for x, c in ((22, bark_dark), (40, bark_light), (56, bark_dark))) + (dim(30, -220, 40, 230, 0, .2) if k > 0 else ""))
        body += clip(rect(0 if k > 0 else -80, -260, 80, 100, 0, "#000"), ellipse(0, -206, 66, 20, WOOD) + ellipse(0, -207, 56, 15, inner) + ellipse(0, -207, 34, 9, None, WOOD, 5) + ellipse(0, -207, 12, 3, None, WOOD, 4))
        if face > 0: body += path(f"M0 -4L{-26 * k * face:.1f} -12Q{-20 * k * face:.1f} -110 {-26 * k * face:.1f} -200L0 -222Z", inner) + path(f"M{-8 * k * face:.1f} -20Q{-14 * k * face:.1f} -110 {-8 * k * face:.1f} -196", None, WOOD, 6)
        drop = q * q
        hop = 14 * sin(pi * seg(t, .72, .86))
        return group(body, cx + k * 160 * out(q), top + 6 - 60 * sin(pi * min(1, q * 1.3)) + 84 * drop - hop, turn=k * (90 * drop + 14 * sin(pi * q)))
    chips = "".join(poly([(x + 9 * cos(a + o), y + 6 * sin(a + o)) for o in (0, 2, 4)], inner if i % 2 else WOOD, inner if i % 2 else WOOD, 4) for i in range(9) for u in [seg(t, .3, .3 + .4 + .02 * i)] if 0 < u < 1 for x, y, a in [(cx + (i - 4) * 62 * u, 230 - (150 + 40 * (i % 3)) * u + 420 * u * u, 9 * u + i)])
    head = path("M-40 0C-26 -30 -20 -52 -22 -92H34C32 -52 40 -30 56 0Q8 18 -40 0Z", MID) + path("M-40 0C-32 -16 -28 -26 -25 -38H37C42 -26 48 -14 56 0Q8 18 -40 0Z", PALE) + rect(-24, -96, 60, 16, 4, DARK)
    handle = path("M-14 -78H40C130 -82 210 -60 300 -66Q322 -70 326 -50Q326 -32 304 -32C210 -30 130 -50 40 -50H-14Z", WOOD) + path("M236 -61C262 -62 280 -66 300 -66Q322 -70 326 -50Q326 -32 304 -32C280 -32 256 -33 232 -35Z", RED) + path("M40 -56C130 -56 210 -36 304 -40Q322 -42 326 -50Q326 -32 304 -32C210 -30 130 -50 40 -50Z", "#000", fill_opacity=.2)
    axe = group(path("M-14 -78H34V-50H-14Z", WOOD_DARK) + handle + head, cx - 8, lerp(300, top + 4, strike), turn=lift, about=(310, -50))
    logs = half(-1) + half(1)
    return svg(800, 676, group(stump + logs + axe + chips, 20, 84))


@graphic("wheelbarrow", "Taczka z ziemią", "travel", "once", length=1.4, rest=.72, tags="taczka ziemia ogród budowa wysypać wozić", scale=.42, x=.16, y=.1)
def wheelbarrow(t):
    go, tip, empty = inout(seg(t, .0, .42)), inout(seg(t, .4, .66)), seg(t, .5, .92)
    x, y = lerp(316, 480, go), 412
    turn = 62 * tip - 3 * sin(pi * seg(t, .34, .46))
    bump = -4 * abs(sin(7 * pi * go)) * (go < 1)
    ground = path("M24 458Q200 448 400 456T792 454V474Q792 486 780 486H36Q24 486 24 474Z", "#7FA85A") + path("M24 474Q200 464 400 472T792 470V474Q792 486 780 486H36Q24 486 24 474Z", "#5C8240")
    q = out(empty) if empty < 1 else 1
    heap = ""
    if empty > .06:
        s = seg(empty, .06, 1) ** .7
        d = f"M{672 - 104 * s:.1f} 462C{672 - 70 * s:.1f} {462 - 24 * s:.1f} {672 - 46 * s:.1f} {462 - 98 * s:.1f} {672 - 6 * s:.1f} {462 - 104 * s:.1f}C{672 + 40 * s:.1f} {462 - 106 * s:.1f} {672 + 62 * s:.1f} {462 - 30 * s:.1f} {672 + 108 * s:.1f} 462Z"
        heap = path(d, SOIL) + clip(path(d, "#000"), path("M690 340C716 390 720 430 700 470H800V340Z", SOIL_DARK, fill_opacity=.6) + "".join(circle(a, b, r, c) for a, b, r, c in ((636, 436, 9, SOIL_LIGHT), (668, 398, 8, SOIL_LIGHT), (656, 452, 7, SOIL_DARK), (690, 430, 9, SOIL_DARK), (620, 452, 7, SOIL_LIGHT), (726, 446, 8, SOIL_LIGHT))))
    falling = ""
    noise = random.Random(4)
    for i in range(26):
        u, side, size = seg(empty, .02 + .026 * i, .02 + .026 * i + .24), noise.uniform(-1, 1), noise.uniform(9, 19)
        if 0 < u < 1: falling += circle(lerp(x + 128 + 14 * side, 668 + 40 * side, u), lerp(y - 34 + 12 * side, 430 - 60 * empty, u * u), size, (SOIL, SOIL_DARK, SOIL_LIGHT)[i % 3])
    full = 1 - seg(empty, 0, .8)
    mound = path(f"M-178 -128C-150 {-150 - 40 * full:.1f} -110 {-138 - 70 * full:.1f} -60 {-136 - 76 * full:.1f}C-10 {-136 - 74 * full:.1f} 30 {-138 - 34 * full:.1f} 66 -128L20 -60H-130Z", SOIL) + "".join(circle(a, b * full - 134 * (1 - full), 8 * full, c) for a, b, c in ((-120, -164, SOIL_LIGHT), (-70, -190, SOIL_LIGHT), (-30, -168, SOIL_DARK), (12, -160, SOIL_LIGHT), (-90, -152, SOIL_DARK))) if full > .02 else ""
    tub = path("M-196 -136H92Q100 -134 96 -124L28 -38Q22 -30 10 -30H-124Q-138 -30 -144 -42L-200 -124Q-204 -134 -196 -136Z", ORANGE) + path("M-164 -72H54L28 -38Q22 -30 10 -30H-124Q-138 -30 -144 -42Z", "#000", fill_opacity=.18) + rect(-204, -142, 304, 16, 8, "#FF8A47") + path("M-104 -112L-88 -50M-34 -112V-50", None, RUST, 9) + shine("M-168 -112L-146 -78", 10, .5)
    frame = path("M0 0L-60 -24H-168L-300 -100", None, DARK, 15) + path("M-300 -100L-250 -71", None, STEEL, 27) + path("M-150 -26L-168 40M-104 -26L-168 40H-190", None, DARK, 14) + line(0, 0, 20, -34, DARK, 13)
    wheel = group(circle(0, 0, 45, STEEL) + circle(0, 0, 29, YELLOW) + "".join(line(0, 0, *at(0, 0, 24, a), "#B98400", 7) for a in range(0, 360, 72)) + circle(0, 0, 9, STEEL) + "".join(line(*at(0, 0, 40, a), *at(0, 0, 45, a), DARK, 6) for a in range(0, 360, 30)), turn=164 * go / 45 * 180 / pi)
    barrow = group(mound + tub + frame, turn=turn) + wheel
    return svg(816, 510, ground + group(barrow, x, y + bump) + falling + heap)


@graphic("watering_can", "Konewka i roślina", "nature", "once", length=1.4, rest=.74, tags="konewka podlewać roślina ogród rosnąć woda", ways=("Rośnie", "Maleje"), scale=.34, x=.24, y=.04)
def watering_can(t):
    tilt, grow = inout(seg(t, .02, .2)) - inout(seg(t, .84, 1)), inout(seg(t, .3, .9))
    pot = path("M92 432H296L272 566Q270 580 256 580H132Q118 580 116 566Z", "#D0653F") + path("M236 432H296L272 566Q270 580 256 580H214Q232 500 236 432Z", "#000", fill_opacity=.18) + rect(78, 400, 232, 48, 9, "#E27B50") + rect(78, 434, 232, 14, 6, "#A94A2A") + shine("M122 474L132 540", 11, .35)
    soil = ellipse(194, 402, 100, 15, mix(SOIL_LIGHT, SOIL_DARK, seg(t, .25, .6)))
    high = lerp(52, 306, grow)
    spot = lambda u: (194 + 22 * sin(3.2 * u) * grow, 402 - high * u)
    stem = path(open_line([spot(i / 14) for i in range(15)]), None, LEAF_DARK, lerp(9, 15, grow))
    def leaf(u, side, size):
        s = size * back(seg(grow, u * .8 - .12, u * .8 + .22), 1.1) if grow > u * .8 - .12 else 0
        if s < .03: return ""
        x, y = spot(u)
        return group(path("M0 0C22 -46 84 -56 122 -22C92 14 40 24 0 0Z", LEAF) + path("M0 0C40 24 92 14 122 -22Q60 -16 0 0Z", LEAF_DARK), x, y, turn=-8, stretch=(side * s, s))
    leaves = "".join(leaf(*q) for q in ((.1, 1, .5), (.1, -1, .5), (.34, -1, .92), (.46, 1, .96), (.64, -1, .74), (.76, 1, .66)))
    bloom = back(seg(grow, .72, 1), 1) if grow > .72 else 0
    x, y = spot(1)
    flower = group("".join(group(ellipse(0, -36, 20, 33, "#FFC20E" if i % 2 else "#FFD95E"), turn=36 * i) for i in range(10)) + circle(0, 0, 24, "#8A4B1C") + circle(-4, -4, 15, "#A9642D"), x, y, scale=max(.02, bloom)) if bloom > 0 else circle(x, y, lerp(9, 17, grow), LEAF)
    # the can turns around the middle of its body
    turn = -34 * tilt
    can = path("M66 -58C140 -88 156 40 66 48", None, "#2F6BA5", 19) + path("M-62 -76C-40 -138 40 -138 60 -76", None, "#2F6BA5", 19) + path("M-60 44L-166 -62L-146 -78L-58 0Z", BLUE) + path("M-60 44L-166 -62L-160 -67L-58 26Z", BLUE_DARK) + path("M-192 -44L-140 -98L-128 -84L-178 -34Z", YELLOW) + path("M-192 -44L-178 -34L-170 -42L-184 -52Z", "#D99A00")
    can += path("M-66 -78H66L76 72Q76 84 64 84H-64Q-76 84 -76 72Z", BLUE) + path("M30 -78H66L76 72Q76 84 64 84H28Q40 0 30 -78Z", BLUE_DARK) + rect(-72, -86, 144, 18, 8, BLUE_LIGHT) + rect(-74, 30, 150, 12, 0, BLUE_DARK, fill_opacity=.5) + shine("M-46 -46L-50 14", 13, .5)
    cx, cy = 482, 196 - 14 * tilt
    c, s = cos(turn * pi / 180), sin(turn * pi / 180)
    nose = lambda a, b: (cx + a * c - b * s, cy + a * s + b * c)
    water = ""
    power = seg(t, .16, .24) * (1 - seg(t, .82, .9))
    if power > 0:
        for i in range(24):
            u = (5 * t + i * .381) % 1
            if t - .16 < u * .16 or t - .84 > u * .1 and t > .84: continue
            k = (i % 6) / 5
            sx, sy = nose(-190 + 52 * k, -44 - 52 * k)
            ex = 126 + 138 * k
            px, py = lerp(sx, ex, u), sy - 18 * sin(pi * u) + (398 - sy) * u * u
            water += group(path("M0 -17C5 -6 9 0 9 6A9 9 0 0 1 -9 6C-9 0 -5 -6 0 -17Z", WATER) + circle(-3, 5, 3, "#CBE8FF"), px, py, turn=24 * (1 - u), scale=min(1, 6 * (1 - u)) * 1.15)
    return svg(650, 600, stem + leaves + flower + soil + pot + water + group(can, cx, cy, turn=turn))


@graphic("car_on_lift", "Auto na podnośniku", "travel", "once", length=1.4, tags="auto podnośnik mechanik serwis naprawa przegląd", ways=("Podnosi się", "Opuszcza się"), scale=.36, x=.2, y=.04)
def car_on_lift(t):
    p = inout(seg(t, .06, .84))
    high = lerp(34, 214, p)
    span = math.sqrt(330 ** 2 - high ** 2)
    cx, base = 320, 530
    top = base - 18 - high
    x1, x2 = cx - span / 2, cx + span / 2
    floor = rect(40, base, 560, 28, 8, DARK) + rect(40, base, 560, 9, 4, MID) + "".join(path(f"M{x} {base + 28}l18 -19h18l-18 19Z", YELLOW) for x in range(56, 570, 56))
    cylinder = line(cx - 60, base - 14, lerp(x1, x2, .5) + 40, (top + base) / 2 + 6, STEEL, 27) + line(cx - 10, lerp(base - 14, (top + base) / 2, .5), lerp(x1, x2, .5) + 40, (top + base) / 2 + 6, LIGHT, 13)
    arms = line(x1, top + 22, x2, base - 10, "#D99A00", 25) + line(x1, base - 10, x2, top + 22, YELLOW, 25) + "".join(circle(a, b, 13, STEEL) + circle(a, b, 5, LIGHT) for a, b in ((x1, base - 10), (x2, base - 10), (cx, (top + base) / 2 + 6), (x1, top + 22), (x2, top + 22)))
    deck = rect(136, top, 368, 25, 7, ORANGE) + rect(136, top + 15, 368, 10, 5, RUST) + "".join(rect(a, top - 20, 46, 22, 5, STEEL) for a in (206, 392))
    # the body comes first, the wheels hang down on their springs before they leave the floor
    y = top - 20
    droop = 15 * seg(p, .0, .16)
    def wheel(x): return group(circle(0, 0, 47, "#1D2228") + circle(0, 0, 30, LIGHT) + "".join(line(0, 0, *at(0, 0, 25, a), DARK, 8) for a in range(0, 360, 60)) + circle(0, 0, 10, STEEL) + path(arc(0, 0, 40, -60, 10), None, "#4A535C", 6), x, y - 8 + droop)
    shell = f"M64 {y - 22}C54 {y - 60} 62 {y - 92} 92 {y - 98}L176 {y - 112}C216 {y - 160} 246 {y - 178} 300 {y - 178}H372C420 {y - 178} 454 {y - 150} 486 {y - 112}L548 {y - 100}C578 {y - 92} 586 {y - 60} 580 {y - 22}Q578 {y - 6} 560 {y - 6}H84Q68 {y - 6} 64 {y - 22}Z"
    car = path(shell, RED) + clip(path(shell, "#000"), rect(40, y - 44, 580, 50, 0, "#000", fill_opacity=.2) + rect(40, y - 100, 580, 8, 0, "#FF7A6E") + rect(150, y - 184, 330, 14, 0, "#FF7A6E"))
    car += path(f"M204 {y - 112}C234 {y - 148} 256 {y - 158} 298 {y - 158}H322V{y - 108}H204ZM342 {y - 158}H372C406 {y - 158} 432 {y - 140} 456 {y - 108}H342Z", "#BFE0F5", "#2A3138", 7) + path(f"M236 {y - 116}L270 {y - 152}H290L254 {y - 116}ZM362 {y - 116}V{y - 152}H378L396 {y - 116}Z", WHITE, fill_opacity=.65)
    car += path(f"M332 {y - 106}V{y - 16}", None, "#A9201A", 6) + rect(348, y - 88, 34, 9, 4, "#A9201A") + rect(216, y - 88, 34, 9, 4, "#A9201A") + path(f"M556 {y - 88}Q580 {y - 82} 581 {y - 56}H562Q548 {y - 66} 556 {y - 88}Z", "#FFF1BF") + path(f"M66 {y - 84}H84Q90 {y - 66} 82 {y - 54}H61Z", "#FF9A5E") + rect(54, y - 32, 60, 22, 9, STEEL) + rect(534, y - 32, 56, 22, 9, STEEL)
    arch = "".join(path(f"M{a - 62} {y - 4}A62 62 0 0 1 {a + 62} {y - 4}Z", STEEL) for a in (164, 474))
    return svg(640, 580, floor + cylinder + arms + deck + car + arch + wheel(164) + wheel(474))


@graphic("square_line", "Kątownik i ołówek", "paper", "once", length=1.4, tags="kątownik ołówek linia projekt kreślić ekierka", ways=("Kreśli", "Wymazuje"), scale=.4, x=.16, y=.06)
def square_line(t):
    come, p = back(seg(t, .0, .26), .7) if t > 0 else 0, inout(seg(t, .3, .92))
    sheet = rect(40, 76, 600, 440, 6, "#FBF8F0") + "".join(line(x, 80, x, 512, "#CFE0EE", 3) for x in range(80, 640, 40)) + "".join(line(44, y, 636, y, "#CFE0EE", 3) for y in range(116, 510, 40))
    done = path("M116 156H586M116 156V436H586", None, STEEL, 9) + path("M116 296H396", None, STEEL, 9) + path("M116 474H396M116 464V484M396 464V484", None, ORANGE, 6)
    x = lerp(300, 396, come)
    tool = rect(x - 78, 90, 72, 412, 4, LIGHT) + rect(x - 20, 90, 14, 412, 3, "#000", fill_opacity=.12) + rect(x - 78, 90, 12, 412, 3, WHITE, fill_opacity=.8) + "".join(line(x - 8, 140 + 13 * i, x - 8 - (30 if i % 5 == 0 else 18), 140 + 13 * i, STEEL, 5) for i in range(27))
    tool += rect(x - 196, 40, 226, 76, 10, WOOD) + rect(x - 196, 40, 226, 15, 7, WOOD_LIGHT) + rect(x - 196, 98, 226, 18, 8, WOOD_DARK) + path(f"M{x - 176} 72Q{x - 130} 64 {x - 96} 74", None, WOOD_DARK, 6) + "".join(circle(x + a, b, 8, BRASS) for a, b in ((-60, 66), (-24, 66), (-42, 90)))
    y = lerp(156, 436, p)
    mark = line(396, 156, 396, y, RED, 11) if p > 0 else ""
    off = 1 - inout(seg(t, .16, .3)) + .45 * inout(seg(t, .93, 1))
    return svg(700, 570, group(shade(sheet, 8, 6, .35) + done + mark + shade(tool, 5, 4, .35) + pencil(398 + 46 * off, y + 14 * off, 58), y=16))


@graphic("parts_checklist", "Lista części", "paper", "once", length=1.4, tags="lista części zakupy zestaw odhaczyć montaż", ways=("Odhacza", "Czyści"), scale=.32, x=.27, y=.02)
def parts_checklist(t):
    plate = rect(40, 56, 420, 560, 22, "#B9793F") + rect(40, 594, 420, 22, 14, "#8E5828") + rect(66, 92, 368, 496, 6, "#FBF8F0") + rect(66, 562, 368, 26, 6, "#E3DDCF")
    clamp_ = rect(166, 44, 168, 60, 12, MID) + rect(166, 44, 168, 18, 9, LIGHT) + rect(166, 90, 168, 14, 6, DARK) + path("M214 48Q214 18 250 18T286 48", None, DARK, 15)
    def screw(x, y): return group(path("M-9 -18H9V28L0 44 -9 28Z", LIGHT) + "".join(line(-11, -6 + 12 * i, 11, -11 + 12 * i, DARK, 6) for i in range(4)) + path("M-25 -40H25L11 -18H-11Z", MID) + line(-8, -40, 8, -40, STEEL, 8), x, y, turn=38)
    def nut(x, y): return poly(hexagon(x, y, 33), BRASS_DARK, BRASS_DARK, 6) + poly(hexagon(x - 2, y - 3, 29), BRASS) + circle(x, y, 15, STEEL) + circle(x + 1, y + 2, 11, "#FBF8F0")
    def bearing(x, y): return circle(x, y, 38, DARK) + circle(x, y, 32, LIGHT) + circle(x, y, 24, DARK) + "".join(circle(*at(x, y, 22, 45 * i), 6.5, PALE) for i in range(8)) + circle(x, y, 14, LIGHT) + circle(x, y, 8, "#FBF8F0")
    def coil(x, y): return "".join(path(f"M{x - 24} {y - 24 + 16 * i}L{x + 24} {y - 32 + 16 * i}", None, ORANGE if i % 2 else RUST, 11) for i in range(5)) + line(x - 24, y - 38, x + 24, y - 38, DARK, 9) + line(x - 24, y + 40, x + 24, y + 40, DARK, 9)
    rows, body, tip = (166, 274, 382, 490), "", None
    for i, (y, icon) in enumerate(zip(rows, (screw, nut, bearing, coil))):
        q = seg(t, .08 + .21 * i, .2 + .21 * i)
        body += icon(122, y) + rect(182, y - 22, (124, 104, 132, 96)[i], 15, 7, DARK) + rect(182, y + 8, (84, 116, 70, 104)[i], 13, 6, LIGHT) + rect(342, y - 30, 60, 60, 11, mix("#FFFFFF", "#DDF6E5", q), mix(MID, GREEN, q), 8)
        body += path(open_line([(355, y), (370, y + 17), (370 + 40 * seg(q, .35, 1), y + 17 - 48 * seg(q, .35, 1))] if q > .35 else [(355, y), (355 + 15 * q / .35, y + 17 * q / .35)]), None, "#1F9A4C", 14) if q > 0 else ""
        if i < 3: body += line(92, y + 54, 408, y + 54, "#E3DDCF", 5)
    spots = [(.0, 440, 190)]
    for i, y in enumerate(rows): spots += [(.08 + .21 * i, 355, y), (.122 + .21 * i, 370, y + 17), (.2 + .21 * i, 410, y - 31)]
    spots.append((1, 440, 520))
    for (a, x0, y0), (b, x1, y1) in zip(spots, spots[1:]):
        if a <= t <= b: tip = (lerp(x0, x1, seg(t, a, b)), lerp(y0, y1, seg(t, a, b)))
    return svg(560, 640, plate + body + clamp_ + group(pencil(0, 0, 32), *tip, scale=.62))


@graphic("sewing_machine", "Maszyna do szycia", "objects", "loop", length=1.3, rest=.12, tags="maszyna szycie krawiectwo tkanina nić igła", scale=.34, x=.22, y=.06)
def sewing_machine(t):
    beat = .5 + .5 * cos(4 * pi * t)
    needle, pitch = 34 * beat, 34
    light, main, deep = "#7CC7BC", "#3E9C90", "#2A736A"
    table = rect(24, 474, 592, 40, 10, WOOD) + rect(24, 474, 592, 13, 6, WOOD_LIGHT) + rect(24, 502, 592, 12, 6, WOOD_DARK)
    base = rect(110, 410, 460, 66, 12, main) + rect(110, 446, 460, 30, 12, deep) + rect(110, 406, 460, 13, 6, light)
    wheel = rect(560, 168, 42, 128, 12, STEEL) + clip(rect(560, 168, 42, 128, 12, "#000"), "".join(line(560, 232 + 64 * sin(a), 602, 232 + 64 * sin(a), MID, 2 + 8 * cos(a)) for i in range(10) for a in [2 * pi * (i + 4 * t) / 10] if cos(a) > .05)) + rect(546, 214, 18, 36, 4, LIGHT)
    d = "M118 178Q118 146 150 146H520Q556 146 556 182V410H436V282Q436 254 408 254H226V318Q226 330 214 330H130Q118 330 118 318Z"
    body = path(d, main) + clip(path(d, "#000"), rect(100, 146, 470, 20, 0, light) + path("M510 140H570V420H510Z", deep) + path("M226 236H436V262H226ZM196 250H232V340H196Z", deep, fill_opacity=.75)) + path("M240 206H400", None, "#F4D08A", 9) + "".join(circle(x, 206, 11, "#F4D08A") for x in (222, 418)) + circle(480, 216, 27, PALE) + circle(480, 216, 19, STEEL) + line(480, 216, 480, 202, WHITE, 6) + circle(480, 316, 16, PALE) + rect(136, 186, 13, 96, 6, "#FFF", fill_opacity=.35)
    # the spool turns, the thread runs over the lever to the needle
    spool = rect(376, 60, 9, 90, 3, LIGHT) + rect(346, 68, 70, 14, 5, WOOD_LIGHT) + rect(346, 134, 70, 14, 5, WOOD) + rect(352, 80, 58, 56, 5, RED) + "".join(line(352 + 58 * ((i + 3 * t) % 3) / 3, 82, 352 + 58 * ((i + 3 * t) % 3) / 3 - 8, 134, "#A9201A", 6) for i in range(3) if .3 < (i + 3 * t) % 3 < 2.8)
    lever = 176 + 40 * (1 - beat)
    thread = path(f"M352 104L262 128L104 {lever:.1f}L122 300L172 {346 + needle:.1f}", None, "#E0444C", 6)
    guide = circle(262, 132, 8, LIGHT) + line(122, lever + 4, 100, lever, LIGHT, 11) + circle(103, lever, 8, LIGHT) + circle(122, 300, 7, LIGHT)
    pin = rect(163, 318, 18, 24 + needle, 3, LIGHT) + path(f"M167 {338 + needle:.1f}H177L174 {402 + needle * .6:.1f}L172 {408 + needle * .6:.1f}L170 {402 + needle * .6:.1f}Z", PALE, MID, 3) + rect(158, 334 + needle * .9, 28, 13, 4, DARK)
    foot = rect(196, 326, 12, 60, 3, MID) + path("M148 392Q150 384 162 384H208L214 400H150Z", LIGHT) + rect(148, 396, 66, 7, 3, MID)
    cloth = "M36 500C34 440 60 402 110 402H420Q440 400 452 384Q470 392 462 418H112C92 420 84 450 90 500Q62 512 36 500Z"
    walk_ = 2 * pitch * t
    fabric = path(cloth, YELLOW) + path("M36 500C34 440 60 402 110 402L112 418C92 420 84 450 90 500Q62 512 36 500Z", "#F0AE00") + path("M452 384Q470 392 462 418H400Q440 410 452 384Z", "#D99A00")
    route = [(172 - s, 410) if s < 60 else (112 - 46 * sin((s - 60) / 62 * pi / 2 if s < 122 else pi / 2), 410 + (48 * (1 - cos((s - 60) / 62 * pi / 2)) if s < 122 else 48 + s - 122)) for s in range(0, 164, 2)]
    for i in range(6):
        s0 = pitch * (i - 1) + walk_ % pitch
        part = [route[k] for k in range(len(route)) if s0 + 6 <= 2 * k <= s0 + pitch - 9]
        if len(part) > 1: fabric += path(open_line(part), None, RED, 8)
    return svg(640, 540, table + wheel + spool + body + base + fabric + thread + guide + pin + foot)
