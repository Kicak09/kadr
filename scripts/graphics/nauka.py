"""Drawings of the pack "Nauka i praca": explaining, planning, measuring time, science at school."""
import random

from .kit import *

GRAPHICS, graphic = catalogue()

WHITE, BLACK, YELLOW, RED, BLUE = "#F7F7F5", "#111111", "#FFD400", "#E8362D", "#5B7DB8"
NAVY, SLATE, SILVER, AMBER, SKY = "#34466B", "#55637A", "#C5CEDA", "#E5A800", "#A9C4EE"
WOOD, WOOD_DARK, SKIN, SKIN_DARK, HAIR = "#C98B4E", "#94602F", "#F2B78F", "#D58E66", "#6B402B"
FADE = {"entrance": "fade", "loop": "none", "exit": "fade", "length": 0.4, "strength": 1}


# MARK: Shared pieces

def dim(d, strength=.18): return path(d, "#000", fill_opacity=strength)
def shine(d, width=12, strength=.45): return path(d, None, "#FFFFFF", width, stroke_opacity=strength)
def butt(piece): return piece.replace('stroke-linecap="round"', 'stroke-linecap="butt"')
def open_line(points): return "M" + "L".join(f"{x:.2f} {y:.2f}" for x, y in points)
def at(x, y, r, turn): return x + r * sin(turn * pi / 180), y - r * cos(turn * pi / 180)


def arc(x, y, r, a, b):
    """Part of a circle; degrees clockwise from the top."""
    (x1, y1), (x2, y2) = at(x, y, r, a), at(x, y, r, min(b, a + 359.9))
    return f"M{x1:.2f} {y1:.2f}A{r} {r} 0 {int(b - a > 180)} 1 {x2:.2f} {y2:.2f}"


def sector(x, y, r, a, b): return arc(x, y, r, a, b) + f"L{x:.2f} {y:.2f}Z"


def along(points, part):
    """Point at a share of the length of a broken line."""
    lengths = [math.dist(a, b) for a, b in zip(points, points[1:])]
    left = clamp(part) * sum(lengths)
    for a, b, length in zip(points, points[1:], lengths):
        if left <= length: return lerp(a[0], b[0], left / (length or 1)), lerp(a[1], b[1], left / (length or 1))
        left -= length
    return points[-1]


def joint(a, b, first, second, side=1):
    """Knee or elbow between hip a and foot b."""
    d = min(math.dist(a, b), first + second - .01) or 1
    turn = math.atan2(b[1] - a[1], b[0] - a[0]) + side * math.acos(clamp((first ** 2 + d ** 2 - second ** 2) / (2 * first * d), -1, 1))
    return a[0] + first * cos(turn), a[1] + first * sin(turn)


# MARK: Thinking and teaching

@graphic("light_bulb", "Żarówka: pomysł", "objects", "once", tags="pomysł żarówka olśnienie rozwiązanie światło", ways=("Zapala się", "Gaśnie"), scale=.24, x=.3, y=-.15)
def light_bulb(t):
    red, lit, rays = seg(t, .05, .3), inout(seg(t, .3, .5)), back(seg(t, .4, .72), 1.7)
    glass = "M203 368C203 322 134 304 134 226A116 116 0 0 1 366 226C366 304 297 322 297 368Z"
    body = glow(250, 230, 226, "#FFE45C", .75 * lit)
    if t > .4:
        for i in range(7):
            turn = -105 + 35 * i
            body += line(*at(250, 230, 146, turn), *at(250, 230, 146 + (56 if i % 2 else 40) * rays, turn), YELLOW, 20)
    wire = mix(mix("#6A7486", "#FF4A1F", red), "#FFFFFF", lit)
    body += path(glass, mix("#B9C6D6", YELLOW, lit)) + clip(path(glass, "#000"), path("M330 100C372 200 330 290 270 380H400V100Z", "#000", fill_opacity=.12))
    body += path("M228 368L206 238M272 368L294 238", None, mix("#6A7486", "#B07800", lit), 10) + path("M206 238L223 214 239 246 256 214 272 246 294 238", None, wire, 12)
    body += shine("M164 226A86 86 0 0 1 206 152", 16, .75)
    body += rect(196, 366, 108, 30, 10, SILVER) + rect(202, 398, 96, 26, 10, "#9AA6B6") + rect(208, 426, 84, 24, 10, SILVER) + path("M222 452H278L264 474H236Z", SLATE)
    return svg(500, 500, body + rect(270, 368, 30, 80, 8, "#000", fill_opacity=.15))


@graphic("brain_signals", "Mózg i sygnały", "people", "loop", tags="mózg myślenie pamięć neurony psychologia", rest=.4, scale=.26, x=.3, y=-.12)
def brain_signals(t):
    pink, dark = "#F2979B", "#CC6470"
    shape = "M62 262C28 236 34 186 66 170C66 122 112 90 156 100C182 58 246 50 282 76C330 54 390 76 408 118C452 134 478 186 460 230C472 274 440 316 398 316C372 346 306 356 268 338C226 366 164 354 148 318C108 324 72 302 62 262Z"
    body = path("M288 330C300 370 302 400 296 444C318 454 342 450 352 438C350 400 356 370 372 336Z", dark)
    body += path("M330 336C350 300 440 290 452 326C462 362 420 400 376 394C346 390 326 366 330 336Z", "#D97882") + path("M352 350C380 336 414 334 436 340M360 372C384 362 406 360 424 364", None, "#B04E5C", 10)
    body += path(shape, pink) + clip(path(shape, "#000"), path("M40 270C130 330 330 330 480 200V380H40Z", "#000", fill_opacity=.08))
    body += path("M150 316C178 276 250 292 330 246M282 80C262 116 300 140 276 184M156 104C146 130 170 146 160 170M66 172C88 170 104 180 108 196M406 120C390 134 398 156 378 166M458 232C436 220 416 234 410 254M70 262C92 270 108 262 114 252", None, dark, 13)
    nodes = [(118, 222), (212, 146), (232, 236), (346, 122), (340, 204), (420, 190)]
    routes = [([nodes[0], nodes[1], nodes[3], nodes[5]], 0), ([nodes[0], nodes[2], nodes[4], nodes[5]], .5), ([nodes[1], nodes[2]], .25), ([nodes[4], nodes[3]], .75)]
    for points, _ in routes: body += path(open_line(points), None, WHITE, 10)
    heads, lights = "", [0.0] * 6
    for points, start in routes:
        part = (t + start) % 1
        x, y = along(points, part)
        lights = [max(a, clamp(1 - math.dist(n, (x, y)) / 42)) for a, n in zip(lights, nodes)]
        heads += circle(x, y, 17 * min(1, 8 * part, 8 * (1 - part)), YELLOW, "#7A3340", 6 * min(1, 8 * part, 8 * (1 - part)))
    body += "".join(circle(x, y, 17 + 7 * l, mix(WHITE, YELLOW, l)) for (x, y), l in zip(nodes, lights)) + heads
    return svg(500, 500, body)


def cloud(x, y, s, fill=WHITE):
    return group("".join(circle(a, b, r, fill) for a, b, r in ((-64, 12, 42), (-28, -26, 48), (32, -30, 50), (70, 8, 42), (30, 34, 40), (-24, 36, 40))) + rect(-60, -20, 120, 60, 20, fill), x, y, scale=max(s, .001))


@graphic("person_question", "Osoba z pytaniem", "people", "once", tags="pytanie zastanawia się nie wiem myśli wątpliwość", scale=.3, x=.28, y=.1)
def person_question(t):
    body = path("M24 476C22 404 66 376 136 362H226C296 376 338 404 336 476Q336 480 330 480H30Q24 480 24 476Z", BLUE) + dim("M250 480C262 440 262 410 246 367C304 380 338 410 336 476Q336 480 330 480Z")
    body += path("M146 318H216V366Q182 396 146 366Z", SKIN_DARK) + path("M128 362L146 352Q181 392 216 352L234 362Q182 424 128 362Z", WHITE)
    body += ellipse(108, 262, 18, 24, SKIN_DARK) + ellipse(254, 262, 18, 24, SKIN_DARK)
    body += path("M110 232C110 172 252 172 252 232V270C252 316 216 348 181 348C146 348 110 316 110 270Z", SKIN)
    body += path("M104 246C92 176 128 142 186 142C246 138 272 184 256 246C250 226 240 214 226 208C196 218 156 214 134 204C120 214 110 226 104 246Z", HAIR)
    body += circle(158, 254, 9, "#3A2A24") + circle(214, 254, 9, "#3A2A24") + path("M142 232Q156 222 170 230M200 226Q216 216 230 226", None, HAIR, 10) + path("M190 262Q198 278 186 282", None, SKIN_DARK, 9)
    body += path("M168 306Q182 302 196 308", None, "#A4553C", 10)
    # the arm: sleeve, back of the hand, thumb and first finger around the chin
    body += clip(rect(0, 0, 500, 480, 0, "#000"), path("M302 480L238 396", None, NAVY, 74)) + butt(path("M252 412L240 397", None, WHITE, 74))
    body += path("M232 388L214 362", None, SKIN, 58) + path("M206 366L156 346", None, SKIN, 25) + path("M210 386L170 372", None, SKIN, 25) + path("M178 359L212 372", None, SKIN_DARK, 6)
    body += path("M226 362L246 312", None, SKIN, 25) + path("M212 358L228 326", None, SKIN_DARK, 6)
    thought = "".join(circle(x, y, r * back(seg(t, a, a + .14), 1.7), WHITE) for x, y, r, a in ((286, 226, 13, .02), (312, 192, 19, .1)) if t > a)
    if t > .18: thought += cloud(376, 108, back(seg(t, .18, .4), 1.2) * .9)
    body = (back_plate(thought) if thought else "") + body
    body += drawn("M348 88C350 52 406 54 404 90C402 112 376 112 376 134", inout(seg(t, .4, .66)), RED, 21) + circle(376, 163, 13 * back(seg(t, .66, .78), 1.7), RED)
    return svg(500, 500, body)


@graphic("raised_hand", "Podniesiona ręka", "people", "once", tags="zgłaszam się ręka pytanie głos lekcja", ways=("Podnosi się", "Opuszcza się"), scale=.3, x=.3, y=.14)
def raised_hand(t):
    up, opened = back(seg(t, .06, .5)), back(seg(t, .34, .7), 1.4)
    if t < .06: up = 0
    body = path("M150 440H256L282 800H124Z", YELLOW) + path("M214 440H256L282 800H232Z", "#000", fill_opacity=.12) + rect(140, 414, 126, 42, 14, WHITE)
    hand = path("M172 420C172 396 160 384 148 366C130 336 130 290 136 258H266C272 290 274 330 262 362C250 386 236 396 236 420Z", SKIN)
    thumb = open_line([(246, 362), (lerp(262, 300, opened), 314), (lerp(214, 334, opened), lerp(302, 252, opened))])
    fingers = [(154, 262, 90, -15, 33), (186, 250, 130, -5, 37), (220, 248, 142, 4, 38), (252, 258, 118, 14, 36)]
    behind = "".join(line(x, y + 12, *at(x, y, length * opened, turn * opened), SKIN, w) for x, y, length, turn, w in fingers)
    curled = "".join(line(x, y - 6, x + 2, y + 44, "#E9A67C", w - 5) for x, y, _, _, w in fingers) if opened < .3 else ""
    lines = path("M152 306C184 288 220 292 256 304M160 332C196 316 222 330 222 372", None, SKIN_DARK, 9, stroke_opacity=.8 * seg(opened, .3, .8)) if opened > .3 else ""
    gaps = "".join(line(x, 246, x, 262, SKIN_DARK, 6, stroke_opacity=.7) for x in (170, 203, 236)) if opened > .3 else ""
    body += behind + hand + gaps + curled + lines + path(thumb, None, SKIN, 40)
    return svg(400, 600, clip(rect(0, 0, 400, 576, 0, "#000"), group(body, 0, 250 * (1 - up))))


