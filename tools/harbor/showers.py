"""Bake the periodic rain field, retained pavement water, and low cloud in wind coordinates."""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates, shift

WIDTH, HEIGHT = 512, 384
LENGTH = 8192.0
SPEED = 11.6
u, v = np.meshgrid((np.arange(WIDTH) + 0.5) / WIDTH, (np.arange(HEIGHT) + 0.5) / HEIGHT)
rng = np.random.default_rng(59171)


def smooth(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def noise(x, y, cols, rows):
    lattice = rng.random((rows, cols))
    xi, yi = np.floor(x * cols).astype(int), np.floor(y * rows).astype(int)
    xf, yf = smooth(x * cols - xi), smooth(y * rows - yi)
    lower = lattice[yi % rows, xi % cols] * (1 - xf) + lattice[yi % rows, (xi + 1) % cols] * xf
    upper = lattice[(yi + 1) % rows, xi % cols] * (1 - xf) + lattice[(yi + 1) % rows, (xi + 1) % cols] * xf
    return lower * (1 - yf) + upper * yf


# Long rain bands break into cells. The smaller structures roughen cloud edges
# without imposing the speckled cloud texture on water falling hundreds of metres.
x = u + 0.085 * np.sin(2 * np.pi * v) + 0.15 * (noise(u, v, 4, 3) - 0.5)
y = v + 0.07 * (noise(u, v, 5, 4) - 0.5)
bands = 0.5 + 0.5 * np.cos(2 * np.pi * (3 * x + y + 0.03))
core = 0.50 * bands + 0.31 * noise(x, y, 9, 7) + 0.19 * noise(x, y, 17, 15)
rain = smooth((core - 0.46) / 0.36) ** 1.4
billows = (0.50 * noise(x, y, 30, 21) + 0.29 * noise(x, y, 62, 45)
           + 0.15 * noise(x, y, 124, 92) + 0.06 * noise(x, y, 240, 180))
cloud = smooth((core + 0.42 * (billows - 0.5) - 0.32) / 0.43)

# Solve fill and drying at a stationary point as this rain passes over it.
# At a fixed point U decreases with time, so integrate from high U to low U.
dt = LENGTH / (WIDTH * SPEED)
fill = rain / 23.0
drain = (1 - rain) / 118.0
equilibrium = fill / (fill + drain)
decay = np.exp(-dt * (fill + drain))
water = np.empty_like(rain)
stored = np.zeros(HEIGHT)
for _ in range(4):
    for col in reversed(range(WIDTH)):
        stored = equilibrium[:, col] + (stored - equilibrium[:, col]) * decay[:, col]
        water[:, col] = stored

# Resolve the near cloud deck in 3D. Each voxel stores extinction and the
# baked sun/moon illumination; density and lighting move with the rain.

nx, ny, nz = 256, 192, 32
bottom, top = 320.0, 960.0
dz = (top - bottom) / nz
z, vv, uu = np.meshgrid((np.arange(nz) + 0.5) / nz, (np.arange(ny) + 0.5) / ny,
                         (np.arange(nx) + 0.5) / nx, indexing="ij")
h = bottom + z * (top - bottom)
z = (h - bottom) / 1040.0
coarse = cloud.reshape(ny, 2, nx, 2).mean(axis=(1, 3))
# Vertical shear and tilted curls prevent repeated silhouettes across slices.
up = uu + 0.019 * z + 0.014 * np.sin(2 * np.pi * (vv + 0.32 * z))
vp = vv - 0.011 * np.sin(2 * np.pi * (uu - 0.41 * z))

def volume_noise(cols, rows, layers):
    seeds = rng.random((layers, rows, cols)).astype("float32")
    return map_coordinates(seeds, [z * layers, vp * rows, up * cols],
                           order=3, mode="grid-wrap", prefilter=True).astype("float32")

billow = (0.53 * volume_noise(15, 11, 6) + 0.26 * volume_noise(36, 25, 10)
          + 0.14 * volume_noise(78, 51, 17) + 0.07 * volume_noise(143, 97, 22))
base = 540.0 - 75.0 * coarse + 32.0 * (coarse - 0.5) ** 2
cap = base + 40.0 + 235.0 * coarse ** 1.8
boundary = np.minimum((h - base) / 88.0, (cap - h) / 99.0)
density = np.clip(0.92 * (coarse - 0.57) + 1.4 * (billow - 0.5)
                  + np.minimum(0.18, boundary), 0, 1)
extinction = 0.0039
zenith = np.cumsum(density[::-1], axis=0)[::-1] * (extinction * dz)

def illumination(key):
    east, up_y, south = key
    wind = (0.8 * east + 0.6 * south) / up_y + 0.32
    across = (-0.6 * east + 0.8 * south) / up_y
    offset = (-across * dz * ny / 6144.0, -wind * dz * nx / LENGTH)
    depth = np.zeros((ny, nx))
    lit = np.empty_like(density)
    for layer in reversed(range(nz)):
        depth = shift(depth, offset, order=1, mode="grid-wrap", prefilter=False)
        tau = extinction * dz / up_y * density[layer]
        halfway = depth + 0.5 * tau
        lit[layer] = (0.54 * np.exp(-halfway) + 0.30 * np.exp(-0.19 * halfway)
                      + 0.16 * np.exp(-0.66 * zenith[layer]))
        depth += tau
    # Project the same quantized slabs used by the sky onto a plane below
    # the cloud. Use half-slab positions for both the sun and the moon.
    gy, gx = np.meshgrid((np.arange(HEIGHT) + 0.5) * ny / HEIGHT - 0.5,
                         (np.arange(WIDTH) + 0.5) * nx / WIDTH - 0.5, indexing="ij")
    depth_ground = np.zeros_like(gx)
    slabs = np.round(255 * density.reshape(nz // 2, 2, ny, nx).mean(axis=1)) / 255
    for j, slab in enumerate(slabs):
        coords = [gy - offset[0] * (2*j + 1), gx - offset[1] * (2*j + 1)]
        depth_ground += map_coordinates(slab, coords, order=1, mode="grid-wrap") * (2*dz*extinction/up_y)
    return lit, np.exp(-depth_ground)


sun, sun_path = illumination((-0.396708, 0.101056, -0.912365))
moon, moon_path = illumination((-0.41042, 0.23853, -0.88013))
# The camera drives below the deck, so every viewing ray crosses the same
# height slabs in order. Store integrated extinction and density-weighted
# light for each pair of slices. This halves the texture reads per ray.
pairs = density.reshape(nz // 2, 2, ny, nx)
weight = np.maximum(1e-8, pairs.sum(axis=1))
def slab_light(light):
    return (pairs * light.reshape(pairs.shape)).sum(axis=1) / weight

amount = pairs.mean(axis=1)
volume = np.stack((amount, amount * slab_light(sun), amount * slab_light(moon)), axis=-1)
sheets = [np.pad(layer, ((16, 16), (16, 16), (0, 0)), mode="wrap") for layer in volume]
atlas = np.vstack([np.hstack(sheets[j:j+8]) for j in range(0, len(sheets), 8)])
target = Path(__file__).resolve().parents[2] / "assets/harbor"
Image.fromarray(np.round(255 * atlas).astype("uint8")).save(target / "shower-cloud.png")
field = np.stack((rain, 0.08 + 0.86 * water, sun_path, moon_path), axis=-1)
Image.fromarray(np.round(255 * field).astype("uint8")).save(target / "showers.png")
