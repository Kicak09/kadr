"""Pack "Światło": quiet drawings for reading, reflection, memory and faith."""
import random

from .kit import *

GRAPHICS, graphic = catalogue()

WHITE, CREAM, GOLD, WINE, NAVY = "#F7F7F5", "#F5EBD9", "#E3B565", "#7A1F2B", "#15233F"
BRONZE, SUN, LIGHT, OLIVE, LEAF = "#B07C35", "#FFC65A", "#FFF3CF", "#5F7D4F", "#86A565"
WOOD, WOOD_DARK, WOOD_LIGHT = "#8A5A34", "#5E3A20", "#AF7A4A"
SKIN, SKIN_DARK, MIST, SLATE = "#E3B08C", "#C48A66", "#C9D3DF", "#5B7A99"
FADE = {"entrance": "fade", "loop": "none", "exit": "fade", "length": 0.4, "strength": 1}


# MARK: Pieces of this pack

def smooth(points, closed=False) -> str:
    """Path of a soft curve through the points."""
    n = len(points)
    at = (lambda i: points[i % n]) if closed else (lambda i: points[int(clamp(i, 0, n - 1))])
    d = f"M{points[0][0]:.2f} {points[0][1]:.2f}"
    for i in range(n if closed else n - 1):
        a, b, c, e = at(i - 1), at(i), at(i + 1), at(i + 2)
        d += f"C{b[0] + (c[0] - a[0]) / 6:.2f} {b[1] + (c[1] - a[1]) / 6:.2f} {c[0] - (e[0] - b[0]) / 6:.2f} {c[1] - (e[1] - b[1]) / 6:.2f} {c[0]:.2f} {c[1]:.2f}"
    return d + ("Z" if closed else "")


def flame(x, y, h, bend=0.0, halo=0.0) -> str:
    """Candle flame standing on (x, y); bend moves the tip by a share of the height."""
    if h < 1: return ""
    def drop(h, w, b): return f"M{x:.2f} {y:.2f}C{x - w:.2f} {y:.2f} {x - w * 1.05:.2f} {y - h * .42:.2f} {x + b * h * .4:.2f} {y - h * .74:.2f}Q{x + b * h * .8:.2f} {y - h * .88:.2f} {x + b * h:.2f} {y - h:.2f}Q{x + b * h * .9 + w * .3:.2f} {y - h * .8:.2f} {x + w * .62 + b * h * .4:.2f} {y - h * .55:.2f}C{x + w * 1.1:.2f} {y - h * .3:.2f} {x + w:.2f} {y:.2f} {x:.2f} {y:.2f}Z"
    return (glow(x, y - h * .45, h * 1.5, SUN, halo) if halo else "") + path(drop(h, h * .34, bend), "#F59A2E") + path(drop(h * .66, h * .2, bend * .8), LIGHT)


def star4(x, y, r, color, thin=.16, **more) -> str:
    q = r * thin
    return path(f"M{x:.2f} {y - r:.2f}Q{x + q:.2f} {y - q:.2f} {x + r:.2f} {y:.2f}Q{x + q:.2f} {y + q:.2f} {x:.2f} {y + r:.2f}Q{x - q:.2f} {y + q:.2f} {x - r:.2f} {y:.2f}Q{x - q:.2f} {y - q:.2f} {x:.2f} {y - r:.2f}Z", color, **more)


def cloud(x, y, s, light, dark) -> str:
    """Cloud with a flat base in the middle of (x, y), 2·s wide."""
    puffs = [(-.68, -.2, .3), (-.3, -.48, .4), (.18, -.6, .36), (.5, -.32, .34), (.74, -.17, .25)]
    def shape(dx, dy, color): return rect(x + dx - s * .95, y + dy - s * .36, s * 1.94, s * .36, round(s * .18, 1), color) + "".join(circle(x + dx + a * s, y + dy + b * s, r * s, color) for a, b, r in puffs)
    return shape(0, 0, dark) + clip(shape(0, 0, "#000"), shape(-s * .05, -s * .13, light))


# MARK: Nature

@graphic("sunrise_horizon", "Wschód słońca", "nature", "once", length=2, ways=("Wschodzi", "Zachodzi"), scale=.34, animation=FADE, tags="wschód poranek nadzieja nowy dzień początek słońce")
def sunrise_horizon(t):
    p = inout(seg(t, .04, .8))
    y = lerp(352, 196, p)
    back_hill = "M40 300C110 262 170 262 236 286S380 322 452 268S560 250 600 268V420H40Z"
    front = "M40 356C130 316 220 322 300 352S480 384 600 326V400Q600 436 564 436H76Q40 436 40 400Z"
    sun = glow(320, y, 188, SUN, .3 + .5 * p)
    for i in range(13):
        a = pi + pi * i / 12
        r = 112 + 12 * (i % 2)
        q = out(seg(p, .45 + .02 * abs(i - 6), 1))
        if q > 0: sun += line(320 + r * cos(a), y + r * sin(a), 320 + (r + 44 * q * (1 if i % 2 else .7)) * cos(a), y + (r + 44 * q * (1 if i % 2 else .7)) * sin(a), GOLD, 11)
    sun += circle(320, y, 88, mix("#EE8A3C", SUN, p))
    land = path(back_hill, mix("#2A3A55", "#7F9A62", p)) + path(front, mix(NAVY, "#4F6E47", p))
    land += path("M40 356C130 316 220 322 300 352S480 384 600 326V344C480 402 380 386 300 368S130 334 40 374Z", mix("#22324F", "#F0C878", p), opacity=.85)
    return svg(640, 460, clip(path("M0 0H640V300H600V400Q600 436 564 436H76Q40 436 40 400V300H0Z", "#000"), sun + land))


@graphic("moon_phases", "Fazy księżyca", "nature", "whole", rest=.4, ways=("Przybywa", "Ubywa"), scale=.24, x=.3, y=-.12, tags="księżyc noc czas przemijanie pełnia nów")
def moon_phases(t):
    k, r = cos(pi * t), 206
    marks = [(170, 190, 62, 50), (236, 150, 48, 34), (262, 232, 44, 36), (180, 268, 34, 24), (324, 190, 30, 44), (300, 296, 26, 16)]
    craters = [(212, 352, 25), (302, 368, 15), (366, 268, 17), (128, 330, 13), (338, 118, 13), (256, 90, 10), (404, 212, 10), (252, 318, 11)]
    def face(base, sea, rim, pit):
        body = circle(250, 250, r, base) + "".join(ellipse(x, y, a, b, sea) for x, y, a, b in marks)
        return body + "".join(circle(x, y, q, rim) + circle(x + q * .16, y + q * .18, q * .74, pit) for x, y, q in craters)
    lit = f"M250 {250 - r}A{r} {r} 0 0 1 250 {250 + r}A{abs(k) * r:.2f} {r} 0 0 {0 if k > 0 else 1} 250 {250 - r}Z"
    body = circle(250, 250, r + 8, "#3B4C6C") + face("#1B2945", "#16223B", "#22324F", "#141F37")
    if t > .01: body += clip(path(lit, "#000"), face("#F3E8CF", "#D9C8A2", "#FFF9EA", "#CDBB94"))
    return svg(500, 500, body)


@graphic("starry_sky", "Gwiaździste niebo", "nature", "loop", rest=.62, scale=.7, y=-.2, animation=FADE, tags="gwiazdy noc niebo cisza wieczność spadająca gwiazda")
def starry_sky(t):
    rng, body = random.Random(11), ""
    spots = [(92, 92, 38), (222, 62, 18), (330, 142, 30), (150, 214, 24), (60, 330, 20), (260, 292, 42), (420, 66, 18), (500, 236, 22), (400, 380, 28), (180, 410, 22), (560, 420, 38), (690, 330, 24), (740, 200, 18), (724, 72, 32), (590, 96, 18), (650, 222, 14), (300, 440, 14), (480, 330, 13), (730, 440, 16), (60, 210, 13)]
    for i, (x, y, r) in enumerate(spots):
        n, phase = rng.choice((1, 1, 2)), rng.random()
        power = .5 + .5 * wave(t, n, phase)
        size = r * (.62 + .38 * power)
        color = GOLD if i % 3 == 0 else WHITE
        body += star4(x, y, size * 1.25, color, .22)
    q = seg(t, .4, .82)
    if 0 < q < 1:
        head, tail = out(q), max(0, out(q) - .42 * sin(pi * q))
        x0, y0, x1, y1 = lerp(250, 640, tail), lerp(30, 280, tail), lerp(250, 640, head), lerp(30, 280, head)
        fade = clamp(min(q * 8, (1 - q) * 4))
        nx, ny = -.54 * 9, .84 * 9
        body += group(poly([(x0, y0), (x1 + nx, y1 + ny), (x1 - nx, y1 - ny)], SUN) + star4(x1, y1, 34, LIGHT, .24), opacity=fade)
    return svg(800, 500, back_plate(body, 12, .4))


@graphic("parting_clouds", "Rozstępujące się chmury", "nature", "once", length=2, ways=("Rozstępują się", "Zasłaniają"), scale=.46, y=-.18, animation=FADE, tags="chmury światło nadzieja niebo ulga promienie")
def parting_clouds(t):
    p = inout(seg(t, .05, .8))
    global_light = seg(p, .15, 1)
    beams = ""
    for x0, x1, w, late in ((348, 214, 64, .2), (384, 330, 58, .1), (424, 466, 66, 0), (460, 606, 60, .25)):
        q = seg(global_light, late, 1)
        length = out(q)
        bx, by = lerp(x0, x1, length), lerp(150, 474, length)
        beams += path(f"M{x0 - 16} 150H{x0 + 16}L{bx + w * length:.1f} {by:.1f}H{bx - w * length:.1f}Z", "url(#ray)", opacity=f"{q:.3f}")
    rays = f'<linearGradient id="ray" x1="0" y1="150" x2="0" y2="474" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="{SUN}"/><stop offset=".55" stop-color="{SUN}" stop-opacity=".75"/><stop offset="1" stop-color="{GOLD}" stop-opacity=".12"/></linearGradient>'
    sun = glow(404, 160, 150, SUN, .9 * p) + circle(404, 166, 58 * out(p), LIGHT)
    left = cloud(lerp(300, 196, p), 226, 168, "#FFFFFF", "#AFC0D3") + cloud(lerp(214, 134, p), 268, 106, "#E6ECF3", "#93A7BE")
    right = cloud(lerp(504, 606, p), 232, 172, "#FFFFFF", "#AFC0D3") + cloud(lerp(590, 668, p), 274, 104, "#E6ECF3", "#93A7BE")
    return svg(800, 500, rays + sun + beams + back_plate(left + right, 12, .25))


