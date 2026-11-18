# CarSoul — Music, Voice & Navigation UX Report

Версия приложения: **2.0.281+371**  
Дата: 2026-11-17 (Europe/Moscow)

## 1. Использованные существующие компоненты

| Область | Компоненты |
|---|---|
| TTS / личность | `CarSpeechService`, `CarSpeechPersonality`, `CarVoiceChoice`, `SpeechTurnPriority` |
| STT | `speech_to_text` на карте и в хабе |
| Чат / интенты | `ChatMessageRouter`, `ChatIntent`, `NavigationVoice` |
| Навигация UI | `MapNavDialog`, `MapComposerBar`, `map_screen.dart` |
| 3D карта | `CarsoulLibreMap`, `DriveCamera`, `RouteRemaining`, `RouteTrafficColors` |
| Позиция | `PhoneFixSource`, `VehiclePosition`, `GeoFix` |

Параллельные TTS/STT-стеки и второй backend routing **не** создавались.

## 2. Изменённые файлы

- `lib/screens/map_screen.dart`
- `lib/screens/main_screen.dart`
- `lib/screens/main_screen_chat.part.dart`
- `lib/navigation/map_nav_dialog.dart`
- `lib/navigation/carsoul_libre_map.dart`
- `lib/navigation/navigation_voice.dart`
- `lib/navigation/route_traffic_colors.dart`
- `lib/services/chat_message_router.dart`
- `android/app/src/main/kotlin/.../MainActivity.kt`
- `android/app/src/main/AndroidManifest.xml`
- `pubspec.yaml`

## 3. Новые файлы

- `android/.../CarsoulMediaSessionBridge.kt` — Method/EventChannel к MediaSession
- `android/.../CarsoulNotificationListener.kt` — доступ к active sessions
- `lib/services/now_playing_media_service.dart`
- `lib/services/voice_action_router.dart`
- `lib/widgets/map_music_mini_player.dart`
- `lib/navigation/route_progress_cursor.dart`
- `docs/CARSOUL_MUSIC_VOICE_NAVIGATION_UX_REPORT.md`

## 4. Управление музыкой

- Источник: **активные Android MediaSession** (Spotify, YouTube Music, Яндекс Музыка и т.д.).
- Нет собственного каталога, скачивания и серверного хранилища треков.
- Мини-плеер встроен в панель маршрута (`MapNavDialog`) и отдельной карточкой, если маршрута нет.
- Пункт «Музыка» в колонке кнопок меню «+».
- Голос/текст: «включи музыку», «пауза», «следующая», «погромче» и т.п. через `VoiceActionRouter`.

## 5. Ограничения Android

1. **Notification Listener** обязателен для `MediaSessionManager.getActiveSessions`. Без разрешения пользователя метаданные и transport controls недоступны — показываем объяснение и системные настройки.
2. Не все плееры отдают title/artist/duration; выдуманные поля не показываем.
3. Управление громкостью — через `AudioManager` (STREAM_MUSIC), не через сессию.
4. Запуск приложения — `getLaunchIntentForPackage`; автоплей после запуска зависит от самого плеера.
5. iOS на этом этапе не реализован (заглушка пустого snapshot).

## 6. Голосовое управление

Цепочка на карте: **STT → VoiceActionRouter → существующий сервис → CarSpeechService → TTS**.

На главной: **ChatMessageRouter.musicControl → NowPlayingMediaService → CarSpeechService**.

Навигационные фразы больше не идут через отдельный `FlutterTts` на карте — используется `CarSpeechService` с голосом/полом выбранного автомобиля и флагом `navigation: true` (`SpeechTurnPriority`).

## 7. Личность автомобиля

- Сохранены `CarVoiceChoice`, gender prefs, Piper/Silero/device маршруты.
- Фразы навигации оформлены от имени машины («Хозяин…», имя из nickname).
- После построения маршрута — предложение музыки, если ничего не играет.

## 8. Почему стрелка смотрела «назад»

В MapLibre Symbol layer по умолчанию `iconRotationAlignment: 'map'`.  
`iconRotate` — азимут относительно **севера карты**, а не экрана.

Ранее вычислялось `heading - mapBearing`. В chase-cam, когда карта уже повёрнута по курсу, это обнуляло поворот иконки относительно севера → стрелка указывала на географический север на экране, а не вперёд по движению (визуально «еду задним ходом»).

**Исправление:** `iconRotate = heading` (абсолютный курс).  
Дополнительно: на скорости &lt; 1.1 м/с курс не обновляем (антишум GPS на месте).

## 9. GPS-интерполяция

- Полужизнь сглаживания ~0.34 с, адаптивная по скорости (быстрее на шоссе, мягче пешком).
- Цель по GPS + экспоненциальное догоняние displayed lat/lon/bearing на тикере.
- Камера follow продолжает идти за сглаженной стрелкой, без рывка на каждом GPS.

Реальные координаты **не** подменяются фиктивными точками плотности.

## 10. Плавное обновление маршрута

- `RouteProgressCursor` не даёт trim откатиться назад из‑за шума GPS.
- `RouteTrafficColors.resetProgress()` при новом/закрытом маршруте.
- Анимация скрытия чипов альтернатив через `AnimatedSize` после подтверждения.

## 11. Двухэтапный выбор маршрута

1. Первый тап — превью геометрии/ETA, панель **остаётся**, индекс «armed».
2. Второй тап по **тому же** варианту — подтверждение, скрытие альтернатив, фокус камеры, голос «Хорошо, хозяин, поедем этим маршрутом…».
3. Тап по другому варианту — снова только превью.
4. Окно 1.8 с убрано: подтверждение не «протухает», пока выбран другой чип.

## 12. Тесты

### Автоматически / статически

- `flutter analyze` по затронутым файлам (ожидаются только ранее существовавшие info/warning).
- Сборка release APK (см. ниже).
- Логика `VoiceActionRouter` / двухэтапного выбора — по коду и ручной трассировке.

### Требует проверки на Android-телефоне

1. Птичка отвечает **своим** голосом на навигацию и музыку.
2. MediaSession: play/pause/next/prev стороннего плеера после выдачи Notification access.
3. Ориентация стрелки и плавность движения/трека в 3D на реальной дороге.
4. Двухэтапный выбор маршрута пальцем.
5. Мини-плеер при блокировке экрана (зависит от OEM/плеера).

**На реальном устройстве в этом прогоне проверка не выполнялась.**

## 13. Оставшиеся ограничения

- Нет Apple Music / VK / Яндекс API-каталогов (по ТЗ на этом этапе).
- Контекстный диалог «а какой второй?» на карте есть; глубокий multi-turn LLM-контекст музыки не расширялся.
- 2D Yandex placemark авто по-прежнему без отдельной навигационной стрелки (3D MapLibre — основной nav arrow).
- Remote verify-скрипт `/tmp/verify_carsoul_release.py` на VPS по-прежнему отсутствует (не связано с этой задачей).
