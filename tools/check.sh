#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
godot_bin="${GODOT_BIN:-godot}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$PWD/.godot/cache}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$PWD/.godot/userdata}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$PWD/.godot/config}"
mkdir -p "$XDG_CACHE_HOME" "$XDG_DATA_HOME" "$XDG_CONFIG_HOME"

godot_version="$("$godot_bin" --version)"
if [[ "$godot_version" != 4.6.3.stable.* ]]; then
    echo "Требуется Godot 4.6.3 stable; установлен: $godot_version" >&2
    exit 1
fi

"$godot_bin" --headless --path . --editor --quit
"$godot_bin" --headless --path . --script tests/integration/startup_smoke.gd
