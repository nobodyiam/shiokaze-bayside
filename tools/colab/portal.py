"""Reuse the dock probes, Sobol sequence and wall intersections. Integrate rays on CUDA."""

import argparse
import json
import sys
import time
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "harbor"))
import portal_light as ref

# One CUDA block per output texel. The first field is incident light through
# the opening. The other passes gather reflected light in the local section.
KERNEL = r"""
extern "C" __global__ void gather(const float* lookup, const float* field,
  const float* stations, const float* outgoing, float* dst, int nr, int bounce,
  int width, int edge, float limit) {
  int row = blockIdx.y, col = blockIdx.x, lane = threadIdx.x;
  int count = bounce ? nr/4 : nr;
  float s = stations[col];
  float c[3] = {0,0,0};
  for(int k=lane;k<count;k+=blockDim.x) {
    const float* q = lookup + (row*nr+k)*5;
    float h = s + q[0];
    if(!bounce && h<0) {
      float u = fminf(1, fmaxf(0,(q[1]-s*q[3]+4.5f)/9.f));
      float v = fminf(1, fmaxf(0,(q[2]-s*q[4]-1.f)/3.75f));
      const float* a = field + ((row/edge)*nr+k)*12;
      for(int j=0;j<3;j++)
        c[j] += (1-u)*((1-v)*a[j]+v*a[j+3]) + u*((1-v)*a[j+6]+v*a[j+9]);
    } else if(bounce && h>=0 && h<limit) {
      float x = fminf(width-1.00002f,sqrtf(h/limit)*(width-1));
      int y = int(q[1]), i = int(x);
      float fy = q[2], fx = x-i;
      const float* a = outgoing + (y*width+i)*3;
      for(int j=0;j<3;j++)
        c[j] += (1-fy)*((1-fx)*a[j]+fx*a[j+3]) + fy*((1-fx)*a[j+3*width]+fx*a[j+3*width+3]);
    }
  }
  __shared__ float part[3][128];
  for(int j=0;j<3;j++) part[j][lane]=c[j];
  __syncthreads();
  for(int stride=64;stride>0;stride>>=1) {
    if(lane<stride) for(int j=0;j<3;j++) part[j][lane]+=part[j][lane+stride];
    __syncthreads();
  }
  if(lane==0) for(int j=0;j<3;j++) dst[(row*width+col)*3+j]=part[j][0]/count;
}
"""


def integrate(cp, kernel, info, end, probes, beam, energy, power, bounces):
    corners = np.asarray(info["section"])
    edges = np.roll(corners, -1, axis=0) - corners
    normals = edges[:, [1, 0]] * [1, -1]
    normals /= np.linalg.norm(normals, axis=1)[:, None]
    right, inward = np.asarray(info["portals"][end])
    hemi = ref.hemisphere(power)
    n, strips, width = len(hemi), ref.EDGE_SAMPLES, ref.DEPTH_SAMPLES
    rows = len(edges) * strips
    lookup = np.empty((rows, n, 5), np.float32)
    hits = np.zeros_like(lookup)
    fields = []
    pos = np.empty((rows, 2))
    for face, normal in enumerate(normals):
        rays = hemi.copy()
        tangent = edges[face] / np.linalg.norm(edges[face])
        rays[:, :2] = hemi[:, 0:1] * tangent + hemi[:, 1:2] * normal
        radiance = ref.incident(probes, np.asarray(info["faces"]), right, inward, rays)
        fields.append(radiance.transpose(1, 0, 2))
        for sample in range(strips):
            row = face * strips + sample
            p = corners[face] + edges[face] * ((sample + 0.5) / strips)
            pos[row] = p
            hit, frac, dz = ref.wall_hits(
                p + normal * 1e-5, rays, corners, normals, edges
            )
            lookup[row, :, 0] = hits[row, :, 0] = dz
            lookup[row, :, 1:3] = p
            lookup[row, :, 3:] = rays[:, :2] / rays[:, 2:]
            strip = np.clip(frac * strips - 0.5, 0, strips - 1.00001)
            hits[row, :, 1] = hit * strips + strip.astype(int)
            hits[row, :, 2] = strip % 1
    albedo = np.where(
        pos[:, 1:2] < 3.54,
        ref.linear(np.array([0.61, 0.59, 0.53])),
        ref.linear(np.array([0.36, 0.36, 0.34])),
    )
    albedo[-strips:] = ref.linear(np.array([0.19, 0.20, 0.21]))
    albedo = cp.asarray(albedo[:, None, :], dtype=cp.float32)
    field = cp.asarray(np.ascontiguousarray(fields, dtype=np.float32))
    depth = cp.asarray(ref.STATIONS, dtype=cp.float32)
    table, paths = cp.asarray(lookup), cp.asarray(hits)
    total = cp.zeros((rows, width, 3), cp.float32)
    previous = cp.zeros_like(total)
    cp.cuda.Stream.null.synchronize()
    start = time.perf_counter()
    for step in range(1 + bounces):
        light = cp.empty_like(total)
        kernel(
            (width, rows),
            (128,),
            (
                paths if step else table,
                field,
                depth,
                previous * albedo,
                light,
                np.int32(n),
                np.int32(step),
                np.int32(width),
                np.int32(strips),
                np.float32(ref.DEPTH_LIMIT),
            ),
        )
        total += light
        previous = (
            light
            if step
            else light + cp.asarray(beam[..., None] * energy, dtype=cp.float32)
        )
    cp.cuda.Stream.null.synchronize()
    return total.get(), time.perf_counter() - start


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("out", type=Path)
    parser.add_argument("--power", type=int, default=12)
    parser.add_argument("--bounces", type=int, default=2)
    args = parser.parse_args()
    args.out.mkdir(exist_ok=True, parents=True)
    import cupy as cp

    start = time.perf_counter()
    kernel = cp.RawKernel(KERNEL, "gather")
    kernel.compile()
    info = json.loads((args.source / "portal.json").read_text())
    seconds = 0.0
    for night, phase in enumerate(("dusk", "moon")):
        fields, direct = [], []
        for end in range(2):
            beam, energy = ref.direct_beam(args.source, info, end, night)
            probes = ref.load_radiance(args.source, end, night)
            light, duration = integrate(
                cp, kernel, info, end, probes, beam, energy, args.power, args.bounces
            )
            seconds += duration
            fields.append(light)
            direct.append(beam)
            print(phase, end, "solve", duration, "peak", light.max(), flush=True)
        rgba = np.dstack(
            (np.sqrt(np.maximum(np.concatenate(fields), 0)), np.concatenate(direct))
        )
        assert np.isfinite(rgba).all() and 0.01 < rgba.max() <= 1
        Image.fromarray(np.uint8(255 * rgba + 0.5)).save(
            args.out / f"portal-{phase}.png"
        )
    (args.out / "portal.json").write_text(
        json.dumps(
            {
                "rays": 2**args.power,
                "bounces": args.bounces,
                "solver": seconds,
                "total": time.perf_counter() - start,
            },
            indent=2,
        )
    )


if __name__ == "__main__":
    main()
