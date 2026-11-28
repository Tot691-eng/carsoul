/// Константы приложения Car Soul
class AppConstants {
  /// Кандидаты корня API. Сначала имя с сертификатом, затем старый HTTP.
  static const List<String> serverRootCandidates = [
    'https://api.ewaz-m.ru',
    'https://135.106.145.114',
    'http://194-156-116-118.sslip.io',
    'http://194.156.116.118',
  ];

  static const String _prefsServerRootKey = 'api_server_root_v2';

  /// Последний рабочий корень (перезаписывается после успешного /ping).
  static String get baseUrl => serverRootCandidates.first;

  static String normalizeApiBaseUrl(String serverRoot) {
    var b = serverRoot.replaceAll(RegExp(r'/+$'), '');
    if (b.endsWith('/api/v1')) return b;
    if (b.endsWith('/api')) b = b.substring(0, b.length - 4);
    return '$b/api/v1';
  }

  static String get apiBaseUrl => normalizeApiBaseUrl(baseUrl);

  static String get prefsServerRootKey => _prefsServerRootKey;
  
  // API Endpoints
  static String get loginEndpoint => '$apiBaseUrl/auth/login';
  static String get registerEndpoint => '$apiBaseUrl/auth/register';
  static String get carsEndpoint => '$apiBaseUrl/cars';
  static String get aiChatEndpoint => '$apiBaseUrl/ai/chat';
  static String get aiCommandEndpoint => '$apiBaseUrl/ai/command';
  static String get aiTestEndpoint => '$apiBaseUrl/ai/test';

  /// Карта / провайдер тайлов
  static const String mapProviderKey = 'map_provider';
  static const String mapShow3dKey = 'map_show_3d';
  static const String mapProviderOsm = 'osm';
  static const String mapProviderYandex = 'yandex';
  static const String mapProviderTwoGis = '2gis';

  /// true — круглые кнопки «Авто» и «Я» справа от панели; false — слева (удобно для левшей).
  static const String mapCarMeFabRightKey = 'map_car_me_fab_right';
  static const String distanceUseMilesKey = 'distance_use_miles_v1';
  static const String notificationLevelKey = 'app_notification_level_v1';
  static const String notificationLevelAll = 'all';
  static const String notificationLevelMedium = 'medium';
  static const String notificationLevelOff = 'off';

  /// Ключ Raster Tiles API 2ГИС (basemap через flutter_map).
  /// Нативный Flutter SDK (`dgis_mobile_sdk_map`) требует отдельный `dgissdk.key` —
  /// в проекте его нет, поэтому 3D-здания 2ГИС SDK пока не подключены.
  static const String twoGisApiKey = '7134287d-b0c7-4238-beb8-a2214a9213c7';

  /// Ключ для Yandex Tiles.
  /// Если оставить пустым — при выборе Yandex сделаем fallback на OSM.
  static const String yandexTilesApiKey = '41b79029-1641-4f5d-ae1b-920eed6763c7';
  
  // Local Storage Keys
  static const String tokenKey = 'auth_token';
  /// Refresh token для POST /auth/refresh (продление access token).
  static const String refreshTokenKey = 'auth_refresh_token';
  /// Email последнего входа — для ключа кэша машин после перезапуска.
  static const String userEmailKey = 'user_email';
  static const String userPhoneKey = 'user_contact_phone';
  static const String userIdKey = 'user_id';
  static const String selectedCarIdKey = 'selected_car_id';
  /// Первый запуск: три вводных слайда до логина/гаража.
  static const String appIntroCompletedKey = 'app_intro_completed_v1';

  /// Регион поиска ZZap (по геолокации)
  static const String zzapCodeRegionKey = 'zzap_code_region_v1';
  static const String zzapRegionLabelKey = 'zzap_region_label_v1';
  static const String zzapRegionCityKey = 'zzap_region_city_v1';
  static const String zzapRegionCachedAtKey = 'zzap_region_cached_at_v1';
  static const int zzapDefaultCodeRegion = 1;

