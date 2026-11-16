#!/usr/bin/env bash
set -euo pipefail
binary="${1:?Укажите путь к автономному Linux-кандидату}"
result_log="${2:-/tmp/shaurma-standalone-smoke.log}"
timeout 60s "$binary" --headless --audio-driver Dummy --log-file "$result_log" -- --qa-smoke
if grep -Eq '^(SCRIPT )?ERROR:' "$result_log"; then
  cat "$result_log"
  exit 1
fi
grep -Fxq 'PASS: автономная сборка — обучение, выдача, отчёт, повтор' "$result_log"
