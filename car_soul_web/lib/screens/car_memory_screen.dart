import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:provider/provider.dart';

import '../services/car_memory_service.dart';
import '../session.dart';
import '../ui/hub_theme.dart';

/// Раздел «Информация»: факты о машине и настройки, что ей можно замечать.
///
/// Здесь только факты: подтверждённые владельцем, замеченные по реальным
/// данным и догадки, помеченные как догадки. Ничего придуманного.
class CarMemoryScreen extends StatefulWidget {
  const CarMemoryScreen({
    super.key,
    this.female = false,
    this.onTellStory,
    this.embedInParent = false,
  });

  final bool female;
  final VoidCallback? onTellStory;
  final bool embedInParent;

  @override
  State<CarMemoryScreen> createState() => _CarMemoryScreenState();
}

class _CarMemoryScreenState extends State<CarMemoryScreen> {

  Map<String, dynamic> get _car =>
      context.read<Session>().selectedCar ?? const <String, dynamic>{};

  int get _carId {
    final id = _car['id'];
    if (id is int) return id;
    return int.tryParse('$id') ?? 0;
  }

  String get _displayName {
    final nick = (_car['nickname'] ?? _car['name'] ?? '').toString().trim();
    if (nick.isNotEmpty) return nick;
    final brand = (_car['brand'] ?? '').toString().trim();
    final model = (_car['model'] ?? '').toString().trim();
    final joined = ('$brand $model').trim();
    return joined.isEmpty ? 'Авто' : joined;
  }
  SharedPreferences? _prefs;
  CarMemory _memory = CarMemory();
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    await CarMemoryService.seedSystemFacts(prefs: prefs, car: _car);
    if (!mounted) return;
    setState(() {
      _prefs = prefs;
      _memory = CarMemoryService.load(prefs, _carId);
      _loaded = true;
    });
  }

  Future<void> _save() async {
    final prefs = _prefs;
    if (prefs == null) return;
    await CarMemoryService.save(prefs, _carId, _memory);
    if (mounted) setState(() {});
  }

  String _g(String fem, String masc) => widget.female ? fem : masc;

  Future<void> _editFact({
    required String key,
    CarMemoryFact? fact,
    String? title,
  }) async {
    final result = await showModalBottomSheet<_FactEdit>(
      context: context,
      isScrollControlled: true,
      backgroundColor: HubTheme.panelOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _FactEditSheet(
        title: title ?? fact?.title ?? MemoryKey.title(key),
        initial: fact?.value ?? '',
        hint: _hintFor(key),
        canDelete: fact != null && !_isSystem(fact),
        askTitle: key.isEmpty,
      ),
    );
    if (result == null || !mounted) return;
    if (result.delete) {
      if (fact != null) {
        _memory.removeById(fact.id);
        // Удалённую догадку машина не предлагает снова.
        if (fact.status != MemoryStatus.confirmed &&
            !_memory.rejected.contains(fact.key)) {
          _memory.rejected.add(fact.key);
        }
      }
      await _save();
      return;
    }
    final value = result.value.trim();
    if (value.isEmpty) return;
    final realKey = key.isEmpty
        ? 'note:${DateTime.now().millisecondsSinceEpoch}'
        : key;
    final realTitle = key.isEmpty
        ? (result.title.trim().isEmpty ? 'Факт' : result.title.trim())
        : (title ?? fact?.title ?? MemoryKey.title(key));
    _memory.facts.removeWhere((f) => f.key == realKey);
    _memory.facts.add(CarMemoryFact(
      id: fact?.id ?? CarMemoryService.newId(),
      key: realKey,
      category: fact?.category ?? MemoryKey.categoryOf(realKey),
      title: realTitle,
      value: value,
      source: MemorySource.ownerEdit,
      status: MemoryStatus.confirmed,
      createdAt: fact?.createdAt,
      data: fact?.data,
    ));
    _memory.rejected.remove(realKey);
    await _save();
  }

  bool _isSystem(CarMemoryFact f) =>
      f.key == MemoryKey.addedToCarsoul || f.key == MemoryKey.observationSince;

  String _hintFor(String key) {
    switch (key) {
      case MemoryKey.manufactureYear:
        return 'например: 2016';
      case MemoryKey.purchasedAt:
      case MemoryKey.togetherSince:
        return 'например: март 2019';
      case MemoryKey.ownerCount:
        return 'например: второй';
      case MemoryKey.boughtNew:
        return 'новой или с пробегом';
      case MemoryKey.mileageAtPurchase:
        return 'например: 85 000 км';
      case MemoryKey.mainUse:
        return 'работа, семья, путешествия…';
      case MemoryKey.whoDrives:
        return 'кто ещё ездит за рулём';
      case MemoryKey.parkingPlace:
        return 'двор, гараж, паркинг…';
    }
    return 'коротко, своими словами';
  }

  Future<void> _confirm(CarMemoryFact f) async {
    _memory.facts.removeWhere((x) => x.id == f.id);
    _memory.facts.add(CarMemoryFact(
      id: f.id,
      key: f.key,
      category: f.category,
      title: f.title,
      value: f.value,
      source: MemorySource.ownerAnswer,
      status: MemoryStatus.confirmed,
      createdAt: f.createdAt,
      data: f.data,
    ));
    await _save();
  }

  Future<void> _reject(CarMemoryFact f) async {
    _memory.removeById(f.id);
    if (!_memory.rejected.contains(f.key)) _memory.rejected.add(f.key);
    await _save();
  }

  Future<void> _addFact() async {
    final missing = MemoryKey.storyKeys.where((k) => !_memory.has(k)).toList();
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: HubTheme.panelOf(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 10),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
              child: Text(
                'Что добавить?',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: HubTheme.textOf(ctx),
                ),
              ),
            ),
            for (final k in missing)
              ListTile(
                title: Text(MemoryKey.title(k)),
                onTap: () => Navigator.pop(ctx, k),
              ),
            ListTile(
              leading: const Icon(Icons.edit_note_rounded),
              title: const Text('Свой факт'),
              onTap: () => Navigator.pop(ctx, ''),
            ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    await _editFact(key: picked);
  }

  Future<void> _clearAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Очистить память?'),
        content: Text(
          'Я забуду всё, что ${_g('узнала', 'узнал')} о нашем прошлом, местах и привычках. '
          'Поездки, расходы, документы и история обслуживания останутся.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Очистить'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final prefs = _prefs;
    if (prefs == null) return;
    // Настройки приватности остаются: их владелец задавал отдельно.
    final keep = _memory.settings;
    await CarMemoryService.clear(prefs, _carId);
    final fresh = CarMemory(settings: keep);
    await CarMemoryService.save(prefs, _carId, fresh);
    await CarMemoryService.seedSystemFacts(prefs: prefs, car: _car);
    if (!mounted) return;
    setState(() => _memory = CarMemoryService.load(prefs, _carId));
  }

  Future<void> _setSettings(MemorySettings s) async {
    _memory.settings = s;
    final prefs = _prefs;
    if (prefs == null) return;
    await CarMemoryService.save(prefs, _carId, _memory);
  }

  @override
  Widget build(BuildContext context) {
    final text = HubTheme.textOf(context);
    final muted = HubTheme.mutedTextOf(context);
    final name = _displayName;
    final body = !_loaded
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
            children: [
              Text(
                name,
                style: TextStyle(
                  fontSize: 22,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  color: text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Факты, привычки и то, что ${_g('заметила', 'заметил')} по поездкам. '
                'Любую запись можно поправить. Автоновости и идеи поездок '
                'приходят в ленту и чат — здесь только то, что о вас уже известно.',
                style: TextStyle(fontSize: 14, height: 1.4, color: muted),
              ),
              const SizedBox(height: 16),
              if (widget.onTellStory != null) ...[
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                        backgroundColor: HubTheme.primary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: widget.onTellStory,
                      icon: const Icon(Icons.mic_none_rounded, size: 20),
                      label: const Text('Рассказать историю'),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: text,
                      minimumSize: const Size.fromHeight(48),
                      side: BorderSide(color: HubTheme.hairlineOf(context)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _addFact,
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: const Text('Добавить факт'),
                  ),
                ),
                const SizedBox(height: 20),
                _section(
                  context,
                  MemoryCategory.label(MemoryCategory.timeline),
                  [
                    for (final k in MemoryKey.timelineOrder)
                      _timelineRow(context, k),
                  ],
                ),
                for (final c in MemoryCategory.order)
                  if (c != MemoryCategory.timeline) ..._categorySection(context, c),
                ..._otherSection(context),
                const SizedBox(height: 6),
                _section(
                  context,
                  'Что можно замечать',
                  [
                    _PrivacySwitches(
                      initial: _memory.settings,
                      onChanged: _setSettings,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const _StatusLegend(),
                const SizedBox(height: 12),
                Center(
                  child: TextButton(
                    onPressed: _clearAll,
                    child: Text(
                      'Очистить информацию',
                      style: TextStyle(color: muted, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
            ],
          );

    if (widget.embedInParent) {
      return ColoredBox(
        color: HubTheme.pageOf(context),
        child: body,
      );
    }

    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: text,
        title: const Text('Информация'),
      ),
      body: body,
    );
  }

  Widget _section(BuildContext context, String title, List<Widget> rows) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              title,
              style: TextStyle(
                fontSize: 13,
                letterSpacing: 0.2,
                fontWeight: FontWeight.w700,
                color: HubTheme.mutedTextOf(context),
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: HubTheme.panelOf(context),
              borderRadius: HubTheme.panelRadius,
              boxShadow: HubTheme.softShadowOf(context),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: 16,
                      color: HubTheme.hairlineOf(context),
                    ),
                  rows[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _timelineRow(BuildContext context, String key) {
    final f = _memory.byKey(key);
    if (f != null) return _factRow(context, f);
    final muted = HubTheme.mutedTextOf(context);
    return InkWell(
      onTap: () => _editFact(key: key),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    MemoryKey.title(key),
                    style: TextStyle(fontSize: 13, color: muted),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Пока не знаю',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: muted,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => _editFact(key: key),
              style: TextButton.styleFrom(
                foregroundColor: HubTheme.primary,
                minimumSize: const Size(40, 40),
              ),
              child: const Text('Указать'),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _categorySection(BuildContext context, String category) {
    final facts = _memory.inCategory(category);
    if (facts.isEmpty) return const <Widget>[];
    return [
      _section(
        context,
        MemoryCategory.label(category),
        [for (final f in facts) _factRow(context, f)],
      ),
    ];
  }

  /// Свои факты владельца вне известных разделов.
  List<Widget> _otherSection(BuildContext context) {
    final facts = _memory.facts
        .where((f) =>
            !MemoryCategory.order.contains(f.category) && !f.isExpired)
        .toList();
    if (facts.isEmpty) return const <Widget>[];
    return [
      _section(context, 'Другое', [for (final f in facts) _factRow(context, f)]),
    ];
  }

  Widget _factRow(BuildContext context, CarMemoryFact f) {
    final text = HubTheme.textOf(context);
    final muted = HubTheme.mutedTextOf(context);
    final guess = f.status != MemoryStatus.confirmed;
    return InkWell(
      onTap: () => _editFact(key: f.key, fact: f),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        f.title,
                        style: TextStyle(fontSize: 13, color: muted),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        f.value,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.25,
                          fontWeight: FontWeight.w600,
                          color: text,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _StatusChip(status: f.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${MemorySource.label(f.source)} · ${_date(f.updatedAt)}',
              style: TextStyle(fontSize: 12, color: muted),
            ),
            if (guess) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  TextButton(
                    onPressed: () => _confirm(f),
                    style: TextButton.styleFrom(
                      foregroundColor: HubTheme.primary,
                      minimumSize: const Size(40, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    child: const Text('Да, верно'),
                  ),
                  TextButton(
                    onPressed: () => _reject(f),
                    style: TextButton.styleFrom(
                      foregroundColor: muted,
                      minimumSize: const Size(40, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    child: const Text('Это не так'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _date(DateTime d) {
    final l = d.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(l.day)}.${two(l.month)}.${l.year}';
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final MemoryStatus status;

  static String labelOf(MemoryStatus s) {
    switch (s) {
      case MemoryStatus.confirmed:
        return 'Подтверждено';
      case MemoryStatus.observed:
        return 'Замечено';
      case MemoryStatus.inferred:
        return 'Предположение';
      case MemoryStatus.unknown:
        return 'Неизвестно';
    }
  }

  static Color colorOf(BuildContext context, MemoryStatus s) {
    switch (s) {
      case MemoryStatus.confirmed:
        return HubTheme.statusOk;
      case MemoryStatus.observed:
        return HubTheme.statusWarn;
      case MemoryStatus.inferred:
      case MemoryStatus.unknown:
        return HubTheme.mutedTextOf(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = colorOf(context, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        labelOf(status),
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c),
      ),
    );
  }
}

class _StatusLegend extends StatelessWidget {
  const _StatusLegend();

  @override
  Widget build(BuildContext context) {
    final muted = HubTheme.mutedTextOf(context);
    Widget row(MemoryStatus s, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 108, child: Align(
                alignment: Alignment.centerLeft,
                child: _StatusChip(status: s),
              )),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(fontSize: 12, height: 1.3, color: muted),
                ),
              ),
            ],
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          row(MemoryStatus.confirmed,
              'твои слова или достоверная запись. Говорю об этом уверенно.'),
          row(MemoryStatus.observed,
              'видно по поездкам. Скажу «кажется», пока не подтвердишь.'),
          row(MemoryStatus.inferred,
              'догадка. Сначала спрошу, потом запомню.'),
        ],
      ),
    );
  }
}

/// Переключатели живут в своём состоянии: экран целиком не перерисовывается.
class _PrivacySwitches extends StatefulWidget {
  const _PrivacySwitches({required this.initial, required this.onChanged});

  final MemorySettings initial;
  final ValueChanged<MemorySettings> onChanged;

  @override
  State<_PrivacySwitches> createState() => _PrivacySwitchesState();
}

class _PrivacySwitchesState extends State<_PrivacySwitches> {
  late MemorySettings _s = widget.initial;

  void _set(MemorySettings s) {
    setState(() => _s = s);
    widget.onChanged(s);
  }

  @override
  Widget build(BuildContext context) {
    final text = HubTheme.textOf(context);
    final muted = HubTheme.mutedTextOf(context);
    Widget tile(String title, String sub, bool v, ValueChanged<bool> on) {
      return SwitchListTile(
        value: v,
        onChanged: on,
        activeThumbColor: HubTheme.primary,
        activeTrackColor: HubTheme.primary.withValues(alpha: 0.35),
        contentPadding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
        title: Text(
          title,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: text,
          ),
        ),
        subtitle: Text(
          sub,
          style: TextStyle(fontSize: 12.5, height: 1.35, color: muted),
        ),
      );
    }

    return Column(
      children: [
        tile(
          'Привычки по поездкам',
          'Время выезда, короткие поездки, выходные',
          _s.analyzeTrips,
          (v) => _set(_s.copyWith(analyzeTrips: v)),
        ),
        tile(
          'Частые места',
          'Спрашивать, дом это или работа',
          _s.learnPlaces,
          (v) => _set(_s.copyWith(learnPlaces: v)),
        ),
        tile(
          'Забота каждый день',
          'Реплики в начале и после поездки',
          _s.dailyCare,
          (v) => _set(_s.copyWith(dailyCare: v)),
        ),
        tile(
          'Музыка',
          'Подсказки про музыку в дороге',
          _s.musicHints,
          (v) => _set(_s.copyWith(musicHints: v)),
        ),
      ],
    );
  }
}

class _FactEdit {
  const _FactEdit({this.value = '', this.title = '', this.delete = false});

  final String value;
  final String title;
  final bool delete;
}

class _FactEditSheet extends StatefulWidget {
  const _FactEditSheet({
    required this.title,
    required this.initial,
    required this.hint,
    required this.canDelete,
    required this.askTitle,
  });

  final String title;
  final String initial;
  final String hint;
  final bool canDelete;
  final bool askTitle;

  @override
  State<_FactEditSheet> createState() => _FactEditSheetState();
}

class _FactEditSheetState extends State<_FactEditSheet> {
  late final TextEditingController _value =
      TextEditingController(text: widget.initial);
  final TextEditingController _title = TextEditingController();

  @override
  void dispose() {
    _value.dispose();
    _title.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.pop(
      context,
      _FactEdit(value: _value.text, title: _title.text),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = HubTheme.textOf(context);
    final muted = HubTheme.mutedTextOf(context);
    InputDecoration deco(String hint) => InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: muted),
          filled: true,
          fillColor: HubTheme.subtleFillOf(context),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        );
    return Padding(
      padding: EdgeInsets.only(
        left: 18,
        right: 18,
        top: 18,
        bottom: MediaQuery.of(context).viewInsets.bottom + 18,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.askTitle ? 'Свой факт' : widget.title,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: text,
              ),
            ),
            const SizedBox(height: 12),
            if (widget.askTitle) ...[
              TextField(
                controller: _title,
                textCapitalization: TextCapitalization.sentences,
                maxLength: 40,
                decoration: deco('О чём это (например: первая поездка)')
                    .copyWith(counterText: ''),
              ),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: _value,
              autofocus: true,
              maxLength: 120,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              onSubmitted: (_) => _submit(),
              decoration: deco(widget.hint).copyWith(counterText: ''),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                if (widget.canDelete)
                  TextButton(
                    onPressed: () =>
                        Navigator.pop(context, const _FactEdit(delete: true)),
                    style: TextButton.styleFrom(
                      foregroundColor: muted,
                      minimumSize: const Size(40, 44),
                    ),
                    child: const Text('Удалить'),
                  ),
                const Spacer(),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: HubTheme.primary,
                    minimumSize: const Size(120, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _submit,
                  child: const Text('Сохранить'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
