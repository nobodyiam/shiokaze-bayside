#!/usr/bin/env bash
# Burn the Remotion text layer into the finished cut, keeping the original AAC.
set -euo pipefail
cd "$(dirname "$0")"
case "${1:-}" in
  zh|en) languages=("$1"); shift ;;
  ""|--*) languages=(zh en) ;;
  *) echo "Usage: $0 [zh|en] [Remotion options]" >&2; exit 2 ;;
esac
source_video=final.mp4
if [[ ! -f $source_video ]]; then
  source_video=../../docs/media/harbor-chase-1080p.mp4
fi
echo "Source: $source_video"
mkdir -p previews
work=$(mktemp -d "$PWD/previews/.notes.XXXXXX")
trap 'rm -rf "$work"' EXIT

for language in "${languages[@]}"; do
  (
    cd project
    node_modules/.bin/remotion render src/index.ts DrivingNotes "$work/$language" \
      --props="{\"language\":\"$language\"}" --sequence --image-format=png --concurrency=4 "$@"
  )
  ffmpeg -v error -nostdin -i "$source_video" -framerate 30 -i "$work/$language/element-%03d.png" \
    -filter_complex '[0:v][1:v]overlay=shortest=1[v]' -map '[v]' -map 0:a:0 \
    -c:v libx264 -crf 15 -color_range pc -colorspace bt470bg -c:a copy -movflags +faststart \
    "$work/harbor-chase-$language.mp4"
done
mv "$work"/*.mp4 previews/
