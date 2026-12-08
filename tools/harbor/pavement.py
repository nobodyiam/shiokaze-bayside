"""Bake the harbor's CC0 road scan over longitudinal shutter travel, in source texels.

Run from the project root with uv run --with numpy --with pillow python tools/harbor/pavement.py.
"""
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2] / "assets" / "harbor"
WIDTHS = (0, 4, 12, 32, 64, 128, 192, 256)


def srgb(light):
    return np.where(light < 0.0031308, light * 12.92, 1.055 * light**(1.0/2.4) - 0.055)


def scan_fields(root):
    def read(name):
        return np.asarray(Image.open(root / f"asphalt-{name}.jpg").convert("RGB"), dtype=float) / 255.0

    color = read("color")
    linear = np.where(color <= 0.04045, color / 12.92, ((color + 0.055) / 1.055)**2.4)
    luminance = linear @ [0.26, 0.55, 0.19]
    xy = read("normal")[:, :, :2] * 2.0 - 1.0
    z = np.sqrt(np.maximum(0.01, 1.0 - np.sum(xy**2, axis=2)))
    slopes = xy / z[:, :, None]
    rough = 0.48 + 0.36 * read("rough")[:, :, 1]
    return np.dstack((luminance, slopes, rough**4, np.sum(slopes**2, axis=2)))


def travel_average(fields, width):
    if not width:
        return fields
    h = fields.shape[0]
    # Keep eight output positions across the box, retaining the full lateral resolution.
    rows = min(h, 2**int(np.ceil(np.log2(8.0*h/width))))
    centres = (np.arange(rows) + 0.5) * h / rows
    prefix = np.concatenate((np.zeros_like(fields[:1]), np.cumsum(fields, axis=0)))

    def integral(at):
        index = np.floor(at).astype(int)
        wrapped = index % h
        return (prefix[wrapped] + (index // h)[:, None, None] * prefix[h]
                + (at-index)[:, None, None]*fields[wrapped])

    return (integral(centres + width / 2) - integral(centres - width / 2)) / width


def bake(root):
    fields = scan_fields(root)
    target = root / "pavement"
    target.mkdir(exist_ok=True)
    for width in WIDTHS:
        band = travel_average(fields, width)
        slopes = band[:, :, 1:3]
        mean_square = np.sum(slopes**2, axis=2)
        variance = np.maximum(0.0, band[:, :, 4] - mean_square)
        normal_xy = slopes / np.sqrt(1.0 + mean_square)[:, :, None]
        # The dry finish applies 0.38 normal relief. Preserve unresolved slope
        # energy in the squared GGX width rather than treating a flat mean as polished.
        rough = ((band[:, :, 3] + 0.5 * 0.38**2 * variance)**0.25 - 0.48) / 0.36
        data = np.dstack((srgb(band[:, :, 0]), normal_xy * 0.5 + 0.5, rough))
        pixels = np.rint(np.clip(data, 0.0, 1.0) * 255).astype(np.uint8)
        Image.fromarray(pixels).save(target / f"scan-{width:03d}.png", compress_level=8)


if __name__ == "__main__":
    bake(ROOT)
