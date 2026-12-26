"""Rozmowa i podcast: people, hands, bubbles, studio – warm yellow, calm blue, cream and one red."""
import random

from .kit import *

GRAPHICS, graphic = catalogue()

YELLOW, AMBER, GOLD, CREAM, WHITE = "#FFC928", "#E09A12", "#E3B565", "#F5EBD9", "#F7F7F5"
NAVY, BLUE, SKY, FOG = "#15233F", "#34528F", "#86A6E0", "#B9C4D8"
BLACK, RED, WINE, GREEN, WOOD = "#111111", "#E23B3B", "#A3242E", "#3FBF6B", "#9C5F37"
LIGHT, LIGHT_LINE, DARK, DARK_LINE = "#EDB68F", "#C27F5A", "#A2683F", "#74431F"
STILL = {"entrance": "fade", "loop": "none", "exit": "fade", "length": 0.4, "strength": 1}


# MARK: Shared pieces

def profile(skin, line_color, hair, cloth, cloth_dark, talk, short):
    """Head and shoulders facing right, about 270×380; talk 0…1 opens the mouth."""
    d, b = 15 * talk, 4 * talk
    head = (f"M88 300C98 262 96 226 80 196C44 150 46 62 122 44C176 32 214 62 214 106C214 118 210 124 213 132C222 146 232 158 238 170C241 178 234 183 222 183C219 188 220 192 222 195C231 199 231 207 222 210L{194} 213"
            f"L{221 - b} {214 + d}C{230 - b} {218 + d} {229 - b} {226 + d} {219 - b} {229 + d}C{216 - b} {236 + d} {223 - b} {242 + d} {219 - b} {254 + d * .9}C{212 - b} {270 + d * .8} 188 {274 + d * .5} 168 268C160 280 162 296 170 316Z")
    body = path("M14 380C14 318 48 300 92 284Q130 318 166 288C214 300 238 326 240 380Z", cloth)
    body += path("M84 286Q128 330 172 290L180 304Q130 350 74 300Z", cloth_dark)
    body = path(head, skin) + clip(path(head, skin), path("M168 268C150 262 132 250 122 232L80 250V330H180V268Z", line_color, opacity=.45)) + body
    if talk > .1: body += path(f"M194 213L221 211L{220 - b} {214 + d}Z", "#7A2230")
    if short: body += path("M74 190C34 140 36 48 118 30C180 18 226 52 218 92C196 98 172 92 156 84C152 110 146 126 134 132C120 128 108 140 112 160C114 176 104 190 92 204Z", hair)
    else: body += path("M100 318C40 322 12 276 28 222C44 160 26 40 124 26C186 18 224 56 217 92C190 92 166 82 152 66C156 104 146 128 132 140C134 180 146 270 100 318Z", hair)
    if short: body += path("M118 150C116 132 138 128 142 146C145 160 134 172 126 170Z", skin) + path("M126 146Q134 144 134 154", None, line_color, 5)
    return body + ellipse(194, 134, 6, 9, "#2A1A14") + path("M180 112Q194 104 206 110", None, hair, 9)


def open_hand(skin, dark, back_side, cloth, cloth_dark, splay=1.0):
    """Upright open hand, thumb on the left; wrist at 0,0, finger tips at about -245."""
    body = rect(-37, -34, 74, 80, 20, skin)
    fingers = ((-44, -128, 88, 32, -10), (-13, -136, 104, 34, -2), (19, -132, 94, 32, 5), (49, -116, 72, 28, 14))
    for x, y, long, wide, turn in fingers:
        nail = rect(x - wide * .27, y - long + 8, wide * .54, 20, 8, "#F9DCC8" if skin == LIGHT else "#D9A583") if back_side else ""
        crease = path(f"M{x - 8} {y - long * .42}Q{x} {y - long * .42 + (4 if back_side else -3)} {x + 8} {y - long * .42}", None, dark, 5)
        body += group(rect(x - wide / 2, y - long, wide, long + 40, wide / 2, skin) + nail + crease, turn=turn * splay, about=(x, y + 20))
    body += path("M-37 0C-38 -22 -60 -42 -61 -70L-62 -126Q-56 -146 -30 -146L34 -142Q62 -138 63 -110C64 -66 42 -34 37 0Z", skin)
    thumb = path("M-34 -14C-58 -26 -84 -58 -104 -92C-116 -114 -88 -132 -72 -112C-58 -94 -48 -88 -30 -92C-10 -70 -14 -30 -34 -14Z", skin)
    body += thumb + (group(rect(-8, -11, 17, 21, 7, "#F9DCC8" if skin == LIGHT else "#D9A583"), -92, -106, -34) if back_side else "")
    if back_side: body += "".join(path(f"M{x - 7} {y}Q{x} {y - 6} {x + 7} {y}", None, dark, 5) for x, y in ((-40, -122), (-10, -128), (20, -124), (45, -110)))
    else: body += path("M-30 -92C-6 -84 -2 -50 -18 -22M-46 -100C-20 -114 8 -106 24 -92M50 -104C30 -88 6 -86 -8 -88", None, dark, 6)
    return body + rect(-50, 24, 100, 88, 14, cloth) + rect(-54, 14, 108, 28, 12, cloth_dark)


def rays(x, y, near, far, angles, color, part=1.0, width=14):
    """Short lines around a hit: grow outwards, then leave."""
    a, b = lerp(near, far, seg(part, .45, 1)), lerp(near, far, seg(part, 0, .55))
    if part <= 0 or part >= 1: return ""
    return "".join(line(x + a * sin(g * pi / 180), y - a * cos(g * pi / 180), x + b * sin(g * pi / 180), y - b * cos(g * pi / 180), color, width) for g in angles)


def balloon(x, y, w, h, r, tail, color, stroke=None, width=10):
    """Speech bubble; tail = (from, to, tip x, tip y) on the lower edge."""
    a, b, tx, ty = tail
    return path(f"M{x + r} {y}H{x + w - r}Q{x + w} {y} {x + w} {y + r}V{y + h - r}Q{x + w} {y + h} {x + w - r} {y + h}H{b}L{tx} {ty}L{a} {y + h}H{x + r}Q{x} {y + h} {x} {y + h - r}V{y + r}Q{x} {y} {x + r} {y}Z", color, stroke, width)


# MARK: People and hands

@graphic("two_people_talk", "Dwie osoby rozmawiają", "people", "loop", rest=.2, tags="rozmowa dwie osoby dialog wywiad goście", scale=.42, y=.14)
def two_people_talk(t):
    def speaks(a):
        u = seg(t, a, a + .42)
        return abs(sin(pi * 3 * u)) * (.6 + .4 * sin(pi * u)), inout(seg(t, a, a + .07)) * (1 - inout(seg(t, a + .4, a + .48)))
    (left, one), (right, two) = speaks(.02), speaks(.52)
    body = group(profile(LIGHT, LIGHT_LINE, "#5A3521", YELLOW, AMBER, left, False), 40, 116) + group(profile(DARK, DARK_LINE, "#2B2230", BLUE, NAVY, right, True), 720, 116, stretch=(-1, 1))
    for side, on, color, ink in ((0, one, YELLOW, NAVY), (1, two, SKY, NAVY)):
        bubble = balloon(0, 0, 168, 92, 30, (108, 142, 150, 124) if not side else (26, 60, 18, 124), color) + "".join(rect(28, 26 + i * 26, w, 14, 7, ink) for i, w in enumerate((112, 72)))
        body += group(bubble, 176 if not side else 416, 24, scale=lerp(.62, 1, on), about=(146 if not side else 22, 124), opacity=lerp(.35, 1, on))
    return svg(760, 510, body)


@graphic("listening_ear", "Słuchające ucho", "people", "loop", rest=.1, tags="ucho słuchanie słuch uwaga dźwięk", scale=.22, x=.32)
def listening_ear(t):
    ear = "M286 214C296 122 246 50 168 50C82 50 34 118 38 206C41 262 54 306 80 352C104 398 122 454 184 456C236 457 262 420 252 376C246 350 258 334 272 308C286 280 285 246 286 214Z"
    body = path(ear, LIGHT) + path("M246 178C240 122 210 94 168 94C112 94 80 138 82 200C84 236 102 254 110 280", None, LIGHT_LINE, 17)
    body += path("M222 196C214 160 190 142 164 148C134 156 126 190 140 220C156 252 146 284 162 310C178 334 212 324 220 298C226 276 246 270 250 244C252 226 246 214 238 212C226 210 224 206 222 196Z", LIGHT_LINE) + path("M206 214C200 184 178 176 168 190C158 206 176 226 176 250C176 278 188 292 202 282C214 270 216 240 206 214Z", "#6E3B27")
    body += path("M286 232C262 212 232 216 226 240C222 258 236 270 230 292C248 292 268 300 276 296C288 276 284 256 286 232Z", LIGHT)
    arcs = ""
    for i in range(3):
        u = (t + i / 3) % 1
        r = lerp(262, 58, u)
        arcs += path(f"M{212 + r * cos(.52):.1f} {240 - r * sin(.52):.1f}A{r:.1f} {r:.1f} 0 0 1 {212 + r * cos(.52):.1f} {240 + r * sin(.52):.1f}", None, YELLOW, lerp(24, 14, u), opacity=f"{clamp(min(u * 6, (1 - u) * 3.2)):.2f}")
    return svg(500, 500, body + back_plate(arcs, 12))


@graphic("high_five", "Piątka", "people", "once", tags="piątka zgoda brawo razem sukces", scale=.24, x=.31)
def high_five(t):
    far = 1 - seg(t, .1, .42) ** 2 if t < .42 else .06 * sin(pi * seg(t, .42, .62))
    if t < .1: far = 1 + .14 * sin(pi * t / .1)
    back_hand = group(group(open_hand(DARK, DARK_LINE, True, BLUE, NAVY, .35 + .65 * clamp(far)), stretch=(-1, 1)), 372 + 80 * far, 380, -9 + 18 * far)
    front = group(open_hand(LIGHT, LIGHT_LINE, False, YELLOW, AMBER, .35 + .65 * clamp(far)), 268 - 90 * far, 384, 9 - 18 * far)
    stay = rays(316, 230, 186, 220, (-58, -29, 0, 29, 58), YELLOW, lerp(0, .5, seg(t, .4, .66))) if t > .4 else ""
    return svg(630, 510, back_hand + front + stay)


