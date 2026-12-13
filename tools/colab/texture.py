"""A/B a learned albedo upscale against a held-out scan and a bicubic control.

Weights from https://github.com/xinntao/Real-ESRGAN/releases/tag/v0.2.5.0
No learning or inference on normals, motion, roughness or collision data.
"""

import argparse
import hashlib
import json
import time
from pathlib import Path

import numpy as np
import torch
from PIL import Image
from torch import nn

WEIGHTS = "8dc7edb9ac80ccdc30c3a5dca6616509367f05fbc184ad95b731f05bece96292"


def network(path, device):
    if hashlib.sha256(path.read_bytes()).hexdigest() != WEIGHTS:
        raise ValueError("Expected realesr-general-x4v3.pth")
    params = torch.load(path, weights_only=True, map_location="cpu")["params"]
    layers = []
    for i in range(34):
        conv = nn.Conv2d(3 if i == 0 else 64, 48 if i == 33 else 64, 3, padding=1)
        layers.append(conv)
        if i != 33:
            layers.append(nn.PReLU(num_parameters=64))
    model = nn.Sequential(*layers)
    model.load_state_dict({k.removeprefix("body."): v for k, v in params.items()})
    return model.eval().to(device)


@torch.inference_mode()
def apply(image, model, device):
    # The scan tiles in both directions. Wrap the entire 34-layer receptive
    # field and remove the halo after the 4x reconstruction.
    padding = 34
    pixels = np.pad(
        np.array(image, dtype=np.float32) / 255,
        ((padding, padding), (padding, padding), (0, 0)),
        mode="wrap",
    )
    source = torch.from_numpy(pixels).permute(2, 0, 1).unsqueeze(0).to(device)
    residual = nn.functional.pixel_shuffle(model(source), 4)
    enlarged = residual + nn.functional.interpolate(
        source, scale_factor=4, mode="nearest"
    )
    pad = padding * 4
    rgb = enlarged[0, :, pad:-pad, pad:-pad].permute(1, 2, 0).clamp(0, 1)
    return Image.fromarray((rgb * 255).round().to(torch.uint8).cpu().numpy())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("model", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("--device", required=True, choices=("mps", "cuda"))
    args = parser.parse_args()
    args.out.mkdir(exist_ok=True, parents=True)
    t0 = time.perf_counter()
    model = network(args.model, args.device)
    original = Image.open(args.source).convert("RGB")
    down = original.resize((256, 256), Image.Resampling.BOX)
    bicubic = down.resize(original.size, Image.Resampling.BICUBIC)
    small = apply(down, model, args.device)
    setup = time.perf_counter() - t0

    def psnr(predicted):
        err = np.mean(
            (np.array(predicted, dtype=float) - np.array(original, dtype=float)) ** 2
        )
        return float(10 * np.log10(255**2 / err))

    times = []
    for _ in range(3):
        start = time.perf_counter()
        high = apply(original, model, args.device)
        times.append(time.perf_counter() - start)
    # Native resolution output for all eight shutter-distance maps.
    high.resize(original.size, Image.Resampling.LANCZOS).save(args.out / "enriched.png")
    high.crop((0, 0, 1024, 1024)).save(args.out / "detail.png")
    small.save(args.out / "holdout.png")
    log = {
        "device": args.device,
        "times": times,
        "setup": setup,
        "bicubic_db": psnr(bicubic),
        "model_db": psnr(small),
    }
    print(log)
    (args.out / "inference.json").write_text(json.dumps(log, indent=2))


if __name__ == "__main__":
    main()
