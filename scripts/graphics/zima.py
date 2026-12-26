"""Pack "Zima i święta": snow, frost, a warm home, Christmas and New Year."""
import random

from .kit import *
from .swiatlo import FADE, SKIN, SKIN_DARK, flame, joint, limb, on_loop, smooth, star4, walk

GRAPHICS, graphic = catalogue()

WHITE, CREAM, GOLD, WINE, NAVY = "#F7F7F5", "#F5EBD9", "#E3B565", "#7A1F2B", "#15233F"
RED, RED_DARK, FIR, FIR_LIGHT, ICE = "#C8202F", "#8E1420", "#1F5B3C", "#2F7D53", "#D9ECFF"
SNOW, SNOW_SHADE, FROST, LAMP, LIGHT = "#FFFFFF", "#C4D6EA", "#8FBCE6", "#FFC65A", "#FFF3CF"
WOOD, WOOD_DARK, WOOD_LIGHT, BRONZE = "#8A5A34", "#5E3A20", "#B07C4C", "#B07C35"


# MARK: Pieces of this pack

def flake(x, y, r, color, turn=0.0, width=None) -> str:
    """Snow crystal with six arms."""
    w = width or r * .15
    arm = f"M0 0V{-r:.1f}M0 {-r * .45:.1f}L{-r * .26:.1f} {-r * .72:.1f}M0 {-r * .45:.1f}L{r * .26:.1f} {-r * .72:.1f}M0 {-r * .72:.1f}L{-r * .17:.1f} {-r * .9:.1f}M0 {-r * .72:.1f}L{r * .17:.1f} {-r * .9:.1f}"
    return f'<g transform="translate({x:.1f} {y:.1f}) rotate({turn:.1f})">' + "".join(path(arm, None, color, w, transform=f"rotate({k * 60})") for k in range(6)) + "</g>"


def put(body, x=0.0, y=0.0, turn=0.0, sx=1.0, sy=None) -> str:
    """Places a piece drawn around (0, 0)."""
    return f'<g transform="translate({x:.2f} {y:.2f}) rotate({turn:.2f}) scale({sx:.4f} {sx if sy is None else sy:.4f})">{body}</g>'


def fir_tree(x, y, h, color=FIR, light=FIR_LIGHT, snow=True) -> str:
    """Small tree standing on (x, y)."""
    w, body = h * .3, rect(x - h * .04, y - h * .14, h * .08, h * .14, 0, WOOD_DARK)
    for k, (a, b, q) in enumerate(((.12, .52, 1), (.36, .74, .8), (.6, 1, .58))):
        body += path(f"M{x:.1f} {y - h * b:.1f}L{x + w * q:.1f} {y - h * a:.1f}Q{x:.1f} {y - h * (a - .05):.1f} {x - w * q:.1f} {y - h * a:.1f}Z", color, color, h * .03) + path(f"M{x:.1f} {y - h * b:.1f}L{x - w * q:.1f} {y - h * a:.1f}Q{x - w * q * .5:.1f} {y - h * (a - .03):.1f} {x - w * q * .3:.1f} {y - h * (a - .03):.1f}Z", light)
        if snow: body += path(f"M{x:.1f} {y - h * b:.1f}L{x + w * q * .52:.1f} {y - h * (a + (b - a) * .46):.1f}Q{x + w * q * .2:.1f} {y - h * (a + (b - a) * .38):.1f} {x:.1f} {y - h * (a + (b - a) * .54):.1f}Q{x - w * q * .24:.1f} {y - h * (a + (b - a) * .34):.1f} {x - w * q * .52:.1f} {y - h * (a + (b - a) * .46):.1f}Z", SNOW)
    return body


def bow(x, y, s, color, dark) -> str:
    """Tied ribbon with two loops and two ends, 2·s wide."""
    body = ""
    for k in (-1, 1): body += path(f"M{x} {y}L{x + k * s * .5:.1f} {y + s * .95:.1f}L{x + k * s * .62:.1f} {y + s * .74:.1f}L{x + k * s * .84:.1f} {y + s * .82:.1f}Z", dark, dark, s * .06)
    for k in (-1, 1): body += path(f"M{x} {y}C{x + k * s * .3:.1f} {y - s * .6:.1f} {x + k * s:.1f} {y - s * .7:.1f} {x + k * s:.1f} {y - s * .12:.1f}C{x + k * s:.1f} {y + s * .4:.1f} {x + k * s * .4:.1f} {y + s * .24:.1f} {x} {y}Z", color) + path(f"M{x + k * s * .16:.1f} {y}C{x + k * s * .4:.1f} {y - s * .3:.1f} {x + k * s * .74:.1f} {y - s * .36:.1f} {x + k * s * .76:.1f} {y - s * .1:.1f}C{x + k * s * .74:.1f} {y + s * .14:.1f} {x + k * s * .4:.1f} {y + s * .1:.1f} {x + k * s * .16:.1f} {y}Z", dark)
    return body + rect(x - s * .19, y - s * .2, s * .38, s * .42, round(s * .1), color)


# MARK: Snow and frost

@graphic("falling_snow", "Padający śnieg", "nature", "loop", length=3, scale=.9, animation=FADE, tags="śnieg pada zima płatki pogoda")
def falling_snow(t):
    rng, body = random.Random(21), ""
    for i in range(46):
        size = 0 if i < 9 else 1 if i < 24 else 2
        x, y0, phase = 72 + 656 * ((i * .618 + .08 * rng.random()) % 1), rng.random(), rng.random()
        r = (rng.uniform(34, 46), rng.uniform(10, 14), rng.uniform(6, 8))[size]
        q = (y0 + t) % 1
        y = lerp(26, 474, q)
        x += (20, 14, 10)[size] * wave(t, 1, phase)
        fade = clamp(min(q, 1 - q) * 8)
        spin = 60 * t * (1 if i % 2 else -1) + 60 * phase
        body += (flake(x, y, r * fade, SNOW, spin, 6) if size == 0 else circle(x, y, r * fade, SNOW)) if fade > .05 else ""
    return svg(800, 500, back_plate(body, 8, .45))


@graphic("frost_growth", "Szron na szybie", "marks", "once", length=2.2, ways=("Zamarza", "Taje"), isFullscreen=True, scale=1, animation=FADE, tags="szron mróz okno lód ramka zamarza kwiaty lodowe")
def frost_growth(t):
    p, rng, body = inout(seg(t, .02, .9)), random.Random(9), ""
    def fern(x, y, angle, long, width, late):
        nonlocal body
        q = seg(p, late, late + .62)
        if q <= 0: return
        curve, px, py, a = [], x, y, angle
        n = int(long / 15)
        bend = rng.uniform(-.026, .026)
        barbs = [rng.uniform(.75, 1.1) for _ in range(n + 1)]
        for i in range(n + 1):
            curve.append((px, py, a))
            px, py, a = px + 15 * cos(a), py + 15 * sin(a), a + bend
        shown = q * n
        for i in range(1, n):
            grown = clamp((shown - i) / 5)
            if grown <= 0: break
            u = i / n
            size = long * .27 * sin(pi * (u * .86 + .14)) ** .8 * grown * barbs[i]
            cx, cy, ca = curve[i]
            for side in (-1, 1):
                b = ca + side * .95
                ex, ey = cx + size * cos(b), cy + size * sin(b)
                body += path(f"M{cx:.1f} {cy:.1f}Q{cx + size * .6 * cos(b + side * .16):.1f} {cy + size * .6 * sin(b + side * .16):.1f} {ex:.1f} {ey:.1f}", None, "#FFFFFF" if i % 2 else ICE, max(2.6, width * .55))
                if size > 26:
                    for w in (.45, .72):
                        mx, my, c = cx + size * w * cos(b), cy + size * w * sin(b), b - side * .8
                        body += line(mx, my, mx + size * .3 * cos(c), my + size * .3 * sin(c), "#FFFFFF", 2.4)
        body += path("M" + "L".join(f"{a:.1f} {b:.1f}" for a, b, _ in curve[:max(2, int(shown) + 1)]), None, "#FFFFFF", width)
    for cx, cy, sx, sy in ((0, 0, 1, 1), (960, 0, -1, 1), (0, 540, 1, -1), (960, 540, -1, -1)):
        for ox, oy, a, long in ((0, 0, .5, 270), (0, 0, 1.08, 205), (0, 118, .34, 170), (150, 0, 1.16, 140), (0, 226, .1, 96), (270, 0, 1.36, 88)):
            long *= rng.uniform(.88, 1.12)
            turn = math.atan2(sy * sin(a), sx * cos(a))
            fern(cx + sx * ox, cy + sy * oy, turn, long, 5, rng.uniform(0, .22))
    for x in (400, 480, 560):
        fern(x + rng.uniform(-14, 14), 0, pi / 2 + rng.uniform(-.2, .2), rng.uniform(50, 80), 4.4, rng.uniform(.1, .3))
        fern(x + rng.uniform(-14, 14), 540, -pi / 2 + rng.uniform(-.2, .2), rng.uniform(50, 80), 4.4, rng.uniform(.1, .3))
    edge = 22 * p
    veil = f'<radialGradient id="veil" cx="480" cy="270" r="560" gradientTransform="translate(0 118) scale(1 .5625)" gradientUnits="userSpaceOnUse"><stop offset=".62" stop-color="#BFDDF5" stop-opacity="0"/><stop offset="1" stop-color="#BFDDF5" stop-opacity="{.85 * p:.3f}"/></radialGradient>' + rect(0, 0, 960, 540, 0, "url(#veil)")
    rim = path(f"M0 0H960V540H0ZM{edge:.1f} {edge:.1f}V{540 - edge:.1f}H{960 - edge:.1f}V{edge:.1f}Z", ICE, opacity=".55", fill_rule="evenodd")
    return svg(960, 540, veil + rim + back_plate(body, 3, .35))


@graphic("dripping_icicles", "Kapiące sople", "nature", "loop", length=2.4, rest=.3, scale=.5, y=-.3, tags="sople odwilż lód kapie dach topnieje")
def dripping_icicles(t):
    body, drops = "", ""
    for i, (x, long, w) in enumerate(((78, 120, 24), (142, 196, 30), (206, 92, 20), (272, 232, 34), (342, 142, 26), (404, 78, 18), (470, 216, 32), (538, 118, 23), (602, 176, 29), (668, 90, 20), (724, 140, 24))):
        if i == 3: long -= 16 * (.5 - .5 * cos(2 * pi * t))
        y = 106
        shape = f"M{x - w} {y}Q{x - w * .7:.1f} {y + long * .42:.1f} {x - 5} {y + long - 6:.1f}Q{x} {y + long + 5:.1f} {x + 5} {y + long - 6:.1f}Q{x + w * .7:.1f} {y + long * .42:.1f} {x + w} {y}Z"
        body += path(shape, "#A9D2F2") + clip(path(shape, "#000"), path(f"M{x + w * .15:.1f} {y}Q{x + w * .3:.1f} {y + long * .4:.1f} {x} {y + long + 8:.1f}H{x + w + 5}V{y}Z", "#6FA9DA") + path(f"M{x - w * .55:.1f} {y}Q{x - w * .42:.1f} {y + long * .36:.1f} {x - w * .12:.1f} {y + long * .66:.1f}", None, "#FFFFFF", 7))
        if i in (1, 3, 6, 8):
            q = (t + {1: .1, 3: .62, 6: .36, 8: .85}[i]) % 1
            tip = y + long
            if q < .55: drops += circle(x, tip + 2 + 5 * q, 11 * inout(q / .55), "#6FA9DA")
            else:
                s = (q - .55) / .45
                dy = tip + 5 + (452 - tip) * s * s
                r = 11 * (1 - seg(s, .88, 1))
                drops += path(f"M{x} {dy - r * 2.2:.1f}Q{x + r} {dy - r * .6:.1f} {x + r:.1f} {dy:.1f}A{r:.1f} {r:.1f} 0 0 1 {x - r:.1f} {dy:.1f}Q{x - r} {dy - r * .6:.1f} {x} {dy - r * 2.2:.1f}Z", "#6FA9DA") + circle(x - r * .3, dy, r * .3, WHITE)
    roof = rect(24, 80, 752, 34, 6, WOOD) + rect(24, 98, 752, 16, 5, WOOD_DARK)
    snow = "M24 88V66Q30 34 78 36Q120 18 178 32Q250 14 322 32Q400 20 462 32Q540 16 606 34Q676 22 716 38Q770 38 776 68V88Q748 102 716 88Q680 104 640 88Q590 106 544 88Q500 100 452 88Q400 106 350 88Q300 100 256 88Q204 106 156 88Q110 102 74 88Q46 98 24 88Z"
    return svg(800, 470, body + drops + roof + path(snow, SNOW_SHADE) + clip(path(snow, "#000"), group(path(snow, SNOW), y=-11)))


@graphic("winter_thermometer", "Termometr na mrozie", "objects", "once", length=2, ways=("Mróz", "Ociepla się"), scale=.3, x=.29, tags="temperatura mróz minus zimno ocieplenie termometr stopnie")
def winter_thermometer(t):
    p = inout(seg(t, .08, .8))
    zero, step = 292, 9.2
    degrees = lerp(8, -16, p)
    y = zero - degrees * step
    body = rect(80, 34, 200, 572, 44, NAVY) + rect(94, 48, 172, 544, 34, "#FDFDFB")
    for d in range(-20, 21, 2):
        ty = zero - d * step
        long = 40 if d % 10 == 0 else 22
        body += line(210, ty, 210 + long, ty, "#2F6DB0" if d < 0 else NAVY if d == 0 else RED, 9 if d == 0 else 6)
    body += line(108, zero, 144, zero, NAVY, 9)
    body += rect(154, 74, 44, 430, 22, "#D5DEE8") + circle(176, 520, 42, "#D5DEE8")
    body += circle(176, 520, 30, RED) + rect(164, y, 24, 520 - y, 0, RED) + circle(176, y, 12, RED) + rect(160, 92, 7, 390, 3, "#FFFFFF") + circle(166, 510, 8, "#FF8A92")
    body += rect(146, 14, 68, 28, 8, "#5B6B84")
    # frost settles on the case while it gets cold
    cap = "M68 92C54 40 96 8 180 10S306 40 292 92C286 112 268 108 262 90C250 112 232 104 226 86C212 108 188 104 180 84C170 104 148 106 138 86C130 106 110 110 100 90C92 110 74 112 68 92Z"
    frost = path(cap, SNOW_SHADE) + clip(path(cap, "#000"), group(path(cap, SNOW), y=-9))
    crystal = "".join(flake(x, fy, r * back(seg(p, late, late + .4), 1.4), FROST, turn, 7) for x, fy, r, turn, late in ((330, 150, 42, 10, .3), (338, 330, 34, 0, .45), (322, 484, 44, 20, .55)) if p > late)
    return svg(400, 620, back_plate(body, 10, .25) + (group(back_plate(frost, 6, .22), y=-12 * (1 - out(seg(p, .3, .8))), about=(180, 90), opacity=seg(p, .3, .6)) if p > .3 else "") + back_plate(crystal, 6, .3))


@graphic("melting_snowman", "Bałwan", "nature", "once", length=2.4, rest=.0, ways=("Topnieje", "Lepi się"), scale=.32, x=.27, y=.05, tags="bałwan śnieg topnieje dzieci odwilż lepić")
def melting_snowman(t):
    p = inout(seg(t, .04, .9))
    ground = 556
    def ball(base, r, gone):
        k = 1 - gone
        ry = r * k ** .8
        return base - ry * 1.72, base - ry, r * (1 + .32 * sin(pi * gone) - .1 * gone) * (1 if gone < .85 else (1 - gone) / .15 * .7 + .3), ry
    a, b, c = seg(p, .3, 1), seg(p, .14, .86), seg(p, 0, .74)
    top1, y1, w1, h1 = ball(ground, 112, a)
    top2, y2, w2, h2 = ball(top1 + 8 * (1 - a), 82, b)
    top3, y3, w3, h3 = ball(top2 + 4 * (1 - b), 60, c)
    lean = 24 * sin(pi * min(1, p * 1.2)) if p < .83 else 0
    x2, x3 = 260 + lean * .4, 260 + lean
    puddle = out(seg(p, .08, 1))
    body = (ellipse(260, ground, 60 + 184 * puddle, 6 + 27 * puddle, "#6FA9DA") + ellipse(256, ground - 3, 52 + 172 * puddle, 4 + 21 * puddle, "#A9D2F2") + path(f"M{260 - 150 * puddle:.1f} {ground}Q{260 - 100 * puddle:.1f} {ground - 13} {260 - 40 * puddle:.1f} {ground - 13}", None, "#E4F3FF", 7)) if p > .02 else ""
    def snow(x, y, w, h): return ellipse(x, y, w, h, SNOW_SHADE) + clip(ellipse(x, y, w, h, "#000"), ellipse(x - w * .16, y - h * .16, w, h, SNOW)) if h > 3 else ""
    def lay(x0, y0, x1, y1, q): return lerp(x0, x1, q), lerp(y0, y1, q ** 1.6)
    arms = ""
    for side, late in ((-1, .1), (1, .2)):
        q = inout(seg(p, late, late + .6))
        ax, ay = lay(x2 + side * w2 * .84, y2 - 14, 260 + side * 118, ground - 4, q)
        arms += put(path("M0 0L74 -40M44 -24L48 -58M52 -28L84 -22", None, WOOD_DARK, 10), ax, ay, side * lerp(0, 26, q), side, 1)
    figure = arms + snow(260, y1, w1, h1) + snow(x2, y2, w2, h2)
    for k in range(3):
        bx, by = lay(x2 + 6, y2 - 24 + k * 32, 190 + k * 50, ground + 6 - 4 * (k % 2), inout(seg(p, .3 + k * .08, .85)))
        figure += circle(bx, by, 9, "#22262E")
    figure += snow(x3, y3, w3, h3)
    q = inout(seg(p, .22, .8))
    sx, sy = lay(x3, y3 + h3 * .86, 240, ground - 10, q)
    figure += put(path("M-56 -14Q0 18 56 -14Q66 4 56 18Q0 46 -56 18Q-66 4 -56 -14Z", RED) + path("M22 14L52 12L64 98L30 102Z", RED_DARK) + "".join(line(-40 + i * 26, 4 + (i % 3) * 3, -36 + i * 26, 24 + (i % 3) * 3, GOLD, 8) for i in range(4)) + line(34, 66, 62, 62, GOLD, 8), sx, sy, lerp(0, -6, q), lerp(1, 1.25, q), lerp(1, .5, q))
    eq = inout(seg(p, .05, .62))
    for side in (-1, 1):
        ex, ey = lay(x3 + 8 + side * 21, y3 - 14, 260 + side * 76 + 10, ground - 6, eq)
        figure += circle(ex, ey, 8, "#22262E")
    figure += "".join(circle(x3 + 8 + 27 * cos(a), y3 + 8 + 24 * sin(a), 4.5, "#22262E", opacity=f"{1 - seg(p, 0, .2):.2f}") for a in (.35, .95, 1.57, 2.19, 2.79)) if p < .2 else ""
    nx, ny = lay(x3 + 8, y3 + 6, 318, ground + 4, inout(seg(p, .1, .7)))
    figure += put(path("M0 -11Q-9 0 0 11L72 5Q78 0 72 -3Z", "#F0812D") + path("M18 -8L21 2M40 -5L42 3", None, "#C75F17", 5), nx, ny, lerp(4, 14, p))
    hq = inout(seg(p, .3, .95))
    hx, hy = lay(x3 - 6, top3 + 15 * (1 - c), 150, ground - 14, hq)
    hat = path("M-44 -84Q0 -94 44 -84L38 0H-38Z", "#2A2F3A") + rect(-39, -26, 78, 20, 0, RED) + rect(-68, -8, 136, 17, 8, "#1A1E26") + path("M-34 -78L-29 -30H-16L-19 -80Z", "#4A5160")
    return svg(520, 610, back_plate(body, 8, .15) + back_plate(figure + put(hat, hx, hy, lerp(-7, -16, hq)), 10, .28))


@graphic("snow_boot_prints", "Ślady na śniegu", "nature", "once", length=2.2, scale=.34, x=.2, y=.16, animation=FADE, tags="ślady kroki spacer śnieg droga trop")
def snow_boot_prints(t):
    land = "M150 128C210 112 300 122 366 108C440 98 540 104 566 130C592 190 622 280 648 372C654 416 600 428 520 424C420 420 380 446 280 440C180 436 70 446 40 408C24 380 96 210 150 128Z"
    body = group(path(land, "#9DBAD8"), y=34) + group(path(land, SNOW_SHADE), y=20) + path(land, SNOW)
    body += "".join(path(d, None, "#D5E3F1", 9) for d in ("M96 330Q130 316 176 322", "M430 150Q480 142 520 152", "M470 384Q530 372 580 380", "M214 168Q250 156 290 162", "M546 286Q576 280 596 286"))
    sole = path("M-6 -76C22 -78 30 -52 26 -28C23 -10 18 4 18 14Q0 22 -16 14C-18 -6 -28 -18 -29 -38C-30 -60 -22 -75 -6 -76Z", "#7FA3CB") + path("M-17 26Q0 34 18 26L19 48Q16 66 1 66T-17 48Z", "#7FA3CB")
    tread = path("M-28 -40C-30 -60 -22 -75 -6 -76C8 -77 18 -70 22 -60", None, "#4F7BAA", 6) + path("M-15 -52L-2 -60L12 -52M-16 -34L-1 -42L14 -34M-12 -16L0 -24L11 -16M-6 48H8", None, "#4F7BAA", 6)
    steps = ((196, 392, 1.0, 12), (300, 366, .96, 20), (270, 290, .84, 16), (366, 268, .8, 20), (348, 212, .7, 16), (430, 196, .66, 18), (418, 154, .54, 14), (484, 144, .5, 18))
    for i, (x, y, s, turn) in enumerate(steps):
        q = seg(t, .04 + i * .105, .12 + i * .105)
        if q > 0: body += group(put(sole + tread, x, y, turn, s * lerp(1.15, 1, q) * (-1 if i % 2 else 1), s * lerp(1.15, 1, q) * .8), opacity=q)
    twig = path("M560 340Q590 260 600 176M586 268L624 226M592 236L570 196M598 200L616 170", None, WOOD_DARK, 9) + "".join(circle(x, y, 8, RED) for x, y in ((624, 224), (570, 194), (601, 172), (618, 168))) + ellipse(558, 344, 30, 10, SNOW_SHADE)
    return svg(690, 500, back_plate(body, 8, .22) + twig)


@graphic("bird_feeder", "Karmnik z ptakiem", "nature", "loop", length=2.8, rest=.0, scale=.32, x=.27, tags="karmnik sikorka ptaki dokarmiać ogród ziarno")
def bird_feeder(t):
    # post, floor, back wall, posts and roof
    body = rect(246, 420, 34, 176, 4, WOOD_DARK) + path("M190 420L252 500V470L222 420ZM336 420L274 500V470L304 420Z", WOOD_DARK)
    body += rect(126, 226, 274, 170, 0, "#6A4327") + "".join(line(x, 226, x, 390, WOOD_DARK, 5) for x in (180, 234, 288, 342))
    body += rect(108, 216, 24, 190, 4, WOOD_LIGHT) + rect(394, 216, 24, 190, 4, WOOD_LIGHT)
    body += "".join(ellipse(x, y, 11, 7, c) for x, y, c in ((172, 392, "#D9A441"), (192, 386, "#3A2A1E"), (208, 394, "#D9A441"), (228, 388, "#E8C27A"), (150, 394, "#3A2A1E"), (246, 394, "#D9A441"), (186, 396, "#E8C27A"), (266, 392, "#3A2A1E")))
    # the bird: two pecks, a hop to the seed and back
    hop = sin(pi * seg(t, .08, .2)) + sin(pi * seg(t, .74, .86))
    near = inout(seg(t, .08, .2)) - inout(seg(t, .74, .86))
    peck = sin(pi * seg(t, .26, .38)) + sin(pi * seg(t, .42, .54))
    look = 9 * sin(pi * seg(t, .58, .72))
    x, y = 336 - 34 * near, 398 - 26 * hop
    blue, yellow, black = "#5E7E98", "#F0C233", "#1B1F27"
    tail = path("M44 -52L128 -14L122 2L108 0L34 -26Z", blue) + line(60, -38, 114, -10, black, 6)
    trunk = path("M-54 -78C-58 -30 -22 -8 14 -10C50 -14 70 -36 60 -62C46 -96 10 -112 -20 -112C-40 -112 -52 -100 -54 -78Z", yellow) + path("M-50 -72Q-40 -34 -6 -14", None, black, 13)
    wing = path("M-10 -96C24 -106 62 -76 86 -34C52 -32 10 -36 -8 -62Z", blue) + path("M0 -62Q36 -46 74 -40M8 -78Q36 -64 60 -58", None, "#DCE7EF", 7)
    head = circle(-34, -118, 37, black) + path("M-60 -112Q-34 -136 -12 -112Q-18 -88 -40 -88Q-56 -92 -60 -112Z", WHITE) + circle(-48, -130, 6, WHITE) + circle(-48, -130, 3.4, "#000") + path("M-68 -124L-92 -114L-67 -108Z", "#3A4049")
    legs = path("M-4 -14L-8 4M18 -14L20 4M-20 5H2M8 5H32", None, "#4B5563", 7)
    bird = put(legs + put(tail + trunk + wing + put(head, 0, 0, -26 * peck + look * .6), 0, 0, -30 * peck), x, y)
    front = rect(92, 398, 342, 30, 6, WOOD) + rect(92, 398, 342, 11, 5, WOOD_LIGHT) + rect(86, 378, 20, 50, 5, WOOD) + rect(420, 378, 20, 50, 5, WOOD)
    roof = path("M263 60L478 222L454 250L263 108L72 250L48 222Z", WOOD) + path("M263 108L394 206V226H132V206Z", "#7A4E2C") + circle(263, 172, 19, WOOD_DARK)
    snow = "M263 34C284 32 296 46 312 62L480 192Q506 214 486 230Q466 240 448 220Q430 226 412 198Q390 200 372 172Q350 172 334 146Q312 146 300 122Q282 112 263 112Q240 112 226 126Q210 148 190 148Q170 176 150 176Q136 202 112 200Q96 226 76 222Q58 242 40 228Q22 212 46 190L214 62Q234 34 263 34Z"
    return svg(526, 610, body + bird + front + roof + back_plate(path(snow, SNOW_SHADE) + clip(path(snow, "#000"), group(path(snow, SNOW), x=-4, y=-12)), 6, .22))