@graphic("handshake", "Uścisk dłoni", "people", "once", length=1.8, tags="uścisk dłoni zgoda współpraca powitanie umowa", scale=.42, x=.27)
def handshake(t):
    apart = 116 * (1 - inout(seg(t, .02, .3)))
    grip = inout(seg(t, .24, .36))
    shake = -17 * sin(2 * pi * 2 * seg(t, .36, .82)) * (1 - .3 * seg(t, .36, .82))
    cuff = lambda cloth, dark: path("M20 118H150V262H20Q12 190 20 118Z", cloth) + rect(138, 126, 34, 128, 10, WHITE) + rect(20, 226, 118, 36, 0, dark)
    # the far hand comes from the right: palm, thumb on top, finger tips curl round the lower edge of the near hand
    far = path("M540 142C500 136 470 132 436 140C410 128 372 118 344 128C322 140 318 200 330 232C372 262 440 264 480 250C506 242 526 242 540 242Z", DARK)
    far = "".join(group(rect(-150, -17, 170, 34, 17, DARK), 350, 158 + i * 27, (4, -2, -8, -16)[i] - 10 * grip, stretch=(lerp((.92, 1, .94, .76)[i], .3, grip), 1)) for i in range(4)) + far
    far_tips = "" if grip < .3 else "".join(group(rect(-17, -46, 34, 64, 17, DARK) + path("M-9 -14Q0 -9 9 -14", None, DARK_LINE, 5), 286 + i * 37, (268, 279, 280, 270)[i] + 26 * (1 - grip), (-24, -12, 0, 10)[i]) for i in range(4))
    far_thumb = path("M430 140C400 108 362 96 326 104C300 110 304 138 328 140C352 142 368 154 384 172C404 176 432 164 430 140Z", DARK) + path("M313 112C300 116 304 131 318 133Q326 122 322 111Z", "#D9A583")
    near = path("M160 140C196 138 226 128 262 120C300 112 340 122 372 146C392 160 404 178 408 200L400 232C376 262 330 270 290 262C246 254 204 244 160 246Z", LIGHT)
    fingers = "".join(group(rect(-22, -18, 128 - i * 9, 35, 17.5, LIGHT) + path(f"M{54 - i * 5} -8Q{60 - i * 5} 0 {54 - i * 5} 8", None, LIGHT_LINE, 5), 382 - i * 13, 172 + i * 28, 14 + i * 8 + 10 * (1 - grip), about=(0, 0)) + "" for i in range(4))
    gaps = "".join(path(f"M{374 - i * 13} {189 + i * 28}L{446 - i * 20} {213 + i * 35}", None, LIGHT_LINE, 6) for i in range(3))
    thumb = path("M250 124C284 92 330 76 372 88C398 96 396 124 370 126C346 128 330 140 318 160C290 172 256 156 250 124Z", LIGHT) + path("M383 95C396 101 393 116 380 119Q370 108 374 95Z", "#F9DCC8") + path("M318 160C330 140 346 128 370 126", None, LIGHT_LINE, 6)
    right = group(cuff(BLUE, NAVY), 700, 0, stretch=(-1, 1))
    left_side, right_side = group(cuff(YELLOW, AMBER) + near, -apart, 0), lambda what: group(what, apart, 0)
    body = right_side(right + far) + group(fingers + gaps, -apart, 0) + group(cuff(YELLOW, AMBER) + near, -apart, 0) + right_side(far_tips) + right_side(far_thumb) + group(thumb, -apart, 0)
    return svg(800, 400, group(body, 50, 14 + shake, about=(350, 190), scale=.87))


@graphic("clapping_hands", "Oklaski", "people", "loop", rest=.02, tags="oklaski brawa klaskanie uznanie publiczność", scale=.22, x=.32)
def clapping_hands(t):
    u = t * 3 % 1
    far = sin(pi * u) ** .8 if u > 0 else 0
    def hand(skin, dark, cloth, cloth_dark):
        nail = "#F9DCC8" if skin == LIGHT else "#D9A583"
        back_fingers = path("M4 -150C2 -190 6 -232 14 -258C22 -276 40 -272 40 -254V-120Z", dark)
        side = path("M-40 0C-50 -46 -54 -88 -42 -122C-34 -160 -22 -200 -6 -232C6 -252 30 -246 30 -224C28 -190 36 -160 38 -120C40 -70 34 -30 36 0Z", skin)
        thumb = path("M-22 -44C-22 -88 -4 -120 14 -154C24 -174 48 -164 43 -142C38 -116 44 -84 34 -52C26 -20 -18 -16 -22 -44Z", skin) + path("M-22 -44C-22 -88 -4 -120 14 -154C24 -174 48 -164 43 -142", None, dark, 6) + path("M24 -158C36 -162 42 -150 37 -136L25 -138Q20 -148 24 -158Z", nail)
        return back_fingers + side + path("M-4 -176Q6 -172 14 -176M-8 -168Q2 -163 12 -167", None, dark, 5) + thumb + path("M-58 0H56V96Q56 108 44 108H-46Q-58 108 -58 96Z", cloth) + rect(-60, -14, 118, 32, 12, cloth_dark)
    left = group(hand(LIGHT, LIGHT_LINE, YELLOW, AMBER), 184 - 24 * far, 372, 9 - 25 * far)
    right = group(group(hand(LIGHT, LIGHT_LINE, YELLOW, AMBER), stretch=(-1, 1)), 316 + 24 * far, 372, -9 + 25 * far)
    flash = rays(250, 210, 150, 196, (-62, -34, 34, 62), YELLOW, seg(u, -.3, .5), 15) + rays(250, 210, 132, 182, (0,), YELLOW, seg(u, -.3, .5), 15)
    return svg(500, 500, group(left + right + flash, -14, 8, 12, about=(250, 270), scale=.92))


@graphic("audience_rows", "Publiczność", "people", "loop", rest=.35, tags="publiczność widownia słuchacze wykład sala", scale=1, y=.32, animation={**STILL, "entrance": "slideUp"})
def audience_rows(t):
    hairs, cloths = ("#3A2A22", "#8A5A34", "#1F1D24", "#C99A55", "#5B3322", "#A9A39B"), (BLUE, YELLOW, "#4E7F78", CREAM, "#C4553F", SKY)
    def person(x, y, k, scale, raised=None, dim=0.0):
        hair, cloth = mix(hairs[k % 6], NAVY, dim), mix(cloths[(k * 5 + 1) % 6], NAVY, dim)
        skin, dark = ((LIGHT, LIGHT_LINE), (DARK, DARK_LINE), (LIGHT, LIGHT_LINE))[k % 3]
        skin = mix(skin, NAVY, dim)
        sway = 3.5 * sin(2 * pi * (t + k * .29))
        arm = ""
        if raised is not None:
            up = inout(seg(t, .08 + raised, .24 + raised)) * (1 - inout(seg(t, .7 + raised * .6, .88 + raised * .6)))
            arm = group(rect(-13, -56, 26, 130, 12, cloth) + rect(-9, -74, 18, 34, 8, skin) + rect(-15, -98, 30, 34, 11, skin) + "".join(rect(-15 + i * 7.6, (-114, -119, -117, -110)[i], 7.4, 30, 3.6, skin) for i in range(4)) + group(rect(-4, -20, 8, 24, 4, skin), -14, -74, -34), 54, 60 + 128 * (1 - up), 6 + 5 * sin(2 * pi * 3 * t) * up)
        body = arm + path("M-70 150V92C-70 62 -44 52 -20 46H20C44 52 70 62 70 92V150Z", cloth) + rect(-15, 16, 30, 40, 10, skin)
        kind = k % 4
        head = ellipse(-31, 4, 7, 11, skin) + ellipse(31, 4, 7, 11, skin)
        if kind == 0: head += path("M-31 -4C-34 -52 34 -52 31 -4C30 14 24 28 0 28C-24 28 -30 14 -31 -4Z", hair)
        elif kind == 1: head = path("M-33 0C-38 -54 38 -54 33 0C34 26 42 44 38 62Q0 76 -38 62C-42 44 -34 26 -33 0Z", hair)
        elif kind == 2: head += path("M-31 -4C-34 -52 34 -52 31 -4C30 14 18 26 0 26C-18 26 -30 14 -31 -4Z", hair) + circle(0, -46, 15, hair)
        else: head += path("M-30 -8C-32 -50 32 -50 30 -8C32 18 22 34 0 34C-22 34 -32 18 -30 -8Z", skin) + path("M-32 -10C-30 -2 -24 6 0 6C24 6 30 -2 32 -10C32 14 24 28 0 28C-24 28 -32 14 -32 -10Z", hair)
        return group(body + group(head, turn=sway, about=(0, 34)), x, y, scale=scale)
    body = "".join(person(76 + i * 121, 92, i * 5 + 2, .74, {4: 0}.get(i), .34) for i in range(8))
    body += "".join(person(66 + i * 145, 130, i * 7 + 4, 1, {4: .08}.get(i)) for i in range(7))
    return svg(1000, 200, clip(rect(0, 0, 1000, 200, 0, "#000"), body))


@graphic("guest_silhouette", "Tajemniczy gość", "people", "once", length=1.6, tags="gość sylwetka kto to zapowiedź anonim", scale=.26, x=.3)
def guest_silhouette(t):
    disc = circle(250, 214, 190, NAVY)
    bust = path("M96 420C96 330 142 300 206 288V252H294V288C358 300 404 330 404 420Z", "#76839C") + path("M174 166C168 68 332 68 326 166C327 236 296 272 250 272C204 272 173 236 174 166Z", "#93A0B8") + path("M206 250Q250 284 294 250V276Q250 306 206 276Z", "#5D6A84")
    turn = cos(2 * pi * inout(seg(t, .06, .52)))
    mark = path("M212 142C212 92 290 92 290 142C290 172 252 172 252 206", None, YELLOW, 27) + circle(252, 246, 17, YELLOW)
    out_ = back(seg(t, .5, .74), .9) if t > .5 else 0
    plate = clip(rect(250 - 224 * max(out_, .001), 366, 448 * max(out_, .001), 110, 0, "#000"), rect(36, 376, 428, 84, 18, WHITE, FOG, 10) + rect(58, 394, 16, 48, 8, YELLOW) + rect(94, 396, 240, 18, 9, FOG) + rect(94, 428, 150, 13, 6.5, "#DCE1EA")) if out_ > .02 else ""
    return svg(500, 480, disc + clip(circle(250, 214, 184, "#000"), bust) + circle(250, 214, 190, None, YELLOW, 18) + group(mark, about=(251, 180), stretch=(turn if abs(turn) > .04 else .04, 1)) + plate)


# MARK: Cards and bubbles

@graphic("question_answer", "Pytanie i odpowiedź", "labels", "once", length=1.5, tags="pytanie odpowiedź wywiad faq karta", scale=.2, x=.33)
def question_answer(t):
    u = inout(seg(t, .06, .42))
    c = cos(pi * (1 - u))
    drop = back(seg(t, .5, .74), 1) if t > .5 else 0
    def card(color, letter, ink, lines):
        return rect(0, 0, 400, 220, 34, color, FOG if color == WHITE else None, 10) + rect(24, 24, 128, 172, 22, ink) + label(88, 146, letter, 104, color) + "".join(rect(182, 54 + i * 44, w, 22, 11, lines) for i, w in enumerate((178, 178, 104)))
    front = card(YELLOW, "P", NAVY, "#B77F0C") if c > 0 else rect(0, 0, 400, 220, 34, BLUE) + rect(22, 22, 356, 176, 20, None, SKY, 10) + path("M200 70L240 110L200 150L160 110Z", SKY)
    answer = group(card(WHITE, "O", BLUE, FOG), 40, lerp(26, 262, drop)) if drop > 0 else ""
    return svg(480, 510, answer + group(front, 40, 26, about=(200, 110), stretch=(1, max(.03, abs(c)))))


@graphic("typing_dots", "Ktoś pisze", "labels", "loop", rest=.2, tags="pisze trzy kropki wiadomość czekanie dymek", scale=.17, x=.33, y=-.1)
def typing_dots(t):
    body = circle(76, 262, 30, FOG) + circle(38, 312, 15, FOG) + rect(34, 34, 432, 224, 112, WHITE, FOG, 12)
    for i in range(3):
        hop = max(0, sin(2 * pi * (t * 1 - i * .13))) ** 1.5 if 0 <= (t - i * .13) % 1 <= .5 else 0
        body += circle(150 + i * 100, 158 - 42 * hop, 33, mix("#7D8BA6", BLUE, hop))
    return svg(500, 350, body)


