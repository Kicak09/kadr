"""Travel and nature: things for the road, the weather, light and water."""
from __future__ import annotations

import random

from .kit import *

GRAPHICS, graphic = catalogue()

WHITE, BLACK, STEEL, NAVY = "#F7F7F5", "#111111", "#2A3138", "#15233F"
SAND, RUST, TEAL, FOREST = "#E9D9B8", "#C8502B", "#2F7F7A", "#2F5D46"
SUN, RECORD, BARK, WOOD, GREY = "#FFC24B", "#FF3B30", "#5B3D26", "#A06B3C", "#8D979E"
FADE = {"entrance": "fade", "loop": "none", "exit": "fade", "length": 0.4, "strength": 1}


def dim(color, part=.18): return mix(color, "#000000", part)
def light(color, part=.3): return mix(color, "#FFFFFF", part)
def bump(t, a, b): return sin(pi * seg(t, a, b)) if a < t < b else 0.0


def curve(points, steps=30):
    """Dense points of a smooth line through the given ones."""
    ends, dense = [points[0], *points, points[-1]], []
    for a, b, c, d in zip(ends, ends[1:], ends[2:], ends[3:]):
        for step in range(steps):
            u = step / steps
            dense.append(tuple(.5 * (2 * b[i] + (c[i] - a[i]) * u + (2 * a[i] - 5 * b[i] + 4 * c[i] - d[i]) * u * u + (3 * b[i] - a[i] - 3 * c[i] + d[i]) * u ** 3) for i in (0, 1)))
    return dense + [points[-1]]


def trace(points) -> str: return "M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in points)


def ripple(x1, x2, y, height, period, shift) -> str:
    return "L".join(f"{x:.1f} {y + height * sin(2 * pi * (x / period + shift)):.1f}" for x in range(int(x1), int(x2) + 1, 5))


def spark(x, y, r, fill, thin=.22) -> str:
    k = r * thin * .5
    return path(f"M{x} {y - r}Q{x + k} {y - k} {x + r} {y}Q{x + k} {y + k} {x} {y + r}Q{x - k} {y + k} {x - r} {y}Q{x - k} {y - k} {x} {y - r}Z", fill)


def porthole(scene) -> str:
    """A round picture with a white rim, for things that need their surroundings."""
    return svg(500, 500, circle(250, 250, 234, "#000", opacity=.3) + clip(circle(250, 250, 222, "#fff"), scene) + circle(250, 250, 219, None, WHITE, 14))


# MARK: On the way

def airliner(body=WHITE, accent=RUST) -> str:
    """From above, nose to the right, centre at 0 0."""
    wing = lambda s: poly([(34, 10 * s), (-26, 104 * s), (-52, 104 * s), (-22, 10 * s)], body, body, 8) + poly([(-20, 90 * s), (-26, 104 * s), (-52, 104 * s), (-47, 90 * s)], accent, accent, 8)
    tail = lambda s: poly([(-70, 6 * s), (-100, 44 * s), (-116, 44 * s), (-100, 6 * s)], accent, accent, 8)
    engine = lambda s: rect(2, 46 * s - 9, 34, 18, 9, STEEL)
    return (engine(1) + engine(-1) + wing(1) + wing(-1) + poly([(34, 10), (-26, 104), (-52, 104), (-22, 10)], "#000", "#000", 8, opacity=.16) + tail(1) + tail(-1)
            + path("M112 0Q100 -18 66 -18H-96Q-118 -12 -122 0Q-118 12 -96 18H66Q100 18 112 0Z", body) + path("M112 0Q100 18 66 18H-96Q-118 12 -122 0Z", "#000", opacity=.16)
            + path("M94 -10Q84 0 94 10Q84 13 74 13Q80 0 74 -13Q84 -13 94 -10Z", STEEL))


def airliner_mark(color) -> str:
    """The same plane as a sign in one colour, rising to the right."""
    return group(path("M112 0Q100 -18 66 -18H34L-26 -104H-52L-22 -18H-80L-100 -44H-116L-106 0L-116 44H-100L-80 18H-22L-52 104H-26L34 18H66Q100 18 112 0Z", color), turn=-30, scale=.46)


@graphic("plane_route", "Samolot na trasie", "travel", "whole", rest=.66, tags="samolot lot trasa podróż wakacje", scale=.34, animation=FADE)
def plane_route(t):
    p = seg(t, .04, .94)
    way = [((1 - u) ** 2 * 140 + 2 * u * (1 - u) * 390 + u * u * 655, (1 - u) ** 2 * 370 + 2 * u * (1 - u) * -70 + u * u * 350) for u in [i / 160 for i in range(161)]]
    i = min(int(p * 160), 159)
    k = p * 160 - i
    x, y = lerp(way[i][0], way[i + 1][0], k), lerp(way[i][1], way[i + 1][1], k)
    turn = math.degrees(math.atan2(way[i + 1][1] - way[i][1], way[i + 1][0] - way[i][0]))
    dashes = path(trace(way[:i + 1] + [(x, y)]), None, RUST, 15, stroke_dasharray="26 30")
    ends = circle(140, 370, 27, RUST) + circle(140, 370, 11, WHITE) + (circle(655, 350, 27, RUST) + circle(655, 350, 11, WHITE) if p < .97 else "")
    return svg(800, 500, dashes + ends + back_plate(group(airliner(), x, y, turn, scale=.92), 14))


def wheel(x, y, r, turn, spokes=6, tyre=BLACK, rim=GREY) -> str:
    lines = "".join(line(0, 0, r * .6 * cos(i * 2 * pi / spokes), r * .6 * sin(i * 2 * pi / spokes), STEEL, r * .16) for i in range(spokes))
    return group(circle(0, 0, r, tyre) + circle(0, 0, r * .66, rim) + lines + circle(0, 0, r * .22, WHITE), x, y, turn)


@graphic("train_ride", "Pociąg", "travel", "loop", tags="pociąg kolej tory podróż dworzec", scale=.32)
def train_ride(t):
    sway = 2.5 * wave(t, 2)
    shell = "M36 96H500Q600 96 676 176L742 246Q770 278 752 308H36Q26 308 26 298V106Q26 96 36 96Z"
    sleepers = "".join(rect(-70 + i * 70 - 70 * ((t * 4) % 1), 394, 40, 26, 6, BARK) for i in range(14))
    ground = clip(rect(20, 380, 760, 60, 13, "#fff"), sleepers) + rect(20, 380, 760, 16, 8, GREY)
    wheels = "".join(wheel(x, 350, 31, 360 * t, 4) for x in (110, 196, 510, 596))
    frames = "".join(rect(x, 290, 172, 50, 12, STEEL) for x in (66, 466))
    nose = "M498 146H560Q606 150 654 206Q660 218 646 218H498Q486 218 486 206V158Q486 146 498 146Z"
    panes = lambda color: "".join(rect(x, 146, 88, 72, 14, color) for x in (166, 272, 378)) + path(nose, color)
    door = rect(66, 138, 72, 158, 12, dim(TEAL, .25)) + rect(82, 154, 40, 64, 8, STEEL)
    # The light of the landscape glides over the panes.
    glint = clip(panes("#fff"), "".join(poly([(x + 50, 140), (x + 92, 140), (x + 42, 224), (x, 224)], "#fff", opacity=.38) for x in (k * 233.33 - 233.33 * ((t * 2) % 1) for k in range(5))))
    body = (path(shell, TEAL) + clip(path(shell, "#fff"), rect(0, 244, 800, 24, 0, SAND) + rect(0, 268, 800, 60, 0, dim(TEAL, .3)) + rect(0, 96, 800, 15, 0, light(TEAL, .3)))
            + door + panes(STEEL) + glint + circle(722, 262, 12, SUN))
    return svg(800, 460, ground + wheels + group(rect(150, 76, 210, 26, 10, STEEL) + frames + body, 0, sway))


@graphic("car_road", "Auto na drodze", "travel", "loop", tags="samochód droga jazda wyprawa auto", scale=.26)
def car_road(t):
    top = 212
    grow = lambda z: 34 / z / 200                    # how large things look at distance z
    dashes = ""
    for i in range(12):
        a, b = .06 + (i - (t * 3) % 1) * .14, .06 + (i - (t * 3) % 1) * .14 + .06
        if b < .08: continue
        ka, kb = grow(max(a, .08)), grow(b)
        dashes += poly([(250 - 9 * ka, top + 200 * ka), (250 + 9 * ka, top + 200 * ka), (250 + 9 * kb, top + 200 * kb), (250 - 9 * kb, top + 200 * kb)], WHITE)
    posts = ""
    for i in range(6, -1, -1):
        z = .09 + (i - t) * .22
        if z < .08: continue
        k = grow(z)
        for s in (-1, 1):
            px, py, h = 250 + s * 250 * k, top + 200 * k, 78 * k
            posts += line(px, py, px, py - h, WHITE, h * .2) + line(px, py - h * .74, px, py - h * .62, RECORD, h * .2)
    scene = (rect(0, 0, 500, 230, 0, SUN) + circle(140, 140, 44, WHITE) + path("M0 214L90 128 170 196 270 96 380 190 440 150 500 200V240H0Z", TEAL) + path("M270 96L380 190 440 150 500 200V240H300Z", "#000", opacity=.15) + path("M0 214Q120 176 250 206Q390 176 500 214V500H0Z", FOREST)
             + poly([(246, top - 4), (254, top - 4), (540, 500), (-40, 500)], STEEL) + dashes + posts)
    bob = 3 * wave(t, 3) + 1.5 * wave(t, 5)
    car = (rect(-100, 28, 42, 62, 12, BLACK) + rect(58, 28, 42, 62, 12, BLACK)
           + group(path("M-74 -34L-56 -92Q-52 -104 -38 -104H38Q52 -104 56 -92L74 -34Z", RECORD) + path("M-58 -38L-45 -82Q-43 -88 -36 -88H36Q43 -88 45 -82L58 -38Z", STEEL) + path("M-40 -42L-28 -84H-6L-20 -42Z", "#fff", opacity=.28)
                   + path("M-86 -38H86Q108 -34 108 -8V38Q108 54 92 54H-92Q-108 54 -108 38V-8Q-108 -34 -86 -38Z", RECORD) + path("M-108 26V38Q-108 54 -92 54H92Q108 54 108 38V26Z", dim(RECORD, .35))
                   + rect(-98, -18, 44, 24, 10, SUN) + rect(54, -18, 44, 24, 10, SUN) + rect(-34, -10, 68, 26, 5, WHITE), 0, bob))
    return porthole(scene + ellipse(338, 392, 92, 11, "#000", opacity=.35) + group(car, 338, 324, scale=.74))