@graphic("presenter_board", "Osoba przy tablicy", "people", "backForth", length=1.8, rest=.5, tags="nauczyciel wykład lekcja tłumaczy prezentacja", scale=.36, x=.2, y=.1)
def presenter_board(t):
    p = inout(t)
    body = line(370, 330, 340, 474, SLATE, 16) + line(620, 330, 650, 474, SLATE, 16) + rect(252, 40, 486, 312, 24, WOOD) + rect(272, 60, 446, 272, 10, WHITE) + rect(300, 344, 390, 18, 8, WOOD_DARK)
    for i, w in enumerate((290, 230, 260)):
        near = clamp(1 - abs(p * 2 - i) * 1.6)
        body += rect(382, 104 + 72 * i, w, 34, 17, mix("#C9D2DE", YELLOW, near))
    tip, shoulder = (362, 121 + 144 * p), (152, 214)
    turn = math.atan2(tip[1] - shoulder[1], tip[0] - shoulder[0])
    hand = (shoulder[0] + 88 * cos(turn), shoulder[1] + 88 * sin(turn))
    body += path("M88 330L82 456M142 330L146 456", None, NAVY, 40) + path("M66 470H92M130 470H164", None, "#6B402B", 20)
    body += rect(94, 140, 38, 50, 10, SKIN_DARK) + path("M60 220C60 186 84 178 113 178C146 178 170 188 170 222L166 342H64Z", RED) + dim("M134 342C142 280 142 230 132 180C156 184 170 196 170 222L166 342Z") + path("M94 178H134L114 206Z", WHITE)
    body += path("M74 214L54 282L78 330", None, "#C42820", 32) + circle(80, 336, 16, SKIN)
    body += path("M76 100C76 66 154 66 154 102V118C154 146 138 162 118 162C94 162 76 144 76 118Z", SKIN) + path("M68 126C54 74 76 46 118 46C150 46 164 64 160 92C136 96 110 92 98 84C98 104 90 112 84 126Z", HAIR) + circle(139, 110, 6, "#3A2A24") + path("M130 136Q138 140 146 134", None, "#A4553C", 7)
    body += path(open_line([hand, tip]), None, WOOD_DARK, 10) + path(open_line([shoulder, hand]), None, RED, 34) + circle(*hand, 18, SKIN) + circle(*tip, 9, RED)
    return svg(764, 500, body)


@graphic("magnifier", "Lupa", "objects", "backForth", length=1.8, rest=.4, tags="lupa szukać szczegół badanie analiza", scale=.3, x=.24)
def magnifier(t):
    x, y = lerp(170, 420, inout(t)), 206
    words, size = "ABCDEFGHIJK", 44
    page = shade(rect(40, 60, 540, 300, 18, WHITE)) + rect(76, 100, 380, 22, 11, SILVER) + rect(76, 268, 440, 22, 11, SILVER) + rect(76, 310, 300, 22, 11, SILVER)
    text = label(310, 212, words, size, NAVY, textLength=440)
    lens = circle(x, y, 96, "#E9F2FF") + clip(circle(x, y, 96, "#000"), group(text, about=(x, 196), scale=2.1, y=8)) + circle(x, y, 96, SKY, fill_opacity=.18)
    handle = group(rect(-14, 104, 28, 40, 6, SILVER) + rect(-22, 134, 44, 142, 20, RED) + rect(4, 140, 14, 128, 7, "#000", fill_opacity=.18), x, y, turn=-38)
    return svg(620, 500, page + text + handle + lens + circle(x, y, 100, None, SLATE, 22) + shine(arc(x, y, 72, -70, -20), 14, .9))


@graphic("balance_scale", "Waga szalkowa", "objects", "backForth", length=1.6, rest=1, tags="waga porównanie za przeciw równowaga decyzja", ways=("W lewo", "W prawo"), scale=.26, x=.28)
def balance_scale(t):
    turn = lerp(9, -13, settle(seg(t, .08, 1)) if t > .08 else 0)
    body = rect(130, 440, 240, 34, 14, WOOD) + rect(170, 412, 160, 34, 12, WOOD_DARK) + path("M236 100H264L272 416H228Z", AMBER) + dim("M252 100H264L272 416H256Z")
    pans = ""
    for side, color in ((-1, RED), (1, BLUE)):
        x, y = 250 + side * 172 * cos(turn * pi / 180), 104 + side * 172 * sin(turn * pi / 180)
        load = path(f"M{x - 34} {y + 172}L{x - 26} {y + 112}H{x + 26}L{x + 34} {y + 172}Z", color) + rect(x - 14, y + 92, 28, 26, 8, color) + dim(f"M{x + 8} {y + 172}L{x + 6} {y + 112}H{x + 26}L{x + 34} {y + 172}Z")
        if side > 0: load = circle(x, y + 136, 37, color) + dim(f"M{x + 12} {y + 101}A37 37 0 0 1 {x} {y + 173}A54 54 0 0 0 {x + 12} {y + 101}Z")
        pans += path(f"M{x - 66} {y + 172}L{x} {y}L{x + 66} {y + 172}", None, SILVER, 10) + load + path(f"M{x - 76} {y + 170}H{x + 76}C{x + 66} {y + 212} {x - 66} {y + 212} {x - 76} {y + 170}Z", YELLOW) + dim(f"M{x + 10} {y + 201}C{x + 34} {y + 198} {x + 50} {y + 188} {x + 50} {y + 170}H{x + 76}C{x + 68} {y + 196} {x + 40} {y + 202} {x + 10} {y + 201}Z") + circle(x, y, 13, AMBER)
    beam = group(path("M74 104Q160 78 250 82Q340 78 426 104Q340 112 250 122Q160 112 74 104Z", YELLOW), turn=turn, about=(250, 104))
    needle = group(path("M242 104H258L250 210Z", RED), turn=turn, about=(250, 104))
    return svg(500, 500, group(body + needle + pans + beam + circle(250, 104, 25, AMBER) + circle(250, 104, 10, WHITE) + circle(250, 58, 17, AMBER), about=(250, 260), scale=.94))


# MARK: Time

@graphic("stopwatch", "Stoper", "time", "whole", rest=.3, tags="stoper czas szybko minuta pomiar", ways=("Odmierza", "Cofa się"), scale=.22, x=.32, y=-.15)
def stopwatch(t):
    press = 12 * sin(pi * seg(t, 0, .1))
    body = rect(228, 58 + press, 44, 56, 8, SLATE) + rect(206, 26 + press, 88, 42, 14, RED) + group(rect(232, 62, 36, 50, 8, SLATE) + rect(222, 50, 56, 28, 10, SILVER), turn=42, about=(250, 285))
    body += circle(250, 285, 190, YELLOW) + butt(path(arc(250, 285, 178, 60, 200), None, AMBER, 24)) + circle(250, 285, 154, WHITE)
    if t > .005: body += path(sector(250, 285, 138, 0, 360 * t), RED, fill_opacity=.85) if t < .995 else circle(250, 285, 138, RED, fill_opacity=.85)
    body += "".join(line(*at(250, 285, 138, 30 * i), *at(250, 285, 116 if i % 3 == 0 else 128, 30 * i), NAVY, 12) for i in range(12))
    hand = at(250, 285, 116, 360 * t)
    return svg(500, 500, body + line(*at(250, 285, 34, 360 * t + 180), *hand, NAVY, 16) + circle(250, 285, 21, NAVY) + circle(250, 285, 8, YELLOW))


@graphic("alarm_clock", "Budzik", "time", "once", length=1.8, tags="budzik pobudka rano termin dzwoni", scale=.23, x=.32, y=-.12)
def alarm_clock(t):
    p, ring = inout(seg(t, .04, .36)), seg(t, .38, .9)
    swing = sin(2 * pi * 9 * ring) * (0 < ring < 1) * min(1, 4 * (1 - ring))
    body = line(150, 420, 116, 470, NAVY, 30) + line(350, 420, 384, 470, NAVY, 30)
    bells = ""
    for side, turn in ((-1, -36), (1, 36)):
        bells += group(rect(240, 78, 20, 50, 6, SLATE) + path("M184 92C184 24 316 24 316 92Z", YELLOW) + clip(path("M184 92C184 24 316 24 316 92Z", "#000"), rect(276, 20, 50, 80, 0, "#000", fill_opacity=.18)) + rect(176, 82, 148, 20, 10, AMBER) + circle(250, 36, 12, AMBER), turn=turn + 1.6 * swing * side, about=(250, 285))
    hammer = group(line(250, 130, 250, 62, SLATE, 14) + rect(222, 40, 56, 30, 12, SILVER), turn=24 * swing, about=(250, 130))
    face = circle(250, 285, 176, RED) + butt(path(arc(250, 285, 163, 50, 200), None, "#B92720", 26)) + circle(250, 285, 140, WHITE)
    face += "".join(line(*at(250, 285, 122, 30 * i), *at(250, 285, 102 if i % 3 == 0 else 114, 30 * i), NAVY, 12) for i in range(12))
    face += line(250, 285, *at(250, 285, 66, 195 + 15 * p), NAVY, 20) + line(250, 285, *at(250, 285, 96, 180 + 180 * p), NAVY, 14) + circle(250, 285, 16, RED) + shine(arc(250, 285, 158, -70, -30), 12)
    waves = ""
    if 0 < ring < 1:
        w = abs(swing)
        for side in (-1, 1): waves += path(arc(250, 285, 224, side * 74 - 9, side * 74 + 9), None, YELLOW, 14, opacity=f"{.35 + .65 * w:.2f}")
    return svg(500, 500, waves + hammer + bells + body + group(face, x=3 * swing))


def glass_width(y):
    u = clamp(abs(y - 250) / 158)
    return 9 + 109 * sin(pi / 2 * min(1, u * 1.2)) ** 1.25 * (1 - .12 * seg(u, .8, 1) ** 2)


@graphic("desk_hourglass", "Klepsydra", "time", "whole", rest=.45, tags="klepsydra czas mija czekać piasek termin", scale=.24, x=.32)
def desk_hourglass(t):
    ys = [92 + i * 4 for i in range(80)]
    glass = [(250 - glass_width(y), y) for y in ys] + [(250 + glass_width(y), y) for y in ys[::-1]]
    inside = lambda y: max(glass_width(y) - 12, 4)
    upper = [(y, inside(y)) for y in range(250, 128, -2)]
    lower = [(y, inside(y)) for y in range(400, 262, -2)]
    full = sum(v for _, v in upper)
    def level(cells, share):
        left = share * full
        for y, v in cells:
            if left <= 0: return y
            left -= v
        return cells[-1][0]
    top, floor = level(upper, 1 - t), level(lower, t)
    shape = lambda a, b: [(250 - inside(y), y) for y in range(int(a), int(b) + 1, 2)] + [(250 + inside(y), y) for y in range(int(b), int(a) - 1, -2)]
    sand, bump = "", 34 * min(1, 6 * t)
    if t < .99: sand += clip(poly(shape(100, 250), "#000"), path(f"M100 {top}Q250 {top + 26 * min(1, 5 * t) * min(1, 6 * (1 - t))} 400 {top}V260H100Z", YELLOW))
    if t > .01: sand += clip(poly(shape(262, 400), "#000"), path(f"M100 {floor + bump * .5}Q210 {floor + bump * .4} 250 {floor - bump * .5}Q290 {floor + bump * .4} 400 {floor + bump * .5}V410H100Z", YELLOW))
    if .003 < t < .985: sand += line(250, 244, 250, max(floor - bump * .4, 262) if t > .04 else lerp(250, 398, t / .04), YELLOW, 10)
    body = poly(glass, "#DCE8F5", fill_opacity=.72) + sand + path("M" + "L".join(f"{x:.1f} {y}" for x, y in glass[:80]) + "M" + "L".join(f"{x:.1f} {y}" for x, y in glass[80:]), None, WHITE, 12)
    posts = "".join(rect(x, 80, 24, 340, 10, WOOD_DARK) for x in (96, 380))
    caps = "".join(rect(76, y, 348, 34, 14, WOOD) + rect(100, y2, 300, 22, 8, WOOD_DARK) for y, y2 in ((40, 72), (426, 406)))
    return svg(500, 500, posts + body + shine("M160 124Q156 150 172 178", 13, .9) + caps + shine("M96 50H250", 8, .4))


@graphic("calendar_pages", "Kartki kalendarza", "time", "once", length=1.6, tags="kalendarz dni mija data termin", ways=("Kartki lecą", "Kartki wracają"), scale=.25, x=.3)
def calendar_pages(t):
    def sheet(number, dark=WHITE): return rect(84, 176, 300, 270, 16, dark) + label(234, 372, number, 172, NAVY)
    body = shade(rect(76, 170, 316, 292, 20, "#B9C4D2") + rect(80, 168, 308, 286, 18, "#D8DFE8")) + sheet(15)
    loose = ""
    for i in (2, 1, 0):
        p = seg(t, .06 + .2 * i, .46 + .2 * i)
        piece_ = "" if p >= 1 else group(sheet(12 + i, mix(WHITE, "#E3E8EF", min(1, 5 * p))), 70 * p, -164 * p ** 1.5, turn=20 * p * p, about=(234, 180), scale=1 - .5 * p, opacity=1 - seg(p, .65, 1))
        if p > .25: loose = piece_ + loose
        else: body += piece_
    body += path("M76 188V126Q76 96 106 96H362Q392 96 392 126V188Z", RED) + dim("M340 188V96H362Q392 96 392 126V188Z") + "".join(circle(x, 142, 17, "#8E1D18") + rect(x - 9, 66, 18, 78, 9, SILVER) for x in (152, 316))
    return svg(500, 500, body + loose)