@graphic("bubble_thought", "Dymek myśli", "labels", "once", tags="myśl dymek zastanowienie chmurka wyobraźnia", scale=.3, x=.27, y=-.15)
def bubble_thought(t):
    def cloud(color, stroke=None): return path("M150 306C78 312 34 268 48 214C18 164 64 104 124 112C146 46 232 28 282 66C336 22 424 40 444 98C516 92 562 142 546 196C574 250 530 306 462 296C424 338 350 340 312 312C268 346 186 344 150 306Z", color, stroke, 12)
    body = ""
    for i, (x, y, r) in enumerate(((66, 446, 18), (126, 386, 31))):
        p = back(seg(t, .02 + i * .14, .2 + i * .14), 1.7)
        body += circle(x, y, max(r * p, 0), WHITE, FOG, 12) if p > .05 else ""
    p = back(seg(t, .32, .7), 1) if t > .32 else 0
    return svg(600, 480, body + (group(cloud(WHITE, FOG) + clip(cloud("#000"), path("M40 250C90 330 180 300 210 284C260 330 340 316 372 286C430 312 520 290 560 220V350H40Z", "#E3E8F1")), scale=p, about=(180, 320)) if p > .03 else ""))


@graphic("bubble_clash", "Spór dwóch dymków", "labels", "loop", rest=.25, tags="spór kłótnia konflikt dyskusja różnica zdań", scale=.38, y=-.12)
def bubble_clash(t):
    push = .5 - .5 * cos(2 * pi * 2 * t)
    jag = random.Random(4)
    def burst(x, y, a, b, tail, color, dark):
        points = []
        for i in range(28):
            g, far = 2 * pi * i / 28, 1 if i % 2 == 0 else .77
            if i % 2 == 0: far += jag.uniform(-.05, .07)
            points.append((x + a * far * cos(g), y + b * far * sin(g)))
        points[tail[0]] = (tail[1], tail[2])
        return poly(points, color, color, 12) + "".join(rect(x - w / 2, y - 40 + i * 34, w, 18, 9, dark) for i, w in enumerate((150, 170, 96)))
    left = group(burst(204, 190, 172, 156, (10, 60, 412), YELLOW, NAVY), 20 * push - 4, 0, 2.5 * push, about=(204, 190))
    right = group(burst(596, 190, 172, 156, (4, 740, 412), RED, WHITE), 4 - 20 * push, 0, -2.5 * push, about=(596, 190))
    bolt = poly([(432, 40), (352, 206), (398, 206), (366, 352), (450, 172), (404, 172)], WHITE, NAVY, 12)
    flash = seg(push, .55, .9)
    return svg(800, 440, left + right + group(bolt, scale=.9 + .16 * flash, about=(400, 196)) + (rays(400, 196, 158, 182, (-14, 14, 166, 194), YELLOW, .5, 14) if flash > .3 else ""))


@graphic("bubble_stack", "Wiadomości na czacie", "labels", "once", length=1.8, tags="czat wiadomości rozmowa komentarze sms", scale=.24, x=.31)
def bubble_stack(t):
    sizes = ((0, 300, 88, 1), (1, 270, 88, 1), (0, 340, 124, 2), (1, 210, 88, 1))
    came = [inout(seg(t, .02 + i * .2, .2 + i * .2)) for i in range(4)]
    body, y = "", 34
    tops = []
    for _, _, h, _ in sizes:
        tops.append(y); y += h + 24
    for i, (side, w, h, rows) in enumerate(sizes):
        if came[i] <= .01: continue
        x, y = 36 if not side else 464 - w, tops[i] + sum((sizes[k][2] + 24) * (1 - came[k]) for k in range(i + 1, 4))
        color, ink = (WHITE, "#8795AF") if not side else (YELLOW, "#A56E08")
        tail = f"M{x + 6} {y + h - 34}Q{x + 6} {y + h + 8} {x - 14} {y + h + 6}Q{x + 26} {y + h + 12} {x + 46} {y + h - 12}Z" if not side else f"M{x + w - 6} {y + h - 34}Q{x + w - 6} {y + h + 8} {x + w + 14} {y + h + 6}Q{x + w - 26} {y + h + 12} {x + w - 46} {y + h - 12}Z"
        piece = path(tail, color) + rect(x, y, w, h, 38, color) + "".join(rect(x + 34, y + 35 + k * 36, (w - 68) * (1 if k == 0 else .6), 18, 9, ink) for k in range(rows))
        body += group(piece, scale=lerp(.6, 1, came[i]), about=(x if not side else x + w, y + h), opacity=clamp(came[i] * 2.5))
    return svg(500, 516, back_plate(body, 8, .25))


@graphic("quote_card", "Karta cytatu", "marks", "once", tags="cytat karta autor słowa sentencja", scale=.44, y=.12, animation=STILL)
def quote_card(t):
    bar, wide, author = inout(seg(t, 0, .24)), inout(seg(t, .2, .6)), inout(seg(t, .62, .8))
    mark = lambda x: path(f"M{x} 150V112Q{x} 70 {x + 42} 62V82Q{x + 26} 88 {x + 26} 108H{x + 44}V150Z", GOLD)
    card = rect(48, 34, 704, 372, 14, CREAM) + mark(104) + mark(162) + rect(104, 340, 46, 10, 5, GOLD) + rect(166, 335, 230 * author, 18, 9, "#8C7A5F")
    body = shade(clip(rect(40, 0, 712 * wide + 8, 470, 0, "#000"), card), 10, 7, .4) if wide > .02 else ""
    return svg(800, 450, body + rect(34, 34 + 186 * (1 - bar), 24, 372 * bar, 8, GOLD))


@graphic("chapter_card", "Tytuł rozdziału", "labels", "once", tags="rozdział temat część tytuł spis", scale=.55, y=.2, animation=STILL)
def chapter_card(t):
    ring, along = inout(seg(t, .02, .46)), inout(seg(t, .38, .78))
    body = drawn("M184 100A78 78 0 1 1 183.9 98", ring, YELLOW, 14) + drawn("M208 100H766", along, YELLOW, 14)
    if along > .97: body += circle(766, 100, 15, YELLOW)
    return svg(800, 200, circle(106, 100, 72, NAVY, opacity=round(ring, 3)) + back_plate(body, 10))


@graphic("split_talk_frame", "Dwa okna rozmowy", "marks", "loop", rest=.2, tags="rozmowa online dwa okna wideorozmowa podział goście", scale=1.2, animation=STILL)
def split_talk_frame(t):
    first = inout(seg(t, 0, .08)) * (1 - inout(seg(t, .42, .5))) if t < .97 else 0
    second, body = inout(seg(t, .5, .58)) * (1 - inout(seg(t, .92, 1))), ""
    for i, (y, on) in enumerate(((24, first), (484, second))):
        body += rect(24, y, 472, 412, 40, None, NAVY, 30) + rect(24, y, 472, 412, 40, None, mix(FOG, YELLOW, on), 14 + 6 * on)
        body += rect(52, y + 318, 300, 66, 20, NAVY) + rect(130, y + 342, 180, 18, 9, WHITE)
        for k in range(3):
            h = 12 + 24 * on * abs(sin(2 * pi * (3 * t + k * .21)))
            body += rect(74 + k * 15, y + 351 - h / 2, 10, h, 5, mix(FOG, YELLOW, on))
    return svg(520, 920, body)


@graphic("portrait_round", "Okrągły portret", "marks", "once", tags="portret ramka koło osoba gość", scale=.3, x=.28, animation=STILL)
def portrait_round(t):
    p = inout(seg(t, .04, .74))
    a = 2 * pi * p - pi / 2
    ring = drawn("M250 32A218 218 0 1 1 249.9 32", p, YELLOW, 18)
    tip = circle(250 + 218 * cos(a), 250 + 218 * sin(a), 17, YELLOW) if .01 < p < .99 else ""
    return svg(500, 500, back_plate(circle(250, 250, 186, None, WHITE, 14) + ring + tip, 10))


# MARK: Studio

@graphic("headphones", "Słuchawki", "objects", "loop", rest=.15, tags="słuchawki słuchanie podcast dźwięk odsłuch", scale=.22, x=.32)
def headphones(t):
    f = 4 * sin(2 * pi * 2 * t)
    body = path(f"M{116 - f:.1f} 300V230C{116 - f:.1f} 20 {384 + f:.1f} 20 {384 + f:.1f} 230V300", None, BLUE, 34) + path(f"M{150 - f * .6:.1f} 150C176 62 324 62 {350 + f * .6:.1f} 150", None, YELLOW, 22)
    arcs = ""
    for side in (-1, 1):
        cup = rect(64, 244, 62, 178, 30, BLUE) + path("M74 300V366", None, SKY, 10) + rect(118, 232, 58, 202, 28, NAVY) + rect(112, 252, 22, 162, 8, YELLOW)
        body += group(group(cup, -f, 0) if side < 0 else group(group(cup, -f, 0), 500, 0, stretch=(-1, 1)))
        for k in (0, .5):
            u = (t * 2 + k) % 1
            r = 26 + 36 * u
            x = 250 + side * 172
            arcs += path(f"M{x + side * r * .8:.1f} {333 - r:.1f}A{r * 1.25:.1f} {r * 1.25:.1f} 0 0 {1 if side > 0 else 0} {x + side * r * .8:.1f} {333 + r:.1f}", None, YELLOW, 15, opacity=f"{clamp(min(u * 5, (1 - u) * 2.5)):.2f}")
    return svg(560, 460, group(back_plate(arcs, 10) + body, 30, 0))


@graphic("studio_mic_arm", "Mikrofon na ramieniu", "objects", "once", length=1.6, tags="mikrofon ramię studio radio nagranie", ways=("Wysuwa się", "Chowa się"), scale=.36, x=-.24, y=-.12)
def studio_mic_arm(t):
    u = back(seg(t, .06, .66), .6) if t > .06 else 0
    a, b = lerp(82, 47, u) * pi / 180, lerp(-68, -8, u) * pi / 180
    x0, y0 = 58, 64
    x1, y1 = x0 + 250 * cos(a), y0 + 250 * sin(a)
    x2, y2 = x1 + 236 * cos(b), y1 + 236 * sin(b)
    def rod(xa, ya, xb, yb):
        n = math.dist((xa, ya), (xb, yb))
        nx, ny = -(yb - ya) / n * 11, (xb - xa) / n * 11
        coil = "M" + "L".join(f"{lerp(xa, xb, .16 + .4 * i / 14) + nx * (3 if i % 2 else 1.9):.1f} {lerp(ya, yb, .16 + .4 * i / 14) + ny * (3 if i % 2 else 1.9):.1f}" for i in range(15))
        return path(coil, None, FOG, 6) + line(xa + nx, ya + ny, xb + nx, yb + ny, BLUE, 12) + line(xa - nx, ya - ny, xb - nx, yb - ny, BLUE, 12)
    cable = path(f"M{x1:.1f} {y1:.1f}Q{(x1 + x2) / 2:.1f} {(y1 + y2) / 2 + 62:.1f} {x2:.1f} {y2 + 8:.1f}", None, NAVY, 12)
    mic = path("M-62 26H62", None, FOG, 14) + path("M-62 26V96M62 26V96", None, FOG, 14) + rect(-10, 0, 20, 30, 6, FOG)
    mic += rect(-48, 36, 96, 108, 22, NAVY) + rect(-48, 52, 96, 10, 0, "#2C436F") + rect(-48, 118, 96, 20, 0, YELLOW) + path("M-52 144H52V190C52 232 -52 232 -52 190Z", "#3C4A66") + "".join(line(-34, 164 + i * 18, 34, 164 + i * 18, "#5E6E8F", 6) for i in range(3)) + circle(-62, 92, 13, BLUE) + circle(62, 92, 13, BLUE)
    body = rect(24, 24, 68, 84, 16, NAVY) + rect(24, 40, 68, 12, 0, BLUE) + cable + rod(x0, y0, x1, y1) + rod(x1, y1, x2, y2)
    body += circle(x0, y0, 24, BLUE) + circle(x0, y0, 9, YELLOW) + circle(x1, y1, 27, BLUE) + circle(x1, y1, 10, YELLOW) + group(mic, x2, y2) + circle(x2, y2, 20, BLUE) + circle(x2, y2, 8, YELLOW)
    return svg(600, 500, body)


