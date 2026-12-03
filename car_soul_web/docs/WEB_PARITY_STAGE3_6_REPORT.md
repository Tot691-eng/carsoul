# WEB_PARITY_STAGE3_6_REPORT

**Дата:** 2026-12-03 (Europe/Moscow)  
**Статус:** Audit DONE · **3.6.1 DONE** · далее 3.6.2  
**Аудит:** `WEB_PARITY_STAGE3_6_AUDIT.md` · Roadmap: `WEB_PARITY_MASTER_ROADMAP.md`

---

## Stage 3.6.1 — Telematics trust (Hub strip)

### Перенесено
- `TelemetryTimeUtils` / `TelemetryLink` (порог 45 мин, quiet labels)
- Hub strip: null speed → «— км/ч» (убран «0 км/ч»)
- Статус через `homeStatus` + упрощённый movement (5 км/ч / ignition)
- Poll каждые 30 с + tap refresh
- Зелёный индикатор только при **fresh** + координатах

### API
Без изменений: `GET /telemetry/{carId}/location`, `/sensors`.

### Не в scope 3.6.1
Полный `CarTelemetryCache`, EngineRun, virtual odometer, real tracker E2E.

### Verify
| Check | Result |
|-------|--------|
| `telemetry_link_parity_test.dart` | **7/7** |
| `flutter analyze lib test` | **No issues** |
| `flutter test` | **60/60** |
| `flutter build web --release` | **OK** |
| Браузер / живой трекер | **Не E2E** — VERIFY hardware |

### Commit
`docs(web): Stage 3.6 audit and master roadmap` · `fix(web): Stage 3.6.1 telematics hub strip trust`
