"""Bake the fictional city around the bay, in tangential metres.

Run uv run --with numpy --with scipy --with pillow tools/harbor/bay.py
The ring is unpacked by city() in port_sky_light.gdshaderinc. RGB
contains covered radiance plus lens scatter, alpha contains occlusion.
"""

import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter

RADIUS = 2900
WIDTH, HEIGHT, GUTTER, AA = 4096, 400, 16, 4
SPAN = WIDTH - 2 * GUTTER
PIXELS = 4 * SPAN
LENGTH = math.tau * RADIUS
DEST = Path(__file__).resolve().parents[2] / "assets/harbor"
BLACK = (0, 0, 0)
ICE = (117, 185, 218)
GOLD = (232, 151, 66)
RED = (255, 38, 14)
IVORY = (253, 215, 147)
LILAC = (154, 155, 230)


def scale(rgb, power):
    return tuple(min(255, int(v * power)) for v in rgb)


class Skyline:
    def __init__(self):
        self.finish = Image.new("L", (AA * PIXELS, AA * HEIGHT))
        self.lamps = Image.new("RGB", self.finish.size)
        self.body = ImageDraw.Draw(self.finish)
        self.light = ImageDraw.Draw(self.lamps)
        self.rng = random.Random(33073)

    def point(self, x, y):
        return (round(AA * PIXELS * (0.5 + x / LENGTH)), round(AA * HEIGHT * (420 - y) / 448))

    def panel(self, corners, value, rgb=BLACK):
        p = [self.point(x, y) for x, y in corners]
        self.body.polygon(p, fill=int(value))
        self.light.polygon(p, fill=rgb)

    def line(self, a, b, value, rgb=BLACK, width=1):
        p = [self.point(*a), self.point(*b)]
        w = max(1, round(width * AA * PIXELS / LENGTH))
        self.body.line(p, fill=int(value), width=w)
        self.light.line(p, fill=rgb, width=w)

    def beacon(self, x, y, rgb=RED, radius=1.55):
        self.light.ellipse(
            [self.point(x - radius, y + radius), self.point(x + radius, y - radius)], fill=rgb
        )

    def facade(self, left, right, base, h, pitch, tint, accent, density):
        # Height-dependent glass reflectance and contiguous lit offices.
        # A tenant occupies several bays, often most of a single floor.
        rng = self.rng
        window = rng.uniform(1.1, 2.3)
        for i in range(math.ceil(h / pitch)):
            low, high = base + i * pitch, base + min(h, (i + 1) * pitch)
            x0, x1 = left(low), right(low)
            u = 0.52 + 0.36 * min(high / 100, 1) + 0.08 * math.sin(high * 0.041) + rng.uniform(-0.04, 0.04)
            self.panel([(x0, low), (x1, low), (right(high), high), (left(high), high)], tint * u)
            prob = density * rng.uniform(0.05, 1.95)
            col = accent if rng.random() < 0.72 else rng.choice([ICE, IVORY, GOLD])
            x = x0 + 1.3
            y = (low + high) * 0.5
            while x < x1 - 1:
                length = min(x1 - x - 1, window * rng.randint(1, 7))
                if rng.random() < prob and high - low > 2.2:
                    rgb = scale(col, rng.uniform(0.14, 0.68))
                    self.line((x, y), (x + length, y), tint * u * 0.68, rgb, 1.65)
                x += length + window * 0.59

    def block(self, x, width, h, base=0, taper=0, crown=False):
        rng = self.rng
        mid = rng.uniform(-0.35, 0.22)
        shade = rng.uniform(92, 178)
        accent = rng.choice([ICE, IVORY, GOLD, LILAC])
        left = lambda y: x - (width - taper * (max(y - base, 0) / h) ** 0.68) * 0.5
        right = lambda y: 2 * x - left(y)
        corner = lambda y: x + 2 * mid * (x - left(y))
        pitch = rng.uniform(3.3, 4.4)
        density = rng.uniform(0.21, 0.59)
        self.facade(left, corner, base, h, pitch, shade * 1.22, accent, density)
        self.facade(corner, right, base, h, pitch, shade * 0.59, accent, density)
        top = h + base
        self.line((left(top), top), (right(top), top), 140, scale(accent, 0.37) if crown else BLACK, 1.5)
        dx = (right(top) - left(top)) * 0.21
        self.panel([(x - dx, top), (x + dx, top), (x + dx, top + 5), (x - dx, top + 5)], shade * 0.47)
        if top > 100:
            end = top + rng.uniform(9, 22)
            self.line((x, top + 5), (x, end), 94, width=1.8)
            self.beacon(x, end)
            if rng.random() < 0.53:
                self.beacon(left(top), top + 1)
                self.beacon(right(top), top + 1)
        if crown:
            for edge in (left, right, corner):
                for j in range(10):
                    a = top - j * h * 0.10
                    b = top - (j + 1) * h * 0.10
                    self.line((edge(a), a), (edge(b), b), 192, scale(accent, 0.28), 1.7)

    def wheel(self, x):
        hub = (x, 111)

        def spoke(i, r):
            t = math.tau * i / 72
            return (x + r * 0.91 * math.cos(t), hub[1] + r * math.sin(t))

        for i in range(72):
            inner, outer = spoke(i, 88), spoke(i, 99)
            led = [ICE, LILAC, (221, 102, 156), LILAC][(i // 9) % 4]
            self.line(hub, outer, 98, scale(led, 0.28 if i % 6 == 0 else 0.045), 0.85)
            self.line(inner, spoke(i + 1, 88), 138, scale(led, 0.26), 1.05)
            self.line(outer, spoke(i + 1, 99), 174, scale(led, 0.75), 2.6)
            self.line(inner, spoke(i + 1, 99), 105, width=0.6)
            self.line(outer, (outer[0], outer[1] - 4), 95, scale(IVORY, 0.3), 2.3)
        for side in (-1, 1):
            self.line(hub, (x + side * 43, 3), 183, scale(ICE, 0.24), 5)
        self.beacon(*hub, IVORY, 3.7)

    def aerial(self, x):
        def spread(t):
            return 3 + 64 * math.exp(-0.014 * t)

        for i in range(18):
            y, t = i * 15, (i + 1) * 15
            ember = GOLD if i < 11 or i % 4 < 2 else IVORY
            for side in (-1, 1):
                leg = (x + side * spread(y), y)
                self.line(leg, (x + side * spread(t), t), 137, scale(ember, 0.72), 3.2)
                self.line(leg, (x - side * spread(t), t), 102, scale(ember, 0.28), 1.44)
        for y, w in [(144, 38), (249, 23)]:
            self.line((x - w / 2, y), (x + w / 2, y), 120, scale(IVORY, 0.46), 9.2)
        self.line((x, 270), (x, 316), 174, scale(IVORY, 0.46), 3.1)
        self.beacon(x, 316, RED, 2.5)

    def streets(self):
        rng = self.rng
        centres = [
            (-5350, 620, 130),
            (-1890, 540, 205),
            (-1210, 320, 157),
            (1005, 340, 105),
            (2810, 560, 160),
            (3700, 490, 160),
            (5580, 340, 182),
        ]
        for layer in range(3):
            x = -6800
            while x < 6970:
                crest = max(height * math.exp(-(((x - c) / spread) ** 2)) for c, spread, height in centres)
                peak = [1, 0.57, 0.26][layer] * crest
                h = rng.uniform(0.36, 1.08) * (14 + peak) + rng.uniform(0, 20)
                w = rng.uniform(14, 44) + rng.uniform(0.11, 0.32) * h
                gap = rng.uniform(8, 64)
                if (-1700 < x < -1510 or 2040 < x < 2350) and layer > 0:
                    h *= 0.35
                self.block(x, w, h, taper=w * rng.uniform(0, 0.23))
                x += w + gap
            if layer == 0:
                self.aerial(-1570)
                self.block(-2235, 97, 275, taper=24, crown=True)
                self.block(-1961, 68, 207)
                self.block(-1214, 130, 198)
                self.block(-1235, 68, 46, base=198)
                self.block(-990, 83, 149, crown=True)
                self.block(2772, 153, 339, taper=65, crown=True)
                for dx in [-32, 32]:
                    self.block(2772 + dx, 24, 22, base=339, taper=3)
                for j in range(3):
                    self.block(2370 + j * 110, 87, 126 + j * 38, taper=4)
                self.block(3115, 76, 231, crown=True)
                self.block(3218, 85, 231, crown=True)
                self.wheel(2198)
        # The low revetment and groups of berth lights run in front of the city.
        self.panel([(-6890, -6), (-6890, 4.8), (7160, 4.8), (7160, -6)], 63)
        x = -6780
        while x < 6900:
            dx = rng.uniform(12, 33)
            color = rng.choice([IVORY, ICE, GOLD])
            h = rng.uniform(5, 11)
            for i in range(rng.randrange(3, 18)):
                self.beacon(x, h, scale(color, rng.uniform(0.46, 1.0)), rng.uniform(0.98, 2.25))
                x += dx
            x += rng.uniform(54, 235)

    def write(self):
        size = (PIXELS, HEIGHT)

        def filter_layer(img):
            return np.asarray(img.resize(size, Image.Resampling.BOX), np.float32) / 255

        finish = filter_layer(self.finish)
        mask = filter_layer(self.finish.point(lambda x: 255 if x else 0))
        bulbs = filter_layer(self.lamps)
        scattered = 0.72 * gaussian_filter(bulbs, (2.7, 2.7, 0)) + 0.35 * gaussian_filter(bulbs, (8, 8, 0))
        for t, shadow, glass, flux in [
            ("dusk", (0.102, 0.106, 0.16), (0.69, 0.62, 0.59), 0.68),
            ("moon", (0.038, 0.056, 0.092), (0.085, 0.130, 0.182), 1.70),
        ]:
            rgb = (
                mask[:, :, None] * np.array(shadow, dtype="f")
                + finish[:, :, None] * np.array(glass, dtype="f")
                + flux * (bulbs + scattered)
            )
            # Four quadrants and a wrapped gutter keep filtering continuous
            # across the azimuth seam even on GPUs limited to 4k textures.
            enc = np.dstack((np.minimum(rgb / 2, 1), mask))
            enc = np.uint8(np.rint(enc * 255))
            strips = [enc[:, (np.arange(WIDTH) + q * SPAN - GUTTER) % PIXELS] for q in range(4)]
            Image.fromarray(np.vstack(strips)).save(DEST / f"city-{t}.png")


if __name__ == "__main__":
    skyline = Skyline()
    skyline.streets()
    skyline.write()
