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
