"""Bake diffuse light entering the tunnel against its actual polygonal section.

First run tools/bake_port_reflections.gd with <directory> --portal-light.
Then run this file with that directory and the destination asset directory.
Dependencies: NumPy, SciPy and Pillow. No baking takes place in the game.
"""

import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.stats import qmc

DEPTH_SAMPLES = 112
EDGE_SAMPLES = 16
DEPTH_LIMIT = 96.0
STATIONS = DEPTH_LIMIT * np.linspace(0, 1, DEPTH_SAMPLES) ** 2


def linear(rgb):
    return np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)


def load_radiance(folder, end, night):
    """Four spatial samples, each with a bracket for bright sky and lamps."""
    probes = []
    for ix, iy in np.ndindex(2, 2):
        faces = []
        for face in range(6):
            name = f"{night}-{end}-{ix}-{iy}-{face}"
            normal, short = [
                np.asarray(
                    Image.open(folder / f"{name}-{stop}.png").convert("RGB"),
                    dtype=np.float32,
                )
                / 255
                for stop in (0, -4)
            ]
            blend = np.clip((normal - 0.85) / 0.11, 0, 1)
            faces.append(linear(normal) * (1 - blend) + linear(short) * 16 * blend)
        probes.append(faces)
    return np.asarray(probes)


def incident(probes, axes, right, inward, rays):
    world = rays[:, 0:1] * right + rays[:, 2:3] * inward
    world[:, 1] += rays[:, 1]
    major = np.argmax(abs(world), axis=1)
    face = 2 * major + (world[np.arange(len(world)), major] < 0)
    local = np.einsum("rij,rj->ri", axes[face], world)
    uv = 0.5 + 0.5 * local[:, :2] * [1, -1] / abs(local[:, 2:3])
    size = probes.shape[-2]
    xy = np.clip(uv * size - 0.5, 0, size - 1.00001)
    x, y = xy.astype(int).T
    dx, dy = (xy - np.column_stack((x, y))).T

    def row(j):
        return (
            probes[:, face, j, x] * (1 - dx[:, None])
            + probes[:, face, j, x + 1] * dx[:, None]
        )

    return (row(y) * (1 - dy[:, None]) + row(y + 1) * dy[:, None]).astype(np.float32)


def hemisphere(count):
    # Cosine-weighted solid angle makes the mean incident radiance equal E/pi.
    samples = qmc.Sobol(2, scramble=True, seed=613).random_base2(count)
    radius = np.sqrt(samples[:, 0])
    theta = 2 * np.pi * samples[:, 1]
    return np.column_stack(
        (radius * np.cos(theta), np.sqrt(1 - radius**2), radius * np.sin(theta))
    )


def wall_hits(point, rays, corners, normals, edges):
    # The extruded polygon is convex. The earliest outward crossing is
    # precisely the next opaque surface before the path reaches a mouth.
    denom = rays[:, :2] @ normals.T
    distances = np.full_like(denom, np.inf)
    np.divide(
        np.sum((corners - point) * normals, axis=1),
        denom,
        out=distances,
        where=denom < -1e-8,
    )
    face = np.argmin(distances, axis=1)
    step = distances[np.arange(len(rays)), face]
    pos = point + step[:, None] * rays[:, :2]
    t = np.sum((pos - corners[face]) * edges[face], axis=1) / np.sum(
        edges[face] ** 2, axis=1
    )
    return face, t, step * rays[:, 2]


def bilinear_indices(face, t, depth):
    # Never filter across a crease between two different wall normals.
    strip = np.clip(t * EDGE_SAMPLES - 0.5, 0, EDGE_SAMPLES - 1.00001)
    row = face * EDGE_SAMPLES + strip.astype(int)
    col = np.sqrt(np.clip(depth / DEPTH_LIMIT, 0, 1)) * (DEPTH_SAMPLES - 1)
    col = np.minimum(col, DEPTH_SAMPLES - 1.00001)
    return row, col.astype(int), strip % 1, col % 1