@graphic("checklist", "Lista zadań", "paper", "once", length=1.8, tags="lista zadania zrobione plan punkty", scale=.25, x=.3)
def checklist(t):
    body = rect(74, 56, 352, 420, 28, WOOD) + rect(100, 94, 300, 356, 10, WHITE) + path("M190 48H214Q218 24 250 24Q282 24 286 48H310Q322 48 322 60V104H178V60Q178 48 190 48Z", SLATE) + circle(250, 52, 11, WOOD) + rect(178, 84, 144, 20, 6, "#000", fill_opacity=.18)
    for i, w in enumerate((150, 120, 160, 134)):
        y, p = 156 + 76 * i, seg(t, .06 + .17 * i, .22 + .17 * i)
        body += rect(126, y - 24, 48, 48, 12, mix(SILVER, "#2FA866", min(1, 2 * p))) + (rect(135, y - 15, 30, 30, 5, WHITE, fill_opacity=1 - min(1, 2 * p)) if p < .5 else "") + rect(196, y - 11, w, 22, 11, mix(SLATE, "#A9B4C3", p if i == 3 else 0))
        body += drawn(f"M138 {y}L147 {y + 10}L163 {y - 10}", out(p), WHITE, 11)
    return svg(500, 500, body + drawn("M182 388Q262 376 346 382", inout(seg(t, .74, .88)), RED, 10))


# MARK: Charts and diagrams

def axes(right=470, corner=(58, 440), top=44): return path(f"M{corner[0]} {top}V{corner[1]}H{right}", None, WHITE, 18)


@graphic("bar_chart", "Wykres słupkowy", "time", "once", length=1.5, tags="wykres słupki wzrost dane wyniki", ways=("Rośnie", "Maleje"), scale=.27, x=.26)
def bar_chart(t):
    body = ""
    for i, h in enumerate((110, 170, 142, 236, 336)):
        p = back(seg(t, .04 + .12 * i, .34 + .12 * i))
        color = RED if i == 4 else YELLOW
        if p > .01: body += path(f"M{90 + 76 * i} 431V{431 - h * p + 12 * min(1, p)}q0 -12 12 -12h32q12 0 12 12V431Z", color) + rect(90 + 76 * i + 40, 431 - h * p + 12, 16, max(h * p - 12, 0), 0, "#000", fill_opacity=.16)
    return svg(500, 500, back_plate(axes(476)) + body)


@graphic("line_chart", "Wykres liniowy", "time", "once", length=1.5, tags="wykres trend rośnie spada statystyka", scale=.28, x=.26)
def line_chart(t):
    points = [(92, 380), (180, 270), (262, 330), (352, 190), (440, 92)]
    p = inout(seg(t, .04, .72))
    lengths = [sum(math.dist(a, b) for a, b in zip(points[:i + 1], points[1:i + 1])) for i in range(5)]
    x, _ = along(points, p)
    body = back_plate(axes(476))
    area = [q for q in points if q[0] < x] + [along(points, p)]
    body += poly([(92, 431), *area, (x, 431)], YELLOW, fill_opacity=.28) if p > .01 else ""
    body += drawn(open_line(points), p, YELLOW, 22)
    for (a, b), length in list(zip(points, lengths))[:4]: body += circle(a, b, 19 * back(clamp((p - length / lengths[-1]) * 9 + (.6 if not length else 0)), 1.7), WHITE, NAVY, 11 * clamp((p - length / lengths[-1]) * 9 + (.6 if not length else 0)))
    e = seg(t, .7, .92)
    if e > 0: body += circle(440, 92, 24 + 28 * e, None, RED, 10, opacity=f"{1 - e:.2f}") + circle(440, 92, 27 * back(min(1, e * 1.6), 1.7), RED)
    return svg(500, 500, body)


@graphic("pie_chart", "Wykres kołowy", "time", "once", length=1.5, tags="koło udział procent część podział", scale=.24, x=.3)
def pie_chart(t):
    p, slide, body = 360 * inout(seg(t, .02, .6)), 34 * back(seg(t, .62, .84), 1.7) if t > .62 else 0, ""
    for a, b, color, moves in ((100, 230, BLUE, 0), (230, 360, WHITE, 0), (0, 100, YELLOW, 1)):
        if p <= a: continue
        x, y = at(238, 264, slide * moves, 50)
        piece = path(sector(x, y, 190, a, min(b, p)), color, color, 2)
        body += piece + (butt(path(arc(x, y, 176, a, min(b, p)), None, "#000", 28, stroke_opacity=.12)) if min(b, p) - a > 1 else "")
    if p >= 359: body += path("M238 264L" + "%.1f %.1f" % at(238, 264, 190, 230), None, "#2C3A55", 10, stroke_opacity=.35)
    return svg(500, 500, back_plate(body, 14) if body else "")


@graphic("percent_ring", "Pierścień procentowy", "numbers", "once", length=2, tags="procent postęp sto ile wynik", ways=("Rośnie", "Maleje"), scale=.24, x=.3)
def percent_ring(t):
    p = inout(seg(t, .03, .85))
    body = circle(250, 250, 214, "#27334C") + circle(250, 250, 176, None, "#465675", 46)
    if p > .003: body += path(arc(250, 250, 176, 0, 360 * p), None, YELLOW, 46) if p < .999 else circle(250, 250, 176, None, YELLOW, 46)
    n = round(100 * p)
    return svg(500, 500, body + label(250, 284, f"{n}%", 96 if n < 100 else 88, WHITE))


@graphic("venn_circles", "Dwa zbiory", "marks", "once", tags="wspólne zbiory różnice część wspólna porównanie", ways=("Łączą się", "Rozdzielają się"), scale=.36)
def venn_circles(t):
    d = lerp(204, 104, back(seg(t, .12, .65)) if t > .12 else -antic(t))
    left, right = circle(400 - d, 250, 174, YELLOW, fill_opacity=.92), circle(400 + d, 250, 174, BLUE, fill_opacity=.92)
    lens = clip(circle(400 - d, 250, 174, "#000"), circle(400 + d, 250, 174, "#36B37E"))
    lights = "".join(shine(arc(400 + s * d, 250, 146, a, b), 14, .5) for s, a, b in ((-1, -75, -30),))
    return svg(800, 500, left + right + lens + lights)


@graphic("mind_map", "Mapa myśli", "marks", "once", length=1.6, tags="mapa myśli notatki plan skojarzenia temat", ways=("Rozwija się", "Zwija się"), scale=.42)
def mind_map(t):
    ends = [(134, 104, BLUE, "M400 250C310 250 300 104 214 104"), (134, 392, RED, "M400 250C310 250 300 392 214 392"), (400, 62, WHITE, "M400 250V102"), (666, 104, RED, "M400 250C490 250 500 104 586 104"), (666, 392, BLUE, "M400 250C490 250 500 392 586 392")]
    branches = bubbles = ""
    for i, (x, y, color, d) in enumerate(ends):
        a = .06 + .1 * i
        branches += drawn(d, out(seg(t, a, a + .26)), WHITE, 16)
        if t > a + .2: bubbles += group(rect(x - 98, y - 40, 196, 80, 40, color), about=(x, y), scale=back(seg(t, a + .2, a + .4), 1.7))
    return svg(800, 500, (back_plate(branches + bubbles, 12) if branches else "") + rect(262, 186, 276, 128, 64, YELLOW) + shine("M322 206H400", 10, .6))


@graphic("time_axis", "Oś czasu", "time", "whole", tags="oś czasu historia etapy kolejność kiedyś", scale=.8, animation=FADE)
def time_axis(t):
    p, flags, dots = seg(t, .02, .94), "", ""
    for i in range(5):
        x = 110 + 180 * i
        rise = back(seg(p, (x - 34) / 932, (x - 34) / 932 + .11), 1.4) if p * 932 > x - 34 else 0
        if rise > .02:
            top = 156 - 122 * rise
            flags += line(x, 156, x, top, SILVER, 10) + path(f"M{x} {top}h{116 * min(1, rise):.1f}l-18 29l18 29H{x}Z", (YELLOW, BLUE, YELLOW, BLUE, RED)[i])
        dots += circle(x, 156, 15 + 5 * min(1, rise), mix("#8792A3", YELLOW if i < 4 else RED, rise), WHITE, 10)
    return svg(1000, 200, back_plate(line(34, 156, 966, 156, "#8792A3", 14) + drawn("M34 156H966", p, WHITE, 14) + flags + dots, 10))


@graphic("flow_blocks", "Schemat blokowy", "marks", "once", length=2.4, tags="schemat proces krok decyzja algorytm", scale=.6)
def flow_blocks(t):
    p = seg(t, .04, .9)
    route = [(98, 190), (290, 190), (502, 190), (702, 190)]
    x, _ = along(route, p)
    lit = [seg(x, c - 70, c - 10) if p > 0 else 0 for c, _ in route]
    links = path("M150 190H700M502 270V352H290V240", None, WHITE, 14) + path("M270 262L290 238 310 262", None, WHITE, 14)
    body = back_plate(links, 12)
    for i, (c, y) in enumerate(route):
        color = mix("#3C4B69", (YELLOW, YELLOW, RED, "#36B37E")[i], lit[i])
        body += poly([(c, y - 104), (c + 96, y), (c, y + 104), (c - 96, y)], color, WHITE, 12) if i == 2 else rect(c - 72, y - 56, 144, 112, 20, color, WHITE, 12)
    return svg(800, 400, body + (circle(x, 190, 21 * min(1, 12 * p, 14 * (1 - p)), WHITE, NAVY, 10 * min(1, 12 * p, 14 * (1 - p))) if 0 < p < 1 else ""))


def token(kind, x, y, size=1.0, turn=0.0, opacity=1.0):
    piece = circle(0, 0, 25, YELLOW) if kind == 0 else rect(-22, -22, 44, 44, 7, BLUE) if kind == 1 else poly([(0, -20), (22, 18), (-22, 18)], RED, RED, 10)
    return group(piece, x, y, turn, scale=size, opacity=opacity)


@graphic("sorting_funnel", "Lejek", "objects", "loop", rest=.2, tags="lejek selekcja wybór filtr najważniejsze", scale=.25, x=.3)
def sorting_funnel(t):
    fall = ""
    for i, (kind, x) in enumerate(((0, 200), (1, 292), (2, 236), (0, 312), (2, 178), (1, 262))):
        p = (t + i / 6) % 1
        fall += token(kind, lerp(x, 250, .35 * p), 42 + 170 * p ** 1.3, min(1, 8 * p), 60 * p * (1 if i % 2 else -1))
    drops = ""
    for i in range(2):
        p = (t + i / 2) % 1
        drops += token(0, 250, 350 + 112 * p ** 1.2, 1, 0, min(1, 7 * (1 - p)))
    cone = "M84 176H416L286 316V398Q286 408 276 408H224Q214 408 214 398V316Z"
    return svg(500, 500, ellipse(250, 170, 150, 20, NAVY) + fall + drops + path(cone, SLATE) + dim("M330 176H416L286 316V398Q286 408 276 408H256V312Z") + shine("M136 206L222 298", 14, .3) + rect(70, 150 + 12, 360, 34, 17, SILVER) + rect(206, 384, 88, 26, 12, SILVER))


def piece(x, y, s, sides):
    """Jigsaw piece; sides = top, right, bottom, left: 1 knob, -1 hole, 0 straight."""
    corners_ = [(x, y), (x + s, y), (x + s, y + s), (x, y + s)]
    d = f"M{x} {y}"
    for i, k in enumerate(sides):
        (ax, ay), (bx, by) = corners_[i], corners_[(i + 1) % 4]
        ux, uy = (bx - ax) / s, (by - ay) / s
        nx, ny = uy * k, -ux * k
        q = lambda a, b: f"{ax + ux * a * s + nx * b * s:.1f} {ay + uy * a * s + ny * b * s:.1f}"
        if k: d += f"L{q(.38, 0)}C{q(.45, .06)} {q(.32, .1)} {q(.34, .17)}C{q(.36, .29)} {q(.64, .29)} {q(.66, .17)}C{q(.68, .1)} {q(.55, .06)} {q(.62, 0)}"
        d += f"L{bx} {by}"
    return d + "Z"


@graphic("puzzle_piece", "Pasujący puzzel", "objects", "once", tags="puzzle pasuje brakuje całość rozwiązanie", ways=("Pasuje", "Wypada"), scale=.24, x=.3)
def puzzle_piece(t):
    p = inout(seg(t, .08, .6))
    flash = sin(pi * seg(t, .6, .88))
    parts = [(76, 124, (0, 1, -1, 0), BLUE), (76, 298, (1, -1, 0, 0), WHITE), (250, 298, (-1, 0, 0, 1), BLUE)]
    body = "".join(path(piece(x, y, 174, s), c, "#2C3A55", 7) for x, y, s, c in parts)
    dx, dy = 46 * (1 - p), -78 * (1 - p)
    last = piece(250, 124, 174, (0, 0, 1, -1))
    body = back_plate(body, 10) + group(path(last, YELLOW, "#2C3A55", 7) + shine("M276 146H330", 11, .7), dx, dy, turn=14 * (1 - p), about=(337, 211))
    if flash > .01: body += path(last, None, WHITE, 16 * flash)
    return svg(500, 500, body)


