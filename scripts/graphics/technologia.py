"""Technologia i AI: phones, windows, safety, sound machinery – cool slate bodies, cyan light, violet as the main colour."""
import random

from .kit import *

GRAPHICS, graphic = catalogue()

INK, NIGHT, SLATE, STEEL, MIST = "#0E1320", "#1E2740", "#4A5878", "#7586A8", "#C3CEE2"
WHITE, CYAN, VIOLET, DEEP = "#F7F7F5", "#4DE1FF", "#8B6CFF", "#5B3FD1"
GREEN, LIME, RED, AMBER, ORANGE = "#34C759", "#C6F135", "#FF4B4B", "#FEBC2E", "#FF7A33"
SKIN, SKIN_DARK, NAIL = "#E8B08A", "#C98A63", "#F7D3BC"
STILL = {"entrance": "fade", "loop": "none", "exit": "fade", "length": 0.4, "strength": 1}


# MARK: Shared pieces

def tick(x, y, size, color, part=1.0, width=24):
    return drawn(f"M{x - .5 * size:.1f} {y + .02 * size:.1f}L{x - .14 * size:.1f} {y + .38 * size:.1f}L{x + .5 * size:.1f} {y - .34 * size:.1f}", part, color, width)


def phone(x, y, w, h, content, screen=INK):
    """A phone from the front: slate body, side keys, screen with a small camera island."""
    glass = rect(x + 14, y + 14, w - 28, h - 28, 32, screen)
    return (rect(x + w - 6, y + h * .27, 14, h * .16, 6, STEEL) + rect(x, y, w, h, 46, SLATE) + path(f"M{x + 7} {y + h * .55}V{y + 46}Q{x + 7} {y + 7} {x + 46} {y + 7}H{x + w * .55}", None, STEEL, 6)
            + glass + clip(glass, content) + rect(x + w / 2 - 30, y + 26, 60, 15, 7.5, "#000000"))


def handset(x, y, scale, color, turn=0.0):
    return group(path("M-31 6C-20 -13 20 -13 31 6", None, color, 17) + rect(-44, -2, 27, 25, 9, color) + rect(17, -2, 27, 25, 9, color), x, y, turn, scale=scale)


def bell(x, y, scale, color, turn=0.0, clapper=None):
    ring = path("M-40 26C-28 14 -30 -4 -28 -16C-25 -36 -14 -44 0 -44C14 -44 25 -36 28 -16C30 -4 28 14 40 26Z", color, color, 8) + circle(0, -50, 8, color)
    whole = group(group(circle(0, 39, 11, clapper or color), turn=-turn * 1.6, about=(0, -40)) + ring, turn=turn, about=(0, -50))
    return group(whole, x, y, scale=scale)


def leaf(x, y, w, h, color=WHITE, lines=MIST, mark=None):
    """A file card with a folded corner."""
    fold = w * .3
    body = path(f"M{x + 12} {y}H{x + w - fold}L{x + w} {y + fold}V{y + h - 12}Q{x + w} {y + h} {x + w - 12} {y + h}H{x + 12}Q{x} {y + h} {x} {y + h - 12}V{y + 12}Q{x} {y} {x + 12} {y}Z", color)
    body += path(f"M{x + w - fold} {y}V{y + fold - 10}Q{x + w - fold} {y + fold} {x + w - fold + 10} {y + fold}H{x + w}Z", mark or lines)
    for i, part in enumerate((.36, .64, .5)):
        body += rect(x + w * .16, y + h * (.24 + .21 * i) + (0 if i else -4), w * part, 13, 6.5, lines)
    return body


def spark(x, y, r, color, turn=0.0):
    k = r * .16
    return group(path(f"M0 {-r}Q{k} {-k} {r} 0Q{k} {k} 0 {r}Q{-k} {k} {-r} 0Q{-k} {-k} 0 {-r}Z", color, color, r * .08), x, y, turn)


# MARK: Phones and computers

@graphic("phone_ringing", "Telefon dzwoni", "screens", "loop", rest=.12, tags="telefon dzwoni połączenie komórka smartfon", scale=.24, x=.31)
def phone_ringing(t):
    shake = sum(sin(pi * seg(t, a, a + .36)) * sin(2 * pi * 4 * seg(t, a, a + .36)) for a in (0, .5))
    jump = sum(abs(sin(2 * pi * seg(t, a, a + .36))) for a in (0, .5))
    screen = (circle(250, 158, 47, NIGHT) + circle(250, 143, 18, MIST) + path("M218 186C220 160 280 160 282 186Q250 206 218 186Z", MIST) + rect(202, 224, 96, 17, 8.5, WHITE) + rect(219, 253, 62, 12, 6, STEEL)
              + circle(206, 372, 35, RED) + handset(206, 370, .58, WHITE) + circle(294, 372 - 20 * jump, 35, GREEN) + handset(294, 372 - 20 * jump, .58, WHITE, -135))
    arcs = ""
    for k in (0, 1):
        for phase in (0, .5):
            u = (t * 2 + phase * .8 + .3) % 1
            r, strength = 128 + 78 * u, clamp(min(u * 5, (1 - u) * 3))
            a, side = .5, 1 if k else -1
            arcs += path(f"M{250 + side * r * cos(a):.1f} {240 - r * sin(a):.1f}A{r:.1f} {r:.1f} 0 0 {k} {250 + side * r * cos(a):.1f} {240 + r * sin(a):.1f}", None, CYAN, 20, opacity=f"{strength:.2f}")
    return svg(500, 500, back_plate(arcs, 12) + group(phone(144, 38, 212, 424, screen), turn=5 * shake, about=(250, 250)))


