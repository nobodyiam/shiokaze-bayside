"""Pass a fixed-route capture through the viewport transfer and encode it with FFmpeg."""

import argparse
import subprocess
from pathlib import Path

from display import display_lut, encode
from PIL import Image


def movie(frames, output):
    linear = (frames / "0000.rgba16f").exists()
    suffix = "rgba16f" if linear else "png"
    files = [frames / f"{n:04}.{suffix}" for n in range(480)]
    for path in files:
        if not path.is_file():
            raise FileNotFoundError(path)
    lut = display_lut()
    cmd = [
        "ffmpeg",
        "-v",
        "error",
        "-n",
        "-f",
        "rawvideo",
        "-pixel_format",
        "rgb24",
        "-video_size",
        "1600x900",
        "-framerate",
        "30",
        "-i",
        "pipe:0",
        "-vf",
        "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p",
        "-colorspace",
        "bt709",
        "-color_primaries",
        "bt709",
        "-color_trc",
        "bt709",
        "-c:v",
        "libx264",
        "-threads",
        "4",
        "-preset",
        "fast",
        "-crf",
        "14",
        "-movflags",
        "+faststart",
        str(output),
    ]
    with subprocess.Popen(cmd, stdin=subprocess.PIPE) as encoder:
        for src in files:
            frame = encode(src, lut) if linear else Image.open(src).convert("RGB")
            if frame.size != (1600, 900):
                raise ValueError(f"Incorrect dimensions at {src}")
            encoder.stdin.write(frame.tobytes())
    if encoder.returncode:
        raise subprocess.CalledProcessError(encoder.returncode, cmd)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("frames", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    movie(args.frames, args.output)
