"""Strong openings: countdowns, verdicts, money, fire, hands and reveals for the first seconds of a film."""
import random

from .kit import *

GRAPHICS, graphic = catalogue()

WHITE, BLACK, YELLOW, LIME, RED = "#F7F7F5", "#111111", "#FFD400", "#C6F135", "#FF3B30"
WINE, AMBER, OCHRE, STEEL, GREEN = "#B81D18", "#FF8A1F", "#D99A00", "#2A3138", "#1FA855"
SKIN, FOLD = "#FFC83D", "#D98E12"
STILL = {"entrance": "fade", "loop": "none", "exit": "fade", "length": 0.4, "strength": 1}


# MARK: Shared pieces

def polar(x, y, r, degrees): return x + r * cos(degrees * pi / 180), y + r * sin(degrees * pi / 180)
def dark(shape, strength=.18): return shape.replace('fill="none"', f'fill="#000" fill-opacity="{strength}"')
def light(shape, strength=.3): return shape.replace('fill="none"', f'fill="#FFF" fill-opacity="{strength}"')
def bump(t, a, b): return sin(pi * seg(t, a, b)) ** 2
def butt(shape): return shape.replace('stroke-linecap="round"', 'stroke-linecap="butt"')


def fresh() -> str:
    fresh.number = getattr(fresh, "number", 0) + 1
    return f"m{fresh.number}"


