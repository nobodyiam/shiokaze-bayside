"""Cosine-weighted, short-range occlusion at the actual Godot shell vertices."""

import argparse
import json
import struct
from pathlib import Path
from time import perf_counter

import numpy as np
import warp as wp


@wp.kernel
def trace(
    mesh: wp.uint64,
    points: wp.array(dtype=wp.vec3),
    normals: wp.array(dtype=wp.vec3),
    count: int,
    output: wp.array(dtype=float),
):
    i = wp.tid()
    n = wp.normalize(normals[i])
    pos = points[i] + n * 0.0014
    ref = wp.vec3(0.0, 0.0, 1.0)
    if wp.abs(n[2]) > 0.9:
        ref = wp.vec3(0.0, 1.0, 0.0)
    u = wp.normalize(wp.cross(n, ref))
    v = wp.cross(n, u)
    dark = float(0.0)  # noqa: UP018 - Warp needs a dynamic accumulator.
    for j in range(count):
        radius2 = (float(j) + 0.5) / float(count)
        theta = float(j) * 2.39996323
        d = wp.sqrt(1.0 - radius2) * n + wp.sqrt(radius2) * (
            wp.cos(theta) * u + wp.sin(theta) * v
        )
        hit = wp.mesh_query_ray(mesh, pos, d, 0.22)
        if hit.result:
            # Drop off with distance. A narrow seam should cast a tighter
            # contact shadow than two large panels 20 cm apart.
            dark += (1.0 - hit.t / 0.22) * (1.0 - hit.t / 0.22)
    output[i] = 1.0 - dark / float(count)


def read_shell(path):
    vertices, normals, triangles = [], [], []
    base = 0
    with path.open("rb") as f:
        for _ in range(struct.unpack("<I", f.read(4))[0]):
            n, m, opaque = struct.unpack("<III", f.read(12))
            vertices.append(np.fromfile(f, "<f4", n * 3).reshape(n, 3))
            normals.append(np.fromfile(f, "<f4", n * 3).reshape(n, 3))
            idx = np.fromfile(f, "<i4", m)
            if opaque:
                triangles.append(idx + base)
            base += n
    return tuple(map(np.concatenate, (vertices, normals, triangles)))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("--device", choices=["cpu", "cuda"], required=True)
    parser.add_argument("--samples", type=int, default=128)
    args = parser.parse_args()
    args.out.mkdir(exist_ok=True, parents=True)
    start = perf_counter()
    wp.init()
    device = wp.get_device(args.device)
    log = []
    with wp.ScopedDevice(device):
        for path in sorted(args.source.glob("body-*.bin")):
            t0 = perf_counter()
            pos, normals, indices = read_shell(path)
            points = wp.array(pos, dtype=wp.vec3)
            normal = wp.array(normals, dtype=wp.vec3)
            mesh = wp.Mesh(points=points, indices=wp.array(indices, dtype=wp.int32))
            result = wp.zeros(len(pos), dtype=float)
            inputs = [mesh.id, points, normal, args.samples, result]
            wp.launch(trace, dim=1, inputs=inputs)
            wp.synchronize()
            t1 = perf_counter()
            wp.launch(trace, dim=len(pos), inputs=inputs)
            wp.synchronize()
            t2 = perf_counter()
            ao = result.numpy()
            assert (
                np.isfinite(ao).all()
                and ao.min() >= 0
                and ao.max() <= 1
                and ao.std() > 0.03
            )
            np.rint(ao * 255).astype("u1").tofile(args.out / (path.stem + ".ao"))
            record = {
                "model": path.stem,
                "vertices": len(pos),
                "triangles": len(indices) // 3,
                "mean": float(ao.mean()),
                "setup": t1 - t0,
                "trace": t2 - t1,
            }
            log.append(record)
            print(record, flush=True)
    if len(log) != 5:
        raise ValueError("Expected the five harbor shells")
    (args.out / "coachwork.json").write_text(
        json.dumps(
            {
                "device": str(device),
                "samples": args.samples,
                "total": perf_counter() - start,
                "models": log,
            },
            indent=2,
        )
    )


if __name__ == "__main__":
    main()
