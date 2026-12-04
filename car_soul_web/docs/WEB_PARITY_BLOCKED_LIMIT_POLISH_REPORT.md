# WEB_PARITY — BLOCKED scaffold + LIMIT polish

**Дата:** 2026-12-04 (Europe/Moscow)  
**Ветка:** `cursor/web-parity-audit-934b`  
**Scope:** `car_soul_web` only

| ID | Тип | Что сделано |
|----|-----|-------------|
| L1 | LIMIT | Hub TTS mute → честный BROWSER_LIMIT (нет Silero/TTS) |
| L2 | LIMIT | `FreeTierLock` на FAB телематики карты + hint → TrackerBenefits |
| L3 | LIMIT | PartsVocab = полный Android словарь (+ `canonicalQuery`) |
| L4 | LIMIT | Hub intents: documents / routes / scan / repairs / achievements |
| L5 | LIMIT | «Расширенная телематика» реально режет extra sensors на карте |
| B1 | BLOCKED | SOS friends notify switch disabled + WebPush/VAPID copy |
| L6 | LIMIT | Уровень уведомлений гейтит локальные proactive tips |
| L7 | LIMIT | Opt-in «Погода на карте» в Настройках (Open-Meteo) |
| L8 | LIMIT | Footer в documents sheet: in-app only, push BLOCKED |
| L9 | LIMIT | TariffChangeSheet: no live YooKassa; pay via Settings |
| L10 | LIMIT | Proactive tip + voltage prefs; mood only at level=all |
| B2 | BLOCKED | Intro без геозон; Map 3D FAB = BLOCKED MapKit (не toggle) |

## Не делали (по-прежнему BLOCKED / без бэкенда)
WebPush token registration, MapKit/geofence runtime, live YooKassa из sheet, real SMS, Silero TTS, background GPS.