@graphic("level_meter", "Wskaźnik głośności", "music", "loop", rest=.3, tags="głośność poziom dźwięk miernik nagrywanie", scale=.13, x=.37)
def level_meter(t):
    def level(u, k): return clamp(.5 + .23 * sin(2 * pi * (3 * u + k * .11)) + .17 * sin(2 * pi * (5 * u + .3 + k * .2)) + .11 * sin(2 * pi * (8 * u + k * .37)), .06, 1)
    body, n = rect(24, 24, 252, 472, 36, NAVY, BLUE, 14), 12
    for k in (0, 1):
        now, peak = level(t, k), max(level(t - i / 72, k) - .55 * i / 72 for i in range(72))
        for i in range(n):
            color = GREEN if i < 7 else YELLOW if i < 10 else RED
            on = i < round(now * n)
            top = i == min(n - 1, round(peak * n))
            body += rect(56 + k * 102, 436 - i * 35, 86, 25, 7, color if on or top else mix(color, NAVY, .78))
    return svg(300, 520, body)


@graphic("recorder", "Dyktafon", "objects", "loop", rest=.1, tags="dyktafon nagrywanie wywiad reporter głos", scale=.14, x=.36)
def recorder(t):
    body = "".join(group(rect(-30, -46, 60, 92, 26, FOG) + "".join(line(-16, y, 16, y, "#7D8BA6", 6) for y in (-22, -6, 10)), x, 74, turn) for x, turn in ((96, 16), (204, -16)))
    body += rect(30, 98, 240, 440, 44, BLUE) + rect(48, 116, 204, 404, 30, NAVY) + rect(262, 210, 16, 70, 6, SKY)
    body += rect(62, 134, 176, 152, 16, "#DDEBC8")
    tenth = int(t * 20) % 10
    body += label(78, 182, "07:4", 36, NAVY, "start") + label(177, 182, tenth, 36, NAVY)
    for i in range(11):
        h = 8 + 50 * abs(sin(2 * pi * (i / 11 - t)) * sin(2 * pi * (2 * (i / 11 - t) + .13)))
        body += rect(76 + i * 14, 238 - h / 2, 8, h, 4, NAVY)
    lamp = .5 + .5 * cos(2 * pi * 2 * t)
    body += glow(150, 366, 66, RED, .55 * lamp) + circle(150, 366, 42, "#0B1428") + circle(150, 366, 29, mix("#5C1B22", "#FF4A40", lamp))
    body += "".join(circle(x, 462, 26, BLUE) for x in (88, 150, 212)) + path("M96 450L80 462L96 474Z", WHITE, WHITE, 5) + path("M205 450L221 462L205 474Z", WHITE, WHITE, 5) + rect(140, 452, 20, 20, 3, WHITE)
    return svg(300, 564, body)


@graphic("sound_wave_ring", "Głos w kole", "music", "loop", rest=.3, tags="głos fala koło podcast dźwięk", scale=.32, x=.27)
def sound_wave_ring(t):
    body, n = circle(250, 250, 148, None, YELLOW, 14), 40
    for i in range(n):
        g = 2 * pi * i / n
        v = .5 + .5 * sin(3 * g + 2 * pi * t) * sin(5 * g - 2 * pi * 2 * t) + .25 * sin(8 * g + 2 * pi * 3 * t)
        far = 184 + 46 * clamp(v)
        body += line(250 + 172 * cos(g), 250 + 172 * sin(g), 250 + far * cos(g), 250 + far * sin(g), mix(YELLOW, WHITE, clamp(v * 1.2 - .5)), 13)
    return svg(500, 500, back_plate(body, 10, .45))


@graphic("mute_speaker", "Wyciszenie", "objects", "once", tags="wyciszenie cisza głośnik bez dźwięku milczenie", ways=("Wycisza", "Włącza dźwięk"), scale=.19, x=.33)
def mute_speaker(t):
    off, slash, arcs = inout(seg(t, .08, .42)), inout(seg(t, .38, .72)), ""
    for i, r in enumerate((84, 142, 200)):
        gone = clamp(off * 1.8 - (2 - i) * .4)
        if gone < .98:
            q = r - 40 * gone
            arcs += path(f"M{262 + q * cos(.72):.1f} {230 - q * sin(.72):.1f}A{q:.1f} {q:.1f} 0 0 1 {262 + q * cos(.72):.1f} {230 + q * sin(.72):.1f}", None, YELLOW, 30, opacity=f"{1 - gone:.2f}")
    speaker = path("M48 174H122L236 78V382L122 286H48Q36 286 36 274V186Q36 174 48 174Z", WHITE, WHITE, 18) + clip(rect(0, 230, 260, 200, 0, "#000"), path("M48 174H122L236 78V382L122 286H48Q36 286 36 274V186Q36 174 48 174Z", FOG, FOG, 18))
    body = back_plate(speaker + arcs, 18, .85)
    if slash > 0: body += drawn("M72 48L408 412", slash, NAVY, 62) + drawn("M72 48L408 412", slash, RED, 34)
    return svg(500, 460, body)


@graphic("coffee_cup", "Kubek kawy", "objects", "loop", tags="kawa herbata kubek para spotkanie", scale=.2, x=.33, y=.12)
def coffee_cup(t):
    steam = ""
    for x, late in ((196, 0), (272, .5)):
        left, right = [], []
        for i in range(31):
            v = i / 30
            y, wide = 208 - 166 * v, 11 * sin(pi * min(1, v * 1.02)) ** .7 + 1
            mid = x + (6 + 20 * v) * sin(2 * pi * (v * 1.1 - t + late))
            left.append((mid - wide, y)); right.append((mid + wide, y))
        steam += poly(left + right[::-1], WHITE)
    body = ellipse(250, 462, 198, 22, "#D9DDE6") + path("M52 456Q90 486 180 488H320Q410 486 448 456Z", FOG) + ellipse(250, 456, 198, 18, WHITE)
    body += path("M368 262C446 250 456 372 344 376", None, AMBER, 30)
    cup = "M100 232H384C384 344 348 448 284 456H200C136 448 100 344 100 232Z"
    body += path(cup, YELLOW) + clip(path(cup, YELLOW), rect(306, 220, 100, 260, 0, "#000000", opacity=.14) + path("M130 262C134 330 150 382 174 414", None, "#FFE28A", 14)) + ellipse(242, 232, 142, 20, "#FFE28A") + ellipse(242, 234, 122, 13, "#5A3420")
    return svg(500, 504, back_plate(steam, 10, .4) + body)


# MARK: Time and playing

@graphic("clock_talk", "Zegar", "time", "once", length=2, tags="zegar czas godzina minuta długo", scale=.18, x=.34, y=-.12)
def clock_talk(t):
    p = inout(seg(t, .03, .9))
    body = circle(250, 250, 218, BLUE) + circle(250, 250, 184, WHITE)
    body += "".join(line(250 + 160 * sin(i * pi / 6), 250 - 160 * cos(i * pi / 6), 250 + (134 if i % 3 == 0 else 148) * sin(i * pi / 6), 250 - (134 if i % 3 == 0 else 148) * cos(i * pi / 6), NAVY if i % 3 == 0 else FOG, 16 if i % 3 == 0 else 11) for i in range(12))
    if 0 < p < 1:
        a = 2 * pi * p
        body += path(f"M250 250V130A120 120 0 {int(p > .5)} 1 {250 + 120 * sin(a):.1f} {250 - 120 * cos(a):.1f}Z", YELLOW, opacity=f"{.45 * (1 - seg(t, .8, .9)):.2f}")
    return svg(500, 500, body + group(line(250, 272, 250, 164, NAVY, 26), turn=30 * p, about=(250, 250)) + group(line(250, 282, 250, 116, RED, 16), turn=360 * p, about=(250, 250)) + circle(250, 250, 21, RED) + circle(250, 250, 8, WHITE))


@graphic("timestamp_chip", "Znacznik czasu", "time", "once", length=1.6, tags="czas minuta znacznik fragment moment", scale=.26, x=.28, y=.24)
def timestamp_chip(t):
    body = rect(26, 26, 548, 148, 74, NAVY, BLUE, 12) + circle(104, 100, 46, YELLOW) + path("M92 78L124 100L92 122Z", NAVY, NAVY, 10)
    window = ""
    for i, (digit, x) in enumerate(zip((1, 2, 3, 4), (212, 282, 392, 462))):
        way = (digit + 10 * max(0, i - 1)) * inout(seg(t, .04, .56 + i * .08))
        for n in range(int(way) - 1, int(way) + 3):
            if n >= 0 and abs(n - way) < 1.2: window += label(x, 131 + (n - way) * 104, n % 10, 88, WHITE)
    return svg(600, 200, body + clip(rect(160, 48, 380, 104, 0, "#000"), window) + circle(337, 82, 10, YELLOW) + circle(337, 120, 10, YELLOW))


@graphic("skip_forward", "Przewiń dalej", "music", "once", tags="przewiń dalej pomiń piętnaście sekund odtwarzacz", scale=.17, x=.34)
def skip_forward(t):
    p = inout(seg(t, .1, .66)) if t > .1 else antic(t)
    a, r = 292 * pi / 180, 172
    ring = path(f"M{250 + r * sin(a):.1f} {262 - r * cos(a):.1f}A{r} {r} 0 1 0 250 90", None, WHITE, 32)
    head = poly([(236, 34), (326, 90), (236, 146)], YELLOW, YELLOW, 18)
    push = 16 * sin(pi * seg(t, .6, .8))
    ring = path(f"M250 90A{r} {r} 0 1 0 {250 + r * sin(1.0):.1f} {262 - r * cos(1.0):.1f}", None, WHITE, 32)
    ring += head
    return svg(500, 500, back_plate(group(group(ring, turn=360 * p, about=(250, 262)) + label(250, 312, "15", 138, WHITE), push, 0, scale=.93, about=(230, 240)), 20, .85))