@graphic("domino_row", "Domino", "objects", "once", length=1.8, rest=.5, tags="domino skutek lawina przyczyna reakcja", ways=("Przewraca się", "Wstaje"), scale=.42, y=.12)
def domino_row(t):
    w, h, gap, count = 30, 190, 68, 8
    first = math.asin((gap - w) / h)
    s = seg(t, .04, .86) * count
    turns = [0.0] * count
    lead = min(int(s), count - 1)
    f = min(1, s - lead)
    turns[lead] = (first if lead < count - 1 else pi / 2) * f ** 1.5
    for i in range(lead - 1, -1, -1):
        low, high, b = 0.0, pi / 2, turns[i + 1]
        for _ in range(24):   # the upper corner of the block touches the face of the next one
            a = (low + high) / 2
            x, y = h * sin(a) - gap + w * cos(b), h * cos(a) - w * sin(b)
            if -x * cos(b) + y * sin(b) >= 0: low = a
            else: high = a
        turns[i] = low
    body = rect(24, 268, 752, 22, 11, SLATE)
    for i, a in enumerate(turns):
        x = 34 + gap * i
        block = rect(x, 268 - h, w, h, 7, RED if i == 0 else WHITE, NAVY, 0) + rect(x + w - 9, 268 - h + 3, 9, h - 6, 4, "#000", fill_opacity=.18) + line(x + 6, 268 - h / 2, x + w - 6, 268 - h / 2, NAVY if i else WHITE, 6)
        body += group(block, turn=a * 180 / pi, about=(x + w, 268))
    return svg(800, 320, back_plate(body, 10))


@graphic("iceberg", "Góra lodowa", "nature", "once", length=2, tags="góra lodowa ukryte pod powierzchnią głębiej wierzchołek", ways=("Odsłania się", "Chowa się"), scale=.3, x=.24)
def iceberg(t):
    p, level = inout(seg(t, .1, .82)), 186
    tip = "M178 200L206 132 232 116 258 50 296 92 318 142 350 200Z"
    mass = "M110 186H414L456 262 432 352 366 414 330 502 268 548 216 486 142 432 104 344 60 270Z"
    water = f"M24 {level}H476V540Q476 576 440 576H60Q24 576 24 540Z"
    body = path(water, "#4E86D6", fill_opacity=.62) + path(mass, "#CFE3FA") + path("M414 186L456 262 432 352 366 414 330 502 268 548 300 400 260 300 330 186Z", "#94B9E8") + path("M110 186L190 280 142 432 104 344 60 270Z", "#B4D0F3")
    edge = lerp(level, 600, p)
    if p < 1: body += clip(path(water, "#000"), path(f"M0 {edge}Q63 {edge - 14} 125 {edge}T250 {edge}T375 {edge}T500 {edge}V640H0Z", "#2B5CA8"))
    body += clip(rect(0, 0, 500, level, 0, "#000"), back_plate(path(tip, WHITE), 10)) + path(tip, WHITE) + path("M258 50L296 92 318 142 350 200H270L284 140Z", "#C3D8F2") + path("M178 200L206 132 232 116 222 200Z", "#E4EEFA") + rect(24, level - 4, 452, 14, 7, "#DDEBFF")
    return svg(500, 600, body)


@graphic("growth_stairs", "Schodki w górę", "people", "once", length=2.4, tags="schody rozwój krok po kroku cel awans", ways=("W górę", "W dół"), scale=.32, x=.2)
def growth_stairs(t):
    p = seg(t, .03, .9) * 5
    where = lambda n: (42 + 100 * n, 456 - 62 * min(n, 5)) if n else (42, 456)
    k = min(int(p), 4); f = p - k
    def foot(a, b):
        (x1, y1), (x2, y2) = where(k), where(k + 1)
        u = seg(f, a, b)
        return lerp(x1, x2, inout(u)), lerp(y1, y2, out(u)) - 20 * sin(pi * u)
    one, two = foot(0, .55), foot(.45, 1)
    if k % 2: one, two = two, one
    one, two = (one[0] - 9, one[1]), (two[0] + 13, two[1])
    hip = ((one[0] + two[0]) / 2, lerp(max(one[1], two[1]), (one[1] + two[1]) / 2, .6) - 74)
    body = "".join(path(f"M{92 + 100 * i} 476V{406 - 62 * i}q0 -12 12 -12H{(192 + 100 * i) if i < 4 else 676}V476Z", mix("#8CA9DA", "#3D5A92", i / 4)) + rect(92 + 100 * i, 394 - 62 * i, 100 if i < 4 else 184, 14, 6, WHITE, fill_opacity=.55) for i in range(5))
    wind = 7 * sin(2 * pi * 2 * t)
    body += path(f"M606 -20C632 {-28 + wind:.1f} 654 {-6 - wind:.1f} 688 -14V42C654 {50 - wind:.1f} 632 {28 + wind:.1f} 606 36Z", RED) + rect(596, -34, 14, 182, 7, SILVER)
    arms = 26 * sin(pi * p)
    x, y = hip
    def leg(end, color): return path(open_line([hip, joint(hip, (end[0], end[1] - 8), 40, 40, -1), (end[0], end[1] - 8), (end[0] + 11, end[1] - 8)]), None, color, 17)
    man = leg(two, "#26324A") + line(x, y - 56, x - arms, y - 12, AMBER, 15) + leg(one, NAVY) + path(open_line([(x, y - 4), (x + 3, y - 52)]), None, YELLOW, 34) + circle(x + 8, y - 98, 25, SKIN) + path(f"M{x - 18:.1f} {y - 94:.1f}C{x - 24:.1f} {y - 134:.1f} {x + 26:.1f} {y - 136:.1f} {x + 32:.1f} {y - 108:.1f}C{x + 14:.1f} {y - 106:.1f} {x + 2:.1f} {y - 108:.1f} {x - 2:.1f} {y - 92:.1f}Z", HAIR) + line(x + 3, y - 56, x + 3 + arms, y - 14, AMBER, 15)
    return svg(714, 560, group(body + man, 0, 70, about=(357, 480), scale=.97))


@graphic("target_hit", "Trafiony cel", "objects", "once", tags="cel trafić tarcza skupienie precyzja", scale=.25, x=.3)
def target_hit(t):
    fly, q = seg(t, .08, .42), seg(t, .42, .85)
    shake = 7 * sin(q * 6 * pi) * (1 - q) ** 2 if 0 < q < 1 else 0
    body = line(172, 380, 120, 474, WOOD_DARK, 24) + line(308, 380, 360, 474, WOOD_DARK, 24) + line(240, 50, 240, 30, WOOD_DARK, 24)
    for r, c in ((186, RED), (148, WHITE), (110, RED), (72, WHITE), (36, YELLOW)): body += circle(240, 236, r, c)
    body += path("M328 72A186 186 0 0 1 240 422A236 236 0 0 0 328 72Z", "#000", fill_opacity=.1)
    dart = rect(0, -5, 74, 10, 4, SILVER) + rect(56, -15, 84, 30, 12, NAVY) + rect(80, -15, 12, 30, 0, YELLOW) + path("M138 -6L170 -40H226L204 0 226 40H170L138 6Z", BLUE) + path("M138 0H206", None, WHITE, 8)
    if t > .08:
        far = 1 - inout(fly) if fly < 1 else 0
        body += group(dart, 240 + 62 * far, 236 - 45 * far, turn=-36 + shake, scale=1 + .1 * far, opacity=min(1, 4 * fly))
    if 0 < q < .6: body += circle(240, 236, 20 + 60 * q, None, WHITE, 8 * (1 - q / .6), opacity=f"{1 - q / .6:.2f}")
    return svg(500, 500, group(body, -34, 2))


# MARK: Science

@graphic("chemistry_flask", "Kolba z bąbelkami", "objects", "loop", tags="chemia kolba doświadczenie reakcja laboratorium", scale=.23, x=.32)
def chemistry_flask(t):
    outer = "M204 160H296V256L406 424Q428 474 376 474H124Q72 474 94 424L204 256Z"
    inner = "M218 160H282V262L392 430Q404 458 374 458H126Q96 458 108 430L218 262Z"
    y = 336
    liquid = f"M60 {y}Q{155} {y + 12 * wave(t):.1f} 250 {y}T440 {y}V480H60Z"
    body = path(outer, "#DCE8F5", fill_opacity=.55) + clip(path(inner, "#000"), path(liquid, "#36B37E") + path(f"M250 {y}Q345 {y - 12 * wave(t):.1f} 440 {y}V480H330Q360 420 250 {y}Z", "#000", fill_opacity=.12)
        + "".join(circle(x + 9 * sin(2 * pi * (p * 1 + s)), lerp(462, y + 14, p), r * min(1, 5 * p, 12 * (1 - p)), "#C9F2DE") for x, s, r in ((170, .1, 13), (222, .55, 18), (268, .3, 11), (310, .8, 16), (346, .45, 11)) for p in [(t + s) % 1]))
    body += path(outer, None, WHITE, 14) + rect(188, 140, 124, 28, 14, WHITE) + shine("M206 292L142 392", 13, .75)
    steam = ""
    for i in range(2):
        p = (t + i / 2) % 1
        a, s = 118 - 70 * p, 1 if i else -1
        steam += path(f"M250 {a + 22}C{250 + 34 * s} {a + 6} {250 - 34 * s} {a - 14} {250 + 10 * s} {a - 34}", None, WHITE, 15, opacity=f"{sin(pi * p):.2f}")
    return svg(500, 500, back_plate(body + steam, 12))


@graphic("atom_model", "Atom", "objects", "loop", rest=.08, tags="atom fizyka elektron nauka cząstka", scale=.24, x=.3, y=-.12)
def atom_model(t):
    rings = dots = ""
    for i, color in enumerate((YELLOW, YELLOW, YELLOW)):
        turn = 60 * i + 90
        rings += group(ellipse(250, 250, 212, 78, None, SKY, 14), turn=turn, about=(250, 250))
        a, c = 2 * pi * (t + i / 3 + .12), turn * pi / 180
        x, y = 212 * cos(a), 78 * sin(a)
        dots += circle(250 + x * cos(c) - y * sin(c), 250 + x * sin(c) + y * cos(c), 24, color, NAVY, 8)
    core = "".join(circle(250 + x, 250 + y, 26, c, "#2C3A55", 5) for x, y, c in ((-26, -22, BLUE), (24, -26, RED), (34, 14, BLUE), (-34, 14, RED), (2, 36, BLUE), (0, 0, RED)))
    return svg(500, 500, back_plate(rings, 10) + core + dots)


@graphic("dna_helix", "Spirala DNA", "objects", "loop", length=2.4, tags="dna geny biologia dziedziczenie spirala", scale=.32, x=.32)
def dna_helix(t):
    pieces, turn = [], 2 * pi * t
    angle = lambda y: 2 * pi * (y - 40) / 360 + turn
    for i in range(12):
        y = 58 + i * 44
        a = angle(y)
        x = 104 * sin(a)
        left, right = ((RED, YELLOW), (GREENISH, SKY))[i % 2]
        pieces.append((-.01, butt(line(200 + x, y, 200, y, left, 16)) + butt(line(200, y, 200 - x, y, right, 16))))
    for side, color, dark in ((0, "#6E95DC", "#3D5A92"), (pi, WHITE, "#A3AFC0")):
        for i in range(65):
            y = 34 + i * 8.1
            a, b = angle(y) + side, angle(y + 8.4) + side
            z = cos((a + b) / 2)
            pieces.append((z, line(200 + 104 * sin(a), y, 200 + 104 * sin(b), y + 8.4, mix(dark, color, (z + 1) / 2 * 1.3), 26 + 5 * z)))
    return svg(400, 600, back_plate("".join(p for _, p in sorted(pieces, key=lambda q: q[0])), 10))


GREENISH = "#36B37E"


@graphic("horseshoe_magnet", "Magnes", "objects", "once", tags="magnes przyciąga uwaga siła fizyka", ways=("Przyciąga", "Puszcza"), scale=.24, x=.3)
def horseshoe_magnet(t):
    noise, body = random.Random(7), ""
    u = "M130 296V176A120 120 0 0 1 370 176V296"
    body += butt(path(u, None, RED, 92)) + butt(path("M396 296V176A146 146 0 0 0 330 54", None, "#000", 38, stroke_opacity=.16)) + shine("M108 236V176A142 142 0 0 1 170 60", 14, .5)
    body += "".join(rect(x, 262, 92, 62, 4, SILVER) + rect(x + 60, 262, 32, 62, 4, "#000", fill_opacity=.14) for x in (84, 324))
    bits = ""
    for i in range(46):
        side = i % 2
        cx, u_ = (130, 370)[side], noise.uniform(-1, 1)
        layer = noise.random()
        fx, fy = cx + u_ * (52 + 10 * layer), 336 + layer * 50 * (1 - .4 * abs(u_))
        fan = 50 * u_ * (.4 + layer) + noise.uniform(-14, 14)
        gx, gy, lay = 250 + noise.uniform(-190, 190), 462 - noise.random() * 14, noise.uniform(70, 110)
        start = .06 + .3 * abs(gx - cx) / 300 + noise.uniform(0, .12)
        p = seg(t, start, start + .2) ** 2
        bits += group(rect(-5, -14, 10, 28, 5, ("#8793A6", "#6A778C", "#A4AFBF")[i % 3]), lerp(gx, fx, p), lerp(gy, fy, p), lerp(lay, -fan, p))
    return svg(500, 500, group(bits + body, 0, 14))


