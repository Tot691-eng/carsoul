import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../local_store.dart';
import '../map_tiles.dart';
import '../services/feature_tour_service.dart';
import '../services/web_push_service.dart';
import '../session.dart';
import '../theme_controller.dart';
import '../ui/hub_theme.dart';
import '../utils/feature_flags.dart';
import 'forgot_password_screen.dart';
import 'privacy_policy_screen.dart';
import 'tracker_benefits_screen.dart';
import 'user_account_screen.dart';

/// Настройки приложения — структура секций как Android AppSettingsScreen.
class AppSettingsScreen extends StatefulWidget {
  const AppSettingsScreen({super.key});

  @override
  State<AppSettingsScreen> createState() => _AppSettingsScreenState();
}

class _AppSettingsScreenState extends State<AppSettingsScreen>
    with WidgetsBindingObserver {
  String _mapProvider = MapTiles.yandex;
  bool _fabRight = false;
  bool _enhancedTelemetry = true;
  String _notifLevel = 'all';
  bool _mapWeatherOptIn = false;
  bool _sosFriendNotify = true;
  bool _webPushOn = false;
  bool _webPushServer = false;
  bool _webPushBusy = false;
  String _webPushHint = '';
  List<Map<String, dynamic>> _sosContacts = const [];
  bool _prefsReady = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _loadPrefs();
      if (!mounted) return;
      unawaited(context.read<Session>().refreshMe());
      unawaited(_syncPaymentSilent());
      unawaited(_refreshWebPushStatus());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_syncPaymentSilent());
      unawaited(context.read<Session>().refreshMe());
    }
  }

  Future<void> _loadPrefs() async {
    final map = await LocalStore.loadMapProvider();
    final fab = await LocalStore.loadMapFabRight();
    final tel = await LocalStore.loadEnhancedTelemetry();
    final notif = await LocalStore.loadNotificationLevel();
    final weather = await LocalStore.loadMapWeatherOptIn();
    final sosNotify = await LocalStore.loadSosFriendNotify();
    final webPush = await LocalStore.loadWebPushEnabled();
    final contacts = await LocalStore.loadSosContacts();
    if (!mounted) return;
    setState(() {
      _mapProvider = MapTiles.labels.containsKey(map) ? map : MapTiles.yandex;
      _fabRight = fab;
      _enhancedTelemetry = tel;
      _notifLevel = notif;
      _mapWeatherOptIn = weather;
      _sosFriendNotify = sosNotify;
      _webPushOn = webPush;
      _sosContacts = contacts;
      _prefsReady = true;
    });
  }

  Future<void> _refreshWebPushStatus() async {
    final session = context.read<Session>();
    final st = await WebPushService.instance.status(session.api);
    if (!mounted) return;
    setState(() {
      _webPushServer = st.serverEnabled;
      _webPushOn = st.localEnabled;
      _webPushHint = st.serverEnabled
          ? (WebPushService.instance.isSupported
              ? 'Сервер готов (VAPID). Включите, чтобы получать SOS/алерты во вкладке.'
              : 'BROWSER_LIMIT: PushManager недоступен в этом браузере.')
          : 'Сервер: WEBPUSH_ENABLED=false или нет VAPID-ключей.';
    });
  }

  Future<void> _toggleWebPush(bool on) async {
    if (_webPushBusy) return;
    setState(() => _webPushBusy = true);
    final session = context.read<Session>();
    try {
      final msg = on
          ? await WebPushService.instance.enable(session.api)
          : await WebPushService.instance.disable(session.api);
      if (!mounted) return;
      if (on && msg != 'ok') {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
        setState(() {
          _webPushOn = false;
          _webPushBusy = false;
        });
        return;
      }
      setState(() {
        _webPushOn = on;
        _webPushBusy = false;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Web Push: $e')),
      );
      setState(() => _webPushBusy = false);
    }
  }

  Future<void> _syncPaymentSilent() async {
    final session = context.read<Session>();
    try {
      final id = await LocalStore.loadLastYookassaPaymentId();
      await session.api.syncBillingPayment(paymentId: id);
      await session.refreshMe();
    } catch (_) {}
  }

  Future<void> _openPay() async {
    final session = context.read<Session>();
    final me = session.me ?? {};
    final tariffKey = (me['tariff_key'] ?? me['subscription_tariff_key'] ?? '')
        .toString()
        .trim();
    try {
      final data = await session.api.createBillingPayment(
        tariffKey: tariffKey.isEmpty ? null : tariffKey,
      );
      final paymentId =
          (data['payment_id'] ?? data['id'] ?? '').toString().trim();
      if (paymentId.isNotEmpty) {
        await LocalStore.saveLastYookassaPaymentId(paymentId);
      }
      final url = (data['confirmation_url'] ?? '').toString().trim();
      if (url.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Сервер не вернул ссылку оплаты')),
        );
        return;
      }
      final ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось открыть оплату ЮKassa')),
        );
      } else {
        unawaited(_syncPaymentSilent());
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Оплата: $e')),
      );
    }
  }

  Future<void> _changePassword() async {
    final current = TextEditingController();
    final next = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Сменить пароль'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: current,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Текущий пароль',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: next,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Новый пароль',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<Session>().api.changePassword(
            currentPassword: current.text,
            newPassword: next.text,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Пароль изменён')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }

  Future<void> _sendFeedback() async {
    final body = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Сообщить о проблеме'),
        content: TextField(
          controller: body,
          maxLines: 5,
          decoration: const InputDecoration(
            hintText: 'Опишите проблему…',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Отправить'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final text = body.text.trim();
    if (text.isEmpty) return;
    try {
      await context.read<Session>().api.sendSupportMessage(
            kind: 'bug',
            subject: 'Проблема Car Soul Web',
            body: text,
            appVersion: '1.0.12',
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сообщение отправлено')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Не удалось через API. Напишите на carsoul@ewaz-m.ru\n$e',
          ),
        ),
      );
    }
  }

  Future<void> _editSosContacts() async {
    final list = List<Map<String, dynamic>>.from(_sosContacts);
    while (list.length < 3) {
      list.add({'name': '', 'phone': ''});
    }
    final nameCs = list.map((e) => TextEditingController(text: '${e['name'] ?? ''}')).toList();
    final phoneCs = list.map((e) => TextEditingController(text: '${e['phone'] ?? ''}')).toList();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Контакты SOS'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'До 3 номеров (локально на устройстве, как Android).',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < 3; i++) ...[
                TextField(
                  controller: nameCs[i],
                  decoration: InputDecoration(
                    labelText: 'Имя ${i + 1}',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: phoneCs[i],
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'Телефон ${i + 1}',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    if (saved != true || !mounted) return;
    final out = <Map<String, dynamic>>[];
    for (var i = 0; i < 3; i++) {
      final n = nameCs[i].text.trim();
      final p = phoneCs[i].text.trim();
      if (n.isEmpty && p.isEmpty) continue;
      out.add({'name': n, 'phone': p});
    }
    await LocalStore.saveSosContacts(out);
    setState(() => _sosContacts = out);
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 8),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: HubTheme.mutedTextOf(context),
          ),
        ),
      );

  Widget _card({required List<Widget> children}) => Card(
        margin: EdgeInsets.zero,
        child: Column(children: children),
      );

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final themeCtrl = context.watch<ThemeController>();
    final me = session.me ?? const <String, dynamic>{};
    final email = (me['email'] ?? '').toString();

    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.primary,
        foregroundColor: Colors.white,
        title: const Text('Настройки приложения'),
      ),
      body: !_prefsReady
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _section('Подписка'),
                _SubscriptionCard(me: me, onPay: _openPay, onRefresh: () async {
                  await _syncPaymentSilent();
                  await session.refreshMe();
                }),
                const SizedBox(height: 16),
                _section('Профиль'),
                _card(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.person_outline),
                      title: const Text('Аккаунт'),
                      subtitle: Text(
                        email.isEmpty ? 'Имя, ник, фото, приватность' : email,
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const UserAccountScreen(),
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _section('Внешний вид'),
                _card(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.brightness_6_outlined),
                      title: const Text('Тема'),
                      subtitle: DropdownButtonHideUnderline(
                        child: DropdownButton<ThemeMode>(
                          isExpanded: true,
                          value: themeCtrl.mode,
                          items: const [
                            DropdownMenuItem(
                              value: ThemeMode.system,
                              child: Text('Как в системе'),
                            ),
                            DropdownMenuItem(
                              value: ThemeMode.light,
                              child: Text('Светлая'),
                            ),
                            DropdownMenuItem(
                              value: ThemeMode.dark,
                              child: Text('Тёмная'),
                            ),
                          ],
                          onChanged: (m) {
                            if (m != null) themeCtrl.setMode(m);
                          },
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _section('Голос'),
                _card(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.record_voice_over_outlined),
                      title: const Text('Голосовой помощник'),
                      subtitle: Text(
                        FeatureFlags.webSpeechSttAvailable
                            ? 'STT: Web Speech API (Chrome/Edge, HTTPS). '
                                'TTS: Silero через POST /ai/speech '
                                '(нужен NEURAL_TTS_ENABLED на сервере).'
                            : 'BROWSER_LIMIT: Web Speech STT недоступен здесь — '
                                'пишите в чат. TTS: Silero /ai/speech при '
                                'включённом NEURAL_TTS на сервере.',
                        style: TextStyle(
                          color: HubTheme.mutedTextOf(context),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _section('Карта'),
                _card(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.map_outlined),
                      title: const Text('Провайдер карты'),
                      subtitle: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: _mapProvider,
                          items: [
                            for (final e in MapTiles.labels.entries)
                              DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value),
                              ),
                          ],
                          onChanged: (v) async {
                            if (v == null) return;
                            final messenger = ScaffoldMessenger.of(context);
                            await LocalStore.saveMapProvider(v);
                            if (!mounted) return;
                            setState(() => _mapProvider = v);
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Карта: ${MapTiles.labels[v]}. '
                                  'Откройте карту заново, чтобы применить слой.',
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.swap_horiz),
                      title: const Text('Кнопки под правую руку'),
                      subtitle: Text(
                        _fabRight
                            ? 'Карта и строка — справа'
                            : 'Карта и строка — слева',
                      ),
                      value: _fabRight,
                      onChanged: (v) async {
                        await LocalStore.saveMapFabRight(v);
                        setState(() => _fabRight = v);
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.threed_rotation),
                      title: const Text('3D карта'),
                      subtitle: Text(
                        'BLOCKED: Native MapKit 3D в браузере недоступен '
                        '(только raster-тайлы).',
                        style: TextStyle(
                          color: HubTheme.mutedTextOf(context),
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.radar_outlined),
                      title: const Text('Геозоны мест'),
                      subtitle: Text(
                        '300 м / dwell 180 с по GPS трекера, пока вкладка открыта. '
                        'Фоновый phone GPS — BROWSER_LIMIT.',
                        style: TextStyle(
                          color: HubTheme.mutedTextOf(context),
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.wb_cloudy_outlined),
                      title: const Text('Погода на карте'),
                      subtitle: Text(
                        'Open-Meteo по координатам трекера. Без координат — LIMIT.',
                        style: TextStyle(
                          color: HubTheme.mutedTextOf(context),
                          fontSize: 13,
                        ),
                      ),
                      value: _mapWeatherOptIn,
                      onChanged: (v) async {
                        await LocalStore.saveMapWeatherOptIn(v);
                        setState(() => _mapWeatherOptIn = v);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _section('Чат и телематика'),
                _card(
                  children: [
                    SwitchListTile(
                      secondary: const Icon(Icons.sensors),
                      title: const Text('Расширенная телематика'),
                      subtitle: const Text(
                        'Доп. датчики на карте (выкл. — только базовые строки)',
                      ),
                      value: _enhancedTelemetry,
                      onChanged: (v) async {
                        await LocalStore.saveEnhancedTelemetry(v);
                        setState(() => _enhancedTelemetry = v);
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.notifications_active_outlined),
                      title: const Text('Уровень уведомлений'),
                      subtitle: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: _notifLevel,
                          items: const [
                            DropdownMenuItem(
                              value: 'all',
                              child: Text('Все (локальные подсказки)'),
                            ),
                            DropdownMenuItem(
                              value: 'medium',
                              child: Text('Важные (сервис/документы)'),
                            ),
                            DropdownMenuItem(
                              value: 'off',
                              child: Text('Выкл. локальные подсказки'),
                            ),
                          ],
                          onChanged: (v) async {
                            if (v == null) return;
                            await LocalStore.saveNotificationLevel(v);
                            setState(() => _notifLevel = v);
                          },
                        ),
                      ),
                    ),
                    SwitchListTile(
                      secondary: const Icon(Icons.notifications_outlined),
                      title: const Text('Web Push (браузер)'),
                      subtitle: Text(
                        _webPushHint.isEmpty
                            ? 'VAPID-подписка для SOS и телематики'
                            : _webPushHint,
                        style: TextStyle(
                          color: HubTheme.mutedTextOf(context),
                          fontSize: 13,
                        ),
                      ),
                      value: _webPushOn && _webPushServer,
                      onChanged: (!_webPushServer ||
                              !WebPushService.instance.isSupported ||
                              _webPushBusy)
                          ? null
                          : _toggleWebPush,
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Text(
                        'Уровень выше — локальные подсказки Hub. '
                        'Web Push — отдельная подписка (не FCM). '
                        'Без HTTPS / разрешения браузера push не доставится.',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: HubTheme.mutedTextOf(context),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.emergency_outlined),
                      title: const Text('Уведомления друзей о SOS'),
                      subtitle: Text(
                        'Сервер шлёт FCM + WebPush принятым друзьям. '
                        'Контакты ниже — SMS-шлюз / sms: / tel:.',
                        style: TextStyle(
                          color: HubTheme.mutedTextOf(context),
                          fontSize: 13,
                        ),
                      ),
                      value: _sosFriendNotify,
                      onChanged: (v) async {
                        await LocalStore.saveSosFriendNotify(v);
                        setState(() => _sosFriendNotify = v);
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.contact_phone_outlined),
                      title: const Text('Экстренные контакты SOS'),
                      subtitle: Text(
                        _sosContacts.isEmpty
                            ? 'Не заданы'
                            : '${_sosContacts.length} контакт(ов)',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _editSosContacts,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _section('Аккаунт'),
                _card(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.lock_outline),
                      title: const Text('Сменить пароль'),
                      onTap: _changePassword,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.password_outlined),
                      title: const Text('Восстановить пароль'),
                      subtitle: const Text('Код придёт на email'),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ForgotPasswordScreen(
                              initialEmail: email,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _section('Обратная связь'),
                _card(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.bug_report_outlined),
                      title: const Text('Сообщить о проблеме'),
                      onTap: _sendFeedback,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _section('Поддержка'),
                _card(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.privacy_tip_outlined),
                      title: const Text('Политика конфиденциальности'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const PrivacyPolicyScreen(),
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _section('О приложении'),
                _card(
                  children: [
                    const ListTile(
                      leading: Icon(Icons.info_outline),
                      title: Text('Car Soul Web'),
                      subtitle: Text('Версия 1.0.12 · Stage 3.2'),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.school_outlined),
                      title: const Text('Показать подсказки'),
                      subtitle: const Text('Пройти обучение хаба снова'),
                      onTap: () async {
                        await FeatureTourService.reset();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Тур сброшен — откройте хаб, чтобы пройти снова',
                            ),
                          ),
                        );
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(
                        Icons.logout_rounded,
                        color: Theme.of(context).colorScheme.error,
                      ),
                      title: Text(
                        'Выйти',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                      onTap: () async {
                        await session.logout();
                        if (!context.mounted) return;
                        Navigator.of(context).popUntil((r) => r.isFirst);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            ),
    );
  }
}

class _SubscriptionCard extends StatelessWidget {
  const _SubscriptionCard({
    required this.me,
    required this.onPay,
    required this.onRefresh,
  });

  final Map<String, dynamic> me;
  final VoidCallback onPay;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final status = (me['subscription_status'] ?? me['status'] ?? '')
        .toString()
        .trim();
    final active = me['subscription_is_active'] == true ||
        status == 'active' ||
        status == 'admin' ||
        status == 'free' ||
        status == 'expiring';
    final blocked = me['subscription_is_blocked'] == true || status == 'expired';
    final days = me['subscription_days_left'];
    final tariff = (me['tariff_name'] ?? me['subscription_tariff_name'] ?? '')
        .toString()
        .trim();
    final isFree = status == 'free' ||
        (me['tariff_key']?.toString() == 'free') ||
        tariff.toLowerCase().contains('free');

    String subtitle;
    if (isFree) {
      subtitle = tariff.isNotEmpty
          ? '$tariff · ежедневник без трекера'
          : 'Тариф Free · без оплаты подписки';
    } else if (blocked) {
      subtitle = 'Срок истёк — продлите доступ';
    } else if (days is num) {
      final d = days.toInt();
      subtitle = d == 1
          ? 'Остался 1 день'
          : 'Осталось $d дн.';
      if (status == 'expiring') subtitle = '$subtitle · скоро закончится';
      if (tariff.isNotEmpty) subtitle = '$subtitle · $tariff';
    } else if (active) {
      subtitle = tariff.isNotEmpty ? 'Активна · $tariff' : 'Подписка активна';
    } else {
      subtitle = 'Статус загружается… Обновите или войдите снова.';
    }

    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          ListTile(
            leading: Icon(
              blocked
                  ? Icons.lock_outline
                  : Icons.workspace_premium_outlined,
              color: blocked
                  ? Colors.redAccent
                  : (status == 'expiring' ? Colors.orange : null),
            ),
            title: Text(
              isFree
                  ? 'Тариф Free'
                  : (blocked ? 'Подписка неактивна' : 'Подписка'),
            ),
            subtitle: Text(subtitle),
            trailing: IconButton(
              tooltip: 'Обновить',
              onPressed: () => onRefresh(),
              icon: const Icon(Icons.refresh),
            ),
          ),
          if (isFree) ...[
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.gps_fixed_outlined),
              title: const Text('Возможности с трекером'),
              subtitle: const Text('Что даёт телематика после подключения'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => TrackerBenefitsScreen.open(context),
            ),
          ],
          if (!isFree) ...[
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.payment_outlined),
              title: const Text('Оплатить / продлить'),
              subtitle: const Text('Откроется оплата ЮKassa'),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: onPay,
            ),
          ],
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.list_alt_outlined),
            title: const Text('Тарифы'),
            subtitle: const Text('Список с сервера /billing/tariffs'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showTariffs(context),
          ),
        ],
      ),
    );
  }

  Future<void> _showTariffs(BuildContext context) async {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );
    try {
      final data = await context.read<Session>().api.billingTariffs();
      if (!context.mounted) return;
      Navigator.pop(context);
      final items = data['items'] ?? data['tariffs'] ?? data['list'];
      final list = items is List ? items : const [];
      if (!context.mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: list.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Тарифы не пришли с сервера'),
                )
              : ListView(
                  shrinkWrap: true,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Text(
                        'Тарифы',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    for (final raw in list)
                      if (raw is Map)
                        ListTile(
                          title: Text(
                            '${raw['name'] ?? raw['title'] ?? raw['key'] ?? 'Тариф'}',
                          ),
                          subtitle: Text(
                            [
                              if (raw['price_rub'] != null ||
                                  raw['amount_rub'] != null)
                                '${raw['price_rub'] ?? raw['amount_rub']} ₽',
                              if (raw['period_days'] != null)
                                '${raw['period_days']} дн.',
                              if (raw['description'] != null)
                                '${raw['description']}',
                            ].where((e) => e.toString().isNotEmpty).join(' · '),
                          ),
                        ),
                  ],
                ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Тарифы: $e')),
      );
    }
  }
}
