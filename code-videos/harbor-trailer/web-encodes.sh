#!/usr/bin/env bash
# Encode the same 24-second master for the website and its AtomGit mirror.
set -euo pipefail
cd "$(dirname "$0")"
master=final.mp4
out=../../docs/media
work=$(mktemp -d "$out/.trailer.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
common=(-nostdin -y -i "$master" -pix_fmt yuv420p -g 30 -c:a aac -movflags +faststart)
ffmpeg -v warning "${common[@]}" -c:v libx264 -preset slow -threads 4 -crf 21 \
  -maxrate 7600k -bufsize 7600k -b:a 160k "$work/harbor-chase-1080p.mp4"
ffmpeg -v warning "${common[@]}" -c:v libsvtav1 -preset 6 -crf 41 \
  -svtav1-params tune=0:lp=4 -b:a 128k "$work/harbor-chase-compact.mp4"
ffmpeg -v warning "${common[@]}" -vf scale=960:540:flags=lanczos -c:v libx264 -preset slow \
  -threads 4 -b:v 520k -maxrate 620k -bufsize 620k -b:a 80k "$work/harbor-chase-lite.mp4"

mv "$work"/*.mp4 "$out/"
