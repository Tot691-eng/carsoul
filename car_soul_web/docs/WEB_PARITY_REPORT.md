# WEB_PARITY_REPORT — соответствие Web ↔ Android

**Дата обновления:** 2026-12-03 (Europe/Moscow) — **Stage 3.4**  
**Web:** `car_soul_web` **1.0.14+16**  
**Эталон:** `car_soul_flutter`  
**Статус:** частичный перенос — **не** полный parity.  
**Отчёты:** STAGE3_0 · STAGE3_1 · STAGE3_2 · STAGE3_3 · **STAGE3_4** · LIVE_E2E_RUNBOOK  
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
| OSAGO / Push | полный | stub/нет | MISSING/BLOCKED | далее 3.5+ |

---

## Stage 3.4 кратко

- Service → «Подобрать запчасть» открывает ZZap UI (suggest/lookup/search/region/VIN).  
- Fitment через selected car + prefs; нет aisle-каталога и favorites (их нет и на Android).  
- analyze / test / web release — см. STAGE3_4_REPORT.

**Следующий этап: 3.5 OSAGO + KASKO.**
