"""Bake the Suruga Bay DEM and conservative height bounds for terrain rays.

Run uv run --with numpy --with scipy --with pillow tools/harbor/ridges.py TILE_DIR
with the four Skadi tiles N{34,35}E{138,139}.hgt.gz. The source URL is
https://s3.amazonaws.com/elevation-tiles-prod/skadi/N35/N35E138.hgt.gz
(substitute both the directory and tile name). See assets/ATTRIBUTION.md.
"""

import gzip
from pathlib import Path
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import map_coordinates

EYE_LAT, EYE_LON = 35.085, 138.685
KM_LAT = 110.94
KM_LON = 111.32 * np.cos(np.deg2rad(EYE_LAT))
TURN = 0.411
SIZE = 2048
CELL_M = 60.0
DEST = Path(__file__).resolve().parents[2] / "assets/harbor/ridges.png"


def load(folder):
    grid = np.empty((7201, 7201), np.int16)
    for lat in (34, 35):
        for lon in (138, 139):
            tile = folder / f"N{lat}E{lon}.hgt.gz"
            with gzip.open(tile) as f:
                h = np.frombuffer(f.read(), ">i2").reshape(3601, 3601)
            i = (35 - lat) * 3600
            j = (lon - 138) * 3600
            grid[i:i + 3601, j:j + 3601] = np.maximum(h, 0)
    return grid


def direct_light(height, slope_x, slope_z, key):
    # March toward the low key across the actual relief. Wider steps in the
    # distance resolve broad mountain shadows without sharpening the penumbra.
    shade = np.ones_like(height)
    for r in np.geomspace(CELL_M, 32000, 110):
        ix = round(r * key[0] / CELL_M)
        iz = round(r * key[2] / CELL_M)
        occluder = np.roll(height, (-iz, -ix), axis=(0, 1))
        if ix > 0: occluder[:, -ix:] = 0
        if ix < 0: occluder[:, :-ix] = 0
        if iz > 0: occluder[-iz:, :] = 0
        if iz < 0: occluder[:-iz, :] = 0
        # The texel offset is rounded. Reproject it along the light bearing.
        horizontal = CELL_M * (ix * key[0] + iz * key[2]) / (key[0]**2 + key[2]**2)
        clearance = height + horizontal * key[1] - occluder
        penumbra = max(CELL_M * 0.18, r * 0.0046)
        np.minimum(shade, np.clip(0.5 + clearance / (2 * penumbra), 0, 1), out=shade)
    cosine = (key[1] - slope_x * key[0] - slope_z * key[2]) / np.sqrt(1 + slope_x**2 + slope_z**2)
    return np.rint(255 * shade * np.clip(cosine, 0, 1)).astype(np.uint8)


def route_bounds(height, x, z):
    # Every eye within 3 km of the bay centre and above -50 m relative to
    # sea level is covered. Expand each radial band by the camera radius
    # and a triangle diagonal before assigning it to possible view bearings.
    bins = 128
    pad = 3000 + CELL_M * np.sqrt(2)
    radius = np.hypot(x, z)
    sector = (np.arctan2(x, -z) * bins / (2 * np.pi)).astype(np.float64)
    sector = np.floor(sector).astype(int) % bins
    near = np.full(bins, 64000.0)
    tangent = np.zeros(bins)
    for lower in range(4500, 60500, 500):
        land = (radius >= lower) & (radius < lower + 500) & (height > 0)
        if not np.any(land):
            continue
        top = np.zeros(bins)
        np.maximum.at(top, sector[land], height[land])
        nearest = lower - pad
        spread = int(np.ceil(np.arcsin(pad / lower) * bins / (2 * np.pi))) + 1
        for offset in range(-spread, spread + 1):
            visible = np.roll(top, offset)
            valid = visible > 0
            near[valid] = np.minimum(near[valid], nearest)
            tangent[valid] = np.maximum(tangent[valid], (visible[valid] + 50) / nearest)
    limits = np.zeros((bins, 4), dtype=np.uint8)
    limits[:, 0] = np.floor(near / 256)
    limits[:, 1] = np.minimum(255, np.ceil(tangent * 255))
    limits[:, 3] = 255
    return limits


def pack(grid):
    z, x = np.indices((SIZE, SIZE), dtype=np.float32)
    x = (x - SIZE // 2) * CELL_M
    z = (z - SIZE // 2) * CELL_M
    east = (x * np.cos(TURN) + z * np.sin(TURN)) / (1000 * KM_LON)
    north = (x * np.sin(TURN) - z * np.cos(TURN)) / (1000 * KM_LAT)
    height = map_coordinates(grid, ((36 - EYE_LAT - north) * 3600, (EYE_LON - 138 + east) * 3600),
                             order=1, output=np.float32)
    radius2 = x*x + z*z
    height = np.maximum(0, height - radius2 / (2 * 6371000))
    height[(radius2 < 5000**2) | (radius2 > 60000**2) | (height < 3)] = 0
    slope_z, slope_x = np.gradient(height, CELL_M)
    words = np.rint(height * 8).astype(np.uint16)
    atlas = np.zeros((SIZE + SIZE // 2, SIZE, 4), dtype=np.uint8)
    base = atlas[:SIZE]
    base[..., 0] = words >> 8
    base[..., 1] = words & 255
    base[..., 2] = direct_light(height, slope_x, slope_z, (-0.396708, 0.101056, -0.912365))
    base[..., 3] = direct_light(height, slope_x, slope_z, (-0.41042, 0.23853, -0.88013))
    # A cell is bounded by all four vertices, including its far edges.
    grid_pad = np.pad(words, ((0, 1), (0, 1)), mode="edge")
    upper = np.maximum.reduce([grid_pad[z:z + SIZE, x:x + SIZE] for z in range(2) for x in range(2)])
    start = 0
    while upper.shape[0] > 1:
        n = upper.shape[0] // 2
        upper = upper.reshape(n, 2, n, 2).max(axis=(1, 3))
        level = atlas[SIZE:SIZE + n, start:start + n]
        level[..., 0] = upper >> 8
        level[..., 1] = upper & 255
        start += n
    atlas[-1, SIZE // 2:SIZE // 2 + 128] = route_bounds(height, x, z)
    return atlas


if __name__ == "__main__":
    Image.fromarray(pack(load(Path(sys.argv[1])))).save(DEST)
