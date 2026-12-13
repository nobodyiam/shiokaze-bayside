"""Rebuild only the cars' generated Godot cache when the external AO data changes."""

import argparse
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GODOT = shutil.which("godot") or "/Applications/Godot.app/Contents/MacOS/Godot"
CARS = ("devil-z", "blackbird", "reina-r32", "akashio-mr", "umitsubame-r")


def destinations(project):
    for name in CARS:
        source = project / "assets/garage" / (name + ".glb.import")
        match = re.search(
            r'^path="res://\.godot/imported/('
            + re.escape(name)
            + r'\.glb-[a-f0-9]{32})\.scn"$',
            source.read_text(),
            re.MULTILINE,
        )
        if not match:
            raise ValueError(f"Check importer path in {source}")
        for suffix in (".scn", ".md5"):
            yield project / ".godot/imported" / (match[1] + suffix)


def refresh(project, godot):
    args = [godot, "--path", str(project), "--headless"]
    if not (project / "tests/port_finish.gd").is_file():
        raise FileNotFoundError("The project must contain tests/port_finish.gd")
    cache = project / ".godot"
    files = list(destinations(project))
    with tempfile.TemporaryDirectory(dir=cache if cache.is_dir() else None) as backup:
        moved = {}
        try:
            for path in files:
                if path.exists():
                    moved[path] = path.replace(Path(backup) / path.name)
            subprocess.run([*args, "--import"], check=True)
            if not all(p.is_file() and p.stat().st_size for p in files):
                raise RuntimeError("Godot did not rebuild all five cars")
            # Some Godot startup failures return status 0. Require proof the
            # test ran all the way through before discarding the old caches.
            check = subprocess.run(
                [*args, "--script", "res://tests/port_finish.gd"],
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                check=False,
            )
            sys.stdout.write(check.stdout)
            check.check_returncode()
            if "PORT_FINISH_OK" not in check.stdout.splitlines():
                raise RuntimeError("The port lighting test did not complete")
        except BaseException:
            for path, copy in moved.items():
                copy.replace(path)
            raise


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--project", default=ROOT, type=Path)
    p.add_argument("--godot", default=GODOT)
    a = p.parse_args()
    refresh(a.project.resolve(), a.godot)
