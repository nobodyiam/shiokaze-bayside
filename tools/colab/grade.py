"""Fit an sRGB contrast curve from display-referred fixed-camera histograms."""

import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image


def histogram(source):
    frames = {}
    for path in sorted(source.glob("*-0.png")):
        y = np.array(Image.open(path).convert("L"))
        frames[path.stem] = np.bincount(y.ravel(), minlength=256).tolist()
    return frames


def solve(hist, device):
    import torch

    # Artistic targets for the 10th/50th/90th percentiles. Open up the sunlit
    # sky and separate the car from the port while protecting night visibility.
    targets = {
        "race-0": [43, 96, 157],
        "tunnel-0": [50, 86, 154],
        "sunny-0": [39, 132, 191],
        "rain-0": [25, 48, 150],
        "rear-0": [28, 62, 177],
        "night-0": [30, 44, 86],
        "sky-0": [105, 135, 178],
        "quay-0": [68, 102, 168],
    }
    percentiles = np.array([0.1, 0.5, 0.9])
    src = torch.tensor(
        np.stack(
            [
                np.searchsorted(np.cumsum(hist[k]), sum(hist[k]) * percentiles)
                for k in targets
            ]
        ),
        device=device,
        dtype=torch.float32,
    )
    goal = torch.tensor(list(targets.values()), device=device, dtype=torch.float32)
    a, p = torch.meshgrid(
        torch.linspace(0.1, 1.6, 151, device=device),
        torch.linspace(0.22, 0.55, 111, device=device),
        indexing="ij",
    )
    x = torch.linspace(0, 1, 256, device=device)
    y = x + a.reshape(-1, 1) * x * (1 - x) * (x - p.reshape(-1, 1)) * x / (x + 0.06)
    lifted = y[:, src.long()] * 255
    loss = ((lifted - goal) ** 2).mean(dim=(1, 2))
    # Require monotonicity and a minimum highlight slope. Avoid crushing the cabin.
    slopes = (y[:, 1:] - y[:, :-1]) * 255
    loss[slopes.min(dim=1).values < 0.25] = float("inf")
    loss[y[:, 20] * 255 < 15] = float("inf")
    i = loss.argmin()
    return {
        "gain": float(a.flatten()[i]),
        "pivot": float(p.flatten()[i]),
        "space": "sRGB",
        "curve": y[i].cpu().tolist(),
        "targets": targets,
        "candidates": y.shape[0],
    }


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--device", choices=("mps", "cuda", "cpu"), default="cpu")
    args = parser.parse_args()
    if args.source.is_dir():
        args.output.write_text(json.dumps(histogram(args.source)))
    else:
        result = solve(json.loads(args.source.read_text()), args.device)
        args.output.write_text(json.dumps(result, indent=2))
        print(result["gain"], result["pivot"], result["candidates"])
