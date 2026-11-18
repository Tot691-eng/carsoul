# CarSoul — альтернативные маршруты, автоперестроение и история адресов

**Версия:** 2.0.308+399 · ветка `cursor/nav-alt-reroute-934b`

## 1. Причина исчезновения альтернативных маршрутов

**DONE (диагностика + исправление)**

Альтернативы **не очищались** из `NavigationTask.routes` при выборе маршрута, обновлении ETA, GPS или motion tick.

Причина была в UI-гейте `MapNavDialog`: чипы маршрутов рисовались только при  
`!routeConfirmed && task.routes.isNotEmpty`.  
После двойного тапа / `_confirmNavRoute` флаг `_navRouteConfirmed = true` скрывал чипы, хотя геометрия альтов на карте оставалась.

Исправление:

- чипы доступны при `task.routes.isNotEmpty` в раскрытой панели и после подтверждения;
- выбор во время активной навигации — одно нажатие с `keepConfirmed: true`;
- `_selectNavRoute` больше не обязан сбрасывать confirmed.

Ключевые места: `lib/navigation/map_nav_dialog.dart`, `lib/screens/map_screen.dart` (`_selectNavRoute`, `_onNavRouteChipTap`, `_confirmNavRoute`).

## 2. Постоянное меню альтернатив

**DONE**

| Состояние панели | Поведение |
| --- | --- |
| Свёрнута | ETA / дистанция / цель по активному маршруту |
| Раскрыта | Чипы всех маршрутов + подсказка про тап по линии |

Понятия разделены:

- **доступные** — `NavigationTask.routes`
- **выбранный** — `selectedRouteIndex`
- **активная навигация** — `_navRouteConfirmed`

Сворачивание панели, ETA-тики и 2D/3D не очищают `routes`.

## 3. Выбор маршрута нажатием на линию

**DONE** (Yandex MapKit `PolylineMapObject.onTap` + fallback по геометрии)

- альтернативы: `nav_route_alt_$i`, `consumeTapEvents: true`, `onTap` → `_onAltRoutePolylineTap`
- запасной путь: `onMapTap` / FlutterMap `onTap` → `_nearestAltRouteIndex` (порог ~90 м до сегмента)
- активный маршрут получает основное оформление; прежний становится альтом
- список `routes` не уничтожается

## 4. Автоматический перерасчёт при отклонении

**DONE** (на базе `NavigationMotion.offRoute`)

| Параметр | Значение |
| --- | --- |
| Устойчивое отклонение | ≥ 5 с (`_kOffRouteHold`) |
| Cooldown между запросами | 25 с (`_kRerouteCooldown`) |
| Плохой GPS | `accuracyM > 45` → не считаем отклонением |
| Stale GPS | `_navMotion.gpsStale` → пропуск |
| Ошибка сети/роутинга | прежний маршрут сохраняется, голосовое сообщение |

Только при `_navRouteConfirmed`. После успеха: новые маршруты + альтернативы, confirmed остаётся true.

## 5. История пунктов назначения

**DONE**

- `DestinationHistoryStore` (`SharedPreferences`, ключ на email)
- лимит 15, дедуп по label/координатам
- запись при `_confirmNavRoute` (реальный выбор назначения)
- панель «Последние места» при фокусе композера
- очистка кнопкой «Очистить»
- не смешивается с историей поездок / telemetria tracks

## 6. Быстрые места / избранное

**DONE** (существующий механизм)

Дом / работа / избранное уже в `SavedPlaces` + голосовые «поехали домой» / «на работу» в `map_screen`.  
Отдельная параллельная система адресов не создавалась. История — отдельный слой «недавние».

## 7. Сохранение состояния навигации

**DONE / PARTIAL**

| Событие | Альтернативы | Выбранный маршрут |
| --- | --- | --- |
| Свернуть/раскрыть панель | сохраняются | сохраняется |
| ETA / GPS tick | не пересоздаются | сохраняется |
| 2D/3D | сессия жива | сохраняется |
| Авто-reroute | обновляются новым ответом API | index → 0, confirmed |
| Перезапуск процесса | `NavigationTaskStore` как раньше | **PARTIAL** — confirmed в prefs не сериализовался отдельно |

## 8. UX

**DONE**

- основной маршрут — цветная лента CarSoul
- альты — серо-голубые (`_kNavRouteAltColor`)
- нижняя панель без уничтожения списка после выбора

## 9. Тесты

Автоматические:

- `test/destination_history_store_test.dart`
- `test/nav_alt_route_geometry_test.dart`
- существующие `navigation_*_test.dart`

На устройстве (не в CI):

- тап по серой линии на живой Yandex-карте
- устойчивое отклонение в дороге
- фокус композера → история после перезапуска приложения

## 10. Статусы

| Функция | Статус |
| --- | --- |
| Диагностика исчезновения альтов | DONE |
| Чипы после confirm | DONE |
| Тап по линии (Yandex onTap) | DONE |
| Hit-test fallback | DONE |
| Авто-reroute | DONE |
| История адресов | DONE |
| Дом/работа/избранное | DONE (SavedPlaces) |
| Persist `_navRouteConfirmed` после kill process | PARTIAL / ограничение архитектуры |
| Libre 3D tap по альту | PARTIAL — альты рисуются, hit через общий fallback ограничен API Libre |

## Изменённые файлы

- `lib/navigation/map_nav_dialog.dart`
- `lib/navigation/destination_history_store.dart` *(новый)*
- `lib/screens/map_screen.dart`
- `lib/widgets/map_composer_bar.dart`
- `test/destination_history_store_test.dart`
- `test/nav_alt_route_geometry_test.dart`
- `docs/CARSOUL_NAVIGATION_ALTERNATIVE_ROUTES_AND_REROUTING.md`
- `pubspec.yaml` (версия)