@graphic("camper_van", "Kamper", "travel", "once", length=1.8, tags="kamper bus kemping wyprawa nocleg", ways=("Rozkłada dach", "Składa dach"), scale=.3)
def camper_van(t):
    roll = out(seg(t, 0, .45))
    lift = math.radians(18 * back(seg(t, .5, .82), 1.2))
    nod = .7 * bump(t, .36, .56)
    hinge = (130, 172)
    up = lambda d: (hinge[0] + d * cos(lift), hinge[1] - d * sin(lift))
    roof = ""
    if lift > .01:
        roof = poly([hinge, (510, 172), up(384)], SAND) + "".join(line(130 + d, 172, *up(d), dim(SAND, .2), 7) for d in (190, 285)) + poly([(436, 160), (490, 160), (up(356)[0], up(356)[1] + 24), (up(312)[0], up(312)[1] + 24)], STEEL, STEEL, 6 * min(1, lift * 5))
    panel = group(rect(120, 150, 402, 26, 12, WHITE) + rect(120, 165, 402, 11, 5, "#000", opacity=.18) + rect(180, 112, 170, 40, 16, STEEL) + rect(192, 124, 146, 7, 3, "#fff", opacity=.25), turn=-math.degrees(lift), about=hinge)
    shell = "M96 168H500Q548 168 572 206L612 276L650 296Q668 304 668 324V398Q668 412 654 412H70Q52 412 52 394V212Q52 168 96 168Z"
    pane = "#3B4A55"
    body = (path(shell, RUST) + clip(path(shell, "#fff"), rect(0, 168, 700, 120, 0, WHITE) + rect(0, 288, 700, 12, 0, SUN) + rect(0, 380, 700, 40, 0, dim(RUST, .35)))
            + path("M520 196Q540 200 552 220L586 278H508V208Q508 194 520 196Z", pane) + rect(104, 198, 150, 78, 14, pane) + rect(292, 198, 168, 78, 14, pane)
            + path("M118 198Q104 198 104 212V262Q104 276 118 276Q140 236 136 198ZM240 198Q254 198 254 212V262Q254 276 240 276Q218 236 222 198Z", SUN) + path("M330 198H372L342 276H300Z", "#fff", opacity=.24)
            + path("M480 190V376M276 190V376", None, "#000", 6, opacity=.2) + rect(440, 318, 28, 10, 5, WHITE) + rect(636, 322, 32, 30, 10, SUN) + rect(52, 316, 16, 40, 6, RECORD) + rect(612, 388, 66, 20, 10, STEEL) + rect(42, 388, 66, 20, 10, STEEL))
    arches = "".join(path(f"M{c - 62} 412A62 62 0 0 1 {c + 62} 412Z", BLACK) for c in (170, 540))
    wheels = "".join(wheel(c, 412, 48, 300 * (roll - 1), 5) for c in (170, 540))
    return svg(720, 490, group(group(roof + panel + body + arches, turn=nod, about=(540, 412)) + wheels, 30 * (roll - 1), 0, opacity=seg(t, -.05, .06)))


@graphic("bicycle_ride", "Rower", "travel", "loop", tags="rower wycieczka jazda sakwy koła", scale=.3)
def bicycle_ride(t):
    def tyre(x):
        spokes = "".join(line(0, 0, 106 * cos(i * pi / 6), 106 * sin(i * pi / 6), GREY, 4) for i in range(12))
        return group(circle(0, 0, 118, None, BLACK, 20) + circle(0, 0, 106, None, WHITE, 6) + spokes + "".join(group(rect(-9, -92, 18, 36, 7, SUN), turn=a) for a in (15, 195)) + circle(0, 0, 14, STEEL), x, 372, 360 * t)
    rear, front, crank, seat, head = (170, 372), (602, 372), (356, 372), (308, 190), (536, 180)
    angle = 2 * pi * t + .5
    def pedal(s):
        x, y = crank[0] + s * 62 * cos(angle), crank[1] + s * 62 * sin(angle)
        return line(*crank, x, y, STEEL if s < 0 else GREY, 13) + rect(x - 26, y - 7, 52, 14, 6, BLACK)
    frame = path(f"M{rear[0]} {rear[1]}L{crank[0]} {crank[1]}L{head[0] + 8} {head[1] + 36}L{seat[0] + 4} {seat[1] + 24}L{rear[0]} {rear[1]}M{crank[0]} {crank[1]}L{seat[0] - 4} {seat[1] - 14}", None, RUST, 20)
    fork = path(f"M{head[0] - 8} {head[1] - 32}L{head[0] + 14} {head[1] + 56}Q{head[0] + 30} {head[1] + 130} {front[0]} {front[1]}", None, dim(RUST), 18)
    chain = path("M170 354L356 336M170 390L356 408", None, BLACK, 8) + path("M170 354L356 336", None, WHITE, 5, stroke_dasharray="4 14", stroke_dashoffset=f"{-18 * 5 * t:.2f}") + path("M356 408L170 390", None, WHITE, 5, stroke_dasharray="4 14", stroke_dashoffset=f"{-18 * 5 * t:.2f}")
    ring = group(circle(0, 0, 36, STEEL) + "".join(circle(20 * cos(i * 2 * pi / 5), 20 * sin(i * 2 * pi / 5), 7, WHITE) for i in range(5)), *crank, 360 * t)
    bags = (path("M92 226H262", None, STEEL, 13) + path("M178 232L170 372", None, STEEL, 9) + path("M104 238H244Q256 238 254 250L240 346Q238 360 224 360H126Q112 360 110 346L92 250Q92 238 104 238Z", FOREST)
            + path("M94 242H254L250 280H98Z", dim(FOREST, .3)) + rect(136, 262, 16, 44, 5, SUN) + rect(196, 262, 16, 44, 5, SUN) + rect(110, 184, 132, 42, 20, SAND) + rect(140, 184, 12, 42, 3, RUST) + rect(200, 184, 12, 42, 3, RUST))
    saddle = path("M258 160Q300 148 362 164Q368 176 350 178Q300 178 278 190Q252 184 258 160Z", BLACK)
    bars = path(f"M{head[0] - 8} {head[1] - 32}L{head[0] - 14} 128H574Q614 132 608 166Q602 188 574 184", None, BLACK, 16)
    return svg(760, 520, back_plate(tyre(170) + tyre(602) + pedal(-1) + chain + fork + frame + ring + pedal(1) + bags + saddle + bars + rect(552, 196, 34, 28, 10, SUN), 10, .25))


def water(y, height, period, shift, color, left=20, right=480, low=500) -> str:
    return path(f"M{left} {low}L{ripple(left, right, y, height, period, shift)}L{right} {low}Z", color)


@graphic("sailboat", "Żaglówka", "travel", "loop", tags="żaglówka jacht morze jezioro rejs", scale=.27)
def sailboat(t):
    boat = (rect(243, 46, 12, 320, 5, BARK) + path("M264 62Q392 190 412 330H264Z", WHITE) + path("M264 254Q340 264 398 258Q410 296 412 330H264Z", RUST) + path("M264 62Q290 190 278 330H264Z", "#000", opacity=.10)
            + path("M234 92V330H96Q190 250 234 92Z", SAND) + path("M234 92V330H206Q230 220 234 92Z", "#000", opacity=.12) + rect(236, 336, 190, 11, 5, BARK) + path("M255 46L304 60 255 76Z", RECORD)
            + path("M62 360H446Q428 430 372 442H142Q88 430 62 360Z", RUST) + path("M62 360H446L440 382H71Z", WHITE) + path("M84 410Q104 436 142 442H372Q410 436 428 410Z", "#000", opacity=.22))
    lines = "".join(path("M" + ripple(36, 464, y, 6, p, s), None, light(TEAL, .5), 9) for y, p, s in ((434, 115, -t), (460, 153.33, t)))
    rock = group(boat, 0, 5 * wave(t, 1, .25), 4.5 * wave(t), (250, 400))
    return svg(500, 500, back_plate(rock, 8, .2) + clip(path("M20 0H480V410Q480 484 400 484H100Q20 484 20 410Z", "#fff"), water(404, 9, 153.33, -t, TEAL) + lines))


@graphic("hot_air_balloon", "Balon", "travel", "whole", rest=.55, tags="balon lot niebo widok przygoda", scale=.3, ways=("Wznosi się", "Opada"))
def hot_air_balloon(t):
    up = 56 - 112 * inout(t)
    burn = max(bump(t, .08, .34), bump(t, .5, .8))
    def gore(a, color):
        return path(f"M220 86C{220 + a * 110} 86 {220 + a * 170} 162 {220 + a * 170} 244C{220 + a * 170} 322 {220 + a * 90} 382 {220 + a * 48} 432H{220 - a * 48}C{220 - a * 90} 382 {220 - a * 170} 322 {220 - a * 170} 244C{220 - a * 170} 162 {220 - a * 110} 86 220 86Z", color)
    envelope = gore(1, RUST) + gore(.8, SAND) + gore(.52, TEAL) + gore(.2, SUN)
    envelope += clip(gore(1, "#fff"), path("M330 60Q420 240 250 440H420V60Z", "#000", opacity=.16) + rect(0, 408, 440, 30, 0, STEEL) + ellipse(112, 190, 20, 56, "#fff", opacity=.3, transform="rotate(20 112 190)")
                     + (glow(220, 420, 170, SUN, .75 * burn) if burn > .02 else ""))
    flame = path(f"M202 480Q192 {458 - 14 * burn:.1f} 220 {450 - 34 * burn:.1f}Q248 {458 - 14 * burn:.1f} 238 480Z", SUN) + path(f"M212 480Q208 {466 - 8 * burn:.1f} 220 {462 - 20 * burn:.1f}Q232 {466 - 8 * burn:.1f} 228 480Z", WHITE) if burn > .05 else ""
    basket = path("M176 432L186 500M264 432L254 500", None, BARK, 8) + rect(200, 478, 40, 14, 5, STEEL) + path("M176 500H264L256 552Q254 560 246 560H194Q186 560 184 552Z", WOOD) + rect(170, 494, 100, 16, 8, BARK) + path("M182 530H258", None, BARK, 7)
    puff = lambda x, y, s: back_plate(group(path("M-70 24A24 24 0 0 1 -60 -22A40 40 0 0 1 14 -34A32 32 0 0 1 62 -14A22 22 0 0 1 64 24Z", WHITE), x, y, scale=s), 12, .25)
    return svg(440, 660, puff(76, 300 + 150 * t, .62) + group(envelope + basket + flame, 0, 10 + up, 1.6 * wave(t), (220, 300)) + puff(364, 430 + 170 * t, .7))


