# WEB_PARITY_REPORT — соответствие Web ↔ Android

**Дата обновления:** 2026-12-03 (Europe/Moscow) — **Stage 3.2**  
**Web:** `car_soul_web` **1.0.12+14**  
**Эталон:** `car_soul_flutter`  
**Статус:** частичный перенос — **не** полный parity.  
**Отчёты:** STAGE3_0 · STAGE3_1 · **STAGE3_2** · LIVE_E2E_RUNBOOK  
**Push/merge:** не выполнялись.

Легенда: **FULL** / **PARTIAL** / **MISSING** / **BLOCKED** / **NOT TESTED**

---

## Сводная таблица

| Раздел | Android | Web | Паритет | Комментарий |
|--------|---------|-----|---------|-------------|
| Hub / Chat / Drive / Map / Trips | полный | API | PARTIAL | |
| AddCar / catalog | полный | полный | FULL | live NOT TESTED |
| CarDetails | полный | core+photo | PARTIAL | |
| **App Settings** | полный | секции+API | **PARTIAL** | Voice/Push LIMIT |
| **UserAccount** | полный | PATCH me | **FULL** (core) | live NOT TESTED |
| **Billing** | YooKassa | create/sync/tariffs | **PARTIAL** | live NOT TESTED |
| Theme | да | light/dark/system | FULL | |
| Garage DM / Parts / OSAGO / Push | полный | stub/нет | MISSING/BLOCKED | далее 3.3+ |

---

## Stage 3.2 кратко

- Settings из Hub/Map; профиль; биллинг; тема; карта; SOS contacts; пароль; support; privacy.  
- Voice и Push — честные LIMIT.  
- analyze clean · test **15/15** · web release OK.

**Следующий этап: 3.3 Garage DM.**
