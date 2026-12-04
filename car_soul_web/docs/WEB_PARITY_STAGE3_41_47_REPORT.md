# WEB_PARITY_STAGE3_41…3.47 — batch report

**Дата:** 2026-12-04 (Europe/Moscow)  
**Ветка:** `cursor/web-parity-audit-934b`

| Stage | Тема | Статус |
|-------|------|--------|
| 3.41 | Service wear calculator | DONE (PARTIAL) |
| 3.42 | Phone route recorder (web) | DONE (PARTIAL / BROWSER_LIMIT) |
| 3.43 | Hub home/work → MapScreen place route | DONE (PARTIAL) |
| 3.44 | Tracker trip library sync + junk purge | DONE (PARTIAL) |
| 3.45 | Fuel detail + refuels ledger | DONE (PARTIAL) |
| 3.46 | Hub document expiry banner | DONE (PARTIAL) |
| 3.47 | Hub expense chat local write | DONE (PARTIAL) |

## Notes

- Запись маршрута только в foreground вкладки (нет Android background).
- Wear без полной Car-модели; рекомендации при wear ≥ 0.72.
- Sync tracker→routes на открытии trip history / routes; quality filter как 3.16.
- Fuel ledger локальный; our_path учитывает refuels.
- Expense из чата пишет LocalStore (+ refuel при топливе); без AI.

## Verify

| Check | Result |
|-------|--------|
| `flutter analyze lib test` | **No issues** |
| `flutter test` | **170/170** |
| `flutter build web --release` | **OK** |
