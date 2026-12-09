#!/bin/bash
# Build a universal template for the GL Compatibility renderer. Keep the
# official Intel slice, debug build and bundle layout intact.
set -euo pipefail
if [[ $# != 3 || $(uname -s) != Darwin ]]; then
    echo 'Usage on macOS: bash tools/macos/template.sh godot-4.7.2-stable.tar.gz macos.zip output.zip' >&2
    exit 2
fi
here=$(cd "$(dirname "$0")" && pwd)
out="$(cd "$(dirname "$3")" && pwd)/$(basename "$3")"
if [[ -e "$out" ]]; then
    echo "Choose a new output path. $out already exists." >&2
    exit 1
fi
shasum -a 256 -c <<SUMS
e954996374cbd1cb5d72e0e3781cc537408e6ce73b010b12c6c2f308a820690a  $1
88df5e2e6fee99088699be66e6d42e4da4fb0c5619d054297d755a49558a4792  $2
SUMS
build=$(mktemp -d)
trap 'rm -rf "$build"' EXIT
tar -xzf "$1" -C "$build"
unzip -q "$2" -d "$build"
cd "$build/godot-4.7.2-stable"
patch -p0 < "$here/query.patch"
patch -p0 < "$here/sky.patch"
patch -p0 < "$here/screen_color.patch"
patch -p0 < "$here/post_resolve.patch"
flags=()
for module in gdscript text_server_adv freetype jolt_physics godot_physics_2d godot_physics_3d \
    enet multiplayer interactive_music mbedtls regex jpg webp noise svg vorbis ogg meshoptimizer bcdec astcenc; do
    flags+=("module_${module}_enabled=yes")
done
uv run --no-project --with scons==4.11.1 scons -j"${JOBS:-6}" platform=macos arch=arm64 \
    target=template_release optimize=speed lto=none scu_build=yes scu_limit=6 \
    angle=no vulkan=no metal=no accesskit=no modules_enabled_by_default=no "${flags[@]}"
contents="$build/macos_template.app/Contents"
target="$contents/MacOS/godot_macos_release.universal"
lipo "$target" -replace arm64 bin/godot.macos.template_release.arm64 -output "$build/game"
lipo "$build/game" -verify_arch arm64 x86_64
mv "$build/game" "$target"
chmod +x "$target"
mkdir -p "$contents/Resources/Credits"
cp LICENSE.txt COPYRIGHT.txt AUTHORS.md "$here/../../assets/ATTRIBUTION.md" "$contents/Resources/Credits/"
cd "$build"
zip -q -r "$out" macos_template.app
