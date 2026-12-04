# WEB_PARITY_STAGE3_17_REPORT — Personal saved map places

**Дата:** 2026-12-04 (Europe/Moscow)  
**Статус:** **DONE (PARTIAL)**  
**Ветка:** `cursor/web-parity-audit-934b`

---

## Перенесено

- `saved_place.dart` + `SavedPlaceIcons` (7 иконок Android)
- `saved_places_storage.dart` — ключ `map_saved_places:{email}` + legacy migrate
- `map_places_actions_panel.dart` — АЗС/СТО/парковки + список мест
- `map_screen.dart` — markers, add/edit/delete, route, long-press sheet

## LIMIT

- Voice shortcuts «домой / на работу»
- Geofence / Yandex custom bitmaps
- Cloud sync мест (на Android тоже local)

## Verify

| Check | Result |
|-------|--------|
| `flutter analyze lib test` | **No issues** |
| `flutter test` | **135/135** |
| `flutter build web --release` | **OK** |
