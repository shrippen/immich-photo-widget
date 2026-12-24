#!/usr/bin/env python3
"""Draws the made-up photos of the demo, simple 2D pictures: photos, faces and a wallpaper.

Usage: draw_photos.py <folder>    (needs rsvg-convert; the same pictures on every run)
Writes <folder>/<photo id>.png, face-<person id>.png and wallpaper.png.
"""
import json
import math
import random
import subprocess
import sys
from pathlib import Path

WIDE, TALL, FACE, SCREEN = (960, 640), (640, 960), (240, 240), (1600, 1000)
# Pixels per unit of the drawing: sharp also in the large view.
ZOOM = 2
WORLD = Path(__file__).resolve().parent / "world.json"
# Only the team has colours in the world.
NO_COLOR = "#8f9fb5"
SKIN = ("#f1c9a5", "#d9a077", "#e8b48c", "#f4d3b5")
HAIR = ("#3a2a24", "#8a5a34", "#c98b4a", "#1f1d24", "#a34a2c")


def sky(size, stops):
    """A vertical gradient, e.g. ["#203050", "#f0a060"] from top to horizon."""
    parts = "".join(f'<stop offset="{i / (len(stops) - 1)}" stop-color="{c}"/>' for i, c in enumerate(stops))
    return (f'<linearGradient id="sky" x2="0" y2="1">{parts}</linearGradient>'
            f'<rect width="{size[0]}" height="{size[1]}" fill="url(#sky)"/>')


def shape(points, color, opacity=1):
    path = " ".join(f"{x:.1f},{y:.1f}" for x, y in points)
    return f'<polygon points="{path}" fill="{color}" opacity="{opacity}"/>'


def rect(x, y, w, h, color, opacity=1):
    return f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{color}" opacity="{opacity}"/>'


def dot(x, y, r, color, opacity=1):
    return f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r:.1f}" fill="{color}" opacity="{opacity}"/>'


def line(x1, y1, x2, y2, color, width):
    return f'<path d="M{x1:.1f} {y1:.1f}L{x2:.1f} {y2:.1f}" stroke="{color}" stroke-width="{width}"/>'


def glow(x, y, r, color, strength=.9):
    """A soft light: rings that add up towards the middle."""
    return "".join(dot(x, y, r * (1 - i / 24), color, strength / 14) for i in range(24))


def height(x, base, rough, seed):
    """The ridge above x: a few waves of falling size."""
    rng = random.Random(seed)
    waves = [(rng.uniform(.6, 1.4) * 2 ** n, rng.uniform(0, 6.3), .5 ** n) for n in range(6)]
    return base - rough * sum(a * math.sin(x / 150 * f + p) for f, p, a in waves)


def ridge(size, base, rough, color, seed):
    top = [(x, height(x, base, rough, seed)) for x in range(0, size[0] + 6, 6)]
    return shape(top + [(size[0], size[1]), (0, size[1])], color)


def fir(x, y, h, color):
    tiers = "".join(shape([(x - h * (.10 + .045 * i), y - h * (.72 - .17 * i)), (x, y - h * (1 - .15 * i)),
                           (x + h * (.10 + .045 * i), y - h * (.72 - .17 * i))], color) for i in range(5))
    return tiers + rect(x - h * .02, y - h * .06, h * .04, h * .08, color)


def firs(size, count, base, rough, seed, tall, color):
    rng = random.Random(seed + 1)
    spots = [rng.uniform(0, size[0]) for _ in range(count)]
    return "".join(fir(x, height(x, base, rough, seed) + 6, rng.uniform(*tall), color) for x in spots)


def ripples(size, top, color, count, seed, spread=None):
    """Glints on water; with `spread` (x, width) they lie below a light."""
    rng, out = random.Random(seed), []
    for _ in range(count):
        depth = rng.random() ** 1.5
        x, wide = spread or (size[0] / 2, size[0] / 2)
        x += rng.uniform(-1, 1) * wide * (.4 + depth)
        w = 8 + 60 * depth * rng.random()
        out.append(rect(round(x - w / 2), round(top + depth * (size[1] - top)), round(w), 1 + round(2 * depth), color, .45))
    return "".join(out)