@graphic("play_button", "Odtwórz lub pauza", "music", "once", tags="odtwórz pauza start odtwarzacz przycisk", ways=("Odtwarza", "Zatrzymuje"), scale=.17, x=.34)
def play_button(t):
    press, m = sin(pi * seg(t, .04, .36)), inout(seg(t, .22, .62))
    def shape(a, b): return [(lerp(x1, x2, m), lerp(y1, y2, m)) for (x1, y1), (x2, y2) in zip(a, b)]
    left = shape([(196, 146), (263, 198), (263, 302), (196, 354)], [(176, 156), (218, 156), (218, 344), (176, 344)])
    right = shape([(262, 197), (332, 250), (332, 250), (262, 303)], [(282, 156), (324, 156), (324, 344), (282, 344)])
    body = circle(250, 250, 208, mix(YELLOW, AMBER, .5 * press)) + circle(250, 250, 178, None, "#FFE28A", 10)
    return svg(500, 500, circle(250, 262, 208, AMBER) + group(body + poly(left, NAVY, NAVY, 22) + poly(right, NAVY, NAVY, 22), 0, 9 * press, scale=1 - .05 * press, about=(250, 250)))


# MARK: Things and feelings

@graphic("scales_opinions", "Waga argumentów", "objects", "once", length=1.8, tags="waga argumenty za i przeciw sprawiedliwość porównanie", scale=.27, x=.29)
def scales_opinions(t):
    fall = seg(t, .08, .34) ** 2
    tilt = lerp(-13, 13, settle(seg(t, .34, .9)) if t < .9 else 1) if t > .34 else -13
    a, body = tilt * pi / 180, ""
    body += rect(180, 454, 240, 30, 14, BLUE) + path("M250 456Q286 440 288 400V118H312V400Q314 440 350 456Z", BLUE) + rect(288, 118, 10, 300, 5, SKY)
    ends = [(300 + s * 200 * cos(a), 112 + s * 200 * sin(a)) for s in (-1, 1)]
    for s, (x, y) in zip((-1, 1), ends):
        body += path(f"M{x - 70:.1f} {y + 190:.1f}L{x:.1f} {y:.1f}L{x + 70:.1f} {y + 190:.1f}", None, GOLD, 10)
        size, color, dark = (74, YELLOW, AMBER) if s < 0 else (104, RED, WINE)
        drop = 0 if s < 0 else (1 - fall) * -(y + 190 - size - 26)
        block = rect(x - size / 2, y + 184 - size + drop, size, size, 12, color) + rect(x - size / 2 + 14, y + 184 - size + 18 + drop, size - 28, 12, 6, dark) + rect(x - size / 2 + 14, y + 184 - size + 40 + drop, (size - 28) * .6, 12, 6, dark)
        body += (block if s < 0 or t > .06 else "") + path(f"M{x - 88:.1f} {y + 184:.1f}H{x + 88:.1f}Q{x + 70:.1f} {y + 232:.1f} {x:.1f} {y + 232:.1f}Q{x - 70:.1f} {y + 232:.1f} {x - 88:.1f} {y + 184:.1f}Z", GOLD) + rect(x - 92, y + 178, 184, 14, 7, "#F4D693")
    beam = path("M92 104Q300 78 508 104V120Q300 124 92 120Z", GOLD, GOLD, 10)
    return svg(600, 510, body + group(beam, turn=tilt, about=(300, 112)) + circle(300, 112, 30, NAVY) + circle(300, 112, 14, YELLOW) + "".join(circle(x, y, 12, NAVY) for x, y in ends))


@graphic("heart_beating", "Bijące serce", "people", "loop", rest=.12, tags="serce bicie miłość wzruszenie emocje", scale=.18, x=.33)
def heart_beating(t):
    def beat(a): return sin(pi * seg(t, a, a + .17)) ** 2
    size = 1 + .11 * beat(.04) + .075 * beat(.24)
    heart = "M250 438C170 380 42 292 42 178C42 106 94 62 150 62C196 62 232 86 250 122C268 86 304 62 350 62C406 62 458 106 458 178C458 292 330 380 250 438Z"
    line_ = "M20 254H150L176 254L200 196L236 326L272 160L300 278L318 254H480"
    u = seg(t, 0, .8)
    pulse = path(line_, None, WHITE, 13, pathLength=1, stroke_dasharray=f"{.42 * min(1, u * 3, (1 - u) * 4):.3f} 3", stroke_dashoffset=f"{-lerp(0, .9, u):.3f}") if 0 < u < .99 else ""
    body = path(heart, RED) + clip(path(heart, RED), path("M458 120C470 300 330 390 250 440L230 452H480V120Z", "#000000", opacity=.0) + path("M430 84C440 230 330 330 176 384L250 450L480 330V84Z", "#000000", opacity=.15) + path("M96 176C96 142 118 118 148 114", None, "#FF9A93", 22) + path(line_, None, WINE, 13) + pulse)
    return svg(500, 500, group(body, scale=.93 * size, about=(250, 250)))


@graphic("tear_drop", "Łza", "people", "once", length=2, rest=.62, tags="łza płacz smutek wzruszenie oko", scale=.2, x=.33)
def tear_drop(t):
    face = circle(230, 226, 200, LIGHT)
    lid = path("M84 196C120 118 330 110 378 206C330 262 140 262 84 196Z", "#DE9F78")
    lash = path("M82 198C140 262 326 266 380 206", None, "#3B2320", 18)
    for x, y, dx, dy in ((108, 222, -28, 26), (152, 243, -19, 34), (204, 253, -6, 38), (258, 253, 8, 37), (310, 242, 20, 32), (352, 224, 28, 24)): lash += path(f"M{x} {y}Q{x + dx * .3} {y + dy * .8} {x + dx} {y + dy}", None, "#3B2320", 12)
    brow = path("M92 116Q210 36 356 104", None, "#5A3521", 24)
    grow, run, fall = inout(seg(t, .02, .3)), inout(seg(t, .3, .7)), seg(t, .72, .97) ** 2
    x, y = 282 + 14 * run, 262 + 112 * run + 190 * fall
    s = (.25 + .75 * grow) * (1 + .1 * run)
    drop = group(path("M0 -46C8 -24 30 -4 30 20C30 40 16 52 0 52C-16 52 -30 40 -30 20C-30 -4 -8 -24 0 -46Z", "#5FB4F2") + path("M-14 20C-14 30 -8 36 0 37", None, WHITE, 9), x, y, scale=s, opacity=1 - seg(t, .95, 1))
    trace = line(282, 262, x - 2, min(y, 420) - 10, "#A9D4F0", 13, opacity=f"{.75 * (1 - seg(t, .8, 1)):.2f}") if run > .05 else ""
    wet = path("M196 256Q250 262 306 248", None, "#5FB4F2", 11, opacity=f"{grow * (1 - .6 * seg(t, .8, 1)):.2f}")
    return svg(460, 580, face + clip(face, ellipse(230, 340, 74, 40, "#E58F78", opacity=.35) + clip(face, trace)) + lid + brow + lash + wet + (drop if t < .995 else ""))


@graphic("notebook_pen", "Notatki długopisem", "paper", "once", length=2, tags="notatki zeszyt długopis pisanie zapis", scale=.32, x=.27)
def notebook_pen(t):
    body = rect(30, 74, 580, 384, 26, BLUE) + rect(48, 60, 270, 380, 16, "#E9DFC9") + rect(322, 60, 270, 380, 16, "#E9DFC9") + rect(48, 54, 270, 374, 16, CREAM) + rect(322, 54, 270, 374, 16, CREAM) + rect(296, 54, 24, 374, 0, "#D9CDB2") + rect(320, 54, 20, 374, 0, "#E9DFC9")
    body += "".join(rect(82, 106 + i * 50, w, 14, 7, "#8C93A6") for i, w in enumerate((190, 170, 196, 120, 184, 90))) + rect(82, 106, 110, 14, 7, YELLOW)
    body += "".join(line(302, 88 + i * 44, 338, 88 + i * 44, FOG, 12) for i in range(8))
    spots, wide = [(366, 128 + i * 88) for i in range(3)], (192, 192, 128)
    px, py = 366, 128
    for i, ((x, y), w) in enumerate(zip(spots, wide)):
        p = seg(t, .05 + i * .27, .27 + i * .27)
        points = [(x + w * k / 160, y - (15 + 6 * sin(k * .11 + i)) * sin(w * k / 160 * 2 * pi / 27) * (.12 if k % 58 > 50 else 1)) for k in range(161)]
        body += path(f"M{x - 4} {y + 24}H564", None, "#D9CDB2", 5)
        if p > 0:
            part = points[:max(2, round(p * 160) + 1)]
            body += path("M" + "L".join(f"{a:.1f} {b:.1f}" for a, b in part), None, NAVY, 10)
            px, py = part[-1]
        if p >= 1 and i < 2:
            q = inout(seg(t, .27 + i * .27, .32 + i * .27))
            px, py = lerp(points[-1][0], spots[i + 1][0], q), lerp(points[-1][1], spots[i + 1][1], q) - 26 * sin(pi * q)
    rest_ = inout(seg(t, .84, .96))
    px, py = px + 24 * rest_, py - 6 * rest_
    pen = path("M0 0L-15 -44H15Z", "#F2D2A0") + path("M0 0L-6 -17H6Z", NAVY) + rect(-17, -176, 34, 136, 6, RED) + rect(-17, -176, 11, 136, 5, "#F27A74") + rect(-19, -92, 38, 16, 5, GOLD) + rect(-15, -206, 30, 36, 9, WINE) + rect(12, -190, 11, 70, 5, GOLD)
    return svg(720, 542, group(body + group(pen, px, py, 38), 0, 64))


@graphic("bell_reminder", "Dzwonek", "objects", "loop", rest=.12, tags="dzwonek przypomnienie subskrypcja sygnał uwaga", scale=.2, x=.33, y=-.1)
def bell_reminder(t):
    turn, late = 17 * sin(2 * pi * 2 * t), 17 * sin(2 * pi * (2 * t - .12))
    clapper = group(line(250, 250, 250, 418, WOOD, 14) + circle(250, 424, 27, AMBER), turn=-late * .9, about=(250, 250))
    shell = "M250 176C306 176 326 214 332 272C338 332 356 366 384 392Q392 412 372 412H128Q108 412 116 392C144 366 162 332 168 272C174 214 194 176 250 176Z"
    bell = clapper + path(shell, YELLOW) + clip(path(shell, YELLOW), path("M300 170C330 250 320 340 356 420H420V170Z", "#000000", opacity=.15) + path("M214 226C200 262 204 310 186 346", None, "#FFE9A8", 17)) + rect(112, 388, 276, 28, 14, AMBER)
    bell += rect(236, 136, 28, 48, 6, AMBER) + path("M226 140C220 104 222 70 232 48C238 32 262 32 268 48C278 70 280 104 274 140Z", WOOD) + path("M238 62C234 84 234 104 236 122", None, "#C98A5C", 8)
    arcs = ""
    for side in (-1, 1):
        u = (2 * t + (0 if side < 0 else .5) - .2) % 1
        if u < .6:
            for r in (0, 38): arcs += path(f"M{250 + side * (170 + r + 20 * u):.1f} {228 - r * .5}Q{250 + side * (204 + r * 1.1 + 20 * u):.1f} 290 {250 + side * (182 + r + 20 * u):.1f} {348 + r * .5}", None, YELLOW, 15, opacity=f"{clamp(min(u * 9, (.6 - u) * 5)):.2f}")
    return svg(500, 490, back_plate(arcs, 10) + group(bell, turn=turn, about=(250, 90)))