def sticker(body, size=9, color=WHITE) -> str:
    """The rounded border of the pack: the silhouette of the body, wider on every side."""
    name, value = fresh(), [int(color[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return (f'<filter id="{name}" filterUnits="userSpaceOnUse" x="-400" y="-400" width="1800" height="1500" color-interpolation-filters="sRGB"><feGaussianBlur in="SourceAlpha" stdDeviation="{size}"/>'
            f'<feColorMatrix values="0 0 0 0 {value[0]:.3f} 0 0 0 0 {value[1]:.3f} 0 0 0 0 {value[2]:.3f} 0 0 0 14 -1.1"/></filter><g filter="url(#{name})">{body}</g>{body}')


def ramp(shape, x1, y1, x2, y2, *stops) -> str:
    """A shape (drawn with fill="@") filled with a straight ramp of (place, colour, opacity)."""
    name = fresh()
    return (f'<linearGradient id="{name}" gradientUnits="userSpaceOnUse" x1="{x1:.1f}" y1="{y1:.1f}" x2="{x2:.1f}" y2="{y2:.1f}">' + "".join(f'<stop offset="{o}" stop-color="{c}" stop-opacity="{a:.3f}"/>' for o, c, a in stops)
            + "</linearGradient>" + shape.replace('"@"', f'"url(#{name})"'))


def sector(x, y, r, a, b, fill) -> str:
    if b - a >= 359.9: return circle(x, y, r, fill)
    if b - a <= .1: return ""
    (x1, y1), (x2, y2) = polar(x, y, r, a), polar(x, y, r, b)
    return path(f"M{x:.1f} {y:.1f}L{x1:.1f} {y1:.1f}A{r} {r} 0 {int(b - a > 180)} 1 {x2:.1f} {y2:.1f}Z", fill)


def star(x, y, r, fill, inner=.5, points=5, turn=-90, soft=10) -> str:
    return path("M" + "L".join("%.1f %.1f" % polar(x, y, r if i % 2 == 0 else r * inner, turn + i * 180 / points) for i in range(points * 2)) + "Z", fill, fill if soft else None, soft)


def twinkle(x, y, r, color=WHITE) -> str:
    return path(f"M{x} {y - r}Q{x + r * .12} {y - r * .12} {x + r} {y}Q{x + r * .12} {y + r * .12} {x} {y + r}Q{x - r * .12} {y + r * .12} {x - r} {y}Q{x - r * .12} {y - r * .12} {x} {y - r}Z", color)


def flame(x, y, w, h, lean, color) -> str:
    """One tongue of fire: round below, a tip that bends to a side."""
    tip = x + lean
    return path(f"M{x - w / 2:.1f} {y:.1f}C{x - w * .62:.1f} {y - h * .38:.1f} {x - w * .1 + lean * .1:.1f} {y - h * .5:.1f} {tip:.1f} {y - h:.1f}C{x + w * .2 + lean * .7:.1f} {y - h * .66:.1f} {x + w * .66:.1f} {y - h * .42:.1f} {x + w / 2:.1f} {y:.1f}Q{x:.1f} {y + w * .34:.1f} {x - w / 2:.1f} {y:.1f}Z", color)


def banknote(x, y, w, h, color=GREEN) -> str:
    """A note of no country."""
    k = w / 400
    return (rect(x, y, w, h, 16 * k, color) + rect(x + 18 * k, y + 18 * k, w - 36 * k, h - 36 * k, 8 * k, None, "#C9F0CF", 8 * k) + ellipse(x + w / 2, y + h / 2, 50 * k, 58 * k, "#C9F0CF") + ellipse(x + w / 2, y + h / 2, 30 * k, 38 * k, color)
            + "".join(circle(x + w / 2 + s * 125 * k, y + h / 2, 20 * k, "#C9F0CF") for s in (-1, 1)))


# MARK: Time and numbers

@graphic("countdown_321", "Odliczanie 3, 2, 1", "numbers", "once", 3, rest=.07, tags="odliczanie trzy dwa jeden start czas licznik", scale=.4)
def countdown_321(t):
    k = min(2, int(t * 3)); p = min(1, t * 3 - k)
    color = (LIME, YELLOW, RED)[k]
    hit = 1 + .28 * (1 - out(seg(p, 0, .12))) - .05 * bump(p, .1, .3)
    ring = circle(250, 250, 196, BLACK) + circle(250, 250, 196, None, "#3A3E44", 40) + butt(drawn("M250 54A196 196 0 1 1 249.9 54", 1 - p, color, 40))
    digit = group(label(250, 352, 3 - k, 290, color, stroke=WHITE, stroke_width=30, stroke_linejoin="round", paint_order="stroke"), about=(250, 250), scale=hit)
    return svg(500, 500, circle(250, 250, 226, WHITE) + ring + digit)


@graphic("stopwatch_run", "Stoper na czas", "time", "whole", rest=.3, tags="stoper czas sekundy wyzwanie limit", scale=.26, x=.3)
def stopwatch_run(t):
    color = mix(GREEN, YELLOW, t * 2) if t < .5 else mix(YELLOW, RED, t * 2 - 1)
    ticks = "".join(line(*polar(250, 312, 160, i * 30), *polar(250, 312, 142 if i % 3 else 130, i * 30), BLACK, 11 if i % 3 else 15) for i in range(12))
    body = rect(226, 62, 48, 62, 6, "#59636D") + rect(196, 26, 108, 50, 16, RED) + group(rect(228, 74, 44, 34, 8, RED) + rect(238, 100, 24, 26, 3, "#59636D"), turn=42, about=(250, 312)) + circle(250, 312, 212, STEEL) + circle(250, 312, 178, WHITE)
    hand = group(rect(243, 178, 14, 170, 7, BLACK), turn=360 * t, about=(250, 312)) + circle(250, 312, 20, BLACK) + circle(250, 312, 8, WHITE)
    return svg(500, 560, sticker(body, 8) + sector(250, 312, 166, -90 + 360 * t, 270, color) + ticks + hand)


@graphic("counter_rolling", "Pędzący licznik", "numbers", "once", 2.4, tags="licznik liczba wyświetlenia wzrost sto tysięcy", scale=.46)
def counter_rolling(t):
    value = 100000 * (1 - (1 - seg(t, .04, .92)) ** 5)
    if t >= .92: value = 100000
    body = rect(24, 24, 752, 192, 30, WHITE) + rect(38, 38, 724, 164, 20, BLACK)
    for i in range(6):
        place = 10 ** (5 - i)
        whole, part = divmod(value / place, 1)
        roll = part if place == 1 else clamp((part - (1 - 1 / place)) * place)
        x = 54 + i * 114 + (12 if i > 2 else -4)
        now = "".join(label(x + 54, 176 + (n - roll) * -150 - 0, int(whole + n) % 10, 146, YELLOW if value >= 10 ** (5 - i) or i == 5 else "#6A6F76") for n in (0, 1))
        cell = rect(x, 50, 106, 140, 12, "#2B2F35") + now
        body += clip(rect(x, 50, 106, 140, 12, "#000"), cell + ramp(rect(x, 50, 106, 34, 0, "@"), 0, 50, 0, 84, (0, "#000000", .55), (1, "#000000", 0)) + ramp(rect(x, 156, 106, 34, 0, "@"), 0, 156, 0, 190, (0, "#000000", 0), (1, "#000000", .55)))
    return svg(800, 240, body)


@graphic("growth_bars", "Rosnące słupki", "time", "once", 1.6, ways=("Rośnie", "Spada"), tags="wzrost wykres słupki wyniki statystyka", scale=.3, x=.28)
def growth_bars(t):
    heights = (110, 176, 250, 352)
    bars = ""
    for i, h in enumerate(heights):
        size = h * max(0, back(seg(t, .04 + i * .1, .36 + i * .1), 1))
        if size > 4: bars += rect(58 + i * 130, 500 - size, 98, size, 14, (YELLOW, YELLOW, YELLOW, LIME)[i]) + dark(path(f"M{58 + i * 130 + 68} {500 - size:.1f}h16a14 14 0 0 1 14 14V500h-30Z"))
    points = [(56, 330), (237, 262), (367, 188), (500, 60)]
    p = inout(seg(t, .3, .82))
    route = "M" + "L".join(f"{x} {y}" for x, y in points)
    spans = [math.dist(a, b) for a, b in zip(points, points[1:])]
    rest, tip, turn = p * sum(spans), points[0], 0
    for a, b, long in zip(points, points[1:], spans):
        if rest >= 0: tip = (lerp(a[0], b[0], min(1, rest / long)), lerp(a[1], b[1], min(1, rest / long))); turn = math.degrees(math.atan2(b[1] - a[1], b[0] - a[0]))
        rest -= long
    arrow = drawn(route, p, RED, 26) + group(poly([(-12, -38), (46, 0), (-12, 38)], RED, RED, 12), tip[0], tip[1], turn) if p > .01 else ""
    return svg(620, 560, sticker(rect(30, 494, 560, 26, 13, STEEL) + bars) + (sticker(arrow, 7) if arrow else ""))


def number(value) -> str:
    return svg(400, 400, f'<circle cx="200" cy="200" r="164" fill="#14161B" fill-opacity=".82"/><circle cx="200" cy="200" r="182" fill="none" stroke="{RED}" stroke-width="11" stroke-linecap="round" stroke-dasharray="960 184" transform="rotate(-62 200 200)"/>' + label(200, 266, value, 186, RED))


@graphic("number_4", "Numer 4", "numbers", tags="cztery numer kolejność lista punkt", scale=.18, x=-.34, y=-.24)
def number_4(t): return number(4)


@graphic("number_5", "Numer 5", "numbers", tags="pięć numer kolejność lista punkt", scale=.18, x=-.34, y=-.24)
def number_5(t): return number(5)


# MARK: Signs

def turning(shape, x, depth, angle, front, side) -> str:
    """A thick flat body turned around the vertical axis at x; shape(colour) draws it."""
    s, c = sin(angle), cos(angle)
    layers = 21
    order = range(layers) if c >= 0 else range(layers - 1, -1, -1)
    body = ""
    for i in order:
        z = (i / (layers - 1) - .5) * depth
        face = i == (layers - 1 if c >= 0 else 0)
        body += group(shape(front if face else side), z * s, 0, 0, (x, 0), stretch=(math.copysign(max(abs(c), .03), c), 1))
    return body


@graphic("question_mark", "Znak zapytania", "marks", "once", 1.6, tags="pytanie zagadka dlaczego niewiadoma co to", scale=.24, x=.32)
def question_mark(t):
    angle = 2 * pi * inout(seg(t, .04, .72)) + .42
    fall = seg(t, .55, .74) ** 2
    y = 524 - 130 * (1 - fall) - 16 * bump(t, .74, .9)
    squash = 1 - .2 * bump(t, .73, .8)
    hook = lambda c: path("M116 184C116 108 164 74 226 74C292 74 336 116 336 176C336 262 228 262 228 356V384", None, c, 84)
    dot = lambda c: circle(228, y, 50, c)
    body = ""
    if t > .55: body = group(turning(dot, 228, 76, angle, YELLOW, OCHRE), about=(228, 570), stretch=(2 - squash, squash))
    body += turning(hook, 226, 76, angle, YELLOW, OCHRE)
    return svg(460, 620, sticker(sticker(body, 7, BLACK), 7))


@graphic("exclamation_mark", "Wykrzyknik", "marks", "once", 1.2, tags="wykrzyknik uwaga ważne alarm stop", scale=.22, x=.32)
def exclamation_mark(t):
    fall = seg(t, .02, .26) ** 2
    squash = 1 - .2 * bump(t, .25, .42) + .06 * bump(t, .4, .56)
    pop = back(seg(t, .3, .58), 1.7) if t > .3 else 0
    bar = path("M122 66Q122 40 148 40H232Q258 40 258 66L236 366Q234 390 212 390H168Q146 390 144 366Z", RED) + light(path("M148 62H176L182 360H168Z"), .35)
    body = group(bar, 0, -420 * (1 - fall), 0, (190, 390), stretch=(2 - squash, squash), opacity=seg(fall, .3, .7))
    if pop > .02: body += group(circle(190, 490, 56, RED) + light(circle(172, 470, 13), .4), about=(190, 490), scale=pop)
    waves = "".join(line(190 + s * (110 + 40 * q), 396 - k * 34, 190 + s * (134 + 40 * q), 390 - k * 50, YELLOW, 14, opacity=f"{sin(pi * q):.2f}") for q in [seg(t, .26, .6)] for s in (-1, 1) for k in (0, 1)) if .26 < t < .6 else ""
    return svg(380, 600, waves + sticker(sticker(body, 7, BLACK), 7))


def stamping(t, word, size, ink, deep, crack=False) -> str:
    """The stamp drops, presses and lifts away; under it the print comes to light."""
    down = seg(t, .04, .24) ** 2
    up = inout(seg(t, .36, .66))
    bottom = 412 - 330 * (1 - down) - 400 * up
    press = 1 - .07 * bump(t, .23, .37)
    face = rect(70, 170, 560, 232, 26, ink) + rect(92, 192, 516, 188, 14, None, WHITE, 11) + label(357 if crack else 350, 340 if crack else 321, word, size, WHITE, letter_spacing=14 if crack else 2)
    spread = 0
    if crack:
        q = back(seg(t, .68, .82), 1.2) if t > .68 else 0
        edge = [(446, 120), (424, 180), (384, 222), (410, 262), (390, 300), (408, 340), (372, 372), (394, 440)]
        shown = seg(t, .6, .7)
        left = clip(poly([(0, 60), *edge, (0, 500)], "#000"), face)
        right = clip(poly([(700, 60), *edge, (700, 500)], "#000"), face)
        if q > 0: face = group(left, -13 * q, 0, -2.5 * q, (350, 402)) + group(right, 13 * q, 0, 3 * q, (350, 402))
        elif shown > 0: face += path("M" + "L".join(f"{x} {y}" for x, y in edge[1:2 + int(shown * 6)]), None, deep, 10)
    printed = group(sticker(face, 7), turn=-5, about=(350, 286))
    if t < .24: printed = ""
    elif up < 1: printed = clip(rect(-50, bottom - 6, 800, 700, 0, "#000"), printed)
    tool = path("M312 -130Q300 -196 350 -196Q400 -196 388 -130L376 -84H324Z", deep) + light(path("M326 -172Q334 -184 348 -184L340 -92H332Z"), .3) + path("M220 -84H480Q520 -84 528 -52H172Q180 -84 220 -84Z", STEEL) + rect(80, -56, 540, 40, 14, ink) + rect(90, -20, 520, 20, 6, BLACK)
    return svg(700, 480, printed + (group(sticker(tool, 7), 0, bottom, -5 * down, (350, 0), stretch=(1 / press, press), opacity=min(seg(down, .12, .5), 1 - seg(up, .35, .85))) if up < .85 else ""))


@graphic("verdict_true", "Pieczątka PRAWDA", "numbers", "once", 1.6, tags="prawda fakt potwierdzone pieczątka werdykt", scale=.36, animation=STILL)
def verdict_true(t): return stamping(t, "PRAWDA", 94, GREEN, "#0F6E36")


@graphic("verdict_myth", "Pieczątka MIT", "numbers", "once", 1.8, tags="mit fałsz nieprawda pieczątka obalony", scale=.36, animation=STILL)
def verdict_myth(t): return stamping(t, "MIT", 150, RED, "#8E1511", True)


# MARK: Money and fire

@graphic("price_tag_cut", "Przeceniona cena", "labels", "once", 1.6, tags="cena przecena taniej promocja koszt", scale=.3, x=.26)
def price_tag_cut(t):
    cut = inout(seg(t, .08, .34))
    flip = seg(t, .42, .72)
    c = cos(pi * (1 - inout(flip)))
    tag = path("M196 54H600Q628 54 628 82V398Q628 426 600 426H196Q184 426 174 416L62 262Q50 240 62 218L174 64Q184 54 196 54Z", YELLOW) + dark(path("M90 300L174 416Q184 426 196 426H600Q628 426 628 398V384Q628 396 600 396H196Q184 396 174 386Z")) + circle(140, 240, 31, WHITE) + circle(140, 240, 21, BLACK)
    old = rect(222, 96, 364, 118, 18, WHITE) + rect(254, 134, 300, 42, 10, "#A9ABAE")
    new = rect(222, 244, 364, 126, 18, LIME, BLACK, 12) if c > 0 else rect(222, 244, 364, 126, 18, OCHRE)
    lower = rect(222, 244, 364, 126, 18, "#C99300") + group(new, about=(404, 307), stretch=(1 + .06 * (1 - abs(c)), max(.03, abs(c)) * (1 + .1 * bump(t, .72, .84))))
    string = path("M140 240C96 220 60 150 82 92C96 54 140 30 176 34", None, WHITE, 24) + path("M140 240C96 220 60 150 82 92C96 54 140 30 176 34", None, RED, 12)
    return svg(680, 480, group(sticker(tag) + old + lower + string + drawn("M212 206L596 104", cut, RED, 24), turn=2.5 * sin(2 * pi * seg(t, .3, 1)) * (1 - seg(t, .3, 1)), about=(140, 240)))


@graphic("money_rain", "Spadające pieniądze", "objects", "loop", 3, rest=.1, tags="pieniądze banknoty bogactwo zarobki gotówka", isFullscreen=True, scale=1, animation=STILL)
def money_rain(t):
    noise = random.Random(5)
    body = ""
    for i in range(11):
        x, p, size, side, start = 60 + i * 84, (i * .382) % 1, noise.uniform(.85, 1.2), noise.choice((-1, 1)), noise.random()
        q = (t + p) % 1
        roll = cos(2 * pi * (2 * q + start))
        note = banknote(-85, -42, 170, 84, GREEN if roll > 0 else "#168043")
        body += group(note, x + side * 34 * sin(2 * pi * (q + start)), -110 + 760 * q, side * 24 * sin(2 * pi * (q + start + .2)), (0, 0), stretch=(size, size * max(.14, abs(roll))))
    for i in range(9):
        x, p, start = 100 + i * 96, (i * .618) % 1, noise.random()
        q = (2 * t + p) % 1
        k = cos(2 * pi * (q + start))
        body += group(circle(0, 0, 27, OCHRE) + circle(0, 0, 21, YELLOW) + star(0, 0, 11, OCHRE, soft=3), x, -50 + 640 * q, stretch=(max(.16, abs(k)), 1))
    return svg(960, 540, body)


@graphic("money_burning", "Płonący banknot", "objects", "once", 2.4, rest=.45, tags="strata pieniądze ogień marnowanie wydatki", scale=.3, x=.28)
def money_burning(t):
    edge = lerp(610, 176, seg(t, .04, .86) ** .9)
    noise = random.Random(8)
    teeth = [(edge + noise.uniform(-15, 15) + 7 * sin(i * 2.1 + 14 * t), 176 + i * 22) for i in range(12)]
    cut = lambda d: poly([(0, 100), *[(x - d, y) for x, y in teeth], (0, 480)], "#000")
    note = clip(cut(0), rect(40, 190, 560, 220, 20, "#2B1A12")) + clip(cut(9), rect(40, 190, 560, 220, 20, AMBER)) + clip(cut(19), clip(rect(40, 190, 560, 220, 20, "#000"), group(banknote(0, 0, 400, 157), 40, 190, scale=1.4)))
    fires, power = "", min(1, seg(t, 0, .12) * 1.2) * (1 - seg(t, .84, .97))
    if power > .03:
        for color, size in ((RED, 1), (AMBER, .74), (YELLOW, .46)):
            for i, (off, w, h) in enumerate(((58, 78, 190), (-44, 74, 214), (6, 150, 356))):
                fires += flame(edge + off * size + 10, 414 - 8 * (1 - size), w * size * (.6 + .4 * power), (h + 26 * sin(28 * t + 2.2 * i)) * size * power, (16 * sin(22 * t + 1.9 * i) + (10, -20, 14)[i]) * size, color)
    ash = ""
    for i in range(12):
        born = .1 + i * .06; q = seg(t, born, born + .24)
        if 0 < q < 1: ash += rect(lerp(610, 176, seg(born, .04, .86) ** .9) + 50 * sin(i * 2 + 4 * q), 200 - 170 * q + i % 3 * 40, 12, 10, 3, ("#3A3432", AMBER, "#6B625E")[i % 3], opacity=f"{1 - q:.2f}", transform=f"rotate({200 * q:.0f} {lerp(610, 176, seg(born, .04, .86) ** .9):.1f} {200 - 170 * q:.1f})")
    return svg(680, 450, group(note + fires + ash, -8, 4, about=(320, 420), scale=.94))


@graphic("fire_flames", "Ogień", "nature", "loop", 2, rest=.2, tags="ogień płomienie gorące hit pożar", scale=1, y=.36, animation=STILL)
def fire_flames(t):
    body = ""
    for color, size, count, shift in ((RED, 1, 9, 0), (AMBER, .7, 9, .37), (YELLOW, .4, 9, .7)):
        noise = random.Random(int(size * 10))
        for i in range(-1, count + 1):
            a, b = noise.random(), noise.random()
            w = 800 / (count - 1)
            h = (178 + 60 * ((i * 5) % 3 - 1) * .7 + 30 * wave(t, 2, a) + 16 * wave(t, 3, b)) * size
            body += flame(i * w + (shift - .3) * 30, 270, w * 1.5 * (.6 + .4 * size), h, (18 + 12 * wave(t, 1, b)) * (1 if (i * 7) % 4 < 2 else -1) * size + 10 * wave(t, 2, a + b) * size, color)
        body += rect(-10, 262, 820, 40, 0, color)
    noise = random.Random(3)
    for i in range(10):
        q = (t + noise.random()) % 1
        body += circle(noise.uniform(40, 760) + 18 * sin(2 * pi * q + i), 190 - 170 * q, 7 * (1 - .6 * q), (AMBER, YELLOW)[i % 2], opacity=f"{min(1, 6 * q) * (1 - q):.3f}")
    return svg(800, 280, body)


@graphic("bomb_fuse", "Bomba z lontem", "objects", "whole", rest=.3, tags="bomba lont napięcie zaraz wybuchnie odliczanie", scale=.24, x=.32)
def bomb_fuse(t):
    curve = [(318, 164), (338, 104), (396, 70), (452, 96)]
    def at(u): return tuple((1 - u) ** 3 * curve[0][i] + 3 * (1 - u) ** 2 * u * curve[1][i] + 3 * (1 - u) * u * u * curve[2][i] + u ** 3 * curve[3][i] for i in (0, 1))
    left = 1 - .96 * t
    fuse = path("M" + "L".join("%.1f %.1f" % at(left * i / 30) for i in range(31)), None, "#E9D9B8", 18) + path("M" + "L".join("%.1f %.1f" % at(left * i / 30) for i in range(31)), None, "#A98B5B", 18, stroke_dasharray="1 22")
    swell = 1 + .09 * t * t + .03 * t * abs(sin(10 * pi * t * t))
    ball = circle(236, 350, 186, mix("#2A3138", "#E8281E", .9 * seg(t, .45, 1) * (.65 + .35 * sin(14 * pi * t * t)))) + dark(path("M236 536A186 186 0 0 0 402 268A200 200 0 0 1 120 494A186 186 0 0 0 236 536Z"), .25) + path("M104 318A140 140 0 0 1 180 226", None, WHITE, 24, opacity=".85") + circle(96, 372, 12, WHITE, opacity=".85")
    neck = group(rect(270, 146, 96, 62, 12, "#59636D") + rect(262, 134, 112, 28, 10, "#77828C"), turn=27, about=(318, 180))
    x, y = at(left)
    spark = glow(x, y, 74, "#FFB53C", .8) + star(x, y, 44 + 8 * sin(47 * t), AMBER, .42, 8, 90 * t * 6, 6) + star(x, y, 25 + 5 * sin(61 * t), "#FFF6C9", .5, 8, -90 * t * 5, 4)
    noise = random.Random(int(t * 35))
    spark += "".join(circle(*polar(x, y, noise.uniform(48, 74), noise.uniform(0, 360)), noise.uniform(4, 7), YELLOW) for _ in range(5))
    return svg(540, 580, sticker(fuse, 6) + group(sticker(neck + ball), about=(236, 536), scale=swell) + spark)


@graphic("comic_blast", "Wybuch komiksowy", "marks", "once", 1.2, tags="wybuch komiks bum eksplozja zaskoczenie", scale=.45)
def comic_blast(t):
    def cloud(rx, ry, points, inner, seed, color):
        noise = random.Random(seed)
        spikes = []
        for i in range(points * 2):
            k = (1 + noise.uniform(-.1, .1)) if i % 2 == 0 else inner
            a = (i + noise.uniform(-.2, .2)) * pi / points
            spikes.append((360 + rx * k * cos(a), 260 + ry * k * sin(a)))
        return poly(spikes, color, color, 8)
    layers = ((RED, 272, 194, 15, .74, 3), (AMBER, 232, 162, 14, .76, 5), (YELLOW, 196, 134, 13, .78, 8), (WHITE, 154, 100, 12, .82, 11))
    body = ""
    for i, (color, rx, ry, points, inner, seed) in enumerate(layers):
        k = back(seg(t, .02 + .07 * i, .42 + .07 * i), 1.5) if t > .02 + .07 * i else 0
        if k > .02: body += group(cloud(rx, ry, points, inner, seed, color), turn=-14 * (1 - k), about=(360, 260), scale=k)
    bits = ""
    q = out(seg(t, .16, .72))
    noise = random.Random(21)
    for i in range(12):
        a = i * 30 + noise.uniform(-9, 9)
        far = 110 + 205 * q
        x, y = 360 + far * 1.08 * cos(a * pi / 180), 260 + far * .72 * sin(a * pi / 180)
        if 0 < q < 1: bits += group(poly([(-26, -16), (28, 0), (-16, 21)], (YELLOW, RED, WHITE)[i % 3], BLACK, 7), x, y, a + 300 * q, opacity=1 - q ** 8)
    return svg(720, 520, bits + (sticker(body, 7, BLACK) if body else ""))


@graphic("siren_light", "Syrena alarmowa", "objects", "loop", 2, rest=0, tags="syrena alarm uwaga pilne ostrzeżenie", scale=.28, x=.3)
def siren_light(t):
    body = ""
    for turn in (0, .5):
        side, depth = cos(2 * pi * (t + turn)), sin(2 * pi * (t + turn))
        reach = abs(side)
        if reach > .05:
            s = 1 if side > 0 else -1
            body += ramp(path(f"M350 214L{350 + s * 330 * reach:.1f} {214 - 128}V{214 + 116}L350 262Z", "@"), 350, 0, 350 + s * 330 * reach, 0, (0, "#FF6A5C", .9 * reach), (.4, RED, .55 * reach), (1, RED, 0))
    front = max(0, sin(2 * pi * t)) ** 2 + max(0, -sin(2 * pi * t)) ** 2
    body += glow(350, 236, 200, "#FF4A3C", .35 + .4 * front)
    dome = "M216 348V214A134 134 0 0 1 484 214V348Z"
    x = 350 + 78 * cos(2 * pi * t)
    lamp = ellipse(x, 246, 26 + 34 * abs(sin(2 * pi * t)), 74, "#FFE9A8", opacity=".95") + ellipse(700 - x, 246, 26 + 34 * abs(sin(2 * pi * t)), 74, "#FF9A8F", opacity=".6")
    fixed = path(dome, RED) + clip(path(dome, "#000"), lamp + rect(334, 180, 32, 170, 8, WINE) + dark(path("M440 80H490V350H440Z"))) + path("M246 300V216A104 104 0 0 1 298 126", None, WHITE, 16, opacity=".7")
    return svg(700, 470, body + sticker(fixed + rect(186, 340, 328, 50, 16, STEEL) + rect(156, 384, 388, 52, 18, "#434C55") + rect(156, 414, 388, 22, 11, BLACK), 7))


# MARK: People

@graphic("eyes_shocked", "Wielkie oczy", "people", "once", 1.4, tags="oczy szok zdziwienie patrzy niedowierzanie", scale=.34)
def eyes_shocked(t):
    open_ = clamp(.34 + antic(t) * 3 - .26 * bump(t, .1, .3) + .66 * back(seg(t, .22, .5), 1.0) * (t > .22), 0, 1.1)
    small = back(seg(t, .42, .66), 1.4) if t > .42 else 0
    aside = 1 - inout(seg(t, .3, .5))
    body = ""
    for s, x in ((-1, 188), (1, 472)):
        ball = ellipse(x, 280, 126, 156, "#000")
        px, py, r = x + 48 * aside, 284 + 22 * aside, lerp(62, 26, small)
        inside = rect(x - 140, 110, 280, 340, 0, WHITE) + circle(px, py, r + 26 - 12 * small, "#3B7DD8") + circle(px, py, r, BLACK) + circle(px - r * .36, py - r * .4, r * .3, WHITE)
        lid = 124 + 312 * (1 - min(1, open_))
        if open_ < .99: inside += path(f"M{x - 140} 100H{x + 140}V{lid - 20:.1f}Q{x} {lid + 34:.1f} {x - 140} {lid - 20:.1f}Z", SKIN, BLACK, 14)
        body += clip(ball, inside) + ellipse(x, 280, 126, 156, None, BLACK, 20)
        lift = 40 * (1 - min(1.15, open_))
        body += group(path(f"M{x - s * 84} {64}Q{x} {32} {x + s * 78} {86}", None, BLACK, 30), 0, lift + 4, 0)
    return svg(660, 470, sticker(body, 8))


def puffs(k) -> str:
    """The cloud that leaves the head; k = how far it has grown."""
    shapes = ((280, 300, 52), (244, 262, 56), (318, 262, 56), (150, 188, 74), (410, 188, 74), (216, 132, 88), (338, 128, 92), (280, 194, 96))
    def layer(color, shrink, dy): return "".join(circle(lerp(280, x, k), lerp(330, y + dy, k), max(0, r * k - shrink), color) for x, y, r in shapes)
    return layer(RED, 0, 0) + layer(AMBER, 17, -3) + layer(YELLOW, 38, -8)


@graphic("face_mind_blown", "Głowa wybucha", "people", "once", 1.6, tags="szok głowa niesamowite wow zaskoczenie", scale=.28, x=.3)
def face_mind_blown(t):
    k = max(0, back(seg(t, .2, .58), 1.2)) if t > .2 else 0
    lift = out(seg(t, .16, .55))
    shake = 7 * sin(60 * t) * bump(t, 0, .22)
    face = clip(rect(0, 352, 560, 400, 0, "#000"), circle(280, 446, 190, SKIN) + clip(circle(280, 446, 190, "#000"), dark(path("M80 560A230 210 0 0 0 480 560V700H80Z"), .14)))
    rim = ellipse(280, 353, 164, 26, "#7A2B12") if t > .14 else ""
    wide = 1 + .3 * out(seg(t, .18, .4))
    features = "".join(ellipse(280 + s * 74, 430, 36 * wide, 40 * wide, WHITE, BLACK, 11) + circle(280 + s * 74, 430, 13, BLACK) for s in (-1, 1)) + ellipse(280, 552, 36 * wide, 42 * wide, "#5A1710") + clip(ellipse(280, 552, 36 * wide, 42 * wide, "#000"), ellipse(280, 598, 36, 26, RED))
    cap = clip(rect(0, 200, 560, 153, 0, "#000"), circle(280, 446, 190, SKIN)) + (ellipse(280, 353, 164, 14, FOLD) if t > .14 else "")
    top = group(cap, 0, -190 * lift, 16 * lift, (280, 320), opacity=1 - seg(t, .34, .5)) if t < .5 else ""
    smoke = clip(path("M-50 -50H620V353H444A164 26 0 0 1 116 353H-50Z", "#000"), puffs(k)) if k > .03 else ""
    return svg(560, 670, group(sticker(top, 7) if top and lift < .1 else "", shake) + group(sticker(face + rim + smoke + (top if lift >= .1 else "") , 8) + features if lift >= .1 else sticker(face + cap, 8) + features, shake))


def finger(x1, y1, x2, y2, width, edge=8) -> str:
    """A finger as a rounded bar with a darker rim, so that it parts from what lies behind it."""
    return line(x1, y1, x2, y2, FOLD, width + edge) + line(x1, y1, x2, y2, SKIN, width - edge)


@graphic("hand_pointing", "Wskazująca dłoń", "people", "loop", 2, rest=.25, tags="dłoń palec patrz tutaj wskazuje", scale=.28, x=-.24)
def hand_pointing(t):
    push = 62 * (.5 - .5 * cos(4 * pi * t)) ** 1.6 - 10 * bump((2 * t) % 1, .72, 1)
    sleeve = rect(28, 122, 86, 246, 22, RED) + dark(rect(28, 316, 86, 52, 22)) + rect(98, 138, 44, 214, 14, WHITE) + dark(rect(98, 306, 44, 46, 14), .14)
    back_ = path("M136 164H176Q204 128 262 124H352Q380 126 380 156V330Q372 368 320 368H236Q190 362 170 332H136Z", SKIN)
    index = path("M300 124H562A36 36 0 0 1 562 196H300Z", SKIN) + path("M392 196H562A36 36 0 0 0 596 172", None, FOLD, 8) + path("M556 134H574Q588 138 586 154H562Q550 150 556 134Z", "#FFE7A6")
    creases = path("M438 130Q446 142 440 154M500 130Q508 142 502 154", None, FOLD, 7)
    curled = finger(288, 340, 356, 340, 52) + finger(284, 292, 384, 292, 60) + finger(290, 234, 402, 234, 66)
    thumb = path("M176 214C196 172 236 166 270 186L356 232", None, FOLD, 72) + path("M166 222C196 172 236 166 270 186L356 232", None, SKIN, 56) + path("M352 214Q374 218 378 236L356 244Q340 236 352 214Z", "#FFE7A6")
    return svg(700, 420, group(sticker(sleeve + back_ + index + creases + curled + thumb), push, 0))


@graphic("hand_stop", "Dłoń: stop", "people", "once", 1.2, tags="stop dłoń zatrzymaj nie rób czekaj", scale=.28, x=.3)
def hand_stop(t):
    k = .56 + .44 * back(seg(t, .08, .46), 1.6) + antic(t)
    outline = [((190, 330), (158, 160), 62), ((254, 320), (246, 112), 66), ((318, 326), (334, 134), 62), ((374, 350), (412, 204), 54)]
    fingers = "".join(line(*a, *b, SKIN, w) for a, b, w in outline)
    palm = path("M160 316Q170 300 200 300H372Q402 306 402 344C402 420 384 452 354 490V540H214V498C182 470 160 420 160 380Z", SKIN)
    thumb = path("M218 470C160 450 122 400 86 340", None, SKIN, 62)
    marks = path("M222 318V288M286 316V282M348 330L354 302", None, FOLD, 9) + path("M194 386Q262 350 376 384", None, FOLD, 9) + path("M208 390Q270 424 256 500", None, FOLD, 9)
    joints = "".join(path(f"M{lerp(a[0], b[0], p) - 15:.0f} {lerp(a[1], b[1], p):.0f}q15 7 30 0", None, FOLD, 7) for a, b, w in outline for p in (.48, .8))
    cuff = rect(196, 524, 176, 30, 10, WHITE) + rect(182, 544, 204, 52, 14, RED) + dark(rect(330, 544, 56, 52, 14))
    q = seg(t, .3, .64)
    waves = "".join(line(*polar(276, 310, 228 + 34 * q, a), *polar(276, 310, 258 + 34 * q, a), YELLOW, 16, opacity=f"{sin(pi * q):.2f}") for a in (-158, -140, -118, -62, -40, -22)) if 0 < q < 1 else ""
    return svg(560, 630, waves + group(sticker(thumb + palm + fingers + marks + joints + cuff), about=(276, 330), scale=k))


@graphic("thumb_verdict", "Kciuk w górę lub w dół", "people", "once", 1.4, ways=("W górę", "W dół"), tags="kciuk ocena polecam odradzam lubię", scale=.26, x=.3)
def thumb_verdict(t):
    turn = clamp(back(seg(t, .16, .62), 1.1), 0, 1.06) + antic(t)
    c = -cos(pi * turn) if turn <= 1 else 1 - (turn - 1) * 1.2
    s = sqrt_side(c)
    color = mix(RED, GREEN, seg(turn, .3, .7))
    base, tip = 330 - 62 * c, 330 - 218 * c
    lean = 26 * abs(c)
    thumb = path(f"M262 {base:.1f}Q{274} {lerp(base, tip, .5):.1f} {274 + lean:.1f} {tip:.1f}", None, FOLD, 88 + 16 * s) + path(f"M262 {base:.1f}Q{274} {lerp(base, tip, .5):.1f} {274 + lean:.1f} {tip:.1f}", None, SKIN, 72 + 16 * s)
    fist = rect(150, 212, 250, 240, 62, SKIN)
    curled = "".join(finger(x1, 246 + i * 56, x2, 246 + i * 56, 62) for i, (x1, x2) in enumerate(((290, 410), (282, 424), (282, 418), (292, 398))))
    sleeve = rect(24, 214, 86, 236, 20, color) + dark(rect(24, 400, 86, 50, 20)) + rect(98, 230, 46, 204, 14, WHITE) + rect(136, 244, 60, 176, 0, SKIN)
    body = sleeve + (thumb + fist + curled if s < .55 else fist + curled + thumb)
    web = path(f"M232 {330 - 96 * c:.1f}Q256 {330 - 84 * c:.1f} 290 {330 - 92 * c:.1f}", None, SKIN, 34) if s < .55 else ""
    return svg(500, 660, sticker(body + web))


def sqrt_side(c): return max(0, 1 - c * c) ** .5


@graphic("rating_stars", "Ocena gwiazdkami", "labels", "once", 1.8, ways=("Przybywa", "Ubywa"), tags="gwiazdki ocena recenzja pięć opinia", scale=.4)
def rating_stars(t):
    body = ""
    for i in range(5):
        x = 110 + i * 170
        body += star(x, 112, 66, "#4A5058", .5, soft=22)
    filled = ""
    for i in range(5):
        q = seg(t, .04 + i * .14, .22 + i * .14)
        k = back(q, 1.7 if i < 4 else 3.2) if q > 0 else 0
        if k > .02: filled += group(star(110 + i * 170, 112, 66, YELLOW, .5, soft=22), about=(110 + i * 170, 112), scale=k)
    return svg(900, 220, sticker(body + filled, 8, BLACK))


# MARK: Prizes and secrets

@graphic("trophy_shine", "Puchar", "objects", "loop", 2, rest=.42, tags="puchar zwycięzca najlepszy nagroda wygrana", scale=.25, x=.31)
def trophy_shine(t):
    cup = "M136 60H384C384 190 372 286 260 306C148 286 136 190 136 60Z"
    handle = lambda s: path(f"M{260 + s * 116} 104H{260 + s * 176}Q{260 + s * 204} 104 {260 + s * 200} 134C{260 + s * 190} 204 {260 + s * 140} 236 {260 + s * 88} 238", None, OCHRE, 28)
    shine = -160 + 640 * inout(seg(t, .12, .72))
    band = clip(path(cup, "#000"), dark(path("M320 50H400V320H250Q320 250 320 50Z")) + group(light(rect(shine, 20, 54, 320), .75) + light(rect(shine + 70, 20, 18, 320), .6), turn=20, about=(260, 180)))
    body = handle(-1) + handle(1) + path("M232 292H288L300 392H220Z", OCHRE) + path(cup, YELLOW) + band + rect(118, 38, 284, 40, 18, YELLOW) + rect(118, 62, 284, 16, 8, OCHRE) + rect(190, 382, 140, 30, 12, YELLOW) + path("M146 412H374L392 520H128Z", STEEL) + rect(180, 440, 160, 52, 8, YELLOW)
    a, b = bump(t, .3, .66), bump(t, .5, .9)
    return svg(520, 570, sticker(body, 8) + (twinkle(140, 74, 62 * a) if a > .02 else "") + (twinkle(394, 236, 50 * b) if b > .02 else ""))


@graphic("podium_rise", "Podium", "objects", "once", 1.6, tags="podium ranking miejsce zwycięzca najlepsze", scale=.5, y=.24)
def podium_rise(t):
    base, body = 400, ""
    for x, height, place, color, side, a in ((544, 142, 3, "#E08A3C", "#B5651F", .02), (30, 214, 2, "#C9CED2", "#9AA1A7", .2), (287, 316, 1, YELLOW, OCHRE, .4)):
        h = height * max(0, back(seg(t, a, a + .34), 1.1)) if t > a else 0
        if h < 3: continue
        step = rect(x, base - h, 226, h + 12, 12, color) + rect(x, base - h, 226, 24, 10, WHITE, opacity=".45") + dark(rect(x + 186, base - h + 24, 40, h, 0), .14) + label(x + 113, base - h + 24 + (height - 24) / 2 + (46 if place > 1 else 60), place, 128 if place > 1 else 168, BLACK)
        body += clip(rect(x, 0, 226, base, 0, "#000"), step)
    return svg(800, 440, sticker(body + rect(20, 396, 760, 24, 12, STEEL), 7))


@graphic("secret_folder", "Tajne akta", "objects", "once", 1.8, ways=("Otwiera się", "Zamyka się"), tags="tajne sekret akta ujawnienie śledztwo", scale=.32, x=.27)
def secret_folder(t):
    loose = inout(seg(t, .04, .4)); p = max(0, back(seg(t, .4, .74), .8)) if t > .4 else 0
    top, wide = lerp(150, 292, p), 34 * p
    cover = poly([(70 - wide, top), (610 + wide, top), (610, 520), (70, 520)], "#E8C27A", "#E8C27A", 28) + dark(poly([(66, 494), (614, 494), (610, 530), (70, 530)]), .12)
    press = (520 - top) / 370
    stampy = group(rect(170, 262, 340, 142, 14, None, RED, 14) + label(340, 368, "TAJNE", 94, RED), turn=-7, about=(340, 333))
    back_ = path("M56 122Q56 96 82 96H250Q268 96 278 110L294 132H598Q624 132 624 158V520H56Z", "#B98B3E")
    rays = ""
    if p > .02:
        rays = "".join(ramp(poly([(340 + (i - 2.5) * 46, 300), (340 + (i - 2.5) * 74, 300), (340 + (i - 2.1) * 106, 300 - 290 * p), (340 + (i - 2.9) * 106, 300 - 290 * p)], "@"), 0, 300, 0, 300 - 290 * p, (0, "#FFF3B0", .95), (.5, YELLOW, .6), (1, YELLOW, 0)) for i in range(6))
    sheets = rect(100, lerp(168, 128, p), 480, 380, 10, WHITE) + "".join(rect(140, lerp(168, 128, p) + 34 + i * 32, 400 - 120 * (i % 2), 12, 6, "#B9BCC0") for i in range(5)) + group(rect(130, 170, 440, 340, 10, "#FFF6CF"), 0, 20 - 34 * p, 0)
    button = lambda x, y: circle(x, y, 25, RED) + circle(x, y, 10, WINE)
    string = "M340 186C300 160 300 116 340 112C380 116 380 160 340 186C290 214 292 244 340 246C388 244 390 214 340 186C312 160 316 130 340 126C368 130 366 160 340 186C300 214 306 232 340 236"
    tie = drawn(string, 1 - loose, WHITE, 11) + (path(f"M340 {216 if p == 0 else top + 48:.1f}C{360 + 40 * loose:.1f} {250 + 60 * loose:.1f} {430 - 20 * loose:.1f} {270 + 40 * loose:.1f} {410 + 60 * loose:.1f} {300 + 80 * loose:.1f}", None, WHITE, 11, opacity=f"{min(1, 4 * loose) * (1 - seg(p, 0, .3)):.2f}") if loose > .02 and p < .3 else "")
    return svg(680, 560, sticker(back_ + (sheets if p > .02 else "") , 7) + rays + sticker(cover, 7) + group(stampy, 0, 0, 0, (340, 520), stretch=(1, press)) + button(340, 120) * (p < .02) + button(340, top + 56 * press + 8) + tie)


@graphic("blur_censor", "Zakryte pikselami", "marks", "once", 2.4, rest=.2, ways=("Odsłania", "Zakrywa"), tags="cenzura zakryte piksele tajemnica odsłonięcie", scale=.34, animation=STILL)
def blur_censor(t):
    noise = random.Random(17)
    body = ""
    tones = ("#23272C", "#3A4047", "#59616A", "#7D868F", "#A3ABB2", "#C9CED2")
    for i in range(8):
        for k in range(6):
            a, speed, phase = noise.uniform(1.2, 3.8) + 1.1 * cos((i - 3.5) * .5) * cos((k - 2.5) * .7) - .6, noise.uniform(1.5, 3), noise.random()
            step = int(t * 14)
            tone = tones[round(clamp(a + 1.1 * sin(step * speed + 6.28 * phase), 0, 5))]
            late, aside, turn = noise.random(), noise.uniform(-30, 30), noise.uniform(-90, 90)
            q = seg(t, .5 + .12 * late + .025 * (5 - k), .73 + .11 * late + .025 * (5 - k))
            if q >= 1: continue
            fall = q * q
            body += group(rect(i * 80, k * 80, 80.5, 80.5, 0, tone), aside * q, 300 * fall, turn * q, (i * 80 + 40, k * 80 + 40), scale=1 - .5 * q, opacity=1 - seg(q, .45, 1))
    return svg(640, 480, body)


@graphic("mystery_box", "Pudełko niespodzianka", "objects", "once", 1.8, tags="pudełko niespodzianka zagadka otwieranie co w środku", scale=.26, x=.31)
def mystery_box(t):
    shake = 5 * sin(75 * t) * bump(t, .02, .38)
    p = back(seg(t, .4, .66), 1.6) if t > .4 else 0
    shine = out(seg(t, .44, .72))
    rays = ""
    if shine > 0:
        rays = ramp(poly([(150, 330), (410, 330), (410 + 120 * shine, 330 - 310 * shine), (150 - 120 * shine, 330 - 310 * shine)], "@"), 0, 330, 0, 330 - 310 * shine, (0, "#FFF6C9", 1), (.45, YELLOW, .75), (1, YELLOW, 0))
        rays += "".join(star(x, 330 - far * shine, r * shine, c, .45, 5, -90 + 70 * shine, 6) for x, far, r, c in ((206, 190, 26, RED), (290, 252, 34, WHITE), (376, 176, 24, RED)))
    lid = rect(84, 250, 392, 74, 14, WINE) + light(rect(84, 250, 392, 20, 10), .25) + rect(252, 250, 56, 74, 0, YELLOW)
    box = rect(106, 316, 348, 260, 16, RED) + dark(path("M388 316H454V560A16 16 0 0 1 438 576H388Z")) + dark(rect(106, 316, 348, 22, 0), .25) + label(280, 534, "?", 220, YELLOW)
    moving_lid = group(lid, 0, 0, -68 * p, (92, 322))
    return svg(560, 610, group(rays + sticker(moving_lid + box, 8), 14, 0, shake * .55, (280, 580), scale=.86))


@graphic("curtain_reveal", "Kurtyna", "marks", "once", 1.8, rest=.45, ways=("Odsłania", "Zasłania"), tags="kurtyna odsłonięcie scena premiera zapowiedź", isFullscreen=True, scale=1, animation=STILL)
def curtain_reveal(t):
    p = inout(seg(t, .06, .94))
    width = lerp(492, 92, p)
    half, folds = "", 8
    w = width / folds
    for i in range(folds):
        x = i * w
        hem = 526 + 6 * sin(i * 2.2 + 9 * t) * (1 - p) - 4 * (i % 2)
        half += path(f"M{x - 1:.1f} -10H{x + w + 1:.1f}V{hem:.1f}Q{x + w / 2:.1f} {hem + 16:.1f} {x - 1:.1f} {hem:.1f}Z", "#D8231C") + rect(x, -10, w * .34, hem + 14, 0, "#8E1410") + rect(x + w * .34, -10, w * .2, hem + 18, 0, WINE) + rect(x + w * .72, -10, w * .12, hem + 18, 0, "#F2564B") + path(f"M{x:.1f} {hem - 26:.1f}Q{x + w / 2:.1f} {hem - 10:.1f} {x + w:.1f} {hem - 26:.1f}", None, YELLOW, 11)
    edge = ramp(rect(width - 26, -10, 26, 540, 0, "@"), width - 26, 0, width, 0, (0, "#000000", 0), (1, "#000000", .35))
    left = half + edge
    return svg(960, 540, left + f'<g transform="translate(960 0) scale(-1 1)">{left}</g>')


@graphic("crack_glass", "Pęknięte szkło", "marks", "once", 1.2, tags="pęknięcie szkło rozbite porażka uderzenie", scale=.55)
def crack_glass(t):
    noise = random.Random(26)
    count = 19
    grown = out(seg(t, .06, .16)) * .34 + out(seg(t, .26, .36)) * .3 + out(seg(t, .48, .6)) * .36
    if grown <= 0: return svg(600, 600, circle(300, 300, 3, WHITE, opacity=".01"))
    angles = [i * 360 / count + noise.uniform(-7, 7) for i in range(count)]
    limits = [(286, 150, 232, 118, 268, 176)[i % 6] * noise.uniform(.9, 1) for i in range(count)]
    def at(i, r): return polar(300, 300, r, angles[i % count] + (4 if i % 2 else -4) * min(1, r / 150))
    def needle(a, b, wide):
        long = math.dist(a, b) or 1
        x, y = (b[1] - a[1]) / long * wide, (b[0] - a[0]) / long * wide
        return poly([(a[0] - x, a[1] + y), b, (a[0] + x, a[1] - y)], WHITE)
    lines, shards = "", ""
    for i in range(count):
        far = limits[i] * grown
        lines += needle((300, 300), at(i, far), 6.5)
        if limits[i] > 220 and far > 130:
            side = 11 if i % 4 < 2 else -11
            lines += needle(at(i, 118), polar(300, 300, min(far, limits[i] * .82), angles[i] + side), 4.5)
    for near, need in ((46, .3), (96, .6)):
        if grown < need: continue
        for i in range(count):
            k = (i + 1) % count
            if near == 96 and i % 5 in (1, 2, 4): continue
            a, b = at(i, near * (1.12 if i % 2 else .86)), at(k, near * (1.12 if k % 2 else .86))
            lines += line(*a, *b, WHITE, 4)
    for i in (0, 4, 7, 12, 16):
        far = min(limits[i], limits[(i + 1) % count]) * grown * .94
        shards += poly([(300, 300), at(i, far), at(i + 1, far * .8)], "#DDF1FF", opacity=".4")
    hole = poly([polar(300, 300, (30, 17, 25, 15, 28, 19, 24, 16, 27, 18)[i], i * 36) for i in range(10)], BLACK, WHITE, 6)
    flash = glow(300, 300, 150, WHITE, .9 * (1 - seg(t, .06, .3))) if t < .3 else ""
    return svg(600, 600, shards + back_plate(lines, 8, .55) + hole + flash)


@graphic("hook_magnet", "Magnes na uwagę", "objects", "once", 1.6, ways=("Przyciąga", "Puszcza"), tags="magnes przyciąganie uwaga klienci widzowie", scale=.26, x=.3)
def hook_magnet(t):
    u = "M80 226V388A180 180 0 0 0 440 388V226H330V388A70 70 0 0 1 190 388V226Z"
    body = path(u, RED) + clip(path(u, "#000"), rect(60, 200, 400, 92, 0, "#DDE1E4") + dark(path("M80 400C96 500 180 556 260 556C360 556 440 480 440 388H470V600H60V400Z")) + dark(rect(414, 200, 40, 190, 0))) + path("M108 316V392A152 152 0 0 0 142 486", None, WHITE, 15, opacity=".6")
    noise = random.Random(9)
    dots, colors = "", (YELLOW, "#F7F7F5", LIME)
    ends = [(98, 206), (135, 200), (172, 206), (116, 172), (154, 170), (134, 140), (348, 206), (385, 200), (422, 206), (366, 172), (404, 170), (386, 140)]
    for i, (x, y) in enumerate(ends):
        a = .04 + (i * 5 % 12) * .035
        q = seg(t, a, a + .34) ** 2.2
        sx, sy = 40 + (i * 7 % 12) * 39, 34 + noise.uniform(0, 70)
        px, py = lerp(sx, x, q), lerp(sy, y, q) - 40 * sin(pi * q) * (1 if i % 2 else -.2)
        hop = 5 * bump(t, a + .34, a + .46)
        dots += circle(px, py - hop, 17, colors[i % 3], BLACK, 5)
    return svg(520, 600, sticker(body, 8) + dots)


@graphic("magnifier_zoom", "Lupa odkrywa", "objects", "once", 1.8, tags="lupa odkryj szukaj szczegół tajemnica", scale=.32, x=.26)
def magnifier_zoom(t):
    p = inout(seg(t, .06, .6)); grow = back(seg(t, .5, .78), 1.2) if t > .5 else 0
    x, y = lerp(170, 366, p), lerp(250, 206, p) - 40 * sin(pi * p)
    def secret(color, faint): return "".join(circle(366 + 34 * cos(i * pi / 6), 206 + 34 * sin(i * pi / 6), 5, color, opacity=faint) for i in range(12)) + group(star(366, 206, 15, color, .45, soft=4), opacity=float(faint))
    trail = "".join(circle(70 + i * 27, 356 - 30 * sin(i * .62) - i * 11, 6, "#8A929A") for i in range(10))
    card = rect(26, 40, 588, 380, 30, STEEL) + "".join(circle(66 + i * 46, 82 + k * 50, 4, "#59636D") for i in range(12) for k in range(7)) + trail + secret("#8A929A", "0.8")
    zoom = lerp(1.7, 3, grow)
    inside = clip(circle(x, y, 118, "#000"), rect(0, 0, 700, 520, 0, "#EAF6FF") + group(trail + secret(mix("#B9C2CA", RED, grow), "1"), 0, 0, 0, (x, y), scale=zoom))
    lens = group(line(x + 104, y + 104, x + 136, y + 136, "#59636D", 34) + line(x + 146, y + 146, x + 206, y + 206, BLACK, 54) + line(x + 146, y + 146, x + 206, y + 206, RED, 40)) + circle(x, y, 132, None, YELLOW, 28) + path("M%.1f %.1fA92 92 0 0 1 %.1f %.1f" % (*polar(x, y, 92, 190), *polar(x, y, 92, 250)), None, WHITE, 14)
    return svg(640, 500, card + sticker(inside + lens, 7))


@graphic("speed_lines", "Linie pędu", "marks", "loop", 2, rest=0, tags="pęd szybkość komiks skupienie akcja", isFullscreen=True, scale=1, animation=STILL)
def speed_lines(t):
    noise = random.Random(300 + int(t * 12 + 1e-6) % 12)
    body = ""
    for i in range(64):
        a = (i + noise.uniform(-.42, .42)) * 360 / 64
        near = noise.uniform(.62, 1.0)
        half = noise.uniform(.4, 1.5)
        tip = (480 + 390 * near * cos(a * pi / 180), 270 + 226 * near * sin(a * pi / 180))
        body += poly([tip, polar(480, 270, 640, a - half), polar(480, 270, 640, a + half)], BLACK if i % 3 else WHITE)
    return svg(960, 540, body)


@graphic("torn_paper_edge", "Rozdarty papier", "paper", tags="papier rozdarcie pasek nagłówek podział", isFullscreen=True, scale=1, animation=STILL)
def torn_paper_edge(t):
    noise = random.Random(31)
    def edge(y, rough, step):
        points, x, drift = [], -10, 0
        while x < 975:
            drift = drift * .86 + noise.uniform(-rough, rough)
            points.append((x, y + drift + noise.uniform(-2.4, 2.4) + 8 * sin(x / 130)))
            x += noise.uniform(step * .5, step)
        return points + [(975, y)]
    upper = edge(338, 6, 15)
    lower = [(x, y + 15 + 7 * sin(x / 37) + noise.uniform(-3, 3)) for x, y in upper]
    return svg(960, 540, shade(poly([*upper, (980, 560), (-20, 560)], "#D3D0C8"), -5, 9, .5) + poly([*lower, (980, 560), (-20, 560)], WHITE))


# MARK: More

BLUSH, ROSE, DEEP_ROSE = "#FF9DB0", "#E8607C", "#B83A58"
HAIR, HAIR_LIGHT = "#33251F", "#6B4A38"


def joint(a, b, first, second, side=1):
    """Elbow or knee between a and b."""
    d = min(math.dist(a, b), first + second - .01) or 1
    turn = math.atan2(b[1] - a[1], b[0] - a[0]) + side * math.acos(clamp((first ** 2 + d ** 2 - second ** 2) / (2 * first * d), -1, 1))
    return a[0] + first * cos(turn), a[1] + first * sin(turn)


def limb(points, color, width): return path("M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in points), None, color, width)


def coin(x, y, r, wide=1.0) -> str:
    """A coin of no country; wide = how much of its face is seen."""
    wide = max(.16, abs(wide))
    return ellipse(x + r * .12, y + r * .1, r * wide, r, "#A87400") + ellipse(x, y, r * wide, r, OCHRE) + ellipse(x, y, r * .8 * wide, r * .8, YELLOW) + (group(star(0, 0, r * .42, OCHRE, soft=3), x, y, stretch=(wide, 1)) if wide > .3 else "")


@graphic("piggy_bank_break", "Rozbita skarbonka", "objects", "once", 1.4, tags="skarbonka oszczędności monety pęka rozbić wydatki", scale=.32, x=.27)
def piggy_bank_break(t):
    q = seg(t, .32, .78); apart = out(q)
    shake = 6 * sin(70 * t) * bump(t, .04, .34)
    body = path("M196 398V470Q196 484 212 484H250Q264 484 264 470V410ZM396 410V470Q396 484 412 484H450Q464 484 464 470V398Z", ROSE) + path("M520 250q46 -8 40 -40q-8 -26 -32 -12q-16 14 6 26q26 8 40 -10", None, ROSE, 13)
    body += path("M236 170L222 96Q222 84 236 88L312 142Z", ROSE) + path("M150 262L96 270Q80 274 80 292V330Q80 346 96 348L160 366Z", BLUSH) + ellipse(332, 296, 206, 152, BLUSH)
    body += clip(ellipse(332, 296, 206, 152, "#000"), dark(path("M100 380Q340 440 540 210V500H100Z"), .14)) + path("M212 220Q258 164 334 160", None, WHITE, 16, opacity=".65") + path("M292 178L276 92Q276 78 292 84L372 152Z", ROSE) + path("M306 164L296 110L346 150Z", DEEP_ROSE)
    body += rect(76, 272, 30, 78, 14, ROSE) + ellipse(91, 296, 5, 9, DEEP_ROSE) + ellipse(91, 326, 5, 9, DEEP_ROSE) + (circle(196, 258, 13, BLACK) + circle(191, 253, 4.5, WHITE) if q <= 0 else path("M184 246L208 270M208 246L184 270", None, BLACK, 9)) + path("M132 352Q152 372 184 358" if q <= 0 else "M134 366Q154 346 184 364", None, DEEP_ROSE, 9) + circle(218, 312, 19, ROSE, opacity=".6") + rect(350, 148, 84, 15, 7, DEEP_ROSE, transform="rotate(5 390 154)")
    edge = [(362, 100), (346, 190), (386, 232), (342, 282), (384, 330), (340, 376), (368, 500)]
    crack = seg(t, .08, .3)
    if q <= 0:
        count = 1 + int(crack * 5.99)
        body = sticker(body + (path("M" + "L".join(f"{x} {y}" for x, y in edge[1:1 + count]), None, DEEP_ROSE, 9) if count > 1 else ""), 8)
        if crack > .5: body += path("M386 232L430 246M342 282L296 270L280 284" if crack > .75 else "M386 232L430 246", None, DEEP_ROSE, 7)
        return svg(740, 540, group(body, 40 + shake, 14, shake * .3, (330, 484)))
    left, right = clip(poly([(0, 0), *edge, (0, 600)], "#000"), body), clip(poly([(700, 0), *edge, (700, 600)], "#000"), body)
    rim = path("M" + "L".join(f"{x} {y}" for x, y in edge[1:-1]), None, DEEP_ROSE, 12)
    halves = sticker(group(left + rim, -62 * apart, 14, -14 * apart, (230, 484)), 8) + sticker(group(right + rim, 52 * apart, 14, 13 * apart, (430, 484)), 8)
    pile, noise = "", random.Random(4)
    spots = [(238, 484), (300, 488), (362, 488), (424, 484), (270, 446), (332, 450), (394, 446), (302, 410), (364, 410), (334, 374), (178, 496), (486, 496)]
    for i, (x, y) in enumerate(spots):
        k = seg(q, .02 * i, .5 + .04 * i)
        px, py = lerp(340, x, k), lerp(300, y, k) - (190 + noise.uniform(-40, 50)) * sin(pi * k) * (1 - .3 * k)
        pile += coin(px, py, 31, 1 if k >= 1 else cos(2 * pi * k * noise.choice((1, 2))))
    return svg(740, 540, group(halves + sticker(pile, 6), 40))


@graphic("chart_falling", "Wykres w dół", "time", "once", 1.4, ways=("Spada", "Odrabia"), tags="spadek wykres strata kryzys krach statystyka", scale=.3, x=.28)
def chart_falling(t):
    points = [(70, 132), (152, 104), (222, 214), (290, 172), (366, 318), (430, 278), (536, 516)]
    spans = [math.dist(a, b) for a, b in zip(points, points[1:])]
    p = seg(t, .06, .72); left = (p * .6 + .4 * p * p) * sum(spans)
    shown, tip, turn = [points[0]], points[0], 0
    for a, b, long in zip(points, points[1:], spans):
        if left <= 0: break
        k = min(1, left / long); tip = (lerp(a[0], b[0], k), lerp(a[1], b[1], k)); turn = math.degrees(math.atan2(b[1] - a[1], b[0] - a[0])); shown.append(tip); left -= long
    broken = seg(t, .6, .7); jolt = 7 * sin(26 * t) * bump(t, .6, .9)
    panel = rect(24, 34, 560, 440, 34, BLACK) + rect(24, 34, 560, 440, 34, None, STEEL, 12) + "".join(line(64, 114 + i * 76, 544, 114 + i * 76, "#3A4148", 5) for i in range(5)) + "".join(line(96 + i * 84, 70, 96 + i * 84, 440, STEEL, 5) for i in range(6))
    low = [(x, min(y, 440)) for x, y in shown]
    fill = ramp(poly([*low, (min(tip[0], 503), 440), (70, 440)], "@"), 0, 100, 0, 440, (0, RED, .75), (1, RED, .12)) if len(shown) > 1 else ""
    if broken: panel = clip(poly([(0, 0), (620, 0), (620, 520), (566, 520), (560, 462), (574, 430), (546, 436), (538, 398), (514, 426), (484, 402), (482, 436), (446, 440), (462, 476), (450, 520), (0, 520)], "#000"), panel) + path("M446 440L408 424L396 396M484 402L478 370M574 430L556 380L560 350", None, "#8A929A", 6)
    arrow = path("M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in shown), None, RED, 28) + group(poly([(-20, -46), (40, 0), (-20, 46)], RED, RED, 12), *tip, turn)
    bits, q = "", seg(t, .62, .98)
    if 0 < q < 1: bits = "".join(group(poly([(-13, -10), (14, -4), (-2, 13)], (STEEL, "#59636D", BLACK)[i % 3], WHITE, 5), 510 + dx * out(q), 470 - up * sin(pi * min(1, q * 1.15)) + 70 * q * q, 260 * q * (1 if dx > 0 else -1), opacity=min(1, 3 * (1 - q))) for i, (dx, up) in enumerate(((-96, 60), (-52, 110), (44, 120), (84, 70), (-20, 150))))
    return svg(620, 590, group(sticker(panel, 7) + clip(rect(0, 0, 452 if broken else 620, 600, 0, "#000"), fill), jolt * .6, 0) + sticker(arrow, 7) + bits)


@graphic("wallet_cash", "Portfel z gotówką", "objects", "once", 1.4, ways=("Napełnia się", "Pustoszeje"), tags="portfel pieniądze gotówka wypłata pusty pełny", scale=.3, x=.28)
def wallet_cash(t):
    LEATHER, DEEP, SEAM = "#B0632A", "#7E4218", "#E9A766"
    fat = back(seg(t, .3, .84), 1) if t > .3 else 0
    back_ = path("M64 214Q64 184 96 184H508Q540 184 540 214V330H64Z", DEEP) + rect(88, 200, 428, 100, 14, "#4A240C")
    notes = ""
    for i, (x, dy, turn) in enumerate(((76, -124, -7), (150, -140, 3), (110, -96, -2), (182, -86, 8))):
        k = seg(t, .04 + i * .12, .32 + i * .12)
        if k > 0: notes += group(banknote(0, 0, 340, 172, (GREEN, "#168043")[i % 2]) + path("M0 150V16A16 16 0 0 1 16 0H324A16 16 0 0 1 340 16V150", None, "#0F6E36", 6), x, 216 + dy + 10 - 190 * (1 - back(k, .9)), turn, (170, 86), opacity=seg(k, 0, .25))
    coins = ""
    for i, (x, y) in enumerate(((452, 178), (496, 196), (414, 192))):
        k = seg(t, .52 + i * .1, .74 + i * .1)
        if k > 0: coins += coin(x, y - 170 * (1 - k * k) - 14 * bump(k, .8, 1), 34, 1 if k > .9 else cos(9 * k))
    belly = 16 * fat
    front_d = f"M52 {262 - belly * .3:.1f}Q52 236 78 236H526Q552 236 552 {262 - belly * .3:.1f}V466Q552 {496 + belly:.1f} 518 {498 + belly:.1f}Q302 {500 + 1.8 * belly:.1f} 86 {498 + belly:.1f}Q52 {496 + belly:.1f} 52 466Z"
    front = path(front_d, LEATHER) + clip(path(front_d, "#000"), dark(path("M40 440Q300 500 470 440T540 220H580V560H40Z"), .2) + path(f"M80 264H528", None, WHITE, 12, opacity=".3")) + path("M78 282V462Q78 476 92 476H512Q526 476 526 462V282", None, SEAM, 7, stroke_dasharray="20 15")
    clasp = path("M448 326H566Q584 326 584 344V396Q584 414 566 414H448Q410 410 410 370T448 326Z", DEEP) + light(path("M446 338H560"), 0) + circle(456, 370, 21, OCHRE) + circle(456, 370, 14, YELLOW) + circle(451, 365, 5, WHITE)
    fly = ""
    if t < .2: fly = group("".join(ellipse(302 + s * 13, 150, 11, 15 + 5 * sin(90 * t), "#A9B3BB", transform=f"rotate({s * 38} 302 150)") for s in (-1, 1)) + ellipse(302, 158, 10, 15, BLACK), 130 * t + 14 * sin(40 * t), -240 * t, opacity=1 - seg(t, .1, .2))
    return svg(620, 588, group(sticker(back_ + clip(path("M-50 -60H700V300H-50Z", "#000"), notes + coins) + front + clasp, 8) + (sticker(fly, 4) if fly else ""), y=48))


def face_side(x, y, k, hair, talk=0.0) -> str:
    """Head from the side, looking right; talk = open mouth 0…1."""
    b = path("M150 92C196 72 242 92 246 128C247 144 244 150 248 160L268 192Q272 202 254 206L252 214" + f"Q262 220 250 226L{246 - 14 * talk:.1f} {229 + 2 * talk:.1f}L{252 - 2 * talk:.1f} {233 + 12 * talk:.1f}Q258 {238 + 10 * talk:.1f} 250 {242 + 12 * talk:.1f}" + "C250 272 232 280 210 274Q170 262 156 226Z", SKIN)
    b += path("M64 160C58 66 214 26 252 112C216 104 190 124 184 158Q184 184 160 206Q170 246 122 238C84 230 66 200 64 160Z", hair) + path("M104 112Q130 76 176 68", None, HAIR_LIGHT, 12) + ellipse(168, 186, 17, 22, SKIN) + path("M164 177q12 10 2 19", None, FOLD, 7)
    b += ellipse(222, 158, 8, 11, BLACK) + path("M206 134q16 -10 30 0", None, hair, 9) + circle(206, 216, 16, "#FF9A5C", opacity=".55")
    return group(b, x, y, 0, (160, 160), scale=k)


@graphic("whisper_secret", "Szept do ucha", "people", "once", 1.4, tags="szept sekret plotka tajemnica ucho cicho", scale=.36, x=.22)
def whisper_secret(t):
    near = inout(seg(t, .02, .3))
    wide = back(seg(t, .56, .78), 1.4) if t > .56 else 0
    talk = abs(sin(5 * pi * seg(t, .3, .95))) if t < .95 else 0
    lean = -16 + 16 * near
    # The listener looks at us, with one ear to the whisper
    nod = 3 * sin(pi * seg(t, .5, 1))
    ear = path("M396 218Q360 196 356 232T396 274Z", SKIN) + path("M388 232Q370 224 372 242T388 256", None, FOLD, 8)
    head = rect(448, 304, 64, 80, 20, FOLD) + path("M376 210C362 96 440 62 484 62S606 96 588 214Q604 290 574 330H392Q366 290 376 210Z", "#8A3B1E") + ear + ellipse(482, 224, 94, 112, SKIN) + path("M384 214C384 130 432 104 482 104S586 130 582 218Q566 176 520 150Q470 190 402 184Q388 194 384 214Z", "#8A3B1E") + path("M424 104Q452 82 494 80", None, "#C2643C", 12)
    for s in (-1, 1): head += ellipse(486 + s * 40, 230, 20 + 6 * wide, 20 + 9 * wide, WHITE, BLACK, 6) + circle(486 + s * 40 - 9, 230, 9, BLACK) + path(f"M{486 + s * 40 - 20} {190 - 14 * wide:.1f}q20 {-12 - 6 * wide:.1f} 40 0", None, "#8A3B1E", 9)
    head += circle(424, 270, 16, "#FF9A5C", opacity=".55") + circle(544, 270, 16, "#FF9A5C", opacity=".55") + path("M480 250q12 10 0 14", None, FOLD, 7)
    head += path("M462 292q22 14 46 0", None, "#7A2B12", 9) if wide < .05 else ellipse(486, 298, 15 + 5 * wide, 6 + 15 * wide, "#5A1710")
    listener = path("M352 500C352 410 394 372 446 364H516C580 372 616 412 618 500Z", GREEN) + dark(path("M516 364C580 372 616 412 618 500H560C560 430 550 390 500 364Z")) + path("M438 366Q482 410 526 366", None, WHITE, 18) + group(head, 0, 0, nod, (480, 370))
    speaker = path("M14 560C20 396 60 340 128 322H214C268 338 296 400 306 560Z", RED) + dark(path("M214 322C268 338 296 400 306 560H246C246 420 230 360 184 322Z")) + path("M126 250H206L214 334Q172 360 128 334Z", FOLD) + path("M112 326Q168 372 222 330", None, WHITE, 18) + face_side(6, 0, 1.0, HAIR, talk)
    hand = (286, 262)
    elbow = joint((236, 398), hand, 96, 96, 1)
    arm = limb([(120, 400), (196, 482), (270, 420), (300, 312)], WINE, 54) + line(300, 318, 303, 306, WHITE, 52) + path("M286 296C272 262 280 214 300 190Q318 178 322 196V292Q312 312 286 296Z", SKIN) + path("M298 196Q288 240 298 286M322 206Q308 240 318 288", None, FOLD, 7) + finger(290, 284, 268, 256, 24, 6)
    waves = "".join(path(f"M{334 + i * 15} {238 - i * 13}q{10 + i * 4} {13 + i * 13} 0 {26 + i * 26}", None, WHITE, 9, opacity=f"{max(0, sin(2 * pi * (2.5 * seg(t, .3, .95) - .16 * i))):.2f}") for i in range(2)) if .3 < t < .95 else ""
    return svg(660, 500, sticker(listener, 7) + group(sticker(speaker + arm, 7), 12 * near + 2, 0, lean * .5, (150, 500)) + waves)


@graphic("running_person", "Biegnąca osoba", "people", "loop", .9, rest=.06, tags="bieg biegnie osoba pośpiech sport ucieczka", scale=.3, x=.26)
def running_person(t):
    hip, ground = (262, 352 - 15 * cos(4 * pi * t + .5)), 590
    neck = (hip[0] + 42, hip[1] - 142)
    def leg(phase, color, shoe, sole):
        f = 2 * pi * (t + phase)
        a = (14 + 47 * sin(f)) * pi / 180
        flex = (16 + 98 * ((1 + cos(f + .55)) / 2) ** 1.7) * pi / 180
        knee = (hip[0] + 108 * sin(a), hip[1] + 108 * cos(a))
        b = a - flex
        foot = (knee[0] + 104 * sin(b), knee[1] + 104 * cos(b))
        toe = -math.degrees(b) * .8 + (14 if sin(f) < 0 else -8)
        return limb([hip, knee], color, 54) + limb([knee, foot], SKIN if color == STEEL else FOLD, 32) + limb([hip, (lerp(hip[0], knee[0], .9), lerp(hip[1], knee[1], .9))], color, 56) + group(limb([(0, -24), (0, -8)], RED, 33) + path("M-20 -12H16Q24 0 48 6Q58 12 54 24H-22Q-28 4 -20 -12Z", shoe) + path("M-22 22H54", None, sole, 9), *foot, toe)
    def arm(phase, sleeve, skin):
        a = (8 + 50 * sin(2 * pi * (t + phase))) * pi / 180
        s = (neck[0] - 8, neck[1] + 26)
        elbow = (s[0] + 72 * sin(a), s[1] + 72 * cos(a)); b = a + 1.62
        hand = (elbow[0] + 70 * sin(b), elbow[1] + 70 * cos(b))
        return limb([elbow, hand], skin, 26) + limb([s, elbow], skin, 30) + limb([s, (lerp(s[0], elbow[0], .55), lerp(s[1], elbow[1], .55))], sleeve, 42) + circle(*hand, 19, skin)
    x, y = neck
    trunk = path(f"M{x - 42} {y + 12}Q{x - 6} {y - 10} {x + 26} {y + 16}Q{x + 34} {y + 70} {hip[0] + 34} {hip[1] + 6}Q{hip[0]} {hip[1] + 22} {hip[0] - 34} {hip[1] + 2}Q{x - 62} {y + 70} {x - 42} {y + 12}Z", RED)
    trunk += clip(trunk, dark(path(f"M{x - 70} {y}L{x - 26} {y}Q{x - 34} {y + 80} {hip[0] - 4} {hip[1] + 30}H{hip[0] - 60}Z")) + path(f"M{x - 60} {y + 92}L{x + 60} {y + 74}", None, WHITE, 16))
    bounce = 9 * sin(4 * pi * t + 1.4)
    head = limb([(x - 2, y + 12), (x + 8, y - 20)], FOLD, 32) + path(f"M{x - 30} {y - 74}C{x - 70} {y - 78 + bounce:.1f} {x - 92} {y - 50 + bounce:.1f} {x - 104} {y - 26 + 2 * bounce:.1f}C{x - 78} {y - 26 + bounce:.1f} {x - 52} {y - 28} {x - 30} {y - 46}Z", HAIR)
    head += circle(x + 18, y - 62, 48, SKIN) + path(f"M{x + 62} {y - 66}l14 14q2 8 -12 8Z", SKIN) + path(f"M{x - 32} {y - 56}C{x - 40} {y - 124} {x + 50} {y - 130} {x + 62} {y - 84}Q{x + 20} {y - 92} {x + 6} {y - 66}Q{x - 2} {y - 34} {x - 20} {y - 34}Z", HAIR) + path(f"M{x - 32} {y - 74}Q{x + 14} {y - 104} {x + 64} {y - 82}", None, YELLOW, 13)
    head += ellipse(x + 46, y - 64, 6, 9, BLACK) + path(f"M{x + 38} {y - 38}q12 8 20 -2", None, "#7A2B12", 7) + ellipse(x + 4, y - 56, 9, 12, SKIN) + path(f"M{x + 2} {y - 60}q7 5 1 10", None, FOLD, 5)
    wind = "".join(line(20 + 90 * q, yy, 20 + 90 * q + 70, yy, WHITE, 13, opacity=f"{sin(pi * q) * .95:.2f}") for yy, q in ((236, t), (330, (t + .55) % 1), (430, (t + .3) % 1)))
    shadow = ellipse(272, ground + 4, 92 + 14 * cos(4 * pi * t + .5), 11, "#000", opacity=".28")
    return svg(520, 640, shadow + back_plate(wind, 6, .45) + sticker(arm(0, WINE, FOLD) + leg(.5, BLACK, "#A98A00", WHITE) + trunk + leg(0, STEEL, YELLOW, WHITE) + head + arm(.5, "#FF5A4E", SKIN), 7))


@graphic("head_in_hands", "Złapanie się za głowę", "people", "once", 1.2, tags="głowa rozpacz porażka błąd panika zaskoczenie", scale=.32, x=.27)
def head_in_hands(t):
    k = back(seg(t, .08, .42), .9) + antic(t) * 1.5
    open_ = back(seg(t, .3, .54), 1.5) if t > .3 else 0
    shake = 7 * sin(9 * pi * seg(t, .5, 1)) * (1 - seg(t, .5, 1)) ** .7
    body = path("M96 560C98 462 150 420 224 404H336C410 420 462 462 464 560Z", RED) + dark(path("M336 404C410 420 462 462 464 560H404C404 480 376 430 316 404Z")) + path("M222 406Q280 462 338 406", None, WHITE, 20) + rect(242, 340, 76, 88, 30, FOLD)
    head = path("M168 236C158 120 220 78 280 78S402 120 392 236Q402 268 386 292H174Q158 268 168 236Z", HAIR) + "".join(ellipse(280 + s * 104, 256, 18, 26, SKIN) for s in (-1, 1)) + ellipse(280, 246, 102, 122, SKIN) + path("M176 236C170 140 224 112 280 112S390 140 384 236Q370 186 336 164Q318 196 268 178Q206 174 176 236Z", HAIR) + path("M216 128Q240 104 284 100", None, HAIR_LIGHT, 13)
    head += "".join(ellipse(280 + s * 44, 250, 22 + 7 * open_, 22 + 11 * open_, WHITE, BLACK, 7) + circle(280 + s * 44, 252, 11 - 2 * open_, BLACK) + path(f"M{280 + s * 24} {208 - 10 * open_:.1f}L{280 + s * 66} {206 + 8 * open_:.1f}", None, HAIR, 11) for s in (-1, 1))
    head += path("M252 318H308", None, "#7A2B12", 10) if open_ < .08 else ellipse(280, 322, 20 + 9 * open_, 5 + 23 * open_, "#5A1710") + clip(ellipse(280, 322, 20 + 9 * open_, 5 + 23 * open_, "#000"), rect(250, 288, 60, 15, 0, WHITE) + ellipse(280, 352, 22, 15, RED))
    head += path("M280 270q-12 14 2 18", None, FOLD, 8)
    arms = ""
    for s in (-1, 1):
        shoulder, hand = (280 + s * 142, 470), (280 + s * lerp(170, 118, k), lerp(520, 176, k))
        elbow = (280 + s * lerp(196, 216, k), lerp(560, 336, k))
        wrist = (lerp(elbow[0], hand[0], .8), lerp(elbow[1], hand[1], .8))
        arms += limb([shoulder, elbow, wrist], WINE if s > 0 else "#E02E24", 62) + limb([wrist, (lerp(wrist[0], hand[0], .3), lerp(wrist[1], hand[1], .3))], WHITE, 50)
        fingers = "".join(finger(-s * (6 + .5 * d), .86 * d - 4, -s * (6 + .5 * d + .86 * long), .86 * d - 4 - .5 * long, 25, 6) for d, long in ((30, 54), (10, 70), (-10, 72), (-30, 58)))
        arms += group(finger(-s * 2, 26, -s * 26, 58, 26, 6) + fingers + ellipse(s * 4, 4, 30, 38, SKIN), *hand, s * 10 * (1 - k))
    q = seg(t, .42, .8)
    marks = "".join(line(*polar(280, 230, 178 + 12 * q, a), *polar(280, 230, 196 + 18 * q, a), YELLOW, 15, opacity=f"{min(1, 2.5 * sin(pi * q)):.2f}") for a in (-114, -90, -66)) if 0 < q < 1 else ""
    return svg(560, 560, back_plate(marks, 6, .5) * bool(marks) + sticker(group(body, 0, 0) + group(head + arms, shake, 0, shake * .35, (280, 430)), 7))


@graphic("views_counter", "Rosnące wyświetlenia", "screens", "once", 1.4, ways=("Rosną", "Maleją"), tags="wyświetlenia film oglądalność licznik widzowie popularność", scale=.38, x=.2)
def views_counter(t):
    p = seg(t, .06, .88); value = round(1000000 * (p ** 2.2 if p < 1 else 1))
    words = f"{value:,}".replace(",", "\u00a0")
    pulse = 1 + .1 * bump(t, .84, 1)
    screen = rect(28, 28, 664, 502, 36, BLACK) + clip(rect(52, 52, 616, 330, 20, "#000"), rect(52, 52, 616, 330, 0, "#2F6FDB") + circle(540, 130, 46, YELLOW) + path("M52 330L210 170L330 300L430 220L620 382H52Z", "#1D3F8F") + path("M210 170L168 213L200 204L222 226L246 209Z", WHITE) + path("M52 350Q260 290 420 340T668 320V390H52Z", GREEN))
    screen += rect(52, 352, 616, 30, 0, BLACK, opacity=".55") + rect(72, 362, 576, 11, 5, "#8A929A") + rect(72, 362, 40 + 536 * p, 11, 5, RED) + circle(112 + 536 * p, 367, 13, RED)
    play = circle(360, 206, 68, BLACK, opacity=".72") + path("M338 168V244L402 206Z", WHITE, WHITE, 10)
    wink = 1 - .9 * bump(t, .4, .5)
    eye = group(path("M66 456Q112 400 158 456Q112 512 66 456Z", WHITE, WHITE, 8) + circle(112, 456, 25, RED) + circle(112, 456, 11, BLACK) + circle(104, 447, 5, WHITE), about=(112, 456), stretch=(1, wink))
    number_ = group(label(186, 484, words, 84, mix(WHITE, YELLOW, p)), about=(186, 456), scale=pulse).replace('text-anchor="middle"', 'text-anchor="start"')
    q = seg(t, .82, 1)
    sparks = "".join(twinkle(x, y, r * sin(pi * min(1, q * 1.4) / 2 if q < 1 else pi / 2), YELLOW) for x, y, r in ((650, 420, 20), (672, 508, 14))) if q > 0 else ""
    return svg(720, 560, sticker(screen, 7) + play + eye + number_ + sparks)


@graphic("follow_button", "Przycisk Obserwuj", "screens", "once", 1.4, rest=.4, tags="obserwuj przycisk kliknij kanał subskrypcja kursor", scale=.4, y=.24)
def follow_button(t):
    come, press = inout(seg(t, .02, .34)), bump(t, .38, .58)
    done = seg(t, .49, .505)
    face = mix(RED, "#3A4148", done)
    size = 1 - .07 * press + .05 * bump(t, .56, .74)
    drop = 14 * press
    base = rect(44, 74, 672, 170, 85, mix(WINE, BLACK, done)) + rect(44, 54 + drop, 672, 170, 85, face) + light(path(f"M130 {76 + drop:.1f}H630Q650 {76 + drop:.1f} 664 {90 + drop:.1f}H96Q110 {76 + drop:.1f} 130 {76 + drop:.1f}Z"), .28)
    def words(text, x): return label(x, 170 + drop, text, 84, WHITE)
    if done < .5: base += group(line(112, 139 + drop, 172, 139 + drop, WHITE, 20) + line(142, 109 + drop, 142, 169 + drop, WHITE, 20)) + words("Obserwuj", 428)
    else: base += drawn(f"M100 {142 + drop:.1f}L122 {164 + drop:.1f}L162 {116 + drop:.1f}", seg(t, .5, .66), LIME, 20) + label(434, 166 + drop, "Obserwujesz", 68, WHITE)
    x, y = lerp(660, 560, come), lerp(244, 176, come)
    arrow = group(path("M0 0V112L27 88L45 130L68 120L50 79H86Z", BLACK, WHITE, 9), x, y + drop, 0, (0, 0), scale=1.35 - .14 * press, opacity=seg(t, 0, .1))
    q = seg(t, .46, .78)
    ring = circle(560, 176, 24 + 70 * out(q), None, YELLOW, 13 * (1 - q) + 1, opacity=f"{1 - q:.2f}") if 0 < q < 1 else ""
    return svg(790, 440, sticker(group(base, about=(380, 150), scale=size), 7) + ring + arrow)


@graphic("rocket_launch", "Start rakiety", "travel", "once", 1.4, rest=.8, tags="rakieta start kosmos premiera rozwój odlot", scale=.34, x=.28)
def rocket_launch(t):
    fire = seg(t, .06, .22); rise = seg(t, .24, 1) ** 1.9
    y = 250 - 226 * rise
    shake = 3.5 * sin(95 * t) * fire * (1 - rise)
    hull = path("M250 18C318 78 336 170 328 262L310 326H190L172 262C164 170 182 78 250 18Z", WHITE) + clip(path("M250 18C318 78 336 170 328 262L310 326H190L172 262C164 170 182 78 250 18Z", "#000"), rect(150, 0, 200, 98, 0, RED) + rect(150, 262, 200, 26, 0, RED) + dark(path("M268 0H360V340H276Q304 180 268 0Z"), .16))
    fin = lambda s: path(f"M{250 + s * 70} 208Q{250 + s * 136} 262 {250 + s * 126} 372L{250 + s * 58} 318Z", RED if s < 0 else WINE)
    rocket = fin(-1) + fin(1) + rect(206, 318, 88, 34, 8, STEEL) + hull + circle(250, 170, 41, STEEL) + circle(250, 170, 29, "#3B9DE8") + path("M232 164Q236 150 250 148", None, WHITE, 9) + path("M240 262L250 236L260 262V360L250 380L240 360Z", WINE)
    blaze = ""
    if fire > 0:
        long = min((120 + 90 * rise + 16 * sin(60 * t)) * fire, 672 - y - 346)
        for color, w, k in ((RED, 96, 1), (AMBER, 70, .76), (YELLOW, 42, .5)): blaze += path(f"M{250 - w / 2} 346Q{250 - w * .72} {346 + long * k * .5:.1f} {250 + 6 * sin(50 * t) * k:.1f} {346 + long * k:.1f}Q{250 + w * .72} {346 + long * k * .5:.1f} {250 + w / 2} 346Z", color)
    ground = 672
    smoke, noise = "", random.Random(6)
    for layer, color in enumerate(("#B9C0C6", "#E3E7EA")):
        for i in range(9):
            s = i - 4 + noise.uniform(-.25, .25)
            born = .1 + .05 * abs(s) * .6 + noise.uniform(0, .05)
            k = out(seg(t, born, born + .5))
            r = (noise.uniform(40, 58) - 5 * abs(s) - 10 * layer) * k
            if r > 2: smoke += circle(250 + s * (18 + 34 * k), ground - 12 - r * .55 - layer * 8, r, color)
        if rise > .02:
            for i in range(5):
                top = y + 430
                yy = lerp(ground - 40, min(ground - 40, top), i / 4)
                smoke += circle(250 + (12, -14, 10, -8, 0)[i] * (1 - layer * .4), yy, (46 - 5 * i - 9 * layer) * min(1, rise * 4), color)
    pad = rect(112, ground - 4, 276, 26, 10, STEEL) + "".join(line(x, ground + 2, x + 16, ground + 14, YELLOW, 7) for x in range(136, 370, 34))
    return svg(500, 710, sticker(pad, 6) + (sticker(smoke, 5) if smoke else "") + group(sticker(blaze + rocket, 7), shake, y))


@graphic("falling_crown", "Spadająca korona", "objects", "once", 1.4, ways=("Spada", "Wraca na miejsce"), tags="korona król upadek utrata władza porażka", scale=.32, x=.26)
def falling_crown(t):
    slip, fall = inout(seg(t, .06, .3)), seg(t, .26, .62)
    hop, roll = seg(t, .62, .8), seg(t, .8, .92)
    gold = "M-104 60L-122 -52Q-122 -62 -112 -56L-62 -8L-8 -92Q0 -102 8 -92L62 -8L112 -56Q122 -62 122 -52L104 60Z"
    crown = path(gold, YELLOW) + clip(path(gold, "#000"), dark(path("M30 -110H140V80H52Q70 0 30 -110Z")) + path("M-100 -34L-86 30", None, WHITE, 11, opacity=".7")) + rect(-108, 48, 216, 40, 12, OCHRE) + rect(-100, 54, 200, 9, 4, YELLOW) + circle(-118, -58, 15, RED) + circle(0, -98, 17, RED) + circle(118, -58, 15, RED) + "".join(circle(x, 69, 11, c) for x, c in ((-60, "#3B9DE8"), (60, "#3B9DE8")))
    gone = seg(t, .62, .9)
    crown += rect(-13, 57, 26, 24, 5, RED if gone <= 0 else "#8A5E00")
    if fall <= 0: x, y, turn = 176 + 42 * slip, 160 + 12 * slip, 26 * slip
    else: x, y, turn = lerp(218, 452, min(1, fall)), 172 + 268 * fall ** 2, 26 + 172 * fall
    if hop > 0: x, y, turn = 452 + 26 * out(hop), 440 - 62 * sin(pi * hop), 198 - 40 * hop
    if hop >= 1: y, turn = 440 - 12 * sin(pi * roll), 158 - 6 * sin(pi * roll)
    column = path("M62 254H290V292H62Z", "#DDE1E4") + rect(48, 280, 256, 26, 6, "#B4BBC1") + path("M92 306H260L270 530H82Z", "#E9ECEE") + "".join(rect(108 + i * 36, 318, 15, 204, 6, "#B4BBC1") for i in range(4)) + dark(path("M222 306H260L270 530H226Z")) + rect(54, 526, 244, 30, 6, "#B4BBC1")
    sag = 8 * (1 - slip)
    cushion = path(f"M62 246Q46 226 64 206Q120 {212 + sag:.1f} 176 {210 + sag:.1f}T288 206Q306 226 290 246Q176 268 62 246Z", RED) + path("M66 244Q176 266 286 244Q300 252 176 262Q60 254 66 244Z", WINE) + "".join(circle(px, py, 11, YELLOW) for px, py in ((58, 226), (294, 226))) + path("M92 220Q130 226 156 224", None, WHITE, 9, opacity=".5")
    body = sticker(column + cushion, 7)
    gem = ""
    if gone > 0:
        gx, gy = 440 - 88 * out(gone), 538 - 110 * abs(sin(pi * gone * 1.5)) * (1 - gone)
        gem = group(poly([(-20, -10), (-10, -22), (10, -22), (20, -10), (0, 16)], RED, RED, 5) + poly([(-10, -22), (10, -22), (0, -8)], "#FF9A8F"), gx, gy, 300 * (1 - gone) * -1)
    dust = "".join(ellipse(452 + s * (90 + 50 * q), 546 - 14 * q, 26 * (1 - q) + 6, 16 * (1 - q) + 4, "#C9CED2", opacity=f"{1 - q:.2f}") for q in [seg(t, .62, .84)] for s in (-1, 1)) if .62 < t < .84 else ""
    return svg(650, 580, group(body + dust + sticker(group(crown, x, y, turn) + gem, 7), -14))


@graphic("lightning_strike", "Uderzenie pioruna", "nature", "once", 1.2, tags="piorun błyskawica uderzenie moc nagle energia", scale=.32, x=.27)
def lightning_strike(t):
    hit = seg(t, .06, .2)
    ragged = lambda dx=0: [(300 + dx, 14), (150 + dx, 278), (246 + dx, 262), (168 + dx, 470), (400 + dx, 196), (296 + dx, 216), (404 + dx, 14)]
    flick = 1 if t > .5 or t < .26 else (.25 if .3 < t < .36 or .42 < t < .46 else 1)
    wide = 1 + .22 * bump(t, .18, .4)
    bolt = poly(ragged(), YELLOW, YELLOW, 14) + clip(poly(ragged(), "#000"), path("M404 14L296 216L400 196L168 470L150 470L262 240L300 14Z", AMBER, opacity=".55") + path("M322 30L192 256L276 244", None, WHITE, 20))
    bolt = group(sticker(sticker(bolt, 7, BLACK), 7), about=(168, 470), stretch=(wide, 1), opacity=flick)
    if hit < 1: bolt = clip(rect(0, -40, 560, 40 + 480 * hit, 0, "#000"), bolt) if hit > .02 else ""
    q, burst_ = seg(t, .18, .6), back(seg(t, .18, .4), 1.4) if t > .18 else 0
    earth = path("M36 508Q60 478 120 482L168 474L226 482Q300 474 380 484T520 510Q520 548 480 552H76Q36 548 36 508Z", STEEL) + dark(path("M36 512Q200 540 520 512Q520 548 480 552H76Q36 548 36 512Z"), .25)
    scar = "".join(drawn(d, out(seg(t, .18, .42)), AMBER, 11) for d in ("M168 486L130 506L96 500L66 520", "M168 486L196 512L186 536", "M168 486L232 500L270 494L326 518", "M168 486L150 520")) if t > .18 else ""
    flash = group(star(0, 0, 104, WHITE, .5, 11, -90, 8) + star(0, 0, 78, YELLOW, .5, 11, -78, 8), 168, 474, scale=burst_ * (1 - .45 * seg(t, .4, .9)), stretch=None) if burst_ > .02 else ""
    flash = clip(rect(0, 0, 560, 492, 0, "#000"), flash) if flash else ""
    bits, noise = "", random.Random(12)
    for i in range(10):
        a, far = -170 + i * 17.8, noise.uniform(130, 220)
        k = seg(t, .18, .74 + .02 * i)
        if 0 < k < 1:
            px, py = 168 + far * cos(a * pi / 180) * out(k), 474 + far * sin(a * pi / 180) * sin(pi * k) * 1.1
            bits += group(poly([(-14, -10), (12, -13), (15, 9), (-6, 14)], ("#59636D", STEEL, "#77828C")[i % 3], WHITE, 5), clamp(px, 22, 530), py, 400 * k, opacity=min(1, 4 * (1 - k)))
    return svg(560, 594, group(sticker(earth, 7) + scar + flash + bolt + bits, 0, 24 + 8 * bump(t, .18, .3)))


@graphic("treasure_chest", "Skrzynia skarbów", "objects", "once", 1.4, ways=("Otwiera się", "Zamyka się"), tags="skarb skrzynia złoto nagroda odkrycie bogactwo", scale=.32, x=.27)
def treasure_chest(t):
    WOOD, BARK = "#A85A24", "#74380F"
    p = back(seg(t, .16, .6), .7) if t > .16 else 0
    shake = 4 * sin(80 * t) * bump(t, 0, .2)
    c = cos(clamp(p, 0, 1.1) * 1.95)
    def straps(y, h): return "".join(rect(x, y, 46, h, 6, OCHRE) + rect(x, y, 14, h, 4, YELLOW) + "".join(circle(x + 23, yy, 7, "#8A5E00") for yy in (y + 18, y + h - 18) if h > 60) for x in (104, 450))
    def lid(inside):
        shape = "M70 0V-70Q74 -166 176 -170H424Q526 -166 530 -70V0Z"
        b = path(shape, BARK if inside else WOOD)
        inner = "".join(line(70, y, 530, y, BARK if not inside else "#552708", 8) for y in (-48, -96, -140)) + ("" if inside else light(rect(60, -164, 480, 22, 0), .22)) + straps(-172, 172)
        return b + clip(path(shape, "#000"), inner) + path(shape, None, OCHRE, 13)
    top = group(lid(c < 0), 0, 300, 0, (300, 0), stretch=(1, (c if c > 0 else -c * 2.0) if abs(c) > .03 else .03))
    rise = back(seg(t, .34, .72), 1.1) if t > .34 else 0
    rays = ""
    if rise > 0:
        rays = "".join(ramp(poly([(300 + i * 60 - 20, 300), (300 + i * 60 + 20, 300), (300 + i * 118 + 34, 300 - 276 * rise), (300 + i * 118 - 34, 300 - 276 * rise)], "@"), 0, 300, 0, 300 - 276 * rise, (0, "#FFF3B0", .95), (.5, YELLOW, .6), (1, YELLOW, 0)) for i in (-2, -1, 0, 1, 2))
    heap = ""
    if p > .2:
        spots = [(130, 262), (184, 236), (240, 212), (300, 200), (360, 210), (416, 236), (470, 262), (158, 286), (214, 262), (270, 244), (330, 242), (386, 262), (442, 286), (242, 290), (300, 280), (358, 292)]
        heap = ellipse(300, 304, 214, 88, "#A87400") + "".join(coin(x, y, 34) for x, y in spots)
        heap += group(poly([(-34, -12), (-18, -34), (18, -34), (34, -12), (0, 30)], RED, RED, 7) + poly([(-18, -34), (18, -34), (0, -12)], "#FF9A8F") + poly([(-34, -12), (0, -12), (0, 30)], "#FF6A5C"), 224, 206, -14) + group(poly([(-30, -10), (-15, -28), (15, -28), (30, -10), (0, 26)], "#3B9DE8", "#3B9DE8", 7) + poly([(-15, -28), (15, -28), (0, -10)], "#BFE3FF"), 392, 216, 12)
        heap += "".join(circle(276 + 13.4 * i, 226 + 46 * sin(pi * i / 9) - 8, 9, WHITE) for i in range(10))
        heap = clip(rect(-20, -100, 660, 420, 0, "#000"), group(heap, 0, 120 * (1 - rise)))
    base = rect(70, 300, 460, 220, 20, WOOD) + "".join(line(76, y, 524, y, BARK, 8) for y in (370, 440)) + dark(path("M470 300H530V500Q530 520 510 520H470Z")) + straps(300, 220) + rect(62, 292, 476, 34, 10, OCHRE) + rect(62, 292, 476, 11, 5, YELLOW) + rect(256, 296, 88, 98, 14, OCHRE) + rect(264, 302, 72, 84, 10, YELLOW) + circle(300, 336, 13, BLACK) + path("M294 340H306L311 368H289Z", BLACK) + rect(82, 516, 60, 22, 6, BARK) + rect(458, 516, 60, 22, 6, BARK)
    back_, front = (top, "") if c < 0 else ("", top)
    b = sticker(back_, 7) * bool(back_) + rays + sticker(heap + base + front, 7)
    s = seg(t, .66, 1)
    if s > 0: b += "".join(twinkle(x, y, r * max(0, sin(pi * clamp(s * 1.3 - d) * .72)), WHITE) for x, y, r, d in ((300, 178, 34, 0), (150, 236, 24, .15), (462, 230, 28, .3)))
    return svg(600, 560, group(b, 0, 8, shake * .4, (300, 530)))