def stars(size, count, bottom, seed):
    rng = random.Random(seed)
    return "".join(dot(rng.uniform(0, size[0]), rng.uniform(0, bottom), rng.choice((.7, .9, 1.6)), "#fff6df",
                       round(rng.uniform(.4, 1), 2)) for _ in range(count))


def lighthouse():
    s, x = WIDE, 650
    out = [sky(s, ["#26334f", "#6d6a86", "#e39a77", "#f6cf97"]), ridge(s, 455, 6, "#7d7389", 3)]
    out += [rect(0, 460, 960, 180, "#56607c"), ripples(s, 462, "#f3c79a", 110, 4)]
    out += [shape([(x, 172), (0, 60), (0, 190)], "#ffe9b0", .22), shape([(x, 172), (960, 110), (960, 220)], "#ffe9b0", .22)]
    for i in range(6):
        top, low = 200 + i * 50, 250 + i * 50
        out.append(shape([(x - 22 - i * 3, top), (x + 22 + i * 3, top), (x + 25 + i * 3, low), (x - 25 - i * 3, low)],
                         "#b5443a" if i % 2 == 0 else "#efe3cf"))
    out += [rect(x - 32, 192, 64, 9, "#2b2a33"), rect(x - 17, 154, 34, 38, "#ffe9a8"), glow(x, 172, 70, "#ffe9a8")]
    out += [shape([(x - 22, 154), (x, 130), (x + 22, 154)], "#8e332d"), ridge(s, 520, 14, "#2c3038", 9)]
    return s, out


def harbour():
    s, out, dark = WIDE, [], "#141a2b"
    out += [sky(s, ["#0f1630", "#2b2f55", "#7d4f6b", "#d98a62"]), stars(s, 70, 260, 5)]
    out += [rect(0, 430, 960, 210, "#1c2340"), rect(0, 418, 960, 14, dark)]
    for n, x in enumerate((130, 370, 610)):
        out += [line(x, 420, x + 14, 210, dark, 9), line(x + 100, 420, x + 86, 210, dark, 9), line(x - 90, 212, x + 210, 212, dark, 12)]
        out += [line(x + 50, 130, x - 86, 208, dark, 4), line(x + 50, 130, x + 200, 208, dark, 4), line(x + 14, 212, x + 50, 130, dark, 6)]
        out += [line(x + 86, 212, x + 50, 130, dark, 6), line(x + 7, 320, x + 93, 320, dark, 7)]
        for lx, ly in ((x + 50, 130), (x - 86, 212), (x + 206, 212)):
            out += [glow(lx, ly, 26, "#ffc86b"), dot(lx, ly, 4, "#fff0c0")]
        out.append(ripples(s, 434, "#ffc86b", 46, n, (x + 50, 26)))
    rng = random.Random(8)
    colors = ("#a4483c", "#3f6f7a", "#c08a3c", "#59657f")
    out += [rect(20 + 46 * i, 418 - 20 * (j + 1), 44, 18, rng.choice(colors)) for i in range(20) for j in range(rng.choice((0, 1, 2, 3)))]
    return s, out


def sailing():
    s = WIDE
    out = [sky(s, ["#7fb0c9", "#f3d6a8", "#f8b47c"]), glow(330, 350, 190, "#fff1c4"), dot(330, 350, 40, "#fff6da")]
    out += [ridge(s, 385, 7, "#a98f91", 12), rect(0, 390, 960, 250, "#5b8a9c"), ripples(s, 392, "#ffe7b4", 150, 2, (330, 60))]
    out += [ripples(s, 400, "#86b3bd", 90, 6), line(622, 150, 622, 452, "#4a3428", 5)]
    out += [shape([(616, 160), (616, 430), (500, 430)], "#fbf3e2"), shape([(630, 180), (630, 430), (726, 430)], "#d9604c")]
    out += [shape([(490, 446), (742, 446), (704, 486), (530, 486)], "#6b3f2e"), rect(498, 452, 236, 6, "#f1dfc0")]
    out.append(ripples(s, 488, "#3d6474", 30, 3, (615, 90)))
    return s, out


