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