@graphic("rain_on_glass", "Deszcz na szybie", "nature", "loop", rest=.45, scale=.6, animation=FADE, tags="deszcz smutek szyba melancholia jesień krople")
def rain_on_glass(t):
    def bead(x, y, r, stretch=1.0):
        d = f"M{x:.2f} {y - r * 1.25 * stretch:.2f}C{x + r * .75:.2f} {y - r * .75 * stretch:.2f} {x + r:.2f} {y - r * .1:.2f} {x + r:.2f} {y + r * .15:.2f}A{r:.2f} {r:.2f} 0 0 1 {x - r:.2f} {y + r * .15:.2f}C{x - r:.2f} {y - r * .1:.2f} {x - r * .75:.2f} {y - r * .75 * stretch:.2f} {x:.2f} {y - r * 1.25 * stretch:.2f}Z"
        return path(d, "#5F87AE") + group(path(d, "#B9D6EE"), about=(x, y), stretch=(.78, .8), y=r * .1) + ellipse(x - r * .32, y - r * .22, r * .2, r * .32, "#FFFFFF") + path(f"M{x - r * .42:.2f} {y + r * .62:.2f}Q{x:.2f} {y + r * .92:.2f} {x + r * .46:.2f} {y + r * .56:.2f}", None, "#EAF6FF", max(3, r * .14))
    body = ""
    runs = [(110, 0.0, 37, 60, 530), (268, .36, 41, 80, 535), (420, .68, 36, 66, 520), (548, .18, 39, 72, 530)]
    small = [(50, 150, 20), (110, 250, 26), (110, 420, 22), (188, 120, 25), (196, 330, 19), (268, 210, 26), (268, 400, 22), (346, 110, 19), (350, 280, 27), (340, 500, 23), (190, 510, 26), (420, 180, 23), (420, 390, 26), (486, 100, 21), (490, 280, 19), (548, 230, 25), (548, 440, 23), (478, 510, 21), (46, 350, 23), (56, 530, 19), (608, 130, 19), (606, 340, 22)]
    for x, y, r in small:
        size = 1.0
        for rx, late, _, top, bottom in runs:
            if rx == x:
                hit = .25 + .6 * ((y - 30 - top) / (bottom - top))
                age = (t - late - hit) % 1
                size = inout(seg(age, .12, .7))
        if size > .05: body += bead(x, y, r * size)
    for x, late, r, top, bottom in runs:
        q = (t - late) % 1
        if q > .93: continue
        fall = seg(q, .25, .85)
        y = lerp(top, bottom, fall ** 1.25)
        size = r * inout(seg(q, 0, .22)) * (1 - inout(seg(q, .85, .93)))
        tail = max(top, y - 170 * fall)
        if fall > .03: body += path(f"M{x} {tail:.1f}L{x + r * .5:.1f} {y:.1f}H{x - r * .5:.1f}Z", "#9CC1E0", opacity=f"{.75 * (1 - seg(q, .85, .93)):.3f}")
        if size > 1: body += bead(x, y, size, 1 + .35 * sin(pi * fall))
    return svg(650, 600, body)


@graphic("water_ripple", "Kropla i kręgi", "nature", "loop", rest=.72, scale=.28, y=.12, tags="kropla woda spokój wpływ kręgi")
def water_ripple(t):
    cx, cy, hit = 300, 370, .42
    pool = ellipse(cx, cy, 272, 100, "#2F5B84") + ellipse(cx, cy - 5, 262, 92, "#5C93BF")
    rings = ""
    for k in range(3):
        age = (t - hit - .13 * k) % 1
        if age < .8:
            q = age / .8
            r = 18 + 226 * out(q)
            rings += ellipse(cx, cy - 5, r, r * .35, None, "#E9F6FF", 13 * (1 - q) + 5, opacity=f"{1 - q ** 2:.3f}")
    body = pool + clip(ellipse(cx, cy - 5, 262, 92, "#000"), rings + path("M92 338Q150 306 232 298", None, "#A9CFEA", 10, opacity=.9))
    q = t / hit
    if q < 1:
        y = lerp(100, cy - 8, q * q)
        s = clamp(q * 6)
        drop = f"M{cx} {y - 82 * s:.1f}C{cx + 14 * s:.1f} {y - 50 * s:.1f} {cx + 32 * s:.1f} {y - 34 * s:.1f} {cx + 32 * s:.1f} {y - 6 * s:.1f}A{32 * s:.1f} {32 * s:.1f} 0 0 1 {cx - 32 * s:.1f} {y - 6 * s:.1f}C{cx - 32 * s:.1f} {y - 34 * s:.1f} {cx - 14 * s:.1f} {y - 50 * s:.1f} {cx} {y - 82 * s:.1f}Z"
        body += clip(path(f"M0 0H600V{cy - 5}H0Z", "#000"), path(drop, "#5C93BF", "#2F5B84", 10) + ellipse(cx - 12 * s, y - 14 * s, 6 * s, 13 * s, WHITE))
    else:
        q = seg(t, hit, .8)
        for side, height, far in ((-1, 96, 62), (1, 96, 62), (-.35, 140, 26), (.4, 126, 30)):
            x, y = cx + side * (18 + 66 * q), cy - 10 - height * 4 * q * (1 - q)
            if q < .97: body += circle(x, y, 13 * (1 - q * .5), "#5C93BF", "#2F5B84", 6)
    return svg(600, 500, body)


@graphic("sea_waves", "Spokojne fale", "nature", "loop", length=3, scale=.6, y=.26, animation=FADE, tags="morze fale spokój oddech woda")
def sea_waves(t):
    body = ""
    for k, (y, color, foam, high, thick) in enumerate(((104, "#8FBEDB", "#F4FBFF", 25, 92), (180, "#4A84AE", "#DDF0FA", 29, 96), (262, "#27557F", "#F4FBFF", 27, 84))):
        turn = 2 * pi * (k * .37) + 1.5 * wave(t, 1, k * .14)
        lift = 9 * wave(t, 1, k * .14 + .25)
        def edge(x): return sin(pi * clamp((x - 26) / 748)) ** .75
        upper = []
        for i in range(97):
            u = 26 + 748 * i / 96
            a = 2 * pi * u / 249 - turn
            upper.append((u - high * 1.05 * sin(a) * edge(u), y + (lift - high * cos(a)) * edge(u)))
        lower = [(26 + 748 * i / 24, y + thick * edge(26 + 748 * i / 24)) for i in range(25)]
        rim = [(x, b + min(14, 30 * edge(x))) for x, b in upper]
        body += path(smooth(upper) + "L" + smooth(lower[::-1])[1:] + "Z", color) + path(smooth(upper) + "L" + smooth(rim[::-1])[1:] + "Z", foam)
    return svg(800, 370, body)


@graphic("sail_boat", "Łódź na wodzie", "nature", "loop", length=3, scale=.26, x=.28, y=.05, tags="łódź podróż życia wiatr jezioro zaufanie żagiel")
def sail_boat(t):
    turn, belly = 5 * wave(t), 1 + .45 * wave(t, 1, .2)
    b = 34 * belly
    main = f"M262 78Q{262 + 118 + b:.1f} {200 + b * .1:.1f} {408 + b * .2:.1f} 330Q340 {342 + b * .2:.1f} 262 330Z"
    jib = f"M240 104Q{188 + b * .5:.1f} 230 112 326Q180 {334 + b * .2:.1f} 240 326Z"
    ship = rect(243, 52, 16, 318, 6, WOOD_DARK) + path(jib, "#E7D8BC") + path(main, CREAM)
    ship += clip(path(main, "#000"), path(f"M262 78Q{262 + 66 + b:.1f} 210 {338 + b * .4:.1f} 345H262Z", "#FFFFFF") + line(255, 180, 440, 200, "#D8C6A2", 8) + line(255, 262, 470, 280, "#D8C6A2", 8))
    ship += line(250, 338, 416, 338, WOOD_DARK, 13)
    ship += path(f"M259 54Q{288 + 8 * wave(t, 2):.1f} {52 + 6 * wave(t, 2, .2):.1f} 318 {64 + 8 * wave(t, 2, .4):.1f}Q286 {78 + 4 * wave(t, 2, .3):.1f} 259 80Z", WINE)
    hull = "M66 362Q250 392 440 356Q424 432 366 452H146Q92 432 66 362Z"
    ship += path(hull, WOOD) + clip(path(hull, "#000"), path("M60 402Q250 428 446 398V460H60Z", "#6F4526") + path("M60 402Q250 428 446 398", None, WOOD_DARK, 7) + path("M66 362Q250 392 440 356", None, WOOD_LIGHT, 30))
    sea = ""
    for k, (y, color) in enumerate(((428, "#5C93BF"), (456, "#2F5B84"))):
        points = [(30 + 440 * i / 40, y + 9 * sin(2 * pi * (i / 40 * 4 - (1 if k else -1) * t + k * .3))) for i in range(41)]
        sea += path(smooth(points) + f"C462 {y + 46 - 20 * k} 420 {y + 46 - 20 * k} 380 {y + 46 - 20 * k}H120C80 {y + 46 - 20 * k} 40 {y + 46 - 20 * k} 30 {points[0][1]:.1f}Z", color)
    return svg(500, 500, group(ship, y=4 * wave(t, 1, .3), turn=turn, about=(250, 430)) + sea)


@graphic("lighthouse", "Latarnia morska", "nature", "loop", length=3, rest=.06, scale=.32, x=.28, tags="latarnia drogowskaz światło nadzieja kierunek morze")
def lighthouse(t):
    beams, front = "", 0.0
    for start in (0, .5):
        a = 2 * pi * (t + start)
        reach, toward = cos(a), sin(a)
        wide = 20 + 44 * abs(reach) + 18 * max(0, toward)
        x = 300 + 270 * reach
        beams += path(f"M300 126L{x:.1f} {126 - wide:.1f}Q{x + 14 * reach:.1f} 126 {x:.1f} {126 + wide:.1f}Z", "url(#beam)")
        front = max(front, toward)
    grade = f'<radialGradient id="beam" cx="300" cy="126" r="285" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="{SUN}"/><stop offset=".6" stop-color="{SUN}" stop-opacity=".72"/><stop offset="1" stop-color="{SUN}" stop-opacity=".08"/></radialGradient>'
    tower = "M252 176H348L374 500H226Z"
    body = path(tower, WHITE) + clip(path(tower, "#000"), rect(200, 236, 200, 58, 0, WINE) + rect(200, 356, 200, 62, 0, WINE) + path("M322 170H400V510H338Z", "#000", opacity=.16))
    body += path("M284 206a16 16 0 0 1 32 0v14h-32z", NAVY) + path("M284 322a16 16 0 0 1 32 0v14h-32z", NAVY) + path("M276 500V462a24 24 0 0 1 48 0v38z", NAVY)
    body += rect(262, 92, 76, 74, 4, "#33456A") + rect(272, 98, 56, 62, 4, mix("#F2C46A", LIGHT, front)) + rect(296, 94, 8, 70, 0, "#33456A")
    body += path("M250 94Q300 34 350 94Z", WINE) + circle(300, 54, 11, WINE) + rect(234, 160, 132, 20, 6, NAVY)
    body += "".join(line(x, 160, x, 134, NAVY, 7) for x in (240, 360)) + line(238, 136, 262, 136, NAVY, 7) + line(338, 136, 362, 136, NAVY, 7)
    rock = path("M104 556L146 512L196 502L232 480L300 490L372 478L418 508L462 516L500 556Q490 576 460 576H140Q112 576 104 556Z", "#5D6675") + path("M146 512L196 502L232 480L300 490L262 520L200 528L168 548L104 556Z", "#8791A1") + path("M372 478L418 508L390 530L340 516Z", "#8791A1")
    return svg(600, 600, grade + beams + rock + body + glow(300, 128, 86 + 36 * front, LIGHT, .35 + .6 * front))


