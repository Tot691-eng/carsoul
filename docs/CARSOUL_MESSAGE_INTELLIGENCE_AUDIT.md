# CarSoul Message Intelligence Audit

Дата: 2026-11-18 (Europe/Moscow)

## Цель

CarSoul — живая цифровая личность автомобиля: понимает состояние, обстановку и историю, но говорит **только то, что уместно сейчас**. Не перечисляет всё, что знает.

Симптом при тестировании: предупреждение о погоде/гололёде заканчивалось фразой про расходы («потратили / за неделю расходов ~7500 ₽»).

---

## 1. Как раньше формировались сообщения

Проактивные реплики собираются на клиенте (`car_soul_flutter`) отдельными builders, затем ставятся в очередь `ProactiveChatDelivery` / push.

| Источник | Сервис / вход | Назначение |
|---|---|---|
| Критическая погода | `CarWeatherEngagementService.peekWeatherAlert` | Гроза, гололёд, ливень, снег, ветер |
| Брифинг «на завтра» | `maybeBuildTomorrowBriefing` | Вечернее окно 18–22 |
| Погодная утилита | `maybeBuildWeatherUtilityHint` | Редкие советы (омывайка, дистанция) |
| Midday «как день» | `CarMiddayStatusService` | Пробег / статус / ориентир ТО |
| Жизнь / сервис / расходы | `CarLifeEngagementService` | Wear, nudges, ask expense data |
| Утро / вечер / good night | `CarRoutineEngagementService` | Ритуалы дня |
| Digest | `CarChatDigestService` | Редкий обзор |
| Вечерний финал | `CarDayCloseService` + main_screen | Итог дня, **здесь расходы уместны** |
| Штрафы / АКБ / эвакуация | background / FCM / voltage alerts | Safety |
| LLM companion / command | `AppContextService` + backend GPT | Полный контекст по запросу пользователя |
| TTS | `CarSpeechService` / NavigationVoice | Озвучка уже собранного текста |

Общий «живой» снимок: `CarLivingContextService.buildLivingContext` (пробег, spend_7d, km_to_service, адрес, погода, …).  
Короткая приписка: `compactLine` → `(до ТО ~N км, за неделю расходов ~M ₽.)`.

Политика частоты: `CarEngagementPolicy` (topic gaps, quiet hours, daily caps).

---

## 2. Причина обнаруженной проблемы

В `CarWeatherEngagementService.peekWeatherAlert` (и аналогично в tomorrow briefing) после погодной фразы **безусловно** дописывался результат:

```dart
CarLivingContextService.compactLine(car:, prefs:)
```

`compactLine` по умолчанию включал:

- `spend_7d_rub` при сумме ≥ 1500 ₽ → «за неделю расходов ~7500 ₽»;
- `km_to_service` при < 3000 км → «до ориентира по ТО ~…».

Итог: гололёд + финансовая сводка в одном сообщении без отдельной причины.  
То же living-append дублировал ТО/траты в midday (хотя midday уже получал `serviceLine` явно).

Это не смешение автомобилей в БД и не баг TTS: один builder склеивал независимые домены.

---

## 3. Какие компоненты проверены

- `lib/services/car_weather_engagement_service.dart`
- `lib/services/car_living_context_service.dart`
- `lib/services/car_midday_status_service.dart`
- `lib/services/car_life_engagement_service.dart`
- `lib/services/car_engagement_policy.dart`
- `lib/services/car_routine_engagement_service.dart`
- `lib/services/car_chat_digest_service.dart`
- `lib/services/app_context_service.dart`
- `lib/services/proactive_gpt_polisher.dart`
- `lib/services/conversation_intelligence.dart`
- `lib/screens/main_screen.dart` (`_maybeAddWeatherEngagementMessage`, enqueue/polish)
- Backend GPT prompts (`yandex_gpt_service.py`) — command/expense paths; не источник этого бага

---

## 4. Найденные ошибки и исправления

| # | Проблема | Исправление |
|---|---|---|
| 1 | Weather alert + living compactLine (расходы/ТО) | Убрана приписка living из `peekWeatherAlert` |
| 2 | Tomorrow briefing + living | Убрана приписка living |
| 3 | Midday + living (дубль ТО + расходы) | Убран append; остаются явные mileage/movement/service |
| 4 | `compactLine` без контроля домена | Добавлен `LivingContextHint` allow-list; пустой allow → null |
| 5 | GPT polish мог размыть границы тем | В `ProactiveGptPolisher` запрет добавлять чужие домены |

Не трогали: API, БД, историю чата, персональность, вечерний финал с расходами (это отдельный сценарий), companion full context для ответов на вопросы пользователя.

---

## 5. Тесты

Файл: `test/message_intelligence_isolation_test.dart`

| Сценарий | Ожидание |
|---|---|
| `compactLine(allow: {})` при spend=7500 и ice snapshot | `null` |
| `compactLine(allow: {spend7d})` | содержит «расход» и 7500, без «ТО» |
| `peekWeatherAlert` при ice_rain + spend 7500 | гололёд/ледяной дождь, **без** «расход»/7500/ТО |

Запуск: `flutter test test/message_intelligence_isolation_test.dart`  
Результат (2026-11-18): **All tests passed** (3/3).

Ручная матрица (после установки APK):

- [ ] Гололёд — только погода/риски вождения  
- [ ] Смена погоды (ливень/снег) — без экономики  
- [ ] Сообщение о расходах / вечерний финал — по-прежнему про траты  
- [ ] Напоминание ТО / wear — без погоды  
- [ ] Штраф / АКБ — без living-приписки  
- [ ] Несколько событий — отдельные сообщения по policy, не один «комбайн»  
- [ ] Два автомобиля — ключи prefs `car_{id}_…`, alerts per carId  

---

## 6. Что осталось

1. **Полный AppContext в LLM companion/command** по-прежнему содержит expenses + weather рядом — это нормально для ответа на вопрос пользователя; риск смешения остаётся, если модель сама «пришьёт» лишнее. Смягчено правилом polish; для companion стоит позже жёстче фильтровать system prompt по intent.
2. **Digest / hub insights** осознанно агрегируют день — не баг, но нужен продуктовый взгляд «не превращать digest в свалку».
3. **Опционально**: callers, которым нужна только сервисная подсказка, должны вызывать `compactLine(allow: {serviceKm})` вместо дефолта с spend.
4. Нет e2e на устройстве в этом прогоне — unit-изоляция покрыта; полевая проверка после обновления APK.

---

## Принцип на будущее

> Сценарий сообщения определяет **допуск фактов**.  
> Living-context — справочник, а не обязательный хвост к каждой реплике.  
> Погода говорит о погоде. Расходы — когда спрашивают или когда закрывают день.  
> CarSoul выбирает *когда / что / зачем*, а не «всё, что знаю».
