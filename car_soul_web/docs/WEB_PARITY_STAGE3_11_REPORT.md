# WEB_PARITY_STAGE3_11_REPORT — Map telemetry panel

**Дата:** 2026-12-04 (Europe/Moscow)  
**Статус:** **DONE (PARTIAL)**  
**Ветка:** `cursor/web-parity-audit-934b`

---

## Перенесено

- `lib/widgets/map_telemetry_panel.dart` — sheet: время, координаты, пробег, скорость, V, зажигание, связь + доп. sensors[]
- `map_screen.dart` — FAB sensors → panel
- Reuse: `TelemetryFields`, `TelemetryLink`, `CarTelemetryMotion`, `VirtualOdometerService`

## LIMIT

- Полный Android sensor config / in-map overlay panel
- Family overlay car picker
- Live tracker E2E

## Verify

| Check | Result |
|-------|--------|
| `flutter analyze lib test` | **No issues** |
| `flutter test` | **114/114** |
| `flutter build web --release` | **OK** |
