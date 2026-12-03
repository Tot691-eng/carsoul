# WEB_PARITY_REPORT — соответствие Web ↔ Android

**Дата обновления:** 2026-12-03 (Europe/Moscow) — **Stage 3 audit**  
**Web:** `car_soul_web` **1.0.9+11**  
**Эталон:** `car_soul_flutter` (текущий Hub)  
**Статус продукта:** частичный перенос — **не** полный parity.  
**Stage 2.1:** точка отсчёта — `WEB_PARITY_STAGE2_1_REPORT.md` (commit `4b54d44`)  
**Stage 3:** аудит MISSING + план — `WEB_PARITY_STAGE3_AUDIT.md`, `WEB_PARITY_STAGE3_ROADMAP.md`  
**Массовый перенос Stage 3:** не начат (только документация).

Легенда: **FULL** / **PARTIAL** / **MISSING** / **BLOCKED** / **NOT TESTED**

---

## Сводная таблица

| Раздел | Android | Web | Паритет | Комментарий |
|--------|---------|-----|---------|-------------|
| Splash / бренд | полный | splash | FULL | |
| Login / Register / Forgot | полный | API+UI | PARTIAL | live login NOT TESTED |
| Hub+ меню | полный | 1:1 | FULL | |
| Hub / Chat / Drive | полный | API+команды | PARTIAL | STT/GPS record BLOCKED |
| Map / SOS / Community | полный | API | PARTIAL | 3D/music BLOCKED |
| Trips / Routes | полный | API/local | PARTIAL | track draw → Stage 3.0 |
| Service / Economy | полный | local | PARTIAL | Parts/OSAGO MISSING |
| Achievements / Bond | local Android | «нет данных» | PARTIAL | **нет sync API** |
| Garage feed | полный | posts API | PARTIAL | |
| **AddCar / CarDetails** | полный | list only; `createCar` idle | **MISSING** | catalog API READY; `updateCar` PATCH≠PUT |
| **Settings / UserAccount** | полный | map layer sheet | **MISSING** | |
| **Parts ZZap** | полный | snackbar stub | **MISSING** | `/parts/*` READY |
| **OSAGO / KASKO** | полный | stub | **MISSING** | Polis/support READY |
| **Garage DM** | полный | `_ChatsStub` | **MISSING** | `/social/messages/*` READY |
| **Billing** | полный | нет | **MISSING** | YooKassa `/billing/*` READY |
| **Push** | FCM | нет | **BLOCKED** | нужен Webpush или LIMIT |

---

## Реализованный слой (Stage 2 / 2.1)

| Экран/функция | Паритет | Комментарий |
|---------------|---------|-------------|
| Splash / Login / Register / Forgot | PARTIAL–FULL | labels; E2E NOT TESTED |
| Hub+ / chat / drive / documents | PARTIAL | без фейков 2.1 |
| Map / geocode / community / SOS | PARTIAL | |
| Trip history | PARTIAL | «Как маршрут» без geometry |
| Routes / Service / Economy | PARTIAL | |
| Garage feed | PARTIAL | чаты stub |
| Achievements | PARTIAL | без демо-цифр |

Проверки 2.1: analyze clean · test 4/4 · web release OK · API login 401 probe.

---

## Очередь Stage 3 (из Roadmap)

| Этап | Фокус | Backend |
|------|-------|---------|
| 3.0 | PUT fix + trip track + E2E runbook | track READY |
| **3.1** | **AddCar + CarDetails** (рекомендуемый первый перенос) | cars + catalog READY |
| 3.2 | Settings + UserAccount + Billing card | READY |
| 3.3 | Garage DM | READY |
| 3.4 | Parts | READY (+ ZZAP key) |
| 3.5 | OSAGO/KASKO | READY (+ Polis env) |
| 3.6 | Push LIMIT или Web Push | Webpush = gap |
| 3.7 | Bond local или sync API | sync = gap |

---

## Backend gaps (зафиксированы аудитом)

1. Нет Bond/Achievements sync API.  
2. FCM send без `WebpushConfig` / web platform tokens.  
3. Нет user-facing `GET /billing/payments` (если потребуется история сверх Android UI).  
4. `Car.generation` не в таблице cars (Android: prefs) — не баг Web, продуктовое решение.  
5. Web `updateCar` → PATCH при backend PUT — **клиентский дефект** до Stage 3.1.

---

## Платформенные ограничения (BLOCKED)

1. Фоновая геолокация / запись маршрута  
2. Native Yandex MapKit / 3D  
3. FCM → Web Push (пока не сделан)  
4. Полноценный STT/TTS  
5. Contacts matching  

---

См. также: `WEB_PARITY_AUDIT.md`, `WEB_PARITY_SPEC.md`, `WEB_PARITY_STAGE2_REPORT.md`, `WEB_PARITY_STAGE2_1_REPORT.md`, **`WEB_PARITY_STAGE3_AUDIT.md`**, **`WEB_PARITY_STAGE3_ROADMAP.md`**.

**Полный parity не заявляется. Stage 3 = карта переноса, не реализация семи разделов.**
