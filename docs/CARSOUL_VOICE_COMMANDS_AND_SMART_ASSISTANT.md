# CarSoul — Voice Commands & Smart Assistant

**Версия:** 2.0.307+398 · ветка `cursor/voice-intelligence-934b`

## 1. Исходная архитектура (сохранена)

Не создан второй голосовой стек. Расширены существующие:

| Компонент | Роль |
|-----------|------|
| `ChatMessageRouter` + `ChatIntent` | Маршрутизация чата до LLM |
| `VoiceActionRouter` | STT → действия (музыка, навигация, …) |
| `PhoneRouteRecorder` | Запись поездок |
| `SosClient` | SOS |
| `NowPlayingMediaService` | Музыка телефона |
| `NearbyPoiService` + geocode | Организации / бренды |
| `CarCapabilityHintService` | «Что ты умеешь?» |
| `FeatureDiscoveryService` | Одноразовое знакомство с функциями |
| `CarsoulCommandRegistry` | Реестр фраз → экраны/действия |
| MainScreen tabs 0–4 | Hub, карта, сервис, история, экономика |

## 2–3. Реестр функций и команд

Файл: `lib/services/carsoul_command_registry.dart`.

| Feature | Open phrases (примеры) | Handler |
|---------|------------------------|---------|
| Экономика | «открой экономику» | tab 4 |
| Сервис | «открой сервис» | tab 2 |
| История / заказ-наряды | «открой историю» | tab 3 |
| Карта | «открой карту» | tab 1 |
| Сканер чеков | «открой сканер чеков» | tab 4 + текст |
| Настройки | «открой настройки» | `AppSettingsScreen` |
| Поездки | «начни/заверши запись поездки» | `PhoneRouteRecorder` |
| SOS | «вызови SOS» | `SosClient.create` |
| Музыка | существующие фразы | `NowPlayingMediaService` |
| Навигация | «построй маршрут…» | `NavigationTask` + карта |
| POI | «найди АЗС/СТО…» | `NearbyPoiService` / geocode |

## 4–7. Intent / Dispatchers / LLM / TTS

- **Intent:** `CarsoulCommandRegistry` + расширенный `ChatMessageRouter` (SOS → trip → open → explain → прежние маршруты).
- **Navigation dispatcher:** `_goToMainSection` / `_goHomeHub` / `Navigator` → settings.
- **Action dispatcher:** handlers в `main_screen_chat.part.dart` (`_handleVoiceSos`, `_handleVoiceTripRecord`, `_handleVoiceOpenScreen`).
- **LLM/TTS:** без изменений стека; локальные команды не ждут GPT. SOS не проходит через LLM.

## 8–11. Поездки, SOS, музыка, телеметрия

| Область | Статус | Примечание |
|---------|--------|------------|
| Поездки | DONE | Тот же `PhoneRouteRecorder`; повторный старт → «уже записываем» |
| SOS | DONE | Приоритет в router; debounce 45 с; ошибка GPS/API честно |
| Музыка | DONE | Прежний `VoiceActionRouter` + MediaSession |
| Телеметрия | DONE | Прежний `localTelemetry` + open «состояние» |
| Экономика/сервис/чеки | PARTIAL | Открытие экранов DONE; запись через существующий AI/economy entry |
| Feature Discovery | DONE | `FeatureDiscoveryService` — один раз на feature id + редкий nudge |
| Объяснение функций | DONE | `matchExplain` + `appFeaturesReply` |
| POI / звонки / избранное | PARTIAL | Поиск АЗС/СТО/брендов DONE; звонок/избранное — через существующие UI, не новый auto-dial |
| Yandex 2D/3D | DONE | Без изменений в этом релизе (сохранено) |

## 12–16. Организации, контакты, память

- Поиск: `NearbyPoiService` + `BackendGeocodingService` (уже в чате).
- Маршрут до POI: существующие deep-link / карта.
- Автозвонок без подтверждения: **не** реализован (BLOCKED / by design — только штатный UI после выбора).
- Избранные организации голосом: PARTIAL / AUDIT — saved places уже есть на карте.

## 17–19. Безопасность / офлайн / личность

- SOS не ждёт LLM.
- Базовые open/trip/music работают локально.
- Ответы в тоне машины («Хозяин…»).
- Message intelligence isolation (погода ≠ расходы) сохранена.

## 20. Тесты

- `test/carsoul_command_registry_test.dart` — registry + router priority
- Прежние: yandex camera, address cap, message intelligence

Ручная проверка на устройстве: open tabs, trip start/stop, SOS (осторожно), music, «что ты умеешь», discovery после интервала engagement.

## 21. Статусы (честно)

| Пункт мастер-промпта | Статус |
|----------------------|--------|
| A Audit + registry | DONE |
| B Command/Intent/Dispatchers | DONE |
| C Разделы экономика/сервис/чеки | PARTIAL (open + explain; write flows unchanged) |
| D Музыка / навигация / поездки | DONE |
| E SOS / быстрые команды / телеметрия | DONE / PARTIAL (drive sheet open) |
| F Feature Discovery | DONE |
| G Организации / звонки / избранное | PARTIAL |
| H Docs + APK | DONE |

## 22. Сборка

См. `pubspec.yaml` / APK path в отчёте агента после release.
