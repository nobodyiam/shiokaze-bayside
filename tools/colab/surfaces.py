"""Rebake the eight speed-dependent road maps and the portal's scanned concrete."""

import argparse
import json
import time
from pathlib import Path

import numpy as np
import torch
import torch.nn.functional as F
from PIL import Image
from reflect import linear, save, srgb, sync

TRAVEL = (0, 4, 12, 32, 64, 128, 192, 256)


def lowpass(image, radius):
    image = image.permute(2, 0, 1)[None]
    pad = F.pad(image, (radius,) * 4, mode="circular")
    return F.avg_pool2d(pad, 2 * radius + 1, stride=1)[0].permute(1, 2, 0)


def relief(normal, factor):
    slope = normal[:, :, :2] * 2 - 1
    z = torch.sqrt((1 - slope.square().sum(dim=2, keepdim=True)).clamp_min(0.01))
    slope = slope / z
    return slope * factor


def normalize(slope):
    return F.normalize(torch.cat((slope, torch.ones_like(slope[:, :, :1])), 2), dim=2)


def road(inputs, hq):
    rgb = linear(inputs["asphalt-color"])
    luma = (rgb * rgb.new_tensor([0.26, 0.55, 0.19])).sum(dim=2, keepdim=True)
    slope = relief(inputs["asphalt-normal"], 1.32 if hq else 1.0)
    rough = 0.48 + 0.36 * inputs["asphalt-rough"][:, :, 1:2]
    if hq:
        # Keep the original spatial average. Keep gloss and micro-relief
        # coupled to aggregate size, including after integrating the shutter.
        contrast = luma - lowpass(luma, 5)
        luma = (luma + 0.68 * contrast).clamp(0, 1)
        rough = (rough - 0.035 - 0.20 * contrast).clamp(0.48, 0.84)
        # The shader reads an 8-bit, four-channel stationary scan. Integrate
        # exactly those quantized texels at higher speeds, including the
        # non-linear decoding of the surface slopes and the GGX fourth moment.
        xy = normalize(slope)[:, :, :2] * 0.5 + 0.5
        stationary = torch.cat((srgb(luma), xy, (rough - 0.48) / 0.36), dim=2)
        packed = (stationary * 255).round().clamp(0, 255) / 255
        luma = linear(packed[:, :, :1])
        slope = relief(packed[:, :, 1:3], 1.0)
        rough = 0.48 + 0.36 * packed[:, :, 3:4]
    square = slope.square().sum(dim=2, keepdim=True)
    data = torch.cat((luma, slope, rough**4, square), dim=2)
    h = data.shape[0]
    prefix = F.pad(data.cumsum(dim=0), (0, 0, 0, 0, 1, 0))

    def integral(at):
        index = torch.floor(at).long()
        wrapped = index % h
        return (
            prefix[wrapped]
            + (index // h)[:, None, None] * prefix[h]
            + (at - index)[:, None, None] * data[wrapped]
        )

    out = {}
    for w in TRAVEL:
        rows = min(h, 2 ** int(np.ceil(np.log2(8 * h / max(1, w)))))
        centre = (
            (torch.arange(rows, device=data.device, dtype=data.dtype) + 0.5) * h / rows
        )
        band = (
            data
            if w == 0
            else (integral(centre + w / 2) - integral(centre - w / 2)) / w
        )
        slopes = band[:, :, 1:3]
        variance = (
            band[:, :, 4:5] - slopes.square().sum(dim=2, keepdim=True)
        ).clamp_min(0)
        normal_xy = normalize(slopes)[:, :, :2]
        finish = (
            (band[:, :, 3:4] + 0.5 * 0.38**2 * variance).clamp_min(0) ** 0.25 - 0.48
        ) / 0.36
        out[f"scan-{w:03d}"] = torch.cat(
            (srgb(band[:, :, :1]), normal_xy * 0.5 + 0.5, finish), dim=2
        )
    return out


def concrete(inputs):
    color = linear(inputs["portal-concrete"])
    slopes = relief(inputs["portal-concrete-normal"], 1.28)
    # Approximate shallow pore occlusion from convergence of the measured
    # surface normals at three radii. Normal maps use the +Y-up convention.
    total = torch.zeros_like(color[:, :, 0])
    for step in (1, 3, 7):
        x, y = slopes[:, :, 0], slopes[:, :, 1]
        convergence = (
            x.roll(step, 1) - x.roll(-step, 1) + y.roll(-step, 0) - y.roll(step, 0)
        )
        total += convergence.clamp(0, 1)
    color = (color + 0.41 * (color - lowpass(color, 4))) * (
        1 - 0.11 * total[:, :, None]
    )
    return {
        "portal-concrete": srgb(color),
        "portal-concrete-normal": normalize(slopes) * 0.5 + 0.5,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("--device", required=True, choices=("mps", "cuda"))
    parser.add_argument("--hq", action="store_true")
    parser.add_argument("--ai", type=Path)
    args = parser.parse_args()
    args.out.mkdir(exist_ok=True, parents=True)
    t0 = time.perf_counter()
    inputs = {}
    for material in [
        "asphalt-color",
        "asphalt-normal",
        "asphalt-rough",
        "portal-concrete",
        "portal-concrete-normal",
    ]:
        path = args.source / (material + ".jpg")
        if args.ai and material == "asphalt-color":
            path = args.ai / "enriched.png"
        image = np.array(Image.open(path).convert("RGB"))
        inputs[material] = torch.from_numpy(image).to(args.device).float() / 255
    sync(args.device)
    setup = time.perf_counter() - t0
    times = []
    for _ in range(3):
        start = time.perf_counter()
        out = road(inputs, args.hq)
        if args.hq:
            out.update(concrete(inputs))
        sync(args.device)
        times.append(time.perf_counter() - start)
    for name, pixels in out.items():
        save(args.out / f"{name}.png", pixels)
    log = {
        "device": args.device,
        "times": times,
        "setup": setup,
        "total": time.perf_counter() - t0,
    }
    print(log)
    (args.out / "surface.json").write_text(json.dumps(log, indent=2))


if __name__ == "__main__":
    main()
