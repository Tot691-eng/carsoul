# WEB_PARITY_STAGE3_8_REPORT — Nearest STO / ТО

**Дата:** 2026-12-04 (Europe/Moscow)  
**Статус:** **DONE (PARTIAL)**  
**Ветка:** `cursor/web-parity-audit-934b`

---

## Перенесено

- `nearest_service_stations_screen.dart` — `NearbyPoiKind.serviceStation`, 10 км, limit 5
- `nearest_inspection_stations_screen.dart` — `NearbyPoiKind.inspection`
- `service_screen.dart` — навигация вместо голых Yandex search links
- Маршрут / tel / fallback «в картах» через `NearbyPoiService`

## LIMIT

- Онлайн-запись на СТО/ТО — нет API
- In-app map pins / `onShowOnMap` — не порт
- Без геолокации браузера — **BROWSER_LIMIT**

## Verify

| Check | Result |
|-------|--------|
| `flutter analyze lib test` | **No issues** |
| `flutter test` | **105/105** |
| `flutter build web --release` | **OK** |
| Live Overpass GPS | **Не E2E** |
