"""Pack baked vehicle silhouettes as metric signed distances for roadway shadows."""

import argparse
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("captures", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    levels = []
    for model in ["devil-z", "blackbird", "reina-r32", "saloon", "wagon", "freight", "akashio-mr", "umitsubame-r"]:
        width = 9.6 if model == "freight" else 6.0
        alpha = (
            np.asarray(Image.open(args.captures / f"{model}.png").convert("L")) / 255
        )
        field = np.zeros_like(alpha)
        for j, i in np.ndindex(8, 32):
            tile = np.s_[j * 64 : (j + 1) * 64, i * 64 : (i + 1) * 64]
            coverage = alpha[tile]
            inside = coverage > 0.5
            if inside.sum() < 30 or inside[[0, -1]].any() or inside[:, [0, -1]].any():
                raise ValueError(f"{model} silhouette {i}/{j} is empty or clipped")
            distance = np.where(
                inside,
                0.5 - distance_transform_edt(inside),
                distance_transform_edt(~inside) - 0.5,
            )
            edge = (coverage > 0.01) & (coverage < 0.99)
            distance[edge] = 0.5 - coverage[edge]
            field[tile] = np.clip(0.5 + distance * width / 64, 0, 1)
        levels.append(field)
    Image.fromarray(np.uint8(255 * np.vstack(levels) + 0.5)).save(args.output)


if __name__ == "__main__":
    main()
