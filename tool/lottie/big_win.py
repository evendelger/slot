#!/usr/bin/env python3
"""Рисует app/assets/lottie/big_win.json: лучи, надпись BIG WIN! и искры.

Анимация собрана кодом, а не взята из библиотеки: лицензия не нужна,
а размер и время легко менять. Буквы — линии, а не текст: Lottie не тянет
за собой шрифт.

    python3 tool/lottie/big_win.py
"""

import json
import math
import pathlib
import random

W, H, FPS, FRAMES = 520, 430, 60, 150  # 2,5 с — столько длится BIG WIN
OUT = pathlib.Path(__file__).parents[2] / "app/assets/lottie/big_win.json"

GOLD, LIGHT, DARK = (0.97, 0.78, 0.27), (1.0, 0.94, 0.66), (0.23, 0.12, 0.03)
NIGHT = (0.055, 0.063, 0.14)


def val(v):
    return {"a": 0, "k": v}


def keys(*frames):
    """(кадр, значение), … с плавным ходом между ними."""
    k = []
    for t, v in frames:
        v = v if isinstance(v, list) else [v]
        k.append({"t": t, "s": v, "i": {"x": [0.3], "y": [1]}, "o": {"x": [0.4], "y": [0]}})
    return {"a": 1, "k": k}


def transform(p=(0, 0), a=(0, 0), s=None, r=None, o=None, kind=None):
    t = {
        "p": val([*p, 0]), "a": val([*a, 0]), "s": s or val([100, 100, 100]),
        "r": r or val(0), "o": o or val(100),
    }
    if kind:  # внутри группы координаты двумерные
        t |= {"ty": kind, "p": val(list(p)), "a": val(list(a)), "s": s or val([100, 100])}
    return t


def group(*items):
    return {"ty": "gr", "it": [*items, transform(kind="tr")]}


def path(points, closed=False):
    """points: (x, y) или (x, y, in, out) с касательными Безье."""
    zero = (0, 0)
    pts = [p if len(p) == 4 else (*p, zero, zero) for p in points]
    return {"ty": "sh", "ks": val({
        "c": closed,
        "v": [[p[0], p[1]] for p in pts],
        "i": [list(p[2]) for p in pts],
        "o": [list(p[3]) for p in pts],
    })}


def fill(color, opacity=100):
    return {"ty": "fl", "c": val([*color, 1]), "o": val(opacity), "r": 1}


def glow(color, radius, opacity):
    """Радиальный градиент: от центра слоя к прозрачному краю."""
    stops = [0, *color, 1, *color] + [0, opacity, 0.6, opacity, 1, 0]
    return {"ty": "gf", "t": 2, "o": val(100), "r": 1, "s": val([0, 0]), "e": val([radius, 0]),
            "g": {"p": 2, "k": val(stops)}}


def stroke(color, width):
    return {"ty": "st", "c": val([*color, 1]), "o": val(100), "w": val(width), "lc": 2, "lj": 2}


def layer(index, name, shapes, ks, start=0, end=FRAMES):
    return {
        "ddd": 0, "ind": index, "ty": 4, "nm": name, "sr": 1, "ks": ks, "ao": 0,
        "shapes": shapes, "ip": start, "op": end, "st": 0, "bm": 0,
    }


# Буквы в клетке 60 × 90, штрихами.
B = [[(0, 0), (0, 90)],
     [(0, 0), (22, 0, (0, 0), (30, 0)), (22, 43, (30, 0), (0, 0)), (0, 43)],
     [(0, 43), (26, 43, (0, 0), (32, 0)), (26, 90, (32, 0), (0, 0)), (0, 90)]]
I = [[(0, 0), (0, 90)]]
G = [[(56, 18, (0, 0), (-10, -24)), (0, 45, (0, -60), (0, 60)), (58, 66, (-12, 32), (0, 0)), (58, 48), (34, 48)]]
WW = [[(0, 0), (20, 90), (40, 26), (60, 90), (80, 0)]]
N = [[(0, 90), (0, 0), (54, 90), (54, 0)]]
EXCL = [[(0, 0), (0, 58)], [(0, 88), (0, 89)]]


def word(letters, gap=30):
    """[(штрихи, ширина)] → штрихи каждой буквы, слово отцентровано по x."""
    width = sum(w for _, w in letters) + gap * (len(letters) - 1)
    x, out = -width / 2, []
    for strokes, w in letters:
        out.append(([[(p[0] + x, p[1] - 45, *p[2:]) for p in s] for s in strokes], x + w / 2))
        x += w + gap
    return out


