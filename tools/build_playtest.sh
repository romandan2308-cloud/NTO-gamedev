#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
godot_bin="${GODOT_BIN:-godot}"
if [[ "$("$godot_bin" --version)" != 4.6.3.stable.* ]]; then
  echo 'Для кандидата требуется Godot 4.6.3 standard и официальные export templates этой версии.' >&2
  exit 1
fi
if [[ -n "$(git status --porcelain)" ]]; then
  echo 'Сначала сохраните проверенный исходный коммит: сборка требует чистого checkout.' >&2
  exit 1
fi
build_commit="$(git rev-parse HEAD)"
build_root="${1:-$PWD/builds/playtest}"
mkdir -p "$build_root/windows" "$build_root/linux"
build_root="$(cd "$build_root" && pwd)"
# Godot can reuse a packed scene after an inherited scene changes.
rm -rf -- "$PWD/.godot/exported"
"$godot_bin" --headless --path . --editor --quit
"$godot_bin" --headless --path . --export-release 'Windows Playtest' "$build_root/windows/Shaurma.exe"
"$godot_bin" --headless --path . --export-release 'Linux Playtest' "$build_root/linux/Shaurma.x86_64"
python3 tools/package_playtest.py "$build_root" "$build_commit"