@graphic("cable_car", "Kolejka linowa", "travel", "whole", rest=.55, tags="kolejka linowa góry wyciąg gondola szczyt", scale=.36, ways=("Wjeżdża", "Zjeżdża"))
def cable_car(t):
    p = inout(seg(t, .03, .97))
    sag = lambda u: (lerp(92, 708, u), lerp(226, 66, u) + 120 * u * (1 - u))
    x, y = sag(lerp(.13, .84, p))
    swing = 5 * sin(5 * pi * t) * (1 - .5 * t)
    def tower(px, top, foot): return (path(f"M{px - 12} {top}L{px - 34} {foot}M{px + 12} {top}L{px + 34} {foot}", None, STEEL, 13) + path("".join(f"M{px - 12 - 22 * k:.0f} {lerp(top, foot, k):.0f}L{px + 12 + 22 * (k + .24):.0f} {lerp(top, foot, k + .24):.0f}" for k in (.2, .44, .68)), None, STEEL, 10)
                                      + rect(px - 46, top - 14, 92, 18, 8, RUST))
    ground = (path("M24 476V424Q90 392 160 416Q250 450 340 428L470 372 560 318 630 236Q700 200 776 232V460Q776 476 760 476Z", FOREST) + path("M630 236Q700 200 776 232V282L740 260 706 288 672 256 632 282 596 276Z", WHITE)
              + path("M24 476V450Q200 474 420 450Q600 424 776 350V460Q776 476 760 476Z", "#000", opacity=.2))
    firs = "".join(group(path("M0 -58L22 -22H12L30 12H-30L-12 -22H-22Z", dim(FOREST, .35)), a, b, scale=s) for a, b, s in ((250, 434, .8), (296, 430, .65), (420, 396, .7)))
    rope = "M" + "L".join(f"{q[0]:.1f} {q[1]:.1f}" for q in [sag(i / 40) for i in range(41)])
    glass = "#33424D"
    cabin = (path("M0 0V46", None, STEEL, 12) + rect(-30, -9, 60, 18, 9, GREY) + circle(-17, 0, 6, STEEL) + circle(17, 0, 6, STEEL) + rect(-54, 42, 108, 20, 8, STEEL)
             + path("M-60 58H60Q74 58 74 74L66 140Q64 156 48 156H-48Q-64 156 -66 140L-74 74Q-74 58 -60 58Z", RECORD) + path("M-69 120L-66 140Q-64 156 -48 156H48Q64 156 66 140L69 120Z", dim(RECORD, .3)) + rect(-60, 72, 34, 40, 7, glass) + rect(-18, 72, 36, 40, 7, glass) + rect(26, 72, 34, 40, 7, glass) + path("M-50 72H-36L-48 112H-60V88ZM-4 72H10L-4 112H-18Z", "#fff", opacity=.3))
    return svg(800, 500, back_plate(tower(92, 240, 430) + tower(708, 80, 240), 8, .3) + ground + firs + path(rope, None, "#000", 14, opacity=.3) + path(rope, None, WHITE, 7) + back_plate(group(cabin, x, y, swing, scale=1.12), 8, .25))


# MARK: Luggage and papers

@graphic("backpack", "Plecak", "travel", "once", length=2.4, tags="plecak pakowanie wędrówka bagaż szlak", ways=("Pakuje się", "Rozpakowuje się"), scale=.28)
def backpack(t):
    lid = 1 - 2 * inout(seg(t, .02, .16)) + 2 * inout(seg(t, .74, .9))   # 1 closed, -1 open
    def item(body, x, a, turn):
        q = seg(t, a, a + .21)
        return group(body, x, lerp(96, 290, q ** 2), turn * (1 - q), opacity=seg(q, 0, .2)) if 0 < q < 1 else ""
    bottle = rect(-24, -78, 48, 130, 14, TEAL) + rect(-15, -92, 30, 22, 6, STEEL) + rect(-24, -26, 48, 28, 0, WHITE) + rect(8, -78, 16, 130, 8, "#000", opacity=.18)
    chart = path("M-62 -64L-22 -78 22 -64 62 -78V34L22 48 -22 34 -62 48Z", SAND) + path("M-22 -78L22 -64V48L-22 34Z", "#000", opacity=.12) + path("M-46 6Q-20 -40 8 -14T48 -44", None, RUST, 9)
    jacket = path("M-30 -74H30L78 -48 66 34 42 26V52H-42V26L-66 34 -78 -48Z", RECORD, RECORD, 14) + path("M0 -74V52", None, WHITE, 8) + path("M-26 -78Q0 -50 26 -78Z", dim(RECORD, .4), dim(RECORD, .4), 8)
    things = item(bottle, 236, .16, 16) + item(chart, 220, .34, -14) + item(jacket, 230, .52, 10)
    green, side = "#3D7558", dim(FOREST, .25)
    behind = path("M180 130Q180 64 230 64Q280 64 280 130", None, STEEL, 18) + rect(90, 132, 280, 130, 40, dim(FOREST, .5))
    press = 1 - .02 * (bump(t, .34, .42) + bump(t, .52, .6) + bump(t, .7, .78) + bump(t, .88, .97))
    body = (rect(44, 280, 64, 140, 26, side) + rect(352, 280, 64, 140, 26, side) + path("M80 214Q82 200 100 200H360Q378 200 380 214V424Q380 470 334 470H126Q80 470 80 424Z", FOREST)
            + path("M340 200H360Q378 200 380 214V424Q380 470 334 470H300Q340 440 340 400Z", "#000", opacity=.18)
            + rect(122, 336, 216, 110, 24, green) + path("M138 364H322", None, STEEL, 10) + rect(300, 360, 14, 32, 6, SUN)
            + rect(60, 460, 340, 74, 36, RUST) + clip(rect(60, 460, 340, 74, 36, "#fff"), rect(60, 506, 340, 30, 0, "#000", opacity=.16)) + path("M372 482A17 17 0 1 0 380 508", None, dim(RUST, .4), 9) + rect(138, 452, 22, 90, 6, STEEL) + rect(300, 452, 22, 90, 6, STEEL))
    shape = "M112 128Q118 106 142 106H318Q342 106 348 128L386 262Q390 298 356 298H104Q70 298 74 262Z"
    outside = path(shape, green) + path("M74 262Q70 298 104 298H356Q390 298 386 262L381 244Q380 276 350 276H110Q80 276 79 244Z", "#000", opacity=.2) + path("M136 128H250", None, "#fff", 10, opacity=.25) + "".join(rect(x, 214, 22, 116, 6, STEEL) + rect(x - 5, 300, 32, 26, 7, SUN) for x in (138, 300))
    size = max(abs(lid), .03)
    # Hinge at the back edge: open, the flap stands up behind the things.
    flap = group(outside, about=(230, 118), stretch=(1, size)) if lid > 0 else group(path(shape, dim(FOREST, .35)), about=(230, 160), stretch=(1, -.62 * size))
    return svg(460, 560, group(behind + ("" if lid > 0 else flap) + things + body + (flap if lid > 0 else ""), about=(230, 536), stretch=(2 - press, press)))