  /// История чата с ассистентом (локально, по email + id машины). Сбрасывается при выходе из аккаунта.
  static const String chatHistoryPrefix = 'chat_history_v1_';
  /// Сколько последних сообщений хранить (старые отрезаются при сохранении).
  static const int chatHistoryMaxMessages = 250;
  static const String repairsPrefix = 'repairs_car_';
  static const String expensesPrefix = 'expenses_car_';
  static const String refuelsPrefix = 'refuels_car_';

  /// Категории расходов (id для экономики)
  static const List<String> expenseCategoryIds = [
    'fuel', 'insurance', 'parking', 'toll_roads', 'taxes', 'fines', 'wash', 'maintenance',
  ];

  /// Компоненты обслуживания (id для update_service из чата и счётчиков износа)
  static const List<String> serviceComponentIds = [
    'brakes_front', 'brakes_rear', 'brake_discs_front', 'brake_discs_rear',
    'brakes', 'brake_discs', // совместимость со старыми записями
    'brake_fluid', 'oil', 'tires', 'air_filter', 'cabin_filter',
    'fuel_filter', 'spark_plugs', 'atf', 'timing_belt', 'accessory_belt',
    'coolant', 'power_steering', 'wipers', 'battery', 'water_pump', 'alternator',
    'starter', 'shock_absorber', 'wheel_bearing', 'clutch', 'radiator', 'thermostat',
    'oxygen_sensor', 'gasket', 'suspension_arm',
  ];

  /// Ориентировочный интервал замены (км) для расчёта «осталось до замены»
  static const Map<String, int> serviceComponentIntervalKm = {
    'brakes_front': 30000,
    'brakes_rear': 40000,
    'brake_discs_front': 60000,
    'brake_discs_rear': 80000,
    'brakes': 30000,
    'brake_fluid': 40000,
    'oil': 10000,
    'tires': 50000,
    'air_filter': 20000,
    'cabin_filter': 20000,
    'fuel_filter': 30000,
    'spark_plugs': 45000,
    'atf': 60000,
    'timing_belt': 90000,
    'accessory_belt': 90000,
    'coolant': 60000,
    'power_steering': 60000,
    'wipers': 15000,
    'battery': 80000,
    'brake_discs': 60000,
    'water_pump': 90000,
    'alternator': 120000,
    'starter': 150000,
    'shock_absorber': 80000,
    'wheel_bearing': 100000,
    'clutch': 120000,
    'radiator': 150000,
    'thermostat': 100000,
    'oxygen_sensor': 100000,
    'gasket': 100000,
    'suspension_arm': 100000,
  };

  static const String recommendationsDoneSuffix = 'recommendations_done';
  static const String componentMileageSuffix = 'component_mileage';
  static const String componentDateSuffix = 'component_date';
  /// JSON map id→true: замена оценена («не помню»), не жёсткий факт.
  static const String componentEstimatedSuffix = 'component_estimated';
  /// JSON map id→true: слежение за износом компонента отключено (нет узла в авто).
  static const String componentTrackingDisabledSuffix = 'component_tracking_disabled';
  static const String componentNameSuffix = 'component_name';
  static const String componentArticleSuffix = 'component_article';
  /// Пользовательский интервал замены по пробегу (км), JSON map id→int
  static const String componentIntervalKmSuffix = 'component_interval_km';
  /// Пользовательский интервал замены по времени (дни), JSON map id→int
  static const String componentIntervalDaysSuffix = 'component_interval_days';
  static const String avatarSuffix = 'avatar';

  /// Локальный путь к фото аватара (файл в documents), ключ: car_{id}_avatar_photo_path
  static const String avatarPhotoPathSuffix = 'avatar_photo_path';
  /// Персональный мультяшный аватар (mood): car_{id}_cartoon_avatar_mood_{mood}
  static const String cartoonAvatarMoodPrefix = 'cartoon_avatar_mood_';
  static const String cartoonAvatarGeneratedSuffix = 'cartoon_avatar_generated_v1';

  /// Имя владельца из онбординга («Как тебя зовут?»), ключ: car_{id}_owner_name
  static const String ownerNameSuffix = 'owner_name';

