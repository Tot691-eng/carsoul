# CarSoul Total Audit — 2026-12-02 (Europe/Moscow)

Источники:
- `flutter test` **697/701** (+ 4 FAIL)
- `flutter analyze lib` — **248** warnings
- Deep-аудит: голос, карта/nav, feed/engagement

APK baseline: **2.0.349+440**

Интерактивный реестр: [CarSoul Total Audit](https://cursor.com/canvas/store-c43bd2c4-b410-43eb-81f3-85518c0af15f/7a614a51-2e77-41c2-8e2d-33f654ccbdb4)

## Сводка

| Метрика | Значение |
|---|---|
| Находок в реестре | 50 |
| Critical + high | см. canvas |
| Test-fail | F-V01, F-V02, F-V03, F-N08, F-S01 |

## FAIL-тесты

1. `прогрей салон до 20 градусов` → `navigationAsk` (нужен remote)
2. `на улице 5 градусов` → `navigationAsk` (never nav)
3. `включи музыку и запиши заправку…` → только expense / hub music short-circuit
4. `yandex_nav_layer_test` id `nav_route_selected_m_1_0` vs `…_1`

## Топ рычагов

1. Bare-place / nav priority vs climate-weather (F-V01/02/13)
2. Hub multi-intent + map geocode-all + mic clear pending (F-V03/04/05)
3. Reroute resumeProgress на новой геометрии (F-N01/02/03)
4. Feed: FeatureTour, digest gap vs news, oil dupes, push+chat (F-F01…F07)

## Логи

- `build_log_total_audit_tests.txt`
- `build_log_analyze_utf8.txt`
