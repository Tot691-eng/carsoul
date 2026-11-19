# CarSoul — Battery, Live Chat Line & Proactive Intelligence

**Версия:** 2.0.311+402 · ветка `cursor/battery-chat-proactive-934b`

## 1. Энергопотребление — подтверждённые причины

| # | Находка | Статус |
| --- | --- | --- |
| 1 | `NavigationMotion` крутил `scheduleFrameCallback` **бесконечно**, пока `_running`, даже на стоянке | **DONE** — кадры только пока `_needsAnimation` |
| 2 | `PhoneFixSource`: `bestForNavigation` + `distanceFilter: 3` | **DONE** → `high` + 5 м |
| 3 | Компас: Timer 80 мс всегда | **DONE** → 200 мс, стоп если invisible |
| 4 | Personality/news timers в фоне | **DONE** — gate `TelemetryPollGate.appInForeground` |
| 5 | Libre smooth-ticker на IndexedStack keep-alive | **DONE** — `mapActive` pause |
| 6 | Nav GPS→motion→UI при скрытой карте (+ запись) | **DONE** — early `!widget.active` |
| 7 | Hub voice wave 60fps off-tab | **DONE** — `TickerMode` на хабе |
| 8 | Компас при `!map.active` | **DONE** — `visible: widget.active` |

Follow-up engagement (аудит chat line):

| # | Находка | Статус |
| --- | --- | --- |
| E1 | Personality stamp до доставки | **DONE** — `commitPersonalityPing` после send |
| E2 | Evening blocked без telemetry ts | **DONE** — `ts == null` → OK |

Не утверждаем численное снижение мА·ч без замера на устройстве.

### Ложные тревоги / уже было ок

- GPS на вкладке карты: `setWanted` уже учитывает `widget.active`.
- Motion `stop()` при уходе с вкладки карты — уже было.
- Запись поездок / SOS не отключались.

## 2. Главная строка (карточка на Home Hub)

### Причина

`_MessageCard` крутил тексты в порядке: **alert → feeling (presence) → chat**.  
Общее «настроение» перекрывало последнее сообщение диалога; ротация раз в минуту возвращала feeling снова и снова.

### Исправление (**DONE**)

Приоритет: **alert → chatText → feeling → extras**.  
Новый ответ чата держится ~4 мин без ухода на feeling.

## 3. Проактивность

### Причина

`CarEngagementPolicy.markSent` для **routineMorning** сжигал `daily_fact` → после «доброе утро» почти все casual-сообщения блокировались на сутки.  
`maxContentPerDaySteady = 1` и `maxContentPerDayFor` игнорировал возраст пользователя.

### Исправление (**DONE**)

- Routine не сжигает daily-fact.
- Content cap: 3 / 2 / 2 по возрасту (дни 0–3 / 4–7 / steady).
- Чуть чаще news / travel / personality / weather интервалы.
- Критические алерты без изменений.

Целевая модель: **1–3 полезных** инициативы в день при наличии повода, не спам.

## 4. Адаптивная активность (через Engagement Policy)

| Режим | Когда | Поведение |
| --- | --- | --- |
| Тишина | нет повода / notif off / quiet caps | не шлём casual |
| Спокойная | есть погода/news/travel/personality | 1–3/день, gap 3–5 мин |
| Повышенное | первые дни, погодные советы | content cap 3, shorter intervals |
| Критическое | alertWeather / алармы телеметрии | без daily-fact, без content cap |

## 5. Push

**AUDIT ONLY / PARTIAL** — FCM-пайплайн не переписывался.  
Ограничения Engagement влияют на то, *что* попадает в чат (и далее в push).  
Отдельная верификация доставки на устройстве не выполнялась в этом прогоне.

## 6. Диагностика батареи

`lib/utils/power_diagnostics.dart` — счётчики GPS-слушателей, GPS-fix, motion wake/frame/idle (только `kDebugMode`, без координат).

## 7. Тесты (прогон 2026-11-19, Europe/Moscow)

**PASS:** `car_engagement_policy_test`, `navigation_motion_idle_frames_test`, `route_progress_fraction_test`, `route_remaining_test`.

`flutter analyze` по затронутым файлам: только ранее существовавшие info/warning в `main_screen` / `home_hub_view` (unused elements) — новых ошибок в motion/GPS/engagement/PowerDiag нет.

**Release APK:** `2.0.311+402` собран и выложен (S3 + `api.ewaz-m.ru/download`); включает follow-up по аудитам battery + chat/engagement.

## 8. Ограничения

- Нет системного battery profiler в CI — **не утверждаем** снижение мА·ч.
- Проактивность зависит от доступных данных (погода/телеметрия/новости).
- Push FCM на реальном устройстве — проверить вручную.
- `git push` на GitHub с этой машины: **BLOCKED** (нет интерактивных credentials / token).

## Изменённые файлы

- `lib/navigation/navigation_motion.dart`
- `lib/navigation/phone_fix_source.dart`
- `lib/services/car_engagement_policy.dart`
- `lib/utils/power_diagnostics.dart`
- `lib/widgets/home_hub_view.dart`
- `lib/widgets/map_compass_button.dart`
- `lib/screens/main_screen.dart`
- `test/car_engagement_policy_test.dart`
- `test/navigation_motion_idle_frames_test.dart`
- `docs/CARSOUL_BATTERY_CHAT_AND_PROACTIVE_INTELLIGENCE.md`
- `pubspec.yaml` / `lib/utils/constants.dart`
