"""Membuat animasi Lottie milik Celengin sendiri (tanpa aset pihak ketiga).

  python3 tool/gen_lottie.py   ->  assets/lottie/{coins,sparkle,twinkle}.json

Bentuknya sengaja sederhana (elips + bintang) supaya berkasnya kecil dan
tetap tajam di semua ukuran layar.
"""
import json
import math
import random
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / 'assets' / 'lottie'
EASE_OUT = ({'x': [0.2], 'y': [1]}, {'x': [0.3], 'y': [0]})
EASE_IN = ({'x': [0.7], 'y': [1]}, {'x': [0.6], 'y': [0]})
LINEAR = ({'x': [1], 'y': [1]}, {'x': [0], 'y': [0]})


def rgb(h):
    h = h.lstrip('#')
    return [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)] + [1]


def static(v):
    return {'a': 0, 'k': v}


def anim(frames, ease=EASE_OUT):
    """frames: [(t, value)]; value boleh angka atau list."""
    ks = []
    for i, (t, v) in enumerate(frames):
        v = v if isinstance(v, list) else [v]
        k = {'t': t, 's': v}
        if i < len(frames) - 1:
            k['i'], k['o'] = ease
        ks.append(k)
    return {'a': 1, 'k': ks}


def tr():
    return {
        'ty': 'tr', 'p': static([0, 0]), 'a': static([0, 0]),
        's': static([100, 100]), 'r': static(0), 'o': static(100),
    }


def ellipse(w, h, color, x=0, y=0, opacity=100):
    return {
        'ty': 'gr', 'it': [
            {'ty': 'el', 'd': 1, 'p': static([x, y]), 's': static([w, h])},
            {'ty': 'fl', 'c': static(rgb(color)), 'o': static(opacity), 'r': 1},
            tr(),
        ],
    }


def star(outer, inner, color, points=4):
    return {
        'ty': 'gr', 'it': [
            {
                'ty': 'sr', 'sy': 1, 'd': 1, 'pt': static(points),
                'p': static([0, 0]), 'r': static(0),
                'ir': static(inner), 'is': static(0),
                'or': static(outer), 'os': static(0),
            },
            {'ty': 'fl', 'c': static(rgb(color)), 'o': static(100), 'r': 1},
            tr(),
        ],
    }


def layer(ind, name, shapes, p, s=None, r=None, o=None, ip=0, op=120):
    return {
        'ddd': 0, 'ind': ind, 'ty': 4, 'nm': name, 'sr': 1, 'ao': 0, 'bm': 0,
        'ip': ip, 'op': op, 'st': 0,
        'ks': {
            'o': o or static(100), 'r': r or static(0), 'p': p,
            'a': static([0, 0, 0]), 's': s or static([100, 100, 100]),
        },
        'shapes': shapes,
    }


def comp(name, w, h, op, layers):
    return {
        'v': '5.7.4', 'fr': 60, 'ip': 0, 'op': op, 'w': w, 'h': h,
        'nm': name, 'ddd': 0, 'assets': [], 'layers': layers,
    }


def coin_shapes(d):
    return [
        ellipse(d * .34, d * .2, '#FFFFFF', -d * .12, -d * .2, 55),
        ellipse(d * .2, d * .46, '#F59F00', 0, 0),
        ellipse(d * .66, d * .66, '#FFD43B'),
        ellipse(d, d, '#E8A317'),
    ]


def coins():
    """Hujan koin emas yang berputar (2 detik, sekali main)."""
    rnd = random.Random(7)
    W, H, OP = 400, 600, 150
    layers = []
    for i in range(16):
        d = rnd.uniform(28, 46)
        x = rnd.uniform(20, W - 20)
        start = rnd.randint(0, 50)
        dur = rnd.randint(70, 95)
        end = min(OP, start + dur)
        drift = rnd.uniform(-40, 40)
        spin = []
        t, wide = start, True
        step = rnd.randint(9, 14)
        while t <= end:
            spin.append((t, [100 if wide else 12, 100, 100]))
            wide = not wide
            t += step
        layers.append(layer(
            i + 1, f'koin{i}', coin_shapes(d),
            p=anim([(start, [x, -40, 0]), (end, [x + drift, H + 50, 0])],
                   EASE_IN),
            s=anim(spin, LINEAR) if len(spin) > 1 else None,
            r=anim([(start, rnd.uniform(-20, 20)),
                    (end, rnd.uniform(-60, 60))], LINEAR),
            ip=start, op=end,
        ))
    return comp('Koin', W, H, OP, layers)


SPARK = ['#FFD43B', '#2BB58C', '#FF8FA3', '#74C0FC', '#B197FC', '#FFA94D']


def sparkle():
    """Letupan bintang kecil dari tengah (0,75 detik, sekali main)."""
    W = H = 240
    OP = 45
    layers = []
    for i in range(10):
        a = i / 10 * math.tau + .3
        dist = 78 if i % 2 == 0 else 100
        size = 13 if i % 2 == 0 else 9
        x, y = W / 2 + math.cos(a) * dist, H / 2 + math.sin(a) * dist
        layers.append(layer(
            i + 1, f'bintang{i}',
            [star(size, size * .38, SPARK[i % len(SPARK)])],
            p=anim([(0, [W / 2, H / 2, 0]), (30, [x, y, 0])]),
            s=anim([(0, [0, 0, 100]), (14, [120, 120, 100]),
                    (OP, [0, 0, 100])]),
            r=anim([(0, 0), (OP, 90)], LINEAR),
            op=OP,
        ))
    return comp('Kilau', W, H, OP, layers)


def twinkle():
    """Bintang berkelip di sekitar maskot (berulang, 2 detik)."""
    W = H = 200
    OP = 120
    spots = [(30, 46, 11, 0), (172, 38, 8, 30), (182, 140, 10, 60),
             (22, 150, 7, 90), (100, 14, 6, 45)]
    layers = []
    for i, (x, y, size, off) in enumerate(spots):
        frames = []
        for t in range(0, OP + 1, 30):
            phase = ((t + off) // 30) % 4
            v = [100, 100, 100] if phase == 0 else (
                [55, 55, 100] if phase == 2 else [20, 20, 100])
            frames.append((t, v))
        layers.append(layer(
            i + 1, f'kelip{i}',
            [star(size, size * .36, SPARK[i % len(SPARK)])],
            p=static([x, y, 0]), s=anim(frames),
            r=anim([(0, 0), (OP, 45 if i % 2 else -45)], LINEAR),
            op=OP,
        ))
    return comp('Kelip', W, H, OP, layers)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, fn in (('coins', coins), ('sparkle', sparkle),
                     ('twinkle', twinkle)):
        (OUT / f'{name}.json').write_text(
            json.dumps(fn(), separators=(',', ':')))
    print('Lottie dibuat di', OUT)


if __name__ == '__main__':
    main()