@graphic("armchair_pair", "Dwa fotele", "objects", tags="fotele studio wywiad rozmowa spotkanie", scale=.46, y=.16)
def armchair_pair(t):
    def chair(main, dark, light):
        legs = path("M52 380L40 430M228 380L240 430", None, WOOD, 16)
        back_ = path("M44 300V112Q44 40 116 40H164Q236 40 236 112V300Z", main) + path("M68 280V120Q68 66 122 66H158Q212 66 212 120V280Z", light) + path("M114 78V250M166 78V250", None, main, 8)
        seat = rect(56, 238, 168, 74, 24, dark) + rect(56, 246, 168, 66, 22, light) + rect(48, 300, 184, 84, 14, main) + rect(56, 304, 168, 10, 5, dark)
        arms = "".join(path(f"M{x} 384V236Q{x} 204 {x + 32} 204Q{x + 64} 204 {x + 64} 236V384Q{x + 64} 392 {x + 56} 392H{x + 8}Q{x} 392 {x} 384Z", main) + path(f"M{x + 32} 236V364", None, dark, 8) for x in (8, 208))
        return legs + back_ + seat + arms
    lamp = glow(400, 196, 118, "#FFE28A", .7) + line(400, 190, 400, 292, GOLD, 12) + rect(368, 286, 64, 14, 7, GOLD) + path("M364 106H436L464 200H336Z", CREAM, CREAM, 8) + path("M336 188H464L468 204H332Z", GOLD)
    table = rect(312, 298, 176, 20, 10, WOOD) + line(400, 312, 400, 420, WOOD, 16) + path("M352 430Q400 398 448 430", None, WOOD, 14)
    cup = path("M448 268H478V284Q478 298 463 298Q448 298 448 284Z", WHITE)
    return svg(800, 460, lamp + table + cup + group(chair(YELLOW, "#C98A0E", "#FFD75E"), 24, 6) + group(chair(BLUE, "#223A6B", "#4A6DB3"), 496, 6))


@graphic("topic_tag", "Etykieta tematu", "labels", tags="temat etykieta hasło kategoria tag", scale=.3, y=.24)
def topic_tag(t):
    return svg(600, 160, rect(28, 28, 544, 104, 52, NAVY, YELLOW, 12) + circle(84, 80, 17, YELLOW))


# MARK: More

def shadowed(shape, x, y, w, h, strength=.15): return clip(shape, rect(x, y, w, h, 0, "#000000", opacity=strength))


@graphic("megaphone", "Megafon", "objects", "loop", 1.6, rest=.3, tags="megafon ogłoszenie apel głośno mówienie uwaga", scale=.26, x=.3)
def megaphone(t):
    u = .5 - .5 * cos(4 * pi * t)
    horn = "M186 196C270 186 330 150 376 92V368C330 310 270 274 186 264Z"
    body = path("M150 262H208L230 372Q232 390 214 390H184Q168 390 165 374Z", NAVY) + path("M176 300L188 374", None, "#3C4A66", 9) + path("M214 270H262Q276 270 272 284L262 312Q258 324 244 324H226", None, NAVY, 13)
    body += path(horn, WHITE) + clip(path(horn, "#000"), path("M180 238C270 244 330 268 380 322V380H180Z", FOG) + path("M196 208C276 200 330 166 366 122", None, WHITE, 12)) + rect(74, 182, 120, 96, 24, RED) + shadowed(rect(74, 182, 120, 96, 24, "#000"), 74, 238, 120, 40, .2) + rect(92, 194, 74, 12, 6, "#F27A74") + rect(180, 180, 26, 100, 10, WINE) + rect(50, 204, 34, 52, 12, NAVY)
    body += ellipse(378, 230, 38, 146, RED) + ellipse(384, 230, 29, 126, WINE) + ellipse(386, 230, 20, 100, "#5E121B") + ellipse(376, 230, 24, 32, GOLD) + ellipse(382, 230, 13, 19, AMBER)
    arcs = ""
    for i in range(3):
        v = (t + i / 3) % 1
        r, a = lerp(96, 236, v), .62
        arc, seen = f"M{360 + r * cos(a):.1f} {230 - r * sin(a):.1f}A{r:.1f} {r:.1f} 0 0 1 {360 + r * cos(a):.1f} {230 + r * sin(a):.1f}", clamp(min(v * 6, (1 - v) * 3))
        arcs += path(arc, None, NAVY, 32, opacity=f"{.35 * seen:.2f}") + path(arc, None, YELLOW, 22, opacity=f"{seen:.2f}")
    return svg(620, 480, group(arcs + group(body, scale=1 + .025 * u, about=(130, 230)), 0, 14, -13 + 2.5 * sin(2 * pi * 4 * t), (240, 230)))


@graphic("podcast_host", "Osoba przy mikrofonie", "people", "loop", 2.4, rest=.12, tags="podcast mikrofon słuchawki prowadzący nagranie radio", scale=.34, x=.24, y=.1)
def podcast_host(t):
    talk = abs(sin(pi * 5 * t)) * (.55 + .45 * sin(2 * pi * t) ** 2)
    nod = 2.2 * sin(2 * pi * 2 * t)
    person = profile(LIGHT, LIGHT_LINE, "#5A3521", YELLOW, AMBER, talk, True)
    phones = path("M122 150C102 104 104 54 128 20", None, NAVY, 21) + path("M121 120C108 86 110 60 122 36", None, "#3C4A66", 7) + ellipse(126, 156, 33, 42, NAVY) + ellipse(121, 156, 25, 35, BLUE) + ellipse(119, 156, 12, 19, YELLOW)
    lift = 10 * (.5 + .5 * sin(2 * pi * 2 * t + .6))
    arm = group(path("M96 456H286", None, AMBER, 60) + path("M96 452H286", None, YELLOW, 52) + group(open_hand(LIGHT, LIGHT_LINE, False, WHITE, FOG, .7), 300, 452, 74 - lift * .8, scale=.44), 0, 0, -lift * .5, (110, 460))
    mic = path("M494 486V372Q494 340 462 336L420 332", None, NAVY, 19) + path("M494 470V372", None, BLUE, 7) + rect(432, 474, 116, 20, 9, NAVY)
    mic += group(rect(-30, -40, 60, 72, 16, NAVY) + rect(-30, 6, 60, 13, 0, YELLOW) + path("M-32 -36H32V-70C32 -106 -32 -106 -32 -70Z", "#4C5C7C") + "".join(line(-20, y, 20, y, "#7D8BA6", 5) for y in (-80, -64, -48)), 392, 330, -84)
    desk = rect(20, 484, 548, 34, 12, WOOD) + rect(20, 484, 548, 11, 5, "#C98A5C")
    return svg(588, 540, clip(rect(0, 0, 588, 486, 0, "#000"), group(person + phones, 30, 104, nod, (130, 380)) + arm) + mic + desk)


@graphic("note_taker", "Osoba notuje", "people", "loop", 2.4, rest=.6, tags="notowanie osoba zeszyt długopis dziennikarz słuchanie", scale=.36, x=.24, y=.1)
def note_taker(t):
    def at(u, v): return lerp(lerp(330, 296, v), lerp(512, 540, v), u), lerp(398, 492, v)
    rows = ((.12, .84), (.12, .84), (.12, .6))
    page = poly([at(0, 0), at(1, 0), at(1, 1), at(0, 1)], WHITE)
    wrote, tip = "", at(.12, .22)
    flip = inout(seg(t, .8, .95))
    for i, (a, b) in enumerate(rows):
        p, v = seg(t, .04 + i * .24, .24 + i * .24), .22 + i * .25
        if p > 0:
            points = [at(lerp(a, b, p * k / 40), v + .055 * sin(p * k / 40 * (b - a) * 74) * (1 if int(p * k / 40 * (b - a) * 11) % 4 else .2)) for k in range(41)]
            wrote += path("M" + "L".join(f"{x:.1f} {y:.1f}" for x, y in points), None, NAVY, 6)
            tip = points[-1]
        if p >= 1:
            next_ = at(rows[i + 1][0], v + .25) if i < 2 else at(.12, .22)
            q = inout(seg(t, .24 + i * .24, .28 + i * .24)) if i < 2 else inout(seg(t, .76, 1))
            tip = lerp(tip[0], next_[0], q) + (52 if i == 2 else 0) * sin(pi * q), lerp(tip[1], next_[1], q) - (56 if i == 2 else 12) * sin(pi * q)
    paper = poly([(286, 502), (296, 494), at(1, 1), (550, 502)], FOG) + poly([at(0, 0), at(1, 0), at(1, 1), at(0, 1)], FOG, FOG, 8) + page
    if flip < .001: paper += wrote
    elif flip < .97:
        g = pi * flip
        x0, y0 = at(0, 0); x1, _ = at(1, 0)
        reach, high, wide = 94 * cos(g), 120 * sin(g), 30 * cos(g)
        paper += poly([(x0, y0), (x1, y0), (x1 + wide, y0 + reach - high), (x0 - wide, y0 + reach - high)], WHITE if flip < .5 else "#DCE1EA", FOG, 5)
    paper += "".join(rect(*(lambda q: (q[0] - 4, q[1] - 12))(at(.06 + i * .11, 0)), 8, 20, 4, BLUE) for i in range(9))
    nod = 1.6 * sin(2 * pi * t)
    person = group(profile(DARK, DARK_LINE, "#2B2230", BLUE, NAVY, 0, False), 44, 60, 13 + nod, (130, 380))
    hx, hy = tip[0] + 6, tip[1] - 34
    ex, ey = 206 + .2 * (hx - 400), 474
    arm = path(f"M{lerp(128, ex, .3):.1f} {lerp(410, ey, .3):.1f}L{ex:.1f} {ey}L{hx - 58:.1f} {hy + 13:.1f}", None, NAVY, 58) + path(f"M128 408L{ex:.1f} {ey - 2}", None, BLUE, 56) + path(f"M{ex:.1f} {ey - 2}L{hx - 58:.1f} {hy + 11:.1f}", None, BLUE, 49) + path(f"M{hx - 58:.1f} {hy + 12:.1f}L{hx - 22:.1f} {hy + 6:.1f}", None, DARK, 34)
    pen = group(path("M0 0L-7 -20H7Z", NAVY) + rect(-8, -116, 16, 98, 5, YELLOW) + rect(-8, -116, 6, 98, 3, "#FFE28A") + rect(-9, -40, 18, 9, 3, AMBER) + rect(-8, -128, 16, 16, 5, NAVY), tip[0], tip[1], 24)
    under = path(f"M{hx - 34:.1f} {hy + 20:.1f}Q{hx - 14:.1f} {hy + 32:.1f} {hx - 2:.1f} {hy + 22:.1f}", None, DARK_LINE, 18)
    fist = path("M-44 -12C-36 -34 -8 -38 8 -28C22 -20 24 -8 14 0C18 8 10 18 0 16C-6 28 -34 28 -42 14Z", DARK) + path("M14 0Q0 -4 -10 2M0 16Q-10 12 -18 16", None, DARK_LINE, 5) + path("M-20 -26C-6 -30 14 -14 12 4", None, DARK, 17) + path("M-14 -17Q2 -16 3 0", None, DARK_LINE, 4)
    desk = path("M70 392H560L598 506H22Z", "#B87546") + path("M22 506H598V520Q598 530 588 530H32Q22 530 22 520Z", WOOD)
    return svg(620, 550, clip(rect(0, 0, 620, 440, 0, "#000"), person) + desk + paper + arm + under + pen + group(fist, hx, hy))