LANDS = [
    [(-17, 15), (-10, 30), (-6, 35), (10, 37), (20, 32), (32, 31), (37, 20), (43, 12), (51, 11), (40, -5), (40, -16), (33, -26), (20, -35), (12, -18), (9, 4), (-8, 5)],
    [(-9, 37), (-9, 43), (-1, 44), (-4, 48), (5, 53), (10, 57), (5, 60), (15, 69), (28, 71), (60, 69), (75, 73), (105, 78), (140, 73), (179, 68), (170, 60), (157, 52), (150, 60), (136, 54), (140, 48), (128, 36), (122, 40), (122, 30), (110, 20), (106, 9), (103, 2), (98, 16), (90, 22), (79, 8), (72, 20), (58, 25), (59, 21), (44, 12), (35, 28), (36, 36), (27, 37), (22, 37), (13, 44), (0, 39)],
    [(-168, 66), (-125, 70), (-95, 72), (-82, 68), (-94, 60), (-80, 52), (-78, 62), (-64, 58), (-56, 52), (-70, 43), (-81, 31), (-81, 26), (-90, 30), (-97, 26), (-95, 18), (-87, 21), (-83, 10), (-78, 8), (-95, 15), (-106, 22), (-117, 32), (-124, 42), (-130, 54), (-150, 60), (-165, 55)],
    [(-78, 8), (-62, 10), (-50, 1), (-35, -6), (-39, -18), (-48, -27), (-58, -38), (-66, -47), (-70, -54), (-75, -48), (-71, -20), (-80, -5)],
    [(114, -22), (130, -12), (137, -14), (142, -11), (153, -27), (148, -38), (138, -35), (129, -32), (115, -34)],
    [(-73, 78), (-30, 83), (-20, 72), (-42, 60), (-53, 68)],
    [(110, 0), (118, 6), (117, -4)], [(131, -1), (150, -6), (147, -9), (138, -7)], [(44, -16), (50, -15), (47, -25), (44, -24)], [(-5, 50), (1, 52), (-3, 58), (-6, 57)], [(131, 32), (141, 36), (142, 43), (138, 37)],
    [(a, -73 + 4 * sin(a / 20)) for a in range(-180, 180, 20)]]


@graphic("desk_globe", "Globus", "objects", "loop", length=3, rest=.0, tags="globus świat geografia ziemia kraje", scale=.24, x=.3)
def desk_globe(t):
    x0, y0, r, spin = 250, 214, 156, 360 * t + 5
    lands = ""
    for land in LANDS:
        spots, seen = [], False
        for (a, b), (c, d) in zip(land, land[1:] + land[:1]):
            if c - a < -180: c += 360
            for k in range(5):
                lon, lat = (lerp(a, c, k / 5) + spin) * pi / 180, lerp(b, d, k / 5) * pi / 180
                x, y, z = cos(lat) * sin(lon), -sin(lat), cos(lat) * cos(lon)
                if z < 0:
                    n = math.hypot(x, y) or 1
                    x, y = x / n, y / n
                else: seen = True
                spots.append((r * x, r * y))
        if seen: lands += poly(spots, YELLOW if land is not LANDS[-1] else WHITE, YELLOW if land is not LANDS[-1] else WHITE, 5)
    ball = circle(0, 0, r, BLUE) + clip(circle(0, 0, r, "#000"), lands)
    body = path("M160 452Q250 424 340 452L352 476H148Z", WOOD) + rect(132, 456, 236, 22, 11, WOOD_DARK) + rect(236, 396, 28, 48, 6, AMBER)
    body += path(arc(x0, y0, 184, 23, 203), None, AMBER, 20) + group(ball, x0, y0, turn=23)
    body += clip(circle(x0, y0, r, "#000"), path(f"M{x0 + 60} {y0 - 160}A170 170 0 0 1 {x0 - 60} {y0 + 164}H{x0 + 170}V{y0 - 160}Z", "#000", fill_opacity=.14)) + shine(arc(x0, y0, 128, -68, -28), 16, .5)
    return svg(500, 500, body + "".join(circle(*at(x0, y0, 172, a), 15, WOOD_DARK) for a in (23, 203)))


@graphic("pencil_writing", "Ołówek pisze", "objects", "once", length=2, tags="ołówek pisać notatka szkic zapisz", ways=("Pisze", "Cofa się"), scale=.38, y=.15)
def pencil_writing(t):
    points = []
    for i in range(401):
        u = i / 400
        a, high = 2 * pi * 7 * u, (1.0, .55, .55, 1.25, .5, .8, .5, .4)[min(7, int(7 * u + .25))]
        points.append((60 + 500 * u + 24 * sin(a), 372 - 38 * high * (1 - cos(a)) + 6 * sin(9 * u)))
    p = seg(t, .03, .9)
    p = p + .012 * sin(2 * pi * 4 * p)
    n = max(1, round(clamp(p) * 400))
    x, y = points[n]
    body = (back_plate(path(open_line(points[:n + 1]), None, WHITE, 14), 12) if n > 1 else "")
    pencil = poly([(0, 0), (-25, -62), (25, -62)], "#F3D3A6") + poly([(0, 0), (-9, -23), (9, -23)], "#3A4152") + path("M-25 -58Q-17 -72 -8 -60Q0 -72 8 -60Q17 -72 25 -58V-260H-25Z", YELLOW) + rect(-25, -260, 16, 196, 0, "#FFFFFF", fill_opacity=.45) + rect(9, -260, 16, 196, 0, "#000", fill_opacity=.18) + rect(-27, -292, 54, 36, 5, SILVER) + rect(-27, -280, 54, 9, 0, "#8C98AA") + path("M-25 -292V-316Q-25 -330 -11 -330H11Q25 -330 25 -316V-292Z", "#F0817A")
    return svg(780, 420, body + group(pencil, x, y, turn=32))


@graphic("paper_pile", "Rosnący stos pracy", "paper", "once", length=2, tags="stos za dużo praca papiery zaległości", ways=("Rośnie", "Maleje"), scale=.25, x=.3)
def paper_pile(t):
    noise, body, count = random.Random(3), "", 13
    lean = 7 * back(seg(t, .62, .86), 1.7) if t > .62 else 0
    for i in range(count):
        p = seg(t, .0 + .052 * i, .14 + .052 * i)
        dx, turn = noise.uniform(-14, 14), noise.uniform(-1.1, 1.1)
        color = (WHITE, "#E4E9F0", WHITE, YELLOW, "#E4E9F0", WHITE, "#8FB0E4")[i % 7]
        if p <= 0: continue
        y = 388 - 25 * i
        k = (i / count) ** 1.4 * lean
        sheet = rect(110, y, 280, 24, 5, color) + rect(110, y + 16, 280, 8, 4, "#000", fill_opacity=.2)
        if i % 4 == 1: sheet += rect(326, y - 3, 40, 26, 5, RED)
        body += group(sheet, dx + 9 * k, -110 * (1 - p) ** 2 * (i < 12) - 60 * (1 - p) ** 2 * (i >= 12), turn + k + 14 * (1 - p) * (-1) ** i, (250, y), opacity=min(1, 4 * p))
    tray = path("M66 396V446Q66 474 94 474H406Q434 474 434 446V396", None, SLATE, 22) + rect(66, 430, 368, 46, 18, SLATE) + rect(210, 440, 80, 22, 8, WHITE)
    return svg(500, 500, (back_plate(body, 10) if body else "") + tray)


# MARK: Labels

@graphic("definition_card", "Karta definicji", "labels", tags="definicja pojęcie co to jest karta wyjaśnienie", scale=.62, animation=FADE)
def definition_card(t):
    lines = "".join(rect(76, 236 + 62 * i, w, 10, 5, "#D5DCE6") for i, w in enumerate((648, 648, 648, 420)))
    top = "M36 164V72Q36 40 68 40H732Q764 40 764 72V164Z"
    return svg(800, 500, shade(rect(36, 40, 728, 412, 32, WHITE)) + path(top, YELLOW) + rect(36, 158, 728, 10, 0, AMBER) + lines + path("M676 40H724V126L700 104 676 126Z", RED))


@graphic("source_tag", "Podpis źródła", "labels", tags="źródło przypis badanie autor książka", scale=.6, y=.32, animation=FADE)
def source_tag(t):
    book = path("M100 70C76 52 50 52 34 58V136C52 130 78 132 100 148Z", YELLOW) + path("M100 70C124 52 150 52 166 58V136C148 130 122 132 100 148Z", WHITE) + path("M118 84Q134 76 150 77M118 106Q134 98 150 99", None, "#8A97AA", 8) + path("M50 77Q66 76 82 84M50 99Q66 98 82 106", None, "#A87C00", 8)
    return svg(1000, 200, rect(24, 28, 952, 144, 28, "#27334C") + path("M24 56Q24 28 52 28H200V172H52Q24 172 24 144Z", NAVY) + group(book, 12, -3) + rect(236, 128, 690, 10, 5, "#8A97AA"))


# MARK: More

def star(x, y, r, fill=YELLOW): return path(f"M{x} {y - r}Q{x + r * .12:.1f} {y - r * .12:.1f} {x + r} {y}Q{x + r * .12:.1f} {y + r * .12:.1f} {x} {y + r}Q{x - r * .12:.1f} {y + r * .12:.1f} {x - r} {y}Q{x - r * .12:.1f} {y - r * .12:.1f} {x} {y - r}Z", fill) if r > .5 else ""


@graphic("microscope_sample", "Mikroskop z próbką", "objects", "once", length=1.4, tags="mikroskop próbka komórka biologia badanie laboratorium", scale=.26, x=.3)
def microscope_sample(t):
    slide, focus, lit = out(seg(t, 0, .26)), inout(seg(t, .24, .5)), seg(t, .2, .34)
    drop = 16 * focus
    body = path("M40 446Q40 412 74 412H306Q340 412 340 446V474H40Z", NAVY) + rect(40, 456, 300, 18, 4, "#000", fill_opacity=.22) + shine("M70 428H150", 8, .35)
    body += path("M288 424V262Q288 158 196 158", None, SLATE, 58) + path("M307 424V262Q307 146 210 138", None, "#000", 20, stroke_opacity=.16) + shine("M271 400V268Q271 196 226 180", 8, .4)
    if lit: body += poly([(144, 400), (196, 400), (186, 330), (154, 330)], YELLOW, fill_opacity=.75 * lit)
    body += path("M130 412L142 390H198L210 412Z", SILVER) + rect(150, 386, 40, 10, 4, mix(SLATE, "#FFF3B0", lit))
    # the tube with its lenses comes down to the sample
    lens = group(rect(-13, 0, 26, 40, 5, SILVER) + rect(-13, 22, 26, 9, 0, RED), 142, 206, 38) + rect(153, 206, 34, 52, 6, SILVER) + rect(172, 206, 15, 52, 5, "#000", fill_opacity=.16) + rect(153, 230, 34, 10, 0, YELLOW) + rect(160, 256, 20, 14, 4, SLATE)
    tube = lens + rect(124, 186, 92, 26, 10, NAVY) + rect(112, 112, 122, 80, 22, WHITE) + path("M186 112H212Q234 112 234 134V170Q234 192 212 192H186Z", "#000", fill_opacity=.12)
    tube += group(rect(-23, -96, 46, 104, 8, WHITE) + rect(6, -96, 17, 104, 6, "#000", fill_opacity=.12) + rect(-29, -120, 58, 34, 9, NAVY) + rect(-23, -72, 46, 11, 0, YELLOW), 142, 126, -40)
    body += group(tube, 0, drop)
    body += rect(70, 318, 216, 22, 8, NAVY) + rect(70, 318, 216, 7, 3, "#FFFFFF", fill_opacity=.25)
    body += group(rect(104, 304, 132, 14, 4, "#CFE3FA", SKY, 3) + rect(150, 302, 40, 12, 6, "#E0567A"), -64 * (1 - slide), 0, opacity=min(1, 5 * t + .2)) + rect(212, 298, 40, 20, 6, SILVER)
    body += circle(288, 356, 31, YELLOW) + path(arc(288, 356, 25, 60, 200), None, AMBER, 11) + group(line(288, 336, 288, 347, NAVY, 8), turn=150 * focus, about=(288, 356)) + circle(288, 356, 9, NAVY)
    # what the eye sees: one cell becomes two
    p, split = back(seg(t, .4, .62), 1.3) if t > .4 else 0, inout(seg(t, .62, .95))
    if p > .01:
        d = 40 * split
        cells = "".join(ellipse(s * d, 0, 46 - 10 * split, 48 - 8 * split, "#F08AA6", "#C2436B", 7) for s in (-1, 1)) + (rect(-d, -40 + 10 * split, 2 * d, 80 - 20 * split, 10, "#F08AA6") if split < .75 else "")
        cells += "".join(circle(s * d, 0, 17 - 3 * split, "#8E2A50") + circle(s * d - 5, -5, 4, "#FFFFFF", fill_opacity=.6) for s in (-1, 1))
        view = circle(0, 0, 88, "#FDEAF0") + circle(-52, 58, 26, "#F9C9D7") + circle(62, -56, 20, "#F9C9D7") + circle(54, 66, 14, "#F9C9D7") + group(cells, turn=-24)
        body += "".join(circle(x, y, r * min(1, p), WHITE, NAVY, 5) for x, y, r in ((306, 262, 9), (330, 232, 13))) + group(clip(circle(0, 0, 88, "#000"), view) + circle(0, 0, 88, None, NAVY, 14) + circle(0, 0, 80, None, WHITE, 5), 388, 128, scale=p)
    return svg(500, 500, back_plate(body, 8, .25))


