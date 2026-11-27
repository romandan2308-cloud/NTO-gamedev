#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
godot_bin="${GODOT_BIN:-godot}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$PWD/.godot/cache}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$PWD/.godot/userdata}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$PWD/.godot/config}"
mkdir -p "$XDG_CACHE_HOME" "$XDG_DATA_HOME" "$XDG_CONFIG_HOME"

godot_version="$("$godot_bin" --version)"
required_version="${GODOT_REQUIRED_VERSION:-4.6.3}"
if [[ "$godot_version" != "$required_version".stable.* ]]; then
    echo "Требуется Godot $required_version stable; установлен: $godot_version" >&2
    exit 1
fi

check_log="$(mktemp)"
trap 'rm -f "$check_log"' EXIT

run_godot_check() {
    timeout 30s "$godot_bin" "$@" 2>&1 | tee "$check_log"
    if grep -Eq '^(SCRIPT )?ERROR:' "$check_log"; then
        echo "Проверка обнаружила ошибки Godot." >&2
        return 1
    fi
}

run_godot_check --headless --path . --editor --quit
run_godot_check --headless --path . --script tests/integration/winter_street_test.gd
grep -Fxq 'PASS: зимняя улица, снег и рейс автобуса' "$check_log"
run_godot_check --headless --path . --script tests/integration/playtest_fixes_test.gd -- --fixture-orders
grep -Eq '^PASS: исправления плейтеста — сгибы и поверхности' "$check_log"
run_godot_check --headless --disable-render-loop --fixed-fps 1000 --path . --script tools/performance_probe.gd -- --soak --ci
grep -Fq 'VALID: 3 полные ускоренные смены после прогрева, ресурсы не накапливаются' "$check_log"
run_godot_check --headless --path . --script tests/integration/audio_test.gd
grep -Eq '^PASS: звук субтитры и пауза' "$check_log"
run_godot_check --headless --path . --script tests/integration/ui_readability_test.gd
grep -Eq '^PASS: читаемость интерфейса' "$check_log"
run_godot_check --headless --path . --script tests/integration/guest_visual_test.gd
grep -Eq '^PASS: персонажи и визуальные состояния' "$check_log"
run_godot_check --headless --path . --script tests/integration/tutorial_full_test.gd
grep -Eq '^PASS: полное обучение и чистая смена' "$check_log"
run_godot_check --headless --path . --script tests/integration/tutorial_part1_test.gd
grep -Eq '^PASS: обучение кухня и таинственная начинка' "$check_log"
run_godot_check --headless --path . --script tests/integration/restart_test.gd
grep -Eq '^PASS: повтор смены и настройки' "$check_log"
run_godot_check --headless --path . --script tests/integration/report_test.gd
grep -Eq '^PASS: отчёт и независимые оценки \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tests/integration/shift_summary_test.gd -- --fixture-orders
grep -Eq '^PASS: закрытие смены и неизменяемый итог \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tests/integration/phone_test.gd
grep -Eq '^PASS: телефон и задержка поставки \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tests/integration/guest_profiles_test.gd
grep -Eq '^PASS: постоянные гости \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tests/integration/arrival_schedule_test.gd
grep -Eq '^PASS: расписание и закрытие приёма \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tests/integration/queue_test.gd
grep -Eq '^PASS: очередь и терпение \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tests/integration/menu_generation_test.gd
grep -Eq '^PASS: меню и генератор \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tests/integration/dirt_test.gd -- --fixture-orders
grep -Eq '^PASS: остатки не блокируют сборку' "$check_log"
run_godot_check --headless --path . --script tests/integration/spill_visual_test.gd -- --fixture-orders
grep -Eq '^PASS: цвет, форма и физика остатков' "$check_log"
run_godot_check --headless --path . --script tests/integration/parallel_cooking_test.gd -- --fixture-orders
grep -Eq '^PASS: ассортимент и параллельная готовка' "$check_log"
run_godot_check --headless --path . --script tests/integration/grill_test.gd -- --fixture-orders
grep -Eq '^PASS: два гриля и накопленный нагрев' "$check_log"
run_godot_check --headless --path . --script tests/integration/thermal_test.gd -- --fixture-orders
grep -Eq '^PASS: подгорание и остывание' "$check_log"
run_godot_check --headless --path . --script tests/integration/falls_test.gd -- --fixture-orders
grep -Eq '^PASS: падения, подбор и защита от потери \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tests/integration/carry_test.gd -- --fixture-orders
grep -Eq '^PASS: захват, перенос и занятость мест \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tests/integration/folding_test.gd -- --fixture-orders
grep -Eq '^PASS: последовательность сгибов и исправление \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tests/integration/ingredients_and_sauce_test.gd -- --fixture-orders
grep -Eq '^PASS: добавки, соусы и покрытие \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tests/integration/filling_geometry_test.gd -- --fixture-orders
grep -Eq '^PASS: геометрия начинки и лопатка \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tests/integration/first_order_test.gd -- --fixture-orders
grep -Eq '^PASS: первый заказ от сборки до выдачи \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tools/show_first_order_demo.gd -- --fixture-orders
grep -Fxq 'VALID: первый заказ выдан и оплачен один раз' "$check_log"
run_godot_check --headless --path . --script tests/unit/satisfaction_test.gd -- --fixture-orders
grep -Eq '^PASS: довольство и причины оценки \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tools/show_satisfaction_demo.gd -- --fixture-orders
grep -Fxq 'VALID: контрольные примеры довольства проверены' "$check_log"
run_godot_check --headless --path . --script tests/integration/order_receipt_test.gd -- --fixture-orders
grep -Eq '^PASS: заказ, чек и отмена \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tests/integration/preparation_test.gd -- --fixture-orders
grep -Eq '^PASS: лаваш и ручное нанесение мяса \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tests/integration/startup_smoke.gd -- --fixture-orders
grep -Fxq 'PASS: 3 цикла меню → 3D-сцена → меню через нажатия мыши' "$check_log"
grep -Fxq 'PASS: кнопка «Выйти» завершила приложение' "$check_log"
grep -Fxq 'PASS: начало смены, пауза, физика, границы и возврат в меню' "$check_log"
run_godot_check --headless --path . --script tests/integration/startup_smoke.gd -- --escape-exit
grep -Fxq 'PASS: Esc завершил приложение на паузе' "$check_log"
run_godot_check --headless --path . --script tests/integration/kitchen_views_test.gd -- --fixture-orders
grep -Eq '^PASS: планировка кухни и ракурсы \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tests/integration/input_priority_test.gd -- --fixture-orders
grep -Eq '^PASS: маршрутизация мыши и приоритет UI \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tests/unit/shift_session_test.gd -- --fixture-orders
grep -Eq '^PASS: время и состояния смены \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tests/unit/game_data_test.gd -- --fixture-orders
grep -Eq '^PASS: данные продуктов и баланс \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tests/integration/inventory_economy_test.gd -- --fixture-orders
grep -Eq '^PASS: остатки и финансовый журнал \([1-9][0-9]* проверок\)$' "$check_log"
run_godot_check --headless --path . --script tools/show_inventory_demo.gd -- --fixture-orders
grep -Fxq 'VALID: модель запасов и финансового журнала проверена' "$check_log"
run_godot_check --headless --path . --script tools/show_game_data.gd -- --fixture-orders
grep -Fxq 'VALID: каталог загружен, ошибок данных нет' "$check_log"
