"""Project the existing squall onto planes perpendicular to the sun and moon.

uv run --with numpy --with pillow python tools/harbor/cloud_light.py
The two channels store direct-beam transmission, in linear light.
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ASSETS = Path(__file__).resolve().parents[2] / "assets/harbor"
WIDTH, HEIGHT = 1024, 512
RADIUS = 3850.0


def beam(bank, azimuth, elevation):
    az, el = np.deg2rad([azimuth, elevation])
    across = ((np.arange(WIDTH) + 0.5) / WIDTH - 0.5) * 8100.0
    up = ((np.arange(HEIGHT) + 0.5) / HEIGHT * 4000.0 - 1100.0)[:, None]
    along = np.sqrt(np.maximum(0.0, RADIUS**2 - across**2))
    x = -np.sin(az) * along + np.cos(az) * across
    z = -np.cos(az) * along - np.sin(az) * across
    height = (up + np.sin(el) * along) / np.cos(el)
    u = (0.5 + np.arctan2(x, -z) / (2 * np.pi)) * bank.shape[1] - 0.5
    v = (2750.0 - height) / 2850.0 * bank.shape[0] - 0.5
    iu, iv = np.floor(u).astype(int), np.floor(v).astype(int)
    fu, fv = u - iu, v - iv
    def row(y):
        return bank[y, iu % bank.shape[1]] * (1-fu) + bank[y, (iu+1) % bank.shape[1]] * fu
    a = row(np.clip(iv, 0, bank.shape[0]-1))
    b = row(np.clip(iv+1, 0, bank.shape[0]-1))
    transmission = 1.0 - (a*(1-fv) + b*fv) / 255.0
    transmission[(np.abs(across) > RADIUS) | (v < 0) | (v >= bank.shape[0])] = 1.0
    # Finite angular source at the cloud bank softens filaments over a few metres.
    return Image.fromarray(np.uint8(np.rint(255*transmission))).filter(ImageFilter.GaussianBlur(1.05))


if __name__ == "__main__":
    bank = np.asarray(Image.open(ASSETS / "squall.png").getchannel("R"))
    daylight = beam(bank, 23.5, 5.8)
    moonlight = beam(bank, 25.0, 13.8)
    Image.merge("RGB", (daylight, moonlight, Image.new("L", daylight.size))).save(ASSETS / "cloud-transmission.png")