@graphic("phone_notification", "Powiadomienie", "screens", "once", tags="powiadomienie telefon wiadomość dzwonek alert", scale=.24, x=.31)
def phone_notification(t):
    colors = (VIOLET, SLATE, CYAN, SLATE, GREEN, SLATE, AMBER, SLATE, VIOLET, SLATE, CYAN, SLATE)
    apps = "".join(rect(141 + i % 3 * 79, 202 + i // 3 * 80, 60, 60, 17, c) for i, c in enumerate(colors[:9]))
    y = lerp(-110, 62, back(seg(t, .1, .5), .9)) if t > .1 else -110
    ring = 24 * sin(2 * pi * 2.5 * seg(t, .42, .8)) * (1 - seg(t, .42, .8))
    card = rect(127, y, 246, 112, 28, WHITE) + rect(143, y + 18, 76, 76, 21, VIOLET) + bell(181, y + 57, .58, WHITE, ring) + rect(236, y + 34, 112, 16, 8, INK) + rect(236, y + 64, 78, 14, 7, "#A9B5CC")
    pop = back(seg(t, .5, .68), 1.7) if t > .5 else 0
    badge = group(circle(0, 0, 33, RED) + label(0, 14, "1", 40, WHITE), 372, y + 8, scale=pop) if pop else ""
    return svg(500, 500, phone(106, 24, 288, 536 - 84, apps + rect(120, 38, 260, 424, 0, INK, opacity=f"{.35 * seg(t, .1, .4):.2f}") + card) + badge)


@graphic("phone_scroll", "Przewijanie telefonu", "screens", "loop", rest=.2, tags="przewijanie telefon media społecznościowe kciuk uzależnienie", scale=.25, x=.31)
def phone_scroll(t):
    u, turn = t * 2 % 1, int(t * 2) % 2
    moved = (turn + inout(seg(u, .1, .6))) * 218
    feed = ""
    for k in range(-1, 4):
        y, kind = 62 + k * 218 - moved, k % 2
        feed += circle(158, y + 14, 14, (VIOLET, AMBER)[kind]) + rect(182, y + 7, 78, 14, 7, STEEL)
        frame = rect(142, y + 38, 184, 152, 16, ("#2F6BFF", "#FF8A5C")[kind])
        view = circle(282, y + 78, 19, "#FFE08A") + poly([(142, y + 190), (142, y + 152), (196, y + 100), (246, y + 152), (276, y + 126), (326, y + 166), (326, y + 190)], "#123A9C") if not kind else ellipse(234, y + 118, 52, 30, INK) + circle(234, y + 118, 34, WHITE) + circle(234, y + 118, 17, INK)
        if kind: view = rect(180, y + 88, 108, 72, 16, INK) + rect(212, y + 76, 44, 20, 8, INK) + circle(234, y + 124, 27, WHITE) + circle(234, y + 124, 14, "#2F6BFF")
        feed += frame + clip(frame, view)
    swipe = inout(seg(u, .06, .42)) * (1 - inout(seg(u, .55, .98)))
    lifted = sin(pi * seg(u, .5, 1))
    fingers = "".join(rect(100 - e, 226 + i * 47, 62, 41, 20, SKIN) for i, e in enumerate((0, 6, 4, -4)))
    palm = path("M330 226C380 236 404 290 420 340L456 408L372 468C330 440 300 420 292 380Z", SKIN)
    thumb = path("M-42 26C-46 -30 -31 -62 -30 -104C-31 -132 -30 -152 -25 -166C-18 -188 18 -188 25 -166C31 -150 32 -130 30 -106C30 -64 34 -24 32 22C24 50 -30 54 -42 26Z", SKIN)
    thumb += path("M-15 -146C-15 -178 15 -178 15 -146Q0 -138 -15 -146Z", NAIL) + path("M-13 -88Q0 -82 13 -88M-10 -74Q0 -69 10 -74", None, SKIN_DARK, 6)
    cuff = group(rect(-64, 0, 128, 62, 16, VIOLET) + rect(-64, 0, 128, 20, 10, DEEP), 410, 420, -36)
    device = phone(118, 24, 232, 452, feed)
    base = path("M348 296C392 300 412 336 430 366L456 408L380 462C350 452 336 420 338 388Z", SKIN)
    return svg(500, 510, palm + device + fingers + base + group(thumb, 384, 372, lerp(-68, -38, swipe), scale=1 + .05 * lifted) + cuff)


@graphic("laptop_open", "Laptop się otwiera", "screens", "once", tags="laptop komputer otwieranie praca ekran", ways=("Otwiera się", "Zamyka się"), scale=.28, x=.28)
def laptop_open(t):
    a = lerp(4, 98, inout(seg(t, .08, .62)) if t < .62 else 1) * pi / 180
    hinge, near = 362, 78 * cos(a)
    top, half = hinge + near - 312 * sin(a), 226 + near * .32
    lit = inout(seg(t, .62, .8))
    deck = path("M74 362H526L560 440Q562 448 552 448H48Q38 448 40 440Z", MIST) + path("M40 440H560Q560 466 536 466H64Q40 466 40 440Z", STEEL) + rect(258, 440, 84, 11, 5, SLATE)
    keys = "".join(path(f"M{300 - w} {y}H{300 + w}", None, SLATE, 13, stroke_dasharray="17 18.5", stroke_linecap="butt") for y, w in ((378, 186), (394, 194), (410, 202)))
    deck += keys + path("M250 422H350L354 436H246Z", "#9AA8C4")
    corners = [(300 - half, top), (300 + half, top), (526, hinge), (74, hinge)]
    if top > hinge - 6:
        lid = poly(corners, SLATE, SLATE, 22) + ellipse(300, (top + hinge) / 2, 22, max(3, abs(top - hinge) * .16), MIST)
    else:
        inner = [(300 - half + 16, top + (hinge - top) * .055), (300 + half - 16, top + (hinge - top) * .055), (506, hinge - (hinge - top) * .07), (94, hinge - (hinge - top) * .07)]
        lid = poly(corners, SLATE, SLATE, 22) + poly(inner, INK, INK, 8)
        if lit:
            picture = rect(80, 50, 440, 300, 0, "#4B32B8") + circle(410, 128, 38, "#FFE08A") + poly([(80, 350), (80, 270), (190, 170), (285, 262), (360, 206), (520, 330), (520, 350)], CYAN) + poly([(80, 350), (190, 170), (240, 218), (170, 350)], "#2BB6D6")
            lid += group(clip(poly(inner, "#000", "#000", 8), picture), opacity=lit)
    return svg(600, 500, deck + lid if top > hinge - 6 else lid + deck)


# MARK: Artificial intelligence

@graphic("robot_head", "Głowa robota", "objects", "loop", tags="robot sztuczna inteligencja ai bot asystent", scale=.22, x=.32)
def robot_head(t):
    look = 22 * (inout(seg(t, .08, .2)) - 2 * inout(seg(t, .4, .55)) + inout(seg(t, .8, .92)))
    lid = 1 - .92 * max(sin(pi * seg(t, .27, .38)), sin(pi * seg(t, .66, .77)))
    lamp = .5 + .5 * cos(2 * pi * 2 * t)
    body = glow(250, 62, 58, CYAN, .7 * lamp) + line(250, 80, 250, 130, STEEL, 20) + circle(250, 62, 25, mix("#2A7E92", CYAN, lamp)) + rect(204, 112, 92, 34, 14, SLATE)
    for side in (0, 1): body += rect(26 + side * 398, 230, 50, 116, 22, DEEP) + rect(52 + side * 356, 206, 40, 164, 18, SLATE)
    body += rect(74, 130, 352, 316, 88, WHITE) + clip(rect(74, 130, 352, 316, 88, WHITE), rect(74, 392, 352, 60, 0, "#C9CFDC")) + rect(110, 178, 280, 178, 64, INK)
    for x in (188, 312): body += group(circle(0, 0, 37, CYAN) + circle(-11, -12, 11, WHITE), x + look, 258, stretch=(1, lid))
    body += path("M222 318Q250 338 278 318", None, CYAN, 13) + "".join(line(x, 398, x, 418, SLATE, 12) for x in (202, 226, 250, 274, 298))
    return svg(500, 500, body)


@graphic("brain_circuit", "Mózg AI", "objects", "loop", rest=.3, tags="mózg ai sztuczna inteligencja myślenie sieć neuronowa", scale=.24, x=.32)
def brain_circuit(t):
    half = "M238 78C214 34 146 42 134 88C92 86 66 126 80 164C36 182 28 244 62 272C36 312 58 366 104 372C108 424 170 446 204 418C222 408 238 392 238 366Z"
    left = path(half, "#F58FB4", "#F58FB4", 14) + path("M134 90C136 118 158 128 178 118M82 164C104 156 126 168 130 188M236 150C206 146 190 164 196 186C200 206 180 216 164 208M62 272C82 256 110 262 116 282M236 250C212 240 188 252 186 274C184 294 160 300 146 290M106 372C104 346 122 330 142 338M236 338C214 328 194 338 192 358C190 374 176 382 164 376", None, "#C2527F", 14)
    right = group(path(half, INK, SLATE, 20), 500, 0, stretch=(-1, 1))
    tracks = [((272, 118), (320, 118), (352, 90)), ((272, 178), (334, 178), (374, 138)), ((272, 238), (400, 238), (424, 214)), ((272, 298), (372, 298), (400, 326)), ((272, 352), (322, 352), (358, 388))]
    lines = lights = ""
    for i, points in enumerate(tracks):
        lines += path("M" + "L".join(f"{x} {y}" for x, y in points), None, "#2F8FB0", 11)
        u = (t + (i * .37) % 1) % 1
        lengths = [math.dist(points[0], points[1]), math.dist(points[1], points[2])]
        way = clamp(u / .6) * sum(lengths)
        k = 0 if way <= lengths[0] else 1
        part = (way - (lengths[0] if k else 0)) / lengths[k]
        x, y = lerp(points[k][0], points[k + 1][0], part), lerp(points[k][1], points[k + 1][1], part)
        lit = seg(u, .55, .62) * (1 - seg(u, .8, 1))
        lights += circle(*points[2], 17, mix("#2F8FB0", CYAN, lit)) + circle(*points[2], 7 + 3 * lit, mix(INK, WHITE, lit))
        if u < .6: lights += circle(x, y, 12, WHITE, opacity=f"{min(1, u * 12):.2f}")
    return svg(500, 470, group(left + right + lines + lights, 2, 2))


@graphic("prompt_box", "Pole polecenia", "screens", "once", tags="polecenie prompt pytanie do ai wpisywanie czat", scale=.5, y=.24, animation=STILL)
def prompt_box(t):
    typed, x, bars = 640 * seg(t, .04, .6) * .74, 0, ""
    for w in (92, 58, 128, 74, 74):
        bars += rect(82 + x, 92, clamp(typed - x, 0, w), 26, 13, INK if x != 178 else VIOLET) if typed > x else ""
        x += w + 20
    caret = 82 + min(typed, 506) - (0 if typed < 460 else 0) + 12
    push = sin(pi * seg(t, .66, .84))
    button = group(circle(0, 0, 54, mix(MIST, VIOLET, seg(t, .06, .16))) + circle(0, 0, 54, INK, opacity=f"{.3 * push:.2f}") + path("M0 24V-24M-21 -4L0 -25L21 -4", None, WHITE, 14), 692, 105, scale=1 - .16 * push)
    ring = circle(692, 105, 54 + 22 * seg(t, .74, .9), None, VIOLET, 8, opacity=f"{1 - seg(t, .74, .9):.2f}") if .74 < t < .9 else ""
    return svg(800, 210, rect(30, 30, 740, 150, 75, WHITE, VIOLET, 12) + bars + (rect(caret, 80, 10, 50, 5, VIOLET) if t < .62 or t > .9 else "") + ring + button)


@graphic("chat_answer", "Odpowiedź AI", "labels", "once", length=2, tags="odpowiedź czat ai asystent rozmowa z botem", scale=.32, x=.27)
def chat_answer(t):
    mine = path("M262 30H530Q566 30 566 66V122Q566 158 566 176Q550 170 536 158H262Q226 158 226 122V66Q226 30 262 30Z", VIOLET, VIOLET, 8) + rect(262, 62, 262, 22, 11, WHITE) + rect(262, 102, 160, 22, 11, "#CFC3FF")
    grow = inout(seg(t, .3, .42))
    h = lerp(92, 236, grow)
    answer = path(f"M160 224H{lerp(300, 538, grow):.1f}Q{lerp(328, 566, grow):.1f} 224 {lerp(328, 566, grow):.1f} 252V{196 + h:.1f}Q{lerp(328, 566, grow):.1f} {224 + h:.1f} {lerp(300, 538, grow):.1f} {224 + h:.1f}H162Q130 {224 + h:.1f} 130 {196 + h:.1f}V{246:.1f}Q130 224 112 216Q140 214 160 224Z", WHITE, MIST, 10)
    if t < .34:
        inside = "".join(circle(182 + i * 46, 271 - 17 * max(0, sin(2 * pi * (t / .15 - i * .16))), 14, SLATE, opacity=f"{1 - seg(t, .29, .34):.2f}") for i in range(3))
    else:
        inside = "".join(rect(168, 260 + i * 46, w * inout(seg(t, .42 + i * .11, .55 + i * .11)), 22, 11, c) for i, (w, c) in enumerate(((350, INK), (300, "#8795B2"), (340, "#8795B2"), (190, "#8795B2"))) if t > .42 + i * .11)
    avatar = circle(66, 262, 44, INK, CYAN, 10) + spark(66, 262, 27, CYAN, 90 * inout(seg(t, 0, .36)))
    return svg(600, 490, mine + avatar + answer + inside)


@graphic("token_stream", "Tekst na kawałki", "screens", "once", tags="token tekst model językowy podział ai", scale=.55, y=.24, ways=("Dzieli się", "Składa się"), animation=STILL)
def token_stream(t):
    widths, colors = (128, 84, 150, 70, 118, 82), (VIOLET, "#2F9BFF", "#16B5A0", "#7CB518", "#F59E1B", "#F2588A")
    apart, tint, body, x = back(seg(t, .3, .62), .9) if t > .3 else 0, seg(t, .24, .4), "", 0
    left = lerp(84, 30, apart)
    for i, (w, c) in enumerate(zip(widths, colors)):
        a = left + x + i * 21.6 * apart
        fill, r = mix(WHITE, c, tint), 18
        first, last = i == 0, i == 5
        cut = apart if apart < 1 else 1
        body += rect(a, 34, w + (1 if cut <= 0 else 0), 104, r if cut > .05 else 0, fill) if not (first or last) or cut > .05 else path(f"M{a + w + 1} 34H{a + 18}Q{a} 34 {a} 52V120Q{a} 138 {a + 18} 138H{a + w + 1}Z" if first else f"M{a} 34H{a + w - 18}Q{a + w} 34 {a + w} 52V120Q{a + w} 138 {a + w - 18} 138H{a}Z", fill)
        body += rect(a + 20, 75, w - 40, 22, 11, mix(SLATE, WHITE, tint))
        if not first and .06 < t < .42:
            down = seg(t, .06 + i * .03, .14 + i * .03)
            body += line(a, 24, a, 24 + 124 * down, INK, 10, stroke_dasharray="14 18", opacity=f"{1 - seg(t, .3, .42):.2f}") if down else ""
        pop = back(seg(t, .58 + i * .04, .7 + i * .04), 1.7) if t > .58 + i * .04 else 0
        if pop: body += group(circle(0, 0, 28, INK) + label(0, 12, i + 1, 34, WHITE), a + w / 2, 182, scale=pop)
        x += w
    return svg(800, 236, body)


@graphic("image_generate", "Obraz z szumu", "screens", "once", length=2, tags="generowanie obrazu ai szum grafika piksele", scale=.25, x=.31)
def image_generate(t):
    def color(x, y):
        if (x - .7) ** 2 + (y - .3) ** 2 < .0121: return "#FFE27A"
        if y > .62 + .2 * abs(x - .32) + .09 * sin(5 * x): return "#1E8E6E"
        if y > .52 + .55 * abs(x - .74) - .05: return "#36B58A"
        return mix("#6B4DE6", "#FF9E7A", y / .75)
    noise, step = random.Random(7), min(4, int(t / .16))
    if t > .8: inner = "".join(rect(50, 50 + i * 20, 400, 21, 0, mix("#6B4DE6", "#FF9E7A", i / 15)) for i in range(20)) + circle(330, 170, 46, "#FFE27A") + poly([(50 + i * 10, 50 + 400 * min(1, .52 + .55 * abs(i / 40 - .74) - .05)) for i in range(41)] + [(450, 450)], "#36B58A") + poly([(50 + i * 10, 50 + 400 * (.62 + .2 * abs(i / 40 - .32) + .09 * sin(5 * i / 40))) for i in range(41)] + [(450, 450), (50, 450)], "#1E8E6E")
    else:
        n, share, inner = (8, 10, 16, 20, 40)[step], (0, .35, .62, .84, 1)[step], ""
        for row in range(n):
            for column in range(n):
                other = noise.choice((VIOLET, CYAN, "#FF9E7A", INK, WHITE, "#36B58A", "#FFE27A", SLATE))
                inner += rect(50 + column * 400 / n, 50 + row * 400 / n, 400 / n + .7, 400 / n + .7, 0, mix(other, color((column + .5) / n, (row + .5) / n), share))
    shine = back(seg(t, .8, .92), 1.7) if t > .8 else 0
    window = rect(50, 50, 400, 400, 26, WHITE)
    return svg(500, 500, rect(28, 28, 444, 444, 44, WHITE, SLATE, 10) + clip(window, inner) + (group(circle(0, 0, 46, INK) + spark(0, 0, 32, CYAN), 422, 422, scale=shine) if shine else ""))


# MARK: Net and data

@graphic("wifi_signal", "Sygnał Wi-Fi", "screens", "loop", rest=.6, tags="wifi internet sieć zasięg sygnał", scale=.18, x=.34, y=-.12)
def wifi_signal(t):
    body = ""
    for i in range(4):
        lit = inout(seg(t, .02 + i * .13, .12 + i * .13)) * (1 - inout(seg(t, .84, .98)))
        color, r = mix(SLATE, CYAN, lit), 98 * i
        a = pi / 4
        body += circle(250, 376, 36, color) if not i else path(f"M{250 - r * cos(a):.1f} {376 - r * sin(a):.1f}A{r} {r} 0 0 1 {250 + r * cos(a):.1f} {376 - r * sin(a):.1f}", None, color, 42)
    return svg(500, 460, back_plate(body, 18, .5))


@graphic("cloud_upload", "Wysyłanie do chmury", "screens", "once", tags="chmura wysyłanie pobieranie plik kopia zapasowa", ways=("Wysyła", "Pobiera"), scale=.24, x=.31)
def cloud_upload(t):
    shape = "M132 296C74 296 34 256 34 206C34 158 70 122 116 118C130 62 180 30 238 30C300 30 350 66 366 122C424 124 466 160 466 210C466 260 428 296 372 296Z"
    rise = inout(seg(t, .1, .56))
    filled = inout(seg(t, .4, .74))
    cloud = path(shape, WHITE) + clip(path(shape, WHITE), rect(20, 310 - 300 * filled, 460, 300, 0, "#2F9BFF")) + path(shape, None, "#2F9BFF", 16)
    file = clip(rect(100, 290, 300, 220, 0, "#000"), leaf(188, lerp(286, 96, rise), 124, 160, VIOLET, WHITE, "#CFC3FF"))
    push = path("M250 236V112M196 164L250 110L304 164", None, "#2F9BFF", 24, opacity=f"{1 - seg(t, .3, .45):.2f}") if t < .45 else ""
    return svg(500, 470, group(file + cloud + push + tick(250, 172, 150, WHITE, inout(seg(t, .64, .82)), 30), y=lerp(0, 76, rise)))


@graphic("server_rack", "Serwer", "screens", "loop", tags="serwer centrum danych hosting internet komputer", scale=.22, x=.32)
def server_rack(t):
    body = rect(70, 464, 60, 24, 8, STEEL) + rect(290, 464, 60, 24, 8, STEEL) + rect(24, 20, 372, 452, 30, SLATE) + rect(44, 40, 332, 412, 14, INK)
    for i in range(4):
        y = 52 + i * 99
        body += rect(54, y, 312, 91, 12, "#2B3654") + rect(54, y, 312, 12, 6, "#3D4B70")
        for k in range(3):
            on = (k + i * 2 + int(t * 12 + .01) * (1 + (i + k) % 3)) % 4 < 2 if k else (int(t * 4) + i) % 4 != 3
            body += circle(86 + k * 32, y + 38, 10, ((GREEN, CYAN, AMBER)[k]) if on else "#46557A")
        if i == 1:
            share = .5 + .42 * sin(2 * pi * t) * cos(2 * pi * t * 2)
            body += rect(76, y + 62, 84, 14, 7, INK) + rect(76, y + 62, 84 * share, 14, 7, CYAN)
        else: body += rect(76, y + 62, 84, 12, 6, "#46557A")
        body += "".join(rect(190 + k * 26, y + 26, 13, 50, 6.5, INK) for k in range(6))
    return svg(420, 508, body)


@graphic("database_fill", "Baza danych", "screens", "once", tags="baza danych dane pamięć dysk zapis", ways=("Zapełnia się", "Opróżnia się"), scale=.19, x=.33)
def database_fill(t):
    body, a, b, h = "", 170, 48, 84
    for i in (2, 1, 0):
        y, u = 78 + i * 124, inout(seg(t, .08 + (2 - i) * .22, .32 + (2 - i) * .22))
        side = path(f"M{210 - a} {y}V{y + h}A{a} {b} 0 0 0 {210 + a} {y + h}V{y}Z", SLATE)
        level = y + h + b + 4 - (h + b + 6) * u
        fill = path(f"M{210 - a} {level}A{a} {b} 0 0 0 {210 + a} {level}V{y + h + 90}H{210 - a}Z", CYAN) + rect(210 + a * .52, y, a, h + 60, 0, "#000000", opacity=.16)
        body += side + clip(side, fill) + ellipse(210, y, a, b, mix("#6B7CA3", "#A6F1FF", seg(u, .85, 1)))
        body += circle(82, y + 70, 12, mix(MIST, INK, seg(u, .4, .7))) + line(120, y + 80, 170, y + 85, mix(MIST, INK, seg(u, .4, .7)), 13)
    return svg(420, 470, body)


# MARK: Safety

@graphic("padlock_close", "Kłódka się zamyka", "objects", "once", tags="kłódka bezpieczeństwo blokada prywatność zamek", ways=("Zamyka się", "Otwiera się"), scale=.2, x=.33)
def padlock_close(t):
    drop = inout(seg(t, .08, .46)) if t < .46 else 1
    jolt = 9 * sin(pi * seg(t, .44, .6))
    lift = 78 * (1 - drop)
    shackle = path("M118 330V150A92 92 0 0 1 302 150V262", None, STEEL, 46) + path("M108 230V148A100 100 0 0 1 180 58", None, MIST, 12)
    shackle = clip(rect(0, -100, 420, 352 + jolt, 0, "#000"), group(shackle, 0, jolt * .6 + 6 - lift))
    body = rect(40, 236, 340, 250, 46, VIOLET) + clip(rect(40, 236, 340, 250, 46, VIOLET), rect(40, 440, 340, 60, 0, DEEP) + rect(40, 236, 340, 22, 0, "#A892FF"))
    body += circle(210, 340, 33, INK) + path("M196 350L186 408Q210 418 234 408L224 350Z", INK, INK, 6)
    return svg(420, 560, group(shackle + group(body, 0, jolt), 0, 48))


@graphic("shield_scan", "Tarcza ochronna", "objects", "once", length=1.8, tags="tarcza ochrona antywirus bezpieczeństwo skan", scale=.2, x=.33)
def shield_scan(t):
    outer, inner = "M210 26C262 66 326 82 390 84V244C390 354 306 436 210 478C114 436 30 354 30 244V84C94 82 158 66 210 26Z", "M210 74C256 104 304 118 352 122V244C352 330 288 396 210 434C132 396 68 330 68 244V122C116 118 164 104 210 74Z"
    y, on = lerp(60, 446, inout(seg(t, .04, .56))), seg(t, .04, .56)
    body = path(outer, MIST) + path(inner, SLATE)
    done = seg(t, .56, .62)
    body += clip(path(inner, WHITE), rect(0, 0, 420, y if on < 1 else 500, 0, mix(VIOLET, GREEN, done)) + rect(210, 0, 210, 500, 0, "#000000", opacity=.14))
    if 0 < on < 1: body += clip(path(outer, WHITE), rect(0, y - 70, 420, 70, 0, CYAN, opacity=.3)) + line(24, y, 396, y, CYAN, 18)
    return svg(420, 500, body + tick(210, 250, 180, WHITE, inout(seg(t, .6, .8)), 38))


@graphic("password_field", "Hasło", "screens", "once", length=1.6, tags="hasło logowanie konto bezpieczeństwo kod", scale=.42, y=.22, animation=STILL)
def password_field(t):
    n = 8 * seg(t, .05, .72)
    body = rect(30, 28, 740, 136, 36, WHITE, SLATE, 14)
    for i in range(8):
        x, p = 96 + i * 66, back(clamp(n - i), 1.7) if n > i else 0
        body += rect(x - 22, 124, 44, 10, 5, MIST) + (circle(x, 92, 20 * p, INK) if p else "")
    body += path("M622 96Q672 44 722 96Q672 148 622 96Z", None, SLATE, 13) + circle(672, 96, 17, SLATE)
    share = n / 8
    color = mix(RED, AMBER, share * 2) if share < .5 else mix(AMBER, GREEN, share * 2 - 1)
    return svg(800, 236, body + rect(30, 190, 740, 30, 15, SLATE) + rect(30, 190, max(30, 740 * share), 30, 15, color))


@graphic("fingerprint_scan", "Odcisk palca", "screens", "once", length=1.6, tags="odcisk palca biometria logowanie tożsamość skan", scale=.21, x=.33)
def fingerprint_scan(t):
    ridges = ["M250 262V300C250 330 246 352 238 374", "M218 318V262A32 32 0 0 1 282 262V306C282 344 276 370 264 400", "M212 346C208 366 202 380 194 394",
              "M186 330V260A64 64 0 0 1 306 229", "M314 258V310C314 344 310 366 302 390", "M154 344V260A96 96 0 0 1 208 174", "M236 165A96 96 0 0 1 346 260V310C346 332 344 348 340 364",
              "M124 306V258A126 126 0 0 1 154 178", "M174 157A126 126 0 0 1 376 258V304", "M162 118A158 158 0 0 1 338 118"]
    draw = lambda color: "".join(path(d, None, color, 15) for d in ridges)
    y, on = lerp(70, 430, inout(seg(t, .06, .72))), seg(t, .06, .72)
    body = rect(30, 30, 440, 440, 100, INK, SLATE, 16) + draw(STEEL) + clip(rect(0, 0, 500, y if on < 1 else 500, 0, "#000"), draw(mix(CYAN, "#4BE07A", seg(t, .74, .86))))
    if 0 < on < 1: body += clip(rect(46, 46, 408, 408, 84, "#000"), rect(46, y - 60, 408, 60, 0, CYAN, opacity=.22) + line(76, y, 424, y, WHITE, 13))
    return svg(500, 500, body)


# MARK: Hardware

@graphic("plug_connect", "Wtyczka do gniazda", "objects", "once", tags="wtyczka kabel zasilanie podłączanie port", ways=("Podłącza się", "Odłącza się"), scale=.3, y=.24)
def plug_connect(t):
    move = inout(seg(t, .1, .55)) if t > .12 else 2 * antic(t) * .5
    x = lerp(-112, 11, move)
    on = seg(t, .6, .7)
    prongs = "".join(rect(376, y, 116, 26, 8, MIST) + rect(376, y, 116, 9, 4.5, WHITE) for y in (134, 220))
    plug = path("M-140 190C40 190 80 190 190 190", None, SLATE, 32) + path("M-140 184C40 184 80 184 190 184", None, STEEL, 8)
    plug += path("M182 158L262 128V252L182 222Q172 218 172 208V172Q172 162 182 158Z", DEEP) + "".join(line(200 + i * 22, 168 - i * 7, 200 + i * 22, 212 + i * 7, VIOLET, 10) for i in range(3))
    plug += rect(252, 88, 132, 204, 30, VIOLET) + clip(rect(252, 88, 132, 204, 30, VIOLET), rect(252, 256, 132, 40, 0, DEEP) + rect(252, 88, 132, 18, 0, "#A892FF")) + rect(300, 146, 36, 88, 12, DEEP)
    socket = path("M620 190H764", None, SLATE, 32) + path("M620 184H764", None, STEEL, 8) + path("M404 100Q404 72 432 72H586Q650 72 650 136V244Q650 308 586 308H432Q404 308 404 280Z", WHITE)
    socket += clip(path("M404 100Q404 72 432 72H586Q650 72 650 136V244Q650 308 586 308H432Q404 308 404 280Z", WHITE), rect(400, 268, 260, 50, 0, "#BFC7D8")) + rect(396, 88, 34, 204, 12, SLATE) + rect(396, 130, 34, 34, 6, INK) + rect(396, 216, 34, 34, 6, INK)
    socket += (glow(560, 190, 62, GREEN, .75 * on) if on else "") + circle(560, 190, 25, mix(STEEL, GREEN, on)) + circle(553, 182, 7, WHITE, opacity=.6)
    u, sparks = seg(t, .5, .76), ""
    if 0 < u < 1:
        for side in (-1, 1):
            for lean in (-.55, 0, .55): sparks += line(392 + 70 * sin(lean) * (.7 + u), 190 + side * (108 + 24 * u), 392 + 130 * sin(lean) * (.8 + u * .4), 190 + side * (140 + 10 * u), AMBER, 18 * (1 - u) + 4)
    return svg(780, 330, group(group(prongs, x, 0) + group(plug, x, 0) + socket + sparks, 0, -25))


@graphic("cooling_fan", "Wentylator", "objects", "loop", tags="wentylator chłodzenie komputer temperatura obudowa", scale=.21, x=.33)
def cooling_fan(t):
    body = rect(28, 28, 444, 444, 58, SLATE) + path("M250 34H86Q34 34 34 86V250", None, STEEL, 12) + circle(250, 250, 206, INK)
    body += "".join(circle(x, y, 17, INK) + line(x - 7, y - 7, x + 7, y + 7, STEEL, 6) for x in (70, 430) for y in (70, 430))
    body += "".join(line(250, 250, 250 + 200 * cos(a), 250 + 200 * sin(a), NIGHT, 22) for a in (.6, 2.17, 3.74, 5.31))
    blade = path("M232 210C222 150 238 92 282 62C322 70 350 88 368 112C330 122 292 150 272 214Z", CYAN) + path("M282 62C322 70 350 88 368 112C352 116 336 123 322 133C312 108 300 84 282 62Z", "#C9F6FF")
    body += "".join(group(blade, turn=(i + 3 * t) * 360 / 7, about=(250, 250)) for i in range(7))
    return svg(500, 500, body + circle(250, 250, 206, None, NIGHT, 12) + circle(250, 250, 62, VIOLET) + circle(250, 250, 40, DEEP) + spark(250, 250, 25, WHITE))


@graphic("circuit_board", "Ścieżki układu", "objects", "loop", rest=.2, tags="układ płytka elektronika procesor prąd", scale=.23, x=.32)
def circuit_board(t):
    board, lines, lights = rect(24, 24, 452, 452, 44, "#0F6B5C") + rect(24, 24, 452, 452, 44, None, "#0A4A41", 0.1), "", ""
    shapes = [((-40, 100), (-40, 142), (-84, 186)), ((0, 100), (0, 192)), ((40, 100), (40, 132), (96, 188))]
    for side in range(4):
        for i, points in enumerate(shapes):
            c, s = cos(side * pi / 2), sin(side * pi / 2)
            real = [(250 + x * c - y * s, 250 + x * s + y * c) for x, y in points]
            lines += path("M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in real), None, "#35B79C", 13)
            u = (t + (side * 5 + i * 3) % 12 / 12 * 1.0) % 1
            total = [math.dist(a, b) for a, b in zip(real, real[1:])]
            way = clamp(u / .55) * sum(total)
            k = 0 if way <= total[0] or len(total) == 1 else 1
            f = (way - (total[0] if k else 0)) / total[k]
            x, y = lerp(real[k][0], real[k + 1][0], f), lerp(real[k][1], real[k + 1][1], f)
            lit = seg(u, .5, .56) * (1 - seg(u, .72, .95))
            lines += circle(*real[-1], 18, mix("#35B79C", LIME, lit)) + circle(*real[-1], 8, INK)
            if .02 < u < .55: lights += circle(x, y, 13, LIME) + circle(x, y, 6, WHITE)
    chip = "".join(group("".join(rect(250 + x - 11, 250 - 122, 22, 40, 6, MIST) for x in (-60, -20, 20, 60)), turn=90 * k, about=(250, 250)) for k in range(4))
    chip += rect(152, 152, 196, 196, 24, INK) + rect(180, 180, 140, 140, 14, NIGHT, SLATE, 10) + circle(204, 204, 9, CYAN) + rect(212, 238, 76, 13, 6.5, CYAN) + rect(212, 266, 48, 13, 6.5, STEEL)
    return svg(500, 500, board + lines + lights + chip)


@graphic("terminal_typing", "Terminal", "screens", "once", length=1.8, tags="terminal konsola komenda programowanie kod", scale=.34, x=.25)
def terminal_typing(t):
    body = rect(30, 30, 640, 440, 34, INK, SLATE, 16) + path("M38 104V64Q38 38 64 38H636Q662 38 662 64V104Z", "#2B3654") + path("M326 62L344 76L326 90M358 90H382", None, MIST, 10)
    body += path("M82 158L122 192L82 226", None, LIME, 22)
    cells, n = (1, 1, 1, 0, 1, 1, 1, 1, 1, 0, 2, 2, 2, 2), int(14 * seg(t, .05, .5) + .001)
    for i, kind in enumerate(cells[:n]):
        if kind: body += rect(158 + i * 31, 172, 23, 40, 7, WHITE if kind == 1 else CYAN)
    for i, (at, color, parts) in enumerate(((.6, STEEL, ((82, 300), (398, 90))), (.7, GREEN, ((136, 220),)))):
        if t >= at:
            y = 268 + i * 62
            body += "".join(rect(x, y, w, 24, 12, color) for x, w in parts) + (tick(98, y + 11, 36, GREEN, 1, 12) if i else "")
    if t < .56: body += rect(158 + n * 31, 166, 23, 52, 5, LIME)
    elif t >= .78:
        body += path("M82 392L104 411L82 430", None, LIME, 15)
        if t < .84 or t > .92: body += rect(132, 388, 23, 46, 5, LIME)
    return svg(700, 500, body)


# MARK: Trouble and order

@graphic("bug_walk", "Błąd w kodzie", "screens", "once", length=2, tags="błąd robak bug program awaria", scale=.32, x=.27)
def bug_walk(t):
    u = inout(seg(t, .04, .84))
    x = lerp(142, 506, u)
    body = rect(28, 28, 644, 384, 34, INK, SLATE, 16)
    rows = ((92, ((70, 90, VIOLET), (182, 200, CYAN), (404, 120, MIST))), (206, ((110, 210, MIST), (342, 96, LIME), (460, 150, CYAN))), (320, ((110, 130, CYAN), (262, 230, MIST), (514, 70, VIOLET))))
    for y, parts in rows:
        for left, w, color in parts:
            piece = rect(left, y, w, 28, 14, color)
            body += piece + (clip(piece, rect(0, y, x - 18, 28, 0, RED)) if x - 18 > left else "")
    legs, step = "", 5 * u
    for side in (-1, 1):
        for i in range(3):
            swing = 17 * sin(2 * pi * (step + (i + (side > 0)) % 2 / 2)) if 0 < u < 1 else 6 * (1, -1)[(i + (side > 0)) % 2]
            hip, spread = (-34 + i * 36, side * 46), (-26, 0, 30)[i]
            knee = (hip[0] + spread * .7 + swing * .6, side * 86)
            legs += path(f"M{hip[0]} {hip[1]}L{knee[0]:.1f} {knee[1]}L{knee[0] + spread * .8 + swing * .8 - 8:.1f} {side * 116}", None, "#D9682A", 13)
    feel = 5 * sin(2 * pi * step)
    bug = legs + path(f"M92 -16Q120 -30 {132 + feel:.1f} -52M92 16Q120 30 {132 - feel:.1f} 52", None, "#D9682A", 11) + circle(78, 0, 31, "#5E260F") + circle(94, -14, 7, WHITE) + circle(94, 14, 7, WHITE)
    shell = path("M62 0C62 44 26 62 -18 62C-66 62 -92 34 -92 0C-92 -34 -66 -62 -18 -62C26 -62 62 -44 62 0Z", "#FF9A3D")
    bug += shell + clip(shell, rect(-100, 14, 180, 60, 0, "#000000", opacity=.16) + rect(38, -70, 40, 140, 0, "#5E260F")) + line(34, 0, -90, 0, "#5E260F", 9) + "".join(circle(a, b, 12, "#5E260F") for a, b in ((4, -34), (4, 34), (-48, -30), (-48, 30)))
    return svg(700, 440, body + group(bug, x, 220))


@graphic("error_window", "Okno błędu", "screens", "once", length=1.5, tags="błąd awaria okno komunikat problem", scale=.28, x=.29)
def error_window(t):
    def window(front):
        body = rect(0, 0, 400, 270, 24, WHITE, SLATE, 12) + path("M6 60V26Q6 6 26 6H374Q394 6 394 26V60Z", RED if front else SLATE) + path("M352 22L374 44M374 22L352 44", None, WHITE, 11)
        if front:
            body += path("M84 98L138 190H30Z", RED, RED, 20) + line(84, 122, 84, 156, WHITE, 15) + circle(84, 182, 8.5, WHITE)
            body += rect(172, 98, 190, 19, 9.5, INK) + rect(172, 134, 190, 15, 7.5, "#A9B5CC") + rect(172, 164, 130, 15, 7.5, "#A9B5CC") + rect(158, 212, 100, 38, 12, MIST) + rect(272, 212, 100, 38, 12, VIOLET)
        return body
    body = ""
    for i in (3, 2, 1):
        at = .34 + i * .11
        if t > at: body += group(window(False), 136 - i * 40 + 20, 172 - i * 44 + 16, scale=lerp(.94, 1, out(seg(t, at, at + .1))), about=(200, 135), opacity=seg(t, at, at + .05))
    p = back(seg(t, 0, .24), 1.2)
    shaken = 9 * sin(2 * pi * 3 * seg(t, .24, .42)) * (1 - seg(t, .24, .42))
    return svg(600, 500, group(window(True), 156 + shaken, 190, scale=lerp(.6, 1, p), about=(200, 135), opacity=seg(t, -.08, .08)))if not body else svg(600, 500, body + group(window(True), 156 + shaken, 190))


@graphic("folder_open", "Folder z plikami", "paper", "once", tags="folder pliki dokumenty porządek katalog", ways=("Otwiera się", "Chowa pliki"), scale=.24, x=.31)
def folder_open(t):
    u = back(seg(t, .12, .55), .8) if t > .12 else 0
    body = path("M40 190Q40 158 72 158H186Q200 158 210 168L234 192H428Q460 192 460 224V440Q460 470 430 470H70Q40 470 40 440Z", DEEP)
    cards = ((96, -9, CYAN, WHITE, .0), (276, 9, "#FFB46B", WHITE, .05), (184, 0, WHITE, MIST, .1))
    for x, turn, color, lines, late in cards:
        v = back(seg(t, .16 + late, .6 + late), .9) if t > .16 + late else 0
        body += group(leaf(x, lerp(216, 62 - (30 if turn == 0 else 0), v), 136, 200, color, lines, "#D8DFEC" if turn == 0 else None), turn=turn * v, about=(250, 440))
    top, lean = lerp(222, 286, u), 34 * u
    front = f"M{40 - lean * .6:.1f} {top + 28:.1f}Q{40 - lean * .6 - 4:.1f} {top:.1f} {68 - lean * .6:.1f} {top:.1f}H{432 + lean * .6:.1f}Q{464 + lean * .6:.1f} {top:.1f} {460 + lean * .6:.1f} {top + 28:.1f}L458 442Q454 470 426 470H74Q46 470 42 442Z"
    return svg(500, 500, body + path(front, VIOLET) + clip(path(front, VIOLET), rect(0, top, 500, 16, 0, "#A892FF")) + rect(86, 412, 120, 22, 11, DEEP))


@graphic("trash_delete", "Usuwanie do kosza", "objects", "once", length=1.5, rest=.3, tags="kosz usuwanie plik kasowanie śmieci", scale=.22, x=.32)
def trash_delete(t):
    lid = 84 * (inout(seg(t, 0, .2)) - inout(seg(t, .62, .78)))
    fall = seg(t, .24, .62) ** 2
    card = group(leaf(0, 0, 110, 142, VIOLET, WHITE, "#CFC3FF"), 146, lerp(-56, 300, fall), 14 * sin(pi * fall) - 5, about=(55, 71), opacity=seg(t, .04, .14)) if .04 < t < .62 else ""
    thump = 5 * sin(pi * seg(t, .76, .86))
    bin_shape = "M88 226H332L310 488Q307 514 280 514H140Q113 514 110 488Z"
    body = path("M88 226H332L330 250H90Z", NIGHT) + card + clip(rect(0, 226, 420, 320, 0, "#000"), path(bin_shape, STEEL) + clip(path(bin_shape, STEEL), rect(262, 220, 100, 310, 0, "#000000", opacity=.16)) + "".join(line(210 + k * 58, 286, 210 + k * 50, 456, SLATE, 20) for k in (-1, 0, 1)))
    top = rect(66, 184, 288, 44, 20, MIST) + path("M160 184V166Q160 146 180 146H240Q260 146 260 166V184", None, MIST, 22)
    return svg(460, 610, group(group(top, 0, thump, lid, about=(342, 214)) + body, 4, 74))


@graphic("setting_sliders", "Suwaki ustawień", "screens", "backForth", tags="suwak ustawienia regulacja opcje parametry", scale=.24, x=.31)
def setting_sliders(t):
    body = rect(26, 26, 448, 388, 52, INK, SLATE, 16)
    for i, (a, b, color, start) in enumerate(((.2, .82, CYAN, 0), (.75, .3, VIOLET, .12), (.35, .62, LIME, .24))):
        x, y = 84 + 332 * lerp(a, b, inout(seg(t, start, start + .7))), 110 + i * 110
        body += line(84, y, 416, y, SLATE, 24) + line(84, y, x, y, color, 24) + circle(x, y, 37, WHITE) + circle(x, y, 15, color)
    return svg(500, 440, body)


@graphic("speed_gauge", "Miernik szybkości", "time", "once", length=1.6, tags="szybkość miernik wydajność prędkość test", scale=.26, x=.3)
def speed_gauge(t):
    p = inout(seg(t, .08, .6)) if t > .08 else 0
    turn = -84 + 160 * p + 5 * sin(2 * pi * 4 * seg(t, .56, .84)) * (1 - seg(t, .56, .84)) + 60 * antic(t)
    at = lambda r, a: (290 + r * sin(a * pi / 180), 294 - r * cos(a * pi / 180))
    outer = "M26 304A264 264 0 0 1 554 304V322Q554 350 526 350H54Q26 350 26 322Z"
    body, colors = path(outer, INK, SLATE, 14), (GREEN, "#8CCB2F", "#D4CF2B", AMBER, "#FF9A2E", "#FF7038", RED)
    for i, c in enumerate(colors):
        a, b = -84 + i * 24 + 1.8, -60 + i * 24 - 1.8
        (x1, y1), (x2, y2), (x3, y3), (x4, y4) = at(230, a), at(230, b), at(178, b), at(178, a)
        lit = turn > a - 2
        body += path(f"M{x1:.1f} {y1:.1f}A230 230 0 0 1 {x2:.1f} {y2:.1f}L{x3:.1f} {y3:.1f}A178 178 0 0 0 {x4:.1f} {y4:.1f}Z", c if lit else mix(c, INK, .62), c if lit else mix(c, INK, .62), 6)
    body += "".join(line(*at(158, a), *at(146, a), STEEL, 10) for a in range(-84, 85, 28))
    needle = path("M278 294L286 134Q290 126 294 134L302 294Z", WHITE, WHITE, 8)
    return svg(580, 376, body + group(needle, turn=turn, about=(290, 294)) + circle(290, 294, 34, VIOLET) + circle(290, 294, 13, WHITE))


@graphic("drone_fly", "Dron", "objects", "loop", rest=.1, tags="dron latanie kamera śmigła nagranie z góry", scale=.3, x=.28, y=-.2)
def drone_fly(t):
    body = ""
    for side in (-1, 1):
        x = 350 + side * 226
        span = 108 * abs(cos(pi * (9 * t + .1 + .3 * (side > 0))))
        body += ellipse(x, 78, 112, 13, "#9FD9EA", opacity=.55) + rect(x - span, 70, 2 * span, 14, 7, STEEL) + rect(x - 13, 62, 26, 34, 9, STEEL) + rect(x - 24, 92, 48, 60, 14, SLATE) + rect(x - 24, 136, 48, 16, 8, VIOLET)
        body += path(f"M{x} 126L{350 + side * 90} 154", None, SLATE, 30) + path(f"M{350 + side * 62} 196L{350 + side * 122} 290M{350 + side * 92} 290H{350 + side * 150}", None, STEEL, 16)
    hull = "M242 158C262 110 308 96 350 96C392 96 438 110 458 158C462 196 428 222 350 222C272 222 238 196 242 158Z"
    body += path(hull, WHITE) + clip(path(hull, WHITE), rect(230, 180, 240, 60, 0, "#BFC7D8")) + path("M290 130Q350 104 410 130L400 148Q350 130 300 148Z", SLATE)
    lamp = .25 + .75 * (sin(2 * pi * (2 * t + .15)) > 0)
    body += (glow(276, 176, 34, RED, .7) if lamp > .5 else "") + circle(276, 176, 12, mix("#6E2A34", RED, lamp)) + circle(424, 176, 12, GREEN)
    body += rect(328, 216, 44, 24, 8, STEEL) + rect(304, 232, 92, 76, 24, INK, SLATE, 10) + circle(350, 270, 25, SLATE) + circle(350, 270, 16, CYAN) + circle(344, 264, 5, WHITE)
    return svg(700, 360, group(body, 0, 18 + 11 * sin(2 * pi * t), 1.6 * sin(2 * pi * t + 1), about=(350, 170)))


@graphic("robot_arm", "Ramię robota", "objects", "backForth", length=2, rest=.62, tags="robot automatyzacja fabryka ramię maszyna", ways=("Podnosi", "Odkłada"), scale=.28, x=.28)
def robot_arm(t):
    down, shut, up, over = inout(seg(t, .04, .28)), inout(seg(t, .28, .38)), inout(seg(t, .4, .64)), inout(seg(t, .58, .96))
    x, y = 366 + 136 * over, lerp(150, 328, down) - 186 * up + 34 * inout(seg(t, .8, 1))
    sx, sy, a, b = 160, 296, 196, 196
    d = min(math.dist((sx, sy), (x, y)), a + b - 2)
    base, bend = math.atan2(y - sy, x - sx), math.acos((a * a + d * d - b * b) / (2 * a * d))
    ex, ey = sx + a * cos(base - bend), sy + a * sin(base - bend)
    held = shut >= 1
    cube_x, cube_y = (x, y + 88) if held else (366, 416)
    cube = rect(cube_x - 36, cube_y - 36, 72, 72, 10, CYAN) + rect(cube_x - 36, cube_y + 16, 72, 20, 8, "#22AFCF") + rect(cube_x - 9, cube_y - 36, 18, 34, 3, WHITE)
    gap = lerp(58, 43, shut)
    grip = rect(x - 60, y + 22, 120, 24, 10, SLATE) + "".join(path(f"M{x + s * gap:.1f} {y + 40:.1f}V{y + 98:.1f}", None, STEEL, 16) for s in (-1, 1)) + rect(x - 17, y - 4, 34, 34, 8, STEEL)
    body = rect(286, 452, 278, 24, 10, SLATE) + rect(60, 440, 200, 38, 14, SLATE) + path("M104 444L122 300H198L216 444Z", INK) + path("M112 386H208L212 414H108Z", ORANGE)
    arm = line(sx, sy, ex, ey, ORANGE, 58) + line(sx, sy, ex, ey, "#FF9A5F", 14) + line(ex, ey, x, y, "#D9531A", 44) + line(ex, ey, x, y, ORANGE, 28)
    joints = circle(sx, sy, 44, INK) + circle(sx, sy, 19, MIST) + circle(ex, ey, 36, INK) + circle(ex, ey, 15, MIST) + circle(x, y, 27, INK) + circle(x, y, 11, MIST)
    return svg(600, 500, body + cube + grip + arm + joints)


# MARK: Frames and pieces for own content

@graphic("phone_frame", "Ramka telefonu", "marks", tags="telefon ramka ekran aplikacja nagranie ekranu", scale=1.2, animation=STILL)
def phone_frame(t):
    ring = path("M100 24H420Q496 24 496 100V820Q496 896 420 896H100Q24 896 24 820V100Q24 24 100 24ZM102 50Q50 50 50 102V818Q50 870 102 870H418Q470 870 470 818V102Q470 50 418 50Z", INK, fill_rule="evenodd")
    keys = rect(10, 214, 18, 62, 8, STEEL) + rect(10, 300, 18, 96, 8, STEEL) + rect(492, 262, 18, 130, 8, STEEL)
    return svg(520, 920, keys + ring + rect(24, 24, 472, 872, 76, None, STEEL, 12) + rect(196, 72, 128, 36, 18, INK) + circle(300, 90, 8, SLATE))


@graphic("monitor_frame", "Ramka monitora", "marks", tags="monitor ramka ekran komputer nagranie ekranu", scale=.8, animation=STILL)
def monitor_frame(t):
    x, y, w, h = 61, 28, 678, 381
    ring = path(f"M{x - 14} {y - 14}H{x + w + 14}V{y + h + 36}H{x - 14}ZM{x} {y}V{y + h}H{x + w}V{y}Z", INK, fill_rule="evenodd")
    stand = path("M350 448H450L460 484H340Z", SLATE) + rect(262, 476, 276, 16, 8, STEEL)
    return svg(800, 500, stand + ring + rect(x - 14, y - 14, w + 28, h + 50, 8, None, STEEL, 12) + circle(400, 429, 8, CYAN))


@graphic("key_cap", "Klawisz", "labels", tags="klawisz klawiatura skrót przycisk litera", scale=.16, y=.2)
def key_cap(t):
    return svg(500, 500, rect(36, 44, 428, 424, 66, "#8793AD") + path("M36 380V402Q36 468 102 468H398Q464 468 464 402V380Q464 440 398 440H102Q36 440 36 380Z", SLATE) + rect(50, 50, 400, 380, 58, MIST)
               + rect(84, 58, 332, 316, 48, "#D5DCEA") + rect(84, 58, 332, 302, 46, WHITE))


@graphic("pixel_grid", "Tekstura pikseli", "marks", tags="piksele tekstura tło cyfrowe siatka", scale=.42, x=-.29, y=.0, animation=STILL)
def pixel_grid(t):
    noise, body = random.Random(12), ""
    for row in range(12):
        for column in range(12):
            far = math.hypot(column, 11 - row) / 13
            if noise.random() < 1.35 - 1.5 * far:
                side = lerp(36, 14, clamp(far + noise.uniform(-.15, .15)))
                body += rect(24 + column * 38 + (36 - side) / 2, 20 + row * 38 + (36 - side) / 2, side, side, 5, noise.choices((CYAN, VIOLET, DEEP, WHITE), (5, 5, 2, 1))[0])
    return svg(500, 500, body)