def lake():
    s = WIDE
    peaks = [(0, 300), (110, 190), (190, 250), (330, 80), (440, 210), (540, 150), (680, 270), (800, 170), (960, 290)]
    snow = [(330, 80), (374, 132), (350, 150), (330, 134), (306, 158), (284, 138)]
    snow2 = [(540, 150), (580, 184), (556, 198), (538, 184), (510, 192), (500, 176)]
    scene = shape(peaks + [(960, 400), (0, 400)], "#6f86a3") + shape(snow, "#f7f9fb") + shape(snow2, "#f7f9fb")
    scene += f'<g>{ridge((960, 400), 345, 14, "#4e7a63", 21)}{firs((960, 400), 90, 385, 6, 22, (40, 90), "#27483d")}</g>'
    mirror = f'<g transform="translate(0 800) scale(1 -1)" opacity=".55">{scene}</g>'
    out = [sky(s, ["#5b9ccc", "#cfe6ee", "#cfe6ee"]), scene, rect(0, 398, 960, 242, "#4f8fa8"), mirror]
    return s, out + [ripples(s, 402, "#d8eef2", 80, 7), rect(410, 560, 70, 80, "#6e4c34"), *[rect(400, 562 + 16 * i, 90, 12, "#93694a") for i in range(5)]]


def forest():
    s, rng = TALL, random.Random(31)
    out = [sky(s, ["#f6d58c", "#f3b765", "#d98945"]), glow(330, 380, 330, "#fff0bd")]
    for depth, color in enumerate(("#d79a55", "#a9683a", "#5b3626")):
        for _ in range(9 - 2 * depth):
            x, w = rng.uniform(0, 640), 12 + 16 * depth
            if depth == 2 and 200 < x < 440:
                continue
            out.append(shape([(x, 0), (x + w * .8, 0), (x + w, 800), (x - w * .2, 800)], color))
        out += [dot(rng.uniform(0, 640), rng.uniform(0, 250 - 40 * depth), rng.uniform(8, 30),
                    rng.choice(("#e8892f", "#d4602b", "#f2b43c")), .75) for _ in range(90)]
    out += [ridge(s, 720, 8, "#a8562a", 33), shape([(300, 712), (350, 712), (560, 960), (90, 960)], "#e2b072")]
    out += [dot(rng.uniform(0, 640), rng.uniform(725, 960), rng.uniform(3, 8), rng.choice(("#e8892f", "#d4602b", "#f2b43c", "#7c3c20"))) for _ in range(330)]
    return s, out


def breakfast():
    s = WIDE
    out = [rect(0, 0, 960, 640, "#e9d9bd"), rect(560, 40, 300, 300, "#cfe5ea"), rect(704, 40, 12, 300, "#fbf6ea"), rect(560, 184, 300, 12, "#fbf6ea")]
    out += [rect(546, 26, 328, 14, "#fbf6ea"), rect(546, 340, 328, 16, "#fbf6ea"), rect(0, 420, 960, 220, "#a8714a")]
    out += [rect(0, 420 + 44 * i, 960, 2, "#8c5a39") for i in range(1, 5)]
    out += [f'<ellipse cx="300" cy="528" rx="150" ry="26" fill="#f4efe4"/><ellipse cx="300" cy="524" rx="104" ry="16" fill="#ddd3c2"/>']
    out += ['<path d="M370 420q70 0 62 44t-78 34" fill="none" stroke="#3f7585" stroke-width="16"/>',
            '<path d="M220 388H380C380 480 362 524 330 524H270C238 524 220 480 220 388Z" fill="#4d8a9b"/>',
            '<ellipse cx="300" cy="388" rx="80" ry="15" fill="#3f7585"/><ellipse cx="300" cy="390" rx="70" ry="10" fill="#4a2c1d"/>']
    out += [f'<path d="M{x} 360q-18 -30 0 -58t0 -56" fill="none" stroke="#fff" stroke-width="7" opacity=".5"/>' for x in (275, 325)]
    for x, y, r in ((600, 500, 50), (700, 508, 46), (652, 440, 48)):
        out += [dot(x, y, r, "#e98a2e"), dot(x - r * .3, y - r * .3, r * .35, "#f6b56a", .7), dot(x, y - r * .8, 4, "#5c7a3a")]
    return s, out + [shape([(652, 394), (690, 366), (700, 392)], "#6d9148")]