def direct_beam(folder, meta, end, night):
    """Sun or moon projected through the reveal and shadowed by the actual scene."""
    corners = np.asarray(meta["section"])
    edges = np.roll(corners, -1, axis=0) - corners
    normals = edges[:, [1, 0]] * [1, -1]
    normals /= np.linalg.norm(normals, axis=1)[:, None]
    right, inward = np.asarray(meta["portals"][end])
    camera = meta["shadows"][end][night]
    axis = np.array([camera[k] for k in ("x", "y", "z")])
    sun = np.array([axis[2] @ right, axis[2, 1], axis[2] @ inward])
    shape = (len(edges) * EDGE_SAMPLES, len(STATIONS))
    if sun[2] >= 0:
        return np.zeros(shape), np.array(camera["energy"])
    packed = (
        np.asarray(Image.open(folder / f"shadow-{night}-{end}.png").convert("RGB"))
        / 255.0
    )
    if np.ptp(packed) < 0.05:
        raise ValueError("Empty orthographic shadow map")
    digit = np.rint(np.clip((packed - 0.18) / 0.70, 0, 1) * 15)
    word = digit @ [256.0, 16.0, 1.0]
    metres = camera["far"] - (word * 16 + 7.5) / 65535 * (
        camera["far"] - camera["near"]
    )
    # Integrate the angular diameter of the disk at a blocker. The solid
    # interior walls have already clipped the ray analytically at the opening.
    offset = qmc.Sobol(2, scramble=True, seed=59).random_base2(4)
    disk = np.stack(
        (np.cos(offset[:, 0] * 2 * np.pi), np.sin(offset[:, 0] * 2 * np.pi)), axis=1
    ) * np.sqrt(offset[:, 1:])
    flux = np.zeros(shape)
    for face, normal in enumerate(normals):
        incidence = normal @ sun[:2]
        if incidence <= 0:
            continue
        for row in range(EDGE_SAMPLES):
            p = corners[face] + edges[face] * ((row + 0.5) / EDGE_SAMPLES)
            aperture = p - STATIONS[:, None] * sun[:2] / sun[2]
            distance = np.sum((aperture[:, None, :] - corners) * normals, axis=2).min(
                axis=1
            )
            world = aperture[:, 0:1] * right + np.outer(aperture[:, 1], [0.0, 1.0, 0.0])
            local = (world - np.array(camera["origin"])) @ axis.T
            uv = 0.5 + local[:, :2] * [1, -1] / camera["width"]
            scale = metres.shape[0] / camera["width"]
            pixel = uv * metres.shape[0] - 0.5
            cx, cy = np.clip(np.rint(pixel), 0, metres.shape[0] - 1).astype(int).T
            blocker_distance = np.maximum(0, -local[:, 2] - metres[cy, cx])
            radius = np.maximum(0.60, scale * 0.0046 * blocker_distance)
            visible = np.zeros(len(STATIONS))
            for jitter in disk:
                px, py = (
                    np.clip(
                        np.rint(pixel + jitter * radius[:, None]),
                        0,
                        metres.shape[0] - 1,
                    )
                    .astype(int)
                    .T
                )
                visible += metres[py, px] + 0.19 >= -local[:, 2]
            penumbra = np.maximum(0.025, 0.0046 * STATIONS / abs(sun[2]))
            opening = np.clip(0.5 + distance / (2 * penumbra), 0, 1)
            flux[face * EDGE_SAMPLES + row] = incidence * opening * visible / len(disk)
    return flux, np.array(camera["energy"])


