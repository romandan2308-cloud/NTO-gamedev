#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
candidate_binary="${1:?Укажите абсолютный путь Linux-кандидата для проверки}"
candidate_log="${2:-/tmp/shaurma-candidate-smoke.log}"
candidate_repo="$PWD"
candidate_godot="${GODOT_BIN:-godot}"
candidate_runtime="$(mktemp -d /tmp/shaurma-candidate.XXXXXX)"
trap 'rm -rf "$candidate_runtime"' EXIT
# Экспортированный release-шаблон не поддерживает --script.
# Отдельно проверяем native Linux startup и PCK-сценарий движком той же версии.
if [[ "$candidate_binary" != /* || "$candidate_log" != /* || "$("$candidate_godot" --version)" != 4.6.3.stable.* ]]; then
  echo 'Нужны абсолютные пути и Godot 4.6.3 для отдельного PCK-прогона.' >&2
  exit 1
fi
cd "$candidate_runtime"
XDG_DATA_HOME="$candidate_runtime/native-data" timeout 30s "$candidate_binary" --headless --quit-after 10 \
  --audio-driver Dummy --log-file "$candidate_log.native" -- --qa-smoke
if grep -Eq '^(SCRIPT )?ERROR:|^PASS: автономная сборка' "$candidate_log.native"; then
  echo 'Обычный запуск завершился ошибкой либо неожиданно активировал QA.' >&2
  exit 1
fi
timeout 90s "$candidate_godot" --headless --main-pack "$candidate_binary" --log-file "$candidate_log" \
  --script "$candidate_repo/tools/candidate_probe.gd" -- --qa-smoke "--qa-source=$candidate_repo/game/qa/standalone_smoke.gd"
if grep -Eq '^(SCRIPT )?ERROR:' "$candidate_log"; then
  cat "$candidate_log"
  exit 1
fi
grep -Fxq 'PASS: кандидат без playtest и встроенной QA, исправления T41 упакованы' "$candidate_log"
grep -Fxq 'PASS: автономная сборка — обучение, выдача, отчёт, повтор' "$candidate_log"
