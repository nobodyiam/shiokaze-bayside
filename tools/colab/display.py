"""Encode linear Godot viewport readbacks as display sRGB, exactly once."""

import argparse
from pathlib import Path

import numpy as np
from PIL import Image


def display_lut():
    # RGBA half-float has only 65,536 possible bit patterns per channel.
    # Apply the transfer function before quantizing the shadows to eight bits.
    bits = np.arange(65536, dtype="<u2").view("<f2")
    x = np.nan_to_num(bits).clip(0, 1).astype(np.float64)
    y = np.where(x < 0.0031308, 12.92 * x, 1.055 * x ** (1 / 2.4) - 0.055)
    return np.rint(y * 255).astype("u1")


def encode(source, lut):
    buffer = np.fromfile(source, dtype="<u2").reshape(900, 1600, 4)
    if not np.isfinite(buffer.view("<f2")).all():
        raise ValueError(f"Nonfinite values in {source}")
    return Image.fromarray(lut[buffer[:, :, :3]])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folders", type=Path, nargs="+")
    args = parser.parse_args()
    lut = display_lut()
    for folder in args.folders:
        files = sorted(folder.glob("*.rgba16f"))
        for src in files:
            dest = src.with_suffix(".png")
            if not dest.exists() or dest.stat().st_mtime < src.stat().st_mtime:
                encode(src, lut).save(dest, compress_level=1)
        print(folder.name, len(files), "linear readbacks")