def bake(info, end, probes, beam, energy, ray_power):
    corners = np.asarray(info["section"])
    edges = np.roll(corners, -1, axis=0) - corners
    normals = edges[:, [1, 0]] * [1, -1]
    normals /= np.linalg.norm(normals, axis=1)[:, None]
    right, inward = np.asarray(info["portals"][end])
    hemisphere_rays = hemisphere(ray_power)
    shape = (len(edges) * EDGE_SAMPLES, DEPTH_SAMPLES, 3)
    direct = np.zeros(shape, np.float32)
    transfers = []
    # Diffuse reflectance in linear light for lower tiles, cast vault and asphalt.
    for face, normal in enumerate(normals):
        tangent = edges[face] / np.linalg.norm(edges[face])
        rays = hemisphere_rays.copy()
        rays[:, :2] = (
            hemisphere_rays[:, 0:1] * tangent + hemisphere_rays[:, 1:2] * normal
        )
        field = incident(probes, np.asarray(info["faces"]), right, inward, rays)
        for sample in range(EDGE_SAMPLES):
            row = face * EDGE_SAMPLES + sample
            point = corners[face] + edges[face] * ((sample + 0.5) / EDGE_SAMPLES)
            hit, frac, dz = wall_hits(
                point + normal * 1e-5, rays, corners, normals, edges
            )
            transfers.append((hit, frac, dz))
            for col, s in enumerate(STATIONS):
                visible = dz < -s
                if not np.any(visible):
                    continue
                crossing = point - s * rays[visible, :2] / rays[visible, 2:3]
                x, y = np.clip((crossing - [-4.5, 1.0]) / [9.0, 3.75], 0, 1).T
                weight = np.array([(1 - x) * (1 - y), (1 - x) * y, x * (1 - y), x * y])
                direct[row, col] = np.einsum(
                    "pr,prc->c", weight, field[:, visible]
                ) / len(rays)
    # Gather two diffuse bounces from the first incident field. Sampling
    # the previous field also keeps the small, distant exit free of speckle.
    pos = (
        corners[:, None]
        + edges[:, None] * (np.arange(EDGE_SAMPLES)[None, :, None] + 0.5) / EDGE_SAMPLES
    ).reshape(-1, 2)
    albedo = np.where(
        pos[:, 1:2] < 3.54,
        linear(np.array([0.61, 0.59, 0.53])),
        linear(np.array([0.36, 0.36, 0.34])),
    )
    albedo[-EDGE_SAMPLES:] = linear(np.array([0.19, 0.20, 0.21]))
    total = direct.copy()
    previous = direct + beam[..., None] * energy
    for _ in range(2):
        outgoing = previous * albedo[:, None, :]
        bounce = np.zeros_like(direct)
        for row, (hit, frac, dz) in enumerate(transfers):
            # The first quarter of the Sobol sequence suffices for diffuse interreflection.
            count = len(dz) // 4
            h = STATIONS[:, None] + dz[None, :count]
            v, u, fy, fx = bilinear_indices(hit[:count], frac[:count], h)
            lo = (
                outgoing[v, u] * (1 - fx[..., None])
                + outgoing[v, u + 1] * fx[..., None]
            )
            hi = (
                outgoing[v + 1, u] * (1 - fx[..., None])
                + outgoing[v + 1, u + 1] * fx[..., None]
            )
            flux = lo * (1 - fy[:, None]) + hi * fy[:, None]
            bounce[row] = np.mean(
                flux * ((h >= 0) & (h < DEPTH_LIMIT))[..., None], axis=1
            )
        total += bounce
        previous = bounce
    return total


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("probes", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    info = json.loads((args.probes / "portal.json").read_text())
    for night, phase in enumerate(("dusk", "moon")):
        fields = []
        solar = []
        for end in range(2):
            beam, energy = direct_beam(args.probes, info, end, night)
            solar.append(beam)
            probes = load_radiance(args.probes, end, night)
            fields.append(bake(info, end, probes, beam, energy, 12))
            print(
                phase,
                end,
                "lit surface samples",
                np.count_nonzero(beam > 0.01),
                "peak",
                beam.max(),
                flush=True,
            )
        # Square-root encoding retains the dark end of the bore. The top and
        # bottom strips use the same increasing distance from their own mouth.
        encoded = np.sqrt(np.maximum(np.concatenate(fields), 0))
        if encoded.max() > 1.0:
            raise ValueError(
                f"{phase} light exceeds the texture range ({encoded.max()})"
            )
        path = args.destination / f"portal-{phase}.png"
        rgba = np.dstack((encoded, np.concatenate(solar)))
        Image.fromarray(np.uint8(255 * rgba + 0.5)).save(path)
        print(
            path,
            "peak incident radiance",
            round(max(field.max() for field in fields).item(), 4),
        )


if __name__ == "__main__":
    main()