@graphic("sprouting_seed", "Kiełkujące ziarno", "nature", "once", length=2.4, ways=("Kiełkuje", "Cofa się"), scale=.28, x=.28, y=.08, tags="ziarno wzrost początek cierpliwość życie kiełek roślina")
def sprouting_seed(t):
    root, shoot, leaves = inout(seg(t, .05, .4)), inout(seg(t, .3, .68)), seg(t, .58, .92)
    ground = 336
    soil = path(f"M36 {ground}Q120 {ground - 20} 230 {ground - 8}T424 {ground}V546Q424 574 396 574H64Q36 574 36 546Z", "#5B3A26")
    soil += path(f"M36 {ground}Q120 {ground - 20} 230 {ground - 8}T424 {ground}V{ground + 32}Q330 {ground + 14} 230 {ground + 28}T36 {ground + 30}Z", "#7D5335")
    soil += "".join(ellipse(x, y, a, b, c) for x, y, a, b, c in ((92, 430, 24, 17, "#8E7762"), (366, 408, 20, 14, "#8E7762"), (344, 512, 27, 18, "#8E7762"), (110, 524, 16, 11, "#8E7762"), (384, 462, 9, 7, "#7D5335"), (146, 396, 9, 7, "#7D5335"), (68, 484, 9, 7, "#7D5335"), (290, 548, 9, 7, "#7D5335")))
    roots = drawn("M230 424C234 456 222 480 230 512S226 540 232 550", root, "#EBD9B4", 15)
    for d, start in (("M228 466C208 478 194 480 176 496", .45), ("M227 484C250 494 262 500 278 520", .55), ("M229 516C212 526 204 530 192 546", .75)): roots += drawn(d, seg(root, start, 1), "#EBD9B4", 9)
    top = lerp(400, 128, shoot)
    hook = 34 * (1 - out(seg(shoot, .5, 1))) * min(1, shoot * 4)
    stem = f"M230 404C224 {lerp(400, 330, shoot):.1f} 236 {lerp(400, 230, shoot):.1f} {230 + hook * .4:.1f} {top:.1f}"
    green = path(stem, None, "#6E9A4A", 17) if shoot > .02 else ""
    def leaf(side, size, y, angle):
        if size < .02: return ""
        blade = path("M0 0C26 -58 92 -84 158 -62C140 -6 70 30 0 0Z", "#8DBB5C") + path("M0 0C50 -10 110 -36 158 -62C140 -6 70 30 0 0Z", "#6E9A4A") + path("M8 -3Q70 -22 122 -48", None, "#D3E6AE", 7)
        return f'<g transform="translate({230 + hook * .4:.1f} {y:.1f}) scale({side} 1) rotate({angle:.2f}) scale({size:.3f})">{blade}</g>'
    q = back(leaves, 1.0) if leaves else 0
    pair = leaf(1, .25 * seg(shoot, .5, 1) + .85 * q, top + 4, lerp(-62, 4, q)) + leaf(-1, .25 * seg(shoot, .5, 1) + .75 * q, top + 6, lerp(-62, -4, q))
    split = 9 * root
    seed = group(ellipse(230, 408, 44, 30, "#D9A75C") + path("M190 402Q214 382 246 384", None, "#F3D294", 9), turn=-14, about=(230, 408)) + (path(f"M228 {436 - split:.1f}Q236 416 230 {404 - split:.1f}", None, "#7D5335", 7) if root > .05 else "")
    return svg(460, 600, soil + roots + green + seed + pair)


@graphic("opening_flower", "Rozkwitający kwiat", "nature", "once", length=2.2, ways=("Rozkwita", "Zamyka się"), scale=.3, x=.28, tags="kwiat rozkwit piękno wiosna wdzięczność płatki")
def opening_flower(t):
    base = (250, 300)
    def petal(angle, long, wide, color, edge):
        d = f"M250 300C{250 - wide:.1f} {300 - long * .25:.1f} {250 - wide * 1.05:.1f} {300 - long * .72:.1f} 250 {300 - long:.1f}C{250 + wide * 1.05:.1f} {300 - long * .72:.1f} {250 + wide:.1f} {300 - long * .25:.1f} 250 300Z"
        return group(path(d, color, edge, 6) + path(f"M250 {300 - long * .16:.1f}Q246 {300 - long * .4:.1f} 250 {300 - long * .66:.1f}", None, edge, 5), turn=angle, about=base)
    def opened(a, b): return back(seg(t, a, b), .9)
    outer, middle, inner = opened(.06, .5), opened(.24, .68), opened(.42, .86)
    stem = path("M250 310C258 390 238 460 250 570", None, OLIVE, 18)
    stem += path("M247 500C190 490 140 440 128 372C200 384 246 430 247 500Z", LEAF) + path("M247 500C214 450 176 410 128 372C140 440 190 490 247 500Z", OLIVE)
    stem += path("M248 540C300 534 350 500 366 440C300 446 254 482 248 540Z", LEAF) + path("M248 540C286 500 322 474 366 440C350 500 300 534 248 540Z", OLIVE)
    white, warm, edge = "#FFFFFF", "#F6EBDD", "#D8C2A6"
    body = ""
    for side in (-1, 1): body += petal(side * lerp(5, 88, outer), lerp(196, 210, outer), lerp(48, 50, outer), "#EBDCC8", edge)
    for side in (-1, 1): body += petal(side * lerp(7, 60, outer), 216, 54, warm, edge)
    body += petal(0, 226, 56, "#EBDCC8", edge)
    for side in (-1, 1): body += petal(side * lerp(6, 34, middle), 220, 54, warm, edge)
    if inner > .02:
        for a in (-26, -13, 0, 13, 26): body += group(line(250, 290, 250, 300 - 120 * inner, GOLD, 8) + circle(250, 300 - 126 * inner, 11, "#D9932F"), turn=a * inner, about=base)
    for side, a in ((-1, 58), (1, 58), (-1, 22), (1, 22)):
        part, squash = (middle, .74) if a > 40 else (inner, .56)
        body += petal(side * lerp(8 if a > 40 else 5, a, part), lerp(208, 208 * squash, part), lerp(52, 50, part), white, edge)
    cup = path("M206 300Q250 344 294 300Q282 274 250 282Q218 274 206 300Z", OLIVE) + path("M206 300Q250 344 294 300Q250 318 206 300Z", "#4A653D")
    return svg(500, 600, stem + back_plate(body, 10, .3) + cup)


@graphic("falling_leaf", "Spadający liść", "nature", "once", length=2.4, scale=.28, x=.28, animation=FADE, tags="liść jesień przemijanie odpuścić strata spada")
def falling_leaf(t):
    q = seg(t, 0, .84)
    fall = q * (1 + .06 * sin(6 * pi * q))
    sway = sin(3 * pi * q) * (1 - q * .55)
    flip = cos(2 * pi * inout(seg(t, .22, .66)))
    x, y = 270 + 120 * sway, lerp(150, 420, fall)
    turn = 40 + 46 * cos(3 * pi * q) * (1 - q) + lerp(0, 34, inout(seg(t, .6, .84))) + 5 * sin(3 * pi * seg(t, .84, .97)) * (1 - seg(t, .84, .97))
    front = flip >= 0
    base, dark, vein = ("#E9A92F", "#C9821F", "#8C5316") if front else ("#C98A3A", "#A96C28", "#7A4715")
    edge = [(0, -150), (24, -122), (32, -128), (52, -84), (64, -88), (76, -36), (90, -36), (84, 18), (94, 24), (70, 62), (72, 74), (34, 94), (0, 100)]
    right = "L".join(f"{a} {b}" for a, b in edge)
    left = "L".join(f"{-a} {b}" for a, b in edge[::-1])
    body = path(f"M{right}L{left}Z", base, base, 8) + path(f"M{right}Z", dark, dark, 8)
    body += path("M0 -122V100Q2 132 18 158", None, vein, 11)
    for v, w, up in ((62, 56, 34), (18, 66, 40), (-30, 52, 36), (-72, 32, 26)): body += path(f"M{-w} {v - up}Q{-w * .4} {v - up * .3} 0 {v}Q{w * .4} {v - up * .3} {w} {v - up}", None, vein, 6)
    thin = flip if abs(flip) > .1 else .1 * (1 if front else -1)
    return svg(540, 580, f'<g transform="translate({x:.2f} {y:.2f}) rotate({turn:.2f}) scale({thin:.3f} 1)">{body}</g>')


def branches(seed=7):
    """Lines (x1, y1, x2, y2, width) and tips of one broad tree, 600 wide."""
    rng, lines, tips = random.Random(seed), [], []
    def grow(x, y, angle, long, width, depth):
        x2, y2 = x + long * sin(angle), y - long * cos(angle)
        lines.append((x, y, x2, y2, width))
        if depth <= 2: tips.append((x2, y2))
        if not depth: return
        for side in ((-1, 1) if depth != 4 else (-1, 0, 1)):
            grow(x2, y2, angle * .82 + side * rng.uniform(.36, .56) + (0 if depth < 3 else side * .1), long * rng.uniform(.7, .84), width * .66, depth - 1)
    grow(300, 520, 0, 132, 44, 4)
    return lines, tips


@graphic("tree_seasons", "Drzewo w porach roku", "nature", "whole", rest=.62, scale=.36, x=.24, animation=FADE, tags="drzewo pory roku życie przemijanie zmiana wiosna lato jesień zima")
def tree_seasons(t):
    lines, tips = branches()
    rng = random.Random(3)
    ground = ellipse(300, 528, 214, 26, mix(mix("#86A565", "#6E9A4A", seg(t, .1, .35)), "#9A8A55", seg(t, .55, .9)))
    wood = path("M262 528Q282 500 280 440H320Q318 500 340 528Z", WOOD_DARK) + "".join(line(a, min(b, 496), c, d, WOOD_DARK, max(w, 7)) for a, b, c, d, w in lines)
    leaves = lying = ""
    places = [(x + rng.uniform(-26, 26), y + rng.uniform(-22, 22), rng.random(), rng.uniform(.8, 1.15), rng.uniform(-50, 50)) for x, y in tips for _ in range(2)]
    places.sort(key=lambda p: p[1] + 60 * p[2], reverse=True)
    for i, (x, y, r, size, turn) in enumerate(places):
        grown = out(seg(t, .02 + r * .12, .3 + r * .1))
        tone = (.1, .5, .85)[i % 3]
        green = mix(mix("#A9CC6E", "#5E8F45", seg(t, .12, .38)), "#33602F" if i % 3 == 0 else "#7FAE55", .45 * seg(t, .12, .38))
        color = mix(green, mix("#F0B63C", "#C9682A", tone), inout(seg(t, .42 + r * .06, .58 + r * .06)))
        drop = seg(t, .66 + r * .16, .82 + r * .16)
        if drop > .0:
            land = 520 + 22 * rng.random()
            px = lerp(x, 300 + (x - 300) * .8, drop) + 16 * sin(3 * pi * drop) * (1 - drop)
            py = lerp(y, land, drop ** 1.4)
            lying += group(ellipse(px, py, 21, lerp(15, 8, drop), color), turn=turn * (1 - drop) * 2, about=(px, py))
        else:
            leaves += group(ellipse(x, y, 34 * grown * size + 5, 27 * grown * size + 5, color), turn=turn, about=(x, y)) if grown > 0 else ""
    return svg(600, 570, ground + wood + leaves + lying)


@graphic("swaying_wheat", "Kłosy zboża", "nature", "loop", length=2.4, scale=.32, x=.27, y=.08, tags="zboże kłosy żniwa plon chleb pole wiatr")
def swaying_wheat(t):
    body = ""
    for k, (x, lean, tall, late) in enumerate(((210, -.5, 398, .0), (330, .52, 388, .28), (240, -.2, 440, .1), (304, .26, 428, .2), (272, .02, 466, .15))):
        bend = lean + .16 * wave(t, 1, -late) + .1
        points, px, py = [], x, 578.0
        for i in range(61):
            s = i / 60
            points.append((px, py, a := bend * (s ** 1.6) * 1.25))
            px, py = px + tall / 60 * sin(a), py - tall / 60 * cos(a)
        dark, light = ("#B97F2A", "#DFA443") if k < 2 else ("#C98F33", "#F0BE5C")
        body += path(smooth([(a, b) for a, b, _ in points[::6]]), None, "#B08A3C", 10)
        if k in (0, 1): body += path(f"M{points[20][0]:.1f} {points[20][1]:.1f}Q{points[20][0] + (-60 if k == 0 else 60):.1f} {points[20][1] - 90:.1f} {points[20][0] + (-104 if k == 0 else 104):.1f} {points[20][1] - 40:.1f}Q{points[20][0] + (-50 if k == 0 else 50):.1f} {points[20][1] - 56:.1f} {points[20][0]:.1f} {points[20][1]:.1f}Z", "#B08A3C")
        ear = ""
        for i in range(36, 61, 4):
            a, b, angle = points[i]
            for side in (-1, 1):
                ear += f'<g transform="translate({a:.1f} {b:.1f}) rotate({angle * 180 / pi + side * 24:.2f})">' + line(0, -28, side * 5, -84, dark, 5) + ellipse(side * 9, -14, 12.5, 25, dark) + ellipse(side * 8 - 2, -17, 8.5, 19, light) + "</g>"
        a, b, angle = points[60]
        body += ear + f'<g transform="translate({a:.1f} {b:.1f}) rotate({angle * 180 / pi:.2f})">' + line(0, -30, 0, -74, dark, 5) + ellipse(0, -20, 12, 27, dark) + ellipse(-2, -23, 8, 20, light) + "</g>"
    return svg(560, 600, body)


