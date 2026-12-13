#!/bin/zsh
# Local Metal preview. No Colab connection is made.
set -eu
cd "${0:A:h}"
base="${PWD:h:h}"
game="${SHIOKAZE_PROJECT:-$base}"
engine="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
if [[ ! -x "$engine" || ! -f "$game/project.godot" || ! -d "$game/.godot/imported" ]]; then
  echo "请将 GODOT 指向已安装的 Godot，将 SHIOKAZE_PROJECT 指向已导入的《潮风湾岸》工程。"
  exit 1
fi
scratch=$(mktemp -d "${TMPDIR:-/tmp}/bayside-preview.XXXXXXXX")
trap 'rmdir "$scratch" 2>/dev/null || true' EXIT
echo "F8 开关调色、车漆补光和内饰遮蔽。C 切换视角，Esc 退出试驾。"
"$engine" --path "$game" --rendering-method mobile --rendering-driver metal \
  --script "$PWD/compare.gd" -- "$scratch" "${CAR:-0}" --play "$@"
