"""Compile the game's own cloud integral for CPU or CUDA. Keep all three data channels."""

import argparse
import json
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path

import numpy as np
from PIL import Image

HARBOR = Path(__file__).resolve().parents[1] / "harbor"
sys.path.insert(0, str(HARBOR))
from cloud_light import beam


# Reuse the original density, camera, coverage and rain functions. With refinement
# each original step is split in two and extinction is scaled by the path length.
def source(hq, cuda):
    code = (HARBOR / "clouds.cpp").read_text()
    if hq:
        code = code.replace("z+=14", "z+=7").replace("-0.39f*rho", "-0.195f*rho")
        code = code.replace("6*lattice[0]", "3*lattice[0]")
        code = code.replace(
            "depth += step*density(p+light*(distance+0.5f*step), i<2 ? 4 : 3);",
            """for(int j=0;j<3;j++)
            depth += step/3.f*density(p+light*(distance+(j+0.5f)*step/3.f),i<3?6:4);""",
        )
        code = (
            code.replace(
                "return 0.58f*",
                """// Estimate a broad skylight lobe, including the sides of each billow.
    float side = 0.f;
    for(int j=0;j<6;j++) {
        float a = j*pi/3.f;
        V ray = {std::cos(a),0.9f,std::sin(a)};
        float tau = density(p+ray*95.f,5) + 0.75f*density(p+ray*263.f,4);
        side += std::exp(-2.2f*tau)/6.f;
    }
    return 0.56f*""",
            )
            .replace("0.25f*std::exp(-0.0028f*depth)", "0.18f*std::exp(-0.0028f*depth)")
            .replace(
                "0.17f*std::exp(-2.4f*sky)", "0.12f*std::exp(-2.4f*sky)+0.14f*side"
            )
        )
    if not cuda:
        return code
    # NVRTC does not have the host C++ headers. Use device single-precision math.
    code = code[code.index("constexpr int width") : code.index("} // namespace")]
    code = code.replace("float lattice[64]", 'extern "C" __device__ float lattice[64]')
    code = code.replace("constexpr V light", "__device__ const V light")
    code = code.replace("    V operator", "    __device__ V operator")
    code = re.sub(
        r"^(float|void) (\w+)\(", r"__device__ \1 \2(", code, flags=re.MULTILINE
    )
    code = code.replace("std::clamp(t,0.f,1.f)", "fminf(1.f,fmaxf(0.f,t))").replace(
        "std::max", "fmaxf"
    )
    code = re.sub(r"std::(exp|floor|round|sqrt|sin|cos|atan2)\(", r"\1f(", code)
    return (
        "typedef unsigned char uint8_t;\n"
        + code
        + """
extern "C" __global__ void sky(unsigned char* dst) {
    int i = blockDim.x * blockIdx.x + threadIdx.x;
    if(i < width*height) integrate(i%width,i/width,dst+3*i);
}
extern "C" __global__ void init_seed() {
    unsigned s=3107;
    for (int i=0;i<64*64*64;i++) {
        s ^= s<<13; s ^= s>>17; s ^= s<<5;
        lattice[i>>12][(i>>6)&63][i&63] = float(s>>8)/8388608.f-1.f;
    }
}
"""
    )


def render(cuda, hq, repeat):
    t0 = time.perf_counter()
    code = source(hq, cuda)
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        if cuda:
            import cupy as cp

            module = cp.RawModule(code=code, options=("--std=c++17",))
            kernel = module.get_function("sky")
            module.get_function("init_seed")((1,), (1,), ())
            pixels = cp.empty((640, 6144, 3), dtype=cp.uint8)
            cp.cuda.Stream.null.synchronize()
        else:
            subprocess.run(
                [
                    "c++",
                    "-O3",
                    "-std=c++17",
                    "-pthread",
                    "-x",
                    "c++",
                    "-",
                    "-o",
                    str(folder / "sky"),
                ],
                input=code,
                text=True,
                check=True,
            )
        setup = time.perf_counter() - t0
        times = []
        for _ in range(repeat):
            start = time.perf_counter()
            if cuda:
                kernel((15360,), (256,), (pixels,))
                data = pixels.get()
            else:
                raw = subprocess.check_output([str(folder / "sky")])
                data = np.frombuffer(raw.split(b"\n", 3)[3], np.uint8).reshape(
                    640, 6144, 3
                )
            times.append(time.perf_counter() - start)
    return data, {"setup": setup, "compute": times}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path)
    parser.add_argument("--cuda", action="store_true")
    parser.add_argument("--hq", action="store_true")
    parser.add_argument("--repeat", type=int, default=1)
    args = parser.parse_args()
    args.out.mkdir(exist_ok=True, parents=True)
    data, log = render(args.cuda, args.hq, args.repeat)
    start = time.perf_counter()
    assert data[..., 0].std() > 20 and data[..., 1].max() > 30
    Image.fromarray(data).save(args.out / "squall.png", compress_level=2)
    day, night = beam(data[:, :, 0], 23.5, 5.8), beam(data[:, :, 0], 25.0, 13.8)
    Image.merge("RGB", (day, night, Image.new("L", day.size))).save(
        args.out / "cloud-transmission.png"
    )
    log["encode_and_transmission"] = time.perf_counter() - start
    print(log)
    (args.out / "offshore.json").write_text(json.dumps(log, indent=2))


if __name__ == "__main__":
    main()
