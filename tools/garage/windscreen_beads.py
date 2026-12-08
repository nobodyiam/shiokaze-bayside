"""Bake the unswept population of pinned droplets in S30 windscreen metres.

Run with uv run --with numpy --with pillow python tools/garage/windscreen_beads.py.
RG stores the coverage-weighted surface slope. B is coverage, A its rain phase.
"""

from pathlib import Path

import numpy as np
from PIL import Image


def main():
    rng = np.random.default_rng(763816)
    width, height = 3072, 1412
    field = np.zeros((height, width, 4), dtype=np.uint8)
    field[:, :, [0, 1, 3]] = 128
    metres_per_pixel = 1.48 / width
    for _ in range(64500):
        x, y = rng.uniform([0, 0], [width, height])
        radius = (0.00020 + 0.00100 * rng.random() ** 2.8) / metres_per_pixel
        lean = rng.uniform(-0.19, 0.19)
        aspect = rng.uniform(0.90, 1.26)
        phase = rng.uniform(0.015, 0.985)
        contact = rng.uniform(0.34, 0.92)
        margin = int(np.ceil(radius * 1.65 + 1))
        left, top = max(int(x) - margin, 0), max(int(y) - margin, 0)
        right, bottom = min(int(x) + margin + 1, width), min(int(y) + margin + 1, height)
        py, px = np.mgrid[top:bottom, left:right]
        u = (px + 0.5 - x) / radius
        v = (py + 0.5 - y) / (radius * aspect)
        u -= lean * v
        r = np.hypot(u, v)
        cover = np.clip(0.5 + (1 - r) * radius, 0.0, 1.0)
        data = field[top:bottom, left:right]
        visible = cover * 255 > data[:, :, 2]
        nx = contact * u
        ny = contact * (v / aspect - lean * u / aspect)
        for channel, value in enumerate((0.5 + nx * cover / 2.70, 0.5 + ny * cover / 2.70,
                                         cover, 0.5 + (phase - 0.5) * cover)):
            data[:, :, channel][visible] = np.round(np.clip(value[visible], 0, 1) * 255)
    target = Path(__file__).resolve().parents[2] / "assets/garage/windscreen-beads.png"
    Image.fromarray(field).save(target, optimize=True)


if __name__ == "__main__":
    main()
