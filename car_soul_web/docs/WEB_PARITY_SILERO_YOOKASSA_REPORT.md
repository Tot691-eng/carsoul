# WEB — Silero TTS + YooKassa from tariff sheet

**Дата:** 2026-12-04 (Europe/Moscow)  
**Ветка:** `cursor/web-parity-audit-934b`

## Silero TTS
- `ApiClient.listSpeechVoices` / `synthesizeSpeech` → `/ai/voices`, `/ai/speech`
- `CarSpeechWeb` + `WebAudioPlayer` (HTML Audio Blob)
- Hub озвучивает ответы ассистента; mute реально стопит речь
- Если `NEURAL_TTS_ENABLED=false` на сервере → тишина (без fake TTS)

## YooKassa из TariffChangeSheet
- Кнопка **«Оплатить в ЮKassa»** → `createBillingPayment(tariff_key)` + `confirmation_url`
- **«Заявка менеджеру»** сохранена для тарифов с оборудованием/монтажом

## Verify
| Check | Result |
|-------|--------|
| analyze | No issues |
| test | run locally |
| build web --release | run locally |