@graphic("floating_feather", "Piórko", "nature", "once", length=2.6, scale=.3, x=.26, animation=FADE, tags="pióro lekkość delikatność spokój cisza piórko")
def floating_feather(t):
    q = seg(t, 0, .88)
    calm = 1 - q * .75
    x = 280 + 64 * sin(4 * pi * q) * calm
    y = lerp(160, 420, q) - 20 * abs(sin(4 * pi * q)) * calm
    turn = -14 - 24 * cos(4 * pi * q) * calm * (1 - inout(seg(q, .8, 1)))
    quill = [(-196, 40), (-140, 26), (-70, 4), (0, -10), (70, -14), (140, -4), (196, 24)]
    upper = "M-120 20C-108 -14 -92 -20 -80 -40L-62 -22C-50 -56 -24 -64 0 -72C70 -90 150 -60 200 26"
    lower = "C176 40 150 48 124 50L112 34L92 56C50 66 4 64 -30 56L-34 36L-56 50C-88 46 -108 36 -120 20Z"
    vane = path(upper + lower, WHITE) + path("M-120 20C-70 4 0 -10 70 -14S196 24 200 26" + lower, "#D5DEE8")
    for i in range(7):
        a = -84 + i * 34
        b = 4 - 16 * sin(pi * (i + 1.5) / 9)
        vane += path(f"M{a} {b + 4:.1f}Q{a + 26} {b - 14:.1f} {a + 36} {b - 34:.1f}", None, "#BECAD7", 5) * (i < 6) + path(f"M{a} {b + 4:.1f}Q{a + 24} {b + 14:.1f} {a + 34} {b + 32:.1f}", None, "#A9B8C8", 5)
    vane += path(smooth(quill[:6]), None, GOLD, 11)
    down = path("M-128 22Q-150 -6 -140 -24M-118 18Q-134 -16 -118 -36M-130 26Q-146 44 -134 58", None, WHITE, 9)
    return svg(560, 560, back_plate(f'<g transform="translate({x:.2f} {y:.2f}) rotate({turn:.2f})">{down + vane}</g>', 14, .35))