@graphic("winter_cottage", "Chata z dymem", "nature", "once", length=2.4, ways=("Zapala światła", "Gasi światła"), scale=.36, x=.24, y=.05, tags="dom chata zima dym wieczór górska domek komin")
def winter_cottage(t):
    a, b, c = (inout(seg(t, k, k + .16)) for k in (.1, .28, .44))
    smoke = ""
    for k in range(6):
        q = seg(t, .3 + k * .02, 1 - .05 * (5 - k) * .2)
        s = out(q) * (k + 1) / 6
        if s > .02: smoke += circle(438 + 90 * s ** 1.6 + 9 * sin(5 * s + k), 128 - 96 * s, 13 + 27 * s, mix("#DDE4EC", "#AEBBC9", .15 * (k % 2)), opacity=f"{.95 - .35 * s:.2f}")
    trees = fir_tree(92, 470, 250) + fir_tree(560, 474, 200)
    house = rect(148, 280, 344, 196, 0, WOOD)
    house += "".join(rect(136, 284 + i * 32, 368, 28, 14, "#93613A" if i % 2 else "#835330") + line(152, 290 + i * 32, 488, 290 + i * 32, "#B98559", 4) for i in range(6))
    house += rect(408, 130, 60, 110, 3, "#8B4A3A") + "".join(line(412, y, 464, y, "#6C3628", 4) for y in (160, 182, 204)) + rect(400, 118, 76, 20, 4, "#6C3628") + rect(400, 104, 76, 20, 10, SNOW)
    def window(x, on):
        w = rect(x, 328, 84, 78, 5, CREAM) + rect(x + 9, 337, 66, 60, 2, mix("#22324F", "#FFC95C", on)) + rect(x + 38, 337, 8, 60, 0, CREAM) + rect(x + 9, 363, 66, 8, 0, CREAM) + rect(x - 8, 402, 100, 13, 6, SNOW)
        return glow(x + 42, 366, 96, LAMP, .6 * on) + w
    house += rect(286, 336, 76, 140, 4, WOOD_DARK) + path("M286 340H362M298 350V470M324 350V470M350 350V470", None, "#7B4C2B", 6) + circle(350, 412, 6, GOLD) + window(174, a) + window(384, b)
    gable = path("M320 132L520 290H120Z", "#7A4B2A") + path("M320 132L520 290H120Z", None, WOOD_DARK, 8) + "".join(line(x, 286, x, 290 - (200 - abs(x - 320)) * .72, WOOD_DARK, 5) for x in range(170, 480, 38)) + circle(320, 236, 31, CREAM) + circle(320, 236, 22, mix("#22324F", "#FFC95C", c)) + line(320, 214, 320, 258, CREAM, 6) + line(298, 236, 342, 236, CREAM, 6)
    snow = "M320 78Q344 76 362 94L560 262Q582 284 562 300Q544 310 528 294Q508 306 490 284Q468 290 452 262Q428 266 412 238Q388 238 374 208Q352 204 340 178Q330 166 320 166Q308 166 298 184Q282 210 262 206Q246 240 224 236Q206 266 184 262Q168 292 144 284Q124 308 104 294Q88 308 74 298Q58 282 80 262L278 94Q296 76 320 78Z"
    ground = "M24 520Q20 466 92 462Q200 440 320 456Q460 440 548 462Q622 466 616 522Q600 552 320 552T24 520Z"
    layers = trees + house + gable + path(snow, SNOW_SHADE) + clip(path(snow, "#000"), group(path(snow, SNOW), x=-3, y=-14))
    layers += path(ground, SNOW_SHADE) + clip(path(ground, "#000"), group(path(ground, SNOW), y=-14)) + path("M296 470Q300 500 250 536H392Q356 500 354 470Z", mix("#DCE8F4", "#FFE3A6", b))
    return svg(640, 620, group(back_plate(smoke, 6, .2) + back_plate(layers, 8, .18), y=54))


# MARK: Sport

@graphic("child_on_sled", "Sanki", "people", "once", length=1.8, rest=.62, scale=.44, y=.1, animation=FADE, tags="sanki zjazd dziecko zabawa ferie saneczki")
def child_on_sled(t):
    q = seg(t, 0, .86)
    run = q * q * (1.9 - .9 * q)
    x = lerp(150, 570, run)
    slope = lambda v: 240 + 160 * inout(clamp((v - 20) / 720))
    y = slope(x)
    turn = math.degrees(math.atan2(slope(x + 60) - slope(x - 60), 120)) + 3 * sin(9 * pi * q) * (1 - q)
    hill = "M20 " + f"{slope(20):.1f}" + "".join(f"L{v} {slope(v):.1f}" for v in range(40, 781, 20)) + "V440Q780 476 744 476H56Q20 476 20 440Z"
    body = path(hill, SNOW_SHADE) + clip(path(hill, "#000"), group(path(hill, SNOW), y=0) + path("M20 330Q240 340 420 420T780 470V480H20Z", "#DFEAF5") + path("M20 400Q200 400 330 476H20Z", SNOW_SHADE))
    if x > 130: body += "".join(path("M" + "L".join(f"{v:.0f} {slope(v) + o:.1f}" for v in range(40, int(x) - 20, 12)), None, "#9DBAD8", 6) for o in (5, 15) if int(x) - 20 > 64)
    lean = -10 * seg(q, .1, .5) + 14 * seg(q, .85, 1)
    flap = 8 * sin(8 * 2 * pi * t) * (1 - seg(t, .84, .95))
    sled = path("M-104 -2H82Q116 -4 116 -36Q114 -54 96 -52", None, WOOD_DARK, 12) + "".join(line(a, -4, a + 4, -40, WOOD, 11) for a in (-76, -6, 58)) + rect(-108, -54, 188, 17, 7, WOOD_LIGHT) + rect(-108, -43, 188, 7, 3, WOOD)
    coat, blue = RED, "#2E5E96"
    legs = path("M-34 -72Q10 -96 40 -74L66 -58", None, "#22426E", 34) + path("M62 -84V-52H94Q98 -66 80 -72Z", "#3A2A20", "#3A2A20", 8)
    scarf = path(f"M-24 -158Q-66 {-162 + flap:.1f} -98 {-146 - flap:.1f}L-104 {-168 - flap:.1f}Q-64 {-186 + flap:.1f} -20 -178Z", GOLD)
    trunk = path("M-66 -56C-72 -110 -54 -156 -18 -162C14 -160 24 -120 18 -58Q-20 -44 -66 -56Z", coat) + path("M-66 -56C-72 -110 -54 -156 -18 -162C-40 -130 -44 -90 -38 -51Q-54 -52 -66 -56Z", RED_DARK) + rect(-70, -68, 92, 17, 8, CREAM)
    arm = path("M-12 -134Q24 -118 58 -112", None, "#DD3A48", 27) + circle(66, -110, 17, blue) + path("M66 -104Q92 -80 100 -50", None, CREAM, 6)
    head = circle(2, -198, 38, SKIN) + circle(28, -188, 8, "#EE8E7E") + path("M-38 -200C-42 -254 34 -260 42 -212Q4 -224 -38 -200Z", blue) + path("M-42 -192Q0 -224 46 -206", None, CREAM, 17) + circle(-6, -252, 17, CREAM) + rect(-28, -172, 50, 20, 9, GOLD) + circle(20, -204, 4.5, "#22262E")
    rider = put(scarf + legs + trunk + head + arm, 0, 0, lean)
    spray, rng = "", random.Random(2)
    if .12 < q < 1:
        for i in range(12):
            s = (q * 5 + i / 12) % 1
            a = rng.uniform(.25, 1.1)
            spray += circle(-96 - 92 * s * cos(a), -6 - 80 * s * sin(a) + 70 * s * s, (1 - s) * rng.uniform(8, 16) * min(1, (1 - q) * 6), SNOW)
    return svg(800, 500, back_plate(body, 8, .22) + put(back_plate(spray, 5, .25) + rider + sled, x, y - 3, turn, .8))


@graphic("downhill_skier", "Narciarz", "people", "loop", length=2, rest=.25, scale=.34, x=.26, y=.02, tags="narty stok ferie sport góry narciarz zjazd slalom")
def downhill_skier(t):
    s = sin(2 * pi * t)
    way = cos(2 * pi * t)
    cx = 300 + 46 * s
    hip = (cx, 318 + 12 * abs(s))
    snow, rng = "", random.Random(6)
    for i in range(22):
        q = (t * 2 + i / 22) % 1
        side = 1 if s > 0 else -1
        a = rng.uniform(.1, 1.0)
        snow += circle(300 + 104 * s + side * (28 + 150 * q * cos(a)), 520 - 150 * q * sin(a) + 90 * q * q, (1 - q) * rng.uniform(10, 20) * abs(s) ** .7, SNOW)
    drift = path(f"M{300 - 210} 546Q300 {520 + 10 * s:.1f} 510 546Q420 572 300 570T90 546Z", SNOW_SHADE) + path("M112 542Q300 514 488 540Q400 558 300 556T112 542Z", SNOW)
    skis = legs = ""
    for k in (-1, 1):
        fx, fy = 300 + 78 * s + k * 34, 516 - k * s * 16
        turn = 90 - 48 * s
        skis += put(path("M-98 -8H92Q118 -10 124 -26Q134 -8 116 5Q108 9 92 9H-98Q-106 0 -98 -8Z", "#2E5E96") + rect(-60, -8, 120, 6, 3, "#8FBCE6"), fx, fy, turn if s <= 0 else turn, .84, 1)
        kx, ky = joint(hip[0] + k * 17, hip[1], fx, fy - 16, 100, 102, -1 if s > 0 else 1)
        legs += path(f"M{hip[0] + k * 17:.1f} {hip[1]:.1f}Q{kx:.1f} {ky:.1f} {fx:.1f} {fy - 34:.1f}", None, NAVY if k > 0 else "#22365C", 40) + put(path("M-20 -40H20L26 2H-24Z", "#D8DEE6", "#D8DEE6", 6) + path("M-18 -26H20M-20 -10H22", None, "#7C8798", 7), fx, fy, 10 * s)
    tilt = -7 * s
    trunk = path("M-54 -146Q0 -166 54 -146Q62 -80 40 6Q0 18 -40 6Q-62 -80 -54 -146Z", RED) + path("M54 -146Q62 -80 40 6Q22 12 8 12Q34 -60 26 -154Q42 -152 54 -146Z", RED_DARK) + path("M-56 -98Q0 -80 57 -98L56 -74Q0 -56 -54 -74Z", WHITE)
    arms = ""
    for k in (-1, 1):
        lift = 16 * way * k
        hx, hy = k * 112, -70 - lift
        arms += path(f"M{k * 48} -132Q{k * 98} {-122 - lift * .4:.1f} {hx} {hy:.1f}", None, RED if k < 0 else RED_DARK, 32) + path(f"M{hx} {hy - 18:.1f}L{hx + k * 46} {hy + 178 + lift:.1f}", None, "#C7CFDA", 8) + ellipse(hx + k * 42, hy + 160 + lift, 17, 6, "#3A4354") + circle(hx, hy, 19, "#22262E")
    head = rect(-16, -172, 32, 28, 8, SKIN_DARK) + circle(0, -198, 41, SKIN) + path("M-46 -198C-48 -262 48 -262 46 -198Q30 -214 0 -214T-46 -198Z", WHITE) + path("M-44 -206Q0 -230 44 -206L42 -184Q22 -178 0 -184Q-22 -178 -42 -184Z", "#22262E") + path("M-34 -204Q0 -220 34 -204L32 -190Q16 -186 0 -192Q-16 -186 -32 -190Z", "#F2A93B") + path("M-26 -203L-14 -208L-22 -191L-29 -190Z", "#FFE3A6")
    person = put(arms + trunk + head, hip[0], hip[1] + 4, tilt)
    return svg(600, 650, back_plate(drift, 8, .22) + skis + legs + back_plate(person, 8, .25) + back_plate(snow, 6, .25))


@graphic("ice_skate", "Łyżwa", "objects", "once", length=1.8, scale=.32, x=.24, y=.08, tags="łyżwy lodowisko lód ferie ślad łyżwa figurowa")
def ice_skate(t):
    p = inout(seg(t, .04, .76))
    ice = ellipse(320, 504, 296, 62, "#9CC7EA") + ellipse(320, 498, 286, 55, "#CFE6F8") + path("M96 480Q140 462 200 456M470 536Q530 528 562 512", None, "#FFFFFF", 9)
    x, y = lerp(236, 370, p), lerp(474, 500, p) + 14 * sin(pi * p)
    trail = [(lerp(60, x + 60, i / 30), 0) for i in range(31)]
    trail = [(a, 486 + 26 * sin(pi * clamp((a - 60) / 420)) + 4) for a, _ in trail]
    body = ice + path(smooth(trail), None, "#4F86B8", 10) + path(smooth([(a, b - 3) for a, b in trail]), None, "#FFFFFF", 4)
    turn = lerp(-16, 0, inout(seg(t, .1, .7))) - 7 * sin(pi * seg(t, .5, .84))
    blade = path("M-128 -12Q-134 4 -112 6H112Q142 4 148 -22L140 -26Q132 -14 118 -14H-120Z", "#9AA7B6") + path("M-112 6H112Q134 4 144 -10", None, "#E6ECF2", 6) + path("M-84 -12L-94 -56H-44L-54 -12ZM44 -12L30 -56H104L92 -12Z", "#7C8A9A") + "".join(line(136 + 3 * i, -4 - 7 * i, 143 + 3 * i, -1 - 7 * i, "#7C8A9A", 5) for i in range(3))
    sole = path("M-116 -94H-34L-24 -72H60L140 -74Q150 -56 134 -52H-22L-40 -52H-112Z", "#6A3F26", "#6A3F26", 5)
    boot = "M-104 -98C-116 -150 -98 -190 -106 -286Q-108 -312 -84 -314L6 -318Q22 -316 20 -298C14 -244 26 -196 62 -176C112 -158 146 -140 144 -88Q142 -74 126 -74H-20L-40 -92Z"
    shoe = path(boot, WHITE) + clip(path(boot, "#000"), path("M-120 -320H-70C-60 -250 -76 -170 -60 -90H-120Z", "#D3DCE6") + path("M-20 -74Q70 -100 146 -92V-60H-20Z", "#D3DCE6"))
    shoe += path("M10 -302C4 -240 18 -196 52 -172L84 -156", None, "#B9C5D2", 8)
    shoe += "".join(path(f"M{a} {b}L{c} {d}", None, RED, 9) for a, b, c, d in ((-26, -282, 12, -274), (-24, -254, 14, -240), (-14, -226, 24, -208), (4, -200, 44, -178), (30, -178, 66, -158)))
    shoe += path("M-6 -278C-52 -300 -58 -252 -10 -268C24 -306 60 -286 14 -268M-8 -268L-34 -226M6 -268L36 -240", None, RED, 8) + path("M-108 -292Q-60 -300 18 -304", None, "#B9C5D2", 7)
    return svg(640, 580, back_plate(body, 6, .15) + back_plate(put(blade + sole + shoe, x, y, turn, 1.12), 10, .28))


@graphic("knitted_mittens", "Rękawiczki", "objects", "loop", length=1.6, rest=.0, scale=.32, x=.25, tags="rękawiczki ciepło zimno wełna ubranie rękawice sznurek")
def knitted_mittens(t):
    # apart – together (.5) – apart
    q = (.5 - .5 * cos(2 * pi * t)) ** 2
    shape = "M-66 -92H66V20C82 -6 100 -16 114 -6C130 8 118 40 96 74C84 92 78 104 70 118C62 170 40 196 0 196S-64 168 -68 110Z"
    knit = path(shape, RED) + clip(path(shape, "#000"), path("M34 -100H130V200H-10Q50 150 34 40Z", RED_DARK, opacity=".55") + "".join(path("M-90 {0}".format(y) + "l15 -13l15 13" * 7, None, CREAM, 8) for y in (6, 112)) + flake(-2, 62, 39, CREAM, 0, 8) + "".join(circle(x, y, 5, CREAM) for y in (18, 124) for x in range(-60, 100, 30)))
    knit += rect(-76, -134, 152, 60, 16, CREAM) + "".join(line(x, -124, x, -84, "#D3BF9E", 7) for x in range(-58, 60, 23))
    body = snow = ""
    ends = []
    for side in (-1, 1):
        x = 300 + side * lerp(152, 84, q)
        turn = side * lerp(-14, 5, q)
        ends.append((x + side * -34 * sin(math.radians(turn)) , 188))
        body += put(knit, x, 326, turn, -side, 1)
    rng = random.Random(3)
    for i in range(14):
        s = (t - .5 - rng.uniform(0, .06)) % 1
        if s < .62:
            u = s / .62
            x0, vx, vy, r = 300 + rng.uniform(-26, 26), rng.uniform(-120, 120), rng.uniform(40, 150), rng.uniform(7, 13)
            snow += circle(x0 + vx * u, 300 + rng.uniform(-90, 80) - vy * u + 230 * u * u, r * (1 - seg(u, .7, 1)), SNOW)
    (ax, ay), (bx, by) = ends
    way = f"M{ax:.1f} {ay + 12:.1f}C{ax - 26:.1f} 60 {ax + .3 * (bx - ax):.1f} {64 - 20 * q:.1f} 300 {72 + 44 * q:.1f}C{bx - .3 * (bx - ax):.1f} {64 - 20 * q:.1f} {bx + 26:.1f} 60 {bx:.1f} {by + 12:.1f}"
    cord = path(way, None, "#5E0F19", 13) + path(way, None, GOLD, 7)
    return svg(600, 560, cord + body + back_plate(snow, 6, .3))


@graphic("winding_scarf", "Szalik na drutach", "objects", "loop", length=2, scale=.32, x=.25, tags="szalik druty wełna ręcznie robione ciepło robótki dziergać")
def winding_scarf(t):
    colors = (RED, RED, CREAM, FIR, CREAM)
    row, left, wide = 24, 168, 216
    def v(x, y, color, dark): return path(f"M{x - 11} {y}L{x} {y + 15}L{x + 11} {y}", None, dark, 11) + path(f"M{x - 10} {y - 2}L{x} {y + 12}L{x + 10} {y - 2}", None, color, 7)
    knit, shift = "", t * row * 5
    for i in range(-6, 17):
        color = colors[i % 5]
        y = 156 + i * row + shift
        if 126 < y < 520: knit += rect(left, y - 6, wide, row + 2, 0, mix(color, "#000000", .28)) + "".join(v(left + 12 + 24 * k, y, color, mix(color, "#000000", .28)) for k in range(9))
    long = clip(rect(left, 150, wide, 330, 0, "#000"), knit)
    # folded end of the scarf that lies on the table
    fold = rect(132, 474, 288, 44, 22, RED_DARK) + rect(132, 468, 288, 40, 20, RED) + rect(150, 502, 288, 42, 21, "#C9B793") + rect(150, 498, 288, 38, 19, CREAM)
    fold += "".join(line(x, 480, x, 496, RED_DARK, 5) for x in range(156, 400, 24)) + "".join(line(x, 509, x, 526, "#C9B793", 5) for x in range(174, 424, 24)) + "".join(line(436 + 2 * k, 506 + 8 * k, 462, 508 + 10 * k, CREAM, 6) for k in range(4))
    stitch = sin(4 * pi * t)
    needle = lambda c, tip: line(-196, 0, 176, 0, c, 15) + path("M172 -7L206 0L172 7Z", tip) + circle(-200, 0, 17, RED) + line(-190, -4, 170, -4, "#E9C99A", 4)
    needles = put(needle(WOOD, WOOD_DARK), 268, 132, 14 + 5 * stitch) + put(needle(WOOD_LIGHT, WOOD), 286, 128, 166 - 6 * stitch, 1, -1)
    loops = "".join(path(f"M{left + 12 + 24 * k - 8} 160Q{left + 12 + 24 * k - 9} 118 {left + 12 + 24 * k} 118Q{left + 12 + 24 * k + 9} 118 {left + 12 + 24 * k + 8} 160", None, RED, 8) for k in range(9))
    ball = circle(500, 470, 66, RED) + group("".join(path(d, None, RED_DARK, 7) for d in ("M446 442Q500 420 552 448", "M438 466Q500 442 562 474", "M442 494Q500 470 556 500", "M470 416Q452 470 476 526", "M500 408Q486 470 506 534", "M530 414Q522 470 536 522")), turn=360 * t, about=(500, 470)) + path("M456 440A56 56 0 0 1 490 416", None, "#EE6E78", 8)
    yarn = path(f"M446 440C420 380 {452 + 10 * stitch:.1f} 300 {438 + 8 * stitch:.1f} 220S430 150 {386 + 4 * stitch:.1f} 140", None, RED, 9)
    return svg(600, 570, long + fold + loops + needles + yarn + ball)


# MARK: Warm home