  /// Частый опрос телематики в чате (6 с). Если false — раз в 2 мин (экономия батареи и API).
  static const String enhancedTelemetryControlKey = 'app_enhanced_telemetry_control';

  /// Последняя открытая вкладка главного экрана (0..4) — «продолжить с того места».
  static const String lastMainNavIndexKey = 'app_last_main_nav_index';

  /// Пройдено интерактивное обучение по приложению (v3 — хаб без нижней навигации).
  static const String featureTourCompletedKey = 'app_feature_tour_completed_v4';
  /// User id, для которого обучение уже пройдено (новый аккаунт на том же устройстве — снова показать).
  static const String featureTourCompletedUserIdKey = 'app_feature_tour_completed_uid_v2';

  /// Сохранённые места на карте (дом, работа…) — тот же ключ, что в [MapScreen].
  static const String savedPlacesKeyBase = 'map_saved_places';

  /// Polis.online — документация и регистрация партнёра (API v1.0.0).
  static const String polisOnlineTestDocumentationUrl =
      'https://test-api.polis.online/api/documentation#/';
  static const String polisOnlineProdDocumentationUrl =
      'https://api.polis.online/api/documentation#/';
  static const String polisOnlineTestRegistrationUrl =
      'https://test.polis.online/registration';
  static const String polisOnlineProdRegistrationUrl =
      'https://agents.polis.online/registration';
  static const String polisOnlineProdReferralUrl =
      'https://agents.polis.online/referral';

  /// Устарело: форма agents.polis.online/kasko_request только для агентов.
  /// Клиентская заявка КАСКО идёт через POST /support/kasko-request.
  @Deprecated('Use in-app KaskoRequestScreen → backend mid-office email')
  static const String polisKaskoFormUrl =
      'https://agents.polis.online/kasko_request';

  /// Радиус геозоны вокруг сохранённого места (м).
  static const double savedPlaceGeofenceRadiusM = 300;

  /// Типы аватара в чате: default, swallow, horse, cheetah, eagle, wolf, dragon
  static const String avatarDefault = 'default';
  static const String avatarSwallow = 'swallow';
  static const String avatarHorse = 'horse';
  static const String avatarCheetah = 'cheetah';
  static const String avatarEagle = 'eagle';
  static const String avatarWolf = 'wolf';
  static const String avatarDragon = 'dragon';
  static const List<String> avatarTypes = [
    avatarDefault, avatarSwallow, avatarHorse, avatarCheetah,
    avatarEagle, avatarWolf, avatarDragon,
  ];

  /// Опциональные картинки для аватаров. Если для типа задан путь и файл лежит в assets — в чате используется картинка вместо рисованного аватара.
  /// Требования к картинкам: см. assets/avatars/README.md
  static const Map<String, String> avatarAssetPaths = {
    // Пример: раскомментируйте и положите swallow.png в assets/avatars/, добавьте папку в pubspec.yaml:
    // avatarSwallow: 'assets/avatars/swallow.png',
  };

  // App Info — fallback; актуальная версия берётся из PackageInfo (установленный APK).
  static const String appName = 'Car Soul';
  static const String appVersion = '2.0.313';
  static const String appVersionLabel = '2.0.313+404';

  /// Код продукта для заголовка X-Product (фильтр car.apps на бэкенде).
  /// Сборка Motorheart: `--dart-define=CARSOUL_PRODUCT=motorheart`
  /// Сборка ГдеМоя: `--dart-define=CARSOUL_PRODUCT=gdemoya`
  static const String productCode = String.fromEnvironment(
    'CARSOUL_PRODUCT',
    defaultValue: 'carsoul',
  );

  /// Публичная beta / продажи: опрос тестировщиков в настройках.
  /// Недоработки (гараж и т.п.) управляются флагом preview_whitelist с сервера.
  static const bool publicBetaRelease = true;

  /// «Заправки» в панели «Давай экономить» — доступны всем.
  static const bool showEconomyFuelDeals = true;

  /// Ссылка на Google Form для тестировщиков (пусто — покажем подсказку в приложении).
  static const String betaTesterSurveyUrl = '';