def cabin():
    s = WIDE
    out = [sky(s, ["#101a3a", "#2c3f70", "#7f86b0"]), stars(s, 130, 300, 14), dot(770, 110, 34, "#f8f1d8"), glow(770, 110, 90, "#f8f1d8", .5)]
    out += [ridge(s, 330, 32, "#5d6d99", 41), firs(s, 50, 400, 12, 42, (60, 130), "#1d2b4c"), ridge(s, 400, 12, "#a9b6d6", 42)]
    out += [glow(440, 430, 170, "#ffb85c", .7), rect(340, 370, 200, 110, "#4b2f25"), *[rect(340, 370 + 18 * i, 200, 3, "#38221b") for i in range(6)]]
    out += [shape([(312, 380), (440, 286), (568, 380), (552, 390), (440, 312), (328, 390)], "#f2f5fc"), shape([(340, 384), (440, 312), (540, 384)], "#5a392c")]
    out += [rect(362, 400, 46, 42, "#ffd27a"), rect(472, 400, 46, 42, "#ffd27a"), rect(420, 404, 40, 76, "#7a4a32"), rect(490, 290, 22, 50, "#5a392c")]
    out += [ridge(s, 486, 9, "#dfe6f5", 44), fir(120, 560, 230, "#16223f"), fir(850, 580, 270, "#16223f")]
    rng = random.Random(4)
    return s, out + [dot(rng.uniform(0, 960), rng.uniform(0, 640), rng.uniform(1, 3), "#fff", .8) for _ in range(150)]


def balloon(x, y, r, color, stripe):
    body = f"M{x - r} {y}A{r} {r} 0 0 1 {x + r} {y}C{x + r} {y + r * .7} {x + r * .3} {y + r * 1.1} {x + r * .2} {y + r * 1.35}H{x - r * .2}C{x - r * .3} {y + r * 1.1} {x - r} {y + r * .7} {x - r} {y}Z"
    inner = f"M{x - r * .4} {y}A{r * .4} {r} 0 0 1 {x + r * .4} {y}C{x + r * .4} {y + r * .7} {x + r * .1} {y + r * 1.1} {x + r * .08} {y + r * 1.35}H{x - r * .08}C{x - r * .1} {y + r * 1.1} {x - r * .4} {y + r * .7} {x - r * .4} {y}Z"
    ropes = line(x - r * .18, y + r * 1.35, x - r * .12, y + r * 1.6, "#4a3428", 1.5) + line(x + r * .18, y + r * 1.35, x + r * .12, y + r * 1.6, "#4a3428", 1.5)
    return f'<path d="{body}" fill="{color}"/><path d="{inner}" fill="{stripe}"/>{ropes}' + rect(x - r * .15, y + r * 1.6, r * .3, r * .22, "#6b4630")


def balloons():
    s = WIDE
    out = [sky(s, ["#7cb4d4", "#f7dcc0", "#f9c39a"]), glow(760, 400, 230, "#fff3cf"), ridge(s, 430, 22, "#b7a3b8", 51)]
    out += [ridge(s, 480, 18, "#8d86a0", 52), balloon(560, 270, 34, "#5d8f86", "#f3e3c0"), balloon(800, 180, 46, "#8a5a8c", "#f0c48a")]
    out += [ridge(s, 530, 16, "#61707a", 53), balloon(280, 200, 96, "#d9553f", "#f6c453"), ridge(s, 590, 10, "#39504a", 54)]
    return s, out


