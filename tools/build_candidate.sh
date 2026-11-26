#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
godot_bin="${GODOT_BIN:-godot}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$PWD/.godot/cache}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$PWD/.godot/userdata}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$PWD/.godot/config}"
if [[ "$("$godot_bin" --version)" != 4.6.3.stable.* ]]; then
  echo 'Требуется Godot 4.6.3 stable standard и официальные export templates.' >&2
  exit 1
fi
if [[ -n "$(git status --porcelain)" ]]; then
  echo 'Кандидат требует чистого исходного коммита.' >&2
  exit 1
fi
candidate_commit="$(git rev-parse HEAD)"
candidate_root="${1:?Укажите новый абсолютный каталог для кандидата}"
if [[ "$candidate_root" != /* || -e "$candidate_root" ]]; then
  echo 'Нужен новый абсолютный путь: существующий кандидат не перезаписывается.' >&2
  exit 1
fi
mkdir -p "$candidate_root/windows" "$candidate_root/linux"
# Godot can reuse a packed scene after an inherited scene changes.
rm -rf -- "$PWD/.godot/exported"
"$godot_bin" --headless --path . --editor --quit
"$godot_bin" --headless --path . --export-release 'Windows Candidate' "$candidate_root/windows/Shaurma.exe"
"$godot_bin" --headless --path . --export-release 'Linux Candidate Check' "$candidate_root/linux/Shaurma.x86_64"
if [[ "$(git rev-parse HEAD)" != "$candidate_commit" || -n "$(git status --porcelain)" ]]; then
  echo 'Исходники изменились во время экспорта, пакет не заверен.' >&2
  exit 1
fi
python3 tools/package_playtest.py "$candidate_root" "$candidate_commit" candidate
python3 tools/verify_package.py "$candidate_root/Shaurma-windows-T42.zip" > "$candidate_root/windows-integrity.json"
python3 tools/verify_package.py "$candidate_root/Shaurma-linux-T42.zip" > "$candidate_root/linux-integrity.json"