  /// Короткий слоган для «Поделиться» и описаний.
  static const String productTagline =
      'CarSoul — автомобиль который заговорил.';

  /// Запасная страница оплаты, если сервер не прислал свою ссылку.
  /// Основной путь: create-payment в приложении → confirmation_url ЮKassa.
  static const String subscriptionPayLandingUrl =
      'https://api.ewaz-m.ru/api/v1/billing/pay';

  /// Отложенное открытие вкладки после tap по push.
  static const String pushPendingOpenTabKey = 'push_pending_open_tab_v1';
  static const String pushPendingCarIdKey = 'push_pending_car_id_v1';
  /// Текст из пуша, который нужно показать в чате при открытии.
  static const String pushPendingChatBodyKey = 'push_pending_chat_body_v1';
  static const String pushPendingRouteKey = 'push_pending_route_v1';
  static const String pushPendingNoticeKey = 'push_pending_notice_v1';

  static const String subscriptionStatusKey = 'subscription_status_v1';
  static const String subscriptionDaysLeftKey = 'subscription_days_left_v1';
  static const String subscriptionActiveKey = 'subscription_active_v1';
  static const String subscriptionBlockedKey = 'subscription_blocked_v1';
  static const String subscriptionPaidUntilKey = 'subscription_paid_until_v1';
  static const String subscriptionPayUrlKey = 'subscription_pay_url_v1';
  static const String subscriptionAmountKey = 'subscription_amount_v1';
  static const String subscriptionTariffKeyKey = 'subscription_tariff_key_v1';
  static const String subscriptionTariffNameKey = 'subscription_tariff_name_v1';
  /// Последний платёж ЮKassa — чтобы после возврата из браузера дотянуть статус, если webhook не дошёл.
  static const String lastYookassaPaymentIdKey = 'last_yookassa_payment_id_v1';

  /// Фаза 4: ссылки для запуска
  static const String supportEmail = 'carsoul@ewaz-m.ru';
  /// Email для отзывов и сообщения о проблемах
  static const String feedbackEmail = 'carsoul@ewaz-m.ru';
  /// Публичная политика для Play Data safety. Пусто = только in-app экран.
  static const String privacyPolicyUrl = 'https://carsoul.app/privacy';
  static const String appStoreUrl = '';
  /// После публикации заменить на реальный listing URL.
  static const String playStoreUrl =
      'https://play.google.com/store/apps/details?id=ru.carsoul.app';

  /// Deep-link базы (лендинг / веб пока может редиректить на APK).
  static const String garagePostShareBaseUrl = 'https://carsoul.app/p';
  static const String garageListingShareBaseUrl = 'https://carsoul.app/l';

  /// Страница скачивания: открывается в браузере и сразу отдаёт APK.
  static const String appDownloadPageUrl =
      'https://api.ewaz-m.ru/download/';

  /// Подпись ссылки в UI / на странице скачивания.
  static const String appDownloadLinkLabel = 'Скачать приложение Car Soul';

  /// Для шаринга — страница download.html (не сырой .apk и не carsoul.app).
  static const String appLandingUrl = appDownloadPageUrl;

  /// Официальная ссылка на APK (стабильный ключ) — обновления в приложении.
  static const String appDownloadUrl =
      'https://api.ewaz-m.ru/download/CarSoul.apk';

  /// API-редирект на тот же файл (если где-то осталась старая ссылка).
  static const String appDownloadApiRedirectUrl =
      'https://api.ewaz-m.ru/api/v1/app/apk';

  /// Манифест последней версии (build / notes) для индикатора обновления.
  static const String appVersionInfoUrl =
      'https://api.ewaz-m.ru/download/version.json';

  /// Старый манифест в Object Storage. Проверяем, если основной адрес молчит.
  static const String appVersionInfoFallbackUrl =
      'https://carsoul-garage.storage.yandexcloud.net/garage/landing/apk/version.json';

  /// Совместимость со старым именем константы.
  static String get appDownloadTestUrl => appDownloadUrl;

  static String garagePostShareUrl(String postId) =>
      '$garagePostShareBaseUrl/${Uri.encodeComponent(postId)}';