@graphic("question_cards", "Karty z pytaniami", "paper", "once", 1.4, ways=("Odkrywa", "Zakrywa"), tags="karty pytania losowanie quiz gra wywiad", scale=.44, x=.24)
def question_cards(t):
    body = ""
    for i, (color, ink, soft) in enumerate(((YELLOW, NAVY, AMBER), (WHITE, RED, FOG), (SKY, NAVY, "#5F83C6"))):
        u = inout(seg(t, .05 + i * .24, .42 + i * .24))
        c = cos(pi * (1 - u))
        x, up = 30 + i * 240, 26 * sin(pi * u)
        shape = lambda color_: rect(x, 50, 212, 316, 28, color_)
        if c > 0: face = shape(color) + shadowed(shape("#000"), x, 336, 212, 40, .1) + rect(x + 13, 63, 186, 290, 18, None, soft, 7) + label(x + 106, 260, "?", 190, ink) + rect(x + 46, 296, 120, 13, 6, soft) + rect(x + 71, 320, 70, 13, 6, soft)
        else: face = shape(BLUE) + shadowed(shape("#000"), x, 336, 212, 40, .2) + rect(x + 15, 65, 182, 286, 18, None, SKY, 8) + "".join(path(f"M{x + 106} {y - 34}L{x + 130} {y}L{x + 106} {y + 34}L{x + 82} {y}Z", YELLOW if y == 208 else SKY) for y in (126, 208, 290))
        body += ellipse(x + 106, 380, 92 - 26 * sin(pi * u), 11, "#000000", opacity=".22") + group(face, 0, -up, about=(x + 106, 208), stretch=(max(.03, abs(c)) * (1 + .05 * sin(pi * u)), 1 + .05 * sin(pi * u)))
    return svg(752, 400, body)


@graphic("listener_call", "Telefon od słuchacza", "screens", "loop", 2.4, rest=.1, tags="telefon słuchacz rozmowa połączenie audycja ekran", scale=.17, x=.35)
def listener_call(t):
    talk = abs(sin(pi * 5 * t)) * (.5 + .5 * cos(2 * pi * t) ** 2)
    phone = rect(24, 20, 332, 620, 52, NAVY) + rect(24, 20, 332, 620, 52, None, "#4A5D86", 8) + rect(354, 170, 10, 76, 5, "#4A5D86")
    screen = rect(44, 40, 292, 580, 36, BLUE)
    rings = "".join(circle(190, 214, 84 + 44 * v, None, YELLOW, 9, opacity=f"{clamp(min(v * 5, (1 - v) * 2)):.2f}") for v in ((2 * t + i / 2) % 1 for i in range(2)))
    face = circle(190, 214, 86, SKY) + clip(circle(190, 214, 86, "#000"), group(profile(LIGHT, LIGHT_LINE, "#A9A39B", GREEN, "#2B8A4C", talk, True), 133, 134, scale=.46)) + circle(190, 214, 86, None, WHITE, 9)
    words = rect(108, 350, 164, 24, 12, WHITE) + rect(138, 388, 104, 14, 7, SKY)
    bars = ""
    for i in range(15):
        k = i / 14
        h = 10 + 54 * sin(pi * k) * abs(sin(2 * pi * (k * 1.3 - t)) * .55 + .45 * sin(2 * pi * (k * 2.7 + 2 * t))) + 8 * talk
        bars += rect(87 + i * 14.2, 452 - h / 2, 8, h, 4, YELLOW)
    mute = circle(106, 556, 34, "#4A6DB3") + rect(98, 536, 16, 27, 8, WHITE) + path("M90 554A16 16 0 0 0 122 554M106 571V578", None, WHITE, 5)
    end = circle(190, 556, 42, WINE) + circle(190, 552, 42, RED) + group(path("M-28 9C-32 -16 32 -16 28 9Q27 15 20 13L12 11Q8 9 9 3Q0 -1 -9 3Q-8 9 -12 11L-20 13Q-27 15 -28 9Z", WHITE), 190, 552)
    loud = circle(274, 556, 34, "#4A6DB3") + path("M256 549H264L275 540V572L264 563H256Z", WHITE, WHITE, 3) + path("M282 548Q288 556 282 564", None, WHITE, 5)
    return svg(380, 660, phone + screen + rect(148, 52, 84, 18, 9, NAVY) + rings + face + words + bars + mute + end + loud)


@graphic("gesturing_hands", "Gestykulujące dłonie", "people", "loop", 2.2, rest=.2, tags="dłonie gest gestykulacja tłumaczenie mowa ciała ręce", scale=.32, x=.26, y=.08)
def gesturing_hands(t):
    def side(p):
        a = sin(2 * pi * (t + p))
        b = sin(2 * pi * (2 * t + p) + .5)
        hand = group(open_hand(LIGHT, LIGHT_LINE, False, YELLOW, "#C98A0E", 1.05 + .7 * a), turn=4 + 8 * b)
        sleeve = path("M-54 66Q-54 52 -40 52H40Q54 52 54 66L62 330H-62Z", YELLOW) + path("M24 52H40Q54 52 54 66L62 330H28Z", AMBER)
        return group(hand + sleeve, 0, -26 * a, 20 + 7 * a, (0, 300))
    # palms to the viewer, thumbs inwards
    body = group(side(0), 430, 300) + group(side(.38), 290, 300, stretch=(-1, 1))
    return svg(720, 560, clip(rect(0, 0, 720, 548, 0, "#000"), group(body, scale=.84, about=(360, 548))))


@graphic("mixer_faders", "Suwaki miksera", "music", "loop", 2.4, rest=.16, tags="mikser suwaki dźwięk realizator studio konsoleta", scale=.28, x=.3)
def mixer_faders(t):
    shape = rect(22, 22, 636, 456, 34, NAVY)
    body = shape + rect(22, 22, 636, 456, 34, None, BLUE, 10) + rect(42, 160, 596, 6, 3, BLUE) + "".join(rect(152 + i * 118, 178, 5, 276, 2, "#24375F") for i in range(4))
    for i in range(5):
        x, color = 95 + i * 118, (YELLOW, SKY, YELLOW, SKY, RED)[i]
        p = clamp(.52 + .3 * sin(2 * pi * (t + i * .23)) + .15 * sin(2 * pi * (2 * t + i * .41)), .04, .97)
        body += circle(x + 6, 96, 38, "#0B1428") + circle(x + 6, 92, 34, "#4C5C7C") + circle(x + 6, 92, 25, "#5E6E8F") + group(rect(x + 2, 60, 8, 24, 4, color), turn=(-100 + 200 * (.5 + .4 * sin(2 * pi * (t + i * .31)))), about=(x + 6, 92))
        body += "".join(rect(x - 27, 194 + k * 41, 50, 5, 2, "#4C5C7C") for k in range(7)) + rect(x - 8, 186, 13, 262, 6, "#0B1428") + rect(x - 5, 448 - 262 * p + 8, 7, max(262 * p - 12, 0), 3, color)
        y = 420 - 206 * p
        body += rect(x - 31, y - 18, 59, 46, 9, "#0B1428") + rect(x - 31, y - 24, 59, 46, 9, FOG) + rect(x - 31, y - 24, 59, 17, 8, WHITE) + rect(x - 31, y - 4, 59, 7, 0, color if color != YELLOW else AMBER)
        level = clamp(p * .95 + .16 * sin(2 * pi * (5 * t + i * .3)), .05, 1) * 9
        body += "".join(rect(x + 34, 432 - k * 29, 14, 20, 4, mix(GREEN if k < 5 else YELLOW if k < 7 else RED, NAVY, 0 if k < level else .78)) for k in range(9))
    return svg(680, 500, body)


@graphic("poll_result", "Wyniki ankiety", "numbers", "once", 1.4, tags="ankieta wyniki procenty głosowanie sondaż słupki", scale=.46, y=.14)
def poll_result(t):
    p = 1 - (1 - seg(t, .06, .88)) ** 2.6
    body = rect(24, 24, 712, 332, 40, NAVY) + rect(24, 24, 712, 332, 40, None, BLUE, 8)
    for i, (value, color, high, dark) in enumerate(((64, YELLOW, "#FFE28A", AMBER), (36, SKY, "#B4CAF2", "#5F83C6"))):
        y, w = 62 + i * 140, 442 * value / 100 * p
        body += circle(104, y + 58, 40, color) + (path(f"M86 {y + 59}L99 {y + 72}L123 {y + 45}", None, NAVY, 13) if i == 0 else path(f"M89 {y + 43}L119 {y + 73}M119 {y + 43}L89 {y + 73}", None, NAVY, 13))
        track = rect(166, y + 22, 348, 72, 22, "#24375F")
        body += track + clip(track, rect(166, y + 22, 348 * value / 100 * p, 72, 0, color) + rect(166, y + 22, 348 * value / 100 * p, 15, 0, high) + rect(166, y + 80, 348 * value / 100 * p, 14, 0, dark)) + (rect(166 + 348 * value / 100 * p - 5, y + 22, 5, 72, 0, WHITE) if p > .02 else "")
        body += label(704, y + 82, f"{round(value * p)}%", 68, WHITE if i else YELLOW, "end")
    return svg(760, 380, body)


@graphic("bridge_joining", "Most łączy brzegi", "objects", "once", 1.4, ways=("Łączy", "Rozdziela"), tags="most brzegi porozumienie połączenie zgoda rzeka pojednanie", scale=.5, y=.12)
def bridge_joining(t):
    fall = back(seg(t, .04, .72), .5) if t > .04 else 0
    turn = 64 * (1 - fall)
    long = 236
    def half(main, dark, light):
        truss = path(f"M10 14H{long - 4}V22Q104 28 10 118Z", dark) + "".join(line(x, 12, x, y, main, 11) for x, y in ((44, 92), (88, 66), (132, 46), (176, 33))) + path(f"M4 126Q104 28 {long - 6} 20", None, main, 17)
        rail = "".join(line(12 + i * 42.4, -46, 12 + i * 42.4, -8, main, 9) for i in range(6)) + rect(4, -54, long - 6, 12, 6, light)
        return truss + rail + rect(-6, -14, long + 5, 28, 5, main) + rect(-6, -14, long + 5, 9, 4, light)
    water = rect(120, 408, 620, 74, 0, "#5F83C6") + "".join(path("M" + "L".join(f"{150 + k * 10} {426 + i * 22 + 5 * sin(k * .5 + 2 * pi * t * (1 if i else -1) + i):.1f}" for k in range(57)), None, SKY, 7) for i in range(2))
    def bank(main, dark, top): return path("M20 250H196Q206 250 206 260V482H40Q20 482 20 462Z", main) + path("M150 280H206V482H120Q170 400 150 280Z", dark) + rect(20, 236, 192, 32, 14, top) + "".join(path(d, None, dark, 9) for d in ("M46 320H92", "M64 366H124", "M44 414H84"))
    def tree(x, color, dark): return rect(x - 6, 184, 12, 56, 4, WOOD) + circle(x, 158, 40, color) + clip(circle(x, 158, 40, "#000"), circle(x + 24, 172, 38, dark))
    left = bank(AMBER, "#B87A0C", YELLOW) + tree(74, YELLOW, AMBER) + rect(196, 212, 22, 40, 6, "#B87A0C")
    right = bank(BLUE, "#27407A", SKY) + tree(74, SKY, "#5F83C6") + rect(196, 212, 22, 40, 6, "#27407A")
    spans = group(half(YELLOW, "#B87A0C", "#FFE28A"), 208, 252, -turn) + group(group(half(BLUE, "#27407A", SKY), 208, 252, -turn), 888, 0, stretch=(-1, 1))
    meet = seg(t, .7, 1)
    ring = rays(444, 244, 74, 132, (-50, -25, 0, 25, 50), WHITE, .5 * out(meet), 13) if meet > 0 else ""
    bolt = circle(444, 252, 21 * back(meet, 1.4), RED) + circle(444, 252, 9 * meet, WHITE) if meet > .02 else ""
    return svg(888, 510, group(water, 74, 0) + spans + left + group(right, 888, 0, stretch=(-1, 1)) + back_plate(ring, 8) + bolt)


