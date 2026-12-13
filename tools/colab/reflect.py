"""Filter the four six-view paint probes and eight waterline slabs in linear light."""

import argparse
import json
import math
import time
from pathlib import Path

import numpy as np
import torch
import torch.nn.functional as F
from PIL import Image


def linear(rgb):
    return torch.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)


def srgb(light):
    return torch.where(
        light <= 0.0031308,
        12.92 * light,
        1.055 * light.clamp_min(0) ** (1 / 2.4) - 0.055,
    )


def save(path, image):
    pixels = (255 * image).round().clamp(0, 255).byte().cpu().numpy()
    Image.fromarray(pixels).save(path, compress_level=2)


def coordinates(axes, n):
    # The six square images are stacked vertically. Clamp the bilinear footprint
    # to the current face before translating it into the combined texture.
    polar = (np.arange(512 * n, dtype=np.float32) + 0.5)[:, None] * (
        math.pi / (512 * n)
    )
    az = ((np.arange(1024 * n, dtype=np.float32) + 0.5) / (1024 * n) - 0.5) * (
        2 * math.pi
    )
    xyz = np.stack(
        np.broadcast_arrays(
            np.sin(az) * np.sin(polar), np.cos(polar), -np.cos(az) * np.sin(polar)
        ),
        axis=2,
    )
    major = np.argmax(abs(xyz), axis=2)
    scale = np.take_along_axis(xyz, major[:, :, None], axis=2)[:, :, 0]
    face = 2 * major + (scale < 0)
    uv = np.empty((*face.shape, 2), np.float32)
    for k in range(2):
        uv[:, :, k] = sum(xyz[:, :, i] * axes[face, k, i] for i in range(3)) / abs(
            scale
        )
    uv = np.clip(uv, -1 + 1 / 512, 1 - 1 / 512)
    uv[:, :, 1] = (2 * face + 1 - uv[:, :, 1]) / 6 - 1
    return uv


def integration():
    y = (np.arange(512, dtype=np.float32) + 0.5)[:, None] * math.pi / 512
    a = ((np.arange(1024, dtype=np.float32) + 0.5) / 1024 - 0.5) * 2 * math.pi
    xyz = np.stack(
        np.broadcast_arrays(np.sin(a) * np.sin(y), np.cos(y), -np.cos(a) * np.sin(y)),
        axis=2,
    )
    weights = np.maximum(
        0, np.stack([xyz[:, :, i] * sign for i in range(3) for sign in (1, -1)])
    ) * np.sin(y)
    return weights / weights.sum(axis=(1, 2), keepdims=True)


def sync(device):
    if device == "mps":
        torch.mps.synchronize()
    else:
        torch.cuda.synchronize()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("--device", required=True, choices=("mps", "cuda"))
    parser.add_argument("--side", type=int, default=4)
    args = parser.parse_args()
    args.out.mkdir(exist_ok=True, parents=True)
    start = time.perf_counter()
    dev, n = args.device, args.side
    axes = np.array(
        json.loads((args.source / "portal/portal.json").read_text())["faces"],
        dtype=np.float32,
    )
    grid = torch.from_numpy(coordinates(axes, n)).to(dev)[None]
    weights = torch.from_numpy(integration()).to(dev).reshape(6, -1)
    sync(dev)
    setup = time.perf_counter() - start
    paint, water = [], []
    probes = {}
    for mode in ("dusk", "moon", "sunny"):
        for pos in ("bridge", "approach", "exit", "berth"):
            name = f"{pos}-{mode}"
            faces = [
                np.array(Image.open(args.source / f"raw/{name}-{i}.png").convert("RGB"))
                for i in range(6)
            ]
            assert all(f.shape == (512, 512, 3) for f in faces)
            tex = torch.from_numpy(np.vstack(faces)).to(dev).float() / 255
            sync(dev)
            t = time.perf_counter()
            pano = F.grid_sample(
                linear(tex).permute(2, 0, 1)[None],
                grid,
                mode="bilinear",
                padding_mode="border",
                align_corners=False,
            )
            mean = F.avg_pool2d(pano, n)[0].permute(1, 2, 0)
            irradiance = weights @ mean.reshape(-1, 3)
            out = srgb(mean)
            sync(dev)
            paint.append(time.perf_counter() - t)
            probes[name] = irradiance.cpu().tolist()
            if mode != "sunny":
                save(args.out / f"{name}.png", out)
        # Clear skies contribute to diffuse fill. The clear-coat shader
        # reconstructs its sky live and does not need a third atlas.
        if mode == "sunny":
            continue
        tex = (
            torch.from_numpy(
                np.array(Image.open(args.source / f"raw/waterline-{mode}.png"))
            )
            .to(dev)
            .float()
            / 255
        )
        assert list(tex.shape) == [4096, 2048, 4]
        sync(dev)
        t = time.perf_counter()
        alpha = tex[:, :, 3:]
        source = torch.cat((linear(tex[:, :, :3]) * alpha, alpha), dim=2)
        mean = F.avg_pool2d(source.permute(2, 0, 1)[None], 2)[0].permute(1, 2, 0)
        rgb = srgb(mean[:, :, :3] / mean[:, :, 3:].clamp_min(1e-6))
        # Fill zero-coverage texels with nearby visible colour for mip filtering.
        filled = F.avg_pool2d(mean.permute(2, 0, 1)[None], 3, stride=1, padding=1)[
            0
        ].permute(1, 2, 0)
        edge = srgb(filled[:, :, :3] / filled[:, :, 3:].clamp_min(1e-6))
        ready = torch.cat(
            (torch.where(mean[:, :, 3:] > 0, rgb, edge), mean[:, :, 3:]), dim=2
        )
        sync(dev)
        water.append(time.perf_counter() - t)
        save(args.out / f"waterline-{mode}.png", ready)
    log = {
        "device": dev,
        "setup": setup,
        "spp": n * n,
        "paint": paint,
        "water": water,
        "total": time.perf_counter() - start,
    }
    print(log)
    (args.out / "reflect.json").write_text(json.dumps(log, indent=2))
    (args.out / "bounce.json").write_text(json.dumps(probes, indent=2))


if __name__ == "__main__":
    main()