  static String garageListingShareUrl(String listingId) =>
      '$garageListingShareBaseUrl/${Uri.encodeComponent(listingId)}';

  /// Приглашение в приложение (WhatsApp / SMS / контакты).
  static String appInviteShareText({String? contactName}) {
    final buf = StringBuffer();
    final name = (contactName ?? '').trim();
    if (name.isNotEmpty) {
      buf.writeln('Привет, $name!');
    } else {
      buf.writeln('Привет!');
    }
    buf.writeln();
    buf.writeln(
      'Попробуй Car Soul — приложение про авто, гараж, ленту и друзей.',
    );
    buf.writeln('$appDownloadLinkLabel:');
    buf.write(_publicInstallUrl(preferLanding: true));
    return buf.toString();
  }

  /// «Поделиться приложением» из настроек.
  static String appSharePromoText() {
    final buf = StringBuffer();
    buf.writeln(productTagline);
    buf.writeln();
    buf.writeln('$appDownloadLinkLabel:');
    buf.write(_publicInstallUrl());
    return buf.toString();
  }

  /// Play → listing; sideload → APK или страница скачивания.
  static String _publicInstallUrl({bool preferLanding = false}) {
    const dist =
        String.fromEnvironment('CARSOUL_DIST', defaultValue: 'sideload');
    if (dist == 'play' && playStoreUrl.trim().isNotEmpty) {
      return playStoreUrl;
    }
    return preferLanding ? appDownloadPageUrl : appDownloadUrl;
  }

  /// Текст для внешнего шаринга поста (WhatsApp и т.п.).
  static String garagePostExternalShareText({
    required String postId,
    String? description,
  }) {
    final buf = StringBuffer();
    final desc = (description ?? '').trim();
    if (desc.isNotEmpty) {
      buf.writeln(desc);
      buf.writeln();
    }
    buf.writeln('Смотри пост в Car Soul:');
    buf.writeln(garagePostShareUrl(postId));
    buf.writeln();
    buf.writeln('Ещё нет приложения? $appDownloadLinkLabel:');
    buf.write(appDownloadPageUrl);
    return buf.toString();
  }

  /// Текст для внешнего шаринга товара / объявления.
  static String garageListingExternalShareText({
    required String listingId,
    required String title,
    String? priceLabel,
    String? description,
  }) {
    final buf = StringBuffer();
    final t = title.trim();
    if (t.isNotEmpty) buf.writeln(t);
    final price = (priceLabel ?? '').trim();
    if (price.isNotEmpty) buf.writeln(price);
    final desc = (description ?? '').trim();
    if (desc.isNotEmpty) {
      if (buf.isNotEmpty) buf.writeln();
      buf.writeln(desc.length > 200 ? '${desc.substring(0, 197)}…' : desc);
    }
    if (buf.isNotEmpty) buf.writeln();
    buf.writeln('Смотри объявление в Car Soul:');
    buf.writeln(garageListingShareUrl(listingId));
    buf.writeln();
    buf.writeln('Ещё нет приложения? $appDownloadLinkLabel:');
    buf.write(appDownloadPageUrl);
    return buf.toString();
  }

  /// Текст сообщения в чат Car Soul при шаринге друзьям.
  static String garagePostChatShareText({
    required String postId,
    String? description,
  }) {
    final buf = StringBuffer();
    buf.writeln('Посмотри пост в Car Soul:');
    buf.writeln(garagePostShareUrl(postId));
    final desc = (description ?? '').trim();
    if (desc.isNotEmpty) {
      buf.writeln();
      buf.write(desc.length > 160 ? '${desc.substring(0, 157)}…' : desc);
    }
    return buf.toString();
  }

  static String garageListingChatShareText({
    required String listingId,
    required String title,
    String? priceLabel,
  }) {
    final buf = StringBuffer();
    buf.writeln('Посмотри объявление в Car Soul:');
    final t = title.trim();
    if (t.isNotEmpty) buf.writeln(t);
    final price = (priceLabel ?? '').trim();
    if (price.isNotEmpty) buf.writeln(price);
    buf.writeln(garageListingShareUrl(listingId));
    return buf.toString();
  }
}