@graphic("suitcase_pack", "Walizka", "travel", "once", length=2.2, tags="walizka pakowanie bagaż wyjazd wakacje", ways=("Pakuje się", "Rozpakowuje się"), scale=.3)
def suitcase_pack(t):
    shut = inout(seg(t, .58, .8))
    height, rim = 226 * cos(shut * pi / 2), lerp(20, 104, shut)
    top = 336 - height - rim
    def pile(a, body): return group(body, 0, 334 + lerp(-210, 0, seg(t, a, a + .16) ** 2), opacity=seg(t, a, a + .05)) if t > a else ""
    clothes = (pile(.06, rect(110, -48, 200, 48, 16, TEAL) + rect(110, -18, 200, 18, 9, "#000", opacity=.18)) + pile(.2, rect(326, -48, 206, 48, 16, SUN) + rect(326, -18, 206, 18, 9, "#000", opacity=.16) + rect(400, -48, 14, 48, 0, WHITE) + rect(440, -48, 14, 48, 0, WHITE))
               + pile(.34, rect(170, -96, 290, 48, 16, WHITE) + "".join(rect(190 + i * 62, -96, 14, 48, 0, RECORD) for i in range(5)) + rect(170, -66, 290, 18, 9, "#000", opacity=.14)))
    panel = rect(52, top, 536, 340 - top, 24, dim(RUST, .3))
    if height > 60: panel += rect(76, top + 26, 488, height - 20, 14, SAND) + path(f"M100 {top + 46:.1f}L540 {top + height - 8:.1f}M540 {top + 46:.1f}L100 {top + height - 8:.1f}", None, dim(SAND, .22), 10)
    lid = rect(52, top, 536, rim, min(rim / 2, 30), RUST) + rect(80, top + min(rim * .3, 16), 480, 8, 4, "#fff", opacity=.28)
    base = path("M52 336H588V476Q588 506 558 506H82Q52 506 52 476Z", RUST) + path("M52 446H588V476Q588 506 558 506H82Q52 506 52 476Z", "#000", opacity=.18)
    metal = rect(52, 332, 536, 13, 5, STEEL) + "".join(path(f"M{x} 450V476Q{x} 506 {x + s * 30} 506H{x + s * 58}Q{x + s * 54} 456 {x} 450Z", STEEL) for x, s in ((52, 1), (588, -1)))
    capped = "".join(path(f"M{x} 288V262Q{x} 232 {x + s * 30} 232H{x + s * 58}Q{x + s * 54} 282 {x} 288Z", STEEL) for x, s in ((52, 1), (588, -1))) if shut >= 1 else ""
    handle = path("M264 408V392Q264 376 280 376H360Q376 376 376 392V408", None, STEEL, 18) + rect(248, 400, 32, 24, 8, SUN) + rect(360, 400, 32, 24, 8, SUN)
    locks = "".join(rect(x, 340, 48, 44, 8, SUN) + group(rect(x + 6, 296, 36, 58, 8, light(SUN, .45)) + rect(x + 14, 306, 20, 9, 4, dim(SUN, .3)), about=(x + 24, 350), stretch=(1, lerp(-.6, 1, back(seg(t, a, a + .08), 1.7)))) for x, a in ((130, .81), (462, .87)))
    feet = rect(110, 498, 60, 24, 8, BLACK) + rect(470, 498, 60, 24, 8, BLACK)
    inside = "" if shut >= 1 else group(clothes, about=(320, 336), stretch=(1, lerp(1, .5, shut)))
    # Until half way the clothes stand in front of the lid, then the lid comes over them.
    return svg(640, 560, feet + (panel + lid + inside if shut < .55 else inside + panel + lid) + capped + base + metal + handle + locks)


@graphic("passport_stamp", "Stempel w paszporcie", "travel", "once", length=1.6, tags="paszport stempel granica kraj kontrola", scale=.32)
def passport_stamp(t):
    book = shade(rect(30, 160, 580, 380, 26, "#7A2F2B"), 10, 8, .4)
    lines = lambda x: "".join(path("M" + "L".join(f"{x + k * 8} {200 + i * 30 + 7 * sin(k / 3.2 + i * .8):.1f}" for k in range(31)), None, TEAL, 3, opacity=.26) for i in range(11))
    pages = path("M50 176H320V524H50Z", WHITE) + path("M320 176H590V524H320Z", WHITE) + lines(62) + lines(338) + path("M286 176H320V524H286Z", "#000", opacity=.10) + path("M320 176H332V524H320Z", "#000", opacity=.18)
    data = (rect(76, 206, 112, 140, 10, SAND) + clip(rect(76, 206, 112, 140, 10, "#fff"), circle(132, 260, 28, STEEL) + ellipse(132, 346, 50, 48, STEEL)) + "".join(rect(206, y, w, 13, 6, STEEL, opacity=.75) for y, w in ((212, 82), (244, 62), (276, 74), (308, 50)))
            + "".join(rect(76, y, w, 12, 6, STEEL, opacity=.6) for y, w in ((452, 212), (478, 212))) + rect(76, 376, 150, 13, 6, STEEL, opacity=.75) + rect(76, 406, 110, 13, 6, STEEL, opacity=.75))
    c = (456, 352)
    down = lerp(-150, 0, seg(t, .1, .34) ** 2) if t < .42 else -150 * inout(seg(t, .5, .76))
    squash = 1 - .07 * bump(t, .32, .48)
    ink = group(circle(0, 0, 96, None, RUST, 14) + circle(0, 0, 72, None, RUST, 6) + group(airliner_mark(RUST), scale=1.05), *c, -12, opacity=.92) if t > .38 else ""
    tool = (path("M-88 0Q-88 -26 -60 -32H60Q88 -26 88 0V24H-88Z", WOOD) + path("M64 -31Q88 -26 88 0V24H60Z", "#000", opacity=.18) + rect(-96, 14, 192, 28, 8, STEEL) + path("M-20 -30Q-10 -86 -34 -118Q-50 -166 0 -172Q50 -166 34 -118Q10 -86 20 -30Z", WOOD)
            + path("M20 -30Q10 -86 34 -118Q50 -166 0 -172Q22 -140 6 -112Q-4 -80 0 -30Z", "#000", opacity=.18) + ellipse(-18, -146, 9, 14, "#fff", opacity=.35))
    there = min(1 - seg(t, .62, .76), seg(t, 0, .07))
    stamp = group(tool, c[0], c[1] + 40 + down, scale=1, stretch=(2 - squash, squash), about=(0, 0), opacity=there) if there > 0 else ""
    return svg(640, 560, book + pages + data + ink + stamp)


@graphic("departure_board", "Tablica odlotów", "time", "loop", length=3, tags="odloty lotnisko tablica godzina dworzec", scale=.36)
def departure_board(t):
    first, second = ("0745", "1130", "1620"), ("0810", "1205", "1755")
    w, h, plate = 52, 78, "#39434C"
    def flap(x, y, old, new, p):
        def half(sign, upper, shut=1.0):
            piece = rect(x, y, w, h, 9, plate if upper else dim(plate, .22)) + (label(x + w / 2, y + 62, sign, 64, WHITE) if sign else "")
            piece = clip(rect(x, y if upper else y + h / 2 + 1.5, w, h / 2 - 1.5, 0, "#fff"), piece)
            return piece if shut == 1 else group(piece, about=(0, y + h / 2), stretch=(1, max(shut, .02)))
        if p <= 0 or p >= 1: return half(old if p <= 0 else new, True) + half(old if p <= 0 else new, False)
        return half(new, True) + half(old, False) + (half(old, True, cos(pi * p)) if p < .5 else half(new, False, -cos(pi * p)))
    body = rect(24, 24, 752, 412, 30, BLACK) + clip(rect(24, 24, 752, 412, 30, "#fff"), rect(24, 24, 752, 66, 0, SUN)) + group(airliner_mark(BLACK), 74, 57, 30, scale=.55) + rect(116, 48, 92, 17, 8, BLACK) + rect(310, 48, 180, 17, 8, BLACK)
    later = t >= .5
    for row in range(3):
        y = 112 + row * 106
        def turn(column, a, b, x):
            begin = .06 + row * .07 + column * .016
            p = seg(t % .5 if t < 1 else .5, begin, begin + .1)
            return flap(x, y, b if later else a, a if later else b, p), p
        for i in range(4): body += turn(i, first[row][i], second[row][i], 48 + i * 57 + (20 if i > 1 else 0))[0]
        body += circle(167, y + 27, 6, SUN) + circle(167, y + 51, 6, SUN)
        for i in range(7): body += turn(5 + i, "", "", 308 + i * 57)[0]
        p = turn(12, "", "", 0)[1]
        body += circle(738, y + 39, 13, mix(RECORD, "#45C98A", 1 - p if later else p))
    return svg(800, 460, body)


@graphic("boarding_pass", "Karta pokładowa", "labels", "once", length=1.8, tags="bilet lot karta pokładowa lotnisko wejście", scale=.42)
def boarding_pass(t):
    slide = lerp(-310, 0, out(seg(t, .04, .46)))
    tear = back(seg(t, .6, .84), 1.4)
    main, stub = "M62 108H560V402H62Q40 402 40 380V130Q40 108 62 108Z", "M560 108H728Q750 108 750 130V380Q750 402 728 402H560Z"
    field = lambda x, y, w: rect(x, y, w * .5, 10, 5, GREY) + rect(x, y + 18, w, 26, 8, SAND)
    left = (path(main, WHITE) + clip(path(main, "#fff"), rect(40, 108, 530, 58, 0, TEAL) + group(airliner_mark(WHITE), 86, 137, 30, scale=.55) + rect(128, 129, 130, 16, 8, WHITE))
            + rect(68, 190, 140, 54, 10, STEEL) + rect(350, 190, 140, 54, 10, STEEL) + path("M226 218H236M322 218H334", None, GREY, 8, stroke_dasharray="1 12") + group(airliner_mark(RUST), 280, 218, 30, scale=.8)
            + field(68, 270, 190) + field(282, 270, 84) + field(390, 270, 100) + rect(68, 344, 422, 28, 8, SAND))
    bars, x, seed = "", 584, random.Random(7)
    while x < 722:
        w = seed.choice((5, 8, 12))
        bars, x = bars + rect(x, 306, min(w, 726 - x), 72, 0, BLACK), x + w + seed.choice((6, 9))
    right = path(stub, WHITE) + clip(path(stub, "#fff"), rect(550, 108, 220, 58, 0, TEAL) + rect(584, 129, 90, 16, 8, WHITE)) + field(584, 184, 60) + field(666, 184, 60) + field(584, 242, 142) + bars
    holes = "".join(circle(x, 118 + i * 23, 5, STEEL, opacity=.4) for i in range(13) for x in (560,)) if t < .6 else ""
    both = left + right if t < .6 else left + group(right, 0, 0, 7 * tear, (560, 402))
    ticket = shade(both, 8, 6, .35) + holes
    if slide < -1: ticket = clip(rect(0, 92, 800, 400, 0, "#fff"), group(ticket, 0, slide))
    gone = seg(t, .46, .58)
    slot = group(rect(16, 50, 768, 56, 20, STEEL) + rect(30, 86, 740, 14, 7, BLACK) + rect(44, 62, 712, 7, 3, "#fff", opacity=.22), 0, -20 * gone, opacity=1 - gone) if gone < 1 else ""
    return svg(800, 450, group(ticket, 0, -36 * inout(seg(t, .5, .72))) + slot)


