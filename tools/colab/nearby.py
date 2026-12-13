"""Resample illumination along unblurred paths through the existing weather volume.

The original rain, retained water, optical depth, speed, and 16-slab packing
are intentionally fixed. Only the two channels containing light are replaced.
"""

import argparse
import json
import math
import runpy
import shutil
import tempfile
import time
from pathlib import Path

import numpy as np
import torch
from PIL import Image
from reflect import sync


def depth(density, key):
    # Compute each contribution from its original slab. A fractionally shifted
    # image is never used as the input to the next interpolation.
    east, up, south = key
    dx = ((0.8 * east + 0.6 * south) / up + 0.32) * 20 / 32
    dy = (-0.6 * east + 0.8 * south) / up * 20 / 32
    levels = density.shape[0]
    total = 0.5 * density
    for j in range(1, levels):
        x, y = math.floor(dx * j), math.floor(dy * j)
        fx, fy = dx * j - x, dy * j - y
        part = density[j:]
        a = part.roll((-y, -x), dims=(1, 2))
        along = a * (1 - fx) + a.roll(-1, dims=2) * fx
        total[:-j] += along * (1 - fy) + along.roll(-1, dims=1) * fy
    return total * (0.0039 * 20 / up)


def scatter(density):
    # Sample five directions for skylight and a central ray for each key.
    sky = torch.exp(-0.66 * depth(density, (0, 1, 0))) * 0.4
    for i in range(4):
        a = math.pi * 0.5 * i
        key = (0.8 * math.cos(a), 0.6, 0.8 * math.sin(a))
        sky += torch.exp(-0.66 * depth(density, key)) * 0.15
    values = [density]
    for key in [(-0.396708, 0.101056, -0.912365), (-0.41042, 0.23853, -0.88013)]:
        tau = depth(density, key)
        lit = 0.54 * torch.exp(-tau) + 0.30 * torch.exp(-0.19 * tau) + 0.16 * sky
        values.append(density * lit)
    return torch.stack(values, dim=-1).reshape(16, 2, 192, 256, 3).mean(dim=1)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path)
    parser.add_argument("--device", required=True, choices=("mps", "cuda"))
    args = parser.parse_args()
    args.out.mkdir(exist_ok=True, parents=True)
    t0 = time.perf_counter()
    # Run the production generator under a private root, not in assets/.
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        stage = folder / "tools/harbor/showers.py"
        stage.parent.mkdir(parents=True)
        dest = folder / "assets/harbor"
        dest.mkdir(parents=True)
        shutil.copyfile(
            Path(__file__).resolve().parents[1] / "harbor/showers.py", stage
        )
        state = runpy.run_path(str(stage))
        original = np.array(Image.open(dest / "shower-cloud.png"))
        density = torch.from_numpy(state["density"].astype("f4")).to(args.device)
    sync(args.device)
    setup = time.perf_counter() - t0
    times = []
    for _ in range(3):
        start = time.perf_counter()
        layers = scatter(density)
        sync(args.device)
        times.append(time.perf_counter() - start)
    slabs = np.pad(
        layers.cpu().numpy(), ((0, 0), (16, 16), (16, 16), (0, 0)), mode="wrap"
    )
    atlas = np.vstack([np.hstack(slabs[j : j + 8]) for j in (0, 8)])
    image = np.rint(255 * atlas).astype("u1")
    image[:, :, 0] = original[:, :, 0]
    assert np.all(image[:, :, 1:] <= image[:, :, 0:1] + 0.0)
    Image.fromarray(image).save(args.out / "shower-cloud.png")
    log = {
        "device": args.device,
        "times": times,
        "setup": setup,
        "total": time.perf_counter() - t0,
    }
    print(log)
    (args.out / "nearby.json").write_text(json.dumps(log, indent=2))


if __name__ == "__main__":
    main()
