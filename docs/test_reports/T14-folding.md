# Проверки T14

16 ноября 2026 года. Linux x86_64, база 43a646b.

- Полный check.sh после активации /workspace/.nto-tools/env.sh: `GODOT_REQUIRED_VERSION=4.6.1 bash tools/check.sh` — passed; `GODOT_BIN=/usr/local/bin/godot bash tools/check.sh` — passed на 4.6.3.
- folding_test.gd — 81 утверждение; прежние suites passed. Сценарий первого заказа теперь нажимает настоящие края вместо кнопки мгновенного сгиба, количество его утверждений 102.
- X11/OpenGL/llvmpipe: `DISPLAY=:87 LIBGL_ALWAYS_SOFTWARE=1 godot --display-driver x11 --audio-driver Dummy --rendering-method gl_compatibility --path . --script tests/integration/folding_test.gd -- --capture` — passed, 84 утверждения, ERROR/SCRIPT ERROR нет. Предупреждение VSync — ограничение драйвера.

Проверены неверный порядок, 50 повторных кликов, половина анимации, запрет добавлять начинку во время сгиба, четыре стадии, неаккуратный результат, разворот/разравнивание/повторное сворачивание без новой оплаты, сохранение ID/отходов/модельных падений. Разворот после начала нагрева запрещён. Настоящие события мыши проходят края; пауза замораживает половину анимации, UI разворота возвращает те же продукты.

Кадры осмотрены: [половина сгиба](t14/half.png), [свёрнуто](t14/folded.png), [развёрнуто](t14/unfolded.png). Клапан поднимается над столом, кнопки/информация доступны. Финальный арт, физика переноса и Windows не проверялись.