LANDS = [[(-17, 15), (-16, 21), (-10, 30), (-5, 36), (10, 37), (11, 33), (20, 31), (32, 31), (35, 27), (43, 12), (51, 12), (48, 4), (40, -4), (40, -15), (35, -20), (33, -27), (27, -34), (19, -35), (15, -27), (12, -17), (13, -8), (9, 0), (8, 5), (-4, 5), (-10, 6)],
         [(-9, 37), (-9, 43), (-1, 44), (-4, 48), (3, 51), (8, 54), (10, 58), (5, 60), (12, 66), (25, 71), (40, 67), (60, 69), (75, 73), (105, 77), (140, 73), (170, 70), (180, 67), (178, 63), (163, 60), (157, 52), (152, 59), (140, 54), (135, 44), (128, 38), (127, 35), (122, 39), (118, 38), (122, 31), (117, 24), (108, 20), (107, 11), (100, 13), (103, 2), (98, 9), (95, 16), (90, 22), (80, 15), (78, 8), (73, 18), (67, 25), (57, 26), (50, 30), (56, 25), (59, 22), (52, 15), (44, 13), (39, 21), (35, 28), (36, 36), (27, 37), (23, 37), (19, 41), (13, 45), (18, 40), (16, 38), (10, 44), (3, 43), (0, 39), (-5, 36)],
         [(-168, 66), (-156, 71), (-125, 70), (-95, 72), (-82, 68), (-94, 60), (-82, 54), (-78, 62), (-65, 60), (-56, 52), (-66, 45), (-74, 40), (-81, 31), (-80, 25), (-84, 30), (-97, 27), (-97, 20), (-88, 21), (-83, 10), (-78, 8), (-85, 10), (-95, 16), (-105, 20), (-114, 30), (-124, 40), (-124, 48), (-135, 58), (-152, 59), (-165, 60)],
         [(-78, 8), (-72, 12), (-60, 9), (-50, 1), (-35, -6), (-39, -15), (-48, -27), (-58, -36), (-65, -42), (-68, -53), (-74, -52), (-72, -35), (-70, -18), (-81, -5)],
         [(114, -22), (122, -17), (131, -12), (137, -16), (142, -11), (146, -19), (153, -27), (150, -37), (140, -38), (131, -32), (116, -35)],
         [(-73, 78), (-45, 83), (-20, 80), (-22, 70), (-43, 60), (-53, 68)], [(44, -16), (50, -15), (47, -25), (44, -24)], [(109, 1), (117, 7), (118, -3), (110, -3)], [(131, 32), (141, 36), (143, 44), (137, 38)],
         [(-6, 50), (1, 52), (-3, 59), (-6, 56)], [(131, -1), (141, -3), (150, -10), (138, -8)], [(167, -46), (174, -41), (178, -38), (171, -44)]]


@graphic("globe_spin", "Obracający się globus", "travel", "loop", length=3, tags="globus świat ziemia kraje planeta", scale=.27)
def globe_spin(t):
    r, lean = 176, math.radians(14)
    def place(lon, lat):
        a, b = math.radians(lon - 20) + 2 * pi * t, math.radians(lat)
        x, y, z = cos(b) * sin(a), sin(b), cos(b) * cos(a)
        return x, y * cos(lean) - z * sin(lean), y * sin(lean) + z * cos(lean)
    lands = ""
    for land in LANDS:
        color, dense = "#6FA36B", []
        for (a, b), (c, d) in zip(land, land[1:] + land[:1]):
            steps = max(1, int(max(abs(c - a), abs(d - b)) / 4))
            dense += [place(lerp(a, c, k / steps), lerp(b, d, k / steps)) for k in range(steps)]
        if all(z < 0 for _, _, z in dense): continue
        # What lies behind is drawn on the rim.
        lands += poly([(x * k, -y * k) for x, y, z in dense for k in [r if z >= 0 else r / max(math.hypot(x, y), .01)]], color, color, 5)
    ball = circle(0, 0, r, TEAL) + clip(circle(0, 0, r, "#fff"), group(lands, turn=20) + path(f"M{r * .5} {-r}A{r * 1.2} {r * 1.2} 0 0 1 {-r * .7} {r}H{r}V{-r}Z", "#000", opacity=.17)) + ellipse(-86, -98, 34, 18, "#fff", opacity=.32, transform="rotate(-42 -86 -98)")
    arc = group(path(f"M0 {-r - 22}A{r + 22} {r + 22} 0 0 1 0 {r + 22}", None, SUN, 16) + circle(0, -r - 16, 13, WOOD) + circle(0, r + 16, 13, WOOD), 240, 226, 20)
    foot = rect(222, 410, 36, 90, 8, WOOD)
    base = path("M110 520Q114 486 170 486H310Q366 486 370 520Q370 534 356 534H124Q110 534 110 520Z", WOOD)
    return svg(480, 560, foot + rect(240, 410, 18, 90, 0, "#000", opacity=.2) + base + path("M110 516H370Q372 534 356 534H124Q110 534 110 516Z", "#000", opacity=.22) + group(ball, 240, 226) + arc)


@graphic("map_unfold", "Rozkładana mapa", "travel", "once", length=1.8, tags="mapa rozkładanie plan cel orientacja", ways=("Rozkłada się", "Składa się"), scale=.38)
def map_unfold(t):
    across, down = inout(seg(t, .06, .36)), inout(seg(t, .34, .64))
    green, blank = "#A9BE8B", dim(SAND, .12)
    land = (rect(60, 50, 680, 460, 0, SAND) + path("M60 50H300Q290 130 190 150Q120 160 60 210Z", green) + path("M740 510H470Q480 420 570 400Q660 390 740 320Z", green) + path("M740 50H600Q610 110 660 130Q710 140 740 180Z", green)
            + path("M420 50Q400 130 450 180T440 300T350 400T360 510", None, TEAL, 20) + path("M450 180Q540 190 600 130", None, TEAL, 11)
            + "".join(path(trace([(230 + a * cos(k / 20 * 2 * pi) * (1 + .1 * sin(k * pi / 5)), 300 + a * .62 * sin(k / 20 * 2 * pi)) for k in range(20)]) + "Z", None, dim(SAND, .3), 5) for a in (34, 66, 98)))
    whole = (land + path("M110 450Q200 420 300 440Q400 450 470 350Q530 260 600 264", None, RUST, 12, stroke_dasharray="24 20") + circle(110, 450, 17, RUST)
             + "".join(rect(60 + i * 170, 50, 170, 460, 0, "#000", opacity=.09) for i in (1, 3)) + rect(60, 279, 680, 3, 0, "#000", opacity=.14))
    part = lambda x, y: clip(rect(x, y, 340, 230, 0, "#fff"), whole)
    def fold(front, behind, p, about, sideways):
        size = -cos(pi * p)
        size = size if abs(size) > .03 else .03
        return group(front if size > 0 else behind, about=about, stretch=(size, 1) if sideways else (1, size))
    if t >= .64: body = whole
    else:
        body = part(60, 50) + (fold(part(400, 50), rect(400, 50, 340, 230, 0, blank), across, (400, 0), True))
        if down > 0: body += fold(part(60, 280) + part(400, 280), rect(60, 280, 680, 230, 0, blank), down, (0, 280), False)
    cross = drawn("M598 232L662 296", seg(t, .72, .8), RECORD, 26) + drawn("M662 232L598 296", seg(t, .8, .88), RECORD, 26)
    return svg(800, 570, shade(group(body, 170 * (1 - across), 115 * (1 - down)), 10, 8, .4) + cross)


@graphic("signpost", "Drogowskaz", "labels", "once", length=1.6, tags="drogowskaz kierunek szlak wybór droga", scale=.36)
def signpost(t):
    post = rect(262, 46, 44, 520, 6, BARK) + rect(288, 46, 18, 520, 6, "#000", opacity=.2) + path("M256 60L284 30 312 60Z", BARK, BARK, 10)
    grass = path("M150 570Q170 534 190 552Q206 516 226 550Q250 518 262 550Q284 524 304 550Q322 514 342 550Q364 524 374 552Q400 534 416 570Z", "#3E8259")
    def board(y, s, color, begin):
        p = seg(t, begin, begin + .4)
        if p <= 0: return ""
        a, b = 284 - s * 90, 284 + s * 186
        return group(path(f"M{a} {y}H{b}L{b + s * 52} {y + 50}L{b} {y + 100}H{a}Z", color, color, 14) + path(f"M{a} {y + 82}H{b + s * 18.7}L{b} {y + 100}H{a}Z", "#000", "#000", 14, opacity=.18) + path(f"M{a + s * 10} {y + 14}H{b - s * 20}", None, "#fff", 7, opacity=.28)
                     + circle(284, y + 24, 8, STEEL) + circle(284, y + 76, 8, STEEL), about=(284, y + 50), stretch=(max(back(p, 1.2), .03), 1))
    return svg(570, 590, back_plate(post + board(82, 1, RUST, .06) + board(216, -1, WOOD, .2) + board(350, 1, TEAL, .34), 8, .25) + grass)


