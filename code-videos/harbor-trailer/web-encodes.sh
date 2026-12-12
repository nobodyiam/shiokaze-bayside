#!/usr/bin/env bash
# Keep the clean master and each localized cut on separate R2 paths.
set -euo pipefail
cd "$(dirname "$0")"
case "${1:-}" in
  zh|en) master=previews/harbor-chase-$1.mp4; out=previews/web ;;
  "") master=final.mp4; out=../../docs/media ;;
  *) echo "Usage: $0 [zh|en]" >&2; exit 2 ;;
esac
name=$(basename "$master" .mp4)
if [[ $name == final ]]; then name=harbor-chase; fi
mkdir -p "$out"
work=$(mktemp -d "$out/.trailer.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
common=(-nostdin -y -i "$master" -pix_fmt yuv420p -g 30 -c:a aac -movflags +faststart)
ffmpeg -v warning "${common[@]}" -c:v libx264 -preset slow -threads 4 -crf 21 \
  -maxrate 7600k -bufsize 7600k -b:a 160k "$work/$name-1080p.mp4"
ffmpeg -v warning "${common[@]}" -c:v libsvtav1 -preset 6 -crf 41 \
  -svtav1-params tune=0:lp=4 -b:a 128k "$work/$name-compact.mp4"
ffmpeg -v warning "${common[@]}" -vf scale=960:540:flags=lanczos -c:v libx264 -preset slow \
  -threads 4 -b:v 520k -maxrate 620k -bufsize 620k -b:a 80k "$work/$name-lite.mp4"

mv "$work"/*.mp4 "$out/"
