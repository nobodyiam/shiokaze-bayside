"""Run a real LAN session with four drivers and an overflow client against the local project."""
import argparse
from pathlib import Path
import subprocess
import tempfile
import time


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--test-export", action="store_true", help="Run a QA export with the LAN test as its main loop")
    args = parser.parse_args()
    project = Path(__file__).resolve().parents[1]
    with tempfile.TemporaryDirectory(prefix="bayside-lan-") as directory:
        folder = Path(directory)
        procs = {}
        try:
            for role in ("host", "kid", "guest", "late", "extra"):
                with (folder / f"{role}.log").open("w") as log:
                    procs[role] = subprocess.Popen(
                        [args.godot, "--headless", *([] if args.test_export else ["--path", str(project)]),
                         "--max-fps", "60",
                         *([] if args.test_export else ["--script", str(project / "tests" / "lan.gd")]),
                         "--", role, directory],
                        stdout=log, stderr=subprocess.STDOUT, cwd=folder,
                    )
            deadline = time.monotonic() + 150
            while any(proc.poll() is None for proc in procs.values()):
                if any(proc.returncode not in (0, None) for proc in procs.values()):
                    break
                if time.monotonic() >= deadline:
                    break
                time.sleep(0.25)
            passed = True
            for role, proc in procs.items():
                text = (folder / f"{role}.log").read_text()
                print(text, end="")
                passed &= proc.poll() == 0 and f"LAN PASS {role}" in text and "ERROR:" not in text
            if not passed:
                raise SystemExit(1)
            assert len({(folder / f"{role}-scores").read_text() for role in ("host", "kid", "guest")}) == 1
        finally:
            for proc in procs.values():
                if proc.poll() is None:
                    proc.kill()
                proc.wait()


if __name__ == "__main__":
    main()