@graphic("distance_counter", "Licznik kilometrów", "time", "whole", tags="kilometry dystans licznik odległość trasa", scale=.38, ways=("Rośnie", "Maleje"))
def distance_counter(t):
    value = round(250 * seg(t, .03, .92))
    wheels = [value // 100 + seg(value % 100, 92, 100), value // 10 + seg(value % 10, 7, 10), value % 10]
    body = rect(24, 24, 752, 212, 40, STEEL) + rect(60, 32, 680, 8, 4, "#fff", opacity=.18) + rect(44, 48, 502, 164, 20, BLACK)
    for i, v in enumerate(wheels):
        x, color, ink = 58 + i * 160, RUST if i == 2 else WHITE, WHITE if i == 2 else BLACK
        digits = rect(x, 58, 154, 144, 12, color) + "".join(label(x + 77, 183 + (v % 1) * 150 - k * 150, (int(v) + k) % 10, 146, ink) for k in (0, 1))
        body += clip(rect(x, 58, 154, 144, 12, "#fff"), digits + rect(x, 58, 154, 24, 0, "#000", opacity=.2) + rect(x, 178, 154, 24, 0, "#000", opacity=.2))
    return svg(800, 260, body + label(660, 170, "km", 112, SUN))


@graphic("altitude_profile", "Profil wysokości", "time", "whole", tags="wysokość przewyższenie szczyt profil metry", scale=.42, ways=("Podejście", "Zejście"))
def altitude_profile(t):
    points = curve([(60, 392), (150, 350), (220, 366), (310, 280), (380, 300), (470, 206), (520, 214), (600, 124), (660, 190), (740, 250)])
    peak = min(range(len(points)), key=lambda i: points[i][1])
    place = seg(t, .04, .9) * peak
    i = min(int(place), peak - 1)
    x, y = lerp(points[i][0], points[i + 1][0], place - i), lerp(points[i][1], points[i + 1][1], place - i)
    metres = round(lerp(400, 1850, (392 - y) / (392 - points[peak][1])) / 10) * 10
    done = trace(points[:i + 1] + [(x, y)])
    panel = rect(24, 24, 752, 432, 34, STEEL) + "".join(rect(60, h, 680, 4, 2, "#fff", opacity=.13) for h in (150, 230, 310)) + rect(60, 404, 680, 8, 4, GREY)
    area = path(trace(points) + "L740 400H60Z", mix(STEEL, FOREST, .75)) + path(done + f"L{x:.1f} 400H60Z", "#4F9A72")
    left = clamp(x - 105, 44, 540)
    tag = rect(left, y - 92, 210, 58, 16, WHITE) + poly([(x - 12, y - 38), (x + 12, y - 38), (x, y - 26)], WHITE, WHITE, 6) + label(left + 105, y - 47, f"{metres} m", 42, BLACK)
    return svg(800, 480, panel + area + path(trace(points), None, GREY, 8, stroke_dasharray="2 18") + path(done, None, SUN, 15) + path(f"M{x:.1f} {y + 24:.1f}V396", None, WHITE, 6, stroke_dasharray="1 14") + circle(x, y, 19, RECORD) + circle(x, y, 8, WHITE) + tag)


@graphic("boot_prints", "Ślady butów", "travel", "once", length=2, tags="ślady kroki wędrówka buty szlak", scale=.5, animation=FADE)
def boot_prints(t):
    outline = "M-98 -2C-100 -36 -62 -42 -40 -34C-18 -26 2 -46 46 -46C90 -44 104 -18 100 6C94 38 52 44 18 34C-6 27 -26 32 -48 38C-78 40 -98 26 -98 -2Z"
    # Lugs: deep cuts that leave the edge of the sole whole.
    cuts = "".join(path(f"M{x} -28Q{x + 16} -4 {x + 2} 24", None, "#000", 9) for x in (12, 36, 60)) + path("M-82 -14V12M-62 -24V22", None, "#000", 9) + path("M-32 -22Q-24 0 -32 22L-10 20Q-2 0 -8 -24Z", "#000")
    result = f'<mask id="sole" maskUnits="userSpaceOnUse" x="-110" y="-60" width="220" height="120"><path d="{outline}" fill="#fff"/>{cuts}</mask>'
    for i in range(6):
        p = seg(t, .04 + i * .14, .18 + i * .14)
        if p <= 0: continue
        x, s = 134 + i * 146, 1 if i % 2 else -1
        slope = (x - 60) / 900 * pi
        print_ = path(outline, "#FFFFFF", "#FFFFFF", 10, opacity=.35) + f'<g mask="url(#sole)"><rect x="-110" y="-60" width="220" height="120" fill="#8A4B2A"/></g>'
        result += group(print_, x, 208 - 60 * sin(slope) + s * 58, -math.degrees(math.atan(60 * pi / 900 * cos(slope))) + s * 5, stretch=(lerp(1.1, 1, p), s * lerp(1.1, 1, p)), opacity=p)
    return svg(1000, 330, result)


@graphic("tent_night", "Namiot nocą", "travel", "once", length=1.8, tags="namiot biwak nocleg noc kemping", ways=("Zapala lampę", "Gasi lampę"), scale=.27)
def tent_night(t):
    lamp = 0 if t < .18 else seg(t, .18, .22) * .7 - .55 * bump(t, .22, .34) + .3 * inout(seg(t, .34, .6))
    stars = "".join(spark(x, y, r * (1 + .3 * wave(seg(t, 0, .8), n)), WHITE) for x, y, r, n in ((146, 132, 24, 2), (262, 82, 30, 1), (372, 150, 22, 3)))
    sky = rect(0, 0, 500, 500, 0, NAVY) + stars + path("M0 330L70 250 104 288 160 214 230 300 330 230 390 282 430 246 500 320V500H0Z", mix(NAVY, TEAL, .4)) + path("M0 384Q250 344 500 384V500H0Z", dim(FOREST, .3))
    cloth, inner = mix(dim(RUST, .45), RUST, lamp), mix("#241A18", SUN, lamp)
    tent = (path("M250 176L426 408H74Z", cloth, cloth, 14) + path("M250 176L426 408H338Z", "#000", opacity=.22) + path("M250 206L336 408H164Z", inner) + (glow(250, 330, 100, WHITE, .8 * lamp) if lamp > .01 else "")
            + path("M250 206L164 408H196Q240 330 250 206Z", mix(dim(SAND, .55), SAND, lamp)) + path("M250 206L336 408H304Q260 330 250 206Z", mix(dim(SAND, .6), dim(SAND, .12), lamp))
            + path("M250 256V290", None, STEEL, 6) + rect(234, 290, 32, 40, 10, mix("#4A4A48", "#FFFFFF", lamp)) + rect(230, 284, 40, 11, 5, STEEL) + rect(230, 326, 40, 10, 5, STEEL)
            + path("M250 176V158M80 408L46 424M420 408L454 424", None, SAND, 9))
    return porthole(sky + (glow(250, 350, 250, SUN, .5 * lamp) if lamp > .01 else "") + tent)


@graphic("campfire", "Ognisko", "nature", "loop", tags="ognisko ogień biwak wieczór ciepło", scale=.26)
def campfire(t):
    amber, pale = "#FF8A2B", "#FFF3D0"
    def flame(x, y, w, h, color, p, k=1.0):
        lean, tall, side = 16 * k * wave(t, 1, p) + 9 * k * wave(t, 3, p * 2), h * (1 + .07 * wave(t, 2, p + .2)), 7 * k * wave(t, 2, p)
        return path(f"M{x} {y}C{x - w * 1.25:.1f} {y} {x - w * 1.1 + side:.1f} {y - tall * .42:.1f} {x - w * .32 + side:.1f} {y - tall * .62:.1f}Q{x + lean * .3 - w * .02:.1f} {y - tall * .8:.1f} {x + lean:.1f} {y - tall:.1f}"
                    f"Q{x + w * .42 + lean * .6:.1f} {y - tall * .76:.1f} {x + w * .62 + side:.1f} {y - tall * .5:.1f}C{x + w * 1.2 + side:.1f} {y - tall * .28:.1f} {x + w * 1.05:.1f} {y} {x} {y}Z", color)
    fire = (flame(172, 396, 58, 180, RUST, .15) + flame(334, 396, 56, 210, RUST, .6) + flame(250, 404, 108, 330, RUST, 0) + flame(192, 398, 40, 124, amber, .4) + flame(312, 398, 40, 140, amber, .8) + flame(250, 404, 76, 236, amber, .3)
            + flame(252, 404, 48, 150, SUN, .55) + flame(252, 404, 24, 78, pale, .75, .5))
    seed, sparks = random.Random(4), ""
    for i in range(9):
        x, p = seed.uniform(120, 380), (t + i / 9) % 1
        sparks += circle(x + 16 * sin(2 * pi * (p + i * .3)), 300 - 262 * p, 8.5 * sin(pi * p) ** .5, SUN if i % 2 else amber)
    log = rect(-172, -26, 344, 52, 24, BARK) + rect(-172, 4, 344, 22, 11, "#000", opacity=.25) + path("M-110 -10H-30M10 -8H70", None, WOOD, 8) + ellipse(162, 0, 18, 26, "#D3A56C") + ellipse(162, 0, 8, 13, None, WOOD, 5)
    stones = "".join(ellipse(x, 456, w, 22, GREY) + path(f"M{x - w} 456A{w} 22 0 0 0 {x + w} 456Z", dim(GREY, .25)) for x, w in ((80, 40), (164, 36), (250, 42), (338, 38), (422, 38)))
    return svg(500, 500, glow(250, 250, 230, amber, .38 + .06 * wave(t, 2)) + sparks + group(log, 248, 398, -17, stretch=(-1, 1)) + fire + group(log, 252, 408, 15) + stones)


# MARK: Looking

@graphic("photo_camera", "Aparat fotograficzny", "objects", "once", length=1.4, rest=0, tags="aparat zdjęcie fotografia błysk pamiątka", scale=.28)
def photo_camera(t):
    key = 15 * (seg(t, .08, .2) - seg(t, .5, .62))
    shut = inout(seg(t, .2, .34)) - inout(seg(t, .5, .68))
    fire = seg(t, .32, .36) * (1 - seg(t, .42, .7))
    c = (300, 296)
    # Six blades: the opening is a turning hexagon.
    hole, twist = lerp(64, 6, shut), 60 * shut
    spot = lambda r, a: (c[0] + r * cos(math.radians(a)), c[1] + r * sin(math.radians(a)))
    corners = [spot(hole, twist + i * 60) for i in range(6)]
    seams = "".join(line(*corners[i], *spot(100, twist + i * 60 + 62), BLACK, 5) for i in range(6))
    iris = clip(circle(*c, 82, "#fff"), circle(*c, 82, "#6B767E") + seams + poly(corners, "#0C2B33") + poly(corners, TEAL, opacity=.4))
    lens = circle(*c, 142, "#D8C69F") + circle(*c, 128, STEEL) + "".join(group(rect(-4, -126, 8, 16, 2, GREY), *c, i * 15) for i in range(24)) + circle(*c, 100, BLACK) + iris + path("M244 262A66 66 0 0 1 286 231", None, "#fff", 13, opacity=.6)
    body = (rect(112, 82 + key, 82, 50, 12, RUST) + rect(100, 104, 106, 24, 8, GREY) + path("M214 116L236 62Q240 50 254 50H346Q360 50 364 62L386 116Z", SAND) + rect(40, 112, 520, 350, 44, SAND) + rect(40, 180, 520, 220, 0, FOREST) + path("M40 412H560V418Q560 462 516 462H84Q40 462 40 418Z", "#000", opacity=.16)
            + rect(40, 372, 520, 28, 0, "#000", opacity=.18) + rect(440, 88, 74, 28, 9, GREY) + "".join(rect(451 + i * 14, 90, 6, 24, 0, STEEL) for i in range(5)) + rect(440, 126, 96, 44, 11, STEEL) + rect(448, 133, 80, 30, 6, mix("#BFD6DA", "#FFFFFF", fire)) + circle(82, 146, 12, RECORD) + rect(262, 66, 76, 38, 9, STEEL) + rect(271, 74, 58, 22, 5, TEAL))
    burst = (glow(488, 148, 146, "#FFFFFF", fire) + "".join(group(poly([(-10, -34), (10, -34), (0, -34 - (100 if i % 2 == 0 else 60) * fire)], SUN, SUN, 5), 488, 148, i * 45) for i in range(8))) if fire > .02 else ""
    return svg(640, 490, body + lens + burst)


@graphic("binoculars_view", "Widok przez lornetkę", "marks", "once", length=1.4, tags="lornetka obserwacja widok ptaki daleko", scale=1, isFullscreen=True, animation=FADE)
def binoculars_view(t):
    gap, soft, n = lerp(250, 158, inout(seg(t, .05, .7))), lerp(26, 3, inout(seg(t, .2, .8))), int(t * 1000)
    holes = circle(480 - gap, 270, 226, "#000") + circle(480 + gap, 270, 226, "#000")
    return svg(960, 540, f'<filter id="soft{n}" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="{soft:.2f}"/></filter><mask id="view{n}"><rect width="960" height="540" fill="#fff"/><g filter="url(#soft{n})">{holes}</g></mask>'
               + rect(0, 0, 960, 540, 0, "#0B0D10", mask=f"url(#view{n})"))


# MARK: Weather and nature

CLOUD = "M112 250A76 76 0 0 1 104 100A112 112 0 0 1 312 74A92 92 0 0 1 414 126A64 64 0 0 1 402 250Z"


@graphic("rain_cloud", "Chmura z deszczem", "nature", "loop", tags="deszcz chmura pogoda ulewa burza", scale=.24)
def rain_cloud(t):
    seed, drops, blue = random.Random(3), "", "#4FA9D8"
    for i in range(12):
        x, p = 122 + (i % 6) * 56 + (28 if i > 5 else 0), (t * 2 + seed.random()) % 1
        if p < .92: drops += group(path("M0 -30Q17 4 13 16A13.5 13.5 0 0 1 -13 16Q-17 4 0 -30Z", blue), x - 38 * p, lerp(210, 440, p), 10)
        hit = ((p - .92) % 1) / .3
        if hit < 1: drops += "".join(path(f"M{x - 38 + s * (9 + 14 * hit):.1f} {462 - 16 * hit:.1f}L{x - 38 + s * (20 + 24 * hit):.1f} {448 - 28 * hit:.1f}", None, blue, 10, opacity=f"{1 - hit:.2f}") for s in (-1, 1))
    cloud = path(CLOUD, "#A9B4BC") + clip(path(CLOUD, "#fff"), path("M20 206Q120 226 210 196Q310 168 480 212V270H20Z", "#000", opacity=.15)) + path("M150 92A90 90 0 0 1 236 52", None, "#fff", 16, opacity=.45)
    return svg(500, 490, drops + group(cloud, 0, 14))


@graphic("storm_lightning", "Burza", "nature", "loop", tags="burza piorun błyskawica pogoda grzmot", scale=.24)
def storm_lightning(t):
    flash = max(exp(-((t - c) / .07) ** 2) for c in (0, .22, 1))
    bolt, glow_color = "M262 196L150 346H230L188 474L346 296H262L316 196Z", mix("#7C6A3E", SUN, .2 + .8 * flash)
    front = path(CLOUD, mix("#46525D", "#AEB9CE", .75 * flash)) + clip(path(CLOUD, "#fff"), path("M20 206Q120 226 210 196Q310 168 480 212V270H20Z", "#000", opacity=.25))
    return svg(500, 500, glow(248, 330, 164, SUN, .65 * flash) + path(bolt, glow_color, glow_color, 14) + path("M262 196L150 346H176L292 196Z", "#fff", opacity=f"{.5 * flash:.2f}")
               + group(path(CLOUD, mix(dim("#5B6874", .35), "#6E7B90", flash)), 88, 14, scale=.86) + group(front, -20, 40, scale=.96))


@graphic("thermometer", "Termometr", "time", "once", length=1.8, tags="termometr temperatura upał mróz pogoda", ways=("Robi się ciepło", "Robi się zimno"), scale=.34)
def thermometer(t):
    p = inout(seg(t, .08, .72)) + .02 * bump(t, .72, .86)
    top = lerp(420, 128, p)
    color = mix("#3E8FD0", "#58B08C", p / .35) if p < .35 else mix("#58B08C", SUN, (p - .35) / .25) if p < .6 else mix(SUN, RECORD, (p - .6) / .3)
    board = rect(24, 24, 252, 592, 40, WOOD) + rect(42, 42, 216, 556, 26, WHITE) + circle(150, 58, 7, STEEL)
    marks = "".join(rect(x, 100 + i * 33, w, 9, 4, STEEL) for i in range(11) for w in [36 if i % 2 == 0 else 22] for x in (204, 96 - w))
    tube = rect(114, 78, 72, 440, 36, "#BFCBD0") + circle(150, 510, 64, "#BFCBD0")
    return svg(300, 640, board + marks + tube + rect(132, top, 36, 510 - top, 18, color) + circle(150, 510, 47, color) + circle(134, 494, 12, "#fff", opacity=.5) + rect(122, 96, 8, 320, 4, "#fff", opacity=.7))


@graphic("sunset_sea", "Zachód słońca", "nature", "whole", rest=.45, tags="zachód wschód słońce morze wieczór", ways=("Zachód", "Wschód"), scale=.27)
def sunset_sea(t):
    p = inout(t)
    tone = lambda a, b, c: mix(a, b, p * 2) if p < .5 else mix(b, c, p * 2 - 1)
    y, power, ray = lerp(150, 392, p), 1 - seg(p, .72, 1), tone("#FFF0B8", "#FFD873", RECORD)
    sky = "".join(rect(0, a, 500, 320 - a, 0, c) for a, c in ((0, tone("#6FB7C9", "#E27B4F", "#2A2A55")), (110, tone("#9CCDCF", "#F0955A", "#54365F")), (180, tone("#CFE0C4", "#F8B25F", "#8A4660")), (244, tone("#F6E3A8", SUN, "#C8605A"))))
    disc = glow(250, y, 170, SUN, .55 * (1 - seg(p, .7, 1))) + circle(250, y, 78, ray)
    shine = ""
    for i in range(7):
        w = (150 - 13 * i) * (.8 + .2 * wave(t, 3, i * .27)) * lerp(.35, 1, power)
        shine += rect(250 - w / 2 + 10 * wave(t, 2, i * .4), 324 + i * 22, w, 12, 6, ray, opacity=f"{.15 + .8 * power:.2f}")
    crests = "".join(rect(x + 16 * wave(t, 1, k * .3), yy, 58, 8, 4, "#fff", opacity=.22) for k, (x, yy) in enumerate(((60, 340), (374, 352), (96, 392), (346, 404), (150, 446))))
    clouds = rect(74 + 30 * t, 152, 120, 16, 8, "#fff", opacity=.45) + rect(104 + 30 * t, 136, 70, 16, 8, "#fff", opacity=.45) + rect(330 - 24 * t, 206, 110, 14, 7, "#fff", opacity=.45)
    return porthole(sky + disc + clouds + rect(0, 312, 500, 200, 0, tone(TEAL, "#2B6272", "#1B2A4A")) + shine + crests)


@graphic("sail_boat", "Łódka na fali", "travel", "loop", tags="łódka żagiel morze rejs fala", scale=.27)
def sail_boat(t):
    """A small open wooden boat with one square sail; climbs a large wave."""
    boat = (path("M236 96L226 372", None, BARK, 15) + path("M120 118L352 74", None, BARK, 13) + path("M124 124L348 82Q392 196 356 306Q240 340 128 316Q172 214 124 124Z", SUN)
            + clip(path("M124 124L348 82Q392 196 356 306Q240 340 128 316Q172 214 124 124Z", "#fff"), path("M100 176Q250 172 420 126V178Q250 224 100 228Z", WHITE) + path("M100 268Q250 268 420 222V268Q250 312 100 314Z", WHITE) + path("M310 70Q350 200 300 340H420V70Z", "#000", opacity=.13))
            + path("M356 304L402 368M128 314L96 356", None, BARK, 6) + path("M58 336Q140 372 244 372Q354 372 440 330Q430 416 362 446H136Q74 414 58 336Z", WOOD) + path("M58 336Q140 372 244 372Q354 372 440 330L437 352Q350 394 244 394Q140 394 63 360Z", SAND)
            + path("M80 398Q240 440 420 396Q400 432 362 446H136Q100 428 80 398Z", "#000", opacity=.2))
    lift, tilt = 14 * wave(t, 1, .25), 8 * wave(t)
    far = water(392, 20, 230, -t, light(TEAL, .3), low=520)
    near = water(436, 20, 230, -t + .42, TEAL, low=520) + path("M" + ripple(20, 480, 462, 20, 230, -t + .42), None, light(TEAL, .5), 10)
    return svg(500, 520, clip(path("M20 0H480V430Q480 500 400 500H100Q20 500 20 430Z", "#fff"), far + group(boat, 0, lift - 14, tilt, (250, 400), .92) + near))


@graphic("waterfall", "Wodospad", "nature", "loop", tags="wodospad woda rzeka skały natura", scale=.29)
def waterfall(t):
    blue, pale, stone = "#4C9FBF", "#BFE3EC", "#59656F"
    rocks = path("M30 150L88 106 172 92 196 118V470H36Q22 300 30 150Z", stone) + path("M470 176L430 112 346 92 312 118V470H470Q484 320 470 176Z", stone) + path("M196 118V470H140L158 330 132 250 164 170Z", "#000", opacity=.25) + path("M32 150L88 118 150 130 138 176 82 190 30 226ZM26 296L70 268 124 282 144 330 92 336 26 372Z", light(stone, .2)) + path("M470 180L430 140 372 128 350 172 402 192 474 236ZM477 316L434 280 380 288 356 334 414 344 474 386Z", light(stone, .2)) + path("M30 400L84 388 150 408M476 420L420 398 350 410", None, dim(stone, .3), 9)
    green = path("M22 154Q24 110 66 106Q84 70 124 86Q160 66 184 100L180 122Q110 118 88 142Q60 172 22 154Z", "#3E8259") + path("M478 180Q480 138 440 122Q424 82 386 92Q348 70 322 98L326 122Q390 116 408 140Q436 178 478 180Z", "#3E8259")
    fall = "M186 120Q190 104 210 104H300Q320 104 322 120L332 470H176Z"
    seed, streaks = random.Random(5), ""
    for i in range(13):
        x, length = 188 + i * 11, seed.uniform(60, 130)
        y, lean = 80 + ((seed.random() + t * (1 + i % 2)) % 1) * 400, (188 + i * 11 - 254) * .0002
        streaks += "".join(line(x + lean * (a - 100), a, x + lean * (a + length - 100), a + length, WHITE if i % 3 else pale, 9 if i % 2 else 12) for a in (y, y - 400))
    basin = path("M24 478Q24 446 110 446H390Q476 446 476 478Q476 520 390 520H110Q24 520 24 478Z", blue)
    rings = "".join(ellipse(254, 474, lerp(80, 215, q), lerp(12, 38, q), None, WHITE, 8, opacity=f"{.75 * sin(pi * q):.2f}") for q in ((t + k / 3) % 1 for k in range(3)))
    mist = "".join(circle(x + 12 * wave(t, 1, p), 462 - 10 * wave(t, 1, p + .25), r + 6 * wave(t, 1, p + .1), WHITE) for x, r, p in ((176, 24, 0), (212, 31, .3), (254, 36, .6), (298, 31, .85), (334, 23, .45)))
    return svg(500, 545, rocks + path(fall, blue) + clip(path(fall, "#fff"), streaks) + green + basin + clip(basin, rings) + f'<g opacity=".85">{mist}</g>')


@graphic("birds_flock", "Klucz ptaków", "nature", "whole", rest=.5, tags="ptaki lot niebo jesień odlot", scale=1, isFullscreen=True, animation=FADE)
def birds_flock(t):
    ink = "#171C22"
    def bird(p):
        # Shoulder, wrist and tip of a wing; the tip follows later.
        a, b = .75 * wave(p) + .1, .95 * wave(p, 1, -.13) + .05
        def wing(x, k):
            wrist = (x - 4, -60 * sin(a))
            tip = (wrist[0] - 44 - 10 * k, wrist[1] - 80 * sin(b))
            return f"M{x + 20} -2Q{wrist[0] + 18:.1f} {wrist[1] - 6:.1f} {wrist[0] + 8:.1f} {wrist[1] - 6:.1f}Q{wrist[0] - 14:.1f} {(wrist[1] + tip[1]) / 2 - 10:.1f} {tip[0]:.1f} {tip[1]:.1f}Q{wrist[0] - 34:.1f} {(wrist[1] * 1.2 + tip[1] * .8) / 2 + 12:.1f} {x - 30} 7Z"
        body = "M82 -12L68 -9Q60 -16 51 -10Q34 -3 18 -6Q-20 -10 -52 1L-78 -3L-66 10Q-20 18 14 9Q40 4 55 -1Q66 0 68 -6Z"
        far, near = wing(14, 1), wing(2, 0)
        return '<g opacity=".55">' + "".join(path(d, WHITE, WHITE, 9) for d in (far, body, near)) + "</g>" + path(far, "#46525D", "#46525D", 3) + path(body, ink) + path(near, ink, ink, 3)
    flock = ""
    for i in range(9):
        arm, depth = (0, 0) if i == 0 else (1 if i % 2 else -1, (i + 1) // 2)
        flock += group(bird(6 * t - depth * .13 + .05 * arm), lerp(-130, 1520, t) - depth * (118 if arm > 0 else 106), 276 - 24 * t + arm * depth * (46 if arm > 0 else 42) + 6 * wave(t, 2, i * .17), -4, scale=1)
    return svg(960, 540, flock)


@graphic("palm_tree", "Palma", "nature", tags="palma plaża wyspa wakacje tropiki", scale=.29)
def palm_tree(t):
    def leaf(angle, length, color, droop):
        a, upper, lower = math.radians(angle), [], []
        spine = [(length * u * cos(a), length * u * sin(a) + droop * u * u) for u in [i / 14 for i in range(15)]]
        for i, (x, y) in enumerate(spine):
            q, r = spine[max(i - 1, 0)], spine[min(i + 1, 14)]
            n = math.hypot(r[0] - q[0], r[1] - q[1])
            nx, ny, w = -(r[1] - q[1]) / n, (r[0] - q[0]) / n, 27 * sin(pi * min(1, (i + 1.5) / 15.5)) ** .8
            if ny < 0: nx, ny = -nx, -ny
            upper.append((x - nx * w * .8, y - ny * w * .8))
            lower.append((x + nx * w * (1.3 if i % 2 else .5), y + ny * w * (1.3 if i % 2 else .5)))   # teeth of the leaf hang down
        return group(poly(upper + lower[::-1], color, color, 5) + path(trace(spine), None, light(color, .28), 5), 288, 176)
    left, right = curve([(188, 478), (206, 380), (240, 270), (276, 178)], 10), curve([(234, 478), (244, 384), (268, 280), (300, 182)], 10)
    trunk = poly(left + right[::-1], WOOD) + "".join(path(f"M{left[i][0]:.0f} {left[i][1]:.0f}Q{(left[i][0] + right[i][0]) / 2:.0f} {left[i][1] + 14:.0f} {right[i][0]:.0f} {right[i][1]:.0f}", None, BARK, 7) for i in range(3, 29, 4))
    dark, mid = dim(FOREST, .25), "#3E8259"
    behind = leaf(-150, 180, dark, 120) + leaf(-30, 170, dark, 120) + leaf(-95, 130, dark, 10)
    front = leaf(-172, 200, mid, 190) + leaf(-128, 185, mid, 40) + leaf(-58, 175, mid, 40) + leaf(-8, 172, mid, 180) + leaf(-200, 120, FOREST, 150) + leaf(24, 100, FOREST, 130)
    nuts = circle(272, 196, 19, BARK) + circle(306, 200, 19, BARK) + circle(290, 214, 19, dim(BARK, .25)) + circle(266, 190, 5, "#fff", opacity=.35)
    island = path("M36 504Q120 446 230 446Q350 446 444 504Z", SAND)
    sea = path("M24 506Q50 488 78 502T132 502T186 502T240 502T294 502T348 502T402 502T456 506Q452 536 400 536H80Q28 536 24 506Z", TEAL) + path("M90 520H190M250 522H380", None, light(TEAL, .45), 8)
    grass = path("M330 478Q326 440 312 430Q338 438 342 460Q352 430 372 426Q356 446 356 480Z", FOREST)
    return svg(480, 560, behind + island + trunk + nuts + front + grass + sea)


@graphic("postcard", "Pocztówka", "paper", tags="pocztówka pozdrowienia znaczek ramka pamiątka", scale=.6)
def postcard(t):
    card = f'<path fill-rule="evenodd" d="M46 30H754Q766 30 766 42V498Q766 510 754 510H46Q34 510 34 498V42Q34 30 46 30ZM62 58V482H506V58Z" fill="{WHITE}"/>'
    edge = "".join(poly([(x, y), (x + 24, y), (x + 14, y + 12), (x - 10, y + 12)], RUST if i % 2 else TEAL) for i, x in enumerate(range(58, 740, 47)) for y in (38, 490))
    paper = rect(622, 66, 124, 150, 0, SAND) + "".join(circle(622 + i * 15.5, y, 5, WHITE) for i in range(9) for y in (66, 216)) + "".join(circle(x, 66 + i * 15, 5, WHITE) for i in range(11) for x in (622, 746))
    mark = paper + rect(638, 82, 92, 118, 2, TEAL) + clip(rect(638, 82, 92, 118, 2, "#fff"), circle(702, 116, 14, SUN) + path("M620 200L668 134 694 168 710 150 750 200Z", FOREST))
    post = circle(588, 176, 46, None, STEEL, 7, opacity=.75) + circle(588, 176, 31, None, STEEL, 4, opacity=.75) + "".join(path("M" + "L".join(f"{632 + k * 5} {150 + i * 17 + 5 * sin(k / 2.1):.1f}" for k in range(20)), None, STEEL, 6, opacity=.75) for i in range(4))
    lines = "".join(rect(542, y, w, 8, 4, STEEL, opacity=.45) for y, w in ((316, 198), (366, 198), (416, 150)))
    return svg(800, 550, shade(card, 10, 8, .4) + edge + mark + post + lines + rect(521, 74, 5, 392, 2, STEEL, opacity=.25))


@graphic("place_label", "Podpis miejsca", "labels", tags="miejsce miasto podpis lokalizacja kraj", scale=.6, y=.3, animation=FADE)
def place_label(t):
    drop = "M100 164C70 128 54 106 54 82A46 46 0 0 1 146 82C146 106 130 128 100 164Z"
    return svg(1000, 200, rect(24, 24, 952, 152, 26, STEEL) + clip(rect(24, 24, 952, 152, 26, "#fff"), rect(24, 24, 152, 152, 0, RUST) + rect(24, 24, 952, 7, 0, "#fff", opacity=.16)) + path(drop, WHITE) + circle(100, 82, 18, RUST))
