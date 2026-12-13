"""Reproduce the offline trials. Run in a staged directory, locally or inside Colab."""

import argparse
import json
import os
import shlex
import shutil
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent


def jobs(args):
    cloud = args.device == "cuda"
    dev = "--device cuda" if cloud else "--device mps"
    sky = "--cuda" if cloud else ""
    output = "results" if cloud else "mac"
    if cloud and args.production:
        yield (
            "ao-master",
            "coachwork",
            "inputs/mesh results/ao-master --samples 8192 --device cuda",
        )
    for level, count in (("ao", 128), ("ao-hq", 1024), ("ao-ref", 4096)):
        if not cloud and count > 128:
            continue
        if level == "ao-ref" and not args.references:
            continue
        yield (
            level,
            "coachwork",
            f"inputs/mesh {output}/{level} --samples {count} --device {'cuda' if cloud else 'cpu'}",
        )
    yield "sky", "offshore", f"{output}/sky {sky} --repeat 3"
    yield (
        "sky-hq",
        "offshore",
        f"{output}/sky-hq {sky} --hq --repeat {3 if cloud else 1}",
    )
    if cloud:
        yield "portal", "portal", "inputs/portal results/portal"
        yield (
            "portal-hq",
            "portal",
            "inputs/portal results/portal-hq --power 14 --bounces 4",
        )
        if args.references or args.production:
            yield (
                "portal-ref",
                "portal",
                "inputs/portal results/portal-ref --power 16 --bounces 6",
            )
    else:
        yield "portal", "../harbor/portal_light", "inputs/portal mac/portal"
        yield "portal-hq", "cpu-reference", "inputs/portal mac/portal-hq"
    yield "probes", "reflect", f"inputs {output}/probes {dev}"
    yield "nearby", "nearby", f"{output}/nearby {dev}"
    yield "road", "surfaces", f"scans {output}/road {dev}"
    yield "hq", "surfaces", f"scans {output}/hq {dev} --hq"
    yield "grade", "grade", f"hist-srgb.json {output}/grade-srgb.json {dev}"
    if args.ai:
        yield "ai", "texture", f"scans/asphalt-color.jpg general.pth {output}/ai {dev}"
        yield "ai-road", "surfaces", f"scans {output}/ai-road {dev} --ai {output}/ai"


def run(args):
    folder = Path("results" if args.device == "cuda" else "mac")
    selected = list(jobs(args))
    if args.production:
        if args.device != "cuda":
            raise ValueError("The production bakes require a CUDA runtime")
        selected = [
            j
            for j in selected
            if j[0]
            in ("ao-master", "portal-ref", "sky-hq", "probes", "grade", "nearby", "hq")
        ]
    if args.only:
        missing = set(args.only) - {job[0] for job in selected}
        if missing:
            raise ValueError(f"Unknown or disabled jobs {sorted(missing)}")
        selected = [job for job in selected if job[0] in args.only]
    for key, script, options in selected:
        path = HERE / (script + ".py")
        if script == "cpu-reference":
            path = Path("work/portal-hq.py")
        cmd = [sys.executable, str(path), *shlex.split(options)]
        print(key, shlex.join(cmd), flush=True)
        if args.plan:
            continue
        folder.mkdir(exist_ok=True)
        if key.startswith("portal"):
            (folder / key).mkdir(exist_ok=True)
        env = os.environ.copy()
        if args.device == "cuda":
            env.update(OPENBLAS_NUM_THREADS="1", OMP_NUM_THREADS="1")
        t0 = time.perf_counter()
        result = subprocess.run(cmd, env=env, check=False)
        record = {
            "key": key,
            "status": result.returncode,
            "seconds": time.perf_counter() - t0,
        }
        with (folder / "wall.jsonl").open("a") as log:
            print(json.dumps(record), file=log)
        result.check_returncode()


def pack(source, destination, lite):
    files = [source / "grade-srgb.json", source / "probes/bounce.json"]
    if not lite:
        for job in ("hq", "portal-hq", "probes", "sky-hq", "nearby"):
            files.extend(sorted((source / job).glob("*.png")))
        files.extend(sorted((source / "ao-hq").glob("*.ao")))
    if len(files) != (2 if lite else 32) or not all(p.is_file() for p in files):
        raise ValueError("Incomplete bake. Check output before packaging")
    destination.mkdir(parents=True, exist_ok=False)
    for path in files:
        shutil.copyfile(
            path,
            destination
            / ("grade.json" if path.name == "grade-srgb.json" else path.name),
        )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--device", choices=("cuda", "mps"), default="cuda")
    for flag in ("ai", "references", "plan", "lite", "production"):
        parser.add_argument("--" + flag, action="store_true")
    parser.add_argument(
        "--only", nargs="+", help="Run just the named entries shown by --plan"
    )
    parser.add_argument(
        "--pack", type=Path, nargs=2, metavar=("RESULTS", "DESTINATION")
    )
    options = parser.parse_args()
    if options.pack:
        pack(*options.pack, options.lite)
    else:
        run(options)
