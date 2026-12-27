"""Strong openings, said calmly: a hidden place and a torn sheet that opens."""
import random

from .kit import *

GRAPHICS, graphic = catalogue()

WHITE = "#F7F7F5"
STILL = {"entrance": "fade", "loop": "none", "exit": "fade", "length": 0.4, "strength": 1}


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