def poppies():
    s, rng = TALL, random.Random(61)
    out = [sky(s, ["#79b3d6", "#d8ebee", "#f8e7bd", "#f8e7bd"]), ridge(s, 480, 14, "#8fae86", 62), ridge(s, 530, 8, "#6f9a55", 63)]
    for i in range(420):
        near = (i / 420) ** 1.6
        x, y, r = rng.uniform(-10, 650), 540 + near * 400, 3 + 24 * near
        out += [line(x, y, x + r * .3, y + r * 4, "#476f38", round(1 + 2 * near, 1)), dot(x - r * .4, y, r * .75, "#d8382c"), dot(x + r * .4, y, r * .75, "#e64a38"), dot(x, y + r * .1, r * .28, "#2b1a1f")]
    return s, out


def tent():
    s, rng = TALL, random.Random(71)
    out = [sky(s, ["#0b1230", "#1f2c5c", "#4d4d83", "#b57a83"]), stars(s, 420, 680, 72)]
    for _ in range(260):
        t = rng.random()
        out.append(dot(80 + 460 * t + rng.gauss(0, 34), 620 - 600 * t + rng.gauss(0, 34), rng.uniform(5, 28), "#b9b4e6", .05))
    out += [ridge(s, 700, 34, "#2b2f57", 73), firs(s, 30, 765, 8, 74, (60, 150), "#12182f"), ridge(s, 770, 8, "#12182f", 74)]
    out += [glow(330, 820, 170, "#ffb45a", .8), shape([(200, 868), (330, 720), (460, 868)], "#f0983f"), shape([(330, 720), (460, 868), (510, 846), (370, 722)], "#b9632c")]
    return s, out + [shape([(292, 868), (330, 760), (368, 868)], "#ffe2a0"), ridge(s, 872, 5, "#0b1022", 75)]


def face(person, number):
    """A plain portrait on the colour of the person; hair and skin go by the place in the list."""
    hair, skin = HAIR[number % len(HAIR)], SKIN[number % len(SKIN)]
    back = rect(66, 96, 108, 96, hair) if number % 2 == 0 else ""
    eyes = dot(102, 116, 5, "#2b2320") + dot(138, 116, 5, "#2b2320")
    smile = '<path d="M102 138q18 18 36 0" fill="none" stroke="#8c4a3c" stroke-width="5" stroke-linecap="round"/>'
    fringe = f'<path d="M64 112C60 40 180 40 176 112C160 84 120 76 {84 + 12 * (number % 3)} 84C74 90 68 100 64 112Z" fill="{hair}"/>'
    shirt = '<path d="M36 240C40 186 80 176 120 176S200 186 204 240Z" fill="#f4ead6"/>'
    return FACE, [rect(0, 0, *FACE, person.get("color", NO_COLOR)), back, rect(104, 150, 32, 40, skin), shirt,
                  dot(120, 114, 52, skin), eyes, smile, fringe]


def wallpaper():
    s = SCREEN
    return s, [sky(s, ["#33506b", "#5f8494", "#a9b9a8"]), ridge(s, 640, 60, "#4d7181", 81),
               ridge(s, 760, 50, "#3b5b6b", 82), ridge(s, 880, 40, "#2b4553", 83)]


PHOTOS = (lighthouse, harbour, sailing, lake, forest, breakfast, cabin, balloons, poppies, tent)


def save(folder, name, drawing):
    (w, h), parts = drawing
    svg = f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}">{"".join(parts)}</svg>'
    subprocess.run(["rsvg-convert", "-z", str(ZOOM), "-o", folder / f"{name}.png"], input=svg.encode(), check=True)


def main(folder):
    folder.mkdir(parents=True, exist_ok=True)
    for draw in PHOTOS:
        save(folder, draw.__name__, draw())
    save(folder, "wallpaper", wallpaper())

    world = json.loads(WORLD.read_text(encoding="utf-8"))
    for number, person in enumerate(world["people"] + world["circle"]):
        save(folder, f"face-{person['id']}", face(person, number))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
