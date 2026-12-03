# WEB_PARITY_STAGE3_3_REPORT

**Дата:** 2026-12-03 (Europe/Moscow)  
**Web:** `car_soul_web` **1.0.13+15**  
**Эталон:** Android `GarageChatListScreen` + `GarageChatThreadScreen`  
**Push/merge:** не выполнялись

---

## 1. Что реализовано

| Секция | Статус |
|--------|--------|
| ApiClient: heartbeat / unread / conversations / thread / send | DONE |
| Замена `_ChatsStub` → `GarageChatListScreen(embedded)` | DONE |
| Thread: poll 8s, send, reply (long-press), search, read ticks | DONE |
| List: poll 12s, search, online dot, unread badge | DONE |
| Unread badge на табе «Чаты» | DONE |
| Entry с профиля друга | MISSING (экран профиля друга на Web нет) |
| Вложения / WebSocket / push-on-DM | вне паритета (на Android тоже нет) |

---

## 2. API

| Method | Path |
|--------|------|
| POST | `/social/presence/heartbeat` |
| GET | `/social/messages/unread-count` |
| GET | `/social/messages/conversations` |
| GET | `/social/messages/with/{peerId}` |
| POST | `/social/messages/with/{peerId}` (`text`, optional `reply_to_id`) |

---

## 3. Файлы

**Новые:** `garage_chat_list_screen.dart`, `garage_chat_thread_screen.dart`, `test/garage_dm_parity_test.dart`, этот отчёт.

**Изменены:** `api_client.dart`, `my_garage_screen.dart`, `pubspec.yaml`, `WEB_PARITY_REPORT.md`.

---

## 4. Тесты

| Проверка | Результат |
|----------|-----------|
| `flutter analyze lib test` | No issues |
| `flutter test` | **18/18** passed |
| `flutter build web --release` | OK |
| Live two-account DM | **NOT TESTED** |

---

## 5. PARTIAL / LIMIT / MISSING

| Тема | Статус |
|------|--------|
| Friend profile → DM entry | MISSING (нет `GarageUserProfileScreen` на Web) |
| Long-press list → profile | MISSING (тот же gap) |
| Marketplace disclaimer on thread | LIMIT (не перенесён; niche Android path) |
| Unread decrease after open | зависит от backend mark-read на GET thread — как Android |
| Attachments / WS | вне скоупа |

---

## 6. Сравнение

| Аспект | Android | Web 3.3 | Паритет |
|--------|---------|---------|---------|
| Conversations list + poll | да | да | FULL (core) |
| Thread send/reply/search | да | да | FULL (core) |
| Unread tab badge | да | да | FULL |
| Presence heartbeat | да | да | FULL |
| Profile deep-link | да | нет | MISSING |
| Live auth DM | — | — | NOT TESTED |

---

## 7. Следующий этап

**3.4 Parts ZZap** по `WEB_PARITY_STAGE3_ROADMAP.md`.