def letter(index, strokes, cx, cy, start):
    """Буква выпрыгивает с перелётом, затем вместе со всеми пульсирует и гаснет."""
    paths = [path([(p[0] - cx, *p[1:]) for p in s]) for s in strokes]
    scale = keys(
        (start, [0, 0, 100]), (start + 12, [118, 118, 100]), (start + 20, [100, 100, 100]),
        (80, [100, 100, 100]), (92, [107, 107, 100]), (104, [100, 100, 100]),
        (116, [107, 107, 100]), (128, [100, 100, 100]),
    )
    ks = transform(p=(W / 2 + cx, cy), s=scale, o=keys((138, 100), (FRAMES - 1, 0)))
    shapes = [  # первый — верхний
        group(*paths, stroke(LIGHT, 7)),
        group(*paths, stroke(GOLD, 17)),
        group(*paths, stroke(DARK, 29)),
    ]
    return layer(index, "letter", shapes, ks, start=start)


def rays():
    # Гаснут к краям: иначе вылезали бы за скруглённые углы корпуса.
    shapes = []
    for i in range(12):
        a, half = i * math.tau / 12, math.tau / 48
        tip = [(math.cos(a + d) * 420, math.sin(a + d) * 420) for d in (-half, half)]
        shapes.append(path([(0, 0), *tip], closed=True))
    ks = transform(p=(W / 2, H / 2), r=keys((0, 0), (FRAMES - 1, 40)),
                   o=keys((0, 0), (18, 100), (132, 100), (FRAMES - 1, 0)))
    ks["r"]["k"][0] |= {"i": {"x": [1], "y": [1]}, "o": {"x": [0], "y": [0]}}  # равномерно
    return [group(*shapes, glow(GOLD, 285, 0.32))], ks


def spark(index, rnd):
    x, y = rnd.uniform(30, W - 30), rnd.uniform(25, H - 25)
    start, size = rnd.randint(14, 110), rnd.uniform(9, 20)
    star = path([(math.cos(i * math.pi / 4) * (size if i % 2 == 0 else size * 0.22),
                  math.sin(i * math.pi / 4) * (size if i % 2 == 0 else size * 0.22)) for i in range(8)], closed=True)
    end = min(start + 28, FRAMES)
    ks = transform(p=(x, y), s=keys((start, [0, 0, 100]), (start + 12, [100, 100, 100]), (end, [0, 0, 100])),
                   r=keys((start, 0), (end, 60)))
    return layer(index, "spark", [group(star, fill((1, 0.98, 0.85)))], ks, start=start, end=end)


def main():
    rnd = random.Random(7)  # один и тот же файл при каждом запуске
    layers = []
    add = lambda make, *args: layers.append(make(len(layers) + 1, *args))

    for _ in range(18):
        add(spark, rnd)
    start = 4
    for row, cy in ((word([(B, 52), (I, 0), (G, 58)], gap=36), 148),
                    (word([(WW, 80), (I, 0), (N, 54), (EXCL, 0)], gap=36), 282)):
        for strokes, cx in row:
            add(letter, strokes, cx, cy, start)
            start += 5
    shapes, ks = rays()
    add(lambda i: layer(i, "rays", shapes, ks))
    # Затемнение под надписью: на светлых барабанах золото терялось бы.
    shade = {"ty": "rc", "p": val([W / 2, H / 2]), "s": val([W, H]), "r": val(26)}
    add(lambda i: layer(i, "shade", [group(shade, fill(NIGHT, 74))],
                        transform(o=keys((0, 0), (12, 100), (136, 100), (FRAMES - 1, 0)))))

    def rounded(v):
        if isinstance(v, float):
            return round(v, 2)
        if isinstance(v, dict):
            return {k: rounded(x) for k, x in v.items()}
        return [rounded(x) for x in v] if isinstance(v, list) else v

    OUT.write_text(json.dumps(rounded({
        "v": "5.7.0", "nm": "big win", "fr": FPS, "ip": 0, "op": FRAMES,
        "w": W, "h": H, "ddd": 0, "assets": [], "layers": layers,
    }), separators=(",", ":")) + "\n")
    print(f"{OUT.name}: {OUT.stat().st_size / 1024:.1f} КБ, слоёв: {len(layers)}")


if __name__ == "__main__":
    main()
