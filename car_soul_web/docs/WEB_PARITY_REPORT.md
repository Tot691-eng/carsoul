# WEB_PARITY_REPORT — соответствие Web ↔ Android

**Дата обновления:** 2026-12-03 (Europe/Moscow) — **Stage 3.1**  
**Web:** `car_soul_web` **1.0.11+13**  
**Эталон:** `car_soul_flutter`  
**Статус:** частичный перенос — **не** полный parity.  
**3.0:** `WEB_PARITY_STAGE3_0_REPORT.md` · **3.1:** `WEB_PARITY_STAGE3_1_REPORT.md`  
**Push/merge:** не выполнялись.

Легенда: **FULL** / **PARTIAL** / **MISSING** / **BLOCKED** / **NOT TESTED**

---

## Сводная таблица

| Раздел | Android | Web | Паритет | Комментарий |
|--------|---------|-----|---------|-------------|
| Splash / Login / Hub+ | полный | близко | PARTIAL–FULL | live E2E NOT TESTED |
| Hub / Chat / Drive / Map / Trips | полный | API | PARTIAL | track draw 3.0 |
| **AddCar** | полный | catalog+POST | **FULL** (поля Android) | live create NOT TESTED |
| **CarDetails** | полный | edit+PUT+photo | **PARTIAL** | без miles/onboarding |
| Cars list / select primary | полный | list+FAB+tune | FULL | |
| Cars PUT contract | PUT | PUT | FULL | 3.0 |
| Generation prefs | prefs | LocalStore | FULL | не в API body |
| Settings / Billing / Parts / OSAGO / DM / Push | полный | stub/нет | MISSING/BLOCKED | далее по roadmap |
| Bond | local | stub | PARTIAL | нет sync API |

---

## Stage 3.1 кратко

- AddCar + vehicle-catalog picker + CarDetails + media avatar.  
- Session `upsertAndSelectCar` обновляет Hub без reload.  
- analyze clean · test **12/12** · web release OK.  
- **FULL parity приложения не заявлен.**

---

## Очередь дальше

3.2 Settings + Billing · 3.3 Garage DM · 3.4 Parts · 3.5 OSAGO · …

Рекомендуемый ручной smoke: новый/тестовый аккаунт → AddCar → Hub → CarDetails → пробег → переключение авто (`WEB_PARITY_LIVE_E2E_RUNBOOK.md`).
