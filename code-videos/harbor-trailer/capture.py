"""Record native 1080p takes on macOS with the game's Godot project and FFmpeg."""
import argparse
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
OUT = HERE / "project/public/takes"
FRAMES = {"tunnel": 81, "bend": 81, "bridge": 162, "cockpit": 222, "exit": 192, "night": 74}
DISPLAY = {
    "viewport_width": 1920, "viewport_height": 1080,
    "window_width_override": 1920, "window_height_override": 1080,
}


def prepare_project(directory):
    source = directory / "game"
    source.mkdir()
    for path in ROOT.iterdir():
        if path.name not in {"project.godot", ".git", "code-videos"}:
            (source / path.name).symlink_to(path, target_is_directory=path.is_dir())

    config = (ROOT / "project.godot").read_text()
    for key, value in DISPLAY.items():
        pattern = rf"^window/size/{key}=\d+$"
        config, count = re.subn(pattern, f"window/size/{key}={value}", config, flags=re.MULTILINE)
        if count != 1:
            raise RuntimeError(f"Missing or repeated display setting {key}")
    (source / "project.godot").write_text(config)
    return source


def capture(godot, source, shot, take):
    length = FRAMES[shot]
    take.mkdir()
    recording = subprocess.run([
        godot, "--path", source, "--rendering-method", "mobile", "--rendering-driver", "metal",
        "--fixed-fps", "30", "--disable-vsync", "--write-movie", take / "take.png",
        "--quit-after", str(length + 160), "--script", HERE / "capture.gd", "--", shot, str(length),
    ], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    print(recording.stdout, flush=True)
    recording.check_returncode()
    # The movie writer can report retained renderer resources during shutdown.
    shutdown = r"ERROR: \d+ resources still in use at exit \(run with --verbose for details\)\."
    errors = [line for line in recording.stdout.splitlines()
              if "ERROR:" in line and not re.fullmatch(shutdown, line)]
    marker = re.search(r"TAKE FIRST FRAME (\d+)", recording.stdout)
    if errors or not marker or "Done recording movie" not in recording.stdout:
        raise RuntimeError(f"Incomplete game recording for {shot}")
    start = int(marker[1])
    with (take / f"take{start:08}.png").open("rb") as png:
        if struct.unpack_from(">II", png.read(24), 16) != (1920, 1080):
            raise RuntimeError("Source frames must be native 1920×1080")

    output = take / "edit.mp4"
    subprocess.run([
        "ffmpeg", "-v", "error", "-nostdin", "-framerate", "30", "-start_number", str(start),
        "-i", take / "take%08d.png", "-ss", str(start / 30), "-i", take / "take.wav",
        "-t", str(length / 30), "-vf", "scale=in_range=pc:out_range=tv:out_color_matrix=bt709,setsar=1,format=yuv420p",
        "-c:v", "libx264", "-preset", "fast", "-crf", "13", "-g", "30", "-colorspace", "bt709",
        "-color_primaries", "bt709", "-color_trc", "bt709", "-c:a", "aac", "-b:a", "256k",
        "-movflags", "+faststart", "-y", output,
    ], check=True)
    actual = subprocess.check_output([
        "ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=nb_frames",
        "-of", "csv=p=0", output,
    ], text=True)
    if int(actual) != length:
        raise RuntimeError(f"Incomplete edited take for {shot}")
    shutil.copyfile(output, OUT / f"{shot}.mp4")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("shots", nargs="+", choices=list(FRAMES))
    parser.add_argument("--godot", default=shutil.which("godot") or "/Applications/Godot.app/Contents/MacOS/Godot")
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="harbor-native-") as directory:
        source = prepare_project(Path(directory))
        for shot in args.shots:
            with tempfile.TemporaryDirectory(dir=directory) as work:
                capture(args.godot, source, shot, Path(work) / shot)
