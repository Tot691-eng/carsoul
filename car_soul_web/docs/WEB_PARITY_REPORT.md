# WEB_PARITY_REPORT — соответствие Web ↔ Android

**Дата обновления:** 2026-12-03 (Europe/Moscow) — **Stage 3.0**  
**Web:** `car_soul_web` **1.0.10+12**  
**Эталон:** `car_soul_flutter` (текущий Hub)  
**Статус продукта:** частичный перенос — **не** полный parity.  
**Stage 2.1:** `WEB_PARITY_STAGE2_1_REPORT.md`  
**Stage 3 audit/plan:** `WEB_PARITY_STAGE3_AUDIT.md`, `WEB_PARITY_STAGE3_ROADMAP.md`  
**Stage 3.0:** `WEB_PARITY_STAGE3_0_REPORT.md` · Live E2E: `WEB_PARITY_LIVE_E2E_RUNBOOK.md`  
**Push/merge:** не выполнялись.

Легенда: **FULL** / **PARTIAL** / **MISSING** / **BLOCKED** / **NOT TESTED**

---

## Сводная таблица

| Раздел | Android | Web | Паритет | Комментарий |
|--------|---------|-----|---------|-------------|
| Splash / бренд | полный | splash | FULL | |
| Login / Register / Forgot | полный | API+UI | PARTIAL | live NOT TESTED |
| Hub+ меню | полный | 1:1 | FULL | |
| Hub / Chat / Drive | полный | API+команды | PARTIAL | STT/GPS BLOCKED |
| Map / SOS / Community | полный | API | PARTIAL | 3D/music BLOCKED |
| Trips | полный | API + track→map | PARTIAL | 3.0: «Как маршрут» рисует трек; live NOT TESTED |
| Routes | полный | local | PARTIAL | |
| Service / Economy | полный | local | PARTIAL | Parts/OSAGO MISSING |
| Achievements / Bond | local | «нет данных» | PARTIAL | нет sync API |
| Garage feed / DM | полный | feed; DM stub | PARTIAL / MISSING | |
| **Cars update contract** | PUT | **PUT** (было PATCH) | **FIXED 3.0** | probe PATCH 405 |
| **AddCar / CarDetails** | полный | list; create idle | **MISSING** | готов к 3.1 |
| Settings / Billing / Parts / OSAGO / Push | полный | нет / stub | MISSING / BLOCKED | |

---

## Stage 3.0 кратко

- `updateCar` → **PUT** `/cars/{id}` (partial `CarUpdate` body).  
- Track: `GET /telemetry/{id}/track` → polyline + А/Б + fit bounds.  
- Live E2E runbook + `.env` gitignore.  
- analyze clean · test **5/5** · web release OK.  
- **Можно начинать Stage 3.1 AddCar.**

---

## Очередь дальше

| Этап | Фокус |
|------|-------|
| **3.1** | AddCar + CarDetails min (каталог, save, фото, карточка) |
| 3.2 | Settings + UserAccount + Billing |
| 3.3+ | DM, Parts, OSAGO, Push, Bond |

---

## Backend gaps (без изменений в 3.0)

Bond sync · Webpush · optional payment history · `Car.generation` только prefs.

## BLOCKED

Background GPS · MapKit 3D · FCM/Web Push · полный STT/TTS · Contacts.

**Полный parity не заявляется.**
