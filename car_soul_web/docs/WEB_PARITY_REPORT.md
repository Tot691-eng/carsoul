# WEB_PARITY_REPORT — соответствие Web ↔ Android

**Дата обновления:** 2026-12-03 (Europe/Moscow) — **Stage 3.6.5b**  
**Web:** `car_soul_web` **1.0.17+19**  
**Эталон:** `car_soul_flutter`  
**Статус:** частичный перенос — **не** полный parity.  
**Отчёты:** STAGE3_0…**3.5** · **STAGE3_6_AUDIT** · MASTER_ROADMAP · STAGE3_6_REPORT  
**Push/merge:** не выполнялись.

Легенда: **FULL** / **PARTIAL** / **MISSING** / **BLOCKED** / **BROWSER_LIMIT** / **VERIFY**

---

## Сводная таблица

| Раздел | Android | Web | Паритет | Комментарий |
|--------|---------|-----|---------|-------------|
| Hub / Chat / Drive / Map / Trips | полный | API | PARTIAL | EngineRun + cmd poll 3.6.3/5b |
| AddCar / catalog | полный | полный | FULL | live VERIFY |
| CarDetails + Family | полный | core+share | PARTIAL | 3.6.5a family |
| App Settings | полный | секции+API | PARTIAL | Voice/Push LIMIT |
| UserAccount | полный | PATCH me | FULL (core) | live VERIFY |
| Billing | YooKassa | create/sync/tariffs | PARTIAL | live VERIFY |
| Theme | да | light/dark/system | FULL | |
| Garage DM | полный | list+thread+poll | PARTIAL | friends graph MISSING |
| Parts ZZap | search/lookup | PartsSearchScreen | FULL (core) | live VERIFY |
| **OSAGO / KASKO / Docs** | полный | 3.5.1–3.5.4 | **FULL (core)** | live Polis VERIFY |
| Telematics Hub/Map | полный | trust+motion+odo+inputs | PARTIAL | panel/weather MISSING; hardware VERIFY |
| Push | полный | LIMIT | BLOCKED | нужен WebPush backend |

---

## Stage 3.6 кратко

Аудит: `WEB_PARITY_STAGE3_6_AUDIT.md`. Roadmap: `WEB_PARITY_MASTER_ROADMAP.md`.  
Сделано: 3.6.1–3.6.5a + **3.6.5b** (`inputs` voltage/speed/ign + command status poll).  
Далее: friends/memory, economy depth, design polish. Телематика FULL только с real tracker.
