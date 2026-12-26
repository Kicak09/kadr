"""Pack Analog: film photography, darkroom, cinema film. Warm cream, amber, browns, near-black and one muted red."""
import random

from .kit import *

GRAPHICS, graphic = catalogue()

INK, DARK, BROWN, TAN = "#1C1512", "#33251D", "#5E3B25", "#A9713F"
AMBER, GLOW, CREAM, SAND = "#E6A03C", "#FFD78A", "#F7EBD3", "#D9C3A0"
RED, METAL, STEEL = "#B8392B", "#CDBB9E", "#94826A"
WHITE = "#FFFBF2"
POSITIVE = {"sky": "#EFC688", "sun": "#FFF3D6", "far": "#C08345", "near": "#6E4427", "dark": "#33211A", "light": "#F7EBD3", "red": "#B8392B"}
NEGATIVE = {"sky": "#6B3516", "sun": "#33170A", "far": "#A65A22", "near": "#E39A4C", "dark": "#F6C684", "light": "#3E1C0C", "red": "#F0B46C"}
FILM = "#7A4220"


# MARK: Shared pieces

def at(x, y, r, a): return x + r * sin(a * pi / 180), y - r * cos(a * pi / 180)  # 0° is up, clockwise


def arc(x, y, r, a, b, move="M"):
    (x1, y1), (x2, y2) = at(x, y, r, a), at(x, y, r, b)
    return f"{move}{x1:.2f} {y1:.2f}A{r:.2f} {r:.2f} 0 {int(abs(b - a) > 180)} {int(b > a)} {x2:.2f} {y2:.2f}"


def sector(x, y, r, a, b, fill, **more):
    if b - a >= 359.9: return circle(x, y, r, fill, **more)
    return path(f"M{x:.2f} {y:.2f}" + arc(x, y, r, a, b, "L") + "Z", fill, **more) if b - a > .1 else ""


def rr(x, y, w, h, r=0):
    """Rounded rectangle as path data, for shapes with real holes (fill_rule=evenodd)."""
    return (f"M{x + r:.2f} {y:.2f}H{x + w - r:.2f}A{r} {r} 0 0 1 {x + w:.2f} {y + r:.2f}V{y + h - r:.2f}A{r} {r} 0 0 1 {x + w - r:.2f} {y + h:.2f}"
            f"H{x + r:.2f}A{r} {r} 0 0 1 {x:.2f} {y + h - r:.2f}V{y + r:.2f}A{r} {r} 0 0 1 {x + r:.2f} {y:.2f}Z")


def holed(outer, holes, fill, **more): return path(outer + "".join(holes), fill, fill_rule="evenodd", **more)
def light(shape_d, strength=.3): return path(shape_d, "#FFFFFF", opacity=strength)
def dim(shape_d, strength=.18): return path(shape_d, "#000000", opacity=strength)


def knurl(x, y, r, teeth, fill, turn=0.0, depth=8):
    step = 360 / teeth
    return poly([at(x, y, r - depth * (k in (0, 3)), turn + step * (i + k / 4)) for i in range(teeth) for k in range(4)], fill, fill, 4)


def iris(x, y, R, r, n=7, a="#3A2920", b="#A07A50"):
    """Aperture blades; the opening has the radius r and stays transparent."""
    turn, step = 75 * (1 - r / R), 360 / n
    corner = [at(x, y, r, turn + i * step) for i in range(n + 1)]
    ends = []
    for i in range(n):
        (px, py), (qx, qy) = corner[i], corner[i + 1]
        dx, dy = qx - px, qy - py
        size = math.hypot(dx, dy) or 1
        dx, dy = dx / size, dy / size
        b0 = (px - x) * dx + (py - y) * dy
        s = -b0 + math.sqrt(max(b0 * b0 - ((px - x) ** 2 + (py - y) ** 2 - R * R), 0))
        ends.append((px + dx * s, py + dy * s))
    body = ""
    for i in range(n):
        (vx, vy), (ex, ey), (fx, fy) = corner[i + 1], ends[i], ends[(i + 1) % n]
        tone = mix(a, b, .5 + .5 * cos((turn + (i + 1) * step + 70) * pi / 180))
        wx, wy = corner[(i + 2) % n]
        body += path(f"M{vx:.2f} {vy:.2f}L{ex:.2f} {ey:.2f}A{R} {R} 0 0 1 {fx:.2f} {fy:.2f}L{wx:.2f} {wy:.2f}Z", tone, tone, 1.5)
    for i in range(n):
        body += line(*corner[i], *ends[i], INK, max(R * .022, 4))
    return body


def burst(x, y, r, points, fill, inner=.45, turn=0.0, other=.72):
    return poly([at(x, y, r * (inner if i % 2 else 1 if i % 4 == 0 else other), turn + i * 180 / points) for i in range(points * 2)], fill, fill, 6)


def scene(kind, x, y, w, h, c=POSITIVE, r=0):
    """Small simple picture: hills, portrait, house, sea, mountains, tree."""
    X, Y = (lambda k: x + w * k), (lambda k: y + h * k)
    u = min(w, h)
    b = rect(x, y, w, h, 0, c["sky"])
    if kind == "hills":
        b += circle(X(.7), Y(.33), u * .15, c["sun"]) + path(f"M{x} {Y(.62)}Q{X(.25)} {Y(.4)} {X(.55)} {Y(.62)}T{x + w} {Y(.55)}V{y + h}H{x}Z", c["far"]) + path(f"M{x} {Y(.85)}Q{X(.4)} {Y(.62)} {x + w} {Y(.8)}V{y + h}H{x}Z", c["near"])
    elif kind == "portrait":
        b += rect(x, y, w, h, 0, c["far"]) + path(f"M{X(.5) - u * .4} {y + h}Q{X(.5) - u * .38} {Y(1) - u * .27} {X(.5)} {Y(1) - u * .27}T{X(.5) + u * .4} {y + h}Z", c["red"])
        b += rect(X(.5) - u * .08, Y(1) - u * .4, u * .16, u * .2, u * .07, c["sky"]) + ellipse(X(.5), Y(1) - u * .58, u * .24, u * .27, c["dark"]) + ellipse(X(.5) + u * .015, Y(1) - u * .53, u * .165, u * .2, c["light"])
        b += path(f"M{X(.5) - u * .2} {Y(1) - u * .56}Q{X(.5) + u * .04} {Y(1) - u * .6} {X(.5) + u * .09} {Y(1) - u * .74}Q{X(.5) + u * .2} {Y(1) - u * .7} {X(.5) + u * .2} {Y(1) - u * .55}L{X(.5) + u * .2} {Y(1) - u * .82}H{X(.5) - u * .2}Z", c["dark"])
    elif kind == "house":
        b += circle(X(.2), Y(.24), u * .1, c["sun"]) + rect(x, Y(.76), w, h * .24, 0, c["near"])
        b += rect(X(.2), Y(.48), w * .36, h * .32, 0, c["light"]) + path(f"M{X(.14)} {Y(.5)}L{X(.38)} {Y(.24)}L{X(.62)} {Y(.5)}Z", c["red"]) + rect(X(.42), Y(.6), w * .08, h * .2, 0, c["dark"]) + rect(X(.26), Y(.58), w * .09, h * .1, 0, c["dark"])
        b += rect(X(.77), Y(.5), w * .045, h * .32, 0, c["dark"]) + circle(X(.79), Y(.42), u * .17, c["near"]) + circle(X(.745), Y(.38), u * .08, c["far"])
    elif kind == "sea":
        b += circle(X(.3), Y(.4), u * .16, c["sun"]) + rect(x, Y(.56), w, h * .44, 0, c["far"]) + rect(x, Y(.8), w, h * .2, 0, c["near"])
        b += path(f"M{X(.52)} {Y(.66)}H{X(.86)}L{X(.79)} {Y(.76)}H{X(.58)}Z", c["dark"]) + path(f"M{X(.67)} {Y(.62)}V{Y(.2)}L{X(.85)} {Y(.62)}Z", c["light"]) + path(f"M{X(.645)} {Y(.62)}V{Y(.3)}L{X(.54)} {Y(.62)}Z", c["red"])
    elif kind == "mountains":
        b += circle(X(.78), Y(.25), u * .1, c["sun"]) + path(f"M{X(.3)} {y + h}L{X(.72)} {Y(.36)}L{X(1.1)} {y + h}Z", c["far"]) + path(f"M{X(-.15)} {y + h}L{X(.34)} {Y(.2)}L{X(.8)} {y + h}Z", c["near"]) + path(f"M{X(.34)} {Y(.2)}L{X(.21)} {Y(.41)}L{X(.29)} {Y(.37)}L{X(.35)} {Y(.45)}L{X(.4)} {Y(.37)}L{X(.46)} {Y(.41)}Z", c["light"])
    elif kind == "tree":
        b += circle(X(.74), Y(.5), u * .15, c["sun"]) + path(f"M{x} {Y(.8)}Q{X(.5)} {Y(.66)} {x + w} {Y(.8)}V{y + h}H{x}Z", c["near"])
        b += path(f"M{X(.37)} {Y(.84)}L{X(.39)} {Y(.5)}H{X(.44)}L{X(.47)} {Y(.84)}Z", c["dark"]) + ellipse(X(.41), Y(.36), u * .24, u * .22, c["dark"]) + ellipse(X(.36), Y(.3), u * .12, u * .09, c["near"])
    return clip(rect(x, y, w, h, r, "#fff"), b)


def print_card(kind, x, y, w, h, border=16, paper=CREAM, bottom=None):
    return rect(x, y, w, h, 6, paper) + scene(kind, x + border, y + border, w - 2 * border, h - border - (bottom or border))


# MARK: Cameras

@graphic("slr_camera", "Aparat lustrzanka", "music", "once", tags="aparat zdjęcie lustrzanka fotografia robić zdjęcia", scale=.26, x=.3, y=-.1)
def slr_camera(t):
    press = inout(seg(t, .08, .2)) - inout(seg(t, .5, .66))
    shut = inout(seg(t, .2, .36)) - inout(seg(t, .44, .62))
    cx, cy = 350, 300
    b = rect(102, 88 + 16 * press, 62, 60, 12, RED) + rect(92, 112, 82, 40, 8, STEEL)
    b += rect(202, 98, 68, 40, 8, DARK) + rect(210, 104, 10, 30, 3, METAL) + rect(230, 104, 10, 30, 3, METAL) + rect(250, 104, 10, 30, 3, METAL)
    b += rect(520, 84, 92, 24, 8, STEEL) + rect(534, 104, 64, 40, 4, DARK)
    b += rect(36, 128, 628, 324, 44, BROWN) + path("M36 226V172Q36 128 80 128H620Q664 128 664 172V226Z", METAL)
    b += path("M620 128Q664 128 664 172V408Q664 452 620 452H590Q634 452 634 408V172Q634 128 590 128Z", "#000", opacity=.18)
    b += path("M232 160L276 62Q282 48 298 48H402Q418 48 424 62L468 160Z", METAL) + path("M402 48Q418 48 424 62L468 160H436L390 48Z", "#000", opacity=.18) + rect(300, 76, 100, 34, 8, DARK)
    b += rect(70, 144, 120, 12, 6, WHITE, opacity=.6) + rect(560, 160, 54, 40, 10, INK) + rect(568, 166, 24, 12, 5, WHITE, opacity=.35)
    b += circle(cx, cy, 172, INK) + circle(cx, cy, 156, METAL) + circle(cx, cy, 142, DARK) + circle(cx, cy, 124, INK)
    b += "".join(line(*at(cx, cy, 146, a), *at(cx, cy, 153, a), BROWN, 7) for a in range(0, 360, 12))
    b += circle(cx, cy, 98, "#D98B2E") + circle(cx, cy, 98 * .6, "#7A3B16") + iris(cx, cy, 100, lerp(84, 14, shut))
    sweep = seg(t, .6, .84)
    b += clip(circle(cx, cy, 98, "#fff"), path(arc(cx, cy, 76, 285, 345), None, WHITE, 16, opacity=.75) + circle(cx + 42, cy + 46, 13, GLOW, opacity=.6)
              + (group(rect(-26, -140, 34, 280, 0, WHITE, opacity=.75) + rect(20, -140, 14, 280, 0, WHITE, opacity=.75), cx - 170 + 340 * sweep, cy, 28) if 0 < sweep < 1 else ""))
    return svg(700, 480, b)


@graphic("aperture_blades", "Przysłona", "music", "backForth", rest=.55, ways=("Przymyka się", "Otwiera się"), tags="przysłona obiektyw światło jasność głębia", scale=.24, x=.3, y=-.1)
def aperture_blades(t):
    r = lerp(168, 26, inout(t))
    b = holed(rr(24, 24, 452, 452, 226), [rr(74, 74, 352, 352, 176)], METAL) + "".join(line(*at(250, 250, 208, a + 5), *at(250, 250, 222, a + 5), STEEL, 11) for a in range(0, 360, 10))
    b += iris(250, 250, 184, r) + circle(250, 250, 186, None, INK, 18)
    a = lerp(40, 100, inout(t))
    b += path(arc(250, 250, 204, 36, 104), None, DARK, 18) + circle(*at(250, 250, 204, a), 17, RED) + path(arc(250, 250, 204, 292, 338), None, WHITE, 12, opacity=.7)
    return svg(500, 500, b)


@graphic("shutter_curtain", "Migawka", "music", "once", rest=.5, tags="migawka czas naświetlanie klatka ekspozycja", scale=.26, x=.3, y=-.1)
def shutter_curtain(t):
    x0, y0, w, h = 110, 100, 480, 280
    first, second = lerp(x0 - 24, x0 + w + 24, inout(seg(t, .12, .6))), lerp(x0 - 24, x0 + w + 24, inout(seg(t, .4, .88)))
    view = rect(x0, y0, w, h, 0, GLOW) + circle(350, 240, 220, AMBER, opacity=.55) + circle(350, 240, 118, WHITE) + circle(350, 240, 118, None, "#D98B2E", 12)
    def cloth(a, b, edge):
        return rect(a, y0, b - a, h, 0, DARK) + "".join(rect(a, y0 + 24 + i * 58, b - a, 12, 0, "#000", opacity=.25) for i in range(5)) + rect(edge - 9, y0, 18, h, 0, METAL)
    view += cloth(first, x0 + w + 40, first) + cloth(x0 - 40, second, second)
    b = holed(rr(28, 28, 644, 424, 40), [rr(x0, y0, w, h, 10)], BROWN) + clip(rect(x0, y0, w, h, 10, "#fff"), view) + rect(x0, y0, w, h, 10, None, INK, 12)
    b += "".join(rect(64, y, 572, 14, 7, METAL) for y in (66, 400)) + "".join(circle(x, y, 13, STEEL) + line(x - 6, y - 6, x + 6, y + 6, INK, 5) for x in (66, 634) for y in (170, 310))
    return svg(700, 480, b)


@graphic("film_advance_lever", "Naciąg filmu", "music", "once", tags="naciąg dźwignia następna klatka film przewiń", scale=.28, x=.28, y=-.1)
def film_advance_lever(t):
    swing = inout(seg(t, .1, .5)) * (1 - inout(seg(t, .58, .86))) * 130
    knob = 260 * inout(seg(t, .1, .5))
    b = rect(286, 24, 228, 120, 18, DARK) + "".join(rect(300 + i * 26, 50, 14, 48, 4, TAN) for i in range(8)) + rect(300, 28, 200, 14, 6, METAL)
    b += rect(36, 124, 728, 232, 70, METAL) + path("M36 280V286Q36 356 106 356H694Q764 356 764 286V280Q764 326 694 326H106Q36 326 36 280Z", "#000", opacity=.18)
    b += path("M296 124L330 330Q334 344 350 344H450Q466 344 470 330L504 124Z", SAND) + rect(352, 200, 96, 84, 8, DARK) + rect(370, 200, 60, 66, 4, STEEL) + rect(70, 146, 180, 12, 6, WHITE, opacity=.6)
    b += knurl(160, 244, 74, 28, DARK, knob) + circle(160, 244, 54, STEEL) + group(rect(148, 178, 24, 82, 12, CREAM) + circle(160, 186, 18, RED), turn=knob, about=(160, 244)) + circle(160, 244, 13, INK)
    b += knurl(552, 194, 42, 20, DARK) + circle(552, 194, 26, STEEL) + circle(700, 182, 27, STEEL) + circle(700, 182, 18, RED)
    lever = path("M626 258A40 40 0 0 1 674 206C706 236 724 300 706 372Q700 396 676 390Q654 384 658 360C662 326 654 300 626 258Z", DARK) + path("M674 384Q658 380 660 360L662 336L710 340Q710 356 706 372Q700 394 674 384Z", AMBER)
    b += group(lever, turn=52 - swing, about=(650, 244)) + circle(650, 244, 46, STEEL) + circle(650, 244, 30, METAL) + group(line(636, 244, 664, 244, INK, 9), turn=52 - swing, about=(650, 244))
    return svg(800, 440, group(b, x=-20))


@graphic("frame_counter", "Licznik klatek", "time", "whole", rest=.6667, ways=("Dolicza", "Odlicza"), tags="licznik klatki 36 ile zostało numer", scale=.2, x=.33, y=-.15)
def frame_counter(t):
    place = 36 * t
    now = math.floor(place + 1e-6) + inout(seg(place % 1, .55, 1)) if place < 35.999 else 36
    dial = rect(0, 0, 500, 500, 0, CREAM)
    for n in range(37):
        a = (n - now) * 37
        if abs(a) < 80:
            x, y = at(250, 560, 292, a)
            dial += group(label(x, y + 46, str(n), 124, RED if n == 36 else INK), turn=a, about=(x, y))
            for k in (0, 1):
                m = a - 18.5
                dial += line(*at(250, 560, 424, m), *at(250, 560, 392, m), BROWN, 11)
    b = circle(250, 250, 226, METAL) + path(arc(250, 250, 207, 285, 345), None, WHITE, 14, opacity=.75) + path(arc(250, 250, 207, 100, 190), None, "#000", 14, opacity=.18) + circle(250, 250, 186, INK)
    b += clip(circle(250, 250, 170, "#fff"), dial + circle(250, 590, 190, SAND) + rect(60, 60, 380, 60, 0, "#000", opacity=.12)) + path("M218 72H282L250 130Z", RED, INK, 10)
    return svg(500, 500, b)


@graphic("shutter_speed_dial", "Pokrętło czasów", "music", "once", tags="czas pokrętło ustawienia ekspozycja migawka", scale=.22, x=.33, y=-.12)
def shutter_speed_dial(t):
    speeds = [1, 8, 15, 30, 60, 125, 250, 500, 1000]
    step = 360 / len(speeds)
    place = 2 + sum(back(seg(t, .08 + i * .19, .2 + i * .19), 1.4) for i in range(4))
    b = circle(250, 262, 226, STEEL) + knurl(250, 262, 210, 44, DARK, -place * step, 12) + circle(250, 262, 178, INK)
    b += circle(250, 262, 172, BROWN)
    for i, s in enumerate(speeds):
        a = (i - place) * step
        x, y = at(250, 262, 134, a)
        b += group(label(x, y + 16, str(s), 46 if s < 1000 else 35, GLOW if s == 125 else CREAM), turn=a, about=(x, y))
    b += circle(250, 262, 84, METAL) + path(arc(250, 262, 66, 285, 345), None, WHITE, 12, opacity=.8) + circle(250, 262, 30, STEEL) + group(line(232, 262, 268, 262, INK, 10), turn=-place * step + 30, about=(250, 262))
    b += path("M214 20H286L250 84Z", RED, CREAM, 10)
    return svg(500, 510, b)


