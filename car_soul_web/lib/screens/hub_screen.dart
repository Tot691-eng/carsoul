import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../local_store.dart';
import '../map_tiles.dart';
import '../session.dart';
import '../ui/hub_theme.dart';
import '../widgets/drive_controls_sheet.dart';
import '../widgets/hub_voice_wave.dart';
import '../widgets/telematics_strip.dart';
import 'achievements_screen.dart';
import 'cars_screen.dart';
import 'economy_save_sheet.dart';
import 'economy_screen.dart';
import 'hub_tab_host_screen.dart';
import 'info_screen.dart';
import 'map_screen.dart';
import 'my_garage_screen.dart';
import 'repairs_screen.dart';
import 'routes_screen.dart';
import 'scan_screen.dart';
import 'service_screen.dart';
import 'trip_history_screen.dart';

class HubScreen extends StatefulWidget {
  const HubScreen({super.key});

  @override
  State<HubScreen> createState() => _HubScreenState();
}

class _ChatBubble {
  _ChatBubble({
    required this.text,
    required this.mine,
    DateTime? at,
  }) : at = at ?? DateTime.now();

  final String text;
  final bool mine;
  final DateTime at;
}

class _HubScreenState extends State<HubScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _history = <Map<String, dynamic>>[];
  final _bubbles = <_ChatBubble>[];
  bool _chatOpen = false;
  bool _sending = false;
  bool _micActive = false;
  bool _night = false;

  static const _moodLabel = 'Мне спокойно';

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _ensureGreeting() {
    if (_bubbles.isNotEmpty) return;
    final car = context.read<Session>().carTitle;
    _bubbles.add(
      _ChatBubble(text: 'Привет. Я $car. Чем помочь?', mine: false),
    );
  }

  Future<void> _send([String? forced]) async {
    final text = (forced ?? _input.text).trim();
    if (text.isEmpty || _sending) return;
    final session = context.read<Session>();
    setState(() {
      _chatOpen = true;
      _sending = true;
      _bubbles.add(_ChatBubble(text: text, mine: true));
      _input.clear();
    });
    CarVoiceWave.instance.thinking();
    _jumpBottom();
    try {
      final car = session.selectedCar;
      final reply = await session.api.chat(
        text,
        history: List<Map<String, dynamic>>.from(_history),
        carInfo: car == null
            ? null
            : {
                'id': car['id'],
                'nickname': car['nickname'] ?? car['name'],
                'brand': car['brand'],
                'model': car['model'],
                'year': car['year'],
                'license_plate': car['license_plate'],
              },
      );
      _history
        ..add({'role': 'user', 'content': text})
        ..add({'role': 'assistant', 'content': reply});
      if (_history.length > 24) _history.removeRange(0, _history.length - 24);
      CarVoiceWave.instance.speaking();
      setState(() => _bubbles.add(_ChatBubble(text: reply, mine: false)));
      Future<void>.delayed(const Duration(milliseconds: 900), () {
        if (mounted) CarVoiceWave.instance.idle();
      });
    } catch (e) {
      CarVoiceWave.instance.idle();
      setState(
        () => _bubbles.add(
          _ChatBubble(text: 'Не удалось ответить: $e', mine: false),
        ),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
      _jumpBottom();
    }
  }

  void _jumpBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _toggleMic() {
    setState(() => _micActive = !_micActive);
    if (_micActive) {
      CarVoiceWave.instance.listening(force: true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Микрофон: визуал волны как Android; Web Speech STT — ограничение браузера, пиши текст',
          ),
          duration: Duration(seconds: 3),
        ),
      );
    } else {
      CarVoiceWave.instance.idle();
    }
  }

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  void _openAchievements({int tab = 0}) {
    _push(
      HubTabHostScreen(
        title: 'Достижения',
        tabs: const ['Достижения', 'Информация'],
        initialIndex: tab,
        pages: const [
          AchievementsScreen(embedInParent: true),
          InfoScreen(embedInParent: true),
        ],
      ),
    );
  }

  void _openHistories({int tab = 0}) {
    _push(
      HubTabHostScreen(
        title: 'Истории',
        tabs: const ['Поездки', 'Ремонты'],
        initialIndex: tab,
        pages: const [
          TripHistoryScreen(embedInParent: true),
          RepairsScreen(embedInParent: true),
        ],
      ),
    );
  }

  void _openDriveControls() {
    final name = context.read<Session>().carTitle;
    final last = _bubbles.isEmpty
        ? ''
        : _bubbles.lastWhere((b) => !b.mine, orElse: () => _bubbles.last).text;
    showDriveControlsSheet(
      context,
      carName: name,
      chatText: last,
      onOpenChat: () => setState(() {
        _chatOpen = true;
        _ensureGreeting();
      }),
    );
  }

  void _openPlus() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: HubTheme.panelOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        Future<void> go(VoidCallback action) async {
          Navigator.of(ctx).pop();
          action();
        }

        Widget row({
          required IconData icon,
          required String label,
          required VoidCallback onTap,
        }) {
          return ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
            minVerticalPadding: 12,
            leading: Icon(icon, color: HubTheme.primary, size: 26),
            title: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 16,
                color: HubTheme.textOf(ctx),
              ),
            ),
            trailing:
                Icon(Icons.chevron_right, color: HubTheme.mutedTextOf(ctx)),
            onTap: () => go(onTap),
          );
        }

        final maxH = MediaQuery.sizeOf(ctx).height * 0.72;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxH),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                // Порядок как Android home_hub_view: сверху вниз
                // Маршруты → Достижения → История → Экономика →
                // Давай экономить → Сервис → Карта → Сканировать.
                children: [
                  row(
                    icon: Icons.signpost_outlined,
                    label: 'Маршруты',
                    onTap: () => _push(const RoutesScreen()),
                  ),
                  row(
                    icon: Icons.emoji_events_outlined,
                    label: 'Достижения',
                    onTap: () => _openAchievements(tab: 0),
                  ),
                  row(
                    icon: Icons.history_outlined,
                    label: 'История',
                    onTap: () => _openHistories(tab: 0),
                  ),
                  row(
                    icon: Icons.account_balance_wallet_outlined,
                    label: 'Экономика',
                    onTap: () => _push(const EconomyScreen()),
                  ),
                  row(
                    icon: Icons.savings_outlined,
                    label: 'Давай экономить',
                    onTap: () => showEconomySaveSheet(context),
                  ),
                  row(
                    icon: Icons.build_outlined,
                    label: 'Сервис',
                    onTap: () => _push(const ServiceScreen()),
                  ),
                  row(
                    icon: Icons.map_outlined,
                    label: 'Карта',
                    onTap: () => _push(const MapScreen()),
                  ),
                  row(
                    icon: Icons.document_scanner_outlined,
                    label: 'Сканировать',
                    onTap: () => _push(const ScanScreen()),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openDocuments() async {
    final session = context.read<Session>();
    final carId = session.selectedCarId;
    final docs = await LocalStore.loadDocuments(carId);
    if (!mounted) return;

    const kinds = <(String, String, IconData)>[
      ('osago', 'ОСАГО', Icons.shield_outlined),
      ('kasko', 'КАСКО', Icons.verified_user_outlined),
      ('license', 'Права', Icons.badge_outlined),
      ('sts', 'СТС', Icons.directions_car_outlined),
      ('pts', 'ПТС', Icons.description_outlined),
    ];

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: HubTheme.panelOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 16, 8),
                child: Text(
                  'Всё под рукой',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                    color: Theme.of(ctx).colorScheme.primary,
                  ),
                ),
              ),
              for (final k in kinds)
                ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
                  leading: Icon(k.$3, color: HubTheme.primary, size: 26),
                  title: Text(
                    k.$2,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: HubTheme.textOf(ctx),
                    ),
                  ),
                  subtitle: Text(
                    () {
                      final note =
                          (docs[k.$1]?['note'] ?? docs[k.$1]?['number'] ?? '')
                              .toString()
                              .trim();
                      return note.isEmpty ? 'Не заполнено' : note;
                    }(),
                    style: TextStyle(
                      color: HubTheme.mutedTextOf(ctx),
                      fontSize: 13,
                    ),
                  ),
                  trailing: Icon(
                    Icons.chevron_right,
                    color: HubTheme.mutedTextOf(ctx),
                  ),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await _editDocument(
                      kindId: k.$1,
                      title: k.$2,
                      initial: docs[k.$1],
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _editDocument({
    required String kindId,
    required String title,
    Map<String, dynamic>? initial,
  }) async {
    final note = TextEditingController(
      text: (initial?['note'] ?? initial?['number'] ?? '').toString(),
    );
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: HubTheme.panelOf(context),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            20 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
              const SizedBox(height: 8),
              Text(
                'Сохраняется локально для выбранного авто (как Android «Всё под рукой»). '
                'Скан камеры / OCR — ограничение браузера: внеси номер или заметку вручную.',
                style: TextStyle(color: HubTheme.mutedTextOf(ctx), height: 1.35),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: note,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Номер / заметка',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                style:
                    FilledButton.styleFrom(backgroundColor: HubTheme.primary),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Сохранить'),
              ),
            ],
          ),
        );
      },
    );
    if (ok != true || !mounted) return;
    final session = context.read<Session>();
    await LocalStore.saveDocument(session.selectedCarId, kindId, {
      'note': note.text.trim(),
      'updated_at': DateTime.now().toIso8601String(),
    });
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$title сохранено')),
    );
  }

  void _openMapProviderSettings() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: HubTheme.panelOf(context),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Слой карты',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 17,
                      color: HubTheme.textOf(ctx),
                    ),
                  ),
                ),
              ),
              for (final e in MapTiles.labels.entries)
                ListTile(
                  title: Text(e.value),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await LocalStore.saveMapProvider(e.key);
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Карта: ${e.value}')),
                    );
                  },
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: Text(
                  'Полный экран настроек Android — следующий этап. '
                  'Здесь доступен выбор тайлов карты.',
                  style: TextStyle(
                    color: HubTheme.mutedTextOf(ctx),
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Color _sceneColor(BuildContext context) {
    if (_night) return const Color(0xFF1A1A1E);
    final hour = DateTime.now().hour;
    final tint = hour < 10 ? const Color(0xFFE7D7B8) : const Color(0xFF8AA0B8);
    return Color.alphaBlend(
      tint.withValues(alpha: 0.10),
      HubTheme.pageOf(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final name = session.carTitle;
    final dark = _night;

    return ColoredBox(
      color: _sceneColor(context),
      child: Column(
        children: [
          _HubAppBar(
            title: name,
            dark: dark,
            showBack: _chatOpen,
            onBack: () => setState(() => _chatOpen = false),
            onProfile: () => _openAchievements(tab: 0),
            onCars: () => _push(const CarsScreen()),
            onSettings: _openMapProviderSettings,
            onLogout: () => context.read<Session>().logout(),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: _chatOpen ? _buildChat(name) : _buildHome(name),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!_chatOpen)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        HubTheme.sideInset,
                        4,
                        HubTheme.sideInset,
                        8,
                      ),
                      child: _FeedCard(
                        carName: name,
                        onOpenChat: () => setState(() {
                          _chatOpen = true;
                          _ensureGreeting();
                        }),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      HubTheme.sideInset,
                      0,
                      HubTheme.sideInset,
                      8,
                    ),
                    child: _Composer(
                      carName: name,
                      controller: _input,
                      sending: _sending,
                      micActive: _micActive,
                      chatMode: _chatOpen,
                      onPlus: _openPlus,
                      onMic: _toggleMic,
                      onSend: _send,
                    ),
                  ),
                  _BottomDock(
                    chatOpen: _chatOpen,
                    onGarage: () => _push(const MyGarageScreen()),
                    onStartStop: () {
                      if (_chatOpen) {
                        setState(() {
                          _chatOpen = false;
                          _micActive = false;
                        });
                        CarVoiceWave.instance.idle();
                      } else {
                        _openDriveControls();
                      }
                    },
                    onHand: () {
                      _openDocuments();
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHome(String name) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final short = constraints.maxHeight < 420;
        // Не сжимаем по ширине: высота из доступного места, ширина — contain.
        final carH = (constraints.maxHeight * (short ? 0.38 : 0.46))
            .clamp(150.0, 280.0);
        return Stack(
          children: [
            SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(
                HubTheme.sideInset,
                4,
                HubTheme.sideInset,
                8,
              ),
              child: Column(
                children: [
                  const LiveTelematicsStrip(),
                  SizedBox(height: short ? 4 : 10),
                  SizedBox(
                    height: carH,
                    width: double.infinity,
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: Image.asset(
                        'assets/mood/mood_calm.png',
                        filterQuality: FilterQuality.high,
                        errorBuilder: (_, __, ___) => Icon(
                          Icons.directions_car_filled_rounded,
                          size: carH * 0.7,
                          color: HubTheme.primary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: HubTheme.panelOf(context).withValues(alpha: 0.95),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: HubTheme.hairlineOf(context)),
                      boxShadow: HubTheme.softShadowOf(context),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.spa_outlined,
                          size: 16,
                          color: HubTheme.mutedTextOf(context),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _moodLabel,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                            color: HubTheme.textOf(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  HubVoiceWave(
                    moodKey: 'calm',
                    voiceDialogueActive: _micActive,
                    onTap: _toggleMic,
                  ),
                ],
              ),
            ),
            Positioned(
              left: 10,
              top: constraints.maxHeight * 0.28,
              child: _SideRound(
                color: const Color(0xFF1A73E8),
                icon: Icons.music_note_rounded,
                onTap: () {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Плеер Android на Web ещё не перенесён — без имитации',
                      ),
                    ),
                  );
                },
              ),
            ),
            Positioned(
              right: 10,
              top: constraints.maxHeight * 0.18,
              child: Column(
                children: [
                  _VolumePill(
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Громкость TTS/плеера — после переноса аудио-слоя',
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  _SideRound(
                    color: const Color(0xFF1A73E8),
                    icon: Icons.notifications_none_rounded,
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Push-уведомления — ограничение браузера / следующий этап',
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 10),
                  _SideRound(
                    color: const Color(0xFF5A5A60),
                    icon: _night
                        ? Icons.wb_sunny_outlined
                        : Icons.nightlight_round,
                    onTap: () => setState(() => _night = !_night),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildChat(String name) {
    final brand = context.watch<Session>().selectedCar?['brand']?.toString();
    final subtitle = (brand == null || brand.isEmpty) ? name : '$name • $brand';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
          child: Row(
            children: [
              ClipOval(
                child: Image.asset(
                  'assets/swallow.png',
                  width: 44,
                  height: 44,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => CircleAvatar(
                    radius: 22,
                    backgroundColor: HubTheme.primary.withValues(alpha: 0.12),
                    child: const Icon(Icons.pets, color: HubTheme.primary),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: HubTheme.textOf(context),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Text('🙂', style: TextStyle(fontSize: 12)),
                        const SizedBox(width: 4),
                        Text(
                          _moodLabel,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: HubTheme.mutedTextOf(context),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => setState(() {
                  _bubbles.clear();
                  _history.clear();
                }),
                child: Text(
                  'Очистить',
                  style: TextStyle(color: HubTheme.mutedTextOf(context)),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            itemCount: _bubbles.length,
            itemBuilder: (context, i) {
              final b = _bubbles[i];
              final hh = b.at.hour.toString().padLeft(2, '0');
              final mm = b.at.minute.toString().padLeft(2, '0');
              return Align(
                alignment:
                    b.mine ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.78,
                  ),
                  decoration: BoxDecoration(
                    color: b.mine ? HubTheme.primary : Colors.white,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(20),
                      topRight: const Radius.circular(20),
                      bottomLeft: Radius.circular(b.mine ? 20 : 6),
                      bottomRight: Radius.circular(b.mine ? 6 : 20),
                    ),
                    border: b.mine
                        ? null
                        : Border.all(color: HubTheme.hairlineOf(context)),
                    boxShadow: b.mine ? null : HubTheme.softShadow,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        b.text,
                        style: TextStyle(
                          color: b.mine ? Colors.white : HubTheme.primaryText,
                          fontSize: 15.5,
                          height: 1.38,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$hh:$mm',
                        style: TextStyle(
                          fontSize: 11,
                          color: b.mine
                              ? Colors.white.withValues(alpha: 0.75)
                              : HubTheme.mutedTextOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _HubAppBar extends StatelessWidget {
  const _HubAppBar({
    required this.title,
    required this.dark,
    required this.showBack,
    required this.onBack,
    required this.onProfile,
    required this.onCars,
    required this.onSettings,
    required this.onLogout,
  });

  final String title;
  final bool dark;
  final bool showBack;
  final VoidCallback onBack;
  final VoidCallback onProfile;
  final VoidCallback onCars;
  final VoidCallback onSettings;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : HubTheme.textOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 4, 2),
      child: Row(
        children: [
          if (showBack)
            IconButton(
              onPressed: onBack,
              icon: Icon(Icons.arrow_back_rounded, color: fg),
            )
          else
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Image.asset(
                'assets/logo_carsoul.png',
                height: 30,
                width: 30,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Text(
                  'CarSoul',
                  style: TextStyle(
                    color: HubTheme.primary,
                    fontWeight: FontWeight.w700,
                    fontStyle: FontStyle.italic,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              showBack ? 'Птичка' : title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontWeight: FontWeight.w700,
                fontSize: 18,
                letterSpacing: -0.2,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Профиль авто',
            onPressed: onProfile,
            icon: Icon(Icons.badge_outlined, color: fg, size: 22),
          ),
          IconButton(
            tooltip: 'Гараж',
            onPressed: onCars,
            icon: Icon(Icons.directions_car_outlined, color: fg, size: 22),
          ),
          IconButton(
            tooltip: 'Настройки',
            onPressed: onSettings,
            icon: Icon(Icons.settings_outlined, color: fg, size: 22),
          ),
          IconButton(
            tooltip: 'Выйти',
            onPressed: onLogout,
            icon: Icon(Icons.logout_rounded, color: fg, size: 22),
          ),
        ],
      ),
    );
  }
}

class _FeedCard extends StatelessWidget {
  const _FeedCard({required this.carName, required this.onOpenChat});

  final String carName;
  final VoidCallback onOpenChat;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: HubTheme.panelOf(context),
      borderRadius: HubTheme.panelRadius,
      child: InkWell(
        borderRadius: HubTheme.panelRadius,
        onTap: onOpenChat,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          decoration: BoxDecoration(
            borderRadius: HubTheme.panelRadius,
            border: Border.all(color: HubTheme.hairlineOf(context)),
            boxShadow: HubTheme.softShadowOf(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipOval(
                    child: Image.asset(
                      'assets/swallow.png',
                      width: 44,
                      height: 44,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => CircleAvatar(
                        radius: 22,
                        backgroundColor:
                            HubTheme.primary.withValues(alpha: 0.12),
                        child:
                            const Icon(Icons.pets, color: HubTheme.primary),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Деньги и расход',
                          style: TextStyle(
                            color: HubTheme.primary,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'У меня нет данных о расходах. Хочешь, запишу пробег? '
                          'Я всегда рада помочь тебе в пути. 🤝',
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: HubTheme.textOf(context),
                            height: 1.35,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: 0.12,
                  minHeight: 3,
                  backgroundColor: HubTheme.hairlineOf(context),
                  color: HubTheme.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.carName,
    required this.controller,
    required this.sending,
    required this.micActive,
    required this.chatMode,
    required this.onPlus,
    required this.onMic,
    required this.onSend,
  });

  final String carName;
  final TextEditingController controller;
  final bool sending;
  final bool micActive;
  final bool chatMode;
  final VoidCallback onPlus;
  final VoidCallback onMic;
  final Future<void> Function() onSend;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (chatMode) ...[
          IconButton(
            onPressed: () {},
            icon: Icon(
              Icons.volume_off_outlined,
              color: HubTheme.mutedTextOf(context),
            ),
          ),
        ],
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: HubTheme.panelOf(context),
              borderRadius: BorderRadius.circular(28),
              boxShadow: HubTheme.softShadowOf(context),
              border: Border.all(color: HubTheme.hairlineOf(context)),
            ),
            padding: const EdgeInsets.fromLTRB(6, 2, 4, 2),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controller,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => onSend(),
                    decoration: InputDecoration(
                      hintText: chatMode
                          ? '«Заправка 500 ₽» — запиши'
                          : 'Спроси $carName...',
                      hintStyle: TextStyle(
                        color: HubTheme.secondaryText.withValues(alpha: 0.55),
                        fontWeight: FontWeight.w400,
                        fontSize: 15,
                      ),
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: micActive
                      ? 'Выключить голосовой разговор'
                      : 'Голосовой разговор',
                  onPressed: onMic,
                  icon: Icon(
                    micActive ? Icons.graphic_eq_rounded : Icons.mic_none_rounded,
                    color: HubTheme.primary,
                  ),
                ),
                if (chatMode)
                  IconButton(
                    onPressed: sending ? null : () => onSend(),
                    icon: sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send_rounded),
                    color: HubTheme.primary,
                  )
                else
                  IconButton(
                    onPressed: onPlus,
                    icon: const Icon(Icons.add_rounded),
                    color: HubTheme.textOf(context),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _BottomDock extends StatelessWidget {
  const _BottomDock({
    required this.chatOpen,
    required this.onGarage,
    required this.onStartStop,
    required this.onHand,
  });

  final bool chatOpen;
  final VoidCallback onGarage;
  final VoidCallback onStartStop;
  final VoidCallback onHand;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            HubTheme.sideInset,
            4,
            HubTheme.sideInset,
            10,
          ),
          child: Row(
            children: [
              Expanded(
                child: _Capsule(
                  icon: Icons.garage_outlined,
                  label: 'Мой гараж',
                  onTap: onGarage,
                ),
              ),
              const SizedBox(width: 8),
              _StartStop(chatOpen: chatOpen, onTap: onStartStop),
              const SizedBox(width: 8),
              Expanded(
                child: _Capsule(
                  icon: Icons.folder_outlined,
                  label: 'Всё под рукой',
                  onTap: onHand,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Capsule extends StatelessWidget {
  const _Capsule({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: HubTheme.panelOf(context),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: HubTheme.hairlineOf(context)),
            boxShadow: HubTheme.softShadowOf(context),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: HubTheme.mutedTextOf(context)),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                    color: HubTheme.textOf(context),
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StartStop extends StatelessWidget {
  const _StartStop({required this.chatOpen, required this.onTap});

  final bool chatOpen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final short = MediaQuery.sizeOf(context).height < 700;
    final d = short ? 76.0 : 86.0;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: d,
          height: d,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: HubTheme.panelOf(context),
            border: Border.all(color: HubTheme.primary, width: 2.5),
            boxShadow: HubTheme.softShadowOf(context),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                chatOpen ? 'Стоп' : 'Старт',
                style: TextStyle(
                  color: HubTheme.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: short ? 17.5 : 19.5,
                  height: 1.05,
                ),
              ),
              if (chatOpen) ...[
                const SizedBox(height: 2),
                Text(
                  'на главную',
                  style: TextStyle(
                    color: HubTheme.mutedTextOf(context),
                    fontSize: short ? 10 : 11,
                    fontWeight: FontWeight.w500,
                    height: 1.05,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SideRound extends StatelessWidget {
  const _SideRound({
    required this.color,
    required this.icon,
    required this.onTap,
  });

  final Color color;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      shape: const CircleBorder(),
      elevation: 2,
      shadowColor: Colors.black26,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: Colors.white, size: 22),
        ),
      ),
    );
  }
}

class _VolumePill extends StatelessWidget {
  const _VolumePill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          width: 40,
          height: 110,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: HubTheme.hairlineOf(context)),
            boxShadow: HubTheme.softShadowOf(context),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Icon(Icons.more_horiz, size: 18, color: Colors.black54),
              ),
              Container(
                width: 6,
                height: 36,
                decoration: BoxDecoration(
                  color: Colors.black12,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Icon(Icons.headphones, size: 18, color: Colors.black54),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
