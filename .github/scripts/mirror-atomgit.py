"""Mirror verified release files and report their public AtomGit URLs."""
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import time
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import Request, urlopen


def api(path, *, body=None, missing_ok=False, **query):
    query["access_token"] = os.environ["ATOMGIT_TOKEN"]
    url = "https://api.atomgit.com/api/v5/" + path + "?" + urlencode(query)
    data = None if body is None else json.dumps(body).encode()
    request = Request(url, data=data, headers={"Content-Type": "application/json"})
    try:
        with urlopen(request, timeout=60) as response:
            return json.load(response)
    except HTTPError as error:
        if missing_ok and error.code == 404:
            return None
        raise SystemExit(f"AtomGit API {path} returned HTTP {error.code}") from None


def public_digest(url):
    try:
        with urlopen(url, timeout=90) as response:
            return hashlib.file_digest(response, "sha256").hexdigest()
    except HTTPError as error:
        if error.code == 404:
            return None
        raise SystemExit(f"Anonymous download returned HTTP {error.code}") from None


def publish():
    if not os.environ.get("ATOMGIT_TOKEN"):
        raise SystemExit("Set the ATOMGIT_TOKEN Actions secret before running this workflow.")
    tag = os.environ["TAG"]
    packages = Path(sys.argv[1])
    release = json.loads((packages / "release.json").read_text())
    target = os.environ["ATOMGIT_REPOSITORY"]
    if not re.fullmatch(r"[\w.-]+/[\w.-]+", target):
        raise SystemExit("Use an AtomGit repository in owner/name format.")
    repo = api("repos/" + target)
    if repo.get("private") or repo.get("visibility") == "private":
        raise SystemExit("The download repository must be public.")
    base = f"repos/{target}/releases"
    if api(f"{base}/{tag}", missing_ok=True) is None:
        api(base, body={"tag_name": tag, "name": release["name"], "body": release["body"]})
    files = sorted(path for path in packages.iterdir() if path.suffix in {".zip", ".mp4"})
    if not files:
        raise SystemExit("No files to mirror.")
    links = []
    for package in files:
        url = f"https://atomgit.com/{target}/releases/download/{tag}/{package.name}"
        with package.open("rb") as stream:
            expected = hashlib.file_digest(stream, "sha256").hexdigest()
        current = public_digest(url)
        if current is None:
            upload = api(f"{base}/{tag}/upload_url", file_name=package.name)
            with package.open("rb") as stream:
                headers = {**upload["headers"], "Content-Length": str(package.stat().st_size)}
                request = Request(upload["url"], data=stream, headers=headers, method="PUT")
                with urlopen(request, timeout=180) as response:
                    response.read()
            for delay in (1, 3, 10, 30):
                time.sleep(delay)
                current = public_digest(url)
                if current is not None:
                    break
        if current != expected:
            raise SystemExit(f"Public SHA-256 verification failed for {package.name}")
        print(f"Verified {url}", flush=True)
        links.append(f"- [{package.name}]({url})")
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as summary:
        summary.write("## Verified AtomGit downloads\n\n" + "\n".join(links) + "\n")


if __name__ == "__main__":
    publish()
