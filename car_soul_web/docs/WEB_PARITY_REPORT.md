# WEB_PARITY_REPORT — соответствие Web ↔ Android

**Дата обновления:** 2026-12-03 (Europe/Moscow) — **Stage 3.6.1**  
**Web:** `car_soul_web` **1.0.17+19**  
**Эталон:** `car_soul_flutter`  
**Статус:** частичный перенос — **не** полный parity.  
**Отчёты:** STAGE3_0…**3.5** · **STAGE3_6_AUDIT** · MASTER_ROADMAP · LIVE_E2E_RUNBOOK  
**Push/merge:** не выполнялись.

Легенда: **FULL** / **PARTIAL** / **MISSING** / **BLOCKED** / **NOT TESTED**

---

## Сводная таблица

| Раздел | Android | Web | Паритет | Комментарий |
|--------|---------|-----|---------|-------------|
| Hub / Chat / Drive / Map / Trips | полный | API | PARTIAL | |
| AddCar / catalog | полный | полный | FULL | live NOT TESTED |
| CarDetails | полный | core+photo | PARTIAL | |
| App Settings | полный | секции+API | PARTIAL | Voice/Push LIMIT |
| UserAccount | полный | PATCH me | FULL (core) | live NOT TESTED |
| Billing | YooKassa | create/sync/tariffs | PARTIAL | live NOT TESTED |
| Theme | да | light/dark/system | FULL | |
| Garage DM | полный | list+thread+poll | PARTIAL | profile entry MISSING |
| **Parts ZZap** | search/lookup | PartsSearchScreen | **FULL (core UI)** | live NOT TESTED; chat entry MISSING |
| OSAGO / KASKO / Docs | полный | 3.5.1–3.5.4 | FULL (core) | live Polis VERIFY |
| Telematics Hub strip | TelemetryLink | trust fix 3.6.1 | PARTIAL | cache/engine/odo → 3.6.2+ |
| Push | полный | LIMIT | BLOCKED | нужен WebPush backend |

---

## Stage 3.6 кратко

- Аудит остатка: `WEB_PARITY_STAGE3_6_AUDIT.md` + `WEB_PARITY_MASTER_ROADMAP.md`.  
- **3.6.1:** Hub strip — нет null→0, freshness 45 мин (Android TelemetryLink).  
- Далее: 3.6.2 motion cache / map link labels.

**Следующий этап: 3.6.2 telemetry cache + map link.**
