# Проверка T12

16 ноября 2026 года. Linux x86_64, база 83a860a.

- `source /workspace/.nto-tools/env.sh; GODOT_REQUIRED_VERSION=4.6.1 bash tools/check.sh` — passed, 27 новых утверждений и все прежние suites.
- `GODOT_BIN=/usr/local/bin/godot bash tools/check.sh` после активации, без GODOT_REQUIRED_VERSION — passed на 4.6.3.
- `DISPLAY=:87 LIBGL_ALWAYS_SOFTWARE=1 godot --display-driver x11 --audio-driver Dummy --rendering-method gl_compatibility --path . --script tests/integration/filling_geometry_test.gd -- --capture` — passed, 30 утверждений. VSync недоступен у программного драйвера; ERROR/SCRIPT ERROR нет.

Проверены высота 100 ед. = 0,4 м, разравнивание до 40/30/30, сохранение массы/запаса/журнала при переносе, удаление и сохранение стоимости, края, глубокие снимки и запрет редактирования после сгиба. Реальные события мыши выбирают лопатку, переносят 30+30 ед. и удаляют 15; расходы остаются 43. Отдельно проверено включение штрафа геометрии в настоящий результат выдачи. Старые сценарии первого заказа обновлены под новый реальный штраф, их финансовые проверки сохранены.

Снимки осмотрены: [кучка](t12/pile.png), [разровнено](t12/flat.png), [удалена часть](t12/removed.png). Высота соответствует данным, HUD и кнопки доступны, цена не меняется. Это примитивы, финальных моделей нет. Windows/D3D12, производительность и внешний плейтест — not_run.
