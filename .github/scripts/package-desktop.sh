#!/usr/bin/env bash
# Run on macOS with Godot and its matching export templates installed.
set -euo pipefail

tag=${1:?usage: package-desktop.sh TAG OUTPUT_DIRECTORY}
mkdir -p "${2:?missing output directory}"
out=$(cd "$2" && pwd)
repo=$(git rev-parse --show-toplevel)
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
game="$build/game"
mac="$build/mac"
win="$build/windows"
mkdir -p "$game" "$mac" "$win"

git check-ref-format "refs/tags/$tag"
git -C "$repo" rev-parse --verify "refs/tags/$tag^{commit}"
# The original Blender source at the project root has an unused editor importer.
git -C "$repo" archive "refs/tags/$tag" -- . ':(exclude)Aonagi-GT.blend' ':(exclude)Aonagi-GT.blend.import' | tar -x -C "$game"
if [[ $tag == v0.5.0 && ! -f "$game/export_presets.cfg" ]]; then
  # The first release tag predates the export configuration.
  cp "$repo/export_presets.cfg" "$game/"
  cp "$repo/music/redline-tide.ogg.import" "$game/music/"
  # The editor reads texture import settings from project.godot before exporting.
  cat >> "$game/project.godot" <<'CONFIG'

[rendering]
textures/vram_compression/import_etc2_astc=true
CONFIG
fi

godot --headless --path "$game" --import
godot --headless --path "$game" --script res://tests/smoke.gd
godot --headless --path "$game" --export-release macOS "$mac/Shiokaze-Bayside.app"
godot --headless --path "$game" --export-release "Windows Desktop" "$win/Shiokaze-Bayside.exe"
test -s "$win/Shiokaze-Bayside.exe"
test -s "$win/Shiokaze-Bayside.pck"

for folder in "$mac" "$win"; do
  {
    echo 'Made with Godot Engine (MIT). Engine and third-party notices: https://godotengine.org/license/'
    echo
    cat "$game/assets/ATTRIBUTION.md"
  } > "$folder/CREDITS.txt"
done

mac_zip="$out/Shiokaze-Bayside-macOS-universal.zip"
ditto -c -k --norsrc "$mac" "$mac_zip"
(cd "$win" && zip -q -r "$out/Shiokaze-Bayside-Windows-x64.zip" .)

# Exercise the exact app users will extract, including its signature and packaged soundtrack.
ditto -x -k "$mac_zip" "$build/unpacked"
app="$build/unpacked/Shiokaze-Bayside.app"
exe=$(/usr/libexec/PlistBuddy -c 'Print CFBundleExecutable' "$app/Contents/Info.plist")
lipo "$app/Contents/MacOS/$exe" -verify_arch arm64 x86_64
codesign --verify --deep --strict "$app"
(cd "$build/unpacked" && "$app/Contents/MacOS/$exe" --headless --verbose --quit-after 30) > "$build/launch.log" 2>&1 || { cat "$build/launch.log"; exit 1; }
cat "$build/launch.log"
if grep -E '^[[:space:]]*(SCRIPT ERROR|ERROR):' "$build/launch.log"; then exit 1; fi
