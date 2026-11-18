# Car Soul Flutter App

Мобильное приложение Car Soul для iOS и Android.

## 🚀 Быстрый старт

### 1. Установить зависимости

```bash
flutter pub get
```

### 2. Запустить приложение

```bash
flutter run
```

## 📱 Функции

- ✅ Авторизация
- ✅ Выбор автомобиля
- ✅ Чат с AI ассистентом (Yandex GPT)
- ⏭️ Карта (в разработке)
- ⏭️ Сервис (в разработке)
- ⏭️ Экономика (в разработке)
- ⏭️ История (в разработке)

## 🔧 Настройка

### Backend API

URL backend сервера настраивается в `lib/utils/constants.dart`:

```dart
static const String baseUrl = 'http://194.156.116.118:8000';
```

## 📦 Зависимости

- `http` - HTTP клиент
- `provider` - State management
- `shared_preferences` - Локальное хранилище
- `go_router` - Навигация

## 🏗️ Структура проекта

```
lib/
├── main.dart              # Точка входа
├── models/                # Модели данных
├── services/              # Сервисы (API)
├── screens/               # Экраны
├── providers/             # State management
├── widgets/               # Виджеты
└── utils/                 # Утилиты
```

## 📝 TODO

- [ ] Интеграция с Яндекс Картами
- [ ] Голосовые команды
- [ ] SMS отправка
- [ ] Полная интеграция с Cargonomica API