@graphic("telescope_planet", "Teleskop i planeta", "nature", "once", length=1.4, tags="teleskop planeta kosmos astronomia gwiazdy niebo", ways=("Śledzi w górę", "Śledzi w dół"), scale=.32, x=.24)
def telescope_planet(t):
    p = inout(seg(t, .06, .8))
    turn, (px, py) = -lerp(2, 38, p), (212, 316)
    x, y = px + 330 * cos(turn * pi / 180), py + 330 * sin(turn * pi / 180)
    sky = "".join(star(a, b, r * (1 + .28 * wave(t, n, a))) for a, b, r, n in ((70, 110, 19, 2), (212, 62, 24, 1), (394, 40, 15, 2), (590, 262, 17, 1), (612, 32, 14, 2)))
    ring = lambda a, b: butt(path(f"M{-104 * a} 0A104 30 0 0 {b} {104 * a} 0", None, "#F0C987", 17)) + butt(path(f"M{-88 * a} 0A88 22 0 0 {b} {88 * a} 0", None, "#B98545", 7))
    ball = circle(0, 0, 62, "#E98A4B") + clip(circle(0, 0, 62, "#000"), path("M-70 -34Q0 -14 70 -34V-14Q0 6 -70 -14ZM-70 16Q0 36 70 16V28Q0 48 -70 28Z", "#F7C48C") + path("M20 -70Q46 10 -30 70H70V-70Z", "#000", fill_opacity=.17)) + shine(arc(0, 0, 46, -70, -30), 10, .6)
    planet = group(ring(1, 1) + ball + ring(1, 0), x, y, -16, scale=lerp(.8, 1, p))
    legs = "".join(line(px, py + 26, a, 484, c, 19) for a, c in ((214, WOOD_DARK), (112, WOOD), (316, WOOD))) + line(160, 412, 266, 412, WOOD_DARK, 9) + "".join(rect(a - 15, 478, 30, 15, 6, NAVY) for a in (112, 214, 316))
    tube = rect(-128, -18, 66, 36, 6, SILVER) + rect(-150, -25, 32, 50, 8, NAVY) + rect(-74, -31, 128, 62, 8, BLUE) + rect(44, -40, 112, 80, 10, "#7C9BD2") + rect(146, -47, 26, 94, 8, NAVY) + ellipse(172, 0, 8, 38, "#CFE3FA") + rect(36, -42, 18, 84, 5, YELLOW) + rect(-82, -34, 16, 68, 5, YELLOW)
    tube += rect(-74, 8, 110, 23, 4, "#000", fill_opacity=.18) + rect(54, 12, 92, 28, 4, "#000", fill_opacity=.16) + shine("M-56 -18H22M64 -26H132", 8, .5) + rect(-42, -58, 84, 17, 7, NAVY) + rect(-30, -44, 10, 16, 0, SLATE) + rect(20, -44, 10, 16, 0, SLATE)
    return svg(640, 510, sky + planet + back_plate(legs + rect(px - 24, py - 6, 48, 52, 10, NAVY) + group(tube, px, py, turn) + circle(px, py + 4, 17, YELLOW) + circle(px, py + 4, 7, NAVY), 8, .25))


def apple(x, y, turn=0.0, scale=1.0):
    d = "M0 -30C-14 -46 -54 -42 -51 2C-49 40 -22 56 0 46C22 56 49 40 51 2C54 -42 14 -46 0 -30Z"
    return group(path("M14 -54C24 -82 52 -80 62 -74C56 -50 34 -42 14 -54Z", "#2E9E6B") + path(d, RED) + clip(path(d, "#000"), path("M24 -60C44 0 20 40 -30 60H70V-60Z", "#000", fill_opacity=.16)) + ellipse(0, -31, 15, 6, "#A9201A") + path("M0 -30Q-2 -50 8 -62", None, WOOD_DARK, 9) + path("M-34 6Q-36 -18 -20 -25", None, "#FFFFFF", 10, stroke_opacity=.6), x, y, turn, scale=scale)


@graphic("falling_apple", "Spadające jabłko", "nature", "once", length=1.4, rest=.36, tags="jabłko spada grawitacja drzewo fizyka odkrycie", ways=("Spada", "Wraca na drzewo"), scale=.28, x=.28)
def falling_apple(t):
    f, top, floor = seg(t, .12, .44), 214, 424
    y, x = lerp(top, floor, f * f), 352.0
    for a, b, h in ((.44, .66, 62), (.66, .8, 18)):
        if a < t < b: y = floor - h * 4 * seg(t, a, b) * (1 - seg(t, a, b))
    roll = out(seg(t, .44, 1))
    x += 30 * roll
    shake = 5 * wave(t, 12) * (t < .12)
    leaves = lambda color, spots: "".join(circle(a, b, r, color) for a, b, r in spots)
    tree = path("M120 470Q140 420 134 330L120 200H188L184 330Q182 420 214 470Z", WOOD) + dim("M160 200H188L184 330Q182 420 214 470H176Q156 380 160 200Z") + path("M172 268Q240 252 346 176", None, WOOD, 24) + path("M146 258Q122 238 96 206", None, WOOD, 20)
    crown = leaves("#2B8C61", ((92, 172, 62), (176, 190, 58), (270, 182, 52), (346, 150, 54), (232, 96, 74))) + leaves(GREENISH, ((86, 142, 58), (150, 86, 62), (242, 76, 56), (320, 116, 56), (180, 146, 60), (256, 142, 48))) + leaves("#6BCF9F", ((126, 76, 26), (222, 60, 24), (74, 130, 20), (318, 96, 18)))
    crown = group(crown, turn=1.6 * wave(t, 3) * (1 - seg(t, .1, .5)), about=(160, 300))
    grass = path("M28 474Q30 452 60 456Q90 436 130 454Q190 440 250 456Q320 442 380 456Q430 444 466 460Q476 474 460 480H40Q28 480 28 474Z", GREENISH) + path("M40 480Q250 460 466 470Q472 480 460 480Z", "#2B8C61")
    fast = sin(pi * f) if t < .44 else 0
    trail = "".join(line(352 + d, y - 62 - h * .3, 352 + d, y - 62 - h * f, WHITE, 9, opacity=f"{fast:.2f}") for d, h in ((-32, 62), (0, 96), (32, 62))) if fast > .15 else ""
    return svg(500, 500, back_plate(tree + grass + trail, 8, .25) + (apple(x, y, shake + 42 * roll, .82) + crown if t < .16 else crown + apple(x, y, 42 * roll, .82)))


@graphic("book_stack", "Rosnący stos książek", "paper", "once", length=1.4, tags="książki stos czytanie biblioteka nauka lektura", ways=("Rośnie", "Maleje"), scale=.26, x=.3)
def book_stack(t):
    body = ""
    # height, width, shift, colour, turned with its pages to the front
    books = ((62, 372, 0, NAVY, 0), (50, 340, 12, RED, 1), (66, 352, -8, YELLOW, 0), (46, 300, 16, BLUE, 1), (58, 322, -10, "#2FA866", 0), (48, 278, 6, WHITE, 0), (52, 296, -4, RED, 0))
    base = 470
    for i, (h, w, dx, color, pages) in enumerate(books):
        a = .02 + .115 * i
        p = seg(t, a, a + .16)
        if p > 0:
            x, y, dark = 250 + dx - w / 2, base - h, mix(color, "#000000", .28)
            if pages: book = rect(x, y, w, h, 7, color) + rect(x + 14, y + 9, w - 14, h - 18, 3, "#F3EBDD") + "".join(line(x + 26, y + 9 + (h - 18) * k, x + w - 10, y + 9 + (h - 18) * k, "#CFC3AE", 3) for k in (.3, .55, .8)) + rect(x, y, 20, h, 7, dark)
            else:
                band = AMBER if color not in (YELLOW, WHITE) else NAVY
                book = rect(x, y, w, h, 12, color) + "".join(rect(x + k, y, 11, h, 0, band) for k in (34, 54, w - 64, w - 44)) + rect(x + 92, y + h / 2 - 7, w - 184, 14, 7, WHITE if band == AMBER else dark) + rect(x, y + h * .7, w, h * .3, 8, "#000", fill_opacity=.17) + rect(x + 10, y + 5, w - 20, 6, 3, "#FFFFFF", fill_opacity=.35)
            squash = 1 - .1 * sin(pi * seg(t, a + .13, a + .22))
            body += group(book, 0, -64 * (1 - p * p), (-1) ** i * 5 * (1 - p), (250 + dx, base), stretch=(1, squash), opacity=min(1, 4 * p))
        base -= h
    return svg(500, 500, (back_plate(body, 8, .28) if body else "") + rect(40, 470, 420, 16, 8, WOOD_DARK))


@graphic("graduation_cap", "Czapka absolwenta", "objects", "loop", rest=.42, tags="absolwent studia dyplom uczelnia koniec sukces", scale=.32, x=.3)
def graduation_cap(t):
    fly = seg(t, .12, .82)
    dip = 26 * sin(pi * seg(t, 0, .14)) + 22 * sin(pi * seg(t, .82, 1))      # the hand swings before the throw and gives way at the catch
    held = t < .12 or t > .82
    y, turn = 370 + dip if held else 370 - 4 * 262 * fly * (1 - fly), 360 * inout(fly)
    reach = 1 - (sin(pi * fly) if not held else 0)
    lag = 0 if held else 60 * sin(2 * pi * fly)
    tassel = group(path("M0 0Q6 30 2 62", None, YELLOW, 8) + rect(-9, 56, 22, 15, 5, AMBER) + path("M-9 70H13L18 112Q2 118 -14 112Z", YELLOW) + path("M-2 76L-4 110M7 76L9 110", None, AMBER, 4), -118, -34, lag)
    cap = path("M-78 -12V44Q0 84 78 44V-12Z", "#26324A") + path("M20 0V70Q54 62 78 44V-12Z", "#000", fill_opacity=.25) + path("M-78 30V44Q0 84 78 44V30Q0 70 -78 30Z", AMBER)
    cap += path("M0 -92L172 -32 0 28 -172 -32Z", NAVY, NAVY, 10) + path("M-172 -32L0 28 172 -32V-20L0 42 -172 -20Z", "#1D2A46", "#1D2A46", 8) + path("M-140 -34L0 -82 60 -61", None, "#7C95CB", 7) + path("M0 -34L-118 -34", None, YELLOW, 8) + ellipse(0, -34, 15, 8, AMBER)
    d = 1 - reach
    arm = path("M150 612L172 478H268L290 612Z", NAVY) + path("M236 478H268L290 612H244Z", "#000", fill_opacity=.2) + rect(160, 462, 120, 30, 12, YELLOW)
    fingers = "".join(line(a, 404, a + s * (8 + 16 * d), 404 - n * (.62 + .38 * d), SKIN, 23) for a, s, n in ((190, -.8, 58), (212, -.2, 70), (234, .3, 66), (254, .9, 50)))
    hand = path("M190 476V440Q172 414 180 386H264Q272 420 250 440V476Z", SKIN) + fingers + line(186, 426, 156 - 8 * d, 392 - 10 * d, SKIN, 25) + path("M196 422Q222 408 250 420", None, SKIN_DARK, 7) + path("M201 388V398M223 388V398M244 388V398", None, SKIN_DARK, 5)
    bits = ""
    for i in range(9):
        u = seg(t, .22 + .02 * (i % 3), .92)
        if 0 < u < 1: bits += group(rect(-8, -5, 16, 10, 2, (YELLOW, RED, SKY)[i % 3]), 220 + (i - 4) * 44 * out(min(1, 2 * u)), 300 - 230 * out(min(1, 2.2 * u)) * (.6 + .1 * (i * 5 % 4)) + 210 * u * u, 400 * u + 40 * i, opacity=min(1, 4 * (1 - u)))
    lower = group(arm + hand, 0, dip)
    return svg(440, 710, clip(rect(0, 0, 440, 702, 0, "#000"), group(bits + lower + back_plate(group(cap + tassel, 220, y - 24, turn, scale=.98), 8, .3), 0, 104)))


