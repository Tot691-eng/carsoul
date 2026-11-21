# CarSoul — Master Voice Intelligence & Conversation (этап 1)

Дата: 2026-11-21 (Europe/Moscow)

## 1. Исходная проблема

- «Привет» / small-talk открывали Яндекс Музыку.
- В активном music-контексте follow-up принимал почти любую короткую фразу как исполнителя.
- Обращение «Птичка, …» попадало в поисковую строку целиком.
- Обычный разговор терял приоритет относительно Music Handler.

Параллельно: Galileo XS «Птичка» — парковочные пинги каждые ~3 мин сбрасывали jump-streak и не давали принять движение.

## 2. Причина (голос)

1. `_tryHandleHubMusicCommand` / `resolveMusicFollowUp` при `inMusicCtx` вызывали `parseFollowUp` без фильтра small-talk → query=`привет`.
2. В `ChatMessageRouter` музыка стояла **выше** casual greeting.
3. Не было явного `looksLikeGeneralConversation`.

## 3–4. Архитектура

Без нового голосового стека. Расширены:

- `MusicVoiceParse.looksLikeGeneralConversation` / `stripAddressAndPolite`
- `VoiceActionRouter` / hub / map / `ChatMessageRouter` — conversation-first

Схема: STT → norm → (conversation | nav | music | …) → handlers. Разговор — default при низкой уверенности в action.

## 5. Намерения (этап 1)

| Класс | Статус |
|---|---|
| GENERAL_CONVERSATION (привет, как дела, «слушал…») | **DONE** |
| MUSIC_CONTROL (очистка query от обращения) | **DONE** |
| NAV / Places / App / Vehicle / Clarification full | **PARTIAL** (существующее сохранено; deep context — следующий этап) |

## 6–12. Confidence / context / clarifications

Этап 1: детерминированный guard (не LLM). Pending clarification / entity continuation — PARTIAL (уже есть follow-up музыки; общий Conversation Context — дальше).

## 13. Русский

Без изменений стека STT/TTS; ответы по-прежнему через существующий Personality/LLM.

## Тесты

- `test/voice_conversation_first_test.dart`
- regression: `music_voice_query_test`, `nav_vs_music_poi_test`

## XS Птичка (сопутствующий фикс)

- Park ping во время jump-streak **не** сбрасывает серию и не освежает якорь.
- Rebase: wall_age ≥180 с; при speed≥3 и wall_age≥90 — принять движение.
- Выкатано на `carsoul-telemetry` (production).

## Статус

| | |
|---|---|
| **DONE** | Conversation-first guards; music query strip; XS park-ping fix deployed |
| **PARTIAL** | Полный контекстный диалог, clarifications, confidence tiers, docs remaining blocks |
| **BLOCKED** | Road-test голоса на телефоне; живой прогон XS в движении после деплоя — у пользователя |