@graphic("light_meter", "Światłomierz", "music", "once", tags="światłomierz pomiar wskazówka jasność ekspozycja", scale=.26, x=.33, y=-.08)
def light_meter(t):
    k = out(seg(t, .12, .55))
    a = lerp(-46, 30, k) + 7 * sin(seg(t, .5, .92) * 6 * pi) * (1 - seg(t, .5, .92))
    b = rect(152, 150, 96, 40, 8, STEEL) + path("M104 152A96 96 0 0 1 296 152Q296 166 280 166H120Q104 166 104 152Z", CREAM) + path("M262 80A96 96 0 0 1 296 152Q296 166 280 166H244Q276 130 262 80Z", "#000", opacity=.12) + path(arc(200, 152, 72, 290, 335), None, "#FFFFFF", 14)
    b += rect(40, 180, 320, 392, 48, BROWN) + path("M312 180Q360 180 360 228V524Q360 572 312 572H282Q330 572 330 524V228Q330 180 282 180Z", "#000", opacity=.18)
    face = rect(72, 212, 256, 184, 0, CREAM)
    for i in range(6): face += path(arc(200, 420, 158, -50 + i * 17, -36 + i * 17), None, mix(DARK, AMBER, i / 5), 26, stroke_linecap="butt")
    face = face.replace('stroke-linecap="round" stroke-linejoin="round" stroke-linecap="butt"', 'stroke-linecap="butt"')
    face += line(200, 420, *at(200, 420, 176, a), INK, 14) + line(*at(200, 420, 110, a), *at(200, 420, 176, a), RED, 12)
    b += clip(rect(72, 212, 256, 184, 22, "#fff"), face) + rect(72, 212, 256, 184, 22, None, INK, 14) + path("M92 300V250Q92 232 110 232H150L100 300Z", WHITE, opacity=.35)
    b += knurl(200, 470, 82, 32, METAL) + circle(200, 470, 58, DARK) + "".join(line(*at(200, 470, 40, d), *at(200, 470, 48, d), CREAM, 9) for d in range(0, 360, 45)) + circle(200, 470, 22, AMBER)
    return svg(400, 600, b)


@graphic("focus_ring", "Pierścień ostrości", "music", "backForth", rest=.5, length=1.6, ways=("Oddala się", "Przybliża się"), tags="ostrość obiektyw odległość ustawianie pierścień", scale=.26, x=.32, y=-.08)
def focus_ring(t):
    turn = lerp(150, 0, inout(t))
    cx, R = 250, 200
    b = path("M84 44Q84 24 104 24H396Q416 24 416 44V96H84Z", DARK) + rect(68, 88, 364, 34, 8, METAL)
    b += rect(cx - R, 122, 2 * R, 136, 14, INK)
    for i in range(36):
        a = (i * 10 + turn) % 360
        if a > 180: a -= 360
        if abs(a) < 86:
            x, w = cx + R * sin(a * pi / 180), 20 * cos(a * pi / 180)
            b += rect(x - w / 2, 134, w, 112, 3, mix(TAN, BROWN, .5 + .5 * sin(a * pi / 180)))
    b += rect(cx - R, 258, 2 * R, 104, 0, CREAM)
    marks = [(w, i * 25 - 150) for i, w in enumerate((".5", ".7", "1", "2", "3", "5", "∞"))]
    inner = ""
    for words, a0 in marks:
        a = a0 + turn
        if abs(a) < 80:
            x, k = cx + R * sin(a * pi / 180), cos(a * pi / 180)
            glyph = path("M0 0C-10 -24 -34 -24 -34 0S-10 24 0 0S34 -24 34 0S10 24 0 0Z", None, RED, 13) if words == "∞" else label(0, 21, words, 58, INK)
            inner += group(glyph, x, 304, stretch=(max(k, .05), 1)) + rect(x - 5 * k, 340, 10 * k, 22, 0, BROWN)
    b += clip(rect(cx - R, 258, 2 * R, 104, 0, "#fff"), inner)
    b += rect(74, 362, 352, 74, 6, BROWN) + path("M250 370L282 420H218Z", RED, CREAM, 8) + "".join(circle(cx + d, 398, 7, SAND) for d in (-130, -90, 90, 130)) + rect(68, 436, 364, 30, 6, METAL) + rect(98, 466, 304, 34, 8, STEEL)
    b += path("M404 24Q416 24 416 44V88H432V122H440Q450 122 450 136V362H426V436H432V466H402V500H366V24Z", "#000", opacity=.2) + rect(92, 36, 22, 470, 0, WHITE, opacity=.16)
    return svg(500, 524, b)


@graphic("split_focus", "Klin ostrości", "music", "once", tags="ostrość celownik trafić dokładność wyostrzyć", ways=("Ostrzy", "Traci ostrość"), scale=.24, x=.3, y=-.1)
def split_focus(t):
    shift = 74 * (1 - back(seg(t, .12, .7), .9)) + 74 * -antic(t)
    def half(d):
        person = path("M250 292Q214 292 214 330V340C146 350 100 392 96 480H404C400 392 354 350 286 340V330Q286 292 250 292Z", BROWN) + ellipse(250, 216, 96, 112, DARK) + ellipse(256, 236, 68, 88, CREAM) + path("M160 236C150 150 190 100 256 104C322 104 354 156 340 240Q328 176 286 156Q262 218 176 226Z", DARK)
        return group(rect(-100, 0, 700, 500, 0, AMBER) + rect(-100, 0, 700, 500, 0, GLOW, opacity=.55) + person, x=d)
    lens = clip(rect(0, 0, 500, 246, 0, "#fff"), half(shift)) + clip(rect(0, 246, 500, 254, 0, "#fff"), half(-shift))
    done = seg(t, .68, .76)
    b = circle(250, 250, 226, INK) + clip(circle(250, 250, 196, "#fff"), lens + line(40, 246, 460, 246, mix(INK, CREAM, done), 10, opacity=f"{1 - .75 * done:.2f}"))
    b += "".join(line(*at(250, 250, 206, a), *at(250, 250, 216, a), SAND, 9) for a in range(0, 360, 10)) + circle(250, 250, 192, None, mix(CREAM, RED, done), 14)
    return svg(500, 500, b)


@graphic("analog_viewfinder", "Wizjer aparatu", "marks", "once", tags="wizjer celownik kadr ramka aparat", scale=.9, animation={"entrance": "fade", "loop": "none", "exit": "fade", "length": .4, "strength": 1})
def analog_viewfinder(t):
    y = 250 + 130 * (1 - back(seg(t, .12, .66), 1.4))
    corner = "".join(path(f"M{x + sx * 120} {yy}H{x + sx * 22}Q{x} {yy} {x} {yy + sy * 22}V{yy + sy * 100}", None, CREAM, 14) for x, sx in ((44, 1), (686, -1)) for yy, sy in ((44, 1), (456, -1)))
    corner += "".join(line(x, 44, x + 60, 44, CREAM, 10) + line(x, 456, x + 60, 456, CREAM, 10) for x in (240, 430)) + line(44, 215, 44, 285, CREAM, 10) + line(686, 215, 686, 285, CREAM, 10)
    corner += rect(305, 205, 120, 90, 14, None, AMBER, 12)
    corner += "".join(line(738 if i != 3 else 726, 100 + i * 50, 768, 100 + i * 50, RED if i == 3 else CREAM, 14 if i == 3 else 10) for i in range(7))
    corner += path(f"M706 {y - 18:.1f}L742 {y:.1f}L706 {y + 18:.1f}Z", AMBER, AMBER, 6)
    return svg(800, 500, back_plate(corner, 14, .5))


@graphic("self_timer", "Samowyzwalacz", "time", "once", length=2.8, ways=("Odlicza", "Nakręca się"), tags="samowyzwalacz odliczanie czekaj lampka autoportret", scale=.22, x=.32, y=-.12)
def self_timer(t):
    a = lerp(0, 180, seg(t, .06, .9))
    blinks = [(.08, .16), (.26, .34), (.44, .52), (.6, .67), (.74, .8), (.86, 1.1)]
    on = max(min(seg(t, p, p + .02), 1 - seg(t, q, q + .03)) for p, q in blinks)
    b = rect(92, 26, 70, 40, 12, STEEL) + rect(300, 22, 104, 50, 10, DARK) + rect(30, 54, 640, 400, 44, BROWN) + path("M30 148V98Q30 54 74 54H626Q670 54 670 98V148Z", METAL) + rect(64, 74, 220, 12, 6, WHITE, opacity=.6)
    b += path("M626 54Q670 54 670 98V410Q670 454 626 454H596Q640 454 640 410V98Q640 54 596 54Z", "#000", opacity=.18)
    b += circle(520, 292, 134, INK) + circle(520, 292, 120, METAL) + circle(520, 292, 106, DARK) + circle(520, 292, 78, "#D98B2E") + circle(520, 292, 48, "#7A3B16") + circle(520, 292, 78, None, INK, 14) + path(arc(520, 292, 58, 285, 345), None, WHITE, 14, opacity=.75)
    b += path(arc(218, 304, 122, 10, 170), None, INK, 16, opacity=.6) + "".join(circle(*at(218, 304, 122, d), 10, CREAM if d > a else AMBER) for d in (18, 54, 90, 126, 162))
    b += group(path("M188 304L199 190Q200 170 218 170Q236 170 237 190L248 304Z", METAL) + path("M218 170Q236 170 237 190L248 304H218Z", "#000", opacity=.18) + rect(198, 172, 40, 50, 18, RED), turn=a, about=(218, 304)) + circle(218, 304, 46, STEEL) + circle(218, 304, 32, METAL) + group(line(202, 304, 234, 304, INK, 10), turn=a, about=(218, 304))
    b += (glow(100, 212, 84, "#FF6A4A", .95 * on) if on > 0 else "") + circle(100, 212, 38, METAL) + circle(100, 212, 27, mix("#5A1B14", "#FF5A3C", on)) + circle(92, 203, 8, WHITE, opacity=f"{.4 + .5 * on:.2f}")
    return svg(700, 480, b)


@graphic("flash_unit", "Lampa błyskowa", "music", "once", rest=.45, tags="flesz błysk lampa światło zdjęcie", scale=.24, x=.3, y=-.12)
def flash_unit(t):
    ready = seg(t, .04, .1) * (1 - seg(t, .36, .4))
    fire = seg(t, .34, .4) * (1 - out(seg(t, .48, .92)))
    size = lerp(.55, 1, out(seg(t, .34, .46)))
    b = ""
    if fire > 0: b += group(glow(250, 200, 198, GLOW, 1) + burst(250, 200, 172 * size + 14, 16, GLOW, .7, 0, .82), opacity=fire)
    b += rect(196, 420, 108, 26, 6, STEEL) + rect(176, 444, 148, 24, 6, METAL) + rect(152, 272, 196, 154, 20, BROWN) + path("M328 272H348V406Q348 426 328 426H308Q328 426 328 406Z", "#000", opacity=.18)
    b += rect(88, 104, 324, 184, 28, DARK) + rect(88, 104, 324, 26, 13, WHITE, opacity=.12) + rect(118, 134, 264, 124, 12, mix("#CBB48F", "#FFFFFF", fire))
    b += "".join(rect(140 + i * 32, 134, 12, 124, 0, mix("#B39A74", "#FFFFFF", fire)) for i in range(8)) + rect(118, 188, 264, 16, 0, mix("#F3E2C2", "#FFFFFF", fire))
    if fire > .3: b += group(burst(250, 196, 170 * size, 8, "#FFFFFF", .34, 0, .6), opacity=fire)
    b += (glow(204, 350, 54, "#FF9A3C", .9 * ready) if ready else "") + circle(204, 350, 22, INK) + circle(204, 350, 14, mix("#6B2A17", "#FF8A3C", ready)) + circle(286, 350, 34, METAL) + line(286, 350, *at(286, 350, 22, 40), INK, 10)
    return svg(500, 500, b)


@graphic("flash_bulb", "Żarówka błyskowa", "music", "once", rest=.4, tags="błysk żarówka reporter dawne flesz", scale=.24, x=.3, y=-.1)
def flash_bulb(t):
    fire = seg(t, .2, .32) * (1 - out(seg(t, .44, .8)))
    burnt = seg(t, .4, .8)
    b = rect(212, 380, 76, 104, 18, DARK) + "".join(rect(212, 404 + i * 24, 76, 10, 0, STEEL) for i in range(3)) + rect(196, 366, 108, 30, 8, AMBER)
    b += circle(250, 208, 186, STEEL) + "".join(sector(250, 208, 178, i * 22.5, i * 22.5 + 22.5, mix(TAN if i % 2 else METAL, CREAM, .55 * (.5 + .5 * cos((i * 22.5 + 56) * pi / 180)))) for i in range(16))
    if fire > 0: b += group(circle(250, 208, 178, GLOW, opacity=.75) + burst(250, 208, 184, 12, "#FFFFFF", .5), opacity=fire)
    b += circle(250, 208, 52, mix(DARK, WHITE, fire)) + rect(222, 236, 56, 50, 8, AMBER)
    glass = "M250 102C300 102 322 144 316 180C312 210 284 220 280 246H220C216 220 188 210 184 180C178 144 200 102 250 102Z"
    tone = mix(mix("#F3E6CC", "#8A5A34", burnt), "#FFFFFF", fire)
    b += path(glass, tone, opacity=f"{lerp(.8, .97, max(burnt, fire)):.2f}") + path(glass, None, mix(BROWN, AMBER, fire), 10)
    if burnt < 1: b += group(path("M232 240V176L242 154L250 182L258 154L268 176V240", None, mix(BROWN, AMBER, min(1, fire * 1.5)), 9), opacity=1 - burnt)
    if burnt > 0: b += group(ellipse(238, 150, 34, 26, INK, opacity=.4) + ellipse(272, 184, 24, 30, INK, opacity=.4) + ellipse(222, 196, 18, 15, INK, opacity=.4), opacity=burnt)
    b += path("M208 166Q206 134 232 122", None, WHITE, 12, opacity=.85)
    return svg(500, 500, b)


