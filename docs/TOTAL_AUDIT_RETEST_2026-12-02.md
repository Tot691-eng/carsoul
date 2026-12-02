# CarSoul Re-Audit — 2026-12-02 20:35 (Europe/Moscow)

Baseline APK: **2.0.350+441** · ветка `cursor/audit-fixes-934b`

Интерактив: [CarSoul Re-Audit](https://cursor.com/canvas/store-c43bd2c4-b410-43eb-81f3-85518c0af15f/7a614a51-2e77-41c2-8e2d-33f654ccbdb4)

## Метрики

| | Было (19:45) | Стало (20:35) |
|---|---|---|
| Unit tests | **697 / 701** (4 FAIL) | **701 / 701** |
| Analyzer warnings | 248 | 249 (0 errors) |
| Critical open/fail | 5+ | **0** |
| Реестр fixed | — | ~35 |
| Open / partial / debt | — | ~8 / ~3 / ~5 |

## Бывшие FAIL — зелёные

1. `прогрей салон до 20 градусов` → remote  
2. `на улице 5 градусов` → never nav  
3. `включи музыку и запиши заправку…` → music + expense  
4. `yandex_nav_layer_test` merge IDs  

## Partial (code verify)

- **F-V17** bare «дальше» gated в resolve, но follow-up при `inMusic` всё ещё next  
- **F-N01** auto-reroute `resume null`; на error-path restore ещё `keepProgress` без geom check  
- **F-F02** news раньше digest; digest всё ещё через `canSendCasualGap`  
- **F-N07 / F-V15 / F-F07** как раньше  

## Ещё открыто (не блокирует suite)

- **F-N04** MapKit softBlends thrash  
- **F-N09/N11/N12/N13** pin edge, badge, false off-route, FlutterMap rebuild  
- **F-V18** double resolve  
- **F-F09…F12** content cap / interval / news race / RSS  
- **F-S02…S04** analyzer debt, WIP, git push auth  

Code verify: agent `bc-c4c07866-d6b1-5975-a78c-99f7fe160ddb` · 26 fixed + 4 partial уточнения.

## Логи

- `build_log_reaudit_tests.txt`  
- `build_log_reaudit_analyze.txt`  
