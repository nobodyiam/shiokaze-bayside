"""Record a port drive with the game mixer. Keep the compressed MP4 only."""

import argparse
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
CREDIT = ("In-game engine and exhaust adapted from backpain4, 1977 Datsun 280Z "
          "(https://www.youtube.com/watch?v=7Pi9iqSjA_M), Matteo Torrisi Officina Del Pilota, "
          "Nissan Skyline GT-R R34 (https://www.youtube.com/watch?v=GWgYGT9IM4E), "
          "Doppia Frizione, Alfa Romeo GTV6 2.5 (https://www.youtube.com/watch?v=kX2PYswTWdg), "
          "and B Coalla, Peugeot 106 Rallye 1.3 (https://www.youtube.com/watch?v=Z2iFd9mSyhE), "
          "all CC BY 3.0 https://creativecommons.org/licenses/by/3.0/. Porsche 911 by "
          "jerry.berumen, https://freesound.org/people/jerry.berumen/sounds/772802/, "
          "CC BY 4.0 https://creativecommons.org/licenses/by/4.0/. Filtered, order-tracked and looped. "
          "Traffic powertrains and tyre contact adapted from CC0 field recordings by ibirdfilm, GiocoSound and MatiasNiemi. "
          "Poly Haven harbor skies and road scans, CC0. Terrain from USGS via Mapzen.")


def capture(directory, godot, args):
    source = directory / "take.avi"
    log = directory / "record.log"
    command = [godot, "--path", str(ROOT), "--fixed-fps", "60", "--quit-after", "6000",
               "--write-movie", str(source), "--script", "res://tests/capture_dock.gd",
               "--", "--no-music", "--no-hud"]
    if sys.platform == "darwin":
        command[1:1] = ["--rendering-method", "mobile", "--rendering-driver", "metal"]
    if args.night:
        command.append("--night")
    if args.replay:
        command.append("--with-replay")
    if args.drift:
        command.append("--drift")
    if args.brake_entry:
        command.append("--brake-entry")
    if args.grip_entry:
        command.append("--grip-entry")
    if args.water_line:
        command.append("--water-line")
    if args.unwind:
        command.append("--unwind")
    if args.brake_wheel:
        command.append("--brake-wheel")
    if args.top_end:
        command.append("--top-end")
    if args.sunbreak:
        command.append("--sunbreak")
    if args.power_exit:
        command.append("--power-exit")
    if args.freight:
        command.append("--freight")
    if args.cockpit:
        command.append("--cockpit")
    command.append(f"--car={args.car}")
    with log.open("w") as stream, subprocess.Popen(command, stdout=stream, stderr=subprocess.STDOUT) as proc:
        try:
            while proc.poll() is None:
                if (source.exists() and source.stat().st_size > 800 * 1024**2
                        or shutil.disk_usage(directory).free < 1024**3):
                    raise RuntimeError("Capture stopped at its disk-space limit.")
                time.sleep(0.5)
        finally:
            if proc.poll() is None:
                proc.kill()
        if proc.wait():
            raise RuntimeError(log.read_text()[-2000:])
    text = log.read_text()
    if "segment audio underruns 0" not in text or "ERROR:" in text:
        raise RuntimeError("Capture did not finish cleanly.\n" + text[-2000:])
    return source, text


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    mac_app = Path("/Applications/Godot.app/Contents/MacOS/Godot")
    parser.add_argument("--godot", default=shutil.which("godot") or (str(mac_app) if mac_app.is_file() else "godot"))
    parser.add_argument("--night", action="store_true")
    parser.add_argument("--drift", action="store_true", help="Drive the outside line and countersteer through the first left.")
    parser.add_argument("--brake-entry", action="store_true", help="Trail the service brake into the first wet corner.")
    parser.add_argument("--grip-entry", action="store_true", help="Brake for the wet corner using the approaching radius and road grip.")
    parser.add_argument("--water-line", action="store_true", help="Follow the right wheels through standing water at the tunnel exit.")
    parser.add_argument("--unwind", action="store_true", help="Ease steering lock as the loaded front tyres begin to slide.")
    parser.add_argument("--brake-wheel", action="store_true", help="Follow the front wheel through the braking zone.")
    parser.add_argument("--top-end", action="store_true", help="Hold sixth gear, lift, and reapply on the bridge.")
    parser.add_argument("--sunbreak", action="store_true", help="Follow the light across the bridge in a solo run.")
    parser.add_argument("--power-exit", action="store_true", help="Drive the first left under power in a solo run.")
    parser.add_argument("--freight", action="store_true", help="Record the port railway crossing and tightening exit ramp.")
    parser.add_argument("--cockpit", action="store_true", help="Use the selected car's driving seat.")
    parser.add_argument("--car", type=int, choices=range(1,6), default=1, help="Garage selection, in menu order.")
    parser.add_argument("--replay", action="store_true", help="Export the roadside replay instead of the driving view.")
    args = parser.parse_args()
    output = args.output.resolve()
    if output.exists():
        parser.error("Choose a new output file.")
    with tempfile.TemporaryDirectory(prefix="port-film-", dir=output.parent) as tmp:
        folder = Path(tmp)
        source, log = capture(folder, args.godot, args)
        if args.replay:
            first = int(re.search(r"REPLAY FIRST (\d+)", log)[1]) + 1
            count = int(re.search(r"REPLAY END (\d+)", log)[1]) - first - 1
        else:
            first = int(re.search(r"BRIDGE MOVIE FRAME (\d+)", log)[1])
            count = 1200
        result = folder / "result.mp4"
        subprocess.run(["ffmpeg", "-v", "error", "-ss", str(first/60), "-i", str(source),
                        "-t", str(count/60), "-c:v", "libx264", "-crf", "16",
                        "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "256k",
                        "-metadata", "comment="+CREDIT, "-movflags", "+faststart", str(result)], check=True)
        result.rename(output)


if __name__ == "__main__":
    main()