@graphic("window_light", "Światło z okna", "nature", "whole", rest=.5, scale=.42, x=.18, y=-.05, animation=FADE, tags="okno światło popołudnie pokój spokój kurz")
def window_light(t):
    x0, y0, w, h = lerp(70, 190, t), lerp(40, 96, t), lerp(214, 300, t), lerp(400, 300, t)
    slip, tilt = lerp(80, 170, t), lerp(26, 60, t)
    def at(u, v): return x0 + u * w + v * slip, y0 + v * h + u * tilt
    color = mix("#FFD98A", "#F5A94C", t)
    def pane(a, b, c, d): return path("M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in (at(a, b), at(c, b), at(c, d), at(a, d))) + "Z", color, color, 6)
    panes = "".join(pane(a, b, a + .44, b + .29) for a in (.02, .54) for b in (.02, .355, .69))
    soft = '<filter id="soft" x="-10%" y="-10%" width="120%" height="120%"><feGaussianBlur stdDeviation="3"/></filter><filter id="wide" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="16"/></filter>'
    body = soft + f'<g filter="url(#wide)" opacity=".55">{panes}</g><g filter="url(#soft)" opacity=".94">{panes}</g>'
    rng = random.Random(8)
    for i in range(16):
        u, v, p, n = rng.random(), rng.random(), rng.random(), rng.choice((2, 3))
        a, b = at(.06 + .88 * ((u + .12 * t) % 1), .05 + .9 * ((v + .18 * t) % 1))
        power = .5 + .5 * wave(t, n, p)
        body += circle(a, b, 3 + 5 * power, "#FFFFFF", opacity=f"{.25 + .75 * power:.3f}")
    return svg(700, 500, body)


# MARK: Faith

@graphic("flying_dove", "Gołąb w locie", "holidays", "loop", length=1.4, rest=.0, scale=.3, x=.24, y=-.14, tags="gołąb pokój duch wolność lot gołębica")
def flying_dove(t):
    beat = cos(2 * pi * t)
    late = cos(2 * pi * (t - .13))
    white, pale, edge = "#FFFFFF", "#D3DDE8", "#A7B7C8"
    def wing(root, inner, outer, color, rim, size):
        """Two joints: shoulder and wrist; feathers hang on the front edge."""
        def bone(u):
            a = inner if u < .45 else lerp(inner, outer, min(1, (u - .45) / .3))
            joint = (root[0] + size * .45 * cos(inner) * .55, root[1] - size * .45 * sin(inner))
            if u < .45: return lerp(root[0], joint[0], u / .45), lerp(root[1], joint[1], u / .45), a
            return joint[0] - size * (u - .45) * .62 * cos(outer) , joint[1] - size * (u - .45) * sin(outer), a
        front = [bone(i / 12)[:2] for i in range(13)]
        tips, marks = [], ""
        for i in range(10):
            u = 1 - i / 9.0
            x, y, a = bone(u)
            long = size * (.2 + .42 * sin(pi * min(1, (1 - u) * .9 + .22)) ** .8)
            sweep = lerp(.55, .02, 1 - u)
            tx, ty = x - long * cos(sweep * .9), y + long * sin(sweep * .5) * (.4 - sin(a)) * .9 - (long * .5 * sin(a) * u)
            tips.append((tx, ty))
            marks += line(lerp(x, tx, .42), lerp(y, ty, .42), lerp(x, tx, .9), lerp(y, ty, .9), rim, 5)
        d = smooth(front) + f"L{tips[0][0]:.1f} {tips[0][1]:.1f}"
        for (a, b), (c, e) in zip(tips, tips[1:]): d += f"Q{(a + c) / 2 - 15:.1f} {(b + e) / 2 + 3:.1f} {c:.1f} {e:.1f}"
        return path(d + "Z", color, color, 8) + marks + path(smooth(front), None, color, 20)
    lift = 52 - 13 * wave(t, 1, .1)
    far = wing((404, 260), .02 + 1.02 * beat, .0 + 1.2 * late, pale, edge, 222)
    near = wing((350, 272), .06 + 1.15 * beat, .06 + 1.42 * late, white, "#C3CFDB", 238)
    tail = path("M196 296L58 262Q46 272 56 286L42 296Q36 310 52 318L48 332Q50 346 68 344L210 334Z", pale) + line(180, 304, 84, 286, edge, 5) + line(180, 314, 78, 314, edge, 5)
    body = path("M500 236C492 206 456 198 430 214C396 234 330 246 272 262C230 274 196 286 176 298Q172 322 196 334C250 356 342 362 402 326C446 300 470 270 500 252Z", white) + path("M196 334C250 356 342 362 402 326C446 300 470 270 500 252C450 286 390 318 330 324C280 330 220 326 178 312Q180 326 196 334Z", pale)
    head = path("M496 232L532 244Q520 256 494 254Z", "#E59A5C") + circle(470, 236, 7, NAVY)
    legs = path("M270 346L226 366M296 348L254 370", None, "#E59A5C", 8)
    return svg(580, 640, back_plate(group(far + legs + tail + body + head + near, y=lift, about=(290, 270), scale=.92), 12, .3))


@graphic("lit_cross", "Krzyż w świetle", "holidays", "once", length=2, scale=.26, x=.28, y=-.05, animation=FADE, tags="krzyż wiara zmartwychwstanie światło modlitwa")
def lit_cross(t):
    p, trace, full = inout(seg(t, .05, .75)), inout(seg(t, .1, .7)), inout(seg(t, .45, .9))
    shape = "M232 64H268V196H376V232H268V544H232V232H124V196H232Z"
    body = glow(250, 214, 226 * (.6 + .4 * p), SUN, .85 * p)
    for i in range(24):
        a = 2 * pi * (i + .5) / 24
        q = out(seg(p, .3 + .2 * (i % 3) / 2, 1))
        r, long = 88, (118 if i % 2 else 78) * q
        if q > .02: body += poly([(250 + r * cos(a - .035), 214 + r * sin(a - .035)), (250 + (r + long) * cos(a), 214 + (r + long) * sin(a)), (250 + r * cos(a + .035), 214 + r * sin(a + .035))], SUN, opacity=f"{.8 * q:.2f}")
    body += path(shape, mix("#33405C", "#6B4325", full)) + clip(path(shape, "#000"), rect(232, 40, 12, 520, 0, "#9A6A3E", opacity=f"{full:.3f}") + rect(110, 196, 280, 12, 0, "#9A6A3E", opacity=f"{full:.3f}"))
    for d in ("M250 544H268V232H376V196H268V64H250", "M250 544H232V232H124V196H232V64H250"): body += drawn(d, trace, mix(LIGHT, GOLD, full), 11)
    return svg(500, 600, body)


@graphic("folded_hands", "Złożone dłonie", "holidays", "once", length=1.8, ways=("Składają się", "Rozchodzą się"), scale=.28, x=.28, y=.02, tags="modlitwa dłonie prośba wiara skupienie ręce")
def folded_hands(t):
    p = inout(seg(t, .08, .7))
    line_color = "#A66A48"
    def hand(side):
        # One hand from its edge: the palm is the straight side at x = 0, the back of the hand is round.
        behind = path("M2 -238C16 -262 40 -250 44 -222L58 -110L20 -60L2 -80Z", SKIN_DARK)
        palm = path("M2 150L1 -206C1 -240 32 -244 36 -212C42 -166 48 -128 58 -92C74 -44 84 -2 80 48C78 82 72 110 72 150Z", SKIN if side < 0 else "#D9A27C")
        nail = path("M12 -226Q25 -232 28 -204", None, "#F6D3BC", 9)
        folds = path("M32 -140Q40 -138 44 -144M42 -92Q50 -88 57 -94", None, line_color, 6)
        thumb = path("M66 96C44 60 22 20 12 -34C8 -58 14 -76 28 -76C42 -76 46 -60 50 -42C56 -10 72 18 82 40", SKIN if side < 0 else "#D9A27C", line_color, 7)
        sleeve = path("M-4 146L84 138L150 300Q80 340 6 312Z", NAVY) + path("M-6 128Q40 142 86 122L94 158Q44 176 -5 166Z", CREAM)
        d = lerp(76, 0, p)
        return f'<g transform="translate({250 + side * (1 + d):.2f} {276 + 10 * (1 - p):.2f}) scale({side} 1) rotate({lerp(17, 0, p):.2f} 40 150)">{behind + palm + folds + nail + thumb + sleeve}</g>'
    light = glow(250, 200, 196, SUN, .75 * inout(seg(t, .55, .95)))
    return svg(500, 600, light + group(hand(1) + hand(-1), about=(250, 330), scale=.9))


def on_loop(points, count):
    """count equally spaced places along a line of points."""
    far = [0.0]
    for (a, b), (c, d) in zip(points, points[1:]): far.append(far[-1] + math.hypot(c - a, d - b))
    result, k = [], 0
    for i in range(count):
        goal = far[-1] * i / (count - 1)
        while k < len(points) - 2 and far[k + 1] < goal: k += 1
        q = (goal - far[k]) / ((far[k + 1] - far[k]) or 1)
        result.append((lerp(points[k][0], points[k + 1][0], q), lerp(points[k][1], points[k + 1][1], q)))
    return result


@graphic("rosary_beads", "Różaniec", "holidays", "whole", rest=.6, scale=.3, x=.28, tags="różaniec modlitwa paciorki dziesiątka wiara koraliki")
def rosary_beads(t):
    loop = [(250 + 208 * sin(a) * (1 - .1 * cos(a)), 218 - 184 * -cos(a) + 0) for a in (2 * pi * i / 240 for i in range(241))]
    beads = on_loop(loop, 56)
    body = path(smooth(loop[::6]), None, "#8C6A3A", 6) + line(250, 402, 250, 520, "#8C6A3A", 6)
    lit = seg(t, .04, .94) * 10
    for i, (x, y) in enumerate(beads[1:-1], 1):
        big = i % 11 == 0
        if big: body += circle(x, y, 14.5, GOLD) + circle(x - 4, y - 4, 4.5, LIGHT)
        elif 22 < i < 33:
            on = inout(clamp(lit - (i - 23)))
            body += (glow(x, y, 34, SUN, .9 * on) if on else "") + circle(x, y, 10.5 + 2.5 * on, mix(WINE, SUN, on)) + circle(x - 3, y - 3, 3.5, mix("#C46A74", "#FFFFFF", on))
        else: body += circle(x, y, 10.5, WINE) + circle(x - 3, y - 3, 3.5, "#C46A74")
    for y, big in ((436, 1), (460, 0), (482, 0), (504, 0), (528, 1)): body += circle(250, y, 14 if big else 10.5, GOLD if big else WINE) + circle(246, y - 3, 4, LIGHT if big else "#C46A74")
    body += path("M250 382C270 382 276 398 268 410L250 428L232 410C224 398 230 382 250 382Z", GOLD) + circle(250, 402, 7, BRONZE)
    body += path("M241 544H259V568H288V586H259V636H241V586H212V568H241Z", GOLD, GOLD, 6) + path("M250 550V630M218 577H282", None, BRONZE, 5)
    return svg(500, 660, body)


@graphic("church_bell", "Dzwon", "holidays", "loop", rest=.2, scale=.28, x=.28, y=-.1, tags="dzwon wezwanie kościół godzina bije dzwoni")
def church_bell(t):
    swing, tongue = 20 * wave(t), 30 * wave(t, 1, -.1)
    pivot = (300, 108)
    shape = "M300 128C352 128 372 160 378 214C386 296 404 346 446 384Q456 398 446 410H154Q144 398 154 384C196 346 214 296 222 214C228 160 248 128 300 128Z"
    clapper = group(line(300, 200, 300, 436, "#4C4A4A", 15) + circle(300, 442, 27, "#4C4A4A") + circle(292, 434, 8, "#8A8784"), turn=tongue - swing * .0, about=(300, 200))
    bell = path(shape, BRONZE) + clip(path(shape, "#000"), path("M300 120C250 128 252 210 246 270C240 330 214 370 176 412H236C276 340 280 250 284 190C286 160 292 130 300 120Z", "#D9A85B") + path("M356 120C384 200 380 320 420 420H480V120Z", "#7E5423") + path("M200 250Q300 268 400 250M190 350Q300 376 410 350", None, "#6E4820", 10))
    bell += rect(144, 384, 312, 28, 14, "#C08C42") + rect(160, 389, 120, 8, 4, "#EBC67F")
    yoke = path("M240 96Q300 76 360 96L352 132H248Z", WOOD) + rect(286, 76, 28, 66, 6, "#4C4A4A")
    moved = f'<g transform="rotate({tongue:.2f} 300 140)">' + line(300, 200, 300, 432, "#4C4A4A", 15) + circle(300, 436, 26, "#4C4A4A") + circle(292, 428, 8, "#8A8784") + "</g>" + group(bell + yoke, turn=swing, about=pivot)
    beam = rect(70, 40, 460, 44, 8, WOOD_DARK) + rect(70, 40, 460, 14, 7, WOOD) + rect(92, 40, 34, 110, 6, WOOD_DARK) + rect(474, 40, 34, 110, 6, WOOD_DARK) + circle(300, 62, 15, "#4C4A4A")
    rings = ""
    for side, hit in ((1, .3), (-1, .8)):
        q = ((t - hit) % 1) / .34
        if q < 1:
            x = 300 + side * 176
            for k in (0, 1):
                r = 34 + 34 * k + 26 * out(q)
                rings += path(f"M{x + side * r * .75:.1f} {410 - r * .75:.1f}A{r:.1f} {r:.1f} 0 0 {1 if side > 0 else 0} {x + side * r * .75:.1f} {410 + r * .75:.1f}", None, GOLD, 12, opacity=f"{(1 - q) * min(1, q * 8):.3f}")
    return svg(600, 520, moved + beam + rings)


@graphic("opening_door", "Otwierające się drzwi", "holidays", "once", length=2, ways=("Otwierają się", "Zamykają się"), scale=.32, x=.26, tags="drzwi otworzyć zaproszenie brama światło wejście")
def opening_door(t):
    p = inout(seg(t, .1, .78))
    angle = 1.18 * p
    arch = "M150 540V250C150 160 200 106 250 72C300 106 350 160 350 250V540Z"
    stone = path("M104 548V250C104 132 176 62 250 20C324 62 396 132 396 250V548Z", "#8D8C88") + path("M122 548V250C122 142 188 78 250 42C312 78 378 142 378 250V548", None, "#B3B1AB", 14)
    for a, b, c, d in ((106, 300, 150, 300), (106, 380, 150, 380), (106, 460, 150, 460), (394, 300, 350, 300), (394, 380, 350, 380), (394, 460, 350, 460), (118, 196, 158, 208), (382, 196, 342, 208), (160, 106, 190, 142), (340, 106, 310, 142)): stone += line(a, b, c, d, "#6C6B68", 7)
    light = path(arch, "#1D1712") + path(arch, "url(#in)", opacity=f"{seg(p, 0, .4):.3f}")
    grade = f'<radialGradient id="in" cx="250" cy="330" r="270" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#FFFDF0"/><stop offset=".55" stop-color="#FFE39A"/><stop offset="1" stop-color="{GOLD}"/></radialGradient><linearGradient id="floor" x1="0" y1="540" x2="0" y2="600" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#FFE39A"/><stop offset="1" stop-color="{SUN}" stop-opacity="0"/></linearGradient>'
    floor = path(f"M{250 - 98 * p:.1f} 548H{250 + 98 * p:.1f}L{250 + 176 * p:.1f} 600H{250 - 176 * p:.1f}Z", "url(#floor)")
    def leaf(side):
        hinge = 250 - side * 100
        def at(d, y):
            near = 1 + .1 * sin(angle) * d
            return hinge + side * 100 * d * cos(angle) * near, 340 + (y - 340) * near
        def go(points): return "M" + "L".join("{:.1f} {:.1f}".format(*at(d, y)) for d, y in points)
        rim = [(0, 250), (.03, 216), (.1, 184), (.22, 154), (.38, 126), (.56, 104), (.78, 86), (1, 72)]
        shape = go([(0, 540), *rim, (1, 540)]) + "Z"
        body = path(shape, mix(WOOD, "#6B4325", p), WOOD_DARK, 7)
        for d, top in ((.27, 146), (.52, 108), (.76, 88)): body += path(go([(d, top + 6), (d, 536)]), None, WOOD_DARK, 5)
        for y in (262, 456): body += path(go([(.02, y), (.72, y)]), None, "#2B2A2C", 13) + "{}".format(circle(*at(.74, y), 9, "#2B2A2C"))
        x, y = at(.86, 362)
        return body + ellipse(x, y, 13 * max(.4, cos(angle)), 16, None, GOLD, 7)
    return svg(500, 610, grade + floor + stone + light + leaf(1) + leaf(-1) + rect(92, 540, 316, 18, 6, "#6C6B68"))


@graphic("votive_lights", "Rząd świateł", "holidays", "once", length=2.4, ways=("Zapalają się", "Gasną"), scale=.44, y=.2, tags="znicze pamięć intencja płomień modlitwa świece lampki")
def votive_lights(t):
    body = ""
    for i, (color, dark) in enumerate((("#A32B38", "#6E1822"), ("#D9A441", "#9A6A20"), ("#A32B38", "#6E1822"), ("#3D6B9E", "#243F66"), ("#A32B38", "#6E1822"))):
        x = 100 + i * 150
        on = seg(t, .06 + i * .13, .2 + i * .13)
        glass = f"M{x - 54} 116H{x + 54}L{x + 42} 268Q{x + 40} 284 {x + 24} 284H{x - 24}Q{x - 40} 284 {x - 42} 268Z"
        body += path(glass, mix(dark, color, on)) + clip(path(glass, "#000"), glow(x, 176, 80, "#FFD27A", .7 * on) + path(f"M{x - 60} 196H{x + 60}V300H{x - 60}Z", CREAM, opacity=f"{.28 + .12 * on:.3f}") + path(f"M{x - 60} 196H{x + 60}V206H{x - 60}Z", "#FFFFFF", opacity=f"{.3 + .5 * on:.3f}") + path(f"M{x - 40} 112L{x - 30} 290H{x - 18}L{x - 25} 112Z", "#FFFFFF", opacity=".35"))
        body += line(x, 196, x, 170, "#2B211B", 7)
        waver = .13 * sin(2 * pi * (3 * t + i * .31)) * (1 - seg(t, .85, .97)) + .03 * (i % 3 - 1)
        body += flame(x, 178, 74 * back(on, 1.4) * (1 + .05 * sin(9 * t + i)), waver, .5 * on)
        body += ellipse(x, 116, 54, 9, None, mix("#9A8A80", "#FFF0D6", on), 7)
    return svg(800, 310, body)


@graphic("stained_glass", "Witraż", "holidays", "loop", length=3, rest=.3, scale=.32, x=.27, tags="witraż kościół kolory światło okno szkło")
def stained_glass(t):
    lead, outline = "#1C1F2A", "M40 584V250C40 160 120 76 220 24C320 76 400 160 400 250V584Z"
    def pane(d, color, x, y):
        shine = max(0, cos(2 * pi * (t - (x + y * .35) / 640))) ** 3
        return path(d, mix(mix(color, "#0E1320", .3), mix(color, "#FFFFFF", .42), shine), lead, 10)
    body = path("M40 584V250C40 160 120 76 220 24C320 76 400 160 400 250V584Z", lead)
    blue, teal, wine, gold, green, pale = "#2F62A8", "#3F93A5", "#B02A3E", "#EDB23F", "#4E8A56", "#D9C7E8"
    # fields around the rose
    for d, c, x, y in (("M220 24C170 50 120 84 86 128L160 164L220 108Z", blue, 150, 90), ("M220 24C270 50 320 84 354 128L280 164L220 108Z", teal, 290, 90),
                       ("M86 128C56 166 40 208 40 250L124 250L160 164Z", gold, 90, 190), ("M354 128C384 166 400 208 400 250L316 250L280 164Z", gold, 350, 190),
                       ("M40 250L124 250L146 330L40 360Z", wine, 80, 300), ("M400 250L316 250L294 330L400 360Z", blue, 360, 300)): body += pane(d, c, x, y)
    for i in range(8):
        a, b = 2 * pi * (i - .5) / 8 - pi / 2, 2 * pi * (i + .5) / 8 - pi / 2
        cx, cy, r, q = 220, 236, 116, 38
        d = f"M{cx + q * cos(a):.1f} {cy + q * sin(a):.1f}L{cx + r * cos(a):.1f} {cy + r * sin(a):.1f}A{r} {r} 0 0 1 {cx + r * cos(b):.1f} {cy + r * sin(b):.1f}L{cx + q * cos(b):.1f} {cy + q * sin(b):.1f}A{q} {q} 0 0 0 {cx + q * cos(a):.1f} {cy + q * sin(a):.1f}Z"
        m = (a + b) / 2
        body += pane(d, (wine, blue)[i % 2], cx + 80 * cos(m), cy + 80 * sin(m))
    body += pane(f"M182 236A38 38 0 0 1 258 236A38 38 0 0 1 182 236Z", gold, 220, 236)
    for d, c, x, y in (("M40 360L146 330Q176 350 220 352V430L128 456L40 430Z", green, 120, 390), ("M400 360L294 330Q264 350 220 352V430L312 456L400 430Z", teal, 320, 390),
                       ("M40 430L128 456V584H40Z", blue, 80, 510), ("M400 430L312 456V584H400Z", wine, 360, 510),
                       ("M128 456L220 430V584H128Z", gold, 170, 510), ("M312 456L220 430V584H312Z", pale, 270, 510)): body += pane(d, c, x, y)
    body = clip(path(outline, "#000"), body)
    return svg(440, 610, body + path(outline, None, "#A9A49A", 24) + path("M52 572V250C52 168 126 90 220 38C314 90 388 168 388 250V572", None, "#7B766E", 6) + rect(20, 574, 400, 24, 6, "#A9A49A"))


@graphic("incense_smoke", "Dym kadzidła", "holidays", "loop", length=3, scale=.3, x=.28, tags="kadzidło dym liturgia modlitwa kościół trybularz kadzielnica")
def incense_smoke(t):
    turn = 7 * wave(t)
    smoke = ""
    for k in range(3):
        points = []
        for i in range(33):
            s = i / 32
            y = 402 - 350 * s
            x = 250 + (k - 1) * (22 + 60 * s) + (10 + 44 * s) * sin(2 * pi * (1.25 * s - t + k * .33)) * min(1, s * 5) + 12 * wave(t) * (1 - s)
            points.append((x, y, (15 - 3 * k % 2) * sin(pi * (.08 + .92 * s)) ** .8 + 2))
        left = [(x - w, y) for x, y, w in points]
        right = [(x + w, y) for x, y, w in points][::-1]
        smoke += path(smooth(left) + "L" + smooth(right)[1:] + "Z", "url(#smoke)")
    grade = '<linearGradient id="smoke" x1="0" y1="410" x2="0" y2="52" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#E9EDF2"/><stop offset=".6" stop-color="#C4CCD6" stop-opacity=".85"/><stop offset="1" stop-color="#C4CCD6" stop-opacity="0"/></linearGradient>'
    chains = "".join(path(f"M250 66L{x} {y}", None, "#7E5423", 9, stroke_dasharray="9 13") + path(f"M250 66L{x} {y}", None, "#7E5423", 4) for x, y in ((158, 446), (342, 446), (250, 372)))
    bowl = "M154 446H346C346 502 312 532 278 540H222C188 532 154 502 154 446Z"
    lid = "M164 432C168 392 206 376 226 350H274C294 376 332 392 336 432Z"
    holes = "".join(path(f"M{x - 11} 424V410Q{x} 392 {x + 11} 410V424Z", "#4A2D12") + path(f"M{x - 6} 424V414Q{x} 404 {x + 6} 414V424Z", "#F07F2E") for x in (206, 250, 294))
    vessel = path("M222 536H278L300 566H200Z", BRONZE) + path(bowl, GOLD) + clip(path(bowl, "#000"), path("M262 440H360V560H240Q290 520 262 440Z", BRONZE) + ellipse(196, 478, 11, 24, LIGHT)) + path(lid, GOLD) + clip(path(lid, "#000"), path("M262 340H350V440H278Q284 392 262 340Z", BRONZE)) + holes
    vessel += rect(142, 428, 216, 24, 12, "#C08C42") + rect(160, 433, 88, 7, 3, LIGHT) + circle(250, 344, 15, BRONZE) + circle(158, 440, 9, "#7E5423") + circle(342, 440, 9, "#7E5423")
    held = circle(250, 44, 21, None, BRONZE, 11) + ellipse(250, 70, 25, 11, BRONZE)
    return svg(500, 600, grade + group(chains + vessel, turn=turn, about=(250, 44)) + smoke + held)


@graphic("broken_bread", "Łamany chleb", "holidays", "once", length=1.6, ways=("Łamie się", "Składa się"), scale=.32, x=.2, y=.12, tags="chleb dzielić się wspólnota eucharystia dar bochenek łamanie")
def broken_bread(t):
    p = inout(seg(t, .12, .66))
    crust, dark, light = "#BE7A34", "#8E5320", "#DDA259"
    loaf = "M64 300C58 190 176 128 320 128S582 190 576 300C574 356 500 376 320 376S66 356 64 300Z"
    tear = [(326, 120), (306, 158), (330, 190), (304, 226), (332, 262), (308, 300), (328, 336), (314, 384)]
    whole = path(loaf, crust) + clip(path(loaf, "#000"), path("M50 310Q150 352 320 352T590 310V400H50Z", dark) + path("M96 246C120 182 220 150 320 148C250 168 166 196 130 262Z", light))
    for x in (166, 246, 402, 482): whole += path(f"M{x - 26} 178Q{x + 8} 222 {x + 2} 286Q{x + 30} 226 {x + 8} 168Z", "#F0D3A0") + path(f"M{x + 8} 168Q{x + 30} 226 {x + 2} 286", None, dark, 7)
    whole += "".join(ellipse(x, y, 7, 4, "#F6E4C2") for x, y in ((206, 178), (288, 214), (360, 200), (440, 210), (206, 286), (360, 292), (446, 300), (130, 272), (520, 268)))
    def half(side):
        edge = "L".join(f"{x} {y}" for x, y in tear)
        area = path(f"M{0 if side < 0 else 640} 80L{edge}L{0 if side < 0 else 640} 420Z", "#000")
        part = clip(area, whole)
        w = 74 * p
        inner = [(x - side * 0, y) for x, y in tear]
        back_edge = [(x - side * w * sin(pi * clamp((y - 126) / 252)) ** .6, y) for x, y in tear]
        face = path("M" + "L".join(f"{x:.1f} {clamp(y, 129, 376):.1f}" for x, y in inner) + "L" + smooth([(a, clamp(b, 129, 376)) for a, b in back_edge][::-1])[1:] + "Z", "#F7E6C4", dark, 6) if p > .03 else ""
        holes = "".join(ellipse(318 - side * w * u, y, 8 * p, 5 * p, "#DDBF8C") for u, y in ((.3, 186), (.6, 222), (.25, 262), (.62, 290), (.34, 326)))
        return group(part + face + holes, x=side * 38 * p, y=6 * p, turn=side * 7 * p, about=(320 + side * 40, 370), scale=.86)
    crumbs, rng = "", random.Random(5)
    for i in range(12):
        q = seg(t, .2 + .02 * i, .62 + .025 * i)
        if q > 0:
            x, floor = 320 + rng.uniform(-74, 74), rng.uniform(398, 424)
            crumbs += circle(x, lerp(230 + rng.uniform(-40, 70), floor, q * q), rng.uniform(5, 11), rng.choice(("#F0D3A0", crust, "#F7E6C4")))
    return svg(640, 450, half(-1) + half(1) + crumbs)


# MARK: Objects

@graphic("unrolling_scroll", "Rozwijany zwój", "paper", "once", length=1.8, ways=("Rozwija się", "Zwija się"), scale=.6, tags="zwój pismo czytanie pergamin starożytność napis")
def unrolling_scroll(t):
    p = inout(seg(t, .06, .8))
    half = lerp(38, 318, p)
    sheet = rect(400 - half, 84, half * 2, 292, 0, "#EBD7AC") + rect(400 - half, 84, half * 2, 16, 0, "#D4B87F") + rect(400 - half, 360, half * 2, 16, 0, "#D4B87F")
    sheet += "".join(rect(400 + s * half - (46 if s > 0 else 0), 84, 46, 292, 0, "#B8945A", opacity=".55") for s in (-1, 1)) if p > .1 else ""
    rods = ""
    for s in (-1, 1):
        x, r = 400 + s * half, lerp(36, 25, p)
        rods += rect(x - 10, 26, 20, 408, 8, WOOD_DARK) + circle(x, 34, 18, WOOD) + circle(x, 426, 18, WOOD) + rect(x - 25, 56, 50, 20, 9, WOOD) + rect(x - 25, 384, 50, 20, 9, WOOD)
        rods += rect(x - r, 74, 2 * r, 312, 10, "#DDC28C") + rect(x - r, 74, r * .7, 312, 8, "#F6E8C6") + rect(x + r * .45, 74, r * .55, 312, 8, "#B8945A")
    return svg(800, 460, shade(sheet + rods, 10, 8, .35))


@graphic("turning_page", "Przewracana kartka", "paper", "once", length=1.6, ways=("W przód", "Wstecz"), scale=.34, x=.2, y=.12, tags="kartka czytać rozdział książka dalej strona")
def turning_page(t):
    p = inout(seg(t, .06, .84))
    a = pi * p
    cover = path("M44 128Q190 92 330 128Q470 92 616 128L640 402Q480 372 330 408Q180 372 20 402Z", WINE, WINE, 14)
    def sheet(side, color, lift=0):
        s = lambda x: 330 + side * x
        return path(f"M330 {118 - lift}Q{s(140)} {78 - lift} {s(272)} {110 - lift}L{s(292)} {380 - lift}Q{s(150)} {346 - lift} 330 {392 - lift}Z", color)
    body = cover + sheet(-1, "#CDB98F") + sheet(1, "#CDB98F") + sheet(-1, "#E3D3AE", 6) + sheet(1, "#E3D3AE", 6) + sheet(-1, CREAM, 13) + sheet(1, "#FFF8EA", 13)
    def lines(side, lift=13):
        text = ""
        for k in range(6):
            y = 142 + k * 36 - lift
            far = 236 if k != 5 else 150
            s = lambda x: 330 + side * x
            text += path(f"M{s(36 + k)} {y - 6}Q{s(120)} {y - 34} {s(far + k * 2.4)} {y - 20 if far > 200 else y - 24}", None, "#CDB98F", 8)
        return text
    body += lines(-1) + lines(1) + path("M330 105V379", None, "#CDB98F", 8)
    if 0 < p < 1:
        reach, high = cos(a), sin(a)
        # The free end lags behind the spine; near and far edge of the sheet run side by side.
        def edge(base, k):
            x, y, points = 330.0, base, []
            for i in range(25):
                if i % 2 == 0: points.append((x, y - (8 + 10 * abs(reach)) * sin(pi * i / 24)))
                bent = a - .95 * high * i / 24
                x, y = x + 285 / 24 * cos(bent) * (1 + .05 * k), y - 6.4 * sin(bent) - .5 * abs(reach)
            return points
        top, low = edge(105, 0), edge(379, 1)
        shape = smooth(top) + "L" + smooth(low[::-1])[1:] + "Z"
        body += path(shape, mix("#FFF8EA", "#DCCBA3", high ** .5 * (.9 if p < .5 else .45)), "#C9B384", 6)
    return svg(660, 490, group(body, y=54))


@graphic("reading_lamp", "Lampa naftowa", "objects", "once", length=2, ways=("Rozpala się", "Przygasa"), scale=.28, x=.29, y=.02, tags="lampa wieczór płomień czytanie ciepło naftowa")
def reading_lamp(t):
    p = inout(seg(t, .1, .75))
    glass = "M210 338C168 312 152 270 168 232C182 200 206 184 208 140L202 60H298L292 140C294 184 318 200 332 232C348 270 332 312 290 338Z"
    body = glow(250, 250, 236, SUN, .12 + .7 * p)
    body += path(glass, "#DCEAF2", opacity=".5") + flame(250, 322, lerp(30, 132, p), .05 * sin(5 * pi * t) * (1 - seg(t, .8, .97)), 0)
    body += path(glass, None, "#8FA6B5", 10) + path("M184 246Q182 280 204 306M222 76V130", None, "#FFFFFF", 10) + ellipse(250, 60, 48, 8, None, "#8FA6B5", 8)
    brass, dark, light = "#C8963E", "#8C6222", "#F0CC7E"
    body += rect(242, 316 - 6 * p, 16, 30, 3, "#F3EBDC") + path("M196 336H304L316 372H184Z", brass) + "".join(rect(204 + i * 22, 344, 10, 18, 4, dark) for i in range(5)) + rect(178, 366, 144, 18, 8, light)
    body += f'<g transform="translate(366 350) rotate({300 * p:.1f})">' + circle(0, 0, 23, brass) + "".join(rect(-4, -27, 8, 12, 3, dark, transform=f"rotate({k * 60})") for k in range(6)) + circle(0, 0, 8, dark) + "</g>"
    body = body.replace('<g transform="translate(366 350)', line(300, 350, 362, 350, dark, 13) + '<g transform="translate(366 350)')
    tank = "M190 384H310C376 400 392 452 356 484Q330 504 290 508H210Q170 504 144 484C108 452 124 400 190 384Z"
    body = body + path(tank, brass) + clip(path(tank, "#000"), path("M300 380H400V520H270Q340 470 300 380Z", dark) + ellipse(170, 438, 13, 26, light))
    body += path("M214 506H286L298 540H202Z", dark) + path("M160 574Q162 540 208 536H292Q338 540 340 574Z", brass) + rect(150, 562, 200, 18, 8, light)
    return svg(500, 600, body)


@graphic("steaming_cup", "Kubek z parą", "objects", "loop", length=2.6, scale=.24, x=.29, y=.12, tags="herbata kawa spokój przerwa ciepło filiżanka para")
def steaming_cup(t):
    steam = ""
    for k, x0 in enumerate((206, 276)):
        for lap in (0, .5):
            q = (t + lap + k * .27) % 1
            points = []
            for i in range(17):
                s = i / 16
                y = 232 - 60 * q * 1.6 - s * 104
                x = x0 + 17 * sin(2 * pi * (s * .9 + q + k * .5)) + 6 * q
                points.append((x, y, 11 * sin(pi * clamp(s * .96 + .02)) ** .7 + .5))
            d = smooth([(x - w, y) for x, y, w in points]) + "L" + smooth([(x + w, y) for x, y, w in points][::-1])[1:] + "Z"
            steam += path(d, "#E8EDF2", opacity=f"{sin(pi * q) ** 1.2 * .95:.3f}")
    cup = "M96 268H384C384 356 340 432 286 440H194C140 432 96 356 96 268Z"
    body = ellipse(240, 462, 214, 30, "#B7C1CC") + ellipse(240, 454, 214, 28, "#FFFFFF") + ellipse(240, 456, 130, 14, "#CBD4DD")
    body += path("M372 296C436 276 470 312 446 352C428 382 384 392 352 388", None, "#D8DFE6", 24) + path("M372 294C432 276 464 310 442 348", None, "#FFFFFF", 10)
    body += path(cup, "#FFFFFF") + clip(path(cup, "#000"), path("M300 250H400V450H250Q330 380 300 250Z", "#D8DFE6") + path("M80 330Q240 366 400 330", None, GOLD, 14))
    body += ellipse(240, 268, 144, 26, "#EDF1F5") + ellipse(240, 272, 126, 19, "#8A4B22") + path("M130 276Q180 290 240 290", None, "#B8713A", 7)
    return svg(500, 510, back_plate(body, 14, .28) + back_plate(steam, 8, .25))


@graphic("opened_letter", "Otwierany list", "paper", "once", length=2.4, ways=("Otwiera się", "Zamyka się"), scale=.3, x=.24, y=.04, tags="list wiadomość wspomnienie koperta pożegnanie pieczęć lak")
def opened_letter(t):
    crack, flap, rise = seg(t, .06, .2), inout(seg(t, .2, .46)), inout(seg(t, .46, .86))
    paper = "#F1E2C4"
    f = cos(pi * flap)
    tip = 316 + 170 * f
    lid = path(f"M52 320L300 {tip + (4 if f > 0 else -4):.1f}L548 320Z", "#E6D2AB" if f > 0 else "#CDB585", "#C5AA76", 7)
    body = rect(44, 312, 512, 304, 14, "#CDB585")
    letter = rect(84, lerp(338, 72, rise), 432, 280, 6, "#FFFDF6", "#DACDB2", 6)
    top = lerp(338, 72, rise)
    letter += "".join(line(124, top + 48 + k * 40, (470, 440, 474, 330)[k], top + 48 + k * 40, "#A9B2C0", 10) for k in range(4))
    front = path("M44 326V602Q44 616 58 616H542Q556 616 556 602V326L300 500Z", paper) + path("M48 612L262 452Q300 424 338 452L552 612", paper, "#CDB585", 7)
    seal = ""
    for side in (-1, 1):
        area = path(f"M{300 + side * 90} 380H300L{300 + 10} 446L{300 - 8} 474L{300 + 8} 504L300 560H{300 + side * 90}Z", "#000")
        disc = path(smooth([(300 + (43 + 5 * sin(5 * a)) * cos(a), 478 + (43 + 5 * sin(5 * a)) * sin(a)) for a in (2 * pi * i / 20 for i in range(20))], True), "#A3202E") + circle(300, 478, 28, "#7D1421") + path("M272 478A28 28 0 0 1 300 450", None, "#D4596A", 7)
        gone = seg(t, .16, .42)
        seal += group(clip(area, disc), x=side * (8 * crack + 40 * gone), y=60 * gone * gone, turn=side * (6 * crack + 34 * gone), about=(300, 478), opacity=1 - seg(t, .3, .42)) if t < .42 else ""
    layers = body + (lid if f <= 0 else "") + (letter if flap > .5 else "") + front + (lid if f > 0 else "") + seal
    return svg(600, 640, shade(layers, 8, 7, .3))


@graphic("rocking_chair", "Bujany fotel", "objects", "loop", length=2.6, scale=.3, x=.27, y=.08, tags="fotel starość brak pamięć samotność bujany dom")
def rocking_chair(t):
    turn = 8 * wave(t)
    wood, dark, light = "#9A6236", "#6B4022", "#C08A55"
    far = line(150, 330, 176, 494, dark, 15) + line(346, 330, 356, 490, dark, 15)
    chair = far + path("M40 456Q70 520 250 528T476 440", None, dark, 20)
    chair += line(170, 420, 354, 420, wood, 12) + line(136, 334, 154, 500, wood, 19) + line(366, 334, 380, 494, wood, 19)
    chair += line(138, 336, 84, 74, wood, 21) + line(168, 328, 118, 80, dark, 13)
    chair += "".join(line(lerp(136, 90, s) - 4, lerp(330, 104, s), lerp(168, 122, s), lerp(326, 98, s), light, 13) for s in (.3, .52, .74)) + path("M70 82Q98 42 134 66", None, wood, 26)
    chair += path("M112 236Q220 214 344 232Q372 238 366 256", None, wood, 19) + line(346, 240, 352, 330, wood, 14)
    chair += path("M118 322Q250 300 392 322Q404 338 388 348Q250 340 130 350Q112 340 118 322Z", light)
    blanket = "M80 60Q104 42 138 62L196 312Q290 298 360 312L374 440Q346 452 318 442Q290 456 262 444L252 352Q210 352 158 350Z"
    plaid = path(blanket, WINE) + clip(path(blanket, "#000"), "".join(line(a, b, c, d, GOLD, 8) for a, b, c, d in ((60, 128, 200, 100), (76, 206, 220, 178), (92, 284, 240, 254), (250, 392, 390, 382), (112, 40, 176, 340), (290, 300, 300, 460), (340, 300, 350, 460))) + path("M80 60L158 350H190L112 50Z", "#000", opacity=.2))
    fringe = "".join(line(x, 444, x + 1, 462, GOLD, 7) for x in (272, 292, 312, 332, 352))
    return svg(520, 570, ellipse(258, 538, 170, 9, "#000", opacity=".22") + group(chair + plaid + fringe, x=turn * 2.2, turn=turn, about=(250, 330)))


@graphic("wall_clock_pendulum", "Zegar z wahadłem", "time", "loop", rest=.25, scale=.28, x=.29, tags="zegar wahadło czas dom cisza tyka ścienny")
def wall_clock_pendulum(t):
    wood, dark, light = "#7A4A28", "#4F2D16", "#A46C3F"
    body = path("M130 128Q136 78 196 74Q210 34 250 28Q290 34 304 74Q364 78 370 128Z", wood) + circle(250, 66, 13, GOLD) + rect(112, 116, 276, 28, 8, light)
    body += rect(128, 140, 244, 390, 10, wood) + rect(112, 520, 276, 26, 8, light) + path("M150 546H350L310 588H190Z", dark)
    body += rect(172, 344, 156, 164, 8, "#2A170B")
    swing = group(line(250, 300, 250, 452, GOLD, 9) + circle(250, 458, 30, GOLD) + circle(250, 458, 20, "#C8963E") + ellipse(241, 448, 6, 9, LIGHT), turn=13 * wave(t), about=(250, 280))
    body += clip(rect(172, 344, 156, 164, 8, "#000"), swing) + rect(172, 344, 156, 164, 8, None, light, 9)
    body += circle(250, 240, 98, dark) + circle(250, 240, 90, GOLD) + circle(250, 240, 80, CREAM)
    for h in range(12):
        a = pi * h / 6
        body += line(250 + 70 * sin(a), 240 - 70 * cos(a), 250 + (54 if h % 3 == 0 else 62) * sin(a), 240 - (54 if h % 3 == 0 else 62) * cos(a), NAVY, 8 if h % 3 == 0 else 5)
    minute = 2 * pi * t
    body += line(250, 240, 250 - 26 * cos(.35), 240 - 26 * sin(.35) * 1.2, NAVY, 11) + line(250, 240, 250 + 58 * sin(minute), 240 - 58 * cos(minute), NAVY, 8) + circle(250, 240, 10, GOLD)
    return svg(500, 600, body)


# MARK: Emotions and people

@graphic("breathing_circle", "Oddech", "people", "loop", length=3, rest=.42, scale=.34, animation=FADE, tags="oddech wdech wydech spokój medytacja relaks")
def breathing_circle(t):
    p = inout(seg(t, 0, .4)) if t < .5 else 1 - inout(seg(t, .5, .94))
    body = ""
    for k, (small, large, color) in enumerate(((92, 226, "#7FA6C4"), (84, 178, "#5C89AD"), (74, 130, "#3E6A91"))):
        body += circle(250, 250, lerp(small, large, p), color, opacity=(.45, .7, .95)[k])
    for i in range(12):
        a = 2 * pi * i / 12
        r = lerp(74, 204, p)
        body += circle(250 + r * cos(a), 250 + r * sin(a), lerp(5, 9, p), WHITE)
    return svg(500, 500, body + circle(250, 250, lerp(62, 84, p), CREAM) + circle(250, 250, lerp(40, 52, p), mix(GOLD, SUN, p)))


HEART = "M250 440C110 344 44 262 44 176C44 104 98 58 158 58C200 58 234 82 250 118C266 82 300 58 342 58C402 58 456 104 456 176C456 262 390 344 250 440Z"


@graphic("glowing_heart", "Serce ze światłem", "people", "once", length=1.8, ways=("Rozświetla się", "Gaśnie"), scale=.24, x=.3, y=-.08, tags="serce miłość dobro wdzięczność ciepło światło")
def glowing_heart(t):
    p = inout(seg(t, .08, .8))
    grade = f'<radialGradient id="h" cx="250" cy="236" r="{lerp(46, 330, p):.1f}" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="#FFFBE8"/><stop offset=".35" stop-color="{SUN}"/><stop offset=".8" stop-color="#E9843A" stop-opacity="{lerp(.0, 1, p):.3f}"/><stop offset="1" stop-color="{WINE}" stop-opacity="{lerp(0, 1, p):.3f}"/></radialGradient>'
    body = grade + path(HEART, "#3A0F18", opacity=".82") + path(HEART, "url(#h)")
    return svg(500, 490, glow(250, 236, 244, SUN, .55 * p) + body + path(HEART, None, mix("#A8374A", "#FFE2A6", p), 18) + star4(250, 236, 40 + 26 * sin(pi * p) + 24 * p, "#FFFFFF", .2))


@graphic("untangling_thread", "Rozplątana nić", "people", "once", length=2.4, ways=("Rozplątuje się", "Plącze się"), rest=.0, scale=.5, y=.1, animation=FADE, tags="chaos myśli lęk ukojenie porządek nić węzeł")
def untangling_thread(t):
    p = inout(seg(t, .06, .9))
    points = []
    for i in range(281):
        s = i / 280
        x = 40 + 720 * s
        loose = 1 - inout(seg(p, (1 - s) * .35, .65 + (1 - s) * .35))
        core = sin(pi * clamp((s - .12) / .76)) ** .6 if .12 < s < .88 else 0
        u = (s - .12) / .76
        kx = 400 + 150 * sin(2 * pi * 5.5 * u + .4) * (.75 + .35 * sin(2 * pi * 1.3 * u)) + 40 * sin(2 * pi * 7 * u)
        ky = 200 + 128 * cos(2 * pi * 4.6 * u) * (.8 + .3 * cos(2 * pi * 2.1 * u)) + 24 * sin(2 * pi * 8 * u)
        w = core * loose
        points.append((lerp(x, kx, w), lerp(200 + 16 * sin(2 * pi * s) * p, ky, w)))
    d = smooth(points)
    return svg(800, 400, path(d, None, "#5A1420", 17) + path(d, None, "#C2404F", 9) + "".join(circle(x, y, 15, GOLD) for x, y in (points[0], points[-1])))


def joint(x1, y1, x2, y2, long1, long2, side):
    """Knee or elbow between two ends."""
    dx, dy = x2 - x1, y2 - y1
    far = clamp(math.hypot(dx, dy), 1, long1 + long2 - .01)
    a = math.acos(clamp((long1 ** 2 + far ** 2 - long2 ** 2) / (2 * long1 * far), -1, 1))
    b = math.atan2(dy, dx) + side * a
    return x1 + long1 * cos(b), y1 + long1 * sin(b)


def limb(x1, y1, x2, y2, long1, long2, side, color, width):
    kx, ky = joint(x1, y1, x2, y2, long1, long2, side)
    return path(f"M{x1:.1f} {y1:.1f}L{kx:.1f} {ky:.1f}L{x2:.1f} {y2:.1f}", None, color, width)


@graphic("two_people_embrace", "Dwie osoby w uścisku", "people", "once", length=2, ways=("Podchodzą", "Rozchodzą się"), scale=.32, x=.24, y=.04, tags="uścisk bliskość przebaczenie wsparcie rodzina przytulenie")
def two_people_embrace(t):
    p, hug = inout(seg(t, .04, .62)), inout(seg(t, .4, .86))
    ax, bx = lerp(132, 246, p), lerp(468, 352, p)
    step = sin(2 * pi * p) * 20 * (1 - p)
    nod = 7 * hug
    def legs(x, side, color, shoe, hip):
        body = ""
        for k in (-1, 1):
            fx = x + k * (13 + step * .9) + side * 2
            body += path(f"M{x + k * 11:.1f} {hip}L{fx:.1f} 560", None, color, 34) + path(f"M{fx - side * 6:.1f} 566H{fx + side * 22:.1f}", None, shoe, 22)
        return body
    left = legs(ax, 1, "#26375A", "#15151A", 386)
    left += path(f"M{ax - 44:.1f} 402C{ax - 56:.1f} 320 {ax - 62:.1f} 230 {ax - 22:.1f} 192Q{ax + 6:.1f} 178 {ax + 30:.1f} 198C{ax + 52:.1f} 240 {ax + 50:.1f} 330 {ax + 46:.1f} 402Q{ax:.1f} 416 {ax - 44:.1f} 402Z", "#3F6B8E")
    right = legs(bx, -1, "#5B4636", "#15151A", 420)
    right += path(f"M{bx - 44:.1f} 236C{bx - 54:.1f} 300 {bx - 56:.1f} 380 {bx - 60:.1f} 468Q{bx:.1f} 488 {bx + 58:.1f} 468C{bx + 58:.1f} 380 {bx + 62:.1f} 280 {bx + 24:.1f} 228Q{bx - 10:.1f} 212 {bx - 44:.1f} 236Z", WINE)
    def head(x, y, side, hair, tilt, long):
        h = rect(x - 13, y + 26, 26, 44, 10, SKIN_DARK) + circle(x, y, 42, SKIN)
        h += path(f"M{x + side * 26:.1f} {y - 36:.1f}C{x - side * 8:.1f} {y - 62:.1f} {x - side * 56:.1f} {y - 40:.1f} {x - side * 50:.1f} {y + 6:.1f}" + (f"C{x - side * 52:.1f} {y + 40:.1f} {x - side * 62:.1f} {y + 66:.1f} {x - side * 40:.1f} {y + 82:.1f}C{x - side * 14:.1f} {y + 74:.1f} {x - side * 16:.1f} {y + 40:.1f} {x - side * 14:.1f} {y + 10:.1f}" if long else f"Q{x - side * 44:.1f} {y + 34:.1f} {x - side * 22:.1f} {y + 34:.1f}L{x - side * 14:.1f} {y + 4:.1f}") + f"C{x - side * 8:.1f} {y - 10:.1f} {x + side * 16:.1f} {y - 12:.1f} {x + side * 26:.1f} {y - 36:.1f}Z", hair)
        return group(h, turn=tilt, about=(x, y + 50))
    left_head = head(ax + 8 + 6 * hug, 138, 1, "#3B2A20", nod * 1.6, False)
    right_head = head(bx - 14 - 2 * hug, 180, -1, "#8A4B22", -nod * 1.2, True)
    # arms: hands go from hanging, over open, to the other one's back
    def reach(x, y, side, tx, ty, sleeve):
        hx, hy = lerp(x + side * 26, x + side * 92, clamp(p * 1.3)), lerp(y + 138, y + 44, clamp(p * 1.3))
        hx, hy = lerp(hx, tx, hug), lerp(hy, ty, hug)
        kx, ky = joint(x, y, hx, hy, 78, 74, side)
        return path(f"M{x:.1f} {y:.1f}Q{lerp(x, kx, 1.1):.1f} {lerp(y, ky, 1.1):.1f} {hx:.1f} {hy:.1f}", None, sleeve, 34) + circle(hx + side * 6, hy, 17, SKIN)
    back_arm = reach(ax + 12, 222, 1, bx + 26, 330, "#2F5472")
    a_arm = reach(ax + 4, 226, 1, bx + 40, 282, "#4C7DA3")
    b_arm = reach(bx - 4, 262, -1, ax - 34, 316, "#94303D")
    return svg(600, 600, back_arm + right + right_head + left + left_head + a_arm + b_arm)


def walk(q, x, ground, step, high):
    """Foot on its way: half of the cycle on the ground backwards, half in the air forwards; also the tilt of the foot."""
    q %= 1
    if q < .5: return x + step * (1 - 4 * q), ground, 0 if q < .38 else 22 * (q - .38) / .12
    s = (q - .5) * 2
    return x - step + 2 * step * inout(s), ground - high * sin(pi * s), lerp(22, -14, s) if s < .85 else lerp(-14, 0, (s - .85) / .15)


@graphic("walking_pilgrim", "Osoba w drodze", "people", "loop", length=1.4, rest=.0, scale=.32, x=.26, y=.04, tags="droga pielgrzym wędrówka iść życie laska marsz")
def walking_pilgrim(t):
    bob = -5 * abs(sin(2 * pi * t))
    hx, hy, ground = 246, 374 + bob, 572
    def leg(phase, color, shoe):
        fx, fy, tilt = walk(t + phase, hx + 4, ground - 22, 62, 40)
        kx, ky = joint(hx, hy, fx, fy, 94, 92, -1)
        foot = f'<g transform="translate({fx:.1f} {fy:.1f}) rotate({tilt:.1f})">' + path("M-15 -12H12Q22 2 40 6Q48 12 44 20H-16Q-20 4 -15 -12Z", shoe) + "</g>"
        return path(f"M{hx} {hy:.1f}L{kx:.1f} {ky:.1f}L{fx:.1f} {fy - 6:.1f}", None, color, 34) + foot
    sway = sin(2 * pi * t)
    # The staff stands on the ground with the far foot and is lifted with it.
    q = (t + .5) % 1
    sx, sy, _ = walk(t + .5, 372, ground, 50, 26)
    top = (352 + 10 * cos(2 * pi * t), 178 + bob)
    grip = (lerp(top[0], sx, .28), lerp(top[1], sy, .28))
    shoulder = (258, 232 + bob)
    far = leg(.5, "#4A3A2C", "#2F2118") + limb(*shoulder, *grip, 68, 66, 1, "#8D6A2E", 27) + line(top[0], top[1], sx, sy, WOOD, 14) + circle(*grip, 16, SKIN_DARK)
    pack = path("M206 218Q150 214 146 268L150 326Q156 346 204 340Z", WINE) + rect(144, 256, 50, 14, 6, "#5B1520") + rect(146, 196, 62, 28, 14, "#7D8F6A")
    coat = "M218 206Q256 190 288 214C304 262 302 320 " + f"{310 + 9 * sway:.1f} 428Q246 446 {190 - 7 * sway:.1f} 424C196 340 194 260 218 206Z"
    body = path(coat, GOLD) + clip(path(coat, "#000"), path("M180 190H226C216 280 218 360 222 450H170Z", BRONZE) + rect(180, 332, 140, 16, 0, WOOD_DARK))
    head = rect(246, 178, 28, 36, 10, SKIN_DARK) + circle(264, 146, 40, SKIN) + path("M226 146Q224 178 246 186L252 146Z", "#6B4325") + path("M206 132Q262 112 326 134Q330 142 320 146Q262 130 210 146Q200 140 206 132Z", WOOD) + path("M226 128Q230 82 268 82Q300 84 304 126Q264 116 226 128Z", WOOD) + path("M226 128Q264 114 304 126L303 114Q264 102 227 116Z", WOOD_DARK)
    a = .5 * sin(2 * pi * t + .3)
    ex, ey = 250 - 60 * sin(a), 232 + 62 * cos(a)
    nx, ny = ex + 56 * sin(.45 - a * .6), ey + 54 * cos(.45 - a * .6)
    arm = path(f"M250 232L{ex:.1f} {ey:.1f}L{nx:.1f} {ny:.1f}", None, "#C8963E", 28) + circle(nx, ny, 15, SKIN)
    return svg(480, 610, far + leg(0, "#5E4A38", "#3A2A1E") + group(pack + body + head + arm, y=bob))


@graphic("illuminated_corners", "Ozdobne narożniki", "marks", isFullscreen=True, scale=1, animation=FADE, tags="ramka ornament złoto rękopis narożniki ozdoba")
def illuminated_corners(t):
    one = path("M26 214V60Q26 26 60 26H244", None, GOLD, 8) + path("M42 176V74Q42 42 74 42H206", None, WINE, 5)
    one += path("M66 66C104 60 134 80 132 108C130 130 100 132 100 112C100 100 114 98 116 106", None, GOLD, 7) + path("M66 66C60 104 80 134 108 132", None, GOLD, 7)
    def leaf(x, y, turn, s, color): return f'<g transform="translate({x} {y}) rotate({turn}) scale({s})">' + path("M0 0C10 -16 34 -18 50 -4C34 10 12 12 0 0Z", color) + "</g>"
    one += path("M130 72C170 58 204 60 232 82C240 92 230 102 222 94", None, GOLD, 6) + path("M72 130C58 170 60 188 80 206C92 212 100 202 92 194", None, GOLD, 6)
    for x, y, a, s, c in ((150, 66, -38, .7, OLIVE), (176, 60, 40, .7, WINE), (200, 64, -30, .66, OLIVE), (66, 150, 128, .7, OLIVE), (60, 172, 48, .66, WINE), (108, 132, 40, .8, OLIVE), (132, 104, 20, .6, OLIVE)): one += leaf(x, y, a, s, c)
    one += path("M26 4L48 26L26 48L4 26Z", WINE, GOLD, 6) + circle(26, 26, 6, GOLD) + circle(244, 26, 8, GOLD) + circle(26, 214, 8, GOLD) + circle(116, 108, 8, WINE)
    corners = "".join(f'<g transform="translate({x} {y}) scale({a} {b})">{one}</g>' for x, y, a, b in ((22, 22, 1, 1), (938, 22, -1, 1), (22, 518, 1, -1), (938, 518, -1, -1)))
    return svg(960, 540, back_plate(corners, 6, .35))


@graphic("verse_reference", "Podpis fragmentu", "labels", scale=.5, y=.28, animation={"entrance": "drawRight", "loop": "none", "exit": "fade", "length": 0.6, "strength": 1}, tags="werset cytat podpis źródło autor")
def verse_reference(t):
    body = rect(96, 40, 880, 120, 16, NAVY, opacity=".86") + rect(96, 40, 10, 120, 0, GOLD) + line(24, 100, 74, 100, GOLD, 10) + path("M96 84L112 100L96 116L80 100Z", GOLD, NAVY, 5)
    return svg(1000, 200, body + line(136, 142, 936, 142, GOLD, 4))