def film_piece(x, y, w, h, hole=(14, 18), pitch=27, edge=12, start=None, color=FILM, opening=None):
    """Strip of 35 mm film with real holes; opening = list of transparent windows."""
    n = int((w - 6) // pitch)
    first = x + (w - n * pitch) / 2 + (pitch - hole[0]) / 2 if start is None else x + start
    holes = [rr(first + i * pitch, yy, hole[0], hole[1], 4) for i in range(n + 1) if first + i * pitch + hole[0] < x + w - 2 for yy in (y + edge, y + h - edge - hole[1])]
    return holed(rr(x, y, w, h, 0), holes + [rr(*o) for o in opening or []], color)


KINDS = ("hills", "portrait", "house", "sea", "mountains", "tree")


@graphic("film_canister", "Rolka filmu", "music", "once", ways=("Wysuwa się", "Zwija się"), tags="rolka klisza film negatyw kaseta", scale=.3, x=.26, y=-.12)
def film_canister(t):
    n = 5
    length = lerp(70, 560, inout(seg(t, .08, .86)))
    left = 215 + length - 560
    strip = film_piece(left - 30, 122, 540, 196, (14, 20), 27, 12, 8) + path(f"M{left + 509} 122H{left + 536}Q{left + 552} 122 {left + 552} 138V200Q{left + 552} 216 {left + 536} 216H{left + 526}Q{left + 510} 220 {left + 509} 236Z", FILM)
    for i in range(n): strip += scene(KINDS[i], left - 6 + i * 102, 164, 92, 112, NEGATIVE, 6)
    b = clip(rect(212, 60, 588, 320, 0, "#fff"), strip + rect(212, 122, 20, 196, 0, "#000", opacity=.3))
    b += rect(98, 28, 56, 60, 8, STEEL) + rect(112, 28, 12, 50, 4, WHITE, opacity=.4) + rect(196, 104, 28, 232, 8, DARK) + rect(36, 70, 180, 300, 0, AMBER) + rect(36, 190, 180, 120, 0, CREAM) + rect(36, 238, 180, 24, 0, RED) + rect(176, 90, 40, 260, 0, "#000", opacity=.18) + rect(56, 90, 20, 260, 0, WHITE, opacity=.4)
    b += rect(24, 62, 204, 38, 12, DARK) + rect(24, 340, 204, 38, 12, DARK) + rect(40, 70, 90, 10, 5, WHITE, opacity=.3) + rect(98, 376, 56, 20, 6, STEEL)
    return svg(800, 420, b)


@graphic("film_loading", "Zakładanie filmu", "music", "once", length=1.8, ways=("Zakłada się", "Wyjmuje się"), tags="założyć film klisza początek aparat przygotowanie", scale=.3, x=.26, y=-.1)
def film_loading(t):
    end = lerp(200, 800, inout(seg(t, .08, .72)))
    wind = inout(seg(t, .6, .94))
    b = rect(40, 28, 720, 40, 16, METAL) + rect(120, 14, 80, 24, 8, STEEL) + rect(620, 14, 60, 24, 8, RED) + rect(24, 50, 752, 366, 44, BROWN) + rect(56, 82, 688, 302, 24, INK)
    b += rect(204, 100, 418, 14, 5, STEEL) + rect(204, 352, 418, 14, 5, STEEL) + rect(268, 142, 266, 182, 8, "#D98B2E") + rect(268, 142, 266, 26, 8, "#000", opacity=.3) + circle(401, 236, 66, GLOW)
    # take-up spool
    r = 34 + 16 * wind
    b += rect(684 - 40, 92, 80, 26, 8, METAL) + rect(684 - 40, 348, 80, 26, 8, METAL) + rect(684 - 34, 112, 68, 242, 6, CREAM)
    b += "".join(rect(684 + 30 * sin(a) - 4 * cos(a), 118, 8 * cos(a), 230, 2, STEEL) for a in [((k / 6 + wind * 1.0) % 1 - .5) * pi for k in range(6)] if cos(a) > .1)
    strip = film_piece(180, 126, max(end - 180 - 90, 24), 214, (15, 20), 28, 12, 20)
    tip = max(end - 90, 204)
    strip += path(f"M{tip - 1:.1f} 126H{end - 14:.1f}Q{end} 126 {end} 142V210Q{end} 226 {end - 14:.1f} 226Q{tip} 232 {tip - 1:.1f} 262Z", FILM)
    b += clip(rect(180, 90, 506, 300, 0, "#fff"), strip)
    if wind > 0: b += rect(684 - r, 126, 2 * r, 214, 10, FILM) + rect(684 - r, 126, r * .5, 214, 8, WHITE, opacity=.15) + "".join(rect(684 + (r - 10) * sin(a) - 7 * cos(a), yy, 14 * cos(a), 20, 3, INK) for a in [((k / 5 + wind * 1.4) % 1 - .5) * pi for k in range(5)] for yy in (138, 308) if cos(a) > .15)
    # sprocket shaft
    b += rect(590, 92, 34, 40, 6, METAL) + rect(590, 334, 34, 40, 6, METAL)
    b += rect(74, 96, 116, 274, 0, AMBER) + rect(74, 190, 116, 90, 0, CREAM) + rect(74, 224, 116, 20, 0, RED) + rect(160, 110, 30, 250, 0, "#000", opacity=.18) + rect(86, 110, 14, 250, 0, WHITE, opacity=.4) + rect(66, 88, 132, 30, 8, STEEL) + rect(66, 350, 132, 30, 8, STEEL)
    return svg(800, 440, b)


@graphic("negative_strip", "Pasek negatywów", "music", "loop", tags="negatyw klisza pasek klatki taśma", scale=1.0, y=.3, animation={"entrance": "slideLeft", "loop": "none", "exit": "fade", "length": .4, "strength": 1})
def negative_strip(t):
    move = -500 * t
    holes = [rr(i * 25 + 5, y, 15, 20, 4) for i in range(62) for y in (16, 164)]
    b = holed(rr(0, 0, 1550, 200), holes, FILM) + "".join(scene(k, 14 + i * 250, 46, 222, 108, NEGATIVE, 8) for i, k in enumerate(("sea", "house") * 3))
    return svg(1000, 200, group(b, x=move))


@graphic("negative_to_positive", "Negatyw w pozytyw", "music", "once", rest=.52, ways=("Wywołuje się", "Odwraca się"), tags="negatyw pozytyw zmiana odwrócić przemiana", scale=.3, x=.28, y=-.1)
def negative_to_positive(t):
    x = lerp(39, 661, inout(seg(t, .1, .84)))
    old = film_piece(40, 40, 620, 420, (24, 30), 44, 14) + scene("house", 72, 98, 556, 304, NEGATIVE, 12)
    new = rect(40, 40, 620, 420, 10, CREAM) + scene("house", 72, 72, 556, 356, POSITIVE)
    b = clip(rect(x, 0, 720, 500, 0, "#fff"), old) + clip(rect(0, 0, x, 500, 0, "#fff"), new)
    k = min(seg(t, .08, .16), 1 - seg(t, .78, .86))
    if k > 0: b += group(rect(x - 34, 28, 68, 444, 34, GLOW, opacity=.45) + rect(x - 10, 24, 20, 452, 10, WHITE) + rect(x + 10, 28, 8, 444, 4, AMBER), opacity=k)
    return svg(700, 500, b)


def developing(palette, shapes, colour, ground="#8A7F70"):
    """The picture appears from grey: first its shapes, then its colours."""
    result = {}
    for key, value in palette.items():
        grey = sum(int(value[i:i + 2], 16) * w for i, w in ((1, .3), (3, .59), (5, .11)))
        result[key] = mix(ground, mix("#" + f"{round(grey * .95):02X}{round(grey * .9):02X}{round(grey * .8):02X}", value, colour), shapes)
    return result


@graphic("instant_photo", "Zdjęcie natychmiastowe", "music", "once", length=2.4, ways=("Wywołuje się", "Znika"), tags="natychmiastowe wywołuje się wspomnienie odbitka pojawia się", scale=.24, x=.32, y=-.1)
def instant_photo(t):
    c = developing(POSITIVE, inout(seg(t, .08, .6)), inout(seg(t, .4, .92)))
    b = shade(rect(40, 28, 400, 476, 14, CREAM)) + rect(40, 484, 400, 20, 10, SAND, opacity=.7) + scene("hills", 72, 62, 336, 330, c)
    b += path("M72 62H250L110 392H72Z", WHITE, opacity=.12) + rect(72, 62, 336, 330, 0, None, "#B9A17C", 5)
    return svg(480, 550, b)


@graphic("instant_camera", "Aparat natychmiastowy", "music", "once", tags="aparat wydruk natychmiast wysuwa zdjęcie", scale=.26, x=.32, y=-.05)
def instant_camera(t):
    y = lerp(-190, 0, back(seg(t, .14, .8), .4))
    flash = seg(t, .02, .07) * (1 - seg(t, .1, .22))
    card = rect(130, 352, 240, 226, 8, CREAM) + scene("hills", 152, 352, 196, 178, developing(POSITIVE, .75, .5)) + rect(130, 352, 240, 226, 8, None, SAND, 6)
    b = clip(rect(100, 344, 300, 256, 0, "#fff"), group(card, y=y) + rect(130, 344, 240, 20, 0, "#000", opacity=.3))
    b += path("M92 42Q96 24 116 24H384Q404 24 408 42L430 210H70Z", CREAM) + path("M384 24Q404 24 408 42L430 210H396L372 24Z", "#000", opacity=.14)
    b += rect(38, 200, 424, 158, 26, BROWN) + path("M436 200Q462 200 462 226V332Q462 358 436 358H408Q432 358 432 332V226Q432 200 408 200Z", "#000", opacity=.2) + rect(106, 322, 288, 20, 10, INK) + rect(38, 214, 424, 12, 0, AMBER)
    b += rect(114, 46, 92, 58, 10, INK) + rect(124, 56, 72, 38, 4, mix(SAND, "#FFFFFF", flash)) + "".join(rect(136 + i * 18, 56, 6, 38, 0, STEEL, opacity=.6) for i in range(4)) + rect(312, 48, 66, 54, 12, INK) + rect(322, 58, 46, 34, 6, BROWN) + rect(326, 62, 18, 12, 4, WHITE, opacity=.5)
    b += circle(250, 196, 104, INK) + circle(250, 196, 92, METAL) + circle(250, 196, 76, DARK) + circle(250, 196, 50, "#D98B2E") + circle(250, 196, 30, "#7A3B16") + path(arc(250, 196, 40, 285, 345), None, WHITE, 11, opacity=.8) + path(arc(250, 196, 84, 290, 340), None, WHITE, 8, opacity=.8)
    b += circle(104, 276, 30, INK) + circle(104, 276, 21, RED) + circle(98, 269, 6, WHITE, opacity=.5)
    if flash: b += group(glow(160, 75, 72, GLOW, 1) + burst(160, 75, 66, 8, "#FFFFFF", .4), opacity=flash)
    return svg(500, 600, b)


@graphic("developing_tray", "Kuweta z odbitką", "music", "once", length=2.4, ways=("Wywołuje się", "Znika"), tags="ciemnia wywoływanie kuweta odbitka proces", scale=.3, x=.28, y=-.1)
def developing_tray(t):
    rock = wave(t, 2) * (1 - seg(t, .8, .98))
    red = {"sky": "#E9A88A", "sun": "#F3C9AC", "far": "#C9745A", "near": "#7A2A1E", "dark": "#43140E", "light": "#F6CDB0", "red": "#8E2A1E"}
    c = {k: mix("#F3C4A6", v, inout(seg(t, .15, .85))) for k, v in red.items()}
    b = path("M58 40H586L664 16Q684 14 682 34L650 110V400Q650 440 610 440H58Q24 440 24 400V80Q24 40 58 40Z", METAL) + path("M24 380V400Q24 440 58 440H610Q650 440 650 400V380Q650 416 610 416H58Q24 416 24 380Z", "#000", opacity=.18) + rect(54, 52, 330, 11, 5, WHITE, opacity=.6)
    b += rect(56, 74, 562, 330, 24, "#4E1710")
    paper = rect(178, 100, 300, 276, 6, "#F6D0B4") + scene("portrait", 198, 120, 260, 236, c)
    water = rect(56, 74, 562, 330, 0, "#9E2F1F") + group(group(paper, turn=1.5 * rock, about=(330, 240)), x=10 * rock) + rect(56, 74, 562, 330, 0, "#B8392B", opacity=.2)
    for x, y, w in ((78, 150, 84), (92, 250, 60), (74, 350, 90), (500, 130, 96), (520, 226, 70)):
        d = 20 * wave(t, 2, y / 500) * (1 - .8 * seg(t, .8, 1))
        water += path(f"M{x + d:.1f} {y}q{w / 2} -14 {w} 0", None, "#FFC9A6", 11, opacity=.6)
    glare = 60 * rock
    water += path(f"M{236 + glare:.1f} 74h64l-120 330h-64Z", "#FFDCC4", opacity=.2)
    b += clip(rect(56, 74, 562, 330, 24, "#fff"), water) + rect(56, 74, 562, 14, 7, "#000", opacity=.2)
    tongs = path("M462 318L772 392L770 420L458 336Z", TAN) + path("M464 356L770 414L776 440L462 376Z", "#C98F55") + path("M452 312L520 328L516 352L450 336Z", RED) + path("M456 352L520 364L518 386L456 378Z", RED) + rect(752, 386, 28, 60, 12, BROWN)
    b += group(tongs, x=10 * rock)
    return svg(800, 480, b)


@graphic("developing_tank", "Koreks", "music", "loop", rest=0, tags="koreks wywoływacz mieszanie ciemnia chemia", scale=.24, x=.32, y=-.1)
def developing_tank(t):
    a = 180 * (inout(seg(t, .08, .36)) - inout(seg(t, .56, .84)))
    lag = 14 * (sin(pi * seg(t, .14, .44)) - sin(pi * seg(t, .62, .92)))
    body = rect(158, 40, 184, 66, 16, RED) + rect(158, 84, 184, 16, 0, "#000", opacity=.2) + "".join(rect(172 + i * 29, 52, 10, 30, 5, "#000", opacity=.18) for i in range(6)) + rect(126, 100, 248, 50, 14, BROWN) + path("M140 146H360L346 440Q344 460 324 460H176Q156 460 154 440Z", DARK) + rect(142, 108, 120, 10, 5, WHITE, opacity=.25)
    body += path("M360 146L346 440Q344 460 324 460H290Q312 460 314 440L326 146Z", "#000", opacity=.25)
    window = rect(188, 182, 124, 232, 26, "#fff")
    inside = rect(0, 0, 500, 500, 0, "#EBD3A6")
    spiral = "".join(rect(200, 214 + i * 38, 100, 13, 6, TAN) for i in range(5)) + rect(241, 182, 18, 232, 0, BROWN)
    fluid = group(rect(-100, 262, 700, 400, 0, "#B4672B", opacity=.72) + "".join(circle(210 + (i * 37) % 90, 292 + (i * 53 + 90 - 90 * ((2 * t + i * .3) % 1)) % 90, 7 + i % 3 * 2, GLOW, opacity=.85) for i in range(6)), turn=-a + lag, about=(250, 250))
    body += rect(178, 172, 144, 252, 34, STEEL) + clip(window, inside + spiral + fluid) + rect(200, 196, 12, 150, 6, WHITE, opacity=.55)
    return svg(500, 500, group(body, turn=a, about=(250, 250)))


@graphic("developer_pour", "Wlewanie wywoływacza", "music", "once", length=2, rest=.62, tags="wywoływacz chemia wlewać miarka przepis", scale=.27, x=.3, y=-.08)
def developer_pour(t):
    tip = lerp(86, 112, inout(seg(t, .04, .22))) - 26 * inout(seg(t, .8, .95))
    flow, stop = seg(t, .2, .3), seg(t, .78, .86)
    level = lerp(584, 372, seg(t, .29, .84))
    mx, my = 184, 196
    jug = "M68 318Q52 306 46 296H318V540Q318 572 286 572H108Q76 572 76 540V338Q76 324 68 318Z"
    b = path("M314 356H356Q392 356 392 392V452Q392 488 356 488H314", None, SAND, 24)
    b += path(jug, CREAM, opacity=.5)
    fluid = rect(0, level, 500, 300, 0, "#9A4F20") + rect(0, level, 500, 14, 0, AMBER)
    b += clip(path(jug, "#fff"), fluid)
    if flow > 0 and stop < 1:
        top, low = lerp(my + 6, level, stop), lerp(my + 6, level, flow)
        b += path(f"M{mx - 12} {top:.1f}L{mx - 12} {low:.1f}", None, "#9A4F20", 24, stroke_linecap="butt") + path(f"M{mx - 17} {top:.1f}L{mx - 17} {low:.1f}", None, AMBER, 6)
        if flow == 1 and stop == 0: b += ellipse(mx - 12, level + 5, 42 + 6 * wave(t, 6), 11, AMBER) + "".join(circle(mx - 12 + dx, level - 16 - 9 * abs(wave(t, 5, i / 3)), 7, "#9A4F20") for i, dx in enumerate((-40, 34)))
    b += path(jug, None, SAND, 14) + "".join(line(302, y, 302 - (60 if i % 2 else 36), y, INK, 10) for i, y in enumerate((536, 495, 454, 413, 372))) + path("M44 361L66 372L44 383Z", RED, RED, 8) + rect(96, 330, 12, 190, 6, WHITE, opacity=.6)
    bottle = path(f"M{mx - 24} {my + 6}V{my + 50}Q{mx - 24} {my + 70} {mx - 50} {my + 84}Q{mx - 72} {my + 96} {mx - 72} {my + 126}V{my + 284}Q{mx - 72} {my + 306} {mx - 50} {my + 306}H{mx + 50}Q{mx + 72} {my + 306} {mx + 72} {my + 284}V{my + 126}Q{mx + 72} {my + 96} {mx + 50} {my + 84}Q{mx + 24} {my + 70} {mx + 24} {my + 50}V{my + 6}Z", "#7A3F1E")
    bottle += rect(mx - 32, my - 4, 64, 28, 8, "#9C5A2E") + rect(mx - 72, my + 150, 144, 106, 0, CREAM) + rect(mx - 72, my + 166, 144, 14, 0, RED) + rect(mx - 46, my + 200, 92, 12, 6, BROWN) + rect(mx - 46, my + 224, 60, 12, 6, BROWN) + rect(mx + 42, my + 110, 14, 180, 7, WHITE, opacity=.35)
    return svg(520, 600, b + group(bottle, turn=-tip, about=(mx, my)))


@graphic("photo_enlarger", "Powiększalnik", "music", "once", length=1.8, tags="powiększalnik ciemnia powiększyć odbitka światło", scale=.28, x=.32, y=-.06)
def photo_enlarger(t):
    y = lerp(130, 0, back(seg(t, .08, .48), .5))
    on = seg(t, .54, .62)
    half = lerp(92, 146, 1 - y / 130)
    b = path("M66 470H430L464 566H12Z", BROWN) + rect(12, 562, 452, 22, 8, DARK)
    b += rect(372, 26, 40, 506, 8, METAL) + rect(396, 26, 16, 506, 6, "#000", opacity=.18) + rect(352, 510, 80, 26, 8, STEEL) + "".join(rect(380, 60 + i * 30, 12, 6, 3, STEEL) for i in range(15))
    cx = 200
    paper = path(f"M{cx - 104} 484H{cx + 104}L{cx + 140} 556H{cx - 140}Z", CREAM)
    b += paper
    if on:
        cone = f"M{cx - 20} {258 + y:.1f}H{cx + 20}L{cx + half:.1f} 546Q{cx} 566 {cx - half:.1f} 546Z"
        b += path(cone, GLOW, opacity=f"{.62 * on:.2f}") + path(f"M{cx - 9} {258 + y:.1f}H{cx + 9}L{cx + half * .55:.1f} 540H{cx - half * .55:.1f}Z", WHITE, opacity=f"{.6 * on:.2f}")
        b += group(clip(path(f"M{cx - 94} 490H{cx + 94}L{cx + 126} 550H{cx - 126}Z", "#fff"), scene("mountains", cx - 126, 490, 252, 60)), opacity=inout(seg(t, .62, .9)))
    head = rect(300, 118, 104, 44, 12, STEEL) + circle(392, 140, 32, DARK) + circle(392, 140, 17, AMBER) + path("M112 150V92Q112 30 200 30T288 92V150Z", RED) + path("M240 36Q288 48 288 92V150H254V92Q254 54 240 36Z", "#000", opacity=.18) + path("M136 104Q136 62 170 54", None, WHITE, 13, opacity=.5) + rect(96, 146, 208, 28, 8, METAL)
    head += "".join(path(f"M{128 + i * 13} {174 + i * 16}H{272 - i * 13}L{265 - i * 13} {190 + i * 16}H{135 + i * 13}Z", DARK if i % 2 == 0 else BROWN) for i in range(4)) + rect(164, 236, 72, 28, 6, STEEL)
    return svg(480, 610, b + group(head, y=y))


@graphic("safelight", "Lampa ciemniowa", "music", "once", ways=("Zapala się", "Gaśnie"), tags="czerwone światło ciemnia lampa nastrój cisza", scale=.26, x=.3, y=-.18)
def safelight(t):
    on = seg(t, .16, .22) * (1 - .6 * seg(t, .24, .28)) + .6 * seg(t, .32, .4)
    spread = out(seg(t, .3, .8))
    b = (glow(250, 296, 120 + 82 * spread, "#F0321E", .95 * on) if on else "") + line(250, 24, 250, 96, STEEL, 16) + rect(204, 14, 92, 26, 10, BROWN)
    if on: b += path(f"M158 300H342L{342 + 110 * spread:.1f} {300 + 176 * spread:.1f}Q250 {330 + 176 * spread:.1f} {158 - 110 * spread:.1f} {300 + 176 * spread:.1f}Z", "#FF5A3A", opacity=f"{.38 * on:.2f}")
    glass = "M160 246H340V288Q340 372 250 372T160 288Z"
    b += path(glass, mix("#6B1B14", "#F03A26", on)) + ellipse(250, 296, 52, 44, mix("#7A2219", "#FFB08A", on)) + path("M186 262V292Q188 322 206 338", None, WHITE, 14, opacity=.45)
    b += "".join(path(d, None, DARK, 11) for d in ("M250 250V372", "M160 250V288Q160 372 250 372T340 288V250", "M162 306Q250 330 338 306"))
    b += rect(216, 84, 68, 54, 12, DARK) + path("M206 130H294Q376 150 404 236Q408 256 388 256H112Q92 256 96 236Q124 150 206 130Z", CREAM) + path("M294 130Q376 150 404 236Q408 256 388 256H340Q352 176 270 130Z", "#000", opacity=.16) + rect(92, 240, 316, 22, 11, SAND) + path("M150 210Q170 170 208 156", None, "#FFFFFF", 14, opacity=.8)
    return svg(500, 500, b)


@graphic("darkroom_timer", "Zegar ciemniowy", "time", "whole", rest=.3, ways=("Odlicza", "Nakręca się"), tags="minutnik zegar czas odliczanie ciemnia", scale=.24, x=.32, y=-.12)
def darkroom_timer(t):
    a = 300 * (1 - seg(t, 0, .88))
    flash = 1 if t >= .88 and int((t - .88) / .045) % 2 == 0 or t >= .99 else 0
    b = path("M120 440L96 484H160L176 456ZM380 440L404 484H340L324 456Z", BROWN) + circle(250, 246, 222, METAL) + path(arc(250, 246, 206, 95, 190), None, "#000", 16, opacity=.18) + path(arc(250, 246, 206, 285, 340), None, WHITE, 14, opacity=.7) + circle(250, 246, 190, INK)
    b += sector(250, 246, 172, 0, a, RED, opacity=.85)
    b += "".join(line(*at(250, 246, 172, i * 30), *at(250, 246, 138 if i % 3 == 0 else 152, i * 30), GLOW, 16 if i % 3 == 0 else 10) for i in range(1, 12))
    b += (glow(250, 98, 70, GLOW, 1) if flash else "") + circle(250, 96, 20, "#FFFFFF" if flash else AMBER)
    b += group(path("M238 246L243 116Q250 96 257 116L262 246Z", "#FFF3C4") + rect(238, 246, 24, 50, 10, "#FFF3C4"), turn=a, about=(250, 246)) + circle(250, 246, 30, STEEL) + circle(250, 246, 16, CREAM)
    return svg(500, 500, b)


@graphic("print_drying_line", "Suszące się odbitki", "music", "loop", length=2.6, tags="odbitki suszenie sznurek klamerki zdjęcia", scale=.4, y=-.22)
def print_drying_line(t):
    y = lambda x: 56 + 44 * (1 - ((x - 400) / 400) ** 2)
    b = path(f"M0 56Q400 {56 + 88} 800 56", None, SAND, 12)
    for i, (x, kind) in enumerate(((112, "sea"), (304, "portrait"), (496, "tree"), (688, "mountains"))):
        top, turn = y(x), 5 * wave(t, 1, i * .29) + 1.2 * wave(t, 2, i * .4)
        card = print_card(kind, x - 78, top - 6, 156, 206, 15, CREAM) + rect(x - 78, top + 188, 156, 12, 4, "#000", opacity=.12)
        peg = rect(x - 13, top - 30, 26, 66, 8, TAN) + rect(x - 13, top - 30, 10, 66, 5, "#D6A26A") + rect(x - 17, top - 4, 34, 11, 4, STEEL)
        b += group(card + peg, turn=turn, about=(x, top))
        p = (t + i * .27) % 1
        cx, cy = at(x, top, -200, turn)
        side = 62 if i % 2 else -62
        size = out(seg(p, 0, .4)); fall = seg(p, .42, 1) ** 2
        if p < .97: b += group(path("M0 -20C10 -4 14 2 14 10A14 14 0 0 1 -14 10C-14 2 -10 -4 0 -20Z", WHITE, BROWN, 5), x=cx + side, y=cy + 16 + 116 * fall, scale=max(size, .01), opacity=1 - seg(p, .85, .97))
    return svg(800, 450, b)


@graphic("slide_projector", "Rzutnik slajdów", "music", "once", length=1.8, tags="rzutnik slajdy pokaz następne dawne", scale=.32, x=.24, y=-.1)
def slide_projector(t):
    step = inout(seg(t, .06, .28))
    drop = inout(seg(t, .3, .5))
    on = seg(t, .54, .62)
    b = path(f"M640 262L786 {262 - 116}V{352 + 96}L640 352Z", GLOW, opacity=f"{.75 * on:.2f}") + path("M640 288L786 226V368L640 326Z", WHITE, opacity=f"{.75 * on:.2f}") if on else ""
    b += rect(110, 420, 70, 26, 8, DARK) + rect(450, 420, 70, 26, 8, DARK) + rect(560, 252, 60, 110, 10, STEEL) + rect(610, 242, 40, 130, 12, DARK) + rect(560, 264, 50, 14, 0, WHITE, opacity=.3)
    # round tray, seen from the side: slots pass by
    b += rect(60, 96, 452, 116, 18, DARK)
    for i in range(24):
        a = (i + step) * 15 - 180
        if abs(a) < 84:
            x, k = 286 + 218 * sin(a * pi / 180), cos(a * pi / 180)
            b += rect(x - 11 * k, 74, 22 * k, 48, 2, SAND) + rect(x + 13 * k, 130, 8 * k, 76, 0, STEEL)
    b += rect(60, 108, 452, 20, 6, BROWN) + rect(244, 46, 84, 50, 12, STEEL) + rect(44, 206, 484, 26, 13, METAL)
    b += rect(44, 226, 530, 200, 34, BROWN) + path("M44 380V392Q44 426 78 426H540Q574 426 574 392V380Q574 400 540 400H78Q44 400 44 380Z", "#000", opacity=.2) + rect(74, 244, 90, 11, 5, WHITE, opacity=.3)
    b += "".join(rect(84, 284 + i * 28, 80, 12, 6, INK) for i in range(4)) + circle(494, 330, 36, METAL) + circle(494, 330, 20, RED)
    slide = rect(216, 252, 140, 138, 10, CREAM) + scene("sea", 238, 280, 96, 82, POSITIVE if on else {k: mix(v, INK, .45) for k, v in POSITIVE.items()}, 6)
    b += rect(200, 236, 172, 168, 16, INK) + clip(rect(208, 236, 156, 160, 10, "#fff"), (rect(200, 236, 172, 168, 0, AMBER, opacity=f"{on:.2f}") if on else "") + group(slide, y=lerp(-170, 0, drop)))
    return svg(800, 470, b)


def film_reel(x, y, r, turn, film):
    body = circle(x, y, r * film, FILM) + circle(x, y, r * film, None, INK, 6)
    holes = [rr(*[v - r * .19 for v in at(x, y, r * .57, turn + i * 72)], r * .38, r * .38, r * .19) for i in range(5)]
    return body + holed(rr(x - r, y - r, 2 * r, 2 * r, r), holes, METAL) + path(arc(x, y, r - 11, 285, 345), None, WHITE, 11, opacity=.7) + path(arc(x, y, r - 11, 105, 190), None, "#000", 11, opacity=.18) + circle(x, y, r * .2, DARK) + "".join(circle(*at(x, y, r * .11, turn + i * 72), r * .035, CREAM) for i in range(5))


@graphic("film_projector", "Projektor filmowy", "music", "loop", tags="projektor kino seans szpule film", scale=.32, x=.24, y=-.1)
def film_projector(t):
    k = .82 + .1 * wave(t, 4) + .08 * wave(t, 7, .3)
    b = path("M566 296L786 178V452L566 344Z", GLOW, opacity=f"{.72 * k:.2f}") + path("M566 308L786 252V384L566 332Z", WHITE, opacity=f"{.75 * k:.2f}")
    b += path("M150 420H470L500 474H120Z", DARK) + path("M196 230L160 130H200L258 230ZM392 230L420 140H460L452 230Z", STEEL)
    b += path("M254 172Q300 210 330 262M352 196Q392 230 372 262", None, FILM, 12)
    b += rect(170, 224, 300, 204, 30, BROWN) + path("M440 224Q470 224 470 254V398Q470 428 440 428H414Q442 428 442 398V254Q442 224 414 224Z", "#000", opacity=.2) + rect(470, 276, 56, 88, 8, STEEL) + rect(520, 264, 50, 112, 12, DARK) + rect(526, 274, 38, 12, 6, WHITE, opacity=.3)
    b += "".join(rect(200, 330 + i * 26, 84, 12, 6, INK) for i in range(3)) + circle(372, 312, 48, METAL) + circle(372, 312, 34, DARK) + group(rect(366, 284, 12, 56, 4, AMBER) + rect(344, 306, 56, 12, 4, AMBER), turn=180 * t, about=(372, 312)) + circle(222, 270, 16, RED) + circle(268, 270, 16, AMBER)
    b += film_reel(150, 124, 108, 144 * t, .8) + film_reel(434, 120, 96, 144 * t, .55)
    return svg(800, 500, b)


@graphic("cine_camera", "Kamera na taśmę", "music", "loop", rest=.45, tags="kamera film domowy nagrywać taśma super", scale=.26, x=.3, y=-.1)
def cine_camera(t):
    press = seg(t, .04, .12) * (1 - seg(t, .88, .96))
    b = group(rect(322, 330, 34, 62, 14, RED), x=-16 * press) + path("M196 312H330L318 456Q316 480 292 480H214Q190 480 192 456Z", DARK) + "".join(rect(206, 368 + i * 28, 80, 11, 5, STEEL) for i in range(3))
    b += rect(30, 92, 60, 92, 18, INK) + rect(76, 108, 70, 60, 8, STEEL) + path("M150 90Q154 40 200 40H330Q376 40 380 90", None, DARK, 24)
    b += rect(116, 82, 324, 258, 40, BROWN) + rect(116, 82, 324, 72, 36, METAL) + rect(116, 118, 324, 38, 0, METAL) + path("M400 82Q440 82 440 122V300Q440 340 400 340H372Q410 340 410 300V122Q410 82 372 82Z", "#000", opacity=.18) + rect(150, 98, 120, 11, 5, WHITE, opacity=.6)
    b += path("M590 146Q632 219 590 292Z", AMBER) + path("M598 172Q616 200 612 224", None, WHITE, 11, opacity=.8) + rect(436, 154, 40, 130, 8, STEEL) + rect(470, 138, 72, 162, 10, DARK) + "".join(rect(480 + i * 18, 150, 9, 138, 4, BROWN) for i in range(3)) + path("M540 124H584Q596 124 596 136V302Q596 314 584 314H540Z", INK) + rect(546, 134, 40, 11, 5, WHITE, opacity=.3)
    b += circle(238, 238, 82, INK) + circle(238, 238, 68, CREAM) + sector(238, 238, 68, 360 * t - 110, 360 * t, AMBER) + "".join(line(*at(238, 238, 50, i * 45), *at(238, 238, 60, i * 45), BROWN, 10) for i in range(8)) + group(line(238, 238, 238, 192, RED, 14), turn=360 * t, about=(238, 238)) + circle(238, 238, 15, INK)
    lamp = .5 + .5 * wave(t, 2)
    b += circle(366, 196, 18, INK) + circle(366, 196, 11, mix("#6B1B14", "#FF5A3C", lamp * press))
    g = sin(pi * seg(t, .3, .7))
    if g > 0: b += group(burst(614, 172, 46, 4, "#FFFFFF", .28, 0, 1) + burst(614, 172, 22, 4, GLOW, .4, 45, 1), turn=40 * g, about=(614, 172), scale=max(g, .01))
    return svg(680, 500, b)


@graphic("clapperboard", "Klaps filmowy", "music", "once", rest=.42, tags="klaps ujęcie akcja plan start", scale=.26, x=.3, y=-.1)
def clapperboard(t):
    a = -26 * out(seg(t, .06, .34)) * (1 - seg(t, .46, .56) ** 2)
    hit = seg(t, .55, .6) * (1 - seg(t, .7, .82))
    def stick(y, lean):
        s = rect(40, y, 480, 56, 8, CREAM) + "".join(path(f"M{60 + i * 96} {y}h48l{lean * 40} 56h-48Z", INK) for i in range(-1, 6))
        return clip(rect(40, y, 480, 56, 8, "#fff"), s) + rect(40, y, 480, 56, 8, None, STEEL, 6)
    b = rect(40, 214, 480, 262, 18, DARK) + rect(40, 214, 480, 262, 18, None, STEEL, 6) + rect(40, 214, 480, 40, 0, DARK) + stick(196, -1)
    b += line(62, 326, 498, 326, CREAM, 10) + line(62, 398, 498, 398, CREAM, 10) + line(208, 326, 208, 398, CREAM, 10) + line(354, 326, 354, 398, CREAM, 10) + rect(76, 284, 120, 14, 7, STEEL) + rect(76, 424, 90, 14, 7, STEEL) + rect(76, 354, 60, 14, 7, STEEL) + rect(226, 354, 60, 14, 7, STEEL) + rect(372, 354, 60, 14, 7, STEEL)
    b += group(stick(138, 1), turn=a, about=(66, 190)) + path("M40 146H104L88 244H40Z", METAL) + circle(66, 172, 9, INK) + circle(62, 222, 9, INK)
    if hit: b += group("".join(line(*at(536, 196, 24, d), *at(536, 196, 60, d), AMBER, 14) for d in (28, 90)) + line(500, 122, 512, 92, AMBER, 14), opacity=hit)
    return svg(610, 500, group(b, y=78, scale=.86, about=(300, 0)))


@graphic("film_leader_count", "Odliczanie z taśmy", "time", "once", length=3, rest=.2, tags="odliczanie trzy dwa jeden start zaraz kino", scale=.4)
def film_leader_count(t):
    place = min(t * 3, 2.9999)
    digit, a = 3 - int(place), 360 * (place % 1)
    b = rect(24, 24, 592, 452, 34, INK) + clip(rect(40, 40, 560, 420, 22, "#fff"), rect(40, 40, 560, 420, 0, CREAM) + sector(320, 250, 420, 0, a, "#C49A63"))
    b += line(40, 250, 600, 250, BROWN, 10) + line(320, 40, 320, 460, BROWN, 10) + circle(320, 250, 188, None, INK, 14) + circle(320, 250, 156, None, INK, 12)
    if a > 1: b += clip(rect(40, 40, 560, 420, 22, "#fff"), line(320, 250, *at(320, 250, 420, a), RED, 14))
    b += circle(320, 250, 128, CREAM, opacity=.55) + label(320, 340, str(digit), 250, INK)
    return svg(640, 500, b)


# MARK: Marks over the picture

FULL = {"isFullscreen": True, "scale": 1, "animation": {"entrance": "fade", "loop": "none", "exit": "fade", "length": .4, "strength": 1}}


@graphic("light_leak", "Prześwietlenie", "marks", "loop", length=3, rest=.5, tags="prześwietlenie światło blik klimat przeciek", **FULL)
def light_leak(t):
    k = .5 - .5 * wave(t, 1, .25)
    d = 70 * wave(t)
    b = group(glow(0, 0, 330, "#A8241A", .3 + .6 * k), x=0, y=270 + d, stretch=(1.15 + .3 * k, 1.5))
    b += group(glow(0, 0, 300, "#EE6A22", .25 + .7 * k), x=-20, y=210 + d * 1.5, stretch=(.8 + .35 * k, 1.35))
    b += group(glow(0, 0, 240, "#FFC25A", .15 + .85 * k), x=-20, y=250 + d * 1.8, stretch=(.5 + .4 * k, 1.5))
    b += group(glow(0, 0, 150, "#FFF1CC", .95 * k), x=-20, y=240 + d * 2, stretch=(.5 + .4 * k, 1.8))
    b += group(glow(0, 0, 200, "#C43A1E", .55 * k), x=960, y=430 - d, stretch=(.6, 1.6))
    return svg(960, 540, b)


@graphic("film_burn", "Przepalona klatka", "marks", "once", length=1.6, rest=.52, tags="przepalenie wypalona przejście taśma koniec", **FULL)
def film_burn(t):
    source = random.Random(8)
    waves = [(n, source.uniform(.02, .11) * 3 / n, source.random()) for n in (2, 3, 5, 7, 11)]
    def blob(x, y, r, spin=0.0, wild=1.0):
        points = []
        for i in range(90):
            f = 1 + wild * sum(p * wave(i / 90, n, q + spin) for n, p, q in waves)
            points.append((x + 1.18 * r * f * cos(i * pi / 45), y + r * f * sin(i * pi / 45)))
        return points
    size = 700 * seg(t, .06, .95) ** 1.7
    if size < 2: return svg(960, 540, rect(0, 0, 1, 1, 0, INK, opacity=.01))
    spots = [(500, 250, 1), (690, 380, .55), (300, 150, .42), (250, 420, .3)]
    b = ""
    for color, grow, more, wild, alpha in ((INK, 1.0, 46, 1.25, .35), (INK, 1.0, 26, 1.25, 1), ("#6B2E12", 1.0, 12, 1.1, 1), ("#D9702A", .97, 0, 1.1, 1), (GLOW, .9, -10, 1, 1), ("#FFFFFF", .8, -16, .9, 1)):
        for i, (x, y, k) in enumerate(spots):
            r = size * k * (1 if i == 0 else seg(t, .16 + i * .05, .9)) * grow + more * min(1, size * k / 60)
            if r > 2: b += poly(blob(x, y, r, .13 * t * 2 + i * .21, wild), color, opacity=alpha)
    for i in range(12):
        a, r0 = source.random() * 360, source.uniform(.96, 1.16)
        k = sin(pi * seg(t, .1 + i * .04, .45 + i * .04))
        x, y = at(500, 250, size * r0 + 24, a)
        if k > 0: b += circle(500 + (x - 500) * 1.18, y, (10 + 14 * source.random()) * k, "#D9702A", INK, 9)
    b += rect(0, 0, 960, 540, 0, "#FFFFFF", opacity=f"{seg(t, .8, 1):.3f}")
    return svg(960, 540, b)


@graphic("film_dust", "Kurz i rysy", "marks", "loop", rest=.15, tags="kurz rysy stary film zabrudzenia faktura", **FULL)
def film_dust(t):
    state = int(t * 18 + 1e-6) % 18
    r, slow = random.Random(300 + state), random.Random(40 + state // 3)
    b = ""
    for i in range(2 + state // 3 % 2):
        x = slow.uniform(60, 900) + r.uniform(-3, 3)
        top, low = (0, 540) if i == 0 else (r.uniform(0, 200), r.uniform(320, 540))
        b += path(f"M{x:.1f} {top:.0f}Q{x + r.uniform(-5, 5):.1f} 270 {x + r.uniform(-4, 4):.1f} {low:.0f}", None, CREAM if i % 2 == 0 else INK, 4, opacity=.7)
    for i in range(20):
        x, y, s, c = r.uniform(10, 950), r.uniform(10, 530), r.choice((4, 5, 6, 8, 12)), INK if i % 2 else WHITE
        b += poly([at(x, y, s * r.uniform(.6, 1.2), k * 60) for k in range(6)], c, c, 3, opacity=.85)
    for i in range(3):
        x, y, a = r.uniform(60, 900), r.uniform(60, 480), r.uniform(0, 360)
        b += group(path(f"M0 0c{r.uniform(10, 30):.0f} {r.uniform(-50, -20):.0f} {r.uniform(40, 70):.0f} {r.uniform(10, 40):.0f} {r.uniform(60, 90):.0f} {r.uniform(-30, 10):.0f}", None, INK if i % 2 else WHITE, 5, opacity=.85), x=x, y=y, turn=a)
    return svg(960, 540, b)


@graphic("hair_in_gate", "Włos w kadrze", "marks", "loop", tags="włos paproch stary film brud projekcja", **FULL)
def hair_in_gate(t):
    a, c = wave(t, 3) + .5 * wave(t, 7, .2), wave(t, 2, .15) + .5 * wave(t, 5)
    d = (f"M760 560C740 470 660 {402 + c:.1f} {556 + 2 * a:.1f} {408 + 2 * c:.1f}C{452 + 3 * a:.1f} {416 + 3 * c:.1f} {452 + 4 * a:.1f} {504 + 3 * c:.1f} {528 + 5 * a:.1f} {496 + 4 * c:.1f}"
         f"C{610 + 6 * a:.1f} {486 + 5 * c:.1f} {600 + 8 * a:.1f} {352 + 8 * c:.1f} {494 + 11 * a:.1f} {306 + 12 * c:.1f}C{410 + 14 * a:.1f} {272 + 16 * c:.1f} {318 + 18 * a:.1f} {290 + 24 * c:.1f} {262 + 22 * a:.1f} {356 + 32 * c:.1f}")
    return svg(960, 540, path(d, None, CREAM, 19, opacity=.45) + path(d, None, INK, 11))


WAX = "#C63D2D"


def wax(body, width, height, seed=3):
    """Red wax pencil: rough edge and paper grain that shows through; the grain stays in place while the line is drawn."""
    return (f'<filter id="wax{seed}" filterUnits="userSpaceOnUse" x="0" y="0" width="{width}" height="{height}"><feTurbulence type="fractalNoise" baseFrequency=".11" numOctaves="3" seed="{seed}" result="grain"/>'
            f'<feColorMatrix in="grain" type="matrix" values="0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 -9 0 0 0 6.4" result="holes"/><feDisplacementMap in="SourceGraphic" in2="grain" scale="13" xChannelSelector="R" yChannelSelector="G" result="rough"/>'
            f'<feComposite in="rough" in2="holes" operator="in"/></filter><g filter="url(#wax{seed})">{body}</g>')


@graphic("grease_ring", "Kółko kredką", "marks", "once", ways=("Rysuje się", "Ściera się"), tags="wybrane kółko kredka zaznacz to zdjęcie", scale=.42, animation={"entrance": "none", "loop": "none", "exit": "fade", "length": .4, "strength": 1})
def grease_ring(t):
    k = inout(seg(t, .02, .8))
    main = "M392 62C250 22 74 84 50 218C28 352 160 432 300 424C452 414 556 318 528 194C506 92 366 34 222 70"
    b = drawn(main, k, WAX, 25) + drawn("M396 74C256 36 90 96 64 220C44 344 168 420 298 412C440 402 542 312 516 198C496 108 372 52 236 80", clamp(k * 1.02 - .02), WAX, 12)
    return svg(580, 480, wax(b, 580, 480, 3))


@graphic("grease_cross", "Skreślenie kredką", "marks", "once", ways=("Rysuje się", "Ściera się"), tags="odrzucone skreślić nie kredka krzyżyk", scale=.34, animation={"entrance": "none", "loop": "none", "exit": "fade", "length": .4, "strength": 1})
def grease_cross(t):
    one, two = out(seg(t, .04, .38)), out(seg(t, .46, .82))
    b = drawn("M62 74Q230 210 442 434", one, WAX, 36) + drawn("M82 66Q250 206 450 416", clamp(one * 1.1 - .1), WAX, 13)
    b += drawn("M446 58Q290 226 54 428", two, WAX, 36) + drawn("M428 52Q268 220 46 408", clamp(two * 1.1 - .1), WAX, 13)
    return svg(500, 490, wax(b, 500, 490, 5))


@graphic("grease_crop", "Kadrowanie kredką", "marks", "once", ways=("Zacieśnia się", "Poszerza się"), tags="kadrowanie przyciąć kompozycja kredka wycinek", scale=.86, animation={"entrance": "fade", "loop": "none", "exit": "fade", "length": .4, "strength": 1})
def grease_crop(t):
    k = back(seg(t, .12, .7), .8) + antic(t)
    x1, x2, y1, y2 = lerp(66, 176, k), lerp(734, 652, k), lerp(62, 120, k), lerp(438, 398, k)
    lines = (f"M{x1 - 42:.1f} {y1 + 4:.1f}Q400 {y1 - 7:.1f} {x2 + 42:.1f} {y1 + 3:.1f}", f"M{x1 - 40:.1f} {y2 - 3:.1f}Q400 {y2 + 6:.1f} {x2 + 38:.1f} {y2 - 4:.1f}",
             f"M{x1 + 3:.1f} {y1 - 40:.1f}Q{x1 - 6:.1f} 250 {x1 + 2:.1f} {y2 + 40:.1f}", f"M{x2 - 2:.1f} {y1 - 38:.1f}Q{x2 + 6:.1f} 250 {x2 - 3:.1f} {y2 + 38:.1f}")
    return svg(800, 500, wax("".join(path(d, None, WAX, 21) for d in lines), 800, 500, 7))


STILL = {"animation": {"entrance": "fade", "loop": "none", "exit": "fade", "length": .4, "strength": 1}}


@graphic("contact_sheet", "Stykówka", "marks", tags="stykówka wybór sześć zdjęć arkusz siatka", scale=.92, **STILL)
def contact_sheet(t):
    sheet = [rr(38 + i * 244, y + 38, 236, 148, 5) for y in (20, 256) for i in range(3)]
    b = holed(rr(4, 4, 792, 492, 16), sheet, INK)
    for row, y in enumerate((20, 256)):
        b += holed(rr(16, y, 768, 224, 4), [rr(38 + i * 244, y + 38, 236, 148, 5) for i in range(3)], "#3E2D22")
        b += "".join(rect(28 + i * 26.7, yy, 14, 16, 4, CREAM) for i in range(28) for yy in (y + 11, y + 198) if not (yy > y + 100 and i % 9 in (4, 5)))
        b += "".join(label(162 + i * 240, y + 216, str(row * 3 + i + 1), 26, AMBER) for i in range(3))
    return svg(800, 500, b)


@graphic("negative_frame", "Ramka negatywu", "marks", tags="ramka negatyw perforacja klatka obramowanie", scale=.94, **STILL)
def negative_frame(t):
    holes = [rr(23 + i * 65.5, y, 34, 42, 9) for i in range(12) for y in (30, 428)]
    b = holed(rr(0, 4, 800, 492), holes + [rr(48, 102, 704, 296, 14)], FILM) + path(rr(48, 102, 704, 296, 14), None, "#4A2410", 10)
    b += "".join(label(x, 26, w, 24, AMBER) for x, w in ((400, "12"), (72, "11A"), (728, "12A"))) + path("M424 8L444 17L424 26Z", AMBER) + "".join(rect(120 + i * 22, 476, 10 if i % 3 else 16, 14, 0, AMBER) for i in range(10)) + label(400, 493, "12", 22, AMBER)
    return svg(800, 500, b)


@graphic("medium_format_frame", "Ramka średniego filmu", "marks", tags="kwadrat ramka czarna średni format obramowanie", scale=.62, **STILL)
def medium_format_frame(t):
    source = random.Random(21)
    def ring(d, rough, step):
        """Square at the distance d from the edge, filed by hand: long waves and small nicks."""
        points, n = [], int((500 - 2 * d) / step)
        phase = [source.random() for _ in range(4)]
        for side in range(4):
            for i in range(n):
                p, off = i / n, rough * (.7 * wave(i / n, 2, phase[side]) + .4 * wave(i / n, 7, phase[side] * 2) + source.uniform(-.45, .45))
                u, v = d + p * (500 - 2 * d), d + off
                points.append(((u, v), (500 - v, u), (500 - u, 500 - v), (v, 500 - u))[side])
        return "M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in points) + "Z"
    outer, inner = ring(27, 4, 7), ring(68, 4.5, 6)
    return svg(500, 500, holed(rr(4, 4, 492, 492, 5), [ring(40, 3, 30)], CREAM) + holed(outer, [inner], INK))


@graphic("deckle_frame", "Ząbkowana odbitka", "marks", tags="ząbki stara fotografia ramka dawne rodzina", scale=.8, **STILL)
def deckle_frame(t):
    source = random.Random(4)
    x0, y0, w, h = 22, 18, 656, 452
    d = f"M{x0} {y0}"
    for dx, dy, length, count in ((1, 0, w, 24), (0, 1, h, 17), (-1, 0, w, 24), (0, -1, h, 17)):
        step = length / count
        for i in range(count):
            deep = 15 + source.uniform(-3, 3)
            d += f"q{dx * step / 2 - dy * deep:.2f} {dy * step / 2 + dx * deep:.2f} {dx * step:.2f} {dy * step:.2f}"
    b = shade(holed(d + "Z", [rr(66, 62, 568, 364)], CREAM), 8, 6, .4)
    b += path(rr(66, 62, 568, 364), None, SAND, 10) + path(rr(48, 44, 604, 400, 4), None, TAN, 3, opacity=.7)
    return svg(700, 500, b)


@graphic("slide_mount", "Ramka slajdu", "marks", tags="slajd ramka przezrocze podpis kwadrat", scale=.5, **STILL)
def slide_mount(t):
    window = rr(76, 118, 348, 232, 24)
    b = holed(rr(18, 18, 464, 464, 30), [window], CREAM) + holed(rr(18, 18, 464, 464, 30), [rr(18, 12, 464, 458, 30)], SAND) + path(rr(56, 98, 388, 272, 34), None, SAND, 10) + path(window, None, STEEL, 10)
    b += circle(424, 58, 18, RED) + rect(56, 50, 190, 16, 8, SAND) + line(76, 410, 424, 410, TAN, 8) + line(76, 446, 300, 446, TAN, 8)
    return svg(500, 500, back_plate(b, 10, .3))


@graphic("album_corners", "Narożniki albumu", "marks", tags="album narożniki ramka zdjęcie pamiątka", scale=.8, **STILL)
def album_corners(t):
    one = path("M14 14H156Q166 16 160 26L26 160Q16 166 14 156Z", "#000", opacity=.3) + path("M8 8H150Q160 10 154 20L20 154Q10 160 8 150Z", DARK) + path("M8 8H60L8 60Z", BROWN) + path("M136 20L20 136", None, AMBER, 7) + path("M20 18H112", None, WHITE, 6, opacity=.25)
    return svg(700, 500, "".join(group(one, stretch=(sx, sy), x=x, y=y) for x, sx in ((0, 1), (700, -1)) for y, sy in ((0, 1), (500, -1))))


@graphic("oval_vignette", "Owalna ramka", "marks", tags="owal portret przodkowie dawne medalion", scale=.62, **STILL)
def oval_vignette(t):
    oval = lambda a, b: f"M{210 - a} 270A{a} {b} 0 1 0 {210 + a} 270A{a} {b} 0 1 0 {210 - a} 270Z"
    b = holed(rr(10, 10, 400, 520, 20), [oval(142, 196)], "#D2B287") + path(rr(26, 26, 368, 488, 10), None, "#A9804F", 5)
    b += '<radialGradient id="fade" gradientUnits="userSpaceOnUse" cx="0" cy="0" r="1" gradientTransform="translate(210 270) scale(142 196)"><stop offset=".74" stop-color="#E9D2AC" stop-opacity="0"/><stop offset="1" stop-color="#E9D2AC" stop-opacity=".92"/></radialGradient>' + path(oval(142, 196), "url(#fade)")
    b += path(oval(147, 201), None, CREAM, 13) + path(oval(160, 214), None, BROWN, 6)
    for sx, x in ((1, 0), (-1, 420)):
        for sy, y in ((1, 0), (-1, 540)):
            b += group(path("M46 128Q124 124 128 46M46 100Q96 96 100 46", None, BROWN, 6) + path("M48 48Q82 50 78 78Q50 82 48 48Z", RED), x=x, y=y, stretch=(sx, sy))
    return svg(420, 540, b)


@graphic("gate_weave_frame", "Drżący kadr kinowy", "marks", "loop", tags="projekcja drżenie kino ramka stary film", **FULL)
def gate_weave_frame(t):
    state = int(t * 18 + 1e-6) % 18
    r = random.Random(70 + state)
    x, y, a = (0, 0, 0) if state == 0 else (r.uniform(-7, 7), r.uniform(-10, 10), r.uniform(-.35, .35))
    mask = holed(rr(-80, -80, 1120, 700), [rr(52, 40, 856, 460, 58)], "#0E0907")
    soft = f'<filter id="soft" filterUnits="userSpaceOnUse" x="-80" y="-80" width="1120" height="700"><feGaussianBlur stdDeviation="7"/></filter><g filter="url(#soft)">{mask}</g>'
    return svg(960, 540, group(path(rr(56, 44, 848, 452, 56), None, "#A8562A", 12, opacity=.35) + soft, x=x, y=y, turn=a, about=(480, 270)))


# MARK: Prints and albums

@graphic("photo_album", "Album ze zdjęciami", "objects", "once", length=1.6, ways=("Następna strona", "Poprzednia strona"), tags="album wspomnienia rodzina strona przeglądać", scale=.34, x=.22, y=-.1)
def photo_album(t):
    PAGE, EDGE = "#4B3527", "#6B4E3A"
    def page(kinds):
        """A right page between x 400 and 752; kinds: pictures on it."""
        b = rect(400, 40, 352, 420, 10, PAGE) + rect(742, 46, 10, 408, 4, EDGE)
        if len(kinds) == 1: spots = [(446, 100, 260, 290)]
        else: spots = [(438, 66, 200, 158), (512, 262, 200, 162)]
        for kind, (x, y, w, h) in zip(kinds, spots):
            b += print_card(kind, x, y, w, h, 14)
            b += "".join(path(f"M{px} {py}h{34 * dx}L{px} {py + 34 * dy}Z", INK) for px, dx in ((x - 5, 1), (x + w + 5, -1)) for py, dy in ((y - 5, 1), (y + h + 5, -1)))
        return b
    def left(body): return group(body, stretch=(-1, 1), about=(400, 0))
    def pair(kinds):  # left page: pictures must not be mirrored
        b = left(rect(400, 40, 352, 420, 10, PAGE) + rect(742, 46, 10, 408, 4, EDGE))
        for kind, (x, y, w, h) in zip(kinds, [(94, 100, 260, 290)] if len(kinds) == 1 else [(88, 66, 200, 158), (162, 262, 200, 162)]):
            b += print_card(kind, x, y, w, h, 14) + "".join(path(f"M{px} {py}h{34 * dx}L{px} {py + 34 * dy}Z", INK) for px, dx in ((x - 5, 1), (x + w + 5, -1)) for py, dy in ((y - 5, 1), (y + h + 5, -1)))
        return b
    def turned(body, angle, right):
        k = abs(cos(angle)); lift = -.09 * sin(angle) * (1 if right else -1)
        return f'<g transform="translate(400 0) matrix({max(k, .004):.4f} {lift:.4f} 0 1 0 0) translate(-400 0)">{body}</g>'
    b = rect(18, 18, 764, 464, 26, RED) + rect(382, 18, 36, 464, 0, "#000", opacity=.25) + rect(18, 456, 764, 26, 13, "#000", opacity=.18)
    b += rect(48, 40, 704, 424, 10, STEEL) + pair(("portrait",)) + page(("mountains",))
    a = pi * inout(seg(t, .08, .8))
    if a < pi / 2: b += turned(page(("house", "sea")), a, True)
    else: b += turned(pair(("tree", "hills")), a, False)
    veil = pi * inout(seg(t, .16, .88))
    tissue = lambda x: rect(x, 46, 330, 408, 8, WHITE, opacity=.4)
    if veil < pi / 2: b += turned(tissue(402), veil, True)
    else: b += group(turned(tissue(68), veil, False), opacity=1 - .75 * seg(t, .7, .92))
    b += rect(393, 40, 14, 424, 6, INK, opacity=.7)
    return svg(800, 500, b)


@graphic("photo_pile", "Stos odbitek", "objects", "once", length=1.8, ways=("Spadają", "Znikają"), tags="odbitki stos dużo zdjęć wspomnienia zbiór", scale=.28, x=.3, y=-.1)
def photo_pile(t):
    places = [("sea", 250, 300, -16, 270, 210), ("tree", 330, 216, 13, 214, 264), ("mountains", 206, 214, -7, 270, 214), ("portrait", 292, 290, 5, 220, 264)]
    b = "".join(shade(print_card(k, x - 130, y - 105, 260, 210, 15, SAND), 6, 6, .35).replace("<g filter", f'<g transform="rotate({a} {x} {y})" filter') for k, x, y, a in (("hills", 290, 268, 24), ("house", 260, 262, -30)))
    for i, (kind, x, y, a, w, h) in enumerate(places):
        k = seg(t, .04 + i * .2, .26 + i * .2)
        if k > 0:
            e = back(k, .9)
            b += group(shade(print_card(kind, x - w / 2, y - h / 2, w, h, 16), lerp(26, 7, k), lerp(14, 6, k), .4), turn=a + 24 * (1 - e) * (-1) ** i, about=(x, y), scale=lerp(1.2, 1, e), opacity=seg(k, 0, .35), y=-50 * (1 - e))
    return svg(560, 520, b)


@graphic("print_envelope", "Koperta z odbitkami", "objects", "once", length=1.6, ways=("Otwiera się", "Zamyka się"), tags="koperta odbitki odebrać wyniki fotograf", scale=.28, x=.31, y=-.08)
def print_envelope(t):
    flap = cos(pi * inout(seg(t, .04, .4)))
    k = back(seg(t, .38, .84), .8)
    flap_shape = path("M52 0H468V96Q468 112 452 116L280 154Q260 158 240 154L68 116Q52 112 52 96Z", "#C98529" if flap > 0 else "#F2D7A0") + (rect(228, 112, 64, 26, 13, RED) if flap > 0 else "")
    lid = group(flap_shape, y=276, stretch=(1, flap if abs(flap) > .01 else .01))
    b = (lid if flap <= 0 else "") + rect(44, 270, 432, 306, 18, BROWN)
    for i, (kind, a, dx) in enumerate((("sea", -14, -74), ("tree", 13, 74), ("portrait", -2, 0))):
        card = shade(print_card(kind, 160, 74 + (i < 2) * 24, 200, 250, 15), 3, 5, .35)
        b += clip(rect(-50, -50, 640, 520, 0, "#fff"), group(card, x=dx * max(k, 0), y=236 * (1 - k), turn=a * max(k, 0), about=(260, 420))) if t > .3 else ""
    b += path("M44 330Q44 306 68 306H190Q206 340 260 340T330 306H452Q476 306 476 330V558Q476 576 458 576H62Q44 576 44 558Z", AMBER) + path("M44 540V558Q44 576 62 576H458Q476 576 476 558V540Q476 552 458 552H62Q44 552 44 540Z", "#000", opacity=.18)
    b += rect(44, 368, 432, 16, 0, RED) + rect(74, 408, 372, 104, 10, CREAM) + film_piece(84, 422, 352, 76, (9, 10), 18, 6)
    b += "".join(scene(kind, 96 + i * 84, 442, 76, 36, NEGATIVE, 3) for i, kind in enumerate(("hills", "house", "mountains", "sea"))) + path("M74 418Q74 408 84 408H250L170 512H84Q74 512 74 502Z", WHITE, opacity=.25)
    if flap > 0: b += lid
    return svg(600, 600, group(b, x=40))


@graphic("photo_loupe", "Lupa na negatywie", "music", "backForth", length=2, rest=.66, tags="lupa sprawdzić szczegół negatyw wybór", scale=.4, x=.0, y=-.15)
def photo_loupe(t):
    x = lerp(196, 604, inout(t))
    strip = film_piece(16, 116, 768, 168, (15, 18), 32, 10) + "".join(scene(kind, 34 + i * 186, 152, 174, 96, NEGATIVE, 6) for i, kind in enumerate(("mountains", "portrait", "house", "sea")))
    b = strip + circle(x + 8, 214, 158, "#000", opacity=.28) + circle(x, 200, 160, INK) + knurl(x, 200, 158, 48, DARK, 0, 7) + circle(x, 200, 140, METAL) + path(arc(x, 200, 133, 100, 190), None, "#000", 12, opacity=.2) + path(arc(x, 200, 133, 285, 340), None, WHITE, 11, opacity=.85)
    big = rect(x - 130, 60, 260, 280, 0, "#F6D9A6") + group(strip, about=(x, 200), scale=1.8)
    b += clip(circle(x, 200, 124, "#fff"), big) + circle(x, 200, 124, None, INK, 10) + path(arc(x, 200, 102, 290, 345), None, WHITE, 15, opacity=.8)
    return svg(800, 400, b)


@graphic("photo_tripod", "Statyw", "music", "once", length=1.5, ways=("Rozkłada się", "Składa się"), tags="statyw stabilnie nogi ustawić plener", scale=.28, x=.33, y=-.04)
def photo_tripod(t):
    long, wide = back(seg(t, .06, .46), .7), back(seg(t, .4, .8), .8)
    a = lerp(3.5, 23, wide)
    length = 236 + 190 * max(long, 0)
    top = 572 - length * cos(a * pi / 180)
    def leg(shadow):
        b = rect(-13, 60, 26, length - 74, 5, METAL) + rect(3, 60, 10, length - 74, 4, "#000", opacity=.2) + path(f"M-13 {length - 20:.1f}H13L4 {length:.1f}H-4Z", INK)
        b += rect(-23, 6, 17, 214, 6, TAN) + rect(6, 6, 17, 214, 6, "#8A5A30") + "".join(rect(-25, y, 50, 18, 5, STEEL) for y in (80, 204)) + circle(0, 213, 11, RED)
        return b + (rect(-25, 6, 50, 214, 6, "#000", opacity=.28) if shadow else "")
    b = group(leg(True), x=240, y=top, stretch=(1, cos(a * pi / 180) + .02)) + group(leg(False), x=240 - 26, y=top, turn=a) + group(leg(False), x=240 + 26, y=top, turn=-a)
    b += path(f"M186 {top - 12:.1f}H294L282 {top + 34:.1f}H198Z", BROWN) + rect(222, top - 62, 36, 56, 6, METAL) + rect(242, top - 62, 16, 56, 4, "#000", opacity=.18) + rect(168, top - 86, 144, 30, 10, DARK) + rect(178, top - 80, 80, 8, 4, WHITE, opacity=.3) + rect(230, top - 102, 20, 20, 4, STEEL) + circle(214, top + 10, 9, AMBER) + circle(266, top + 10, 9, AMBER)
    b += group(rect(258, top - 46, 96, 15, 7, STEEL) + rect(330, top - 53, 60, 28, 12, RED), turn=26, about=(258, top - 40))
    return svg(480, 600, b)


@graphic("cable_release", "Wężyk spustowy", "music", "once", tags="wężyk spust wyzwolić długi czas spokojnie", scale=.28, x=.3, y=-.1)
def cable_release(t):
    k = inout(seg(t, .12, .32)) - inout(seg(t, .72, .9))
    cable = "M140 250C140 420 316 452 372 340C420 236 316 158 262 226C196 316 330 440 460 432C570 424 588 380 588 296"
    b = path(cable, None, INK, 32) + path(cable, None, BROWN, 24) + path(cable, None, TAN, 14, stroke_dasharray="4 20")
    b += rect(128, 60 + 44 * k, 24, 90, 4, METAL) + rect(94, 28 + 44 * k, 92, 34, 16, RED) + rect(106, 34 + 44 * k, 44, 9, 4, WHITE, opacity=.4)
    b += rect(66, 130, 148, 30, 15, STEEL) + rect(80, 136, 70, 8, 4, WHITE, opacity=.4) + path("M108 158H172L164 246Q162 262 140 262T116 246Z", METAL) + path("M150 158H172L164 246Q162 262 144 262Z", "#000", opacity=.18)
    b += rect(581, 132 - 62 * k, 14, 80, 6, AMBER) + (circle(588, 74, 8, GLOW) if k > .95 else "") + rect(568, 146, 40, 48, 5, METAL) + "".join(rect(564, 150 + i * 13, 48, 7, 3, STEEL) for i in range(4)) + rect(552, 194, 72, 62, 10, STEEL) + "".join(rect(562 + i * 15, 200, 7, 50, 3, DARK) for i in range(4)) + rect(566, 254, 44, 56, 8, METAL)
    if k > .9: b += group("".join(line(*at(588, 82, 40, a), *at(588, 82, 62, a), RED, 12) for a in (-58, 0, 58)), opacity=seg(k, .9, 1))
    return svg(680, 470, b)


@graphic("folding_camera", "Aparat mieszkowy", "music", "once", length=1.6, ways=("Rozkłada się", "Składa się"), tags="mieszek stary aparat rozłożyć historia dawne", scale=.28, x=.3, y=-.1)
def folding_camera(t):
    fall = back(seg(t, .06, .4), .5) * 90
    k = back(seg(t, .38, .82), .6)
    x = lerp(196, 456, k)
    b = ""
    if t > .3:
        folds, n = [], 7
        top, low = [], []
        for i in range(2 * n + 1):
            p = i / (2 * n)
            px, inset = lerp(176, x, p), 0 if i % 2 == 0 else 15
            top.append((px, lerp(104, 150, p) + inset)); low.append((px, lerp(372, 344, p) - inset))
        for i in range(2 * n): folds.append(poly([top[i], top[i + 1], low[i + 1], low[i]], RED if i % 2 == 0 else "#7E2519"))
        bellows = "".join(folds)
        front = rect(x - 6, 128, 34, 252, 10, METAL) + rect(x + 12, 128, 16, 252, 8, "#000", opacity=.18) + rect(x + 28, 178, 34, 130, 8, DARK) + rect(x + 60, 192, 24, 102, 8, STEEL) + path(f"M{x + 84:.1f} 204Q{x + 104:.1f} 243 {x + 84:.1f} 282Z", AMBER) + rect(x - 2, 98, 12, 36, 4, STEEL) + rect(x - 14, 84, 40, 22, 6, DARK)
        b += bellows + front
    bed = rect(168, 60, 26, 334, 12, BROWN) + rect(168, 74, 10, 300, 4, METAL) + rect(186, 76, 8, 300, 4, "#000", opacity=.2)
    b += group(group(bed, stretch=(1, 1.06), about=(181, 394)), turn=fall, about=(181, 394))
    b += rect(64, 40, 64, 26, 6, STEEL) + rect(74, 24, 44, 20, 6, DARK) + rect(36, 60, 142, 352, 28, BROWN) + rect(36, 60, 142, 44, 20, METAL) + rect(36, 372, 142, 40, 18, METAL) + rect(150, 60, 28, 352, 12, "#000", opacity=.2) + rect(52, 70, 70, 9, 4, WHITE, opacity=.6) + rect(20, 170, 20, 130, 8, STEEL) + circle(181, 394, 15, AMBER)
    return svg(600, 440, b)


def booth_face(x, y, w, h, mood):
    """One picture of the photo booth: the same person, four faces."""
    cx, cy = x + w / 2 + (0, 4, -4, 0)[mood], y + h * .5 + (0, 3, 0, -2)[mood]
    b = rect(x, y, w, h, 0, RED) + "".join(rect(x + i * w / 6, y, w / 14, h, 0, "#000", opacity=.18) for i in range(7))
    b += path(f"M{cx - 66} {y + h}Q{cx - 60} {cy + 48} {cx} {cy + 48}T{cx + 66} {y + h}Z", AMBER) + rect(cx - 13, cy + 26, 26, 34, 10, "#DDAE7E")
    head = ellipse(cx, cy - 8, 45, 46, INK) + circle(cx, cy - 56, 17, INK) + ellipse(cx, cy + 4, 35, 38, "#F0CDA0") + path(f"M{cx - 38} {cy}Q{cx - 34} {cy - 40} {cx} {cy - 40}T{cx + 38} {cy}Q{cx + 24} {cy - 22} {cx} {cy - 22}T{cx - 38} {cy}Z", INK)
    eye = lambda s, r=5: circle(cx + s * 14, cy, r, INK)
    shut = lambda s: path(f"M{cx + s * 14 - 8} {cy + 2}q8 -9 16 0", None, INK, 5)
    if mood == 0: head += eye(-1) + eye(1) + path(f"M{cx - 14} {cy + 18}q14 14 28 0", None, INK, 5)
    if mood == 1: head += eye(-1, 6.5) + eye(1, 6.5) + ellipse(cx, cy + 24, 8, 11, "#6B1B14") + path(f"M{cx - 22} {cy - 13}q8 -6 16 0M{cx + 6} {cy - 13}q8 -6 16 0", None, INK, 4)
    if mood == 2: head += eye(-1) + shut(1) + path(f"M{cx - 14} {cy + 17}H{cx + 14}", None, INK, 5) + path(f"M{cx - 4} {cy + 19}h15v8a7.5 7.5 0 0 1 -15 0Z", WAX)
    if mood == 3: head += shut(-1) + shut(1) + path(f"M{cx - 19} {cy + 14}H{cx + 19}Q{cx + 16} {cy + 35} {cx} {cy + 35}T{cx - 19} {cy + 14}Z", "#6B1B14") + rect(cx - 14, cy + 14, 28, 7, 2, WHITE)
    return clip(rect(x, y, w, h, 4, "#fff"), b + group(head, turn=(0, 0, 9, -7)[mood], about=(cx, cy + 40)))


@graphic("photo_booth_strip", "Pasek z fotobudki", "music", "once", length=2.4, ways=("Wysuwa się", "Chowa się"), tags="fotobudka miny pasek cztery zabawa", scale=.24, x=.36, y=0)
def photo_booth_strip(t):
    k = sum(back(seg(t, .04 + i * .22, .2 + i * .22), .8) for i in range(4)) / 4
    strip = rect(54, 44, 192, 540, 8, CREAM) + "".join(booth_face(70, 60 + i * 129, 160, 118, i) for i in range(4)) + rect(238, 44, 8, 540, 4, "#000", opacity=.1)
    b = clip(rect(0, 48, 300, 552, 0, "#fff"), group(strip, y=-540 * (1 - k)) + rect(54, 48, 192, 16, 0, "#000", opacity=.3))
    b += rect(20, 14, 260, 46, 16, METAL) + rect(20, 42, 260, 18, 8, "#000", opacity=.18) + rect(44, 40, 212, 13, 6, INK) + rect(38, 21, 110, 8, 4, WHITE, opacity=.7)
    return svg(300, 600, b)


@graphic("photographer_person", "Osoba z aparatem", "people", "once", length=1.6, tags="fotograf osoba robi zdjęcie twórca pasja", scale=.3, x=.28, y=.05)
def photographer_person(t):
    k = back(seg(t, .1, .48), .6)
    y = lerp(398, 236, k)
    SKIN, SHADE = "#E9BE90", "#CF9C6A"
    b = path("M60 500C62 402 116 364 196 350H304C384 364 438 402 440 500Z", RED) + path("M304 350C384 364 438 402 440 500H384C384 420 350 372 290 350Z", "#000", opacity=.18) + path("M196 350L250 404L304 350L290 336H210Z", CREAM)
    b += rect(214, 286, 72, 84, 30, SHADE) + ellipse(250, 176, 104, 112, DARK) + path("M146 180Q136 296 176 306H324Q364 296 354 180Z", DARK) + ellipse(250, 212, 74, 92, SKIN)
    b += path("M170 214C168 130 206 106 256 106C314 106 336 150 330 214C318 184 304 166 288 152C262 180 214 190 170 214Z", DARK) + path("M190 112Q214 84 252 80", None, BROWN, 12)
    b += circle(222, 218, 9, INK) + circle(280, 218, 9, INK) + path("M206 198q15 -9 30 -2M266 196q15 -7 30 2", None, DARK, 8) + path("M226 262q24 18 48 0", None, BROWN, 9) + path("M250 224v18", None, SHADE, 8)
    strap = seg(k, 0, 1)
    b += path(f"M176 {y - 26:.1f}Q{lerp(196, 158, strap):.0f} {lerp(330, 310, strap):.0f} 206 348M324 {y - 26:.1f}Q{lerp(304, 342, strap):.0f} {lerp(330, 310, strap):.0f} 294 348", None, BROWN, 11)
    cam = rect(168, y - 48, 164, 104, 18, DARK) + rect(168, y - 48, 164, 34, 14, METAL) + path(f"M216 {y - 46:.1f}L226 {y - 70:.1f}H274L284 {y - 46:.1f}Z", METAL) + circle(250, y + 8, 46, INK) + circle(250, y + 8, 38, METAL) + circle(250, y + 8, 28, "#D98B2E") + circle(250, y + 8, 15, "#7A3B16") + path(arc(250, y + 8, 21, 285, 345), None, WHITE, 7, opacity=.8)
    b += cam
    press = 7 * (seg(t, .56, .62) - seg(t, .72, .8))
    for s in (-1, 1):
        hx, hy = 250 + s * 92, y + 16
        sx, sy, ex, ey = 250 + s * 146, 418, 250 + s * lerp(178, 190, k), lerp(500, 446, k)
        arm = f"M{sx} {sy + 30}Q{ex:.1f} {ey + 26:.1f} {250 + s * 112:.1f} {hy + 34:.1f}"
        b += path(arm, None, "#8E2A1F" if s > 0 else "#A63226", 58) + line(250 + s * 116, hy + 40, 250 + s * 105, hy + 22, CREAM, 44) + ellipse(hx + s * 6, hy + 4, 24, 32, SHADE if s > 0 else SKIN)
        b += "".join(line(hx + s * 10, hy - 14 + i * 17, hx - s * 20, hy - 10 + i * 16, SKIN if i % 2 == 0 else "#DDAE7E", 17) for i in range(3))
    b += line(158, y - 20, 188, y - 48 + press, SKIN, 17)
    f = sin(pi * seg(t, .62, .84))
    if f > 0: b += group(glow(250, y - 62, 104, GLOW, 1) + burst(250, y - 62, 80, 8, "#FFFFFF", .36), opacity=min(1, f * 1.5))
    return svg(500, 500, b)


SEGMENTS = {"a": (0, 0, 1), "b": (1, 0, 0), "c": (1, 1, 0), "d": (0, 2, 1), "e": (0, 1, 0), "f": (0, 0, 0), "g": (0, 1, 1)}


@graphic("date_imprint", "Data na zdjęciu", "time", "once", ways=("Zapala się", "Gaśnie"), tags="data dzień rok kiedy pomarańczowa", scale=.26, x=.3, y=.3, animation={"entrance": "none", "loop": "none", "exit": "fade", "length": .3, "strength": 1})
def date_imprint(t):
    def bar(x, y, kind):
        column, row, flat = SEGMENTS[kind]
        px, py, n, h = x + column * 76, y + row * 72, 72 if not flat else 76, 11
        shape = [(6, 0), (6 + h, -h), (n - 6 - h, -h), (n - 6, 0), (n - 6 - h, h), (6 + h, h)]
        return [(px + u, py + v) if flat else (px + v, py + u) for u, v in shape]
    lit, order = "", [(x, k) for x, d in ((52, "0"), (178, "1"), (366, "0"), (492, "1")) for k in ("abcdef" if d == "0" else "bc")]
    for i, (x, kind) in enumerate(order):
        k = seg(t, .06 + i * .052, .1 + i * .052)
        if k > 0:
            points = [(px - (py - 110) * .08, py) for px, py in bar(x, 40, kind)]
            lit += group(poly(points, "#FF5A1E", "#FF5A1E", 22, opacity=.28) + poly(points, "#FF8A2B", "#FF8A2B", 5) + poly([(lerp(sum(p[0] for p in points) / 6, px, .62), lerp(sum(p[1] for p in points) / 6, py, .45)) for px, py in points], "#FFD08A"), opacity=k)
    return svg(630, 224, back_plate(lit, 8, .45) if lit else rect(0, 0, 1, 1, 0, INK, opacity=.01))


# MARK: Labels

@graphic("film_box_label", "Etykieta filmu", "labels", tags="etykieta pudełko tytuł podpis pasek", scale=.7, y=.25, animation={"entrance": "slideUp", "loop": "none", "exit": "fade", "length": .4, "strength": 1})
def film_box_label(t):
    plate = rect(10, 10, 780, 240, 26, "#fff")
    b = rect(10, 10, 780, 240, 0, CREAM) + rect(10, 10, 118, 240, 0, DARK) + "".join(rect(34, 30 + i * 36, 26, 22, 6, CREAM) for i in range(6))
    b += "".join(path(f"M{128 + dx} 10h34l-44 240h-34Z", c) for dx, c in ((44, AMBER), (78, RED), (112, BROWN))) + path("M84 10H172L128 250H84Z", DARK) + rect(10, 226, 780, 24, 0, "#000", opacity=.12) + rect(728, 10, 62, 240, 0, AMBER) + rect(746, 44, 26, 26, 13, RED) + rect(746, 88, 26, 96, 6, BROWN)
    return svg(800, 260, clip(plate, b) + rect(10, 10, 780, 240, 26, None, INK, 10))


@graphic("masking_tape_label", "Opis na taśmie", "labels", tags="taśma opis podpis notatka etykieta", scale=.6, y=.25, animation={"entrance": "drawRight", "loop": "none", "exit": "fade", "length": .4, "strength": 1})
def masking_tape_label(t):
    r = random.Random(12)
    left = [(26 + r.uniform(-6, 6) + (5 if i % 2 else -4), 172 - i * 9.6) for i in range(16)]
    right = [(774 + r.uniform(-6, 6) + (5 if i % 2 else -4), 28 + i * 9.6) for i in range(16)]
    d = "M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in left) + "Q400 20 " + "L".join(f"{x:.1f} {y:.1f}" for x, y in right) + "Q400 180 " + f"{left[0][0]:.1f} {left[0][1]:.1f}Z"
    folds = "".join(path(f"M{x} 20l{w} 0l{lean} 160h{-w}Z", c, opacity=o) for x, w, lean, c, o in ((112, 12, 22, "#B08D5C", .35), (124, 26, 14, "#FFFFFF", .5), (560, 10, -26, "#B08D5C", .3), (570, 34, -18, "#FFFFFF", .45), (676, 8, 12, "#B08D5C", .3)))
    crepe = [(r.uniform(30, 770), r.uniform(26, 150), r.uniform(14, 40)) for _ in range(90)]
    grain = "".join(path(f"M{x:.1f} {y:.1f}q{4 if i % 2 else -4} {h / 2:.1f} 0 {h:.1f}", None, "#C9A876" if i % 3 else "#FFFFFF", 3, opacity=.45) for i, (x, y, h) in enumerate(crepe))
    return svg(800, 200, shade(path(d, "#F0DDB4") + clip(path(d, "#fff"), grain + folds + rect(0, 160, 800, 40, 0, "#B08D5C", opacity=.25)), 5, 4, .4))


# MARK: More

PALE, TONED = "#E9BE90", "#CF9C6A"
CLOTH = "#8E2A1F"


def joint(a, b, first, second, side=1):
    """Elbow or knee between a and b."""
    d = min(math.dist(a, b), first + second - .01) or 1
    turn = math.atan2(b[1] - a[1], b[0] - a[0]) + side * math.acos(clamp((first ** 2 + d ** 2 - second ** 2) / (2 * first * d), -1, 1))
    return a[0] + first * cos(turn), a[1] + first * sin(turn)


def limb(points, color, width): return path("M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in points), None, color, width)


@graphic("print_viewer", "Osoba ogląda odbitki", "people", "once", length=1.4, ways=("Następne zdjęcie", "Poprzednie zdjęcie"), tags="osoba ogląda odbitki wspomina zdjęcia przegląda pamięć", scale=.3, x=.28, y=.05)
def print_viewer(t):
    up, down = inout(seg(t, .08, .46)), inout(seg(t, .46, .84))
    lift = 200 * (up - down)
    def held(kind, dx=0.0, dy=0.0): return f'<g transform="translate({404 + dx:.1f} {330 + dy:.1f}) matrix(.8 .16 0 1 0 0)">' + rect(-92, -104, 192, 212, 6, SAND) + print_card(kind, -96, -106, 192, 212, 14, WHITE) + "</g>"
    flying = held("sea", 10 * up + 14 * down, -lift - 8 * down)
    hand = (322 + 4 * up, 296 - lift * .8)
    elbow = joint((196, 372), hand, 100, 104, 1)
    b = limb([(196, 372), elbow, hand], CLOTH, 46) + (flying if t >= .46 else "") + held("hills", 14, -8) + held("portrait")
    b += path("M34 500C34 396 74 336 138 316H214C262 332 286 398 288 500Z", RED) + path("M214 316C262 332 286 398 288 500H238C238 420 226 360 190 316Z", "#000", opacity=.18)
    nod = 5 * sin(pi * seg(t, .1, .8)) - 3 * seg(t, .8, 1)
    head = path("M126 236H208L214 330Q172 356 128 330Z", TONED) + ellipse(162, 160, 100, 102, DARK) + circle(70, 214, 40, DARK) + path("M54 196Q66 184 84 188", None, BROWN, 9)
    head += path("M150 92C196 72 242 92 246 128C247 144 244 150 248 160L268 192Q272 202 254 206L252 216Q260 222 252 228Q258 236 250 242C250 266 232 274 210 270Q170 262 156 226Z", PALE)
    head += path("M66 152C70 62 220 30 250 112C216 104 184 120 178 158Q176 190 160 226C110 236 72 206 66 152Z", DARK) + path("M108 104Q134 70 178 68", None, BROWN, 12) + ellipse(170, 188, 15, 20, PALE) + path("M166 180q10 6 2 16", None, TONED, 6)
    head += path("M212 160q12 8 24 2", None, INK, 9) + path("M206 138q14 -10 30 -2", None, DARK, 8) + path(f"M250 228q-14 6 -26 -6", None, BROWN, 7) + circle(212, 216, 15, "#DC9A72", opacity=.6)
    b += group(head, turn=7 + nod, about=(168, 300)) + path("M118 318Q170 366 222 322L230 344Q172 392 110 340Z", CREAM)
    if t < .46: b += flying
    for i in range(3): b += line(hand[0] - 14, hand[1] - 18 + i * 17, hand[0] + 20, hand[1] - 16 + i * 17, PALE if i % 2 == 0 else "#DDAE7E", 18)
    near = joint((112, 404), (330, 456), 128, 124, 1)
    b += path(f"M112 408Q{150} {500} 246 474L330 456", None, "#A63226", 62) + line(330, 455, 352, 450, CREAM, 48) + ellipse(384, 444, 34, 25, PALE) + line(372, 428, 398, 398, PALE, 20) + line(398, 446, 428, 438, "#DDAE7E", 18)
    return svg(540, 500, b)


@graphic("family_portrait", "Rodzinny portret", "people", "once", length=1.4, rest=.62, tags="rodzina portret wspólne zdjęcie atelier dziadkowie błysk", scale=.42, x=.2, y=.02)
def family_portrait(t):
    near = 1 - out(seg(t, .04, .42))
    fire = seg(t, .5, .57) * (1 - out(seg(t, .66, .96)))
    def face(x, y, r, hair, smile):
        return ellipse(x, y, r * .8, r, PALE) + "".join(circle(x + s * r * .3, y - r * .02, r * .1, INK) for s in (-1, 1)) + path(f"M{x - r * .3:.1f} {y + r * .4:.1f}q{r * .3:.1f} {r * (.1 + .28 * smile):.1f} {r * .6:.1f} 0", None, BROWN, max(5, r * .11)) + "".join(circle(x + s * r * .5, y + r * .28, r * .13, "#DC9A72", opacity=.6) for s in (-1, 1)) + hair
    smile = seg(t, .3, .48)
    dad = rect(530, 372, 38, 96, 6, INK) + rect(576, 372, 38, 96, 6, DARK) + path("M516 472H566V458Q530 450 516 472ZM574 472H624Q612 450 574 458Z", INK) + path("M506 250Q508 210 552 204H592Q636 210 638 250L632 388H512Z", BROWN) + path("M592 204Q636 210 638 250L632 388H600Z", "#000", opacity=.2) + path("M546 204L572 262L598 204Z", CREAM) + path("M566 214H578L582 250L572 262L562 250Z", RED) + rect(558, 176, 28, 36, 10, TONED)
    dad += limb([(622, 236), (640, 306), (616, 352)], "#4C2F1D", 30) + circle(612, 356, 14, PALE) + ellipse(572, 128, 47, 50, DARK) + face(572, 142, 50, path("M526 140Q522 82 572 82T618 140Q606 112 582 110Q548 114 526 140Z", DARK) + path("M552 160Q572 148 592 160Q572 172 552 160Z", DARK), smile)
    mum = path("M364 466L386 300H452L476 466Z", RED) + path("M428 300H452L476 466H440Z", "#000", opacity=.18) + "".join(ellipse(x, 470, 20, 10, INK) for x in (400, 442)) + path("M372 256Q374 216 404 210H436Q466 216 468 256L456 318H384Z", RED) + path("M436 210Q466 216 468 256L456 318H434Z", "#000", opacity=.18) + rect(382, 306, 76, 14, 5, DARK) + rect(406, 184, 28, 38, 10, TONED) + path("M396 212L420 236L444 212Z", CREAM)
    mum += ellipse(420, 142, 52, 54, "#7A4A2B") + circle(420, 82, 24, "#7A4A2B") + face(420, 154, 48, path("M376 152Q372 98 420 98T464 152Q452 122 420 120T376 152Z", "#7A4A2B"), smile) + limb([(382, 240), (364, 300), (392, 336)], CLOTH, 28) + circle(398, 338, 13, PALE)
    kid = "".join(rect(x, 420, 18, 44, 5, CREAM) + ellipse(x + 9, 468, 17, 9, INK) for x in (474, 502)) + path("M462 430L470 344H524L532 430Z", AMBER) + path("M510 344H524L532 430H512Z", "#000", opacity=.16) + rect(486, 322, 22, 28, 8, TONED) + limb([(474, 356), (458, 392), (464, 414)], "#C98529", 20) + limb([(520, 356), (537, 392), (530, 414)], "#C98529", 20) + circle(465, 418, 9, PALE) + circle(529, 418, 9, PALE)
    kid += circle(497, 284, 45, DARK) + circle(452, 296, 15, DARK) + circle(542, 296, 15, DARK) + face(497, 294, 42, path("M458 290Q458 246 497 246T536 290Q520 268 497 268T458 290Z", DARK), smile)
    b = ellipse(500, 476, 172, 13, "#000", opacity=.25) + group(mum, x=-46 * near, turn=2.5 * (1 - near), about=(420, 470)) + group(dad, x=34 * near, turn=-2 * (1 - near), about=(572, 470)) + kid
    legs = line(140, 268, 62, 466, BROWN, 18) + line(140, 268, 218, 466, BROWN, 18) + line(140, 268, 146, 474, TAN, 18)
    bellows = "".join(poly([(152 + i * 12, 136 + i * 2 + (i % 2) * 9), (164 + i * 12, 138 + i * 2 + ((i + 1) % 2) * 9), (164 + i * 12, 246 - i * 2 - ((i + 1) % 2) * 9), (152 + i * 12, 248 - i * 2 - (i % 2) * 9)], (RED, "#7E2519")[i % 2]) for i in range(6))
    camera = legs + rect(76, 256, 170, 20, 6, TAN) + bellows + rect(60, 112, 92, 146, 10, BROWN) + rect(60, 112, 20, 146, 8, METAL) + rect(134, 112, 18, 146, 6, "#000", opacity=.2) + rect(222, 142, 18, 106, 5, TAN) + rect(238, 164, 34, 60, 6, INK) + rect(268, 158, 14, 72, 5, AMBER)
    lamp = rect(100, 62, 14, 54, 4, STEEL) + rect(58, 48, 98, 18, 6, METAL)
    if fire > 0: b += group(glow(107, 62, 104, GLOW, .95), opacity=fire)
    b += camera + lamp
    if fire > .02: b += group(burst(112, 58, 56 * (.6 + .4 * fire), 9, GLOW, .5) + burst(112, 58, 36, 9, "#FFFFFF", .5, 12), opacity=min(1, 1.6 * fire))
    return svg(704, 540, group(b, 4, 48))


@graphic("fountain_pen", "Wieczne pióro", "objects", "once", length=1.4, ways=("Pisze", "Cofa pismo"), tags="pióro atrament pisać list podpis pismo", scale=.32, x=.24, y=-.05)
def fountain_pen(t):
    def at_(u):
        size = (27 + 26 * max(0, 1 - 7 * u) + 22 * exp(-((u - .6) / .1) ** 2)) * (1 - .25 * u)
        return 92 + 300 * u - 25 * sin(2 * pi * 5 * u) * (1 - .3 * u), 372 - 12 * u + size * cos(2 * pi * 5 * u) - 34 * u ** 6
    p = inout(seg(t, .06, .92)) * .5 + seg(t, .06, .92) * .5
    count = max(2, round(170 * p))
    x, y = at_(p)
    sheet = group(rect(36, 260, 424, 226, 8, "#C9AE86") + rect(30, 252, 424, 226, 8, CREAM) + line(70, 442, 410, 442, SAND, 7) + line(70, 296, 250, 296, SAND, 7), turn=-3, about=(240, 370))
    ink = path("M" + "L".join("%.1f %.1f" % at_(p * i / count) for i in range(count + 1)), None, INK, 9) if p > .01 else ""
    nib = path("M0 0C-6 -22 -25 -44 -23 -80H23C25 -44 6 -22 0 0Z", AMBER) + path("M0 0C6 -22 25 -44 23 -80H7Z", "#000", opacity=.18) + line(0, -5, 0, -50, INK, 4) + circle(0, -53, 6.5, INK) + path("M-15 -72Q-17 -54 -10 -40", None, GLOW, 5)
    pen = nib + path("M-20 -78H20L25 -148H-25Z", INK) + rect(-29, -160, 58, 16, 5, AMBER) + path("M-29 -160H29L31 -330Q31 -390 0 -394Q-31 -390 -31 -330Z", RED) + path("M8 -160H29L31 -330Q31 -390 0 -394Q14 -380 12 -330Z", "#000", opacity=.22) + path("M-17 -176L-18 -330Q-18 -358 -10 -370", None, "#FFFFFF", 7, opacity=.55) + rect(-30, -268, 60, 11, 3, GLOW) + rect(-30, -250, 60, 6, 3, AMBER)
    away = inout(seg(t, .93, 1))
    b = sheet + ink + clip(rect(30, 252, 424, 226, 8, "#fff", transform="rotate(-3 240 370)"), path(f"M{x:.1f} {y:.1f}l84 -20l7 15Z", "#000", opacity=.14)) + group(pen, x + 12 * away, y - 14 * away, 40 + 5 * sin(2 * pi * 5 * p))
    return svg(690, 500, b)


@graphic("leather_notebook", "Notes w skórze", "paper", "once", length=1.4, ways=("Otwiera się", "Zamyka się"), tags="notes skóra dziennik zapiski pamiętnik notatnik", scale=.32, x=.24, y=-.08)
def leather_notebook(t):
    loose, p = inout(seg(t, .02, .26)), inout(seg(t, .22, .9))
    a = pi * p
    def swing(body):
        k = cos(a)
        return f'<g transform="translate(400 0) matrix({k if abs(k) > .01 else .01:.4f} {-.09 * sin(a):.4f} 0 1 0 0) translate(-400 0)">{body}</g>'
    LEATHER, WARM = "#7A4A2B", "#96603A"
    b = rect(392, 34, 344, 436, 24, BROWN) + "".join(rect(400, 52, 316 - i * 5, 402, 8, (SAND, CREAM)[i % 2]) for i in range(4)) + "".join(line(436, 112 + i * 44, 648, 112 + i * 44, SAND, 5) for i in range(8))
    words = random.Random(4)
    for i in range(4):
        x = 438
        while x < (604 if i < 3 else 540):
            w = words.uniform(20, 48)
            b += path(f"M{x:.0f} {101 + i * 44}q{w / 8:.1f} -15 {w / 4:.1f} 0t{w / 4:.1f} 0t{w / 4:.1f} 0t{w / 4:.1f} 0", None, BROWN, 5)
            x += w + 14
    b += path("M692 52V428L681 416L670 428V52Z", RED) if p > .02 else ""
    front = rect(400, 34, 336, 436, 24, LEATHER) + rect(400, 34, 40, 436, 4, "#000", opacity=.2) + path("M712 34Q736 34 736 58V446Q736 470 712 470H690Q714 470 714 446V58Q714 34 690 34Z", "#000", opacity=.2) + rect(456, 58, 238, 388, 12, None, "#B47A4C", 5, stroke_dasharray="16 13") + path("M470 48H640", None, "#FFFFFF", 8, opacity=.3)
    front += circle(575, 236, 54, WARM) + poly([at(575, 236, 40 if i % 2 == 0 else 15, i * 45) for i in range(8)], "#5A3420")
    inside = rect(400, 34, 336, 436, 24, LEATHER) + rect(400, 50, 320, 404, 12, SAND) + rect(400, 50, 40, 404, 0, "#000", opacity=.12)
    inside += group(print_card("mountains", 480, 122, 190, 220, 14, WHITE), turn=5, about=(570, 240)) + path("M400 254H720V442Q720 454 708 454H400Z", WARM) + line(410, 262, 712, 262, "#B47A4C", 5, stroke_dasharray="16 13")
    b += swing(front if cos(a) > 0 else inside)
    if loose < 1: b += group(rect(640, 26, 24, 452, 6, RED) + rect(656, 26, 8, 452, 4, "#000", opacity=.2), x=100 * loose, opacity=1 - seg(loose, .5, 1))
    b += rect(390, 34, 20, 436, 8, "#5A3420")
    return svg(800, 500, group(b, x=-170 * (1 - inout(seg(t, .22, .8)))))


def perforated(x, y, w, h, across, down, r=9):
    """Outline of a postage stamp, with half-round bites on all sides."""
    d = f"M{x} {y}"
    for (dx, dy), long, n in (((1, 0), w, across), ((0, 1), h, down), ((-1, 0), w, across), ((0, -1), h, down)):
        gap = (long / n - 2 * r) / 2
        for _ in range(n): d += f"l{dx * gap:.2f} {dy * gap:.2f}a{r} {r} 0 0 0 {dx * 2 * r} {dy * 2 * r}l{dx * gap:.2f} {dy * gap:.2f}"
    return d + "Z"


@graphic("postage_stamp", "Znaczek pocztowy", "paper", "once", length=1.4, tags="znaczek poczta stempel list korespondencja kolekcja", scale=.26, x=.32, y=-.1)
def postage_stamp(t):
    down, up = seg(t, .06, .3) ** 2, inout(seg(t, .42, .78))
    b = path(perforated(74, 68, 352, 432, 11, 13, 10), "#000", opacity=.28, transform="translate(6 10)") + path(perforated(74, 68, 352, 432, 11, 13, 10), WHITE, SAND, 3)
    sky = rect(108, 102, 284, 364, 0, "#EFC688") + circle(284, 214, 74, GLOW) + circle(284, 214, 50, WHITE) + path("M108 330L176 236L226 300L262 262L392 380V466H108Z", TAN) + path("M176 236L152 270L170 264L182 280L196 262Z", WHITE)
    keep = rect(172, 288, 40, 110, 0, RED) + rect(234, 262, 48, 136, 0, RED) + rect(196, 322, 60, 80, 0, "#96301F") + path("M164 292L192 236L220 292ZM226 266L258 198L290 266Z", DARK) + rect(266, 266, 16, 130, 0, "#000", opacity=.2) + "".join(rect(x, y, 13, 22, 6, GLOW) for x, y in ((186, 306), (251, 282), (251, 322))) + path("M214 402V366A13 13 0 0 1 240 366V402Z", INK) + path("M258 198V172l26 9l-26 10", RED, RED, 5)
    sky += keep + path("M108 392Q200 366 280 394T392 388V466H108Z", "#D08E4E") + path("M108 428Q220 402 392 434V466H108Z", "#B87038") + path("M330 146q-14 -20 -32 -14q16 6 32 24q18 -20 36 -22q-20 -8 -36 12Z", INK) + path("M140 168q-9 -13 -21 -9q10 4 21 16q12 -13 24 -14q-14 -6 -24 7Z", INK)
    b += clip(rect(108, 102, 284, 364, 0, "#fff"), sky) + rect(108, 102, 284, 364, 0, None, BROWN, 6)
    mark = circle(196, 384, 84, None, INK, 9) + circle(196, 384, 56, None, INK, 6) + burst(196, 384, 34, 5, INK, .5, 0, 1) + "".join(circle(*at(196, 384, 70, a), 4.5, INK) for a in range(0, 360, 30)) + "".join(path(f"M{286} {336 + i * 30}q18 -18 36 0t36 0t36 0", None, INK, 9) for i in range(4))
    bottom = 486 - 320 * (1 - down) - 330 * up
    if t >= .3: b += clip(path(perforated(74, 68, 352, 432, 11, 13, 10), "#fff"), clip(rect(0, bottom - 4, 500, 600, 0, "#fff"), group(mark, turn=-10, about=(250, 384), opacity=.86)))
    press = 1 - .06 * sin(pi * seg(t, .29, .43))
    tool = path("M234 -128Q214 -214 250 -218Q286 -214 266 -128L282 -84H218Z", TAN) + path("M250 -218Q286 -214 266 -128L282 -84H256Z", "#000", opacity=.18) + path("M240 -196Q236 -176 242 -140", None, "#FFFFFF", 8, opacity=.5) + path("M116 -52Q124 -86 156 -86H344Q376 -86 384 -52Z", METAL) + path("M320 -86H344Q376 -86 384 -52H340Z", "#000", opacity=.18) + rect(100, -54, 300, 32, 8, BROWN) + rect(108, -24, 284, 24, 5, INK)
    if up < 1: b += group(tool, y=bottom, stretch=(1 / press, press), about=(250, 0), opacity=min(seg(down, 0, .3) if t < .3 else 1, 1 - seg(up, .3, .85)))
    return svg(500, 530, b)


@graphic("letter_box", "Skrzynka na listy", "objects", "once", length=1.4, rest=.46, ways=("List wpada", "List wypada"), tags="skrzynka list poczta wysłać korespondencja wiadomość", scale=.27, x=.31, y=-.08)
def letter_box(t):
    lid = inout(seg(t, .02, .2)) - seg(t, .72, .84) ** 2 + .1 * sin(pi * seg(t, .84, .94))
    fall = seg(t, .18, .4) * .42 + seg(t, .4, .52) * .06 + seg(t, .52, .72) ** 1.6 * .52
    shake = 1.6 * sin(5 * pi * seg(t, .72, 1)) * (1 - seg(t, .72, 1))
    letter = rect(150, 0, 200, 140, 8, CREAM) + path("M156 134L232 66H268L344 134Z", SAND) + path("M152 6L250 88L348 6Z", WHITE, "#C9AE86", 6) + circle(250, 78, 19, RED) + circle(250, 78, 9, "#8E2A1F")
    b = rect(224, 470, 52, 116, 6, BROWN) + rect(256, 470, 20, 116, 4, "#000", opacity=.2) + ellipse(250, 586, 88, 10, STEEL)
    b += path("M84 252A166 116 0 0 1 416 252V476Q416 494 398 494H102Q84 494 84 476Z", RED) + clip(path("M84 252A166 116 0 0 1 416 252V476Q416 494 398 494H102Q84 494 84 476Z", "#fff"), path("M300 120H440V500H352Q370 494 370 476V252Q370 170 300 120Z", "#000", opacity=.18)) + path("M112 246Q118 182 186 160", None, "#FFFFFF", 13, opacity=.45)
    b += rect(108, 222, 284, 62, 14, INK)
    if fall < 1: b += clip(rect(0, -40, 500, 306, 0, "#fff"), group(letter, y=lerp(-8, 280, fall), turn=5 * sin(9 * fall) * (1 - fall), about=(250, 70), opacity=seg(t, .12, .2)))
    b += path("M108 262H392V270Q392 284 378 284H122Q108 284 108 270Z", CLOTH) + rect(108, 260, 284, 9, 4, "#D9604F")
    k = cos(clamp(lid, 0, 1) * pi * .72)
    flap = rect(100, 0, 300, 62, 12, METAL if k > 0 else STEEL) + (rect(116, 10, 200, 9, 4, WHITE, opacity=.7) + rect(206, 32, 88, 14, 7, STEEL) if k > 0 else "")
    back_flap = group(flap, y=214, stretch=(1, k if abs(k) > .03 else .03))
    b += rect(150, 322, 200, 116, 10, CREAM) + rect(150, 322, 200, 116, 10, None, AMBER, 9) + path("M176 344H324V416H176ZM176 346L250 388L324 346", None, BROWN, 10) + circle(250, 464, 11, INK) + rect(96, 208, 308, 14, 7, DARK)
    b += back_flap
    return svg(500, 610, group(b, turn=shake, about=(250, 590)))


@graphic("wrist_watch", "Zegarek na rękę", "time", "whole", rest=0, ways=("Czas płynie", "Czas się cofa"), tags="zegarek czas godzina pasek wskazówki ręka", scale=.26, x=.32, y=-.05)
def wrist_watch(t):
    LEATHER = "#7A4A2B"
    strap = path("M168 190L182 34Q184 18 200 18H300Q316 18 318 34L332 190Z", LEATHER) + path("M168 430L184 596Q188 632 250 632T316 596L332 430Z", LEATHER) + path("M296 18H300Q316 18 318 34L332 190H304ZM304 430H332L316 596Q312 616 290 624Z", "#000", opacity=.2)
    strap += path("M190 172L200 40M310 172L300 40M190 448L204 590M310 448L296 590", None, "#B47A4C", 5, stroke_dasharray="13 11") + "".join(ellipse(250, y, 8, 10, INK) for y in (500, 536, 572)) + rect(176, 8, 148, 34, 10, None, METAL, 13) + rect(243, 10, 14, 44, 5, METAL)
    b = strap + rect(428, 292, 40, 38, 8, METAL) + "".join(rect(438, 297 + i * 8, 30, 4, 2, STEEL) for i in range(4)) + "".join(path(f"M{x} {y}h40v{s * 54}h-40Z", STEEL) for x in (164, 296) for y, s in ((160, 1), (460, -1)))
    b += circle(250, 310, 186, AMBER) + path(arc(250, 310, 174, 100, 190), None, "#000", 22, opacity=.18) + path(arc(250, 310, 174, 285, 345), None, WHITE, 13, opacity=.75) + circle(250, 310, 158, BROWN) + circle(250, 310, 150, CREAM)
    for i in range(60): b += line(*at(250, 310, 139, i * 6), *at(250, 310, 116 if i % 15 == 0 else 122 if i % 5 == 0 else 134, i * 6), INK if i % 5 == 0 else STEEL, 13 if i % 15 == 0 else 9 if i % 5 == 0 else 3)
    b += circle(250, 372, 36, SAND) + circle(250, 372, 36, None, STEEL, 4) + line(250, 372, *at(250, 372, 27, 360 * 3 * t), RED, 6) + circle(250, 372, 5, RED)
    hand = lambda a, long, w: path(f"M{-w} 0L{-w * .8} {-long * .72}L0 {-long}L{w * .8} {-long * .72}L{w} 0L0 {w * 1.6}Z", INK, transform=f"translate(250 310) rotate({a:.2f})") + path(f"M0 {-long * .18}L0 {-long * .72}", None, AMBER, w * .5, transform=f"translate(250 310) rotate({a:.2f})")
    b += hand(305 + 30 * t, 82, 12) + hand(60 + 360 * t, 122, 9) + circle(250, 310, 14, AMBER) + circle(250, 310, 6, INK)
    b += path("M128 296A124 124 0 0 1 226 189L176 330Q140 330 128 296Z", "#FFFFFF", opacity=.28)
    return svg(500, 650, b)


@graphic("eyeglasses_focus", "Okulary", "objects", "once", length=1.4, ways=("Wyostrza się", "Rozmywa się"), tags="okulary wzrok ostro widzieć wyraźnie rozmycie", scale=.32, x=.24, y=-.08)
def eyeglasses_focus(t):
    def view(size):
        """The print out of focus: many thin copies, each a little aside."""
        spots = [(0, 0)] + [at(0, 0, size * (1 if i % 2 else .55), i * 36) for i in range(10)]
        return "".join(group(scene("house", 60, 60, 520, 370), dx, dy, opacity=1 / (i + 1)) for i, (dx, dy) in enumerate(spots if size > .5 else spots[:1]))
    p = back(seg(t, .04, .56), .6)
    clear = inout(seg(t, .5, .88))
    y = lerp(-250, 0, p)
    lens = lambda s: f"M{320 + s * 38} 214Q{320 + s * 40} 170 {320 + s * 90} 166H{320 + s * 196}Q{320 + s * 250} 170 {320 + s * 246} 226C{320 + s * 240} 306 {320 + s * 204} 336 {320 + s * 146} 336C{320 + s * 84} 336 {320 + s * 44} 302 {320 + s * 38} 214Z"
    b = rect(40, 40, 560, 410, 8, "#C9AE86") + rect(36, 32, 560, 410, 8, WHITE) + clip(rect(60, 60, 512, 354, 0, "#fff"), view(20))
    glass = "".join(clip(path(lens(s), "#fff", transform=f"translate(0 {y:.1f})"), clip(rect(60, 60, 512, 354, 0, "#fff"), view(20 * (1 - clear))) + rect(0, 0, 640, 500, 0, WHITE, opacity=.1)) for s in (-1, 1))
    frame = "".join(path(f"M{320 + s * 244} 196H{320 + s * 284}Q{320 + s * 298} 198 {320 + s * 298} 226V270", None, BROWN, 24) + path(lens(s), None, INK, 26) + path(lens(s), None, BROWN, 12) + path(f"M{320 + s * 146 - 62} 246Q{320 + s * 146 - 56} 206 {320 + s * 146 - 18} 200", None, WHITE, 11, opacity=.8) for s in (-1, 1)) + path("M282 214Q320 172 358 214", None, INK, 26) + path("M284 212Q320 176 356 212", None, BROWN, 11)
    if t > .02: b += group(glass if p > .5 else "", opacity=seg(p, .5, .7)) + group(frame, y=y, opacity=seg(t, .03, .18))
    return svg(640, 480, b)


@graphic("photographer_bag", "Torba fotografa", "travel", "once", length=1.4, ways=("Otwiera się", "Zamyka się"), tags="torba sprzęt fotograf plener pakowanie wyjazd", scale=.28, x=.3, y=-.06)
def photographer_bag(t):
    CANVAS, DEEP = "#8B7A4E", "#6B5C38"
    k = cos(pi * inout(seg(t, .18, .56)))
    rise = back(seg(t, .4, .86), .9) if t > .4 else 0
    loose = inout(seg(t, .02, .2))
    b = path("M92 300C40 60 200 26 290 26S540 60 488 300", None, DEEP, 30) + path("M92 300C40 60 200 26 290 26S540 60 488 300", None, TAN, 14) + rect(262, 12, 56, 28, 10, BROWN)
    flap = path("M66 0H514V150Q514 178 486 178H94Q66 178 66 150Z", CANVAS if k > 0 else DEEP)
    if k > 0: flap += rect(82, 12, 416, 150, 14, None, SAND, 5, stroke_dasharray="16 13") + path("M476 0H514V150Q514 178 486 178H456Q476 178 476 150Z", "#000", opacity=.16)
    else: flap += rect(84, 14, 412, 146, 14, "#7D6D44")
    lid = group(flap, y=240, stretch=(1, k if abs(k) > .02 else .02))
    if k <= 0: b += lid
    b += rect(74, 236, 432, 100, 18, INK)
    if rise > 0:
        cam = rect(0, 40, 190, 130, 20, DARK) + rect(0, 40, 190, 40, 14, METAL) + path("M62 42L74 10H118L130 42Z", METAL) + rect(18, 26, 30, 18, 6, RED) + circle(96, 112, 50, INK) + circle(96, 112, 42, METAL) + circle(96, 112, 31, "#D98B2E") + circle(96, 112, 16, "#7A3B16") + path(arc(96, 112, 23, 285, 345), None, WHITE, 8, opacity=.8)
        tube = rect(0, 24, 92, 170, 10, INK) + rect(8, 0, 76, 34, 8, METAL) + rect(0, 66, 92, 40, 0, BROWN) + "".join(rect(6 + i * 14, 66, 6, 40, 2, TAN) for i in range(6)) + rect(0, 118, 92, 10, 0, RED) + rect(12, 34, 10, 140, 4, "#FFFFFF", opacity=.25)
        roll = rect(20, 0, 24, 20, 5, INK) + rect(4, 14, 56, 110, 8, AMBER) + rect(4, 50, 56, 40, 0, RED) + rect(0, 12, 64, 13, 5, DARK) + rect(44, 25, 16, 90, 0, "#000", opacity=.18)
        b += clip(rect(0, -40, 580, 360, 0, "#fff"), group(roll, 424, 186 + 146 * (1 - rise), 8) + group(tube, 316, 128 + 218 * (1 - rise), 0) + group(cam, 104, 136 + 204 * (1 - rise), -3))
    b += path("M64 296H516V488Q516 528 476 528H104Q64 528 64 488Z", CANVAS)
    b += "".join(rect(x, 372, 164, 122, 14, DEEP) + rect(x + 10, 382, 144, 102, 8, None, SAND, 4, stroke_dasharray="13 11") + rect(x - 4, 362, 172, 38, 12, CANVAS) + rect(x + 70, 384, 24, 28, 6, METAL) for x in (96, 296)) + path("M476 296H516V488Q516 528 476 528H436Q476 528 476 488Z", "#000", opacity=.18) + rect(64, 296, 452, 18, 6, BROWN)
    if k > 0: b += lid
    for x in (160, 384):
        if k > 0: b += group(rect(x, 0, 36, 218, 6, BROWN) + rect(x + 24, 0, 12, 218, 4, "#000", opacity=.2) + rect(x - 8, 158 + 24 * loose, 52, 38, 8, None, METAL, 9), y=240, stretch=(1, max(k, .02)))
    return svg(580, 550, b)


@graphic("pressed_flower", "Suszony kwiat", "nature", "once", length=1.4, ways=("Odkrywa się", "Chowa się"), tags="kwiat suszony książka zielnik pamiątka wspomnienie", scale=.33, x=.23, y=-.08)
def pressed_flower(t):
    a = pi * inout(seg(t, .06, .82))
    def leaf_page(s, lines, tone=CREAM):
        X = lambda v: 400 + s * v
        b = path(f"M400 82Q{X(90)} 36 {X(200)} 50T{X(346)} 62V424Q{X(240)} 398 {X(140)} 410T400 446Z", tone)
        for i in range(lines): b += path(f"M{X(56)} {120 + i * 34}Q{X(130)} {98 + i * 34} {X(300 - (i % 4 == 3) * 90)} {102 + i * 34}", None, "#CDB48E", 7)
        return b
    b = path("M24 76Q24 60 40 60H760Q776 60 776 76V452Q776 468 760 468H440Q400 486 360 468H40Q24 468 24 452Z", CLOTH) + path("M24 440V452Q24 468 40 468H360Q400 486 440 468H760Q776 468 776 452V440Q776 452 760 452H440Q400 470 360 452H40Q24 452 24 440Z", "#000", opacity=.25)
    for d, tone in ((20, "#C9AE86"), (12, SAND), (5, "#E8D5B4")): b += group(leaf_page(-1, 0, tone) + leaf_page(1, 0, tone), y=d)
    b += leaf_page(-1, 9) + leaf_page(1, 0)
    def petal(angle, long, w, c): return group(path(f"M0 0C{-w} {-long * .4} {-w * .8} {-long} 0 {-long}S{w} {-long * .4} 0 0Z", c) + line(0, -14, 0, -long * .72, "#8E4A3A", 3), 590, 160, angle)
    stem = path("M590 170C596 240 566 310 580 392", None, "#7D7440", 9) + path("M578 300C610 250 650 250 670 262C656 296 620 312 578 300Z", "#8F8650") + path("M576 336C540 300 506 306 492 322C510 350 546 356 576 336Z", "#7D7440") + path("M582 299Q620 276 656 266M572 336Q540 322 506 324", None, "#5F5830", 4)
    flower = stem + "".join(petal(i * 45 + 22, 78, 27, "#B9604A") for i in range(8)) + "".join(petal(i * 45, 70, 23, ("#D08468", "#C77259")[i % 2]) for i in range(8)) + circle(590, 160, 24, BROWN) + "".join(circle(*at(590, 160, 14, i * 60), 5, AMBER) for i in range(6)) + rect(552, 352, 58, 20, 2, GLOW, opacity=.75, transform="rotate(-8 580 362)")
    b += path("M596 176C602 246 572 316 586 398", None, "#CDB48E", 9) + flower
    k = cos(a)
    tone = mix(CREAM, "#E2CDA8", sin(a) ** .7 if 0 < a < pi else 0)
    page = leaf_page(1, 9, tone) if k > 0 else leaf_page(1, 0, tone)
    ghost = "" if k > 0 else group(flower, opacity=.16)
    b += f'<g transform="translate(400 0) matrix({k if abs(k) > .01 else .01:.4f} {-.12 * sin(a):.4f} 0 1 0 0) translate(-400 0)">{page}{ghost}</g>'
    b += path("M388 84Q400 78 412 84V444Q400 450 388 444Z", "#000", opacity=.14)
    q = seg(t, .74, 1)
    b += group(path("M0 0C-20 -14 -16 -40 6 -46C20 -28 18 -8 0 0Z", "#C77259"), 672 + 12 * sin(3 * q), lerp(204, 352, inout(q)), 40 + 90 * q, opacity=seg(q, 0, .15)) if q > 0 else ""
    return svg(800, 500, b)


@graphic("memory_box", "Pudełko wspomnień", "objects", "once", length=1.4, ways=("Otwiera się", "Zamyka się"), tags="pudełko wspomnienia pamiątki skarby dzieciństwo listy", scale=.28, x=.3, y=-.06)
def memory_box(t):
    p = inout(seg(t, .06, .5)); rise = back(seg(t, .3, .84), 1) if t > .3 else 0
    BOX, DEEP = "#C98F52", "#A06B38"
    b = path("M86 306H494L470 268H110Z", INK)
    if rise > 0:
        out_ = lambda body, x, y, turn, dy: group(body, x, y + dy * (1 - rise), turn * rise)
        photo = lambda kind: print_card(kind, 0, 0, 150, 180, 12, WHITE)
        letters = "".join(rect(i * 5, -i * 7, 150, 104, 5, (SAND, CREAM, WHITE)[i]) for i in range(3)) + path("M12 -12L85 44L158 -12", None, "#C9AE86", 6) + rect(76, -14, 18, 104, 0, RED) + path("M85 40Q50 10 50 36T85 44Q120 10 120 36T85 44Z", RED) + circle(85, 42, 9, CLOTH)
        bear = rect(28, 92, 88, 90, 30, TAN) + circle(34, 20, 21, TAN) + circle(110, 20, 21, TAN) + circle(34, 20, 11, SAND) + circle(110, 20, 11, SAND) + circle(72, 58, 52, TAN) + ellipse(72, 76, 26, 21, SAND) + circle(52, 50, 6, INK) + circle(92, 50, 6, INK) + ellipse(72, 68, 9, 7, INK) + path("M72 74V82q-8 7 -14 2M72 82q8 7 14 2", None, INK, 4) + path("M72 116L42 102V130ZM72 116L102 102V130Z", RED, RED, 6) + circle(72, 116, 9, CLOTH)
        b += clip(rect(-20, -60, 620, 370, 0, "#fff"), out_(photo("sea"), 82, 126, -13, 200) + out_(photo("portrait"), 198, 98, 4, 230) + out_(letters, 322, 176, 12, 170) + out_(bear, 352 - 236, 170, -4, 170))
    b += rect(84, 300, 412, 214, 12, BOX) + path("M448 300H496V502Q496 514 484 514H448Z", "#000", opacity=.18) + rect(84, 300, 412, 26, 0, "#000", opacity=.2) + "".join(path(f"M{x} 326V514", None, DEEP, 7) for x in (124, 456)) + rect(196, 372, 188, 96, 8, CREAM) + rect(196, 372, 188, 96, 8, None, STEEL, 9) + path("M290 446C246 418 254 388 276 390Q288 392 290 404Q292 392 304 390C326 388 334 418 290 446Z", RED)
    lid = rect(66, 262, 448, 74, 12, DEEP) + rect(66, 262, 448, 18, 9, "#FFFFFF", opacity=.25) + path("M466 262H502Q514 262 514 274V324Q514 336 502 336H466Z", "#000", opacity=.18) + rect(256, 262, 68, 74, 0, RED) + rect(306, 262, 18, 74, 0, "#000", opacity=.18)
    b += group(lid, -26 * p, -222 * sin(pi / 2 * p), -9 * p, (290, 300))
    return svg(580, 540, b)


@graphic("faded_photo", "Wyblakłe zdjęcie", "paper", "once", length=1.4, ways=("Odzyskuje kolory", "Blaknie"), tags="wyblakłe kolory renowacja stare zdjęcie odnowić pamięć", scale=.3, x=.28, y=-.08)
def faded_photo(t):
    def tone(old, new, late=0.0): return mix(old, new, inout(seg(t, .08 + late, .62 + late)))
    old = 1 - inout(seg(t, .1, .7))
    x, y, w, h = 60, 58, 440, 330
    pic = rect(x, y, w, h, 0, tone("#E6D8BC", "#8FBFCB", .24)) + circle(420, 126, 34, tone("#EFE5CD", "#FFD78A", .2)) + "".join(ellipse(cx, cy, rx, 14, tone("#EADFC6", "#F7F3E6", .22)) for cx, cy, rx in ((150, 118, 46), (182, 106, 34), (300, 150, 40)))
    pic += path("M60 250Q170 160 290 226T500 196V390H60Z", tone("#D3C09B", "#6F9B72", .14)) + path("M60 306Q220 250 500 296V390H60Z", tone("#C6B189", "#4F7F4C", .1))
    pic += rect(116, 214, 132, 92, 0, tone("#E9DDC3", "#F7EBD3", .06)) + rect(214, 214, 34, 92, 0, "#000", opacity=.12) + path("M98 220L182 148L266 220Z", tone("#B49A72", "#C23B2C", .04)) + rect(214, 156, 20, 42, 0, tone("#A98F69", "#7A4A2B")) + rect(166, 252, 32, 54, 3, tone("#A68B64", "#6E4427")) + rect(130, 240, 26, 26, 0, tone("#BBA37C", "#5E8FA6")) + path("M182 306Q196 350 150 390H226Q240 344 198 306Z", tone("#DACBAA", "#E8C98C", .08))
    pic += rect(396, 236, 18, 80, 0, tone("#A68B64", "#6E4427")) + circle(405, 206, 50, tone("#B9A57C", "#3F6E42", .06)) + circle(388, 192, 26, tone("#C6B48D", "#5C9055", .06)) + "".join(circle(cx, cy, 7, tone("#C9B690", "#C23B2C", .1)) for cx, cy in ((424, 196), (400, 232), (432, 222)))
    def person(px, py, k, coat, hair, late): return rect(px - 13 * k, py + 66 * k, 11 * k, 40 * k, 3, tone("#9C825C", "#33251D")) + rect(px + 2 * k, py + 66 * k, 11 * k, 40 * k, 3, tone("#9C825C", "#33251D")) + path(f"M{px - 22 * k} {py + 78 * k}L{px - 16 * k} {py + 24 * k}Q{px} {py + 14 * k} {px + 16 * k} {py + 24 * k}L{px + 22 * k} {py + 78 * k}Z", tone("#B0966D", coat, late)) + circle(px, py, 18 * k, tone("#A0855E", hair)) + ellipse(px, py + 5 * k, 12 * k, 14 * k, tone("#E9DDC3", "#EDC29A"))
    pic += person(300, 262, 1, "#C23B2C", "#33251D", .1) + person(344, 256, 1.06, "#35607C", "#5E3B25", .1) + person(322, 304, .66, "#E6A03C", "#7A4A2B", .1)
    b = group(rect(34, 32, 492, 426, 8, "#000", opacity=.25), 6, 8) + rect(34, 32, 492, 426, 8, mix("#E9DBBB", "#FFFBF2", 1 - old)) + clip(rect(x, y, w, h, 0, "#fff"), pic + rect(x, y, w, h, 0, "#F3E7CB", opacity=f"{.22 * old:.3f}"))
    if old > .01:
        marks = path("M34 150L120 170L210 148L330 178L526 156", None, WHITE, 5) + path("M34 153L120 173L210 151L330 181L526 159", None, "#A98F69", 3) + path("M440 58L420 150M250 300L262 388", None, WHITE, 4) + path("M526 392L462 458H526Z", "#CDB98F") + circle(470, 346, 24, None, "#B89A66", 6, opacity=.6) + ellipse(92, 420, 26, 14, "#D3BE93")
        b += group(marks, opacity=old)
    shine = seg(t, .72, .98)
    if 0 < shine < 1: b += clip(rect(x, y, w, h, 0, "#fff"), group(rect(-24, -260, 48, 520, 0, WHITE, opacity=.45) + rect(40, -260, 16, 520, 0, WHITE, opacity=.45), x - 80 + 620 * shine, y + h / 2, 24))
    return svg(560, 490, group(b, turn=-2.5, about=(280, 245)))
