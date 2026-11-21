# CarSoul — Master Voice Intelligence & Conversation

Дата обновления: 2026-11-21 (Europe/Moscow)

## Этап 1 — conversation-first (DONE)

- «Привет» / small-talk не уходят в Яндекс Музыку.
- `MusicVoiceParse.looksLikeGeneralConversation` + guards в hub / map / `ChatMessageRouter`.
- Обращение «Птичка» снимается из music query.
- Сопутствующий фикс Galileo XS park-ping на telemetry.

## Этап 2 — контекст, уточнения, confidence (DONE в коде)

Без второго голосового стека. Добавлено поверх существующих роутеров:

| Файл | Роль |
|---|---|
| `voice_dialog_context.dart` | Pending-уточнение в памяти (TTL 2 мин) |
| `voice_intent_resolver.dart` | Confidence + clarification + продолжение слота |
| hub / chat / map | Озвучка уточнения, cancel, fill pending |

### Поведение

| Фраза | Результат |
|---|---|
| «Включи что-нибудь» | Уточнение: исполнитель / трек / жанр |
| «Rammstein» после уточнения | `musicPlayQuery` (high) |
| «Найди Рамштайн» | Уточнение: музыка или информация |
| «музыку» / «расскажи» | play query / rewrite в AI |
| «Найди что-нибудь» | Уточнение объекта на карте → «кафе» = navigationAsk |
| «Отмена» при pending | Сброс слота |
| «Привет» при pending | Смена темы → conversation |
| «Включи музыку» | По-прежнему `musicOpen` (этап 1) |

### Confidence

- **high** — явные SOS/trip/cancel/play query с именем / greeting
- **medium** — vague → clarification; bare music open
- **low** — fallback в conversation

### Тесты

- `test/voice_intent_resolver_test.dart`
- regression: `voice_conversation_first_test.dart`

## Статус

| | |
|---|---|
| **DONE** | Этап 1 conversation-first; этап 2 pending/clarification/confidence; XS park-ping |
| **PARTIAL** | Глубокий multi-turn «а вчера?» через полный entity graph; LLM-confidence |
| **BLOCKED** | Road-test голоса на устройстве; живой прогон XS в движении — у пользователя |

## APK

Целевая сборка этапа 2: **2.0.325+416**.