@graphic("calculator_count", "Kalkulator liczy", "numbers", "once", length=1.4, tags="kalkulator liczenie matematyka wynik działanie koszty", scale=.27, x=.32)
def calculator_count(t):
    keys = ("7", "8", "9", "÷", "4", "5", "6", "×", "1", "2", "3", "−", "0", ",", "=", "+")
    presses = {8: .08, 9: .22, 7: .36, 1: .5, 14: .66}
    shown = "0"
    for key, words in ((8, "1"), (9, "12"), (7, "12×"), (1, "12×8"), (14, "96")):
        if t >= presses[key]: shown = words
    body = rect(40, 24, 340, 536, 40, NAVY) + rect(40, 24, 340, 516, 40, "#4A6090") + shine("M74 46H250", 9, .3) + rect(68, 60, 284, 120, 18, "#1D2A46") + rect(76, 68, 268, 104, 12, "#D7EBC9") + rect(76, 68, 268, 14, 7, "#000", fill_opacity=.12)
    big = 1 + .12 * sin(pi * seg(t, .66, .86))
    body += group(label(328, 148, shown, 70, "#22351F", "end"), about=(328, 130), scale=big)
    for i, words in enumerate(keys):
        x, y, a = 68 + 73 * (i % 4), 208 + 82 * (i // 4), presses.get(i, 9)
        down = sin(pi * seg(t, a - .05, a + .11))
        color, ink = (RED, WHITE) if words == "=" else (YELLOW, NAVY) if i % 4 == 3 else (WHITE, NAVY)
        body += rect(x, y + 8, 65, 62, 14, mix(color, "#000000", .38)) + group(rect(x, y, 65, 62, 14, mix(color, YELLOW if color == WHITE else "#FFFFFF", .6 * down)) + rect(x + 9, y + 5, 47, 6, 3, "#FFFFFF", fill_opacity=.45) + label(x + 32.5, y + 46, words, 42, ink), 0, 8 * down)
    return svg(420, 584, body)


@graphic("task_board", "Tablica zadań", "paper", "once", length=1.4, tags="tablica zadania karteczki projekt postęp organizacja", ways=("Do przodu", "Wstecz"), scale=.42, x=.2)
def task_board(t):
    body = rect(24, 24, 712, 452, 28, WOOD) + rect(24, 456, 712, 20, 10, WOOD_DARK) + rect(46, 46, 668, 404, 14, WHITE)
    for i, color in enumerate((RED, YELLOW, GREENISH)): body += rect(62 + 216 * i, 62, 204, 372, 12, "#E3E9F1") + rect(62 + 216 * i, 62, 204, 42, 12, color) + rect(82 + 216 * i, 77, 100 - 16 * i, 12, 6, WHITE if i != 1 else NAVY) + circle(242 + 216 * i, 83, 8, WHITE if i != 1 else NAVY)
    spot = lambda column, row: (164 + 216 * column, 160 + 104 * row)
    # colour, from, to, start; a card that is moved lies on top
    cards = (("#FFE36B", (0, 0), (0, 0), 0), ("#F7A6A0", (1, 1), (1, 1), 0), ("#BFD4F5", (2, 0), (2, 0), 0), ("#A9E3C6", (1, 0), (2, 1), .04), ("#BFD4F5", (0, 1), (1, 0), .32), ("#FFE36B", (0, 2), (2, 2), .6))
    lying = lifted = ""
    for i, (color, a, b, start) in enumerate(cards):
        p = seg(t, start, start + .3) if a != b else 0
        (x1, y1), (x2, y2) = spot(*a), spot(*b)
        up = sin(pi * p)
        x, y = lerp(x1, x2, inout(p)), lerp(y1, y2, inout(p)) - 26 * up
        done = b[0] == 2 and (a == b or p >= 1)
        note = rect(-86, -44, 172, 88, 8, color) + path("M-86 24H86V36Q86 44 78 44H-78Q-86 44 -86 36Z", "#000", fill_opacity=.1) + rect(-68, -24, 104 - 14 * (i % 3), 11, 5, NAVY, fill_opacity=.75) + rect(-68, -2, 74 + 10 * (i % 2), 11, 5, NAVY, fill_opacity=.4)
        note += (path("M42 6L54 18 74 -8", None, "#1D8A5B", 11) if done else circle(58, 8, 13, (BLUE, RED, NAVY)[i % 3])) + circle(0, -42, 9, RED) + circle(-3, -45, 3, "#FFFFFF", fill_opacity=.7)
        piece_ = group(rect(-86, -40, 172, 92, 8, "#000", fill_opacity=.18), x + 10 * up, y + 26 * up) + group(note, x, y, (-1.5, 1.2, -1)[i % 3] + 6 * up, scale=1 + .1 * up)
        if 0 < p < 1: lifted += piece_
        else: lying += piece_
    return svg(760, 500, body + lying + lifted)


@graphic("week_planner", "Plan tygodnia", "time", "once", length=1.4, tags="tydzień plan rozkład zajęcia grafik terminarz", ways=("Zapełnia się", "Opróżnia się"), scale=.42, x=.2)
def week_planner(t):
    body = shade(rect(24, 40, 732, 436, 28, WHITE), 8, 6, .35) + path("M24 122V68Q24 40 52 40H728Q756 40 756 68V122Z", NAVY) + shine("M56 56H330", 7, .25) + "".join(circle(x, 62, 9, "#1D2A46") + rect(x - 7, 20, 14, 46, 7, SILVER) for x in (150, 390, 630))
    for i in range(7):
        x = 44 + 99 * i
        body += rect(x + 14, 88, 70, 16, 8, YELLOW if i < 5 else RED) + rect(x, 136, 96, 324, 10, "#E7ECF3" if i < 5 else "#F8DEDB") + "".join(rect(x, 136 + 81 * k, 96, 3, 0, WHITE) for k in (1, 2, 3))
    days = (((0, 1.4, BLUE), (1.6, 1, YELLOW)), ((.5, 1, RED), (1.8, 1.7, BLUE)), ((0, 1, YELLOW), (1.2, 1.4, GREENISH), (2.9, .9, BLUE)), ((.4, 1.8, BLUE), (2.6, 1, RED)), ((0, 1.2, GREENISH), (1.5, 1.2, YELLOW)), ((1, 1.8, SKY),), ((2, 1.4, GREENISH),))
    n = 0
    for i, day in enumerate(days):
        for a, h, color in day:
            p = seg(t, .03 + .055 * n, .2 + .055 * n)
            n += 1
            if p <= 0: continue
            x, y, high = 48 + 99 * i, 140 + 80 * a, 80 * h - 6
            block = rect(x, y, 88, high, 10, color) + rect(x, y, 10, high, 5, "#000", fill_opacity=.22) + rect(x + 20, y + 14, 52, 9, 4, NAVY if color in (YELLOW, SKY) else WHITE, fill_opacity=.9) + (rect(x + 20, y + 32, 34, 9, 4, NAVY if color in (YELLOW, SKY) else WHITE, fill_opacity=.55) if high > 60 else "")
            body += group(block, about=(x + 44, y + high / 2), scale=max(back(p, 1.7), .02), opacity=min(1, 5 * p))
    return svg(780, 510, body)


# MARK: More people

def side_head(hair=HAIR, skin=SKIN, long=False, talk=0.0, blink=False):
    """Head that looks right, its middle at 0 0; the neck starts at y = 50."""
    dark = mix(skin, "#7A3B1E", .28)
    body = path("M-38 -30C-66 10 -60 66 -44 88Q-20 98 -2 84L0 0Z", mix(hair, "#000000", .2)) if long else ""
    body += path("M-39 -4C-39 -38 39 -38 39 -2V4L49 20Q49 26 39 26V30C38 48 23 58 3 58C-21 58 -39 40 -39 14Z", skin) + path("M-38 20C-34 44 -18 58 3 58C16 58 28 54 34 44C10 48 -20 44 -38 20Z", dark, fill_opacity=.45)
    body += path("M-47 22C-61 -30 -39 -58 3 -58C35 -58 49 -40 45 -12C21 -8 -5 -12 -17 -20C-17 0 -25 8 -31 22Z", hair) + shine("M-30 -30Q-18 -46 6 -46", 7, .22) + ellipse(-22, 14, 9, 13, dark)
    return body + (line(17, 7, 29, 7, "#3A2A24", 5) if blink else circle(24, 6, 6, "#3A2A24")) + path("M15 -9Q24 -14 32 -8", None, hair, 6) + (ellipse(26, 37, 8, 2 + 7 * talk, "#8E3A2E") if talk > .08 else path("M18 36Q26 41 34 35", None, "#A4553C", 6))


def sitter(shirt, hand, hair=HAIR, skin=SKIN, long=False, nod=0.0, talk=0.0, blink=False, other=None, trousers=NAVY):
    """A person who sits on a chair and looks right; hips at 0 0, the seat at y = 22, the floor at y = 140."""
    dark = mix(shirt, "#000000", .2)
    def arm(end, color, width):
        elbow = joint((10, -116), end, 88, 88)
        return path(open_line([(10, -116), elbow, (lerp(elbow[0], end[0], .82), lerp(elbow[1], end[1], .82))]), None, color, width) + circle(*end, 15, skin) + path(open_line([(end[0] + 2, end[1] - 4), (end[0] + 17, end[1] + 3)]), None, skin, 13)
    chair = path("M-46 -108Q-56 -40 -40 24H52", None, SLATE, 17) + rect(-52, 16, 118, 18, 9, SLATE) + path("M8 34V104M-40 128L8 104 56 128", None, "#3C485B", 13) + "".join(circle(x, 130, 10, "#26324A") for x in (-40, 56))
    legs = path("M0 0H92L86 116", None, mix(trousers, "#000000", .3), 38) + path("M76 132H112", None, "#26324A", 20) + path("M0 0H104L112 116", None, trousers, 40) + path("M104 132H142", None, WOOD_DARK, 20)
    torso = rect(-6, -160, 36, 46, 10, mix(skin, "#7A3B1E", .28)) + path("M-34 18C-46 -60 -44 -132 -4 -140H26C48 -132 48 -70 34 18Z", shirt) + path("M-34 18C-46 -60 -44 -132 -4 -140C-22 -100 -20 -40 -8 18Z", "#000", fill_opacity=.15) + path("M-4 -142H30L18 -120Z", WHITE)
    return chair + (arm(other, dark, 28) if other else "") + legs + torso + group(side_head(hair, skin, long, talk, blink), 16, -202, nod, (0, 50)) + arm(hand, mix(shirt, "#FFFFFF", .1), 30)


@graphic("desk_work", "Osoba przy laptopie", "people", "loop", tags="praca biurko laptop komputer biuro pisze", scale=.34, x=.24, y=.08)
def desk_work(t):
    tap = lambda p: -9 * max(0, wave(t, 6, p)) * (.35 if .55 < t < .75 else 1)
    look = 4 * wave(t) + 2 * wave(t, 2)
    person = sitter(RED, (144 + 5 * wave(t, 2), -52 + tap(0)), nod=look * .8, blink=.6 < t < .67, other=(162 - 5 * wave(t, 2), -54 + tap(.5)))
    desk = rect(238, 292, 372, 22, 8, WOOD) + rect(238, 305, 372, 9, 4, WOOD_DARK) + rect(566, 314, 24, 158, 5, WOOD_DARK) + rect(462, 314, 112, 86, 8, WOOD) + rect(462, 314, 112, 10, 0, "#000", fill_opacity=.2) + line(462, 357, 574, 357, WOOD_DARK, 5) + circle(518, 341, 6, AMBER) + circle(518, 377, 6, AMBER)
    laptop = rect(312, 280, 122, 12, 6, SILVER) + rect(322, 276, 84, 6, 3, SLATE) + path("M426 284L464 166", None, SLATE, 15) + path("M421 276L456 168", None, "#DDF0FF", 6)
    mug = rect(486, 254, 38, 38, 7, YELLOW) + path("M524 262Q542 262 540 274Q538 284 524 282", None, YELLOW, 8) + rect(510, 254, 14, 38, 6, "#000", fill_opacity=.15)
    steam = "".join(path(f"M{x} {246 - 26 * p:.1f}q{7 * s} -9 0 -18t0 -18", None, WHITE, 7, opacity=f"{sin(pi * p):.2f}") for x, s, p in ((498, 1, t), (513, -1, (t + .5) % 1)))
    books = rect(548, 270, 56, 22, 4, BLUE) + rect(552, 252, 48, 18, 4, RED) + rect(548, 283, 56, 9, 4, "#000", fill_opacity=.18)
    return svg(560, 480, group(back_plate(desk + books + mug + steam + laptop + group(person, 180, 330), 8, .25), -84, -6))


def front_person(shirt, hair, skin=SKIN, long=False, look=0.0, nod=0.0, talk=0.0, blink=False, hand=None):
    """Seen from the front, from the edge of the table (y = 0) up; look -1…1 turns the face."""
    dark, d = mix(skin, "#7A3B1E", .28), 9 * look
    body = path("M-36 -170C-58 -120 -52 -74 -40 -66H40C52 -74 58 -120 36 -170Z", mix(hair, "#000000", .2)) if long else ""
    body += path("M-74 4C-78 -72 -60 -92 -20 -100H20C60 -92 78 -72 74 4Z", shirt) + path("M34 -97C62 -88 78 -70 74 4H40Q50 -50 34 -97Z", "#000", fill_opacity=.15) + path("M-17 -124H17V-98Q0 -80 -17 -98Z", dark) + path("M-26 -104L-14 -106Q0 -86 14 -106L26 -104Q0 -66 -26 -104Z", WHITE)
    face = "".join(ellipse(s * 37 - d * .4, -158, 8, 11, dark) for s in (-1, 1)) + path("M-36 -172C-36 -204 36 -204 36 -172V-150C36 -124 18 -110 0 -110C-18 -110 -36 -124 -36 -150Z", skin)
    face += "".join((line(s * 14 + d - 5, -160, s * 14 + d + 5, -160, "#3A2A24", 4) if blink else circle(s * 14 + d, -160, 5, "#3A2A24")) + path(f"M{s * 14 + d - 8} -173Q{s * 14 + d} -178 {s * 14 + d + 8} -173", None, hair, 5) for s in (-1, 1)) + path(f"M{d * 1.4:.1f} -156l{4 if look >= 0 else -4} 10h-4", None, dark, 5)
    face += ellipse(d, -129, 8, 2 + 6 * talk, "#8E3A2E") if talk > .08 else path(f"M{d - 9:.1f} -132Q{d:.1f} -125 {d + 9:.1f} -132", None, "#A4553C", 5)
    face += path("M-40 -158C-50 -206 -24 -220 4 -218C36 -218 50 -196 40 -158C36 -172 32 -180 24 -186C4 -178 -18 -178 -28 -188C-34 -180 -38 -172 -40 -158Z", hair) + shine("M-22 -206Q-8 -212 6 -209", 6, .22)
    sleeve = mix(shirt, "#FFFFFF", .1)
    arms = path("M-62 -62L-66 -10 -30 -6", None, sleeve, 25) + circle(-18, -7, 13, skin)
    if hand:
        elbow, hand = hand
        arms += path(open_line([(62, -62), elbow, (lerp(elbow[0], hand[0], .8), lerp(elbow[1], hand[1], .8))]), None, sleeve, 25) + circle(*hand, 13, skin) + "".join(line(hand[0], hand[1], hand[0] + a, hand[1] - b, skin, 8) for a, b in ((-9, 19), (1, 22), (10, 18), (-17, 5)))
    else: arms += path("M62 -62L66 -10 30 -6", None, sleeve, 25) + circle(18, -7, 13, skin)
    return body + group(face, turn=nod, about=(0, -112)) + arms


@graphic("team_table", "Zespół przy stole", "people", "loop", tags="zespół spotkanie narada stół praca grupa", scale=.46, x=.16, y=.08)
def team_table(t):
    turn = lambda a, b: inout(seg(t, a, a + .08)) * (1 - inout(seg(t, b - .08, b)))
    one, two = turn(.04, .46), turn(.52, .96)       # first the person in the middle speaks, then the one on the left
    say = lambda on, n: on * abs(wave(t, n))
    brown, black, grey = "#B97A50", "#2B2430", "#A9A6A2"
    nod = lambda p: 3 * wave(t, 2, p)
    left = sitter(YELLOW, (lerp(118, 132, two), lerp(-34, -84, two) + 10 * two * wave(t, 5)), black, brown, talk=say(two, 6), nod=nod(0), trousers="#3D4E6E")
    right = sitter(GREENISH, (120, -34), "#8A4A24", long=True, nod=nod(.4), blink=.3 < t < .36)
    look = -two
    back_row = group(front_person(BLUE, grey, look=lerp(1, -1, two) if one + two > .02 else 1, nod=nod(.2), blink=.7 < t < .75), 300, 306)
    back_row += group(front_person("#8C6BB8", HAIR, brown, look=-1, nod=nod(.7), blink=.42 < t < .48), 616, 306)
    back_row += group(front_person(RED, black, long=True, look=look * .9, nod=2 * wave(t, 4) * one, talk=say(one, 6), hand=((lerp(68, 86, one), lerp(-12, -24, one)), (lerp(30, 84 + 9 * wave(t, 5), one), lerp(-7, -92, one)))), 456, 306)
    top = path("M208 304H712L752 336Q754 356 736 356H184Q166 356 168 336Z", WOOD) + path("M168 336H752Q754 356 736 356H184Q166 356 168 336Z", WOOD_DARK) + shine("M222 314H420", 5, .3)
    legs = path("M424 356H496L488 450H432Z", WOOD_DARK) + rect(370, 446, 180, 20, 10, WOOD_DARK) + dim("M464 356H496L488 450H464Z")
    things = path("M330 322L342 308H400L396 322Z", WHITE) + path("M524 322L520 308H578L590 322Z", WHITE) + "".join(rect(x, 296, 24, 27, 5, c) + rect(x + 15, 296, 9, 27, 4, "#000", fill_opacity=.16) for x, c in ((262, WHITE), (640, YELLOW))) + path("M424 326L432 286Q433 282 438 282H484Q489 282 490 286L498 326Z", SLATE) + circle(461, 305, 6, SILVER)
    floor = group(left, 100, 326) + group(right, 820, 326, stretch=(-1, 1))
    return svg(920, 500, group(back_plate(back_row + legs + floor + top + things, 8, .25), 0, 14))


# MARK: More science

@graphic("test_tubes", "Probówki zmieniają kolor", "objects", "once", length=1.4, tags="probówki chemia reakcja kolor laboratorium eksperyment", ways=("Barwią się", "Odbarwiają się"), scale=.3, x=.28)
def test_tubes(t):
    colors, xs, y0 = (RED, YELLOW, "#2FB57A", "#8C5BD0"), (110, 220, 330, 440), 268
    tube = lambda x, k=0: f"M{x - 34 + k} 172V{388}A{34 - k} {34 - k} 0 0 0 {x + 34 - k} 388V172Z"
    body = rect(36, 196, 24, 290, 6, WOOD_DARK) + rect(490, 196, 24, 290, 6, WOOD_DARK) + rect(28, 354, 494, 26, 8, WOOD_DARK)
    drops, start = "", lambda i: .03 + .19 * i
    for i, (x, color) in enumerate(zip(xs, colors)):
        p = inout(seg(t, start(i) + .13, start(i) + .4))
        level = y0 - 6 * min(1, 3 * p) + 4 * sin(5 * pi * p) * (1 - p)
        body += path(tube(x), "#DCE8F5", fill_opacity=.6)
        fluid = rect(x - 40, level, 80, 170, 0, mix("#BBD6EE", color, .25 * p))
        if p > 0:
            edge = lerp(level, 432, min(1, 1.3 * p))
            fluid += path(f"M{x - 40} {level}H{x + 40}V{edge:.1f}Q{x + 20} {edge + 26:.1f} {x} {edge:.1f}T{x - 40} {edge:.1f}Z", color)
            fluid += "".join(circle(x + a, lerp(414, level + 10, (p * 1.2 + s) % 1), r * sin(pi * p), "#FFFFFF", fill_opacity=.6) for a, s, r in ((-14, .1, 6), (12, .5, 8), (2, .8, 5)))
        body += clip(path(tube(x, 7), "#000"), fluid + ellipse(x, level, 28, 6, "#FFFFFF", fill_opacity=.35) + rect(x + 10, 170, 30, 270, 0, "#000", fill_opacity=.1)) + path(tube(x), None, WHITE, 8) + rect(x - 42, 160, 84, 18, 9, WHITE) + shine(f"M{x - 18} 196V340", 8, .75)
        f = seg(t, start(i) + .05, start(i) + .14)
        if 0 < f < 1: drops += path("M0 -17Q12 2 9 9A10 10 0 0 1 -9 9Q-12 2 0 -17Z", color, transform=f"translate({x} {lerp(134, y0, f * f):.1f})")
    rack = rect(28, 214, 494, 32, 10, WOOD) + rect(28, 234, 494, 12, 6, WOOD_DARK) + rect(28, 458, 494, 32, 10, WOOD) + rect(28, 478, 494, 12, 6, WOOD_DARK) + shine("M48 223H210M48 467H210", 6, .3)
    k = min(3, max(0, int((t - .03) / .19)))
    x = lerp(xs[k], xs[min(3, k + 1)], inout(seg(t, start(k) + .1, start(k) + .19)))
    squeeze = sin(pi * seg(t, start(k), start(k) + .1)) if t < .95 else 0
    ink = mix(colors[k], colors[min(3, k + 1)], seg(t, start(k) + .1, start(k) + .19))
    dropper = path(f"M{x - 13} 62H{x + 13}V104L{x + 5} 130H{x - 5}L{x - 13} 104Z", "#DCE8F5") + path(f"M{x - 9} {78 + 8 * squeeze}H{x + 9}V103L{x + 3} 126H{x - 3}L{x - 9} 103Z", ink) + rect(x - 21, 52, 42, 14, 6, SLATE) + ellipse(x, 36, 19 - 5 * squeeze, 24, NAVY) + ellipse(x - 7, 30, 4, 9, "#FFFFFF", fill_opacity=.4)
    return svg(550, 510, back_plate(body + rack + drops + dropper, 8, .25))


@graphic("diploma_unroll", "Dyplom z pieczęcią", "paper", "once", length=1.4, tags="dyplom certyfikat pieczęć ukończenie nagroda świadectwo", ways=("Rozwija się", "Zwija się"), scale=.36, x=.24)
def diploma_unroll(t):
    p, cream, shadow = inout(seg(t, .12, .6)), "#F7EED8", "#D9C79F"
    half = lerp(3, 250, p)
    sheet = rect(320 - half, 72, 2 * half, 330, 0, cream)
    ink = rect(96, 96, 448, 282, 8, None, AMBER, 9) + rect(112, 112, 416, 250, 4, None, NAVY, 3) + rect(214, 138, 212, 30, 15, NAVY) + rect(252, 186, 136, 10, 5, AMBER) + "".join(rect(320 - w / 2, y, w, 11, 5, "#8F97A6") for y, w in ((218, 330), (244, 292), (270, 318)))
    ink += path("M400 330Q414 304 424 322T446 318Q458 306 466 322T492 320", None, BLUE, 6) + rect(392, 338, 112, 5, 2, NAVY) + path("M140 330Q154 304 164 322T186 318Q198 306 206 322T232 320", None, BLUE, 6) + rect(132, 338, 112, 5, 2, NAVY)
    ink += rect(320 - half, 72, 30, 330, 0, "#000", fill_opacity=.1) + rect(290 + half, 72, 30, 330, 0, "#000", fill_opacity=.1)
    body = clip(rect(320 - half, 60, 2 * half, 360, 0, "#000"), sheet + ink)
    for s in (-1, 1):
        x, r = 320 + s * half, lerp(27, 19, p)
        body += rect(x - r, 58, 2 * r, 358, 10, cream) + rect(x + r * .25, 62, r * .75, 350, 6, "#000", fill_opacity=.16) + rect(x - r * .6, 74, r * .4, 326, 4, "#FFFFFF", fill_opacity=.8) + ellipse(x, 60, r, 8, shadow) + ellipse(x, 60, r * .5, 4, "#A98F5E") + ellipse(x, 414, r, 8, shadow)
    tie = 1 - seg(t, .04, .16)
    if tie > 0: body += group(rect(268, 218, 104, 40, 8, RED) + rect(268, 244, 104, 14, 6, "#000", fill_opacity=.2) + path("M320 236C286 196 262 214 268 236C262 258 290 270 320 236C354 196 378 214 372 236C378 258 350 270 320 236Z", "#C42820") + circle(320, 237, 14, RED), about=(320, 238), scale=max(.72 * tie, .02), opacity=tie)
    q = seg(t, .62, .8)
    if q > 0:
        tails = back(seg(t, .72, .94), 1.4)
        ribbon = "".join(path(f"M{s * 6} 10L{s * 14 + 26 * s * tails:.1f} {20 + 88 * tails:.1f}L{s * 14 + 6 * s * tails:.1f} {12 + 72 * tails:.1f}L{s * 14 - 16 * s * tails:.1f} {24 + 94 * tails:.1f}L{-s * 14} 10Z", c) for s, c in ((-1, "#C42820"), (1, "#A9201A")))
        seal = "".join(circle(*at(0, 0, 44, 30 * i), 13, RED) for i in range(12)) + circle(0, 0, 46, RED) + circle(0, 0, 36, "#C42820") + circle(0, 0, 36, None, "#F0726A", 4) + path("M0 -24L7 -8 24 -7 11 4 15 21 0 12 -15 21 -11 4 -24 -7 -7 -8Z", YELLOW) + shine(arc(0, 0, 46, -70, -20), 6, .5)
        body += group(ribbon * (q >= 1) + seal, 320, 356, lerp(-14, 0, q), scale=lerp(1.7, 1, q * q), opacity=min(1, 3 * q))
    return svg(640, 500, back_plate(body, 8, .3))
