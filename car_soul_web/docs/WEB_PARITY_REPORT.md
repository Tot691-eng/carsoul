# WEB_PARITY_REPORT — соответствие Web ↔ Android

**Дата обновления:** 2026-12-03 (Europe/Moscow) — **Stage 3.3**  
**Web:** `car_soul_web` **1.0.13+15**  
**Эталон:** `car_soul_flutter`  
**Статус:** частичный перенос — **не** полный parity.  
**Отчёты:** STAGE3_0 · STAGE3_1 · STAGE3_2 · **STAGE3_3** · LIVE_E2E_RUNBOOK  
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
| **Garage DM** | полный | list+thread+poll | **PARTIAL** | profile entry MISSING; live NOT TESTED |
| Parts / OSAGO / Push | полный | stub/нет | MISSING/BLOCKED | далее 3.4+ |

---

## Stage 3.3 кратко

- `_ChatsStub` заменён на `GarageChatListScreen` + `GarageChatThreadScreen`.  
- API: conversations / thread / send / unread / heartbeat.  
- Poll 12s/8s, reply, search, online/unread badges.  
- Entry с профиля друга — MISSING (нет Web profile screen).

**Следующий этап: 3.4 Parts ZZap.**