@graphic("mood_face", "Od smutku do radości", "people", "once", 1.4, ways=("Rozwesela się", "Smutnieje"), tags="emocje nastrój smutek radość uśmiech twarz buźka", scale=.21, x=.33)
def mood_face(t):
    m = clamp(back(seg(t, .12, .8), .8), 0, 1.06)
    k = clamp(m)
    shift = lambda *c: mix(c[0], c[1], 2 * k) if k < .5 else mix(c[1], c[2], 2 * k - 1)
    main, dark = shift("#7FA3DE", "#E4CDB4", YELLOW), shift("#5276B8", "#B99A80", AMBER)
    face = circle(250, 250, 214, main)
    body = face + clip(face, path("M36 250C60 420 190 452 300 440C400 424 452 340 464 220V480H36Z", dark) + ellipse(166, 104, 70, 30, "#FFFFFF", opacity=".28", transform="rotate(-32 166 104)"))
    body += ellipse(118, 306, 36, 22, "#F0733F", opacity=f"{.55 * k:.2f}") + ellipse(382, 306, 36, 22, "#F0733F", opacity=f"{.55 * k:.2f}")
    blink = 1 - .92 * sin(pi * seg(t, .26, .46)) ** 4
    for s in (-1, 1):
        x = 250 + s * 76
        eye = ellipse(x, 208, 23, lerp(27, 36, m), NAVY) + circle(x - 7, 196 - 5 * m, 8, WHITE) + circle(x + 8, 218 + 4 * m, 4.5, WHITE)
        body += group(eye, stretch=(1, blink), about=(x, 208))
        body += path(f"M{x + s * 42} {lerp(158, 140, m):.1f}Q{x} {lerp(136, 98, m):.1f} {x - s * 40} {lerp(114, 138, m):.1f}", None, NAVY, 17)
    y0, top, low, wide = lerp(368, 296, m), lerp(290, 322, m), lerp(290, 470, m), lerp(76, 106, m)
    mouth = f"M{250 - wide:.1f} {y0:.1f}Q250 {top:.1f} {250 + wide:.1f} {y0:.1f}Q250 {low:.1f} {250 - wide:.1f} {y0:.1f}Z"
    body += path(mouth, WINE, NAVY, 17)
    if m > .5: body += clip(path(mouth, "#000"), ellipse(250, 398, 60, 30, "#F27A74", opacity=f"{seg(m, .5, .8):.2f}") + path(f"M{250 - wide:.1f} {y0 - 6:.1f}Q250 {top:.1f} {250 + wide:.1f} {y0 - 6:.1f}V{y0 + 18:.1f}Q250 {top + 34:.1f} {250 - wide:.1f} {y0 + 18:.1f}Z", WHITE)) + path(mouth, None, NAVY, 17)
    drop = seg(t, 0, .3)
    if drop < 1: body += group(path("M0 -34C6 -18 22 -4 22 14C22 28 12 36 0 36C-12 36 -22 28 -22 14C-22 -4 -6 -18 0 -34Z", "#D8EEFF", "#4C86CC", 6), 132, 272 + 80 * drop ** 1.5, 0, opacity=1 - seg(drop, .7, 1))
    return svg(500, 500, body)


@graphic("glass_filling", "Szklanka wody", "objects", "once", 1.4, tags="woda szklanka picie nalewanie napój przerwa", scale=.24, x=.32, y=.04)
def glass_filling(t):
    fill = inout(seg(t, .2, .84))
    glass = "M92 262H348L322 560Q320 580 300 580H140Q120 580 118 560Z"
    level = lerp(566, 314, fill)
    live = seg(t, .2, .3) * (1 - seg(t, .8, .98))
    left, right = 92 + 26 * (level - 262) / 298, 348 - 26 * (level - 262) / 298
    surface = " ".join(f"L{lerp(left - 4, right + 4, i / 20):.1f} {level + 9 * live * sin(i * .95 - 30 * t) * (1 - abs(i / 10 - 1) * .4):.1f}" for i in range(21))
    inside = ""
    if fill > 0:
        inside = path(f"M60 600{surface} L380 600Z", "#4FA3EC") + path(f"M{(left + right) / 2 + 60:.1f} {level + 4:.1f}H380V600H250Z", "#3583CF", opacity=".55") + ellipse((left + right) / 2, level + 2, (right - left) / 2, 11 + 3 * live, "#A9D8FA")
        noise = random.Random(3)
        for i in range(11):
            born = noise.random()
            p = (seg(t, .22, 1) * 2.2 + born) % 1
            x, y = 220 + noise.uniform(-84, 84), lerp(556, level + 18, p)
            if t < .97 and level < 520: inside += circle(x, y, noise.uniform(4, 8), "#D4EDFF", opacity=f"{.85 * min(1, 5 * p, 5 * (1 - p)):.2f}")
    pour = inout(seg(t, .02, .2)) * (1 - inout(seg(t, .78, .92)))
    begin, end = seg(t, .13, .22) ** 1.5, seg(t, .78, .86) ** 1.5
    stream = ""
    if begin > 0 and end < 1:
        a, b = lerp(172, level, end), lerp(172, level + 6, begin)
        wide = 13 + 2 * sin(40 * t)
        stream = path(f"M{214 - wide:.1f} {a:.1f}Q{220 - wide * .6:.1f} {(a + b) / 2:.1f} {220 - wide * .6:.1f} {b:.1f}H{220 + wide * .6:.1f}Q{220 + wide * .6:.1f} {(a + b) / 2:.1f} {214 + wide:.1f} {a:.1f}Z", "#7CC0F7", "#7CC0F7", 4) + line(215, a + 6, 219, max(a + 6, b - 8), "#D4EDFF", 5)
    # bottle: neck at 0,0, body to the right
    bottle = path("M0 -20H62C86 -20 92 -50 122 -50H270Q292 -50 292 -28V28Q292 50 270 50H122C92 50 86 20 62 20H0Z", GREEN) + clip(path("M0 -20H62C86 -20 92 -50 122 -50H270Q292 -50 292 -28V28Q292 50 270 50H122C92 50 86 20 62 20H0Z", "#000"), rect(0, 16, 300, 40, 0, "#000000", opacity=".2") + rect(16, -40, 300, 12, 6, "#A5E8BC")) + rect(150, -50, 84, 100, 0, WHITE) + rect(150, 16, 84, 34, 0, FOG) + path("M192 -30C197 -16 208 -8 208 4C208 13 201 19 192 19C183 19 176 13 176 4C176 -8 187 -16 192 -30Z", "#4FA3EC") + rect(-8, -24, 18, 48, 6, "#2B8A4C")
    shown = seg(t, 0, .08) * (1 - seg(t, .9, 1))
    held = group(bottle, 212 + 24 * (1 - pour), 164 - 30 * (1 - pour), lerp(4, -29, pour), scale=.82, opacity=shown) if shown > 0 else ""
    shape = path(glass, WHITE, opacity=".22")
    walls = path("M92 262L118 560Q120 580 140 580H300Q320 580 322 560L348 262", None, WHITE, 13) + ellipse(220, 262, 128, 15, None, WHITE, 9) + path("M126 566H314", None, WHITE, 16)
    shine = path("M122 306L140 520", None, WHITE, 13, stroke_opacity=.75) + path("M150 306L158 400", None, WHITE, 8, stroke_opacity=.6)
    return svg(540, 610, shape + clip(path(glass, "#000"), inside) + (clip(rect(0, 0, 540, 566, 0, "#000"), stream)) + back_plate(walls, 9, .5) + shine + held)


@graphic("studio_lamp", "Lampka studyjna", "objects", "once", 1.2, ways=("Zapala się", "Gaśnie"), tags="lampa studio światło statyw reflektor nagranie", scale=.3, x=.29)
def studio_lamp(t):
    on = 0 if t < .3 else .75 if t < .36 else .25 if t < .43 else lerp(.6, 1, out(seg(t, .43, .7)))
    push = sin(pi * seg(t, .14, .4))
    stand = line(430, 230, 430, 470, FOG, 18) + line(430, 300, 430, 470, "#7D8BA6", 26) + rect(410, 288, 40, 26, 8, NAVY) + circle(458, 301, 11, YELLOW) + line(430, 430, 316, 606, BLUE, 20) + line(430, 430, 544, 606, BLUE, 20) + line(430, 430, 430, 606, NAVY, 20) + rect(402, 412, 56, 38, 10, NAVY) + "".join(circle(x, 606, 13, NAVY) for x in (316, 430, 544)) + path("M352 546H508", None, FOG, 9)
    lens = mix("#5E6E8F", "#FFF1B8", on)
    # head: lens at 0,0 looking left
    door = lambda s: path(f"M4 {s * 74}L-54 {s * 122}L-66 {s * 112}L-14 {s * 58}Z", "#27407A" if s < 0 else NAVY, "#27407A" if s < 0 else NAVY, 8)
    head = path("M0 -84H78C132 -84 150 -50 150 0C150 50 132 84 78 84H0Z", BLUE) + clip(path("M0 -84H78C132 -84 150 -50 150 0C150 50 132 84 78 84H0Z", "#000"), rect(-10, 30, 180, 70, 0, NAVY, opacity=".55") + rect(20, -70, 80, 12, 6, SKY)) + "".join(rect(62 + i * 22, -38, 10, 76, 5, NAVY) for i in range(3)) + rect(-18, -92, 34, 184, 12, NAVY) + ellipse(-18, 0, 24, 78, lens) + ellipse(-20, 0, 15, 54, mix("#7D8BA6", "#FFFFFF", on)) + door(-1) + door(1)
    head += circle(34, 0, 19, NAVY) + circle(34, 0, 8, YELLOW) + rect(146 - 7 * push, -14, 20, 28, 6, RED)
    beam = "".join(f'<linearGradient id="beam{i}" gradientUnits="userSpaceOnUse" x1="-24" y1="0" x2="-300" y2="0"><stop offset="0" stop-color="{c}" stop-opacity="{a * on:.2f}"/><stop offset="1" stop-color="{c}" stop-opacity="0"/></linearGradient>' + path(f"M-24 {-n}L-300 {-f}V{f}L-24 {n}Z", f"url(#beam{i})") for i, (n, f, c, a) in enumerate(((76, 176, YELLOW, .6), (62, 118, "#FFE28A", .7), (42, 60, "#FFF6D6", .8)))) if on > 0 else ""
    tilt = -17
    return svg(600, 640, group(beam, 350, 190, tilt) + stand + path("M430 262V240M430 262C486 262 500 220 470 176", None, FOG, 16) + group(head, 350, 190, tilt))
