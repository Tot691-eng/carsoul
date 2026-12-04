# WEB_PARITY_STAGE3_9_REPORT — Tracker benefits

**Дата:** 2026-12-04 (Europe/Moscow)  
**Статус:** **DONE (PARTIAL)**  
**Ветка:** `cursor/web-parity-audit-934b`

---

## Перенесено

- `tracker_benefits_screen.dart` — copy паритет Android benefits
- CTA «Подключить трекер» → `AppSettingsScreen` (Подписка / YooKassa)
- Entry: Settings Free row, Map «Построить трек», Drive onlyVoice

## LIMIT

- `TariffChangeSheet` не порт — честный LIMIT в footer
- Voice `open_tracker_benefits` / command registry — не Web
- Push alerts в benefit copy помечены BLOCKED (3.6.10)

## Verify

| Check | Result |
|-------|--------|
| `flutter analyze lib test` | **No issues** |
| `flutter test` | **108/108** |
| `flutter build web --release` | **OK** |