@graphic("fireplace", "Kominek", "objects", "loop", length=2, scale=.36, x=.24, y=.08, tags="kominek ogień ciepło dom wieczór palenisko")
def fireplace(t):
    body, tones = rect(70, 92, 460, 420, 0, "#5A2A20"), ("#A4503A", "#B65E45", "#944632")
    for i in range(10):
        for k in range(-1, 6):
            x = 74 + k * 92 + (46 if i % 2 else 0)
            a, b = max(74, x), min(526, x + 84)
            if b > a: body += rect(a, 98 + i * 42, b - a, 35, 4, tones[(i * 2 + k * 5) % 3])
    hole = "M150 512V300Q150 206 300 206T450 300V512Z"
    body += path(hole, "#C9BFAE", "#C9BFAE", 34) + "".join(line(a, b, c, d, "#8F8575", 6) for a, b, c, d in ((133, 420, 150, 420), (133, 340, 150, 340), (450, 420, 467, 420), (450, 340, 467, 340), (190, 232, 178, 212), (410, 232, 422, 212), (268, 208, 264, 188), (332, 208, 336, 188))) + path(hole, "#1D100C")
    fire = glow(300, 420, 210 + 8 * wave(t, 2), "#F07F2E", .75)
    for x, h, lag, n in ((222, 120, .1, 2), (382, 126, .5, 2), (262, 176, .3, 2), (344, 168, .8, 2), (300, 218, 0, 1)):
        fire += flame(x, 474, h * (1 + .1 * wave(t, n, lag)), .1 * wave(t, n, lag + .3), 0)
    fire += "".join(circle(300 + 120 * (k / 6 - .5) + 18 * wave(t, 1, k * .3), 440 - 210 * q, 7 * (1 - q) + 2, LAMP) for k in range(7) for q in [(t + k * .37) % 1])
    logs = line(206, 482, 392, 470, WOOD_DARK, 38) + line(210, 474, 390, 463, WOOD, 10) + line(212, 462, 384, 488, "#6F4426", 34) + circle(384, 488, 17, WOOD_LIGHT) + circle(384, 488, 8, WOOD) + circle(206, 483, 18, WOOD_LIGHT) + circle(206, 483, 9, WOOD)
    body += clip(path(hole, "#000"), fire + logs + rect(150, 500, 300, 14, 0, "#3A2018"))
    shelf = rect(36, 52, 528, 46, 8, WOOD) + rect(36, 52, 528, 15, 7, WOOD_LIGHT) + rect(56, 94, 488, 16, 4, WOOD_DARK)
    sprig = "".join(line(x, 52, x + 16 * k, 30 + 8 * abs(k), FIR if (x // 14) % 2 else FIR_LIGHT, 7) for x in range(150, 460, 14) for k in (-1, 1)) + "".join(circle(x, 44, 9, RED) for x in (200, 300, 400))
    return svg(600, 560, body + sprig + shelf + rect(30, 506, 540, 36, 8, "#8F8575") + rect(30, 506, 540, 12, 6, "#C9BFAE"))


@graphic("cocoa_mug", "Kubek kakao", "objects", "loop", length=2.4, scale=.26, x=.29, y=.1, tags="kakao kubek ciepło pianki gorące czekolada")
def cocoa_mug(t):
    steam = ""
    for k, x0 in enumerate((160, 230, 300)):
        q = (t + k * .37) % 1
        points = [(x0 + 15 * sin(2 * pi * (i / 16 * .9 + q + k * .4)), 190 - 70 * q - i / 16 * 96, 10 * sin(pi * clamp(i / 16 * .96 + .02)) ** .7 + .5) for i in range(17)]
        steam += path(smooth([(x - w, y) for x, y, w in points]) + "L" + smooth([(x + w, y) for x, y, w in points][::-1])[1:] + "Z", "#E8EDF2", opacity=f"{sin(pi * q) * .95:.3f}")
    cup = "M76 236H384V480Q384 556 308 556H152Q76 556 76 480Z"
    body = path("M376 300H416Q470 300 470 356V400Q470 470 376 484", None, RED_DARK, 40) + path("M376 294H416Q462 296 462 352", None, "#DD3A48", 12)
    body += path(cup, RED) + clip(path(cup, "#000"), path("M300 220H400V570H230Q320 500 300 220Z", RED_DARK) + rect(60, 340, 340, 110, 0, CREAM) + "".join(flake(x, 395, 38, RED, 0, 8) for x in (128, 230, 332)) + "".join(line(x, y, x + .1, y, RED, 11) for x in (179, 281, 383, 77) for y in (362, 395, 428)) + rect(96, 250, 18, 78, 9, "#EE6E78"))
    body += ellipse(230, 236, 154, 38, RED_DARK) + ellipse(230, 234, 154, 36, "#E5525F") + ellipse(230, 240, 134, 27, "#6B3A20") + path("M112 250Q160 270 220 268", None, "#8E5230", 7)
    for i, (x, y, turn) in enumerate(((168, 232, -14), (292, 230, 12), (232, 246, 4), (228, 216, -6))):
        y += 6 * wave(t, 1, i * .27)
        body += put(path("M-32 -16V14Q0 28 32 14V-16Z", "#E3D3C4") + ellipse(0, -16, 32, 12, "#FFFFFF"), x, y, turn + 5 * wave(t, 1, i * .27 + .2))
    return svg(500, 580, back_plate(steam, 8, .25) + body)


@graphic("snow_globe", "Kula śnieżna", "objects", "once", length=3, scale=.28, x=.28, tags="kula śnieg pamiątka magia wspomnienie śnieżna potrząsnąć")
def snow_globe(t):
    shake = 13 * sin(2 * pi * 4 * seg(t, .02, .38)) * (1 - seg(t, .28, .38))
    c = (250, 230)
    globe = circle(*c, 200, "#5C9AD0")
    inside = circle(*c, 200, "#8EC1EA") + circle(212, 190, 190, "#B4D9F5")
    inside += fir_tree(152, 350, 170) + fir_tree(358, 356, 130) + rect(206, 270, 104, 84, 0, WOOD) + "".join(line(206, y, 310, y, WOOD_DARK, 4) for y in (290, 311, 332)) + rect(222, 292, 32, 32, 3, LAMP) + rect(236, 292, 5, 32, 0, CREAM) + rect(270, 298, 28, 56, 3, WOOD_DARK) + rect(284, 206, 22, 46, 0, "#8B4A3A") + path("M258 208L334 278H182Z", SNOW, SNOW, 14)
    pile = "M30 356Q120 330 200 350T340 348T470 352V450H30Z"
    inside += path(pile, SNOW)
    rng = random.Random(12)
    for i in range(46):
        r0, a0, late, size = 175 * rng.random() ** .5, 2 * pi * rng.random(), rng.uniform(.62, .95), rng.uniform(6, 10)
        up = inout(seg(t, .04, .22))
        mid = seg(t, .1, late)
        a = a0 + 5.5 * out(mid)
        x, y = 250 + r0 * cos(a), 200 + r0 * .8 * sin(a)
        rest_x, rest_y = 250 + 150 * (2 * rng.random() - 1), 352 + 16 * rng.random()
        fall = seg(t, late - .42, late)
        x, y = lerp(rest_x, x, up), lerp(rest_y, y, up)
        x, y = lerp(x, rest_x, inout(fall)), lerp(y, rest_y, fall)
        inside += circle(x, y, size, SNOW)
    globe += clip(circle(*c, 194, "#000"), inside) + circle(*c, 194, None, "#E4F3FF", 12) + path("M104 178A154 154 0 0 1 176 96", None, "#FFFFFF", 17) + circle(204, 82, 9, WHITE)
    base = path("M116 398H384L410 500Q412 516 396 516H104Q88 516 90 500Z", WOOD) + path("M300 398H384L410 500Q412 516 396 516H330Z", WOOD_DARK) + rect(104, 382, 292, 34, 14, GOLD) + rect(120, 388, 120, 9, 4, LIGHT) + rect(74, 500, 352, 34, 12, WOOD_DARK) + star4(250, 460, 32, GOLD, .3)
    return svg(500, 560, back_plate(group(globe + base, turn=shake, about=(250, 420), x=shake * 1.2, y=-10, scale=.9), 8, .2))


# MARK: Christmas

@graphic("jingle_bells", "Dzwoneczki", "holidays", "loop", length=1.6, rest=.12, scale=.26, x=.28, y=-.1, tags="dzwonki kolęda sanie dźwięk święta janczary dzwoneczki")
def jingle_bells(t):
    def bell():
        body = circle(0, 150, 88, BRONZE) + clip(circle(0, 150, 88, "#000"), circle(-16, 134, 88, GOLD) + circle(-26, 122, 60, "#F0CC7E"))
        body += rect(-88, 140, 176, 18, 0, BRONZE) + rect(-88, 140, 176, 7, 0, "#7E5423") + path("M0 178V228M-34 190Q0 206 34 190", None, "#4A2D12", 13) + circle(0, 180, 14, "#4A2D12") + circle(-34, 188, 11, "#4A2D12") + circle(34, 188, 11, "#4A2D12")
        return body + ellipse(-40, 106, 13, 22, "#FFF3CF", transform="rotate(35 -40 106)") + rect(-15, 44, 30, 26, 6, BRONZE)
    a, b = 15 * wave(t), 15 * wave(t, 1, .42)
    ribbon = lambda turn: line(0, 0, 0, 56, RED_DARK, 15)
    body = put(ribbon(0) + bell(), 286, 146, -26 + a) + put(ribbon(0) + bell(), 214, 146, 26 + b)
    leaves = ""
    for turn, color in ((-152, FIR), (-28, FIR), (-118, FIR_LIGHT), (-62, FIR_LIGHT)):
        leaves += put(path("M0 0Q14 -30 38 -22Q50 -44 74 -28Q92 -40 122 0Q92 40 74 28Q50 44 38 22Q14 30 0 0Z", color) + line(12, 0, 96, 0, "#CFE3C4", 5), 250, 128, turn)
    rings = ""
    for side, hit in ((-1, .18), (1, .68)):
        q = ((t - hit) % 1) / .4
        if q < 1: rings += "".join(path(f"M{250 + side * (206 + 24 * k + 14 * q):.1f} {262 - 18 * k:.1f}Q{250 + side * (222 + 30 * k + 16 * q):.1f} 290 {250 + side * (206 + 24 * k + 14 * q):.1f} {318 + 18 * k:.1f}", None, GOLD, 10, opacity=f"{(1 - q) * min(1, q * 7):.3f}") for k in (0,))
    return svg(560, 440, group(rings + body + leaves + bow(250, 130, 118, RED, RED_DARK), x=30))


@graphic("lit_christmas_tree", "Choinka ze światełkami", "holidays", "once", length=2.4, ways=("Zapala się", "Gaśnie"), scale=.34, x=.27, y=.02, tags="choinka lampki ubieranie święta drzewko bożonarodzeniowe")
def lit_christmas_tree(t):
    def tier(y0, y1, w, color, light):
        n = 6
        d = f"M250 {y0}Q{250 + w * .3:.0f} {lerp(y0, y1, .62):.0f} {250 + w} {y1}"
        for i in range(n): d += f"Q{250 + w - (i + .5) * 2 * w / n:.1f} {y1 + 40 - 10 * abs(i - 2.5):.1f} {250 + w - (i + 1) * 2 * w / n:.1f} {y1 + (14 if i < n - 1 else 0)}"
        d += f"Q{250 - w * .3:.0f} {lerp(y0, y1, .62):.0f} 250 {y0}Z"
        return path(d, color, color, 8) + clip(path(d, "#000"), path(f"M250 {y0}Q{250 - w * .3:.0f} {lerp(y0, y1, .62):.0f} {250 - w} {y1}L{250 - w * .4:.0f} {y1 + 40}Q{250 - w * .1:.0f} {lerp(y0, y1, .5):.0f} 250 {y0}Z", light))
    body = rect(224, 540, 52, 52, 4, WOOD_DARK) + path("M176 576H324L306 636H194Z", RED) + path("M270 576H324L306 636H262Z", RED_DARK) + rect(168, 566, 164, 22, 8, GOLD)
    for y0, y1, w, a, b in ((330, 528, 206, "#174A30", FIR), (212, 402, 166, FIR, FIR_LIGHT), (100, 282, 120, "#266B47", "#3C9163")): body += tier(y0, y1, w, a, b)
    for a, b, c, d, e, f in ((62, 506, 250, 584, 438, 506), (100, 384, 250, 452, 400, 384), (146, 268, 250, 322, 354, 268)): body += path(f"M{a} {b}Q{c} {d} {e} {f}", None, GOLD, 8)
    for x, y, color, dark in ((150, 474, RED, RED_DARK), (330, 482, "#3D78B8", "#234E80"), (244, 500, GOLD, BRONZE), (190, 350, "#3D78B8", "#234E80"), (306, 354, RED, RED_DARK), (250, 252, RED, RED_DARK), (380, 456, GOLD, BRONZE)):
        body += circle(x, y, 19, dark) + circle(x - 3, y - 3, 15.5, color) + circle(x - 8, y - 8, 4.5, WHITE)
    lamps = [(92, 524), (142, 539), (196, 550), (304, 550), (358, 539), (408, 524), (128, 400), (178, 413), (250, 420), (322, 413), (372, 400), (172, 284), (222, 295), (278, 295), (328, 284), (250, 180), (222, 222), (282, 216)]
    for i, (x, y) in enumerate(lamps):
        on = seg(t, .06 + i * .038, .12 + i * .038)
        color = (LAMP, "#FF6B5E", "#7CC4FF", "#8BE08A")[i % 4]
        body += (glow(x, y, 38, color, .85 * on) if on else "") + circle(x, y, 11, mix("#4A5B50", color, on)) + (circle(x - 3, y - 3, 4.5, WHITE) if on > .5 else "")
    on = seg(t, .78, .9)
    star = lambda r: poly([(250 + (r if i % 2 == 0 else r * .45) * sin(pi * i / 5), 84 - (r if i % 2 == 0 else r * .45) * cos(pi * i / 5)) for i in range(10)], mix("#8C7440", "#FFD45E", on), mix("#8C7440", "#FFD45E", on), 8)
    return svg(500, 660, body + (glow(250, 84, 80, LAMP, .95 * on) if on else "") + star(44 * (1 + .14 * sin(pi * on))))


@graphic("gift_unwrapping", "Rozpakowany prezent", "holidays", "once", length=2.2, ways=("Otwiera się", "Zamyka się"), scale=.28, x=.28, y=.04, tags="prezent niespodzianka otworzyć rozpakować pudełko upominek")
def gift_unwrapping(t):
    untie, lift, burst = inout(seg(t, .06, .34)), back(seg(t, .3, .66), 1.4) if t > .3 else 0, out(seg(t, .4, .8))
    body = ""
    if burst > 0:
        body += glow(270, 330, 210, LAMP, .9 * burst)
        for a in (-52, -30, -10, 10, 30, 52): body += put(path(f"M-9 0L{-26 * burst:.1f} {-250 * burst:.1f}H{26 * burst:.1f}L9 0Z", LAMP, opacity=".38"), 270, 366, a)
    curls, colors = "", (GOLD, "#3D78B8", WHITE, FIR_LIGHT, "#FF8A7E", GOLD, FIR_LIGHT, "#3D78B8")
    for i, (dx, high) in enumerate(((-176, 190), (-118, 262), (-66, 210), (-20, 290), (34, 226), (82, 276), (134, 214), (184, 176))):
        q = out(seg(t, .4 + .012 * (i % 4), .86))
        if q <= 0: continue
        x, y = 270 + dx * q, 372 - high * q
        shape = [(x + 15 * sin(u * .8 + i), y + 7 * u - 10) for u in range(12)]
        curls += group(path(smooth(shape), None, colors[i], 14), turn=(i * 47) % 80 - 40 + 100 * (1 - q), about=(x, y + 20), scale=.4 + .6 * q)
    box = rect(110, 360, 320, 220, 10, RED) + rect(330, 360, 100, 220, 10, RED_DARK) + rect(110, 360, 320, 22, 0, "#5E0F19") + rect(244, 360, 52, 220, 0, GOLD) + rect(280, 360, 16, 220, 0, BRONZE)
    lid = rect(90, 296, 360, 72, 12, "#DD3A48") + rect(340, 296, 110, 72, 12, RED) + rect(90, 354, 360, 14, 6, RED_DARK) + rect(244, 296, 52, 72, 0, "#F0CC7E")
    # the bow: loops slip through the knot and the ends hang over the lid
    s = 1 - untie
    if s > .02:
        for k in (-1, 1): lid += path(f"M270 292C{270 + k * 44 * s:.1f} {292 - 90 * s:.1f} {270 + k * 150 * s:.1f} {292 - 104 * s:.1f} {270 + k * 146 * s:.1f} {292 - 26 * s:.1f}C{270 + k * 140 * s:.1f} {292 + 14 * s:.1f} {270 + k * 60 * s:.1f} {292 + 8 * s:.1f} 270 292Z", GOLD) + path(f"M{270 + k * 24 * s:.1f} {292 - 8 * s:.1f}C{270 + k * 60 * s:.1f} {292 - 54 * s:.1f} {270 + k * 112 * s:.1f} {292 - 62 * s:.1f} {270 + k * 112 * s:.1f} {292 - 26 * s:.1f}C{270 + k * 108 * s:.1f} {292 - 4 * s:.1f} {270 + k * 54 * s:.1f} {292 - 4 * s:.1f} {270 + k * 24 * s:.1f} {292 - 8 * s:.1f}Z", BRONZE)
    for k in (-1, 1):
        far, drop = 60 + 104 * untie, 34 + 34 * untie
        lid += path(f"M270 290Q{270 + k * far * .6:.1f} {276 - 8 * untie:.1f} {270 + k * far:.1f} {292 + 4 * untie:.1f}T{270 + k * (far + 26):.1f} {296 + drop:.1f}", None, "#D9A441" if k < 0 else BRONZE, 21)
    lid += rect(250, 272, 40, 34, 10, GOLD)
    side = seg(lift, 0, 1) if lift < 1 else lift
    body += curls + box + group(lid, x=70 * side, y=-128 * side, turn=20 * side, about=(270, 330))
    return svg(560, 610, body)


@graphic("gift_wrapping", "Pakowanie prezentu", "holidays", "once", length=2.8, ways=("Pakuje się", "Rozwija się"), scale=.4, x=.18, y=.1, tags="pakowanie papier wstążka prezent przygotowania nożyczki")
def gift_wrapping(t):
    l, r, u, d = (inout(seg(t, a, a + .16)) for a in (.06, .2, .34, .46))
    ribbon, tied = seg(t, .62, .8), back(seg(t, .78, .94), 1.7)
    x0, y0, x1, y1 = 170, 140, 530, 380
    def dots(a, b, c, e): return "".join(star4(x, y, 15, GOLD, .3) if (i + k) % 2 else circle(x, y, 7, CREAM) for i, x in enumerate(range(24, 700, 44)) for k, y in enumerate(range(20, 520, 44)) if a - 20 < x < c + 20 and b - 20 < y < e + 20)
    def sheet(a, b, c, e): return clip(rect(a, b, c - a, e - b, 0, "#000"), rect(a, b, c - a, e - b, 0, FIR) + dots(a, b, c, e))
    def flap(q, area, axis, about):
        """Outside of the paper lies below; a folded part shows the pattern, a part on its way the plain inside."""
        k = cos(pi * q)
        if abs(k) < .02: return ""
        face = rect(area[0], area[1], area[2] - area[0], area[3] - area[1], 0, mix("#E9DFC8", "#BFB294", 1 - k)) if k > 0 else sheet(*area) + rect(area[0], area[1], area[2] - area[0], area[3] - area[1], 0, "#000", opacity=f"{.05 + .25 * (1 + k):.3f}") + rect(area[0], area[1], area[2] - area[0], area[3] - area[1], 0, None, "#174A30", 4)
        return group(face, about=about, stretch=(k, 1) if axis == "x" else (1, k))
    flat = rect(x0, y0, x1 - x0, y1 - y0, 0, "#E9DFC8")
    box = rect(x0 + 6, y0 + 6, x1 - x0 - 12, y1 - y0 - 12, 6, "#B98A58") + rect(x0 + 6, y0 + 6, x1 - x0 - 12, 14, 6, "#D3A673") + rect(324, y0 + 6, 52, y1 - y0 - 12, 0, "#DDBB8D")
    left = flap(l, (30, y0, x0, y1), "x", (x0, 0))
    right = flap(r, (x1, y0, 670, y1), "x", (x1, 0))
    top = flap(u, (x0, 14, x1, y0), "y", (0, y0))
    low = flap(d, (x0, y1, x1, 506), "y", (0, y1))
    under = "".join(f for f, q in ((left, l), (right, r), (top, u), (low, d)) if q < .5)
    over = "".join(f for f, q in ((left, l), (right, r), (top, u), (low, d)) if q >= .5)
    body = under + flat + box + over
    bands = drawn("M350 140V380", ribbon * 1.0, RED, 32).replace('stroke-linecap="round"', 'stroke-linecap="butt"', 1) if ribbon > 0 else ""
    bands += drawn("M170 262H530", seg(ribbon, .3, 1), RED, 32).replace('stroke-linecap="round"', 'stroke-linecap="butt"', 1) if ribbon > .3 else ""
    knot = put(bow(0, 0, 104, "#DD3A48", RED_DARK), 350, 256, 0, max(0, tied)) if t > .78 else ""
    snip = 13 * abs(sin(4 * pi * seg(t, .5, .66)))
    def half(k): return put(path("M-6 0L-3 -118Q6 -122 9 -112L10 0Z", "#C7CFDA") + path("M4 0L-8 62", None, "#2E5E96", 15) + ellipse(-20, 92, 24, 33, None, "#2E5E96", 14), 0, 0, k * (14 + snip), k, 1)
    scissors = put(half(1) + half(-1) + circle(0, 4, 8, "#5B6B84"), 704, 392, -18, .8)
    return svg(800, 520, shade(body, 8, 7, .3) + bands + knot + back_plate(scissors, 8, .25))


def needles(cx, cy, rx, ry, seed, count=150, long=52, depth=20) -> str:
    """Ring of fir twigs around an ellipse, dark ones first."""
    rng, body = random.Random(seed), ""
    for tone in ("#123B27", FIR, FIR_LIGHT, "#4FA070"):
        d = ""
        for i in range(count // 4 if tone == "#4FA070" else count // 2):
            a = 2 * pi * (i + rng.random()) / (count // 4 if tone == "#4FA070" else count // 2)
            off = rng.uniform(-depth, depth)
            x, y = cx + (rx + off) * cos(a), cy + (ry + off * ry / rx) * sin(a)
            b = a + pi / 2 + rng.choice((-1, 1)) * rng.uniform(.35, .9)
            size = long * rng.uniform(.7, 1.1)
            d += f"M{x - size / 2 * cos(b):.1f} {y - size / 2 * sin(b) * (.55 + .45 * ry / rx):.1f}L{x + size / 2 * cos(b):.1f} {y + size / 2 * sin(b) * (.55 + .45 * ry / rx):.1f}"
        body += path(d, None, tone, 11 if tone != "#4FA070" else 8)
    return body


@graphic("door_wreath", "Wieniec na drzwi", "holidays", scale=.34, tags="wieniec ozdoba ramka drzwi święta stroik")
def door_wreath(t):
    body = needles(300, 290, 208, 208, 5, 220, 62, 30)
    for a in (-150, -112, -68, -30, 4, 176, 40, 140):
        x, y = 300 + 208 * cos(math.radians(a)), 290 + 208 * sin(math.radians(a))
        body += "".join(circle(x + dx, y + dy, 13, RED_DARK) + circle(x + dx - 2, y + dy - 2, 10.5, RED) + circle(x + dx - 5, y + dy - 5, 3.5, "#FFB3B8") for dx, dy in ((-12, 6), (13, 8), (1, -13)))
    for a in (-132, -90, -48, 22, 158):
        x, y = 300 + 200 * cos(math.radians(a)), 290 + 200 * sin(math.radians(a))
        cone = path("M0 -30C22 -22 24 10 0 30C-24 10 -22 -22 0 -30Z", WOOD) + path("M-15 -10L0 -2L15 -10M-17 4L0 12L17 4M-9 -20L0 -15L9 -20", None, WOOD_DARK, 6)
        body += put(cone, x, y, a + 60)
    return svg(600, 620, body + bow(300, 496, 112, RED, RED_DARK))


@graphic("advent_wreath", "Wieniec adwentowy", "holidays", "once", length=2.4, ways=("Zapalają się", "Gasną"), scale=.32, x=.2, y=.12, tags="adwent cztery świece niedziela oczekiwanie wieniec świeca")
def advent_wreath(t):
    spots = ((306, 306, 0), (112, 376, 1), (500, 376, 2), (306, 442, 3))
    light, candles = "", ["", ""]
    for x, y, i in spots:
        on = seg(t, .06 + .21 * i, .18 + .21 * i)
        waver = .1 * sin(2 * pi * (3 * t + .3 * i)) * (1 - seg(t, .88, .98))
        color, dark = "#7B4C8F", "#553066"
        if i == 2: color, dark = "#D98AA3", "#B0627D"
        c = rect(x - 29, y - 150, 58, 160, 5, color) + rect(x + 9, y - 150, 20, 160, 5, dark) + ellipse(x, y - 150, 29, 9, mix(color, "#FFE3C4", .35 + .4 * on)) + line(x, y - 152, x, y - 168, "#2B211B", 6)
        c += flame(x, y - 162, 76 * back(on, 1.4), waver, .55 * on)
        candles[0 if i == 0 else 1] += c
    ring = needles(306, 380, 226, 82, 8, 200, 58, 24)
    berries = "".join(circle(306 + 226 * cos(a), 380 + 84 * sin(a), 12, RED_DARK) + circle(304 + 226 * cos(a), 378 + 84 * sin(a), 9.5, RED) for a in (.35, .55, 1.15, 1.95, 2.55, 2.8, 3.6, 5.8))
    back_ring = clip(rect(0, 0, 620, 372, 0, "#000"), ring)
    front_ring = clip(rect(0, 372, 620, 200, 0, "#000"), ring)
    left_right = candles[1]
    return svg(612, 540, back_ring + candles[0] + left_right + front_ring + berries + bow(306, 470, 54, RED, RED_DARK))


@graphic("advent_calendar", "Kalendarz adwentowy", "holidays", "once", length=2.4, ways=("Otwiera okienka", "Zamyka okienka"), scale=.32, x=.26, y=.02, tags="adwent okienka odliczanie grudzień kalendarz")
def advent_calendar(t):
    body = path("M50 236L300 60L550 236V586Q550 606 530 606H70Q50 606 50 586Z", RED) + path("M300 60L550 236V270L300 98L50 270V236Z", RED_DARK) + rect(410, 78, 54, 100, 4, RED_DARK)
    snow = "M300 26C326 26 338 40 352 52L560 200Q588 224 566 246Q546 260 526 240Q500 250 482 222Q456 224 442 194Q416 192 404 166Q380 162 366 136Q340 128 326 108Q312 92 300 92Q284 92 270 110Q256 134 232 138Q218 166 194 168Q180 198 154 198Q136 228 110 224Q92 252 70 242Q50 256 32 240Q16 220 40 200L248 52Q264 28 300 26Z"
    body += rect(402, 62, 70, 26, 12, SNOW) + circle(300, 178, 44, RED_DARK) + circle(300, 178, 37, NAVY) + star4(300, 178, 32, GOLD, .28)
    numbers = (7, 19, 3, 12, 22, 15, 1, 10, 24, 5, 17, 8, 21, 14, 2, 11, 6, 18, 13, 4, 20, 9, 23, 16)
    tones = (CREAM, FIR, GOLD, "#2E5E96")
    opened = {8: 2, 13: 1, 16: 0}
    doors = ""
    for i, n in enumerate(numbers):
        x, y = 74 + i % 6 * 77, 268 + i // 6 * 82
        color = tones[(i * 3 + i // 6) % 4]
        ink = NAVY if color in (CREAM, GOLD) else CREAM
        face = rect(x, y, 67, 72, 6, color) + label(x + 33.5, y + 48, n, 34, ink)
        if i not in opened:
            body += rect(x, y + 4, 67, 72, 6, "#6E0F19") + face
            continue
        k = opened[i]
        q = inout(seg(t, .08 + .26 * k, .32 + .26 * k))
        scene = rect(x, y, 67, 72, 6, "#12203E") + glow(x + 33, y + 36, 44, LAMP, .7 * q)
        if k == 0: scene += star4(x + 33.5, y + 36, 30, "#FFD45E", .3)
        elif k == 1: scene += fir_tree(x + 33.5, y + 68, 62)
        else: scene += circle(x + 33.5, y + 42, 21, RED) + circle(x + 27, y + 35, 6, "#FF9AA2") + rect(x + 28, y + 15, 11, 9, 2, GOLD) + line(x + 33.5, y + 4, x + 33.5, y + 14, GOLD, 4)
        body += clip(rect(x, y, 67, 72, 6, "#000"), scene)
        w = cos(2.5 * q)
        if w > .03: doors += group(face, about=(x, 0), stretch=(w, 1))
        elif w < -.03: doors += path(f"M{x} {y}L{x + 67 * w:.1f} {y - 7}V{y + 79}L{x} {y + 72}Z", "#D9CBB0", "#D9CBB0", 4)
    return svg(600, 630, back_plate(body + doors + path(snow, SNOW_SHADE) + clip(path(snow, "#000"), group(path(snow, SNOW), x=-3, y=-10)), 8, .2))


# MARK: Bethlehem

@graphic("nativity_scene", "Szopka", "holidays", "once", length=2.6, ways=("Rozjaśnia się", "Przygasa"), scale=.42, x=.16, y=.08, animation=FADE, tags="szopka betlejem narodzenie stajenka jezus maryja józef")
def nativity_scene(t):
    star, warm = out(seg(t, .04, .36)), inout(seg(t, .3, .9))
    inside = path("M130 560V290L350 172L570 290V560Z", mix("#1B2238", "#4A2F22", warm)) + clip(path("M130 560V290L350 172L570 290V560Z", "#000"), glow(350, 446, 270, "#FFC65A", .95 * warm))
    inside += "".join(line(x, 220 + abs(x - 350) * .5, x, 540, "#000", 5, opacity=".16") for x in (190, 250, 310, 390, 450, 510))
    dim = lambda c: mix(mix(c, "#141B30", .45), c, warm)
    straw, straw_dark = dim("#E2B550"), dim("#B98A2F")
    # Joseph stands with a staff
    joseph = line(560 - 24, 300, 560 - 24, 540, dim(WOOD), 11)
    joseph += path("M438 540C434 460 436 390 458 350Q486 326 514 350C534 392 538 460 536 540Z", dim("#7C5A3A")) + path("M438 540C434 460 436 390 458 350Q470 340 482 340C468 400 470 470 474 540Z", dim("#A67C4E"))
    joseph += circle(484, 312, 32, dim(SKIN)) + path("M456 318Q458 356 484 362Q508 356 512 318Q500 338 484 336T456 318Z", dim("#5A3A22")) + path("M450 326C440 262 528 262 518 326Q512 294 484 294T450 326Z", dim("#D9C7A0")) + rect(454, 286, 60, 9, 4, dim("#7C5A3A"))
    joseph += path("M512 372Q540 396 536 420", None, dim("#A67C4E"), 27) + circle(536, 424, 14, dim(SKIN)) + path("M470 384Q452 410 446 424", None, dim("#A67C4E"), 24) + circle(443, 428, 12, dim(SKIN))
    # Mary kneels, head bowed to the child
    mary = path("M152 540C150 484 170 424 196 388Q226 372 248 396C262 430 268 470 292 500Q304 524 296 540Z", dim("#3E74B0")) + path("M152 540C150 484 170 424 196 388Q210 380 222 382C200 430 196 490 204 540Z", dim("#2B5688"))
    mary += path("M222 416Q250 444 280 440", None, dim("#C94B5B"), 24) + circle(286, 438, 13, dim(SKIN)) + circle(234, 356, 31, dim(SKIN)) + path("M264 340C250 306 196 306 192 360C186 400 184 420 176 446Q206 440 214 410Q212 370 222 348Q240 336 264 340Z", dim("#EAF1F8")) + path("M192 360C186 400 184 420 176 446Q196 442 206 428Q196 390 204 340Q194 346 192 360Z", dim("#BFD0E2"))
    # manger with the child
    crib = glow(350, 440, 120, LIGHT, .9 * warm) + circle(328, 432, 34, None, dim("#FFD45E"), 7, opacity=f"{warm:.3f}")
    crib += "".join(line(x, 470, x + d, 452 - h, straw if i % 2 else straw_dark, 8) for i, (x, d, h) in enumerate(((296, -14, 4), (310, -8, 10), (330, -4, 8), (350, 4, 10), (372, 6, 8), (390, 10, 12), (404, 16, 4))))
    crib += path("M318 462Q330 436 364 438Q398 442 402 464Z", dim(WHITE)) + path("M344 440L356 464M370 440L382 464", None, dim("#C9D6E4"), 6) + circle(328, 442, 19, dim(SKIN))
    crib += path("M288 462H412L396 502H304Z", dim(WOOD_LIGHT)) + path("M290 474H408", None, dim(WOOD_DARK), 5) + line(312, 500, 388, 544, dim(WOOD), 12) + line(388, 500, 312, 544, dim(WOOD), 12)
    hay = path("M120 544Q350 520 580 544Q596 566 560 570H140Q104 566 120 544Z", straw_dark) + "".join(line(140 + i * 26, 554 + 6 * (i % 2), 158 + i * 26, 546 + 8 * (i % 3), straw, 6) for i in range(16))
    posts = rect(112, 278, 28, 280, 4, WOOD) + rect(560, 278, 28, 280, 4, WOOD_DARK) + line(140, 372, 196, 304, WOOD_DARK, 14) + line(560, 372, 504, 304, WOOD_DARK, 14)
    roof = path("M350 132L642 290L622 326L350 178L78 326L58 290Z", WOOD) + "".join(line(350 + s * k * 52, 146 + k * 28.2, 350 + s * k * 50 - s * 6, 182 + k * 27, WOOD_DARK, 5) for s in (-1, 1) for k in range(1, 6)) + path("M350 132L642 290L636 302L350 148L64 302L58 290Z", SNOW)
    light = glow(350, 84, 82 * star, "#FFD45E", .95 * star)
    shine = star4(350, 84, 40 + 34 * star, mix("#8E7A45", "#FFD45E", star), .14) + put(star4(0, 0, 28 + 16 * star, mix("#8E7A45", LIGHT, star), .2), 350, 84, 45)
    return svg(700, 590, light + inside + mary + joseph + crib + hay + posts + roof + shine)


@graphic("guiding_comet", "Gwiazda betlejemska", "holidays", "once", length=2.4, scale=.5, y=-.2, animation=FADE, tags="gwiazda betlejem kometa znak pierwsza gwiazdka spadająca")
def guiding_comet(t):
    q = out(seg(t, 0, .74))
    def way(u): return lerp(140, 590, u), 366 - 214 * sin(pi * .56 * u)
    x, y = way(q)
    body = ""
    span = .92 * q
    for k, (wide, color, power) in enumerate(((44, GOLD, .6), (34, LAMP, .85), (15, LIGHT, 1))):
        for side in ((-1, 0, 1) if k == 0 else (0,)):
            left, right = [], []
            for i in range(25):
                u = i / 24
                a, b = way(q - span * u * (1 - .12 * k) * (1 - .18 * abs(side)))
                spread = side * 54 * u ** 1.2
                w = wide * (1 - u) ** .8 * (.75 if side else 1) * (1 + .16 * sin(9 * u - 12 * pi * t))
                nx, ny = .42, .9
                left.append((a + nx * (spread - w), b + ny * (spread - w)))
                right.append((a + nx * (spread + w), b + ny * (spread + w)))
            body += path(smooth(left) + "L" + smooth(right[::-1])[1:] + "Z", color, opacity=f"{power}") if span > .02 else ""
    rng = random.Random(4)
    for i in range(16):
        u, off, phase = rng.uniform(.14, 1), rng.uniform(-1, 1), rng.random()
        a, b = way(q - span * u)
        body += star4(a + 30 * off, b + 78 * off * u, (8 + 13 * abs(sin(pi * (3 * t + phase)))) * min(1, q * 3), LIGHT if i % 2 else LAMP, .24)
    burst = 1 + .16 * sin(pi * seg(t, .68, .92))
    head = put(star4(0, 0, 66 * burst, GOLD, .2), x, y, 45) + star4(x, y, 112 * burst, LAMP, .13) + put(star4(0, 0, 36, LIGHT, .3), x, y, 45) + star4(x, y, 66, "#FFFFFF", .2)
    return svg(740, 500, glow(x, y, 142, LAMP, .8) + back_plate(body, 6, .16) + head)


def crown(x, y, s) -> str:
    return path(f"M{x - 30 * s:.1f} {y}L{x - 36 * s:.1f} {y - 38 * s:.1f}L{x - 16 * s:.1f} {y - 20 * s:.1f}L{x} {y - 48 * s:.1f}L{x + 16 * s:.1f} {y - 20 * s:.1f}L{x + 36 * s:.1f} {y - 38 * s:.1f}L{x + 30 * s:.1f} {y}Z", "#F2C14A", "#F2C14A", 6 * s) + rect(x - 31 * s, y - 9 * s, 62 * s, 11 * s, 3, BRONZE) + circle(x, y - 48 * s, 6 * s, RED) + circle(x - 36 * s, y - 38 * s, 5 * s, RED) + circle(x + 36 * s, y - 38 * s, 5 * s, RED)


@graphic("three_kings", "Trzej królowie", "holidays", "loop", length=2, scale=.62, y=.14, tags="trzej królowie orszak dary mędrcy styczeń wielbłąd kacper melchior baltazar")
def three_kings(t):
    ground = 440
    def shoe(x, y, tilt, color): return put(path("M-14 -16H10Q18 -4 34 -2Q42 6 34 8H-14Z", color), x, y, tilt)
    def king(x, phase, robe, robe_dark, cape, skin, beard, gift):
        step = sin(2 * pi * (t + phase))
        bob = -4 * abs(step)
        body = ""
        for k in (.5, 0):
            fx, fy, tilt = walk(t + phase + k, 0, -8, 30, 16)
            body += shoe(fx, fy, tilt, "#4A2D1A" if k else "#6B4325")
        body += path(f"M-20 {-206 + bob:.1f}C-70 -170 -78 -90 {-88 - 6 * step:.1f} -22Q-60 -10 -36 -20L10 {-190 + bob:.1f}Z", cape)
        hem = 7 * step
        body += path(f"M-28 {-198 + bob:.1f}Q0 {-214 + bob:.1f} 26 {-196 + bob:.1f}C42 -140 46 -80 {52 + hem:.1f} -20Q0 -8 {-46 + hem:.1f} -20C-44 -90 -40 -150 -28 {-198 + bob:.1f}Z", robe)
        body += path(f"M-28 {-198 + bob:.1f}Q-16 {-206 + bob:.1f} -4 {-206 + bob:.1f}C-22 -140 -24 -70 {-18 + hem:.1f} -14Q-34 -14 {-46 + hem:.1f} -20C-44 -90 -40 -150 -28 {-198 + bob:.1f}Z", robe_dark) + path(f"M{-46 + hem:.1f} -27Q0 -15 {52 + hem:.1f} -27", None, "#F2C14A", 9) + path("M-37 -112Q0 -102 43 -112", None, "#F2C14A", 10)
        head = circle(4, -232, 29, skin) + (path("M-16 -228C-14 -186 10 -176 24 -186Q36 -200 33 -226Q22 -212 8 -216Q-4 -218 -6 -234Z", beard) if beard else "") + path("M-26 -234Q-28 -262 4 -262Q34 -262 32 -246Q8 -256 -4 -236L-10 -206H-24Z", beard or "#1E1712") + crown(4, -254, .82)
        body += put(head, 0, bob)
        body += path(f"M2 {-178 + bob:.1f}Q22 {-138 + bob:.1f} 62 {-138 + bob:.1f}", None, robe_dark, 27) + put(gift, 82, -146 + bob) + circle(68, -134 + bob, 12, skin)
        return put(body, x, ground)
    chest = rect(-24, -14, 48, 30, 4, "#F2C14A") + path("M-24 -14Q-22 -34 0 -34T24 -14Z", BRONZE) + rect(-6, -18, 12, 14, 3, RED)
    jar = path("M-14 -28H14L10 -18Q30 -8 24 8Q18 20 0 20T-24 8Q-30 -8 -10 -18Z", "#5BA7B0") + rect(-16, -36, 32, 11, 5, GOLD) + path("M-24 2Q0 10 25 2", None, GOLD, 6)
    cup = path("M-22 -30H22Q22 0 5 4V12H16V20H-16V12H-5V4Q-22 0 -22 -30Z", "#E8EDF2") + rect(-24, -36, 48, 11, 5, GOLD)
    # camel
    hump, dark, light = "#C99A5E", "#9C7040", "#DDB57C"
    bob = -5 * abs(sin(2 * pi * t))
    camel = ""
    for x, phase, tone in ((92, .75, dark), (206, .25, dark), (76, .5, hump), (190, 0, hump)):
        fx, fy, tilt = walk(t + phase, x + 6, ground - 10, 30, 18)
        kx, ky = joint(x, 322 + bob, fx, fy, 60, 58, 1 if x < 150 else -1)
        camel += path(f"M{x} {318 + bob:.1f}L{kx:.1f} {ky:.1f}L{fx:.1f} {fy:.1f}", None, tone, 20) + put(ellipse(4, 4, 18, 9, dark), fx, fy, tilt)
    trunk = path("M54 258Q30 280 34 322", None, dark, 9) + path("M52 270C58 226 92 226 110 196C126 170 156 172 168 200C178 226 204 232 218 258C234 276 246 270 250 236C254 200 262 176 284 170L304 192C286 204 284 240 278 280C268 326 230 336 200 332C150 340 96 338 70 326Q46 306 52 270Z", hump) + path("M70 326Q46 306 52 270C80 312 160 316 230 296Q262 286 280 262C276 318 236 336 200 332C150 340 96 338 70 326Z", dark)
    trunk += path("M272 176C272 148 296 142 312 152L346 164Q356 176 344 186Q316 196 298 194Q276 194 272 176Z", light) + path("M280 154Q272 138 278 128Q292 136 292 150Z", dark) + circle(306, 163, 4.5, "#2B1C10") + path("M288 158L310 194M276 184L262 214", None, RED, 6)
    trunk += path("M96 214Q138 158 184 214L200 290Q140 306 82 290Z", RED) + path("M85 280Q140 296 197 280", None, "#F2C14A", 9) + path("M94 228Q138 178 187 228", None, "#F2C14A", 7) + "".join(line(x, 298, x, 314, "#F2C14A", 7) for x in (92, 116, 140, 164, 188))
    camel += put(trunk, 0, bob)
    return svg(800, 400, group(camel + king(438, .1, "#2F6B4A", "#1D4A32", "#8E1420", "#6B432C", "", jar) + king(624, .4, "#6A3F86", "#4A2A62", "#C98A2E", "#E3B08C", "#8A8F98", cup) + king(810, .7, "#B8303E", "#861C28", "#274B7F", "#D6A077", "#4A2D1A", chest), x=2, y=8, scale=.84))


@graphic("christmas_wafer", "Łamanie opłatka", "holidays", "once", length=1.8, ways=("Łamie się", "Składa się"), scale=.36, x=.18, y=.1, tags="opłatek wigilia życzenia dzielić przebaczenie dłonie")
def christmas_wafer(t):
    p = inout(seg(t, .2, .72))
    tug = sin(pi * seg(t, .04, .22)) * (1 if t < .22 else 0)
    crack = [(346, 60), (362, 98), (336, 132), (360, 170), (342, 206), (364, 244), (344, 282), (354, 330)]
    paper = rect(196, 78, 308, 236, 8, "#FFFDF7") + rect(196, 78, 308, 236, 8, None, "#E3D6BC", 5) + rect(214, 96, 272, 200, 4, None, "#D8C9A8", 5)
    paper += put(star4(0, 0, 40, "#D8C9A8", .2) + put(star4(0, 0, 24, "#EADFC6", .3), 0, 0, 45), 350, 146) + path("M256 266Q350 214 444 266", None, "#D8C9A8", 6) + path("M302 246L326 270H374L398 246", None, "#D8C9A8", 6) + "".join(path(f"M{x} {y}l12 -14l12 14", None, "#D8C9A8", 5) for x, y in ((232, 132), (232, 158), (444, 132), (444, 158)))
    def side(k):
        far = 0 if k < 0 else 700
        area = path("M" + "L".join(f"{a} {b}" for a, b in ((far, 0), *((x, y) for x, y in crack), (far, 420))) + "Z", "#000")
        part = clip(area, paper)
        if p > 0: part += clip(rect(196, 78, 308, 236, 8, "#000"), path("M" + "L".join(f"{a} {b}" for a, b in crack), None, "#CDBD99", 5))
        skin, dark = (SKIN, SKIN_DARK) if k < 0 else ("#D9A27C", "#B47A55")
        nail = "#F6D8C4"
        behind = "".join(line(118, 214 + i * 33, 236 - 9 * abs(i - 1), 196 + i * 32, dark, 31) for i in range(4))
        front = path("M-60 262L92 176Q128 160 150 182L166 300Q150 336 104 344L-20 420Z", skin) + path("M96 194C130 160 176 148 226 156Q250 162 246 180Q240 196 216 194Q180 196 156 226Q138 252 120 262Z", skin) + path("M150 236Q176 200 216 194Q240 196 246 180", None, dark, 7) + path("M224 162Q240 164 239 175Q234 182 222 180Q214 170 224 162Z", nail)
        cuff = path("M-70 232L44 188L96 330L-10 430Z", NAVY if k < 0 else RED) + path("M40 180L70 170L122 318L92 334Z", CREAM)
        hand = lambda body: body if k < 0 else f'<g transform="translate(700 0) scale(-1 1)">{body}</g>'
        return group(hand(behind) + part + hand(front + cuff), x=k * (52 * p - 5 * tug), y=6 * p, turn=k * 9 * p, about=(350 + k * 240, 330))
    rng, crumbs = random.Random(3), ""
    for i in range(9):
        q = seg(t, .28 + .02 * i, .72 + .025 * i)
        if 0 < q < 1: crumbs += rect(350 + rng.uniform(-26, 26), lerp(120 + rng.uniform(0, 160), 390, q * q), 11, 8, 2, "#FFFDF7", "#D8C9A8", 3)
    whole = side(1) + side(-1)
    return svg(700, 420, back_plate(clip(rect(8, 8, 684, 404, 30, "#000"), whole + crumbs), 8, .22))


@graphic("christmas_eve_table", "Wigilijny stół", "holidays", "once", length=2.4, ways=("Nakrywanie", "Sprzątanie"), scale=.44, x=.14, y=.14, tags="wigilia stół rodzina puste miejsce kolacja opłatek sianko")
def christmas_eve_table(t):
    chairs = ""
    for x in (196, 350, 504):
        chairs += rect(x - 52, 66, 14, 170, 5, WOOD_DARK) + rect(x + 38, 66, 14, 170, 5, WOOD_DARK) + rect(x - 56, 58, 112, 26, 12, WOOD) + rect(x - 42, 104, 84, 14, 5, WOOD) + rect(x - 42, 138, 84, 14, 5, WOOD)
    drape = "M32 262Q30 400 58 436Q86 462 112 430Q150 464 196 436Q240 472 296 440Q350 474 404 440Q460 472 504 436Q550 464 588 430Q614 462 642 436Q670 400 668 262Z"
    legs = line(120, 420, 112, 540, WOOD_DARK, 24) + line(580, 420, 588, 540, WOOD_DARK, 24)
    cloth = path(drape, "#D9E1EA") + "".join(path(d, None, "#BECADA", 9) for d in ("M112 330Q104 390 112 426", "M196 366Q190 404 196 430", "M296 378V434", "M404 378V434", "M504 366Q510 404 504 430", "M588 330Q596 390 588 426"))
    cloth += ellipse(350, 262, 318, 118, "#FFFFFF") + ellipse(350, 262, 296, 104, None, RED, 6, stroke_dasharray="3 15")
    def plate(x, y, k, full):
        if k <= 0: return ""
        b = ellipse(0, 5, 66, 25, "#B9C5D3") + ellipse(0, 0, 66, 25, "#F4F7FA") + ellipse(0, 0, 63, 23, None, GOLD, 5)
        b += (ellipse(0, 0, 42, 14, "#A31E33") + ellipse(-12, -2, 9, 4, "#E9C79A") + ellipse(12, 3, 9, 4, "#E9C79A")) if full else ellipse(0, 1, 42, 14, "#DDE5EE")
        return put(b, x, y - 40 * (1 - min(1, k)), 0, .5 + .5 * k)
    near = back(seg(t, .5, .66), 1.4) if t > .5 else 0
    places = ((196, 196, .06), (504, 196, .16), (110, 262, .28), (590, 262, .38), (212, 334, .48), (488, 334, .56))
    body = "".join(plate(x, y, back(seg(t, a, a + .14), 1.3) if t > a else 0, True) for x, y, a in places[:4])
    hay = "".join(line(350 + a, 260 + b, 350 + a + c, 260 + b + d, "#E2B550" if i % 2 else "#B98A2F", 7) for i, (a, b, c, d) in enumerate(((-84, 6, 40, -14), (-70, -10, 44, 12), (-50, 16, 50, -4), (30, -12, 48, 10), (24, 14, 54, -10), (52, 4, 34, 12), (-26, 20, 52, 4), (-92, -2, 30, 12))))
    wafer = put(rect(-34, -20, 68, 40, 4, "#FFFDF7", "#D8C9A8", 5) + star4(0, 0, 13, "#D8C9A8", .25), 404, 252, -8, 1, .72)
    on = seg(t, .66, .8)
    candle = "".join(put(path("M0 0Q24 -13 56 0Q24 13 0 0Z", FIR if i % 2 else FIR_LIGHT), 340, 254, a, 1, .8) for i, a in enumerate((-172, -140, -40, -8, 24, 156))) + ellipse(340, 254, 38, 13, GOLD) + rect(322, 146, 36, 108, 4, RED) + rect(342, 146, 16, 108, 4, RED_DARK) + ellipse(340, 146, 18, 6, "#E5525F") + line(340, 146, 340, 134, "#2B211B", 5)
    candle += flame(340, 140, 66 * back(on, 1.4), .09 * sin(16 * t) * (1 - seg(t, .9, .99)), .75 * on) if on else ""
    body += hay + wafer + candle + "".join(plate(x, y, back(seg(t, a, a + .14), 1.3) if t > a else 0, True) for x, y, a in places[4:])
    # the free place is there from the beginning and stays empty
    empty = glow(350, 344, 110, LAMP, .5 * seg(t, .74, .95)) + plate(350, 346, 1.1, False) + put(path("M0 0Q20 -11 46 0Q20 11 0 0Z", FIR), 344, 342, 12) + put(path("M0 0Q20 -11 46 0Q20 11 0 0Z", FIR_LIGHT), 352, 344, 168) + circle(348, 342, 6, RED)
    return svg(700, 570, back_plate(chairs + legs + cloth, 8, .22) + body + empty)


@graphic("carol_singers", "Kolędnicy", "people", "loop", length=2.4, scale=.44, x=.14, y=.08, tags="kolędnicy śpiew kolęda gwiazda tradycja kolędowanie")
def carol_singers(t):
    def singer(x, y, s, coat, dark, hat, scarf, skin, phase, long=False):
        sing = .5 + .5 * sin(2 * pi * (2 * t + phase))
        sway = 2.2 * wave(t, 1, phase)
        b = line(-20, 236, -20, 300, "#2B3550", 32) + line(20, 236, 20, 300, "#2B3550", 32) + rect(-46, 292, 44, 22, 10, "#3A2A20") + rect(4, 292, 44, 22, 10, "#3A2A20")
        b += path("M-42 62Q0 44 42 62C58 120 64 190 66 " + ("262" if long else "232") + f"Q0 {'278' if long else '248'} -66 {'262' if long else '232'}C-64 190 -58 120 -42 62Z", coat) + path(f"M42 62C58 120 64 190 66 {262 if long else 232}Q46 {270 if long else 240} 22 {270 if long else 240}Q34 150 20 54Q32 56 42 62Z", dark) + "".join(circle(-4, k, 5.5, GOLD) for k in (120, 156, 192))
        face = circle(0, 0, 47, skin) + ellipse(0, 24, 8 + 3 * sing, 5 + 9 * sing, "#6B1F22") + path("M-26 -4Q-18 -12 -10 -4M10 -4Q18 -12 26 -4", None, "#3A2A20", 6) + circle(-28, 12, 8, "#E88E7C") + circle(28, 12, 8, "#E88E7C") + hat
        b += rect(-46, 40, 92, 30, 14, scarf) + path("M14 56H42L48 128H20Z", scarf) + line(22, 118, 46, 118, WHITE, 6)
        return put(b + put(face, 0, 0, sway * 1.4), x, y, 0, s)
    fur = lambda c, d: path("M-50 -14C-52 -72 52 -72 50 -14Z", c) + path("M50 -14C52 -50 30 -62 8 -60Q30 -40 28 -14Z", d) + rect(-55, -30, 110, 25, 12, CREAM)
    knit = lambda c, d: path("M-49 -12C-50 -70 50 -70 49 -12Z", c) + "".join(line(k, -22, k * .7, -50, d, 6) for k in (-30, -10, 10, 30)) + rect(-53, -26, 106, 22, 10, d) + circle(0, -64, 16, CREAM)
    shawl = path("M-54 28C-70 -70 70 -70 54 28Q50 46 30 50Q46 10 38 -12Q0 -40 -38 -12Q-46 10 -30 50Q-50 46 -54 28Z", RED) + "".join(circle(k * 14, -40 + abs(k) * 4, 4.5, GOLD) for k in (-2, -1, 0, 1, 2))
    left = singer(142, 250, .92, "#2E5E96", "#1F4470", knit(FIR_LIGHT, FIR), GOLD, SKIN, 0)
    book = put(path("M-56 -30Q-28 -42 0 -28Q28 -42 56 -30V26Q28 14 0 28Q-28 14 -56 26Z", CREAM) + path("M-56 -30V26Q-28 14 0 28V-28Q-28 -42 -56 -30Z", "#DCCBA6") + line(0, -28, 0, 28, BRONZE, 5) + path("M-44 -14L-14 -10M-44 2L-14 6M14 -10L44 -14M14 6L44 2", None, "#9C8D70", 5), 142, 392)
    book = path("M88 326Q78 372 100 398M196 326Q206 372 184 398", None, "#2E5E96", 28) + book + circle(98, 402, 14, SKIN) + circle(186, 402, 14, SKIN)
    mid = singer(350, 222, 1.05, "#7C5A3A", "#5A3E26", fur("#5A3E26", "#432C1A"), RED, "#D6A077", .3)
    right = singer(556, 262, .88, FIR, "#133D28", shawl, CREAM, "#EDBE9C", .62, True)
    px = 446
    pole = line(px, 560, px, 118, WOOD, 13)
    points = lambda rr, q: [(rr * (1 if i % 2 == 0 else q) * sin(pi * i / 8), -rr * (1 if i % 2 == 0 else q) * cos(pi * i / 8)) for i in range(16)]
    star = "".join(path("M" + "L".join(f"{a:.1f} {b:.1f}" for a, b in ((0, 0), points(96, .52)[i], points(96, .52)[(i + 1) % 16])) + "Z", (GOLD, "#C8963E")[i % 2]) for i in range(16)) + "".join(line(80 * sin(pi * i / 4), -80 * cos(pi * i / 4), 98 * sin(pi * i / 4), -98 * cos(pi * i / 4), RED, 8) for i in range(8)) + circle(0, 0, 38, RED) + circle(0, 0, 28, LIGHT) + star4(0, 0, 24, GOLD, .26)
    spinning = glow(px, 116, 112, LAMP, .5) + put(star, px, 116, 45 * t)
    arms = path("M392 296Q420 330 442 340", None, "#7C5A3A", 32) + path("M306 296Q330 392 434 412", None, "#6A4A2E", 32) + circle(446, 340, 17, "#D6A077") + circle(446, 412, 17, "#D6A077")
    sw = 7 * wave(t, 1, .2)
    lantern = path("M0 0V22", None, "#3A4354", 6) + path("M-26 40L0 18L26 40Z", "#3A4354") + rect(-24, 40, 48, 58, 3, LIGHT) + flame(0, 90, 38, .1 * wave(t, 3), 0) + path("M-24 40V98M24 40V98M-28 100H28", None, "#3A4354", 8)
    hold = path("M600 330Q634 372 640 402", None, FIR, 28) + glow(640, 480, 78, LAMP, .8) + put(lantern, 640, 408, sw) + circle(640, 406, 14, "#EDBE9C")
    ground = path("M40 566Q60 526 200 532Q360 518 520 532Q650 528 668 566Q640 590 354 590T40 566Z", SNOW_SHADE) + path("M52 560Q80 528 200 534Q360 522 520 536Q640 532 656 560Q600 576 354 576T52 560Z", SNOW)
    return svg(710, 610, back_plate(ground, 8, .22) + left + book + right + pole + mid + arms + hold + spinning)


@graphic("gingerbread_icing", "Lukrowany piernik", "holidays", "once", length=2.8, ways=("Lukruje się", "Znika lukier"), scale=.32, x=.26, y=.05, tags="piernik lukier pieczenie ciasto dekorowanie pierniczek serce")
def gingerbread_icing(t):
    heart = [(270, 520), (150, 430), (72, 330), (60, 226), (110, 150), (196, 138), (270, 206), (344, 138), (430, 150), (480, 226), (468, 330), (390, 430)]
    def outline(k): return [(270 + (x - 270) * k, 322 + (y - 322) * k) for x, y in heart]
    def heart_path(k):
        c = lambda x, y: f"{270 + (x - 270) * k:.1f} {322 + (y - 322) * k:.1f}"
        return f"M{c(270, 530)}C{c(120, 430)} {c(44, 330)} {c(44, 232)}C{c(44, 150)} {c(100, 110)} {c(164, 110)}C{c(214, 110)} {c(252, 138)} {c(270, 184)}C{c(288, 138)} {c(326, 110)} {c(376, 110)}C{c(440, 110)} {c(496, 150)} {c(496, 232)}C{c(496, 330)} {c(420, 430)} {c(270, 530)}Z"
    def curve(k, n=40):
        """Points along the heart, clockwise from the tip."""
        def cubic(a, b, c, d, u): return tuple((1 - u) ** 3 * a[i] + 3 * u * (1 - u) ** 2 * b[i] + 3 * u * u * (1 - u) * c[i] + u ** 3 * d[i] for i in (0, 1))
        parts = (((270, 530), (120, 430), (44, 330), (44, 232)), ((44, 232), (44, 150), (100, 110), (164, 110)), ((164, 110), (214, 110), (252, 138), (270, 184)), ((270, 184), (288, 138), (326, 110), (376, 110)), ((376, 110), (440, 110), (496, 150), (496, 232)), ((496, 232), (496, 330), (420, 430), (270, 530)))
        return [(270 + (x - 270) * k, 322 + (y - 322) * k) for part in parts for i in range(n) for x, y in [cubic(*part, i / n)]] + [(270, 322 + 208 * k)]
    body = path(heart_path(1), "#7C4520", "#7C4520", 26) + group(path(heart_path(1), "#B06A32", "#B06A32", 22), x=-3, y=-7) + path(heart_path(.93), None, "#C98549", 7)
    line_points = on_loop(curve(.84), 260)
    border = []
    for i, (x, y) in enumerate(line_points):
        a, b = line_points[max(0, i - 1)], line_points[min(259, i + 1)]
        nx, ny = b[1] - a[1], a[0] - b[0]
        far = math.hypot(nx, ny) or 1
        w = 11 * sin(2 * pi * i / 259 * 22)
        border.append((x + nx / far * w, y + ny / far * w))
    flower = [(270 + (62 + 32 * cos(5 * a)) * sin(a), 300 - (62 + 32 * cos(5 * a)) * cos(a)) for a in (2 * pi * i / 100 for i in range(101))]
    left = [(196 - 58 * sin(a) * (a / 5), 268 - 0 - 40 * cos(a) * (a / 5) - 14) for a in (5.2 * i / 40 for i in range(41))]
    vine = [(168, 392), (206, 408), (238, 420), (270, 444), (302, 420), (334, 408), (372, 392)]
    strokes = ((border, .04, .46), (flower, .49, .68), (vine, .7, .79))
    nib = (270, 497)
    for points, a, b in strokes:
        q = seg(t, a, b)
        if q <= 0:
            continue
        shown = points[:max(2, round(q * (len(points) - 1)) + 1)] if len(points) > 10 else on_loop(points, 60)[:max(2, round(q * 59) + 1)]
        body += path(smooth(shown), None, "#DCC9AE", 17) + group(path(smooth(shown), None, "#FFFDF7", 13), y=-3)
        nib = shown[-1]
    dots = ((270, 300), (140, 226), (400, 226), (140, 292), (400, 292), (180, 196), (360, 196))
    for i, (x, y) in enumerate(dots):
        q = seg(t, .8 + i * .015, .83 + i * .015)
        if q > 0:
            body += circle(x, y + 3, 15 * q, "#8E1420" if i == 0 else "#DCC9AE") + circle(x, y, 14 * q, RED if i == 0 else "#FFFDF7")
            nib = (x, y)
    leave = inout(seg(t, .9, 1))
    bx, by = lerp(nib[0], 410, leave), lerp(nib[1] - 4, 424, leave)
    bag = path("M-13 -34L-5 0H5L13 -34Z", "#AEBAC8") + path("M-15 -32H15L58 -170Q40 -190 0 -190T-58 -170Z", "#E9F0F7") + path("M15 -32L58 -170Q48 -182 24 -187L2 -32Z", "#BFCDDC") + path("M-52 -174Q-30 -204 -40 -232Q0 -214 40 -232Q30 -204 52 -174Q0 -162 -52 -174Z", "#E9F0F7") + rect(-36, -192, 72, 18, 8, RED)
    return svg(640, 640, group(body + back_plate(put(bag, bx, by, 38), 8, .25), x=0, y=64, about=(280, 330), scale=.9))


@graphic("candy_cane", "Laska cukrowa", "holidays", "loop", length=2, scale=.24, x=.3, tags="cukierek laska słodycze paski święta cukrowa")
def candy_cane(t):
    centre = [(300, 620 - 6 * i) for i in range(71)] + [(200 + 100 * cos(a), 200 - 100 * sin(a)) for a in (pi * i / 60 for i in range(1, 61))] + [(100, 200 + 6 * i) for i in range(1, 19)]
    count, wide = 319, 39
    points = on_loop(centre, count)
    def at(i, side):
        i = clamp(i, 0, count - 1)
        k = int(min(i, count - 2))
        (a, b), (c, d) = points[k], points[k + 1]
        far = math.hypot(c - a, d - b) or 1
        return lerp(a, c, i - k) + side * wide * -(d - b) / far, lerp(b, d, i - k) + side * wide * (c - a) / far
    d = "M300 560V200A100 100 0 0 0 100 200V248"
    body = path(d, None, "#D9DEE6", 78) + path(d, None, "#FFFFFF", 78)
    period, stripes = 40, ""
    for k in range(-2, 10):
        for start, long, color in ((0, 17, RED), (24, 5, "#E5525F")):
            s = (k + t) * period + start
            edge = [at(s + long * u / 6, 1) for u in range(7)] + [at(s + long + 22 * v / 6, 1 - 2 * v / 6) for v in range(1, 7)] + [at(s + 22 + long * (1 - u / 6), -1) for u in range(1, 7)] + [at(s + 22 * (1 - v / 6), -1 + 2 * v / 6) for v in range(1, 6)]
            if s + long + 22 > 0 and s < count: stripes += poly(edge, color)
    mask = f'<mask id="cane" maskUnits="userSpaceOnUse" x="0" y="0" width="400" height="640"><path d="{d}" fill="none" stroke="#fff" stroke-width="78" stroke-linecap="round" stroke-linejoin="round"/></mask><g mask="url(#cane)">'
    inner = [at(i, .9) for i in range(0, count, 6)]
    light = [at(i, -.45) for i in range(30, count - 28, 6)]
    shape = mask + stripes + path(smooth(inner), None, "#000", 20, opacity=".14") + "</g>" + path(smooth(light), None, "#FFFFFF", 9, opacity=".75")
    return svg(400, 620, back_plate(body + shape, 12, .25) + bow(300, 366, 86, FIR_LIGHT, FIR))


@graphic("hanging_stocking", "Skarpeta na prezenty", "holidays", "once", length=2.4, ways=("Napełnia się", "Pustoszeje"), scale=.28, x=.28, tags="skarpeta prezenty mikołaj niespodzianka kominek")
def hanging_stocking(t):
    full = sum(back(seg(t, a, a + .12), 2) if t > a else 0 for a in (.26, .46, .66)) / 3
    w = 26 * full
    shape = f"M150 190H330C{334 + w:.1f} 270 {330 + w:.1f} 330 {338 + w * .8:.1f} 372C{352 + w:.1f} 408 {430 + w * .6:.1f} 420 {446 + w * .4:.1f} 466C{458 + w * .3:.1f} 516 418 {550 + w * .4:.1f} 366 {552 + w * .5:.1f}C300 {556 + w * .5:.1f} 222 {540 + w * .4:.1f} {180 - w * .3:.1f} 500C{146 - w:.1f} 462 {152 - w:.1f} 300 150 190Z"
    knit = path(shape, RED) + clip(path(shape, "#000"), path(f"M280 180H480V600H300Q430 500 330 420Q286 380 280 180Z", RED_DARK, opacity=".6") + "".join(path(f"M110 {y}" + "l18 -15l18 15" * 9, None, CREAM, 9) for y in (270, 372)) + "".join(flake(x, 322, 27, CREAM, 0, 6) for x in (178, 246, 314)) + ellipse(440 + w * .3, 500, 78, 84, FIR) + ellipse(152, 512, 76, 74, FIR) + path(f"M366 440Q350 500 384 560M150 440Q214 440 226 540", None, CREAM, 8))
    sway = 3 * sum(sin(pi * seg(t, a, a + .1)) for a in (.26, .46, .66))
    gifts = ""
    for a, x, turn, color, ribbon in ((.08, 192, -12, "#2E5E96", GOLD), (.28, 286, 10, FIR_LIGHT, CREAM), (.48, 238, -4, GOLD, RED)):
        q = seg(t, a, a + .2)
        if q <= 0: continue
        stop = 142 if a < .3 else 106 if a > .4 else 136
        y = lerp(-14, stop, q * q) - 12 * sin(pi * seg(t, a + .2, a + .3))
        gifts += put(rect(-36, -36, 72, 80, 6, color) + rect(-8, -36, 16, 80, 0, ribbon) + rect(-36, -8, 72, 14, 0, ribbon) + bow(0, -38, 27, ribbon, mix(ribbon, "#000000", .3)), x, y, turn, min(1, .2 + 5 * q))
    cuff = rect(130, 154, 222, 78, 26, "#D3DCE6") + rect(130, 150, 222, 72, 26, "#FFFFFF") + "".join(circle(x, y, 7, "#D3DCE6") for x, y in ((160, 178), (196, 200), (232, 176), (268, 200), (304, 178), (330, 200)))
    loop = path("M330 160C326 96 372 84 366 58", None, RED_DARK, 13)
    nail = circle(366, 54, 15, "#8A95A3") + circle(362, 50, 6, WHITE)
    inside = rect(146, 140, 190, 40, 18, RED_DARK)
    return svg(520, 680, group(back_plate(loop + group(inside + gifts + knit + cuff, turn=sway, about=(366, 56)) + nail, 8, .2), y=82))


@graphic("gift_sleigh", "Sanie z prezentami", "holidays", "loop", length=1.4, rest=.1, scale=.54, y=-.14, tags="sanie renifery mikołaj prezenty lot zaprzęg")
def gift_sleigh(t):
    def deer(x, y, phase, coat, dark, nose):
        g = t + phase
        bob, pitch = -9 * wave(g), 4 * wave(g, 1, .2)
        def leg(hx, hy, lag, front, tone):
            swing = sin(2 * pi * (g + lag))
            fold = .5 + .5 * cos(2 * pi * (g + lag))
            a = (.25 if front else -.2) + .75 * swing
            kx, ky = hx + 42 * sin(a), hy + 42 * cos(a)
            b = a - (.9 * fold if front else -.0) - (0 if front else .75 * fold)
            fx, fy = kx + 42 * sin(b), ky + 42 * cos(b)
            return path(f"M{hx} {hy}L{kx:.1f} {ky:.1f}L{fx:.1f} {fy:.1f}", None, tone, 13) + line(lerp(kx, fx, .86), lerp(ky, fy, .86), fx, fy, "#2B1C10", 14)
        b = leg(-38, 18, .5, False, dark) + leg(46, 18, .12, True, dark)
        b += path("M-66 -14Q-88 -34 -78 -44Q-64 -40 -56 -24Z", CREAM)
        b += path("M-68 -8C-66 -36 -30 -36 0 -30C26 -28 40 -50 54 -86L84 -74C80 -40 76 -4 58 18C36 34 -30 34 -50 26C-64 20 -70 6 -68 -8Z", coat) + path("M-50 26C-30 34 36 34 58 18C64 10 68 0 72 -10C40 16 -20 14 -66 4Q-62 20 -50 26Z", dark)
        b += path("M52 -78Q34 -84 30 -98Q48 -102 62 -92Z", dark) + path("M52 -92C56 -110 82 -112 96 -98L122 -82Q130 -72 120 -64Q100 -58 82 -62Q54 -68 52 -92Z", coat) + circle(121, -76, 9, nose) + circle(86, -90, 4.5, "#2B1C10")
        b += path("M70 -106C62 -130 40 -138 34 -162M52 -132Q36 -130 24 -138M82 -106C86 -130 106 -136 108 -162M92 -132Q108 -130 120 -142", None, "#D9B98A", 9)
        b += path("M48 -52L82 -40", None, RED, 12) + path("M4 -32Q12 0 6 30", None, RED, 11) + circle(66, -34, 7, GOLD)
        b += leg(-48, 16, .62, False, coat) + leg(36, 18, .24, True, coat)
        return put(b, x, y + bob, pitch), (x + 4, y + bob - 6)
    (far, a), (near, c) = deer(500, 190, .0, "#8E6036", "#6B4424", "#3A2A20"), deer(652, 222, .3, "#A8754A", "#7E5530", RED)
    lift = 6 * wave(t, 1, .5)
    sack = 7 * wave(t, 1, .3)
    sleigh = path("M20 338Q24 372 70 372H300Q362 370 366 322Q364 304 348 312", None, GOLD, 13) + line(110, 330, 104, 370, GOLD, 11) + line(262, 330, 272, 370, GOLD, 11)
    goods = put(rect(-34, -40, 68, 84, 5, "#2E5E96") + rect(-8, -40, 16, 84, 0, GOLD), 236, 192 + sack * .6, 12) + put(rect(-28, -34, 56, 70, 5, FIR_LIGHT) + rect(-7, -34, 14, 70, 0, CREAM), 186, 178 + sack, -10)
    bag = path("M66 262C40 190 72 142 108 128L92 92Q118 104 142 92L132 128C178 144 206 196 186 262Z", "#A97B4B") + path("M132 128C178 144 206 196 186 262H140Q178 200 132 128Z", "#7E5530") + path("M100 126Q120 136 140 126", None, RED, 13)
    hull = path("M34 176C20 150 -4 160 4 184C20 214 20 250 40 292Q56 334 104 334H262Q320 332 334 282C340 256 366 262 362 236Q350 214 322 226C296 238 290 262 250 256C190 250 130 270 96 232C76 210 66 176 34 176Z", RED) + path("M40 292Q56 334 104 334H262Q320 332 334 282Q300 306 240 304C160 302 90 316 40 292Z", RED_DARK) + path("M34 176C66 176 76 210 96 232C130 270 190 250 250 256C290 262 296 238 322 226", None, GOLD, 11) + star4(180, 290, 24, GOLD, .3)
    reins = path(f"M330 {250 + lift:.1f}Q420 {226 + lift:.1f} {a[0]} {a[1]:.1f}Q{(a[0] + c[0]) / 2} {(a[1] + c[1]) / 2 + 16:.1f} {c[0]} {c[1]:.1f}", None, BRONZE, 7)
    rng, dust = random.Random(5), ""
    for i in range(16):
        q = (t + rng.random()) % 1
        dust += star4(lerp(330, 26, q), 380 + rng.uniform(-10, 10) + 10 * q, (6 + 13 * rng.random()) * sin(pi * q), LAMP if i % 2 else WHITE, .24)
    return svg(800, 430, back_plate(dust, 6, .25) + far + reins + near + put(goods + bag, 14, lift + sack * .5) + put(sleigh + hull, 14, lift))


@graphic("wish_letter", "List z życzeniami", "holidays", "once", length=3, ways=("Pakuje się", "Wyjmuje się"), scale=.34, x=.22, y=.04, tags="list życzenia mikołaj koperta wysłać znaczek kartka")
def wish_letter(t):
    fold, slide, close, flip = inout(seg(t, .03, .24)), inout(seg(t, .26, .48)), inout(seg(t, .5, .66)), inout(seg(t, .7, .92))
    x0, x1, y0, y1 = 60, 540, 330, 620
    paper, shade_paper, edge = "#F2E3C6", "#DCC79F", "#C5AA76"
    turn = cos(pi * flip)
    if turn < 0:
        front = rect(x0, y0, 480, 290, 12, paper) + path(f"M{x0} {y1 - 22}V{y1 - 12}Q{x0} {y1} {x0 + 12} {y1}H{x1 - 12}Q{x1} {y1} {x1} {y1 - 12}V{y1 - 22}Z", shade_paper)
        front += "".join(path(f"M{x} {y0}H{x + 20}L{x + 10} {y0 + 14}H{x - 10}Z", (RED, "#2E5E96")[i % 2]) for i, x in enumerate(range(x0 + 16, x1 - 30, 38)))
        stamp = rect(414, 362, 98, 118, 3, WHITE) + "".join(circle(414 + 98 * i / 6, y, 5.5, paper) for i in range(7) for y in (362, 480)) + "".join(circle(x, 362 + 118 * i / 7, 5.5, paper) for i in range(8) for x in (414, 512)) + rect(425, 374, 76, 94, 2, "#A9D2F2") + fir_tree(463, 464, 84)
        front += stamp + line(120, 470, 340, 470, "#7C6A4C", 10) + line(120, 512, 372, 512, "#7C6A4C", 10) + line(120, 554, 280, 554, "#7C6A4C", 10)
        front += path("M330 404q14 -12 28 0t28 0t28 0M330 428q14 -12 28 0t28 0t28 0", None, "#2E5E96", 6)
        return svg(600, 660, shade(group(front, about=(300, 0), stretch=(max(.03, -turn), 1), y=-120 * flip), 8, 7, .3))
    back_side = rect(x0, y0, 480, 290, 12, shade_paper)
    # the sheet: lower half folds up behind … over the upper half, then it slides in
    top = lerp(24, 344, slide)
    half = 146
    letter = rect(100, top, 400, half, 4, "#FFFDF6") + "".join(line(136, top + 40 + 34 * i, (420, 452, 380)[i], top + 40 + 34 * i, "#8FA0B8", 9) for i in range(3)) + star4(462, top + 34, 16, RED, .28)
    k = cos(pi * fold)
    if k > 0: letter += rect(100, top + half, 400, half * k, 4, mix("#FFFDF6", "#D8D2C2", 1 - k)) + ("".join(line(136, top + half + (24 + 34 * i) * k, (440, 400, 260)[i], top + half + (24 + 34 * i) * k, "#8FA0B8", 9 * max(.3, k)) for i in range(3)))
    else: letter += rect(100, top + half * (1 + k), 400, -half * k, 4, mix("#D8D2C2", "#F3EEDF", -k), "#D9CFB8", 5)
    f = cos(pi * (1 - close))
    tip = y0 + 6 + 164 * f
    lid = path(f"M{x0 + 6} {y0 + 6}L300 {tip:.1f}L{x1 - 6} {y0 + 6}Z", "#E6D2AB" if f > 0 else "#CDB585", edge, 7)
    pocket = path(f"M{x0} {y0 + 12}V{y1 - 12}Q{x0} {y1} {x0 + 12} {y1}H{x1 - 12}Q{x1} {y1} {x1} {y1 - 12}V{y0 + 12}L300 {y0 + 172}Z", paper) + path(f"M{x0 + 6} {y1 - 6}L262 {y0 + 136}Q300 {y0 + 108} 338 {y0 + 136}L{x1 - 6} {y1 - 6}", paper, edge, 7)
    body = back_side + (lid if f <= 0 else "") + letter + pocket + (lid + circle(300, tip - 14, 25, RED) + circle(294, tip - 20, 8, "#EE6E78") if f > 0 else "")
    return svg(600, 660, shade(group(body, about=(300, 0), stretch=(max(.03, turn), 1), y=-120 * flip), 8, 7, .3))


# MARK: New Year

@graphic("midnight_clock", "Zegar o północy", "time", "once", length=2.4, scale=.32, x=.26, tags="północ sylwester nowy rok dwunasta odliczanie zegar")
def midnight_clock(t):
    p = inout(seg(t, .03, .66))
    burst = seg(t, .66, .9)
    body = glow(300, 310, 290, LAMP, .75 * out(burst)) if burst else ""
    for i in range(24):
        a = 2 * pi * i / 24
        q = out(burst)
        if burst > .02: body += line(300 + 222 * sin(a), 310 - 222 * cos(a), 300 + (226 + (54 if i % 2 == 0 else 32) * q) * sin(a), 310 - (226 + (54 if i % 2 == 0 else 32) * q) * cos(a), LAMP if i % 2 == 0 else "#FFFFFF", 10)
    curl = lambda k: path(f"M{300 + k * 26} 104C{300 + k * 64} 60 {300 + k * 118} 62 {300 + k * 116} 98C{300 + k * 112} 124 {300 + k * 78} 120 {300 + k * 82} 98", None, GOLD, 15)
    body += curl(-1) + curl(1) + path("M300 30L322 64L300 100L278 64Z", RED, GOLD, 8)
    for a in range(0, 360, 45): body += circle(300 + 207 * sin(math.radians(a + 22.5)), 310 - 207 * cos(math.radians(a + 22.5)), 15, GOLD)
    body += circle(300, 310, 210, BRONZE) + circle(300, 310, 200, GOLD) + circle(300, 310, 182, NAVY) + circle(300, 310, 172, CREAM) + circle(300, 310, 104, None, "#D8C39A", 6)
    for i, word in enumerate(("XII", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI")):
        a = pi * i / 6
        main = i % 3 == 0
        body += put(label(0, 14 if main else 10, word, 40 if main else 27, RED if i == 0 else NAVY), 300 + 137 * sin(a), 310 - 137 * cos(a), 0 if main else 0)
    body += "".join(circle(300 + 165 * sin(pi * i / 30), 310 - 165 * cos(pi * i / 30), 2.6, NAVY) for i in range(60) if i % 5)
    def hand(turn, long, wide): return put(path(f"M-5 22L-5 {-long * .5:.0f}Q{-wide} {-long * .62:.0f} 0 {-long * .74:.0f}Q{wide} {-long * .62:.0f} 5 {-long * .5:.0f}L5 22Z", NAVY, NAVY, 5) + path(f"M-5 {-long * .7:.0f}L0 {-long}L5 {-long * .7:.0f}Z", NAVY, NAVY, 5), 300, 310, turn)
    body += hand(lerp(-30, 0, p), 92, 17) + hand(lerp(-360, 0, p), 142, 13) + circle(300, 310, 14, GOLD)
    return svg(600, 610, body)


@graphic("fireworks", "Fajerwerki", "holidays", "once", length=2.8, rest=.6, scale=.6, y=-.16, animation=FADE, tags="fajerwerki sylwester nowy rok wybuch radość sztuczne ognie")
def fireworks(t):
    body = ""
    for x0, x, y, start, kind in ((330, 214, 196, .0, 0), (420, 566, 158, .12, 1), (390, 404, 326, .18, 2)):
        up, q = seg(t, start, start + .22), seg(t, start + .22, start + .76)
        if 0 < up < 1:
            h = out(up)
            for k in range(7):
                s = max(0, h - .035 * k)
                body += circle(lerp(x0, x, s), lerp(480, y, s), 8 - k, LAMP if k else WHITE)
        if q <= 0: continue
        r, fade = out(q), 1 - .72 * seg(q, .62, 1)
        fall = 34 * q * q
        art = ""
        if kind == 0:
            for i in range(24):
                a = 2 * pi * i / 24
                long = (168, 118)[i % 2]
                inner = lerp(.1, .5 if i % 2 == 0 else .4, q) * long
                art += line(x + inner * r * cos(a), y + inner * r * sin(a) + fall * .4, x + long * r * cos(a), y + long * r * sin(a) + fall, (RED, "#FF8A6B")[i % 2], 9) + circle(x + long * r * cos(a), y + long * r * sin(a) + fall, 8, LIGHT)
        elif kind == 1:
            for i in range(14):
                a = 2 * pi * i / 14 + .1
                trail = []
                for k in range(9):
                    s = r * (.25 + .75 * k / 8)
                    trail.append((x + 142 * s * cos(a), y + 122 * s * sin(a) + 96 * (s * q) ** 2))
                art += path(smooth(trail), None, GOLD, 9) + star4(*trail[-1], 17, "#FFE9A8", .3)
        else:
            for ring, count, color in ((62, 9, "#7CC4FF"), (108, 15, "#BFE3FF"), (140, 20, "#4F9BE0")):
                for i in range(count):
                    a = 2 * pi * (i + ring * .01) / count
                    wink = .7 + .3 * sin(26 * t + i * 2.1)
                    art += circle(x + ring * r * cos(a), y + ring * r * sin(a) + fall * .5, (10 if ring > 70 else 12) * wink, color)
        body += glow(x, y, 120, (RED, GOLD, "#4F9BE0")[kind], .5 * (1 - seg(q, .1, .6))) + group(art, opacity=fade)
    return svg(800, 500, back_plate(body, 5, .28))


@graphic("hand_sparkler", "Zimne ognie", "holidays", "whole", rest=.35, scale=.32, x=.27, y=-.04, tags="zimne ognie iskry sylwester świętowanie radość ogień")
def hand_sparkler(t):
    ax, ay, bx, by = 296, 170, 214, 494
    q = lerp(.02, .72, t)
    x, y = lerp(ax, bx, q), lerp(ay, by, q)
    ex, ey = lerp(ax, bx, .8), lerp(ay, by, .8)
    body = line(ax, ay, bx - 8, by + 32, "#8D99A8", 8) + line(ax, ay, x, y, "#4A4340", 11) + line(x, y, ex, ey, "#C3CAD4", 19) + line(x - 4, y, ex - 4, ey, "#EDF1F5", 6)
    # hand: fist around the wire, thumb in front
    hand = path("M150 520Q148 486 178 478L238 484Q262 492 258 522L250 572Q214 590 164 574Z", SKIN) + "".join(line(222, 498 + i * 21, 254 - i * 2, 502 + i * 21, SKIN, 23) + path(f"M218 {509 + i * 21}H{256 - 2 * i}", None, SKIN_DARK, 5) for i in range(4))
    hand += path("M166 530Q170 492 204 484L228 478", None, SKIN_DARK, 32) + path("M165 528Q170 490 204 482L228 476", None, SKIN, 25) + path("M148 562L252 572L262 624H134Z", RED, RED, 8) + rect(140, 556, 122, 24, 11, CREAM)
    sparks, rng = "", random.Random(17)
    for i in range(46):
        a, long, phase, n = rng.uniform(0, 2 * pi), rng.uniform(70, 158), rng.random(), rng.choice((7, 8, 9))
        s = (n * t + phase) % 1
        near, far = long * max(0, s - .35), long * min(1, s + .12)
        px, py = x + far * cos(a), y + far * sin(a) + 22 * s * s
        color = LIGHT if i % 3 == 0 else LAMP
        fade = 1 - seg(s, .7, 1)
        sparks += line(x + near * cos(a), y + near * sin(a), px, py, color, 5 * fade + 1)
        if s > .45 and i % 2 == 0:
            for k in range(5): sparks += line(px, py, px + 21 * fade * cos(a + 1.26 * k), py + 21 * fade * sin(a + 1.26 * k), color, 4)
    return svg(500, 640, glow(x, y, 164, LAMP, .85) + body + back_plate(sparks, 4, .22) + put(star4(0, 0, 42, LIGHT, .16), x, y, 45) + star4(x, y, 58, "#FFFFFF", .16) + circle(x, y, 15, "#FFFFFF") + hand)


@graphic("glasses_toast", "Toast", "holidays", "once", length=2, scale=.32, x=.25, tags="toast kieliszki na zdrowie nowy rok życzenia szampan")
def glasses_toast(t):
    near = inout(seg(t, .02, .34)) - .1 * sin(pi * seg(t, .34, .56)) * (1 - seg(t, .34, .56))
    slosh = 9 * sin(5 * pi * seg(t, .34, .9)) * (1 - seg(t, .34, .9))
    def glass(k):
        bowl = "M-50 -186C-62 -60 -44 -4 -6 10H6C44 -4 62 -60 50 -186Z"
        turn = k * lerp(2, 15, near)
        x = 300 - k * lerp(172, 104, near)
        level = math.tan(math.radians(turn)) * 60 + slosh * k
        wine = clip(path(bowl, "#000"), path(f"M-80 {-122 + level:.1f}Q0 {-122 - slosh * .4:.1f} 80 {-122 - level:.1f}V30H-80Z", "#F0C04E") + path(f"M-80 {-122 + level:.1f}Q0 {-122 - slosh * .4:.1f} 80 {-122 - level:.1f}", None, "#FFF3CF", 12))
        rng = random.Random(9 if k > 0 else 4)
        for i in range(13):
            s = (2 * t + rng.random()) % 1
            wine += clip(path(bowl, "#000"), circle(rng.uniform(-30, 30) * (.4 + .6 * s), lerp(0, -108, s), rng.uniform(4, 7), "#FFFBE9", opacity=f"{min(1, 5 * (1 - s)):.2f}"))
        b = path(bowl, "#DDEBF6", opacity=".5") + wine + path(bowl, None, "#EAF3FA", 9) + path("M-34 -166Q-40 -90 -26 -40", None, "#FFFFFF", 8) + rect(-6, 8, 12, 158, 4, "#EAF3FA") + circle(0, 22, 11, "#EAF3FA") + path("M-54 178Q-50 160 0 158Q50 160 54 178Q0 190 -54 178Z", "#EAF3FA") + path("M-40 176Q0 182 40 176", None, "#A9BFD2", 6)
        return put(back_plate(b, 9, .38), x, 376, turn)
    body = glass(1) + glass(-1)
    q = seg(t, .33, .62)
    if q > 0:
        keep = 1
        for i, a in enumerate((-62, -34, 0, 34, 62)):
            u = math.radians(a)
            start, stop = 26 + 24 * out(q), 26 + (76 if i % 2 == 0 else 58) * out(q)
            body += line(300 + start * sin(u), 158 - start * cos(u), 300 + stop * sin(u), 158 - stop * cos(u), LAMP, 11, opacity=keep)
        body += "".join(circle(300 + dx * out(q), 170 - 110 * 4 * h * q * (1 - q) + 30 * q, 8, "#F0C04E") for dx, h in ((-92, .5), (-46, .9), (52, .8), (98, .45)) if q < 1)
    return svg(600, 590, body)


@graphic("snowy_ledge", "Zaspa na dole kadru", "marks", "once", length=1.8, ways=("Przybywa", "Ubywa"), isFullscreen=True, scale=1, animation=FADE, tags="zaspa śnieg dół ramka napis zima")
def snowy_ledge(t):
    def level(late): return 1 - back(seg(t, late, late + .6), .5)
    def bank(points, down, color, under=None):
        d = smooth([(x, y + down) for x, y in points]) + "L980 560H-20Z"
        return (path(d, under) + group(path(d, color), y=11)) if under else path(d, color)
    rear = [(-20, 446), (90, 414), (210, 436), (340, 462), (470, 470), (600, 456), (730, 420), (850, 398), (980, 424)]
    front = [(-20, 470), (80, 462), (190, 474), (320, 494), (450, 498), (580, 490), (700, 474), (820, 456), (980, 470)]
    twig = lambda x, y, s, k: put(path("M0 40C6 -10 -4 -50 10 -104M2 -18L-26 -52M4 -40L34 -72M-14 -38L-34 -40M20 -57L22 -82", None, WOOD_DARK, 7) + "".join(circle(a, b, 7.5, RED) for a, b in ((-27, -54), (-37, -40), (35, -74), (22, -86), (11, -108))), x, y, 0, s * k, s)
    grass = lambda x, y, s: put(path("M0 40Q-6 -20 -30 -66M4 40Q4 -30 6 -84M8 40Q18 -20 38 -58", None, "#A98A52", 6) + "".join(ellipse(a, b, 6, 15, "#CDAE73", transform=f"rotate({r} {a} {b})") for a, b, r in ((-33, -76, -24), (6, -96, 2), (43, -68, 34))), x, y, 0, s)
    down1, down2 = 160 * level(.0), 130 * level(.16)
    plants = group(twig(128, 420, 1.0, 1) + grass(196, 436, .9) + twig(806, 408, 1.08, -1) + fir_tree(884, 420, 118) + grass(734, 420, .85), y=280 * level(.24) if t < .84 else 0)
    glints = "".join(star4(x, y, 13 * sin(pi * seg(t, .66 + .03 * i, .96 + .005 * i)) * .5 + 9 * seg(t, .7, .95), FROST, .24) for i, (x, y) in enumerate(((70, 500), (300, 516), (520, 520), (668, 502), (842, 490))))
    return svg(960, 540, back_plate(plants, 5, .2) + back_plate(bank(rear, down1, "#E2ECF6", "#C4D6EA"), 8, .18) + bank(front, down2, SNOW, SNOW_SHADE) + glints)


@graphic("gift_tag", "Bilecik do prezentu", "labels", scale=.42, y=.2, tags="bilecik imię dla etykieta podpis zawieszka prezent")
def gift_tag(t):
    shape = "M206 76H716Q744 76 744 104V316Q744 344 716 344H206L112 238Q100 210 112 182Z"
    tag = path(shape, "#C99A63") + path("M206 76H716Q744 76 744 104V116Q744 88 716 88H212L118 194Q106 204 107 210Q106 194 112 182Z", "#E0B784") + path("M224 106H700Q714 106 714 120V300Q714 314 700 314H224L148 230Q138 210 148 190Z", None, "#F3E2C6", 5, stroke_dasharray="14 11")
    tag += circle(182, 210, 30, "#F3E2C6") + path("M182 194A16 16 0 1 0 182.1 194Z", "#5E3A20")
    tag += "".join(put(path("M0 0Q26 -15 62 0Q26 15 0 0Z", c), 690, 300, a) for a, c in ((-168, FIR), (-128, FIR_LIGHT), (-88, FIR))) + "".join(circle(x, y, 9, RED) for x, y in ((684, 296), (700, 286), (698, 304)))
    string = lambda c, w: path("M182 210C130 190 96 150 70 104C50 66 84 36 104 66C122 98 90 150 40 160", None, c, w) + path("M182 210C140 214 90 224 52 262C34 284 26 300 30 322", None, c, w)
    return svg(780, 390, shade(tag, 10, 8, .35) + string(RED_DARK, 13) + string("#DD3A48", 7))


# MARK: More

def snow_ground(x0, x1, y, deep=30) -> str:
    """Low snow bank to stand on."""
    w = x1 - x0
    d = f"M{x0} {y + deep * .5:.1f}Q{x0 + w * .06:.1f} {y - 6} {x0 + w * .3:.1f} {y - 2}T{x0 + w * .62:.1f} {y - 4}Q{x1 - w * .04:.1f} {y - 6} {x1} {y + deep * .5:.1f}Q{x1 - w * .06:.1f} {y + deep} {x0 + w * .5:.1f} {y + deep}T{x0} {y + deep * .5:.1f}Z"
    return path(d, SNOW_SHADE) + clip(path(d, "#000"), group(path(d, SNOW), y=-deep * .36))


def warm_person(x, y, s, side, coat, dark, trousers, hat, trim, scarf, front, rear, skin=SKIN, hair=None, lean=0.0, feet=((-17, 0), (19, 0)), head=1.0, nod=0.0, long=False) -> str:
    """Person in winter clothes seen from the side, standing on (x, y), 330·s high; side = -1 looks left. Hands are given from the feet."""
    def arm(sx, sy, hand, tone):
        ex, ey = joint(sx, sy, *hand, 56, 56, 1)
        return path(f"M{sx} {sy}L{ex:.1f} {ey:.1f}L{lerp(ex, hand[0], .8):.1f} {lerp(ey, hand[1], .8):.1f}", None, tone, 33) + circle(*hand, 17, trim)
    legs = ""
    for (fx, fy), hip, tone, shoe in ((feet[0], -14, mix(trousers, "#000000", .25), "#38221A"), (feet[1], 13, trousers, "#553728")):
        kx, ky = joint(hip, -112, fx, fy - 22, 46, 47, -1)
        legs += path(f"M{hip} -112L{kx:.1f} {ky:.1f}L{fx:.1f} {fy - 26:.1f}", None, tone, 35) + path(f"M{fx - 17:.1f} {fy - 34:.1f}H{fx + 15:.1f}V{fy - 20:.1f}Q{fx + 34:.1f} {fy - 18:.1f} {fx + 34:.1f} {fy:.1f}H{fx - 17:.1f}Z", shoe, shoe, 5)
    low = -62 if long else -92
    trunk = path(f"M-40 -196Q-36 -228 0 -230Q34 -228 38 -196L{46 if long else 42} {low}Q0 {low + 14} {-50 if long else -45} {low}Z", coat) + path(f"M-40 -196Q-36 -228 0 -230Q-22 -200 -22 {low + 7}Q-40 {low + 5} {-50 if long else -45} {low}Z", dark) + path(f"M22 -222Q32 -160 29 {low + 3}", None, dark, 5) + (rect(-47, -150, 90, 13, 5, dark) if long else rect(-46, low - 10, 90, 15, 7, trim))
    face = (path("M-30 -14C-56 10 -52 52 -34 70C-14 62 -8 40 -10 10Z", hair) if hair else "") + circle(0, 0, 37, skin) + circle(37, 5, 7, skin) + circle(16, -1, 5, "#22262E") + circle(7, 14, 7.5, "#EE8E7E") + path("M19 20Q26 24 31 18", None, "#A4553C", 4.5)
    cap = path("M-39 0C-46 -58 34 -64 38 -14Q0 -24 -39 0Z", hat)
    face += cap + clip(cap, path("M-50 4V-70H16Q-20 -44 -20 -4Z", "#000", fill_opacity=.14)) + path("M-39 -1Q-2 -24 39 -13", None, trim, 16) + circle(-8, -54, 15, trim)
    turned = put(face, 6, -262 - 32 * (head - 1), nod, head)
    neck = rect(-25, -240, 56, 24, 11, scarf) + path("M-20 -230L-34 -178H-12L-2 -226Z", mix(scarf, "#000000", .16))
    return put(legs + put(put(arm(-16, -204, rear, dark) + trunk + turned + neck + arm(-4, -200, front, mix(coat, "#FFFFFF", .13)), 0, 112), 0, -112, lean), x, y, 0, side * s, s)


@graphic("walking_reindeer", "Renifer", "nature", "loop", length=1.6, rest=.1, scale=.34, x=.24, y=.02, tags="renifer zwierzę zima poroże północ las święta")
def walking_reindeer(t):
    coat, dark, deep, pale = "#9A6B45", "#76502F", "#553720", "#F0E2CB"
    ground, bob = 560, 4 * wave(t, 2)
    def leg(x, hip, lag, front, tone):
        fx, fy, tilt = walk(t + lag, x - 4, ground, 44, 34)
        side = -1 if front else 1
        kx, ky = joint(x, hip + bob, fx, fy - 20, 86, 94, side)
        thigh = path(f"M{x - (17 if front else 30)} {hip - 24 + bob:.1f}Q{x + 32} {hip - 34 + bob:.1f} {x + 27} {hip + 14 + bob:.1f}L{kx + 11:.1f} {ky:.1f}H{kx - 11:.1f}Z", tone, tone, 8)
        return thigh + path(f"M{kx:.1f} {ky:.1f}L{fx:.1f} {fy - 18:.1f}", None, tone, 21) + put(path("M-13 -26H11L19 -2H-13Z", "#2B1C10", "#2B1C10", 5), fx, fy, tilt) + line(lerp(kx, fx, .72), lerp(ky, fy - 20, .72), fx, fy - 26, pale, 18)
    far = leg(204, 372, .5, False, dark) + leg(376, 372, .75, True, dark)
    near = leg(170, 372, .0, False, coat) + leg(344, 372, .25, True, coat)
    trunk = path("M122 304C126 262 176 254 236 262C300 268 336 256 366 232L420 262C424 326 408 380 372 398C316 412 230 402 178 400C138 392 118 350 122 304Z", coat) + path("M124 330C150 370 250 378 330 374C380 366 408 338 418 296C420 340 404 384 372 398C316 412 230 402 178 400C146 394 126 366 124 330Z", dark) + path("M150 280Q210 270 268 280", None, "#B98A60", 11)
    tail = put(path("M10 -8C-14 -30 -38 -12 -34 16Q-14 24 12 14Z", pale) + path("M10 -10C-10 -28 -28 -22 -36 -4Q-12 -8 10 2Z", dark), 128, 292, 10 * wave(t, 2, .2))
    def antler(tone, k): return path("M0 0C-22 -34 -62 -54 -66 -100C-68 -128 -48 -150 -26 -164M-58 -72Q-86 -80 -98 -106M-66 -108Q-88 -122 -92 -148M-46 -146Q-46 -168 -56 -180M-12 -18Q18 -34 26 -62M26 -62L46 -70M26 -62L20 -82", None, tone, 14 if k else 13)
    head = put(antler("#A98A5E", 0), 30, -52, 14) + path("M-6 -56C-30 -78 -54 -74 -62 -60C-44 -44 -24 -40 -4 -42Z", dark)
    head += path("M-10 -48C4 -72 46 -74 62 -50C82 -36 116 -26 128 -8C134 8 122 22 104 22C72 24 30 22 6 6C-10 -8 -18 -28 -10 -48Z", coat) + path("M128 -8C134 8 122 22 104 22C72 24 30 22 6 6Q60 10 96 2T128 -8Z", pale) + ellipse(120, -10, 15, 13, "#2B1C10") + circle(116, -14, 4, "#8A7058") + circle(46, -34, 7, "#1B120B") + circle(48, -36, 2.5, WHITE) + path("M34 -50Q46 -56 58 -48", None, dark, 6) + path("M108 12Q98 14 90 10", None, deep, 5)
    head += put(path("M0 6C-30 -14 -58 -8 -66 8C-46 24 -20 24 4 18Z", coat) + path("M-8 8C-28 -2 -44 -2 -54 8C-38 16 -22 16 -6 14Z", "#D9A98A"), 2, -46, 12 * max(0, wave(t, 1, .1)) ** 3) + put(antler("#D3B384", 1), 14, -56)
    nod = 5 * wave(t, 2, .15)
    hx, hy = 432, 196
    neck = path(f"M344 262C356 216 392 176 {hx - 10} {hy - 40}L{hx + 40} {hy + 14}C{hx + 14} {hy + 60} 440 330 392 366C366 350 336 306 344 262Z", coat) + path(f"M{hx + 24} {hy + 6}C{hx + 20} {hy + 60} 452 330 398 382C376 372 368 344 380 318C402 280 404 230 {hx - 4} {hy + 2}Z", pale) + "".join(path(d, None, "#D2BFA0", 6) for d in ("M428 246Q424 288 408 316", "M412 300Q408 336 396 360"))
    collar = path("M350 236Q392 268 442 268", None, RED, 19) + path("M350 236Q392 268 442 268", None, GOLD, 5) + circle(414, 284, 17, BRONZE) + circle(411, 281, 14, GOLD) + line(406, 288, 418, 288, "#4A2D12", 5)
    q = (t * 1 + .2) % 1
    breath = "".join(circle(568 + 46 * q + 15 * k, 212 - 12 * q - 8 * k, (9 + 13 * q) * (1 - .22 * k), "#E8F1FA", opacity=f"{.9 * sin(pi * q) ** .8:.2f}") for k in range(3))
    return svg(670, 670, group(back_plate(snow_ground(40, 610, 560), 6, .2) + far + tail + group(trunk, y=bob) + near + group(neck + collar + put(head, hx, hy, nod), y=bob) + back_plate(breath, 5, .22), y=62))


@graphic("snowman_family", "Rodzina lepi bałwana", "people", "loop", length=2, rest=.1, scale=.46, x=.12, y=.06, tags="rodzina bałwan lepić dzieci zabawa śnieg ferie")
def snowman_family(t):
    ground = 590
    lift = .5 + .5 * wave(t, 1)
    pat = max(0, sin(4 * pi * t))
    hop = max(0, sin(4 * pi * t + .6)) * 30
    ball = lambda x, y, r: circle(x, y, r, SNOW_SHADE) + clip(circle(x, y, r, "#000"), circle(x - r * .15, y - r * .16, r, SNOW))
    man = path("M334 372L270 334M294 348L290 318", None, WOOD_DARK, 10) + ball(388, 508, 88) + ball(388, 388, 62) + ball(388, 298, 46)
    man += "".join(circle(394, y, 7, "#22262E") for y in (376, 402, 428)) + circle(378, 288, 6, "#22262E") + circle(408, 288, 6, "#22262E") + "".join(circle(393 + 21 * cos(a), 300 + 19 * sin(a), 3.6, "#22262E") for a in (.4, 1, 1.57, 2.14, 2.74)) + path("M394 292L440 304Q444 308 438 310L392 306Z", "#F0812D")
    man += path("M350 330Q388 352 428 330Q436 340 428 350Q388 374 348 350Q342 340 350 330Z", FIR) + path("M404 350L428 346L438 408L412 412Z", FIR_LIGHT) + line(412, 396, 436, 392, GOLD, 7)
    hx, hy = 386 - 6 * lift, 262 - 34 * lift
    hat = put(path("M-34 -62Q0 -70 34 -62L30 0H-30Z", "#2A2F3A") + rect(-31, -22, 62, 17, 0, RED) + rect(-54, -8, 108, 15, 7, "#1A1E26") + path("M-26 -56L-22 -26H-12L-14 -58Z", "#4A5160"), hx, hy, -9 * lift)
    fs, ms, cs = 1.14, 1.06, .74
    fx, mx, cx = 262, 548, 684
    local = lambda x, y, px, s, side: ((x - px) / s * side, (y - ground) / s)
    father = warm_person(fx, ground, fs, 1, "#2E5E96", "#1F4470", "#3A4354", "#3D78B8", CREAM, GOLD, local(334 - 10 * pat, 398, fx, fs, 1), local(hx - 44, hy - 6, fx, fs, 1), nod=-9 - 4 * lift)
    mother = warm_person(mx, ground, ms, -1, RED, RED_DARK, "#33415F", CREAM, "#DCE6F0", FIR_LIGHT, local(452 + 34 * pat, 392 - 12 * pat, mx, ms, -1), local(440 + 26 * (1 - pat), 352, mx, ms, -1), hair="#7A4A2A", lean=5 - 3 * pat, long=True, skin="#EDBE9C")
    flap = 9 * sin(4 * pi * t + .6)
    child = warm_person(cx, ground - hop, cs, -1, GOLD, "#C48F3C", "#2F7D53", FIR_LIGHT, CREAM, RED, (92, -272 - flap), (-88, -276 + flap), head=1.22, feet=((-17 - hop * .3, 0), (19 + hop * .2, 0)))
    return svg(780, 520, group(back_plate(snow_ground(24, 756, ground - 4, 36), 6, .2) + ellipse(cx, ground + 8, 40 - hop * .5, 6, SNOW_SHADE) + back_plate(man, 6, .22) + father + hat + mother + child, y=-122))


@graphic("figure_skater", "Łyżwiarka", "people", "loop", length=2.4, rest=.5, scale=.34, x=.24, y=.03, tags="łyżwy łyżwiarstwo lodowisko taniec lód ferie jaskółka")
def figure_skater(t):
    q = inout(.5 - .5 * cos(2 * pi * t))
    flow = wave(t, 1, .1)
    red, red_dark, tights = "#D93444", "#A31E2F", "#EAB896"
    def polar(x, y, long, a): return x + long * sin(math.radians(a)), y - long * cos(math.radians(a))
    foot = (306, 548)
    hip = (lerp(300, 292, q), lerp(338, 346, q))
    lean = lerp(6, 66, q)
    chest = polar(*hip, 116, lean)
    head = polar(*chest, 58, lerp(4, 40, q))
    knee = (lerp(320, 306, q), 446)
    def skate(x, y, turn): return put(path("M-17 -48H15L18 -18Q42 -16 42 -2H-19Z", WHITE, WHITE, 5) + path("M-19 -9H42V-1H-19Z", "#C3CEDA") + path("M-13 0V10M30 0V10", None, "#8B99A9", 7) + path("M-29 12H40Q52 11 54 2", None, "#B9C5D2", 7) + path("M4 -40H15M5 -28H17", None, RED, 5), x, y, turn)
    a = lerp(206, 292, q)
    k2 = polar(*hip, 102, a + lerp(-14, 3, q))
    f2 = polar(*k2, 98, a + lerp(16, 1, q))
    free = path(smooth([hip, (lerp(hip[0], k2[0], .5), lerp(hip[1], k2[1], .5)), k2, f2]), None, "#D59F7D", 33) + skate(*polar(*f2, 22, a + lerp(16, 1, q)), a + lerp(16, 1, q) - 180)
    stand = path(f"M{hip[0]} {hip[1]}Q{knee[0]:.1f} {knee[1] - 40} {knee[0]:.1f} {knee[1]}L{foot[0]} {foot[1] - 40}", None, tights, 35) + skate(*foot, 0)
    def turned(p): return put(p, *hip, lean)
    skirt = turned(path(f"M-30 -34H30C44 -10 {70 + 5 * flow:.1f} 12 {82 + 6 * flow:.1f} {34 - 6 * flow:.1f}Q50 {28 + 8 * flow:.1f} 34 40Q12 28 -6 42Q-28 28 -44 {38 + 6 * flow:.1f}Q-62 24 {-86 + 5 * flow:.1f} {30 - 8 * flow:.1f}C-66 8 -44 -8 -30 -34Z", red) + path(f"M-30 -34H-8C-12 0 -30 22 -44 {38 + 6 * flow:.1f}Q-62 24 {-86 + 5 * flow:.1f} {30 - 8 * flow:.1f}C-66 8 -44 -8 -30 -34Z", red_dark) + path("M8 -24Q18 6 34 36M28 -24Q44 4 60 28", None, red_dark, 6))
    top = turned(path("M-30 -30C-24 -56 -38 -92 -36 -118Q-20 -136 0 -132Q22 -136 36 -116C38 -88 24 -56 30 -30Z", red) + path("M-30 -30C-24 -56 -38 -92 -36 -118Q-28 -128 -16 -131C-20 -90 -12 -60 -12 -30Z", red_dark) + rect(-31, -42, 62, 14, 6, GOLD) + "".join(star4(x, y, 9, LIGHT, .3) for x, y in ((8, -106), (20, -82), (6, -66))))
    sh1, sh2 = polar(*chest, 6, lean + 90), polar(*chest, -14, lean + 90)
    h1 = polar(*sh1, 104, lerp(112, 78, q) - 6 * flow)
    h2 = polar(*sh2, 104, lerp(248, 322, q) + 6 * flow)
    def arm(s, h, bend, tone):
        mx, my = (s[0] + h[0]) / 2, (s[1] + h[1]) / 2 + bend
        ax, ay = lerp(s[0], h[0], .82), lerp(s[1], h[1], .82) + bend * .35
        return path(f"M{s[0]:.1f} {s[1]:.1f}Q{mx:.1f} {my:.1f} {ax:.1f} {ay:.1f}", None, tone, 24) + path(f"M{ax:.1f} {ay:.1f}L{h[0]:.1f} {h[1]:.1f}", None, SKIN, 17)
    face = path(f"M-34 -6C-66 {-4 - 6 * flow:.1f} {-84 - 4 * q:.1f} {14 - 18 * q + 9 * flow:.1f} {-96 - 6 * q:.1f} {34 - 34 * q + 14 * flow:.1f}C{-70:.1f} {38 - 20 * q + 8 * flow:.1f} -48 26 -28 14Z", "#6B3F25") + circle(0, 0, 37, SKIN) + circle(37, 5, 6.5, SKIN) + path("M26 -30C4 -52 -40 -42 -40 0C-40 18 -34 28 -24 32C-14 20 -10 4 -6 -8C6 -10 20 -16 26 -30Z", "#7F4C2D") + circle(18, 0, 5, "#22262E") + circle(8, 14, 7.5, "#EE8E7E") + path("M19 20Q26 24 31 18", None, "#A4553C", 4.5) + circle(-37, -4, 10, RED)
    skull = put(rect(-13, 20, 26, 40, 9, SKIN_DARK), *head, lerp(4, 34, q)) + put(face, *head, lerp(0, 10, q))
    ice = ellipse(306, 576, 262, 30, "#9CC7EA") + ellipse(306, 572, 254, 25, "#D5EAF9")
    for i in range(6):
        u = (2 * t + i / 6) % 1
        far = min(1, 5 * u, 5 * (1 - u))
        y = (560, 584, 571, 590, 556, 578)[i]
        x = lerp(500, 112, u)
        ice += line(x - 24 * far, y, x + 24 * far, y, WHITE, 6 * far)
    spray = "".join(circle(282 - 78 * u, 556 - 34 * u + 44 * u * u, 7 * (1 - u) + 1, WHITE) for i in range(5) for u in [(3 * t + i / 5) % 1])
    return svg(620, 620, back_plate(ice, 6, .16) + arm(sh2, h2, -8, red_dark) + back_plate(free, 5, .18) + back_plate(stand + spray, 5, .18) + skirt + top + skull + arm(sh1, h1, 12, red))


@graphic("snow_plow", "Pług śnieżny", "travel", "loop", length=1.4, rest=.05, scale=.5, y=.1, tags="pług śnieg droga odśnieżanie zima pługopiaskarka drogowcy")
def snow_plow(t):
    orange, deep, bright = "#F07F22", "#C45E10", "#FFA04F"
    ground, bump = 420, 2.4 * wave(t, 3)
    road = path("M24 412H560V446H36Q24 446 24 434Z", "#3F4853") + rect(24, 412, 536, 7, 0, "#5B6673")
    road += clip(rect(40, 410, 500, 40, 0, "#000"), "".join(rect(40 + (i * 125 - 250 * t) % 625 - 90, 429, 62, 7, 3, "#E9EDF2") for i in range(5)))
    bank = "M556 450Q560 412 592 384Q612 350 648 356Q690 346 716 372Q752 366 776 392Q796 404 796 432Q796 450 776 450Z"
    piled = path(bank, SNOW_SHADE) + clip(path(bank, "#000"), group(path(bank, SNOW), y=-13) + "".join(circle(790 - (i * 62 + 248 * t) % 248, 418 + 9 * (i % 2), 9, "#D9E6F2") for i in range(4)))
    truck = rect(88, 344, 470, 34, 6, "#2F3743") + rect(546, 336, 38, 22, 5, "#2F3743")
    truck += path("M92 208H352L330 338H128Z", orange) + path("M106 286H339L330 338H128Z", deep) + rect(84, 196, 276, 20, 7, bright) + "".join(line(x, 226, x + (206 - x) * .12, 326, deep, 8) for x in (140, 184, 228, 272, 314)) + path("M104 198Q150 156 206 172Q270 146 344 198Z", "#E8EEF4") + path("M200 198Q260 158 344 198Z", "#C9D5E1")
    truck += path("M372 346V172Q372 152 392 152H476Q494 152 502 170L532 244L566 256Q576 260 576 272V346Z", orange) + path("M372 304H576V346H372Z", deep) + path("M448 170H474Q482 170 486 180L510 244H448Z", "#BFE0F5", "#2F3743", 7) + rect(392, 174, 42, 68, 5, "#BFE0F5", "#2F3743", 7) + path("M398 236L426 180M462 238V178", None, WHITE, 7, stroke_opacity=.7) + rect(396, 262, 24, 8, 4, "#2F3743") + line(442, 170, 442, 340, deep, 5) + rect(556, 276, 22, 28, 6, "#FFF1BF")
    truck += "".join(path(f"M{x} 304l16 0l-20 26l-16 0Z", WHITE) for x in (404, 440, 476, 512))
    on = [max(0, cos(2 * pi * (2 * t + k / 2))) for k in (0, 1)]
    lamps = "".join(rect(x - 17, 126, 34, 28, 9, mix("#B35A0C", "#FFC93A", v)) + rect(x - 21, 148, 42, 9, 4, "#2F3743") for x, v in ((408, on[0]), (462, on[1])))
    halo = "".join(glow(x, 138, 52, "#FFB12E", .8 * v) for x, v in ((408, on[0]), (462, on[1])) if v > .05)
    def wheel(x): return circle(x, 380, 45, "#1D2228") + circle(x, 380, 26, "#C7CFDA") + group("".join(circle(x + 16 * cos(a), 380 + 16 * sin(a), 4.5, "#5B6673") for a in (2 * pi * i / 5 for i in range(5))) + "".join(line(x + 38 * cos(a), 380 + 38 * sin(a), x + 45 * cos(a), 380 + 45 * sin(a), "#4A5360", 7) for a in (pi * i / 5 for i in range(10))), turn=288 * t, about=(x, 380)) + circle(x, 380, 8, "#5B6673")
    arches = "".join(path(f"M{x - 58} 366A58 58 0 0 1 {x + 58} 366Z", "#2F3743") for x in (152, 264, 494))
    blade = path("M566 344L616 330M566 368L612 380", None, "#5B6673", 15) + path("M604 262Q584 340 612 424L640 432Q616 344 648 262Z", "#FFC93A") + path("M604 262Q584 340 612 424L622 427Q598 342 620 262Z", "#D99712") + "".join(path(f"M{a} {b}l22 3l-3 24l-22 -4Z", "#22262E") for a, b in ((608, 288), (602, 336), (610, 384))) + line(612, 426, 644, 434, "#5B6673", 11)
    rng, spray = random.Random(8), ""
    for i in range(34):
        u, high, reach, r = (2 * t + rng.random()) % 1, rng.uniform(70, 230), rng.uniform(30, 150), rng.uniform(9, 24)
        spray += circle(638 + reach * u, 388 - high * u * (2 - 1.7 * u) * .9, r * (1 - u) ** .6 * min(1, u * 8 + .4), SNOW if i % 3 else "#E2ECF6")
    return svg(820, 480, road + halo + group(truck + lamps, y=bump) + arches + "".join(wheel(x) for x in (152, 264, 494)) + back_plate(piled, 7, .2) + blade + back_plate(spray, 6, .22))


@graphic("snow_fox", "Lis w śniegu", "nature", "loop", length=2.4, rest=.0, scale=.32, x=.26, y=.04, tags="lis zwierzę las śnieg zima rudy przyroda")
def snow_fox(t):
    fur, deep, bright, pale, sock = "#E2742B", "#B9551A", "#F2934A", "#FFF4E6", "#4A2A1E"
    sway, tilt = wave(t), 7 * wave(t, 1, .12)
    flick = 13 * sin(pi * seg(t, .5, .6)) + 9 * sin(pi * seg(t, .62, .7))
    shut = sin(pi * seg(t, .26, .36))
    # tail behind the body, its tip swings
    tx, ty = 470 + 20 * sway, 262 - 8 * sway
    tail = f"M330 500C420 520 470 470 {tx - 30:.1f} 400C{tx - 52:.1f} 350 {tx - 44:.1f} 290 {tx:.1f} {ty:.1f}C{tx + 52:.1f} 300 {tx + 62:.1f} 390 {tx + 26:.1f} 460C500 540 400 570 326 548Z"
    body = path(tail, fur) + clip(path(tail, "#000"), path(f"M{tx - 90:.1f} {ty - 20:.1f}H{tx + 90:.1f}V{ty + 78:.1f}L{tx + 40:.1f} {ty + 62:.1f}L{tx + 14:.1f} {ty + 92:.1f}L{tx - 14:.1f} {ty + 62:.1f}L{tx - 60:.1f} {ty + 86:.1f}Z", pale) + path(f"M330 560C420 560 500 520 {tx + 40:.1f} 330L560 400V600H330Z", deep, fill_opacity=.55))
    body += path("M176 548C146 470 164 370 214 316H326C378 370 396 470 366 548Z", fur) + path("M326 316C378 370 396 470 366 548H312C346 470 344 390 296 316Z", deep) + path("M214 322C196 372 220 452 270 474C320 452 344 372 326 322Z", pale) + path("M236 372L246 398M270 384V414M304 372L294 398", None, "#E6D3BC", 7)
    body += path("M222 420Q210 490 216 552H262Q266 490 264 448ZM318 420Q330 490 324 552H278Q274 490 276 448Z", bright) + path("M216 500Q214 530 214 556H262Q266 530 264 500ZM324 500Q326 530 326 556H278Q274 530 276 500Z", sock)
    def ear(side, turn): return put(path("M-42 34Q-48 -40 -28 -88Q22 -56 46 16Z", fur, fur, 8) + path("M-30 24Q-34 -26 -22 -60Q10 -36 26 12Z", "#5E3320") + path("M-22 24Q-24 -6 -12 -30Q4 -14 14 12Z", pale) + path("M-30 -54L-28 -88Q-8 -74 6 -58Q-12 -48 -30 -54Z", sock), side * -66 if side > 0 else 66, -84, turn, side, 1)
    head = ear(1, 0) + ear(-1, flick) + path("M0 -112C70 -112 118 -72 126 -14C104 -4 96 22 66 46C40 74 18 92 0 92S-40 74 -66 46C-96 22 -104 -4 -126 -14C-118 -72 -70 -112 0 -112Z", fur) + path("M0 -112C20 -112 38 -108 54 -102Q20 -60 0 -8Q-20 -60 -54 -102C-38 -108 -20 -112 0 -112Z", bright)
    head += path("M-126 -14C-90 -22 -46 -10 -28 26Q-14 40 0 40T28 26C46 -10 90 -22 126 -14C104 -4 96 22 66 46C40 74 18 92 0 92S-40 74 -66 46C-96 22 -104 -4 -126 -14Z", pale) + path("M-17 58Q0 50 17 58Q14 78 0 82Q-14 78 -17 58Z", "#22181A") + ellipse(-5, 62, 6, 3.5, "#7A6A6A") + path("M-22 84Q-10 94 0 84Q10 94 22 84", None, "#8A5A44", 6)
    for k in (-1, 1): head += ellipse(k * 48, -14, 14, 17 * (1 - .92 * shut), "#22181A") + (circle(k * 48 - 4, -20, 5, WHITE) if shut < .5 else "") + path(f"M{k * 30} {-38 + 5 * shut:.1f}Q{k * 48} {-48 + 5 * shut:.1f} {k * 66} {-34 + 5 * shut:.1f}", None, deep, 7)
    head += path("M-40 -112Q-30 -130 -6 -126Q18 -138 40 -112Q22 -100 0 -106Q-22 -98 -40 -112Z", SNOW) + path("M-38 -112Q-20 -104 0 -109Q22 -103 40 -112Q22 -96 0 -103Q-22 -95 -38 -112Z", SNOW_SHADE)
    snow = "M34 588C50 540 130 536 190 548Q270 524 350 546C430 530 540 540 558 588Q540 616 296 616T34 588Z"
    drift = path(snow, SNOW_SHADE) + clip(path(snow, "#000"), group(path(snow, SNOW), y=-12)) + path("M96 578Q130 570 160 574M410 580Q450 572 486 578", None, "#D5E3F1", 7)
    rng, flakes = random.Random(14), ""
    for i in range(9):
        q, x = (t + rng.random()) % 1, (44, 540, 90, 500, 130, 440, 66, 560, 400)[i]
        r = rng.uniform(7, 11) * min(1, 6 * q, 6 * (1 - q))
        flakes += circle(x + 12 * wave(t, 1, i * .3), lerp(40, 520, q), r, SNOW)
    return svg(592, 630, back_plate(flakes, 5, .28) + body + put(head, 270, 252, tilt) + back_plate(drift, 6, .2))


@graphic("aurora_forest", "Zorza polarna", "nature", "loop", length=2, scale=.6, y=-.04, animation=FADE, tags="zorza polarna noc niebo północ las gwiazdy")
def aurora_forest(t):
    frame = rect(20, 20, 760, 460, 34, "#000")
    sky = rect(20, 20, 760, 460, 0, "#0E1B3A") + rect(20, 210, 760, 270, 0, "#12264A") + rect(20, 300, 760, 180, 0, "#17335A")
    rng = random.Random(31)
    for i in range(30):
        x, y, r = rng.uniform(44, 756), rng.uniform(40, 270), rng.uniform(2.4, 4.4)
        sky += star4(x, y, 13, WHITE, .2) if i % 9 == 0 else circle(x, y, r, "#C9DCF2")
    def curtain(y0, tall, phase, foot, high, size, seed):
        """Upright rays of light that hang over a waving lower edge."""
        chance = random.Random(seed)
        body = f'<linearGradient id="ray{seed}" x1="0" y1="1" x2="0" y2="0"><stop offset="0" stop-color="{foot}" stop-opacity="0"/><stop offset=".07" stop-color="{foot}" stop-opacity=".62"/><stop offset=".4" stop-color="{high}" stop-opacity=".45"/><stop offset="1" stop-color="{high}" stop-opacity="0"/></linearGradient>'
        edge = lambda u: y0 + size * sin(2 * pi * (1.15 * u + phase) + 1.1 * sin(2 * pi * t)) + size * .45 * sin(2 * pi * (2.6 * u - t + phase))
        for i in range(38):
            u = i / 37
            x, w, lag = 10 + 780 * u, 44, chance.random()
            reach = tall * (.62 + .2 * sin(2 * pi * (3 * u + t + phase)) + .2 * chance.random() + .1 * sin(2 * pi * (t + lag)))
            y1, y2 = edge(u - .02), edge(u + .02)
            body += path(f"M{x - w / 2:.1f} {y1:.1f}L{x + w / 2:.1f} {y2:.1f}V{y2 - reach:.1f}L{x - w / 2:.1f} {y1 - reach:.1f}Z", f"url(#ray{seed})")
        return body
    sky += curtain(214, 176, .55, "#7E5FC0", "#5A3F9A", 24, 1) + curtain(304, 262, .1, "#8CF5B4", "#2FA98C", 34, 2)
    hills = path("M0 392Q120 330 240 366T480 340T800 372V500H0Z", "#21456B") + path("M0 392Q120 330 240 366T480 340T800 372V384Q640 340 480 354T240 380T0 406Z", "#3E7F92")
    trees = "".join(fir_tree(x, 446, h, "#12324A", "#1A4660", False) for x, h in ((70, 96), (128, 74), (226, 90), (290, 70), (392, 84), (462, 66), (560, 92), (640, 76), (706, 98), (756, 80)))
    snow = "M0 440Q140 416 300 434T560 430T800 424V500H0Z"
    front = path(snow, "#8FB8D6") + group(path(snow, "#CFE6F0"), y=9) + "".join(fir_tree(x, y, h, "#0C2336", "#143A4E") for x, y, h in ((96, 474, 170), (180, 478, 122), (612, 476, 138), (700, 474, 188)))
    return svg(800, 500, clip(frame, sky + hills + trees + front) + rect(20, 20, 760, 460, 34, None, "#0A1430", 6))


@graphic("chair_lift", "Wyciąg krzesełkowy", "travel", "loop", length=2.4, rest=.5, scale=.4, x=.2, tags="wyciąg narty stok ferie góry krzesełko kolejka")
def chair_lift(t):
    slope = lambda x: 150 - .16 * (x - 320)
    swing = 3.2 * wave(t)
    # the support passes by on the way up
    u = (t + .5) % 1
    px = lerp(570, 70, u)
    seen = min(1, 6 * u, 6 * (1 - u)) ** 1.5
    py = slope(px)
    wheels = "".join(circle(px + d, py + 15 - .16 * d, 14, "#2F3743") + circle(px + d, py + 15 - .16 * d, 6, "#C7CFDA") for d in (-42, -14, 14, 42))
    tower = group(path(f"M{px - 15:.1f} {py + 40:.1f}H{px + 15:.1f}L{px + 25:.1f} 560H{px - 25:.1f}Z", "#7C8A9A") + path(f"M{px + 3:.1f} {py + 40:.1f}H{px + 15:.1f}L{px + 25:.1f} 560H{px + 7:.1f}Z", "#5B6B80") + line(px - 52, py + 42, px + 52, py + 26, "#5B6B80", 19) + "".join(line(px - 13, y, px + 13, y, "#4A586B", 6) for y in range(240, 540, 44)) + wheels, opacity=seen) if seen > .02 else ""
    trees = ""
    for i in range(6):
        v = (t + i / 6) % 1
        size = min(1, 5 * v, 5 * (1 - v))
        x = lerp(612, 28, v)
        if size > .05: trees += fir_tree(x, 598 - .05 * (x - 320), (150, 108, 168, 120, 144, 104)[i] * size)
    ground = "M24 590Q60 566 200 578T440 566T616 562V600Q616 624 592 624H48Q24 624 24 600Z"
    hill = path(ground, SNOW_SHADE) + clip(path(ground, "#000"), group(path(ground, SNOW), y=14))
    cable = line(24, slope(24), 614, slope(614), "#22262E", 11) + line(24, slope(24) - 2, 614, slope(614) - 2, "#7C8A9A", 4)
    top = slope(320)
    def rider(x, coat, dark, trousers, helmet, glass, skis, lag):
        kick = 7 * wave(t, 1, lag)
        b = ""
        for k in (-1, 1): b += put(line(0, 0, 0, 78, trousers if k < 0 else mix(trousers, "#000000", .2), 33) + path("M-17 66H17L20 106H-20Z", "#D8DEE6", "#D8DEE6", 5) + line(-16, 84, 17, 84, "#7C8798", 6) + put(rect(-11, -7, 22, 116, 10, skis) + rect(-11, -7, 8, 116, 5, WHITE, fill_opacity=.45), 0, 100, k * -6), x + k * 21, 402, k * -3 + kick * (1 if k > 0 else -.6))
        b += path(f"M{x - 45} 298Q{x - 40} 268 {x} 266Q{x + 40} 268 {x + 45} 298L{x + 43} 410H{x - 43}Z", coat) + path(f"M{x + 45} 298L{x + 43} 410H{x + 12}Q{x + 26} 330 {x + 14} 267Q{x + 40} 270 {x + 45} 298Z", dark) + line(x, 280, x, 400, dark, 5)
        b += path(f"M{x - 38} 300Q{x - 54} 350 {x - 26} 374M{x + 38} 300Q{x + 54} 350 {x + 26} 374", None, mix(coat, "#FFFFFF", .13), 27) + circle(x - 22, 374, 15, "#22262E") + circle(x + 22, 374, 15, "#22262E")
        face = circle(0, 0, 36, SKIN) + path("M-9 20Q0 27 9 20", None, "#A4553C", 5) + path("M-40 2C-44 -56 44 -56 40 2Q20 -14 0 -14T-40 2Z", helmet) + path("M-39 -6Q0 -28 39 -6L36 12Q18 14 0 8Q-18 14 -36 12Z", "#22262E") + path("M-29 -5Q0 -19 29 -5L27 5Q13 6 0 1Q-13 6 -27 5Z", glass) + path("M-23 -26Q-13 -36 2 -36", None, WHITE, 6, stroke_opacity=.6)
        return b + rect(x - 24, 256, 48, 20, 9, GOLD if helmet != GOLD else CREAM) + put(face, x, 234, 5 * wave(t, 1, lag + .3))
    steel = "#4A586B"
    hanger = path(f"M320 {top}V{top + 58}M320 {top + 58}Q320 {top + 82} 296 {top + 82}H222Q198 {top + 82} 198 {top + 106}V430M320 {top + 58}Q320 {top + 82} 344 {top + 82}H418Q442 {top + 82} 442 {top + 106}V430", None, steel, 15)
    seat = rect(206, 300, 228, 24, 9, "#8A5A34") + rect(206, 344, 228, 24, 9, "#8A5A34") + rect(192, 396, 256, 28, 10, WOOD) + rect(192, 396, 256, 9, 5, WOOD_LIGHT)
    bar = path("M194 330Q194 392 214 392H426Q446 392 446 330", None, "#C7CFDA", 13) + circle(194, 328, 10, RED) + circle(446, 328, 10, RED)
    grip = rect(296, top - 17, 48, 32, 9, RED) + rect(296, top + 3, 48, 12, 6, RED_DARK) + circle(320, top - 2, 7, CREAM)
    chair = put(put(hanger + seat + rider(262, RED, RED_DARK, "#33415F", "#DCE6F0", "#F2A93B", "#2F7D53", 0) + rider(378, "#2E5E96", "#1F4470", "#5B4636", GOLD, "#7CC4FF", "#E0812D", .4) + bar, -320, -top), 320, top, swing)
    return svg(640, 640, back_plate(hill, 6, .18) + tower + trees + back_plate(cable, 4, .2) + chair + grip)


@graphic("borscht_bowl", "Barszcz z uszkami", "objects", "loop", length=2.4, scale=.32, x=.25, y=.08, tags="barszcz uszka wigilia zupa gorąca talerz potrawa")
def borscht_bowl(t):
    steam = ""
    for k, x0 in enumerate((196, 290, 384)):
        q = (t + k * .37) % 1
        points = [(x0 + 15 * sin(2 * pi * (i / 16 * .9 + q + k * .4)), 226 - 62 * q - i / 16 * 108, 11 * sin(pi * clamp(i / 16 * .96 + .02)) ** .7 + .5) for i in range(17)]
        steam += path(smooth([(x - w, y) for x, y, w in points]) + "L" + smooth([(x + w, y) for x, y, w in points][::-1])[1:] + "Z", "#E8EDF2", opacity=f"{sin(pi * q) * .95:.3f}")
    plate = ellipse(290, 494, 262, 44, "#C9D3DE") + ellipse(290, 486, 262, 43, "#F4F6F8") + ellipse(290, 486, 262, 43, None, RED, 5) + ellipse(290, 492, 176, 24, "#D5DDE6")
    shape = "M56 268C60 390 150 478 222 486H358C430 478 520 390 524 268Z"
    bowl = path(shape, "#F7F7F5") + clip(path(shape, "#000"), path("M430 260H540V500H300Q430 420 430 260Z", "#D3DCE6") + path("M40 330Q290 420 540 330V372Q290 462 40 372Z", RED) + path("M430 340L540 320V380L370 420Q414 380 430 340Z", RED_DARK) + "".join(put(path("M0 -14L12 0L0 14L-12 0Z", CREAM), x, 366 + 29 * (1 - ((x - 290) / 234) ** 2), 0) for x in range(80, 520, 42)) + path("M92 300Q104 352 126 386", None, WHITE, 12))
    bowl += ellipse(290, 268, 236, 72, "#C9D3DE") + ellipse(290, 264, 236, 70, "#FFFFFF") + ellipse(290, 270, 212, 58, "#D3DCE6")
    pool = ellipse(290, 278, 204, 50, "#8F1226")
    soup = pool + clip(ellipse(290, 278, 204, 50, "#000"), ellipse(262, 272, 190, 44, "#B01D34") + path("M110 268Q170 238 270 236", None, "#D94A5C", 8))
    for i, (x, y, r) in enumerate(((150, 286, 13), (208, 262, 9), (350, 250, 10), (420, 272, 14), (300, 316, 11), (392, 304, 8), (238, 312, 8), (446, 292, 7))): soup += ellipse(x + 6 * wave(t, 1, i * .2), y, r, r * .42, "#D65A4A", "#F0A070", 3)
    def dumpling(turn): return put(path("M-46 10C-54 -20 -28 -42 0 -42S54 -20 46 10Q26 26 0 24T-46 10Z", "#E0C08C") + path("M-46 8C-54 -20 -28 -42 0 -42S54 -20 46 8Q24 16 0 14T-46 8Z", "#F6E2B8") + path("M-34 2Q-30 -26 0 -28T34 2", None, "#DDB97F", 6) + path("M-19 14Q0 -10 19 14Q0 26 -19 14Z", "#E9CB95") + path("M-24 -30Q-12 -36 0 -36", None, "#FFF6DF", 6), 0, 0, turn)
    for i, (x, y, turn, s) in enumerate(((244, 262, -8, .86), (344, 268, 10, .88), (176, 290, -14, .94), (290, 304, 3, 1), (402, 298, 14, .92))):
        rise = 4.5 * wave(t, 1, i * .23)
        soup += ellipse(x, y + 17, 56 * s + rise, 12 * s, "#7C0E20") + put(dumpling(turn + 4 * wave(t, 1, i * .23 + .2)), x, y + rise, 0, s)
    herbs = "".join(put(path("M-9 0Q0 -8 9 0Q0 8 -9 0Z", c), x, y + 2 * wave(t, 1, x * .01), a) for x, y, a, c in ((128, 272, 20, FIR_LIGHT), (228, 300, -30, "#4FA070"), (346, 318, 40, FIR_LIGHT), (300, 244, 10, "#4FA070"), (448, 276, -20, FIR_LIGHT), (218, 238, 0, FIR_LIGHT)))
    return svg(580, 560, plate + bowl + soup + herbs + back_plate(steam, 8, .25))


@graphic("resolution_list", "Lista postanowień", "paper", "once", length=1.4, ways=("Odhacza", "Czyści"), scale=.32, x=.27, y=.02, tags="postanowienia nowy rok cele plan lista zmiana")
def resolution_list(t):
    sheet = rect(44, 60, 420, 556, 18, NAVY) + rect(60, 70, 398, 530, 8, "#D8C8A8") + rect(60, 66, 392, 526, 8, "#FFFBF2") + "".join(line(92, y, 420, y, "#E6DCC8", 5) for y in (276, 384, 492))
    rings = "".join(circle(x, 92, 11, "#D8C8A8") + path(f"M{x} 92V46", None, "#9AA7B6", 11) + path(f"M{x - 3} 88V48", None, "#E6ECF2", 4) for x in range(94, 440, 46))
    shoe = path("M-40 14V-24Q-28 -14 -14 -22L12 0Q40 2 42 18Z", RED) + path("M-40 -2Q-20 6 -8 -4L10 12H-40Z", RED_DARK) + path("M-44 22H44", None, "#2A2F3A", 11) + path("M-6 -8L4 -18M4 0L14 -10", None, CREAM, 5)
    book = path("M0 -24Q-20 -36 -42 -28V24Q-20 16 0 28Q20 16 42 24V-28Q20 -36 0 -24Z", "#2E5E96", "#2E5E96", 6) + path("M0 -20Q-18 -30 -36 -24V16Q-18 10 0 20Q18 10 36 16V-24Q18 -30 0 -20Z", CREAM) + path("M0 -20V20M-28 -12L-10 -9M-28 2L-10 5M10 -9L28 -12M10 5L28 2", None, "#A9946C", 4)
    apple = path("M0 -16C-14 -30 -40 -22 -38 6C-36 30 -14 42 0 34C14 42 36 30 38 6C40 -22 14 -30 0 -16Z", "#4FA84A") + path("M20 -21C34 -16 38 -6 38 6C36 30 14 42 0 34C24 30 32 6 20 -21Z", FIR_LIGHT) + path("M0 -14Q0 -30 9 -38", None, WOOD_DARK, 6) + path("M5 -28Q20 -46 34 -36Q24 -22 5 -28Z", "#7CC46A") + path("M-26 -6Q-24 -14 -16 -16", None, WHITE, 6)
    moon = circle(0, 0, 38, NAVY) + path("M10 -28A29 29 0 1 0 27 14A24 24 0 0 1 10 -28Z", LAMP) + star4(15, -7, 12, LIGHT, .25)
    body, tip, rows = "", (0, 0), (216, 324, 432, 540)
    for i, (y, icon) in enumerate(zip(rows, (shoe, book, apple, moon))):
        q = seg(t, .08 + .21 * i, .2 + .21 * i)
        body += put(icon, 128, y) + rect(192, y - 22, (128, 104, 134, 96)[i], 15, 7, "#5B6B84") + rect(192, y + 8, (88, 120, 72, 106)[i], 13, 6, "#C3CEDA") + circle(384, y, 31, mix("#FFFFFF", "#FFE9E4", q), mix("#9AA7B6", RED, q), 8)
        way = [(367, y - 1), (381, y + 15), (381 + 38 * seg(q, .35, 1), y + 15 - 47 * seg(q, .35, 1))] if q > .35 else [(367, y - 1), (367 + 14 * q / .35, y - 1 + 16 * q / .35)]
        if q > 0: body += path("M" + "L".join(f"{a:.1f} {b:.1f}" for a, b in way), None, RED, 14)
    head = star4(130, 138, 27, GOLD, .3) + rect(172, 127, 216, 22, 10, RED) + rect(172, 127, 216, 8, 4, "#EE6E78")
    spots = [(0, 446, 180)]
    for i, y in enumerate(rows): spots += [(.08 + .21 * i, 367, y - 1), (.122 + .21 * i, 381, y + 15), (.2 + .21 * i, 419, y - 32)]
    spots.append((1, 452, 566))
    for (a, x0, y0), (b, x1, y1) in zip(spots, spots[1:]):
        if a <= t <= b: tip = (lerp(x0, x1, seg(t, a, b)), lerp(y0, y1, seg(t, a, b)))
    pen = path("M0 0L-9 -26H9Z", GOLD) + path("M-13 -26H13V-150Q13 -166 0 -166T-13 -150Z", "#2E5E96") + path("M3 -26H13V-150Q13 -166 3 -166Z", "#1F4470") + rect(-14, -98, 28, 10, 2, GOLD) + rect(8, -150, 8, 48, 4, GOLD)
    return svg(580, 640, sheet + rings + head + body + put(pen, *tip, 34))


@graphic("winter_town", "Zaśnieżone miasteczko", "nature", "once", length=1.4, ways=("Zapala okna", "Gasi okna"), scale=.6, y=.1, animation=FADE, tags="miasteczko domy okna wieczór śnieg zima światła")
def winter_town(t):
    ground = 430
    order = random.Random(6)
    def window(x, y, w, h, frame, arch=False):
        late = order.uniform(.04, .82)
        on = inout(seg(t, late, late + .1))
        r = w / 2 if arch else 3
        return rect(x - 4, y - 4, w + 8, h + 8, r + 2, frame) + rect(x, y, w, h, r, mix("#1B2A48", "#FFC95C", on)) + (rect(x + 3, y + 3, w * .4, h * .4, 2, "#FFE9A8", opacity=f"{on:.2f}") if on and not arch else "") + line(x + w / 2, y + 2, x + w / 2, y + h - 2, frame, 4) + line(x + 2, y + h / 2, x + w - 2, y + h / 2, frame, 4) + rect(x - 6, y + h + 2, w + 12, 7, 3, SNOW)
    def house(x, w, h, wall, side, roof, floors, columns, chimney=0):
        top = ground - h
        b = rect(x + (w * .66 if chimney > 0 else w * .2), top - roof * .98, 22, roof * .8, 2, "#7A3F33") + rect(x + (w * .66 if chimney > 0 else w * .2) - 4, top - roof * .98 - 9, 30, 13, 6, SNOW) if chimney else ""
        b += path(f"M{x} {ground}V{top}L{x + w / 2} {top - roof}L{x + w} {top}V{ground}Z", wall) + path(f"M{x + w * .8:.1f} {ground}V{top - roof * .4:.1f}L{x + w} {top}V{ground}Z", side)
        for f in range(floors):
            for c in range(columns):
                step = w / columns
                if f == floors - 1 and c == columns // 2: b += rect(x + step * (c + .5) - 16, ground - 56, 32, 60, 4, WOOD_DARK) + rect(x + step * (c + .5) - 11, ground - 50, 22, 18, 3, "#E8C27A") + circle(x + step * (c + .5) + 9, ground - 24, 3, GOLD)
                else: b += window(x + step * (c + .5) - 13, top + 12 + f * 56, 26, 34, CREAM)
        if roof > 70: b += window(x + w / 2 - 10, top - roof * .42, 20, 26, CREAM, True)
        e, drop = 14, 13
        cap = f"M{x - e} {top + 9}L{x + w / 2} {top - roof - 15}L{x + w + e} {top + 9}Q{x + w + e + 2} {top + 22} {x + w + 2} {top + 20}L{x + w / 2} {top - roof + drop + 5}L{x - 2} {top + 20}Q{x - e - 2} {top + 22} {x - e} {top + 9}Z"
        return b + path(cap, SNOW_SHADE, SNOW_SHADE, 6) + group(path(cap, SNOW, SNOW, 4), x=-1, y=-6)
    rear = "".join(fir_tree(x, ground + 4, h) for x, h in ((58, 150), (786, 168), (742, 120), (330, 170)))
    town = house(96, 122, 122, "#B9563F", "#97402D", 72, 2, 2, 1) + house(566, 132, 176, "#3F6E8E", "#2E5570", 78, 3, 3, -1)
    # church in the middle
    tower = rect(414, 176, 74, 258, 2, "#E8DCC4") + rect(466, 176, 22, 258, 2, "#CDBD9E") + path("M404 180L451 62L498 180Z", "#5C6F86") + path("M451 62L498 180H470Z", "#46586E") + path("M404 184L426 126Q436 140 446 124Q456 140 468 122L498 184Q486 192 474 183Q462 193 451 184Q438 193 427 184Q414 192 404 184Z", SNOW) + line(451, 34, 451, 64, GOLD, 6) + line(441, 45, 461, 45, GOLD, 6) + circle(449, 222, 21, CREAM) + circle(449, 222, 17, "#2A3550") + path("M449 222V210M449 222L457 226", None, WHITE, 4) + window(438, 262, 24, 46, "#F7EFDD", True) + window(438, 336, 24, 40, "#F7EFDD", True)
    town += tower + house(232, 150, 156, "#D9A24E", "#B98238", 84, 3, 3, 1) + house(482, 100, 104, "#8E4A5C", "#713546", 60, 2, 2, 1) + house(682, 104, 112, "#C97B4A", "#A86236", 64, 2, 2, -1)
    lit = inout(seg(t, .1, .24))
    lamps = "".join((glow(x, 356, 42, LAMP, .85 * lit) if lit else "") + line(x, 366, x, 446, "#232B3B", 8) + path(f"M{x - 12} 344H{x + 12}L{x + 8} 368H{x - 8}Z", mix("#50607A", "#FFE08A", lit)) + path(f"M{x - 17} 345L{x} 328L{x + 17} 345Z", "#232B3B") + path(f"M{x - 13} 338Q{x} 318 {x + 13} 338Z", SNOW) for x in (226, 600))
    snow = "M24 470Q24 430 90 432Q200 416 330 432Q470 420 600 432Q740 418 800 436Q826 446 826 470Q826 492 800 492H50Q24 492 24 470Z"
    front = path(snow, SNOW_SHADE) + clip(path(snow, "#000"), group(path(snow, SNOW), y=-12) + "".join(ellipse(x, 456, 46, 9, mix("#DCE8F4", "#FFE3A6", lit)) for x in (226, 600)))
    return svg(850, 510, back_plate(rear + town, 6, .16) + back_plate(front, 6, .18) + lamps + fir_tree(420, 462, 92) + fir_tree(816, 470, 84))


@graphic("knitted_sweater", "Dziergany sweter", "objects", "once", length=1.4, ways=("Dzierga się", "Pruje się"), scale=.34, x=.24, y=.05, tags="sweter wełna druty dziergać ciepło ubranie prezent")
def knitted_sweater(t):
    p = seg(t, .02, .86)
    done = seg(t, .86, .97)
    level = lerp(548, 64, p)
    shape = "M232 84Q300 116 368 84L424 104C480 122 508 170 522 236L562 420L486 440L448 300V550H152V300L114 440L38 420L78 236C92 170 120 122 176 104Z"
    size, tones = 22, {}
    tree = ("...x...", "..xxx..", ".xxxxx.", "..xxx..", ".xxxxx.", "xxxxxxx")
    for row in range(26):
        y = 548 - row * size
        if y < level - size: break
        for k in range(26):
            x = 14 + k * size + size / 2
            color = RED
            if row in (6, 15): color = CREAM if k % 2 else RED
            elif row in (7, 14): color = CREAM
            elif 8 <= row <= 13:
                color = FIR if tree[13 - row][(k + 1) % 7] == "x" else CREAM
            elif row in (17, 19) and k % 4 == (0 if row == 17 else 2): color = GOLD
            elif row < 2: color = RED_DARK
            tones[color] = tones.get(color, "") + f"M{x - 9} {y - 17}L{x} {y - 5}L{x + 9} {y - 17}"
    wool = rect(0, 0, 600, 560, 0, "#6B0F1B") + "".join(path(d, None, c, 11) for c, d in tones.items())
    wool += path("M448 300V560M152 300V560", None, "#000", 13, opacity=".28") + path("M600 0V600H420Q440 300 380 80Z", "#000", opacity=".14")
    knit = clip(rect(0, level, 600, 600, 0, "#000"), clip(path(shape, "#000"), wool))
    ribs = lambda d, w: path(d, None, RED_DARK, w)
    cuffs = "".join(line(160 + 20 * i, 520, 160 + 20 * i, 548, "#5E0F19", 6) for i in range(15)) + ribs("M46 404L114 422M554 404L486 422", 24)
    cuffs = clip(rect(0, level, 600, 600, 0, "#000"), cuffs)
    neck = path("M234 84Q300 118 366 84", None, RED_DARK, 25) + path("M238 78Q300 110 362 78", None, "#DD3A48", 8) if done else ""
    # the needles work along the edge, the thread comes from the ball
    beat = sin(9 * pi * p)
    half = 250 if level > 300 else lerp(120, 236, seg(level, 90, 240))
    needles_ = ""
    if done < 1:
        wide = 1 - done
        stick = lambda tip: line(-150, 0, 122, 0, WOOD, 13) + line(-146, -3, 118, -3, WOOD_LIGHT, 4) + path("M120 -6L146 0L120 6Z", tip) + circle(-154, 0, 14, GOLD)
        needles_ = "".join(line(x, level + 3, x, level - 9, RED, 9) for x in range(int(300 - half * .8), int(300 + half * .8), 22) if level < 540 or 150 < x < 450)
        needles_ += put(stick(WOOD_DARK), 236, level - 8, 8 + 7 * beat, 1.15) + put(stick(WOOD_DARK), 364, level - 8, -8 + 7 * beat, -1.15, 1.15)
        needles_ = group(needles_, y=-26 * done, opacity=wide)
    r = lerp(62, 34, p)
    bx, by = 612, 566 - r
    end = (330 + 60 * beat, level - 4) if done < 1 else (0, 0)
    yarn = path(f"M{bx - r * .4:.1f} {by - r * .8:.1f}C{bx - 10:.1f} {lerp(by - 90, level + 30, .5):.1f} {bx - 20:.1f} {max(30, level - 60):.1f} {end[0]:.1f} {end[1]:.1f}", None, RED, 8, opacity=f"{1 - done:.2f}") if done < 1 else path(f"M{bx - r * .6:.1f} {by + r * .7:.1f}Q{bx - 60} 572 {bx - 88} 560", None, RED, 8)
    ball = circle(bx, by, r, RED) + clip(circle(bx, by, r, "#000"), group("".join(path(f"M{bx - r} {by + k * r * .4 - 6:.1f}Q{bx} {by + k * r * .4 - 24:.1f} {bx + r} {by + k * r * .4:.1f}", None, RED_DARK, 6) for k in range(-2, 4)), turn=-540 * p, about=(bx, by)) + path(f"M{bx + r * .2:.1f} {by - r}Q{bx + r * .7:.1f} {by} {bx} {by + r}H{bx + r}V{by - r}Z", "#000", opacity=".15")) + path(f"M{bx - r * .62:.1f} {by - r * .3:.1f}Q{bx - r * .5:.1f} {by - r * .62:.1f} {bx - r * .2:.1f} {by - r * .7:.1f}", None, "#EE6E78", 7)
    return svg(700, 590, knit + cuffs + neck + yarn + needles_ + ball)


@graphic("snowball_fight", "Bitwa na śnieżki", "people", "once", length=1.4, rest=.44, scale=.52, x=.08, y=.08, animation=FADE, tags="śnieżki dzieci zabawa śnieg ferie rzucać bitwa")
def snowball_fight(t):
    ground, s = 470, 1.02
    def throw(q):
        """Hand of the thrower: back and up, over the head, forward and down."""
        a = lerp(-52, -78, out(seg(q, 0, .4))) if q < .4 else lerp(-78, 100, inout(seg(q, .4, .72))) if q < .72 else lerp(100, 128, seg(q, .72, 1))
        return -4 + 108 * sin(math.radians(a)), -200 - 108 * cos(math.radians(a))
    qa, qb = seg(t, 0, .42), seg(t, .26, .72)
    hit_b, hit_a = seg(t, .58, .98), seg(t, .84, 1)
    def shake(h): return sin(pi * min(1, h * 1.4)) * 13
    ax, bx = 172, 648
    ha, hb = throw(qa), throw(qb)
    tip = lambda q: lerp(-7, 10, inout(seg(q, .3, .75)))
    lean_a, lean_b = tip(qa) - shake(hit_a), tip(qb) * (1 - seg(hit_b, 0, .2)) - shake(hit_b)
    step = 16 * seg(qa, .35, .7)
    a = warm_person(ax, ground, s, 1, RED, RED_DARK, "#33415F", GOLD, CREAM, FIR_LIGHT, ha, (52, -168 + 26 * qa), lean=lean_a, feet=((-34, 0), (26 + step, 0)), head=1.18)
    b = warm_person(bx, ground, s, -1, "#2E5E96", "#1F4470", "#5B4636", FIR_LIGHT, "#DCE6F0", RED, hb, (50, -170 + 22 * qb), lean=lean_b, feet=((-32, 0), (28, 0)), hair="#8A5A34", head=1.18, skin="#EDBE9C")
    ball = lambda x, y, r: circle(x, y, r, SNOW_SHADE) + circle(x - 3, y - 4, r * .8, SNOW)
    snow = ""
    def world(px, side, q):
        """The ball in the hand, which leans with the body."""
        (x, y), a = throw(q), math.radians(tip(q))
        x, y = x + 5, y + 104
        return px + side * s * (x * cos(a) - y * sin(a)), ground + s * (x * sin(a) + y * cos(a) - 112)
    for px, side, q, go, land, goal in ((ax, 1, qa, .245, .58, (bx - 34, 300)), (bx, -1, qb, .53, .84, (ax + 34, 296))):
        start = world(px, side, .583)
        if t < go: snow += ball(*world(px, side, q), 20)
        elif t < land:
            u = seg(t, go, land)
            x, y = lerp(start[0], goal[0], u), lerp(start[1], goal[1], u) - 90 * u * (1 - u) * 2
            snow += "".join(circle(x - side * (24 + 17 * k), y + (4 * k - 8) * (1 - 2 * u) * -1, 9 - 2 * k, SNOW) for k in range(3) if u > .08 * (k + 1)) + ball(x, y, 21)
        else:
            u = seg(t, land, land + .36)
            for i in range(13):
                w = 2 * pi * i / 13
                far = (56 + 26 * (i % 3)) * out(u)
                r = (13 - 3 * (i % 3)) * (1 - seg(u, .5, 1))
                if r > .5: snow += circle(goal[0] + far * cos(w), goal[1] + far * sin(w) * .85 + 90 * u * u, r, SNOW)
            snow += put(path("M-26 0Q-30 -18 -12 -22Q0 -34 14 -22Q32 -18 26 0Q32 18 12 22Q0 32 -14 22Q-30 18 -26 0Z", SNOW), *goal, 0, min(1, .4 + 3 * u))
    piles = "".join(ball(x, y, 20) for x, y in ((398, 468), (436, 470), (417, 440)))
    return svg(820, 440, group(back_plate(snow_ground(24, 796, ground - 6, 36) + piles, 6, .2) + a + b + back_plate(snow, 6, .28), y=-72))
