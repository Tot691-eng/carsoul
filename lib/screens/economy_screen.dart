import 'dart:convert';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';
import '../models/car.dart';
import '../models/car_document.dart';
import '../models/expense_entry.dart';
import '../models/refuel_entry.dart';
import '../services/car_cloud_sync_service.dart';
import '../services/car_documents_store.dart';
import '../services/car_milestone_engagement_service.dart';
import 'car_document_editor_screen.dart';
import 'fuel_detail_screen.dart';
import 'maintenance_expenses_screen.dart';
import '../widgets/economy_daily_chart.dart';
import '../widgets/economy_actions_panel.dart';
import '../widgets/document_scan_flow.dart';
import '../services/document_scan_service.dart';
import '../providers/auth_provider.dart';
import '../providers/distance_unit_provider.dart';
import '../services/api_service.dart';
import '../services/virtual_odometer_service.dart';
import '../services/telemetry_track_loader.dart';
import '../utils/app_locale.dart';
import '../utils/money_parse.dart';
import '../services/economy_mileage_cache.dart';
import '../services/mileage_sync_service.dart';
import '../utils/gps_segment_filter.dart';
import '../utils/distance_format.dart';
import '../ui/hub_theme.dart';
import 'economy_fuel_deals_screen.dart';
import 'economy_insurance_deals_screen.dart';
import 'economy_savings_screen.dart';

const _keyExpensesPrefix = 'expenses_car_';
const _keyRefuelsPrefix = 'refuels_car_';

Future<String?> _persistInsurancePolicyFile({
  required PlatformFile file,
  required int carId,
  required String entryId,
}) async {
  try {
    final dir = await getApplicationDocumentsDirectory();
    final name = file.name.trim();
    var ext = '';
    final dot = name.lastIndexOf('.');
    if (dot > 0 && dot < name.length - 1) {
      ext = name.substring(dot).toLowerCase();
    }
    const allowed = {'.pdf', '.jpg', '.jpeg', '.png'};
    if (!allowed.contains(ext)) ext = '.pdf';
    final dest = File('${dir.path}/car_${carId}_policy_$entryId$ext');
    if (file.path != null && file.path!.isNotEmpty) {
      final src = File(file.path!);
      if (await src.exists()) {
        await src.copy(dest.path);
        return dest.path;
      }
    }
    final bytes = file.bytes;
    if (bytes != null && bytes.isNotEmpty) {
      await dest.writeAsBytes(bytes, flush: true);
      return dest.path;
    }
  } catch (_) {}
  return null;
}

String _policyFileDisplayName(String? path, {String? fallback}) {
  if (fallback != null && fallback.isNotEmpty) return fallback;
  if (path == null || path.isEmpty) return '—';
  final parts = path.split(RegExp(r'[/\\]'));
  return parts.isNotEmpty ? parts.last : path;
}

Future<void> _openPolicyFile(BuildContext context, String path) async {
  if (path.isEmpty || !await File(path).exists()) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Файл полиса не найден на устройстве')),
      );
    }
    return;
  }
  final result = await OpenFilex.open(path);
  if (context.mounted && result.type != ResultType.done) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(result.message)),
    );
  }
}

class _ExpenseFormResult {
  const _ExpenseFormResult({
    required this.date,
    required this.amountRub,
    this.note,
    this.insurer,
    this.policyNumber,
    this.policyValidFrom,
    this.policyValidTo,
    this.policyFilePath,
  });

  final String date;
  final int amountRub;
  final String? note;
  final String? insurer;
  final String? policyNumber;
  final String? policyValidFrom;
  final String? policyValidTo;
  final String? policyFilePath;
}

/// Форма добавления/редактирования расхода (со прокруткой и сохранением файла полиса).
class _ExpenseEntryFormDialog extends StatefulWidget {
  const _ExpenseEntryFormDialog({
    required this.title,
    required this.isInsurance,
    required this.carId,
    required this.entryId,
    this.initial,
  });

  final String title;
  final bool isInsurance;
  final int carId;
  final String entryId;
  final ExpenseEntry? initial;

  @override
  State<_ExpenseEntryFormDialog> createState() =>
      _ExpenseEntryFormDialogState();
}

class _ExpenseEntryFormDialogState extends State<_ExpenseEntryFormDialog> {
  late final TextEditingController _dateCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _noteCtrl;
  late final TextEditingController _insurerCtrl;
  late final TextEditingController _policyNoCtrl;
  late final TextEditingController _validFromCtrl;
  late final TextEditingController _validToCtrl;
  String? _policyFilePath;
  String? _policyFileLabel;
  bool _pickingFile = false;

  @override
  void initState() {
    super.initState();
    final e = widget.initial;
    _dateCtrl = TextEditingController(text: e?.date ?? _today());
    _amountCtrl = TextEditingController(text: e?.amountRub.toString() ?? '');
    _noteCtrl = TextEditingController(text: e?.note ?? '');
    _insurerCtrl = TextEditingController(text: e?.insurer ?? '');
    _policyNoCtrl = TextEditingController(text: e?.policyNumber ?? '');
    _validFromCtrl = TextEditingController(text: e?.policyValidFrom ?? '');
    _validToCtrl = TextEditingController(text: e?.policyValidTo ?? '');
    _policyFilePath = e?.policyFilePath;
    if (_policyFilePath != null && _policyFilePath!.isNotEmpty) {
      _policyFileLabel = _policyFileDisplayName(_policyFilePath);
    }
  }

  static String _today() {
    final now = DateTime.now();
    return '${now.day.toString().padLeft(2, '0')}.${now.month.toString().padLeft(2, '0')}.${now.year}';
  }

  @override
  void dispose() {
    _dateCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    _insurerCtrl.dispose();
    _policyNoCtrl.dispose();
    _validFromCtrl.dispose();
    _validToCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPolicyFile() async {
    setState(() => _pickingFile = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
        withData: true,
        allowMultiple: false,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final saved = await _persistInsurancePolicyFile(
        file: file,
        carId: widget.carId,
        entryId: widget.entryId,
      );
      if (saved == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Не удалось сохранить файл полиса')),
          );
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _policyFilePath = saved;
        _policyFileLabel = file.name.trim().isNotEmpty
            ? file.name.trim()
            : _policyFileDisplayName(saved);
      });
    } finally {
      if (mounted) setState(() => _pickingFile = false);
    }
  }

  void _submit() {
    final amount = parseRubRounded(_amountCtrl.text.trim());
    if (amount == null || amount < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Введите сумму (₽)')),
      );
      return;
    }
    Navigator.pop(
      context,
      _ExpenseFormResult(
        date: _dateCtrl.text.trim(),
        amountRub: amount,
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        insurer: widget.isInsurance && _insurerCtrl.text.trim().isNotEmpty
            ? _insurerCtrl.text.trim()
            : null,
        policyNumber: widget.isInsurance && _policyNoCtrl.text.trim().isNotEmpty
            ? _policyNoCtrl.text.trim()
            : null,
        policyValidFrom:
            widget.isInsurance && _validFromCtrl.text.trim().isNotEmpty
            ? _validFromCtrl.text.trim()
            : null,
        policyValidTo: widget.isInsurance && _validToCtrl.text.trim().isNotEmpty
            ? _validToCtrl.text.trim()
            : null,
        policyFilePath: widget.isInsurance ? _policyFilePath : null,
      ),
    );
  }

  InputDecoration _fieldDecoration(String label) => InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      );

  @override
  Widget build(BuildContext context) {
    final keyboardBottom = MediaQuery.viewInsetsOf(context).bottom;
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      title: Text(widget.title),
      content: SizedBox(
        width: MediaQuery.sizeOf(context).width * 0.88,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _dateCtrl,
              scrollPadding: const EdgeInsets.only(bottom: 180),
              decoration: _fieldDecoration('Дата (дд.мм.гггг)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
              ],
              scrollPadding: const EdgeInsets.only(bottom: 180),
              decoration: _fieldDecoration('Сумма (₽)'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteCtrl,
              scrollPadding: const EdgeInsets.only(bottom: 180),
              decoration: _fieldDecoration('Комментарий (опционально)'),
            ),
            if (widget.isInsurance) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _insurerCtrl,
                scrollPadding: const EdgeInsets.only(bottom: 180),
                decoration: _fieldDecoration('Страховая'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _policyNoCtrl,
                scrollPadding: const EdgeInsets.only(bottom: 180),
                decoration: _fieldDecoration('Номер полиса'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _validFromCtrl,
                scrollPadding: const EdgeInsets.only(bottom: 220),
                decoration: _fieldDecoration('Срок действия: с (дд.мм.гггг)'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _validToCtrl,
                scrollPadding: const EdgeInsets.only(bottom: 220),
                decoration: _fieldDecoration('Срок действия: по (дд.мм.гггг)'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Файл: ${_policyFileLabel ?? '—'}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Открыть файл',
                    onPressed: (_policyFilePath != null &&
                            _policyFilePath!.isNotEmpty)
                        ? () => _openPolicyFile(context, _policyFilePath!)
                        : null,
                    icon: const Icon(Icons.open_in_new_outlined),
                  ),
                ],
              ),
              OutlinedButton.icon(
                onPressed: _pickingFile ? null : _pickPolicyFile,
                icon: _pickingFile
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.attach_file_outlined),
                label: Text(
                  _policyFilePath == null || _policyFilePath!.isEmpty
                      ? 'Прикрепить файл полиса (PDF/фото)'
                      : 'Заменить файл полиса',
                ),
              ),
            ],
            if (keyboardBottom > 0) SizedBox(height: keyboardBottom),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Сохранить'),
        ),
      ],
    );
  }
}

/// Период для отображения расходов (день → неделя → месяц → год)
enum _ExpensePeriod { day, week, month, year }

/// Категория расходов
class _CategoryDef {
  final String id;
  final String title;
  final IconData icon;
  final Color color;
  final Widget Function(BuildContext context, Car car) detailScreen;

  _CategoryDef({
    required this.id,
    required this.title,
    required this.icon,
    required this.color,
    required this.detailScreen,
  });
}

/// Экран экономики: период, расходы по категориям, ручное добавление расходов
class EconomyScreen extends StatefulWidget {
  final Car car;
  /// Меняется после записи расхода из чата — перечитываем SharedPreferences.
  final int dataVersion;
  final bool showDocumentsEntry;

  const EconomyScreen({
    super.key,
    required this.car,
    this.dataVersion = 0,
    this.showDocumentsEntry = true,
  });

  @override
  State<EconomyScreen> createState() => _EconomyScreenState();
}

enum _FuelPeriod { day, week, month, year }

class _EconomyScreenState extends State<EconomyScreen> {
  DistanceFormat get _df => DistanceFormat.of(context);
  bool _isLoading = false;
  Map<CarDocumentKind, String> _documentSubtitles = {};
  _ExpensePeriod _expensePeriod = _ExpensePeriod.year;
  _FuelPeriod _fuelPeriod = _FuelPeriod.year;

  /// Все расходы по категориям (загружаются из SharedPreferences)
  Map<String, List<ExpenseEntry>> _expensesByCategory = {};
  List<RefuelEntry> _refuels = [];

  /// Пробег по дням и линия одометра — из API телематики (трек), не из заправок.
  /// Км за каждый день (ключ — локальная полночь) и одометр на конец дня.
  Map<DateTime, int> _telemetryKmByDay = {};
  List<(DateTime, int)> _telemetryDailyKmSeries = [];
  List<int?> _telemetryOdometerLine = [];
  Map<DateTime, int> _telemetryOdoEndByDay = {};
  bool _telemetryMileageLoading = false;
  bool _telemetryMileageRefreshing = false;
  String? _telemetryMileageError;
  DateTime? _firstUsageDay;

  Future<void> _shareMileageSnapshot() async {
    final (start, end) = _effectiveExpensePeriod();
    final days = _expensePeriodDayCount;
    final km = _totalMileageKmInExpensePeriod;
    final total = _totalInPeriod;
    final odo = widget.car.currentMileage;
    final from =
        '${start.day.toString().padLeft(2, '0')}.${start.month.toString().padLeft(2, '0')}.${start.year}';
    final to =
        '${end.subtract(const Duration(days: 1)).day.toString().padLeft(2, '0')}.${end.subtract(const Duration(days: 1)).month.toString().padLeft(2, '0')}.${end.subtract(const Duration(days: 1)).year}';
    final text = [
      'Car Soul · ${widget.car.nickname}',
      'Период: $from — $to ($days ${_daysWordRu(days)})',
      if (km > 0) 'Пробег: ${_df.mileage(km)}',
      if (total > 0) 'Расходы: $total ₽',
      if (total > 0 && km > 0)
        'Стоимость ${_df.perUnitTitle}: ${(total / _df.fromKm(km)).toStringAsFixed(1)} ₽',
      if (odo > 0) 'Текущий пробег: ${_df.mileage(odo)}',
    ].join('\n');
    await Share.share(text, subject: 'Car Soul · Экономика');
  }

  static final List<_CategoryDef> _categories = [
    _CategoryDef(
      id: 'fuel',
      title: 'Топливо',
      icon: Icons.local_gas_station_outlined,
      color: Colors.orange,
      detailScreen: _fuelDetailBuilder,
    ),
    _CategoryDef(
      id: 'insurance',
      title: 'Страховка',
      icon: Icons.shield_outlined,
      color: Colors.green,
      detailScreen: (ctx, car) => ExpenseCategoryDetailScreen(
        car: car,
        categoryId: 'insurance',
        title: 'Страховка',
        icon: Icons.shield_outlined,
      ),
    ),
    _CategoryDef(
      id: 'parking',
      title: 'Парковка',
      icon: Icons.local_parking_outlined,
      color: Colors.deepPurple,
      detailScreen: (ctx, car) => ExpenseCategoryDetailScreen(
        car: car,
        categoryId: 'parking',
        title: 'Парковка',
        icon: Icons.local_parking_outlined,
      ),
    ),
    _CategoryDef(
      id: 'toll_roads',
      title: 'Платные дороги',
      icon: Icons.toll_outlined,
      color: Colors.orange,
      detailScreen: (ctx, car) => ExpenseCategoryDetailScreen(
        car: car,
        categoryId: 'toll_roads',
        title: 'Платные дороги',
        icon: Icons.toll_outlined,
      ),
    ),
    _CategoryDef(
      id: 'taxes',
      title: 'Налоги',
      icon: Icons.receipt_long_outlined,
      color: Colors.orange,
      detailScreen: (ctx, car) => ExpenseCategoryDetailScreen(
        car: car,
        categoryId: 'taxes',
        title: 'Налоги',
        icon: Icons.receipt_long_outlined,
      ),
    ),
    _CategoryDef(
      id: 'wash',
      title: 'Мойка',
      icon: Icons.local_car_wash_outlined,
      color: Colors.lightBlue,
      detailScreen: (ctx, car) => ExpenseCategoryDetailScreen(
        car: car,
        categoryId: 'wash',
        title: 'Мойка',
        icon: Icons.local_car_wash_outlined,
      ),
    ),
    _CategoryDef(
      id: 'fines',
      title: 'Штрафы',
      icon: Icons.gavel_outlined,
      color: Colors.redAccent,
      detailScreen: (ctx, car) => ExpenseCategoryDetailScreen(
        car: car,
        categoryId: 'fines',
        title: 'Штрафы',
        icon: Icons.gavel_outlined,
      ),
    ),
    _CategoryDef(
      id: 'maintenance',
      title: 'Обслуживание и ремонт',
      icon: Icons.build_outlined,
      color: Colors.red,
      detailScreen: (_, car) => MaintenanceExpensesScreen(car: car),
    ),
  ];

  static Widget _fuelDetailBuilder(BuildContext context, Car car) =>
      FuelDetailScreen(car: car);

  Widget _fuelDetailScreen() => FuelDetailScreen(
        car: widget.car,
        dataVersion: widget.dataVersion,
      );

  @override
  void initState() {
    super.initState();
    _telemetryMileageLoading = true;
    _loadExpenses();
    unawaited(_loadDocumentSubtitles());
    unawaited(_maybeExpandDocumentsFromHint());
  }

  Future<void> _maybeExpandDocumentsFromHint() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool('economy_open_documents_once_v1') != true) return;
      await prefs.setBool('economy_open_documents_once_v1', false);
      if (!mounted || !widget.showDocumentsEntry) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(
          showEconomyDocumentsSheet(
            context: context,
            documentSubtitles: _documentSubtitles,
            onOpenDocument: (kind) => unawaited(_openCarDocument(kind)),
          ),
        );
      });
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant EconomyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.car.id != widget.car.id ||
        oldWidget.dataVersion != widget.dataVersion) {
      if (oldWidget.car.id != widget.car.id) {
        _telemetryKmByDay = {};
        _telemetryDailyKmSeries = [];
        _telemetryOdometerLine = [];
        _telemetryOdoEndByDay = {};
        _telemetryMileageError = null;
        _telemetryMileageLoading = false;
        _telemetryMileageRefreshing = false;
      }
      unawaited(_loadExpenses());
      unawaited(_loadDocumentSubtitles());
      unawaited(_maybeExpandDocumentsFromHint());
    }
  }

  /// Периоды: скользящее окно (день / последние 7 дней / последние 30 дней),
  /// чтобы сумма за месяц всегда была >= суммы за неделю при одинаковых данных.
  (DateTime start, DateTime end) _periodRange(_ExpensePeriod period) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (period) {
      case _ExpensePeriod.day:
        return (today, today.add(const Duration(days: 1)));
      case _ExpensePeriod.week:
        return (
          today.subtract(const Duration(days: 6)),
          today.add(const Duration(days: 1)),
        );
      case _ExpensePeriod.month:
        return (
          today.subtract(const Duration(days: 29)),
          today.add(const Duration(days: 1)),
        );
      case _ExpensePeriod.year:
        return (
          today.subtract(const Duration(days: 364)),
          today.add(const Duration(days: 1)),
        );
    }
  }

  bool _isInRange(String dateStr, DateTime start, DateTime end) {
    final d = _parseDate(dateStr);
    return !d.isBefore(start) && d.isBefore(end);
  }

  DateTime _parseDate(String dateStr) {
    final s = dateStr.trim();
    if (s.isEmpty) return DateTime.fromMillisecondsSinceEpoch(0);
    final dotted = RegExp(r'^(\d{1,2})\.(\d{1,2})\.(\d{4})$').firstMatch(s);
    if (dotted != null) {
      final day = int.tryParse(dotted.group(1) ?? '');
      final month = int.tryParse(dotted.group(2) ?? '');
      final year = int.tryParse(dotted.group(3) ?? '');
      if (day != null && month != null && year != null) {
        return DateTime(year, month, day);
      }
    }
    final iso = DateTime.tryParse(s);
    if (iso != null) {
      final local = iso.toLocal();
      return DateTime(local.year, local.month, local.day);
    }
    // Невалидная дата не должна попадать в «сегодня» через DateTime.now().
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  Future<void> _loadDocumentSubtitles() async {
    final docs = await CarDocumentsStore.load(widget.car.id);
    if (!mounted) return;
    setState(() {
      _documentSubtitles = {
        for (final e in docs.entries)
          if (!e.value.isEmpty) e.key: e.value.subtitle,
      };
    });
  }

  Future<void> _openCarDocument(CarDocumentKind kind) async {
    final docs = await CarDocumentsStore.load(widget.car.id);
    if (!mounted) return;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CarDocumentEditorScreen(
          carId: widget.car.id,
          kind: kind,
          initial: docs[kind],
        ),
      ),
    );
    if (changed == true && mounted) {
      await _loadDocumentSubtitles();
    }
  }

  Future<void> _loadExpenses() async {
    setState(() => _isLoading = true);
    final prefs = await SharedPreferences.getInstance();
    final carId = widget.car.id;
    final Map<String, List<ExpenseEntry>> byCategory = {};
    for (final c in _categories) {
      final key = '$_keyExpensesPrefix${carId}_${c.id}';
      final list = prefs.getStringList(key);
      if (list != null && list.isNotEmpty) {
        byCategory[c.id] = list
            .map(
              (s) => ExpenseEntry.fromJson(
                Map<String, dynamic>.from(jsonDecode(s) as Map),
              ),
            )
            .toList();
      } else {
        byCategory[c.id] = [];
      }
    }
    // Загружаем заправки для расчёта реального расхода топлива
    final refuelsKey = '$_keyRefuelsPrefix$carId';
    final refuelsRaw = prefs.getStringList(refuelsKey) ?? <String>[];
    final refuels = <RefuelEntry>[];
    for (final s in refuelsRaw) {
      try {
        final map = Map<String, dynamic>.from(jsonDecode(s) as Map);
        refuels.add(RefuelEntry.fromJson(map));
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _expensesByCategory = byCategory;
        _refuels = refuels;
        _isLoading = false;
      });
      await _loadTelemetryMileageForEconomy();
      await CarMilestoneEngagementService.ensurePairingBaseline(
        car: widget.car,
        prefs: prefs,
      );
      await _recomputeFirstUsageDay(prefs);
    }
  }

  Future<void> _recomputeFirstUsageDay(SharedPreferences prefs) async {
    // Начало учёта в экономике = первая реальная активность (заправка / расход /
    // пробег), иначе дата привязки. Так режим «Год» не тянет пустые месяцы и не
    // делит литры на урезанный пробег (из‑за этого вылезало 200+ л/100 км).
    DateTime? firstEvidence;
    void consider(DateTime raw) {
      final day = DateTime(raw.year, raw.month, raw.day);
      if (firstEvidence == null || day.isBefore(firstEvidence!)) {
        firstEvidence = day;
      }
    }

    for (final r in _refuels) {
      consider(_parseDate(r.date));
    }
    for (final list in _expensesByCategory.values) {
      for (final e in list) {
        consider(_parseDate(e.date));
      }
    }
    for (final (d, km) in _telemetryDailyKmSeries) {
      if (km <= 0) continue;
      consider(d);
    }

    DateTime? paired;
    final pairedRaw = prefs.getString('car_${widget.car.id}_paired_at');
    final pairedDt = pairedRaw != null ? DateTime.tryParse(pairedRaw) : null;
    if (pairedDt != null) {
      paired = DateTime(pairedDt.year, pairedDt.month, pairedDt.day);
    }

    final first = firstEvidence ?? paired;
    if (!mounted) return;
    setState(() => _firstUsageDay = first);
  }

  static int? _parseMileageInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString().trim());
  }

  static int _parseMileageIntWithFallback(dynamic v, int fallback) =>
      _parseMileageInt(v) ?? fallback;

  static Map<DateTime, int> _dailyKmFromTrack(List<Map<String, dynamic>> items) {
    return GpsSegmentFilter.dailyKmFromTrackItems(items);
  }

  static Map<DateTime, int> _mergeDailyKmMaps(
    Map<DateTime, int> a,
    Map<DateTime, int> b,
  ) {
    final out = <DateTime, int>{};
    for (final e in a.entries) {
      out[_dayKey(e.key)] = e.value;
    }
    for (final e in b.entries) {
      final k = _dayKey(e.key);
      out[k] = math.max(out[k] ?? 0, e.value);
    }
    return out;
  }

  /// Одометр на конец каждого дня: якорь на «сегодня» + сумма дневных км (GPS).
  static Map<DateTime, int> _buildEndOfDayOdometerFromDailyKm({
    required Map<DateTime, int> kmByDay,
    required DateTime first,
    required DateTime last,
    required int endOdoToday,
  }) {
    if (first.isAfter(last) || endOdoToday <= 0) return {};

    var totalKm = 0;
    for (var d = first; !d.isAfter(last); d = d.add(const Duration(days: 1))) {
      totalKm += math.max(0, kmByDay[_dayKey(d)] ?? 0);
    }

    var running = math.max(0, endOdoToday - totalKm);
    final out = <DateTime, int>{};
    for (var d = first; !d.isAfter(last); d = d.add(const Duration(days: 1))) {
      final key = _dayKey(d);
      running += math.max(0, kmByDay[key] ?? 0);
      out[key] = running;
    }
    return out;
  }

  static DateTime _dayKey(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Трек за эффективный период расходов/топлива (без искусственного лимита 90 дней).
  Future<List<Map<String, dynamic>>> _fetchTelemetryTrackRowsForMileage(
    ApiService api,
    int carId,
  ) async {
    final nowUtc = DateTime.now().toUtc();
    final (expenseStart, _) = _effectiveExpensePeriod();
    final (fuelStart, _) = _effectiveFuelPeriod(_fuelPeriod);
    final fromLocal = _dayKey(
      expenseStart.isBefore(fuelStart) ? expenseStart : fuelStart,
    );

    return TelemetryTrackLoader.fetchPoints(
      api: api,
      carId: carId,
      fromUtc: fromLocal.toUtc(),
      toUtc: nowUtc,
    );
  }

  /// Непрерывный ряд [start, end) для графика выбранного периода.
  (List<(DateTime, int)>, List<int?>) _mileageChartDataForPeriod(
    DateTime start,
    DateTime end,
  ) {
    final kmByDay = _telemetryKmByDay;
    final odoEndByDay = _telemetryOdoEndByDay;

    final series = <(DateTime, int)>[];
    final overlay = <int?>[];
    var a = _dayKey(start);
    var b = _dayKey(end);

    final todayLocal = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
    final maxB = todayLocal.add(const Duration(days: 1));
    if (b.isAfter(maxB)) {
      b = maxB;
    }

    if (!a.isBefore(b)) {
      final odo = widget.car.currentMileage > 0 ? widget.car.currentMileage : null;
      return ([(todayLocal, 0)], [odo]);
    }

    DateTime? firstOdoDay;
    if (odoEndByDay.isNotEmpty) {
      firstOdoDay = odoEndByDay.keys.reduce((x, y) => x.isBefore(y) ? x : y);
    }

    for (var d = a; d.isBefore(b); d = d.add(const Duration(days: 1))) {
      if (d.isAfter(todayLocal)) break;

      final key = _dayKey(d);
      final dayKm = kmByDay[key] ?? 0;
      series.add((d, dayKm));

      if (firstOdoDay != null && !d.isBefore(firstOdoDay)) {
        // На «сегодня» всегда актуальный пробег авто (после ручной правки).
        if (key.isAtSameMomentAs(todayLocal) && widget.car.currentMileage > 0) {
          overlay.add(widget.car.currentMileage);
        } else {
          overlay.add(odoEndByDay[key]);
        }
      } else if (key.isAtSameMomentAs(todayLocal) && widget.car.currentMileage > 0) {
        overlay.add(
          odoEndByDay[key] ?? widget.car.currentMileage,
        );
      } else {
        overlay.add(null);
      }
    }

    if (series.isNotEmpty) {
      final lastDate = _dayKey(series.last.$1);
      if (lastDate.isBefore(todayLocal)) {
        final key = _dayKey(todayLocal);
        series.add((todayLocal, kmByDay[key] ?? 0));
        overlay.add(
          odoEndByDay[key] ??
              (widget.car.currentMileage > 0 ? widget.car.currentMileage : null),
        );
      } else if (lastDate.isAfter(todayLocal)) {
        while (series.isNotEmpty && _dayKey(series.last.$1).isAfter(todayLocal)) {
          series.removeLast();
          overlay.removeLast();
        }
      }
    }

    return (series, overlay);
  }

  Future<void> _loadTelemetryMileageForEconomy({bool forceRefresh = false}) async {
    if (!mounted) return;

    final carId = widget.car.id;
    if (_telemetryDailyKmSeries.isEmpty) {
      setState(() {
        _telemetryMileageLoading = true;
        _telemetryMileageRefreshing = false;
      });
    }
    if (carId <= 0) {
      setState(() {
        _telemetryKmByDay = {};
        _telemetryDailyKmSeries = [];
        _telemetryOdometerLine = [];
        _telemetryOdoEndByDay = {};
        _telemetryMileageError = null;
        _telemetryMileageLoading = false;
        _telemetryMileageRefreshing = false;
      });
      return;
    }

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final token = auth.apiService.token;
    if (token == null) {
      setState(() {
        _telemetryKmByDay = {};
        _telemetryDailyKmSeries = [];
        _telemetryOdometerLine = [];
        _telemetryOdoEndByDay = {};
        _telemetryMileageError = null;
        _telemetryMileageLoading = false;
        _telemetryMileageRefreshing = false;
      });
      return;
    }

    if (token == 'demo_token' || token == 'test2_token') {
      final cached = await EconomyMileageCache.load(carId);
      if (!mounted) return;
      setState(() {
        _telemetryKmByDay = Map<DateTime, int>.from(cached?.kmByDay ?? const {});
        _telemetryDailyKmSeries =
            List<(DateTime, int)>.from(cached?.dailySeries ?? const []);
        _telemetryOdometerLine =
            List<int?>.from(cached?.odometerLine ?? const <int?>[]);
        _telemetryOdoEndByDay =
            Map<DateTime, int>.from(cached?.odoEndByDay ?? const {});
        _telemetryMileageError = null;
        _telemetryMileageLoading = false;
        _telemetryMileageRefreshing = false;
      });
      return;
    }

    final cached = await EconomyMileageCache.load(carId);
    final hasCachedChart = cached != null && cached.dailySeries.isNotEmpty;
    final cachedEndOdo = () {
      if (cached == null || cached.odometerLine.isEmpty) return null;
      for (var i = cached.odometerLine.length - 1; i >= 0; i--) {
        final v = cached.odometerLine[i];
        if (v != null && v > 0) return v;
      }
      return null;
    }();
    final carOdo = widget.car.currentMileage;
    final odoMismatch = cachedEndOdo != null &&
        carOdo > 0 &&
        (cachedEndOdo - carOdo).abs() >= 1;

    if (hasCachedChart && !odoMismatch) {
      if (!mounted) return;
      setState(() {
        _telemetryKmByDay = Map<DateTime, int>.from(cached.kmByDay);
        _telemetryDailyKmSeries = List<(DateTime, int)>.from(cached.dailySeries);
        _telemetryOdometerLine = List<int?>.from(cached.odometerLine);
        _telemetryOdoEndByDay = Map<DateTime, int>.from(cached.odoEndByDay);
        _telemetryMileageError = null;
        _telemetryMileageLoading = false;
      });
      await _recomputeFirstUsageDay(await SharedPreferences.getInstance());
    }

    if (!forceRefresh &&
        !odoMismatch &&
        EconomyMileageCache.isFresh(cached) &&
        hasCachedChart) {
      return;
    }

    if (odoMismatch) {
      await EconomyMileageCache.clear(carId);
    }

    if (!mounted) return;
    setState(() {
      if (hasCachedChart) {
        _telemetryMileageRefreshing = true;
      } else {
        _telemetryMileageLoading = true;
      }
      _telemetryMileageError = null;
    });

    try {
      await MileageSyncService.syncVirtualOdometerCatchup(
        auth: auth,
        carId: carId,
        fallbackBaseMileage: widget.car.currentMileage,
      );

      final trackRows = await _fetchTelemetryTrackRowsForMileage(auth.apiService, carId);

      var endOdoToday = widget.car.currentMileage;
      try {
        final carJson = await auth.apiService.getCarById(carId);
        final serverOdo = _parseMileageIntWithFallback(
          carJson['current_mileage'] ?? carJson['currentMileage'],
          endOdoToday,
        );
        // Не math.max: после ручного снижения старый серверный/локальный
        // одометр не должен «поднимать» линию графика обратно.
        if (serverOdo > 0) endOdoToday = serverOdo;
      } catch (_) {}
      endOdoToday = await VirtualOdometerService.getEffectiveMileage(
        carId: carId,
        fallbackBaseMileage: endOdoToday > 0 ? endOdoToday : widget.car.currentMileage,
      );

      final fromTrack = _dailyKmFromTrack(trackRows);
      final ledger = await VirtualOdometerService.readDailyKmLedger(carId);
      final byDayDelta = _mergeDailyKmMaps(ledger, fromTrack);
      if (fromTrack.isNotEmpty) {
        await VirtualOdometerService.mergeDailyKmLedger(carId, fromTrack);
      }

      if (byDayDelta.isEmpty) {
        if (!mounted) return;
        setState(() {
          if (!hasCachedChart) {
            _telemetryKmByDay = {};
            _telemetryDailyKmSeries = [];
            _telemetryOdometerLine = [];
            _telemetryOdoEndByDay = {};
          }
          _telemetryMileageLoading = false;
          _telemetryMileageRefreshing = false;
          _telemetryMileageError = null;
        });
        return;
      }

      var first = byDayDelta.keys.reduce((a, b) => a.isBefore(b) ? a : b);
      final today = DateTime(
        DateTime.now().year,
        DateTime.now().month,
        DateTime.now().day,
      );
      if (first.isAfter(today)) first = today;

      final kmByDay = <DateTime, int>{
        for (final e in byDayDelta.entries) _dayKey(e.key): e.value,
      };

      final odoEndByDay = _buildEndOfDayOdometerFromDailyKm(
        kmByDay: kmByDay,
        first: first,
        last: today,
        endOdoToday: endOdoToday,
      );

      final daily = <(DateTime, int)>[];
      final odoLine = <int?>[];
      for (
        var d = first;
        !d.isAfter(today);
        d = d.add(const Duration(days: 1))
      ) {
        final key = _dayKey(d);
        daily.add((d, kmByDay[key] ?? 0));
        odoLine.add(odoEndByDay[key]);
      }

      if (!mounted) return;
      setState(() {
        _telemetryKmByDay = kmByDay;
        _telemetryDailyKmSeries = daily;
        _telemetryOdometerLine = odoLine;
        _telemetryOdoEndByDay = odoEndByDay;
        _telemetryMileageLoading = false;
        _telemetryMileageRefreshing = false;
        _telemetryMileageError = null;
      });
      await EconomyMileageCache.save(
        carId: carId,
        kmByDay: kmByDay,
        odoEndByDay: odoEndByDay,
        dailySeries: daily,
        odometerLine: odoLine,
      );
      final prefs = await SharedPreferences.getInstance();
      await _recomputeFirstUsageDay(prefs);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (!hasCachedChart) {
          _telemetryKmByDay = {};
          _telemetryDailyKmSeries = [];
          _telemetryOdometerLine = [];
          _telemetryOdoEndByDay = {};
        }
        _telemetryMileageLoading = false;
        _telemetryMileageRefreshing = false;
        _telemetryMileageError = ApiService.userMessage(e);
      });
    }
  }

  Future<void> _saveExpenses(
    String categoryId,
    List<ExpenseEntry> list, {
    bool reload = true,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '$_keyExpensesPrefix${widget.car.id}_$categoryId';
    await prefs.setStringList(
      key,
      list.map((e) => jsonEncode(e.toJson())).toList(),
    );
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      if (!auth.isOfflineStyleAccount) {
        CarCloudSyncService.schedulePush(auth.apiService, widget.car.id);
      }
    } catch (_) {}
    if (reload) await _loadExpenses();
  }

  int _sumForCategoryInPeriod(String categoryId) {
    final list = _expensesByCategory[categoryId] ?? [];
    final (start, end) = _effectiveExpensePeriod();
    // Важно: для топлива запись может существовать и как ExpenseEntry (добавлено через "+"),
    // и как RefuelEntry (для калькуляций в FuelDetail). Если суммировать оба списка "в лоб",
    // получим двойной учёт. Поэтому для fuel исключаем из ExpenseEntry те строки, которые
    // уже дублируются в refuels (id refuel = "fuel_<expense.id>").
    final manualInPeriod = list
        .where((e) => _isInRange(e.date, start, end))
        .toList();

    // Топливо может добавляться двумя путями:
    // - как обычный расход через кнопку "+" (ExpenseEntry в категории fuel)
    // - как заправка в деталке топлива (RefuelEntry, key refuels_car_*)
    // В строке "Топливо" на главном экране экономики должны учитываться оба источника.
    if (categoryId == 'fuel') {
      final refuelIdSet = _refuels.map((r) => r.id).toSet();
      final manualNonRefuelSum = manualInPeriod
          .where((e) => !refuelIdSet.contains('fuel_${e.id}'))
          .fold<int>(0, (s, e) => s + e.amountRub);
      final refuelsSum = _refuels
          .where((r) => _isInRange(r.date, start, end))
          .fold<int>(0, (s, r) => s + r.costRub);
      return manualNonRefuelSum + refuelsSum;
    }

    return manualInPeriod.fold<int>(0, (s, e) => s + e.amountRub);
  }

  int get _totalInPeriod {
    int sum = 0;
    for (final c in _categories) {
      sum += _sumForCategoryInPeriod(c.id);
    }
    return sum;
  }

  /// Календарных дней в эффективном периоде (с учётом начала использования).
  int get _expensePeriodDayCount {
    final (start, end) = _effectiveExpensePeriod();
    return end.difference(start).inDays.clamp(1, 100000);
  }

  bool get _expensePeriodClipped {
    final (calStart, _) = _periodRange(_expensePeriod);
    final (start, _) = _effectiveExpensePeriod();
    return start.isAfter(calStart);
  }

  String get _expensePeriodSubtitle {
    final days = _expensePeriodDayCount;
    if (_expensePeriodClipped) {
      return 'С начала учёта · $days ${_daysWordRu(days)}';
    }
    switch (_expensePeriod) {
      case _ExpensePeriod.day:
        return 'Сегодня';
      case _ExpensePeriod.week:
        return 'Последние 7 дней';
      case _ExpensePeriod.month:
        return 'Последние 30 дней';
      case _ExpensePeriod.year:
        return 'Последние 365 дней';
    }
  }

  double get _averageExpensePerDay => _totalInPeriod / _expensePeriodDayCount;

  String _formatAvgPerDayRub(double v) {
    if (v >= 100) return '${v.round()} ₽/день';
    if (v >= 10) return '${v.toStringAsFixed(1)} ₽/день';
    return '${v.toStringAsFixed(2)} ₽/день';
  }

  static String _daysWordRu(int n) {
    final m10 = n % 10;
    final m100 = n % 100;
    if (m100 >= 11 && m100 <= 14) return 'дней';
    if (m10 == 1) return 'день';
    if (m10 >= 2 && m10 <= 4) return 'дня';
    return 'дней';
  }

  /// Суммы по календарным дням (все категории), непрерывный ряд от первой траты до сегодня.
  List<(DateTime, int)> _dailyExpenseSeries() {
    final Map<DateTime, int> byDay = {};
    for (final c in _categories) {
      for (final e in _expensesByCategory[c.id] ?? const <ExpenseEntry>[]) {
        final d = _parseDate(e.date);
        final key = DateTime(d.year, d.month, d.day);
        byDay[key] = (byDay[key] ?? 0) + e.amountRub;
      }
    }
    if (byDay.isEmpty) return [];
    var first = byDay.keys.reduce((a, b) => a.isBefore(b) ? a : b);
    final today = DateTime(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
    );
    if (first.isAfter(today)) first = today;
    final out = <(DateTime, int)>[];
    for (var d = first; !d.isAfter(today); d = d.add(const Duration(days: 1))) {
      out.add((d, byDay[d] ?? 0));
    }
    return out;
  }

  bool _isDayInExpensePeriod(DateTime d) {
    final day = DateTime(d.year, d.month, d.day);
    final (start, end) = _effectiveExpensePeriod();
    final a = DateTime(start.year, start.month, start.day);
    return !day.isBefore(a) && day.isBefore(end);
  }

  int _mileageKmInRange(DateTime start, DateTime end) {
    var sum = 0;
    for (var d = start; d.isBefore(end); d = d.add(const Duration(days: 1))) {
      sum += _telemetryKmByDay[_dayKey(d)] ?? 0;
    }
    return sum;
  }

  _ExpensePeriod _fuelPeriodToExpense(_FuelPeriod p) {
    switch (p) {
      case _FuelPeriod.day:
        return _ExpensePeriod.day;
      case _FuelPeriod.week:
        return _ExpensePeriod.week;
      case _FuelPeriod.month:
        return _ExpensePeriod.month;
      case _FuelPeriod.year:
        return _ExpensePeriod.year;
    }
  }

  /// Календарное окно, укороченное до начала учёта (если использование < периода).
  (DateTime start, DateTime end) _clipPeriodToUsage(
    DateTime calStart,
    DateTime calEnd,
  ) {
    if (_firstUsageDay == null) return (calStart, calEnd);
    final usage = DateTime(
      _firstUsageDay!.year,
      _firstUsageDay!.month,
      _firstUsageDay!.day,
    );
    if (usage.isAfter(calStart) && usage.isBefore(calEnd)) {
      return (usage, calEnd);
    }
    return (calStart, calEnd);
  }

  (DateTime start, DateTime end) _effectiveExpensePeriod() {
    final (calStart, calEnd) = _periodRange(_expensePeriod);
    return _clipPeriodToUsage(calStart, calEnd);
  }

  /// Календарное окно топлива, но не раньше начала учёта.
  (DateTime start, DateTime end) _effectiveFuelPeriod(_FuelPeriod fuelPeriod) {
    final (calStart, calEnd) = _periodRange(_fuelPeriodToExpense(fuelPeriod));
    return _clipPeriodToUsage(calStart, calEnd);
  }

  int _daysInRange(DateTime start, DateTime end) =>
      end.difference(start).inDays.clamp(1, 100000);

  double? _distanceKmFromRefuelOdometerAnchored(DateTime start, DateTime end) {
    if (_refuels.isEmpty) return null;
    final sorted = List<RefuelEntry>.from(_refuels)
      ..sort((a, b) => _parseDate(a.date).compareTo(_parseDate(b.date)));
    int? odoAtStart;
    int? odoAtEnd;
    for (final r in sorted) {
      final m = r.mileageKm;
      if (m == null) continue;
      final d = _parseDate(r.date);
      final day = DateTime(d.year, d.month, d.day);
      if (day.isBefore(start)) {
        odoAtStart = m;
      } else if (day.isBefore(end)) {
        odoAtEnd = m;
        odoAtStart ??= m;
      }
    }
    if (odoAtStart != null && odoAtEnd != null && odoAtEnd > odoAtStart) {
      return (odoAtEnd - odoAtStart).toDouble();
    }
    return null;
  }

  /// Между заправками: литры текущей заправки / км с прошлой (точнее среднего за календарь).
  ({double liters, double km})? _fuelTankToTankStats(
    DateTime start,
    DateTime end,
  ) {
    if (_refuels.length < 2) return null;
    final sorted = List<RefuelEntry>.from(_refuels)
      ..sort((a, b) => _parseDate(a.date).compareTo(_parseDate(b.date)));
    var liters = 0.0;
    var km = 0.0;
    for (var i = 1; i < sorted.length; i++) {
      final prevM = sorted[i - 1].mileageKm;
      final cur = sorted[i];
      final curM = cur.mileageKm;
      if (prevM == null || curM == null || curM <= prevM) continue;
      final curD = _parseDate(cur.date);
      final curDay = DateTime(curD.year, curD.month, curD.day);
      if (curDay.isBefore(start) || !curDay.isBefore(end)) continue;
      liters += cur.volumeLiters;
      km += curM - prevM;
    }
    if (liters > 0 && km > 0) return (liters: liters, km: km);
    return null;
  }

  double? _resolveFuelDistanceKm(DateTime start, DateTime end) {
    final tank = _fuelTankToTankStats(start, end);
    if (tank != null) return tank.km;
    final telem = _mileageKmInRange(start, end);
    if (telem > 0) return telem.toDouble();
    return _distanceKmFromRefuelOdometerAnchored(start, end);
  }

  /// Отсекаем только явно сломанные пары «литры/км» (иначе снова 200+ л/100).
  bool _isPlausibleConsumption({
    required double liters,
    required double distanceKm,
  }) {
    if (liters <= 0 || distanceKm < 10) return false;
    final per100 = liters * 100 / distanceKm;
    return per100 >= 1.5 && per100 <= 50.0;
  }

  /// Средний расход: литры и км из одной базы (tank-to-tank → телематика → одометр).
  String? _formatAverageConsumptionLPer100({
    required DateTime start,
    required DateTime end,
    required double refueledL,
  }) {
    final tank = _fuelTankToTankStats(start, end);
    if (tank != null &&
        _isPlausibleConsumption(liters: tank.liters, distanceKm: tank.km)) {
      return _formatLitersPer100Km(tank.liters, tank.km);
    }

    // Если сегменты «бак→бак» кривые/короткие — считаем по периоду (литры ÷ пробег).
    final telem = _mileageKmInRange(start, end);
    final distanceKm = telem > 0
        ? telem.toDouble()
        : _distanceKmFromRefuelOdometerAnchored(start, end);
    if (distanceKm == null || refueledL <= 0) return null;
    if (!_isPlausibleConsumption(liters: refueledL, distanceKm: distanceKm)) {
      return null;
    }
    return _formatLitersPer100Km(refueledL, distanceKm);
  }

  /// Почему нет л/100 км — короткий текст для строки UI.
  String _consumptionMissingHint({
    required DateTime start,
    required DateTime end,
    required double refueledL,
  }) {
    if (refueledL <= 0) return 'нет заправок';
    final telem = _mileageKmInRange(start, end);
    final odo = _distanceKmFromRefuelOdometerAnchored(start, end);
    final tank = _fuelTankToTankStats(start, end);
    final km = telem > 0
        ? telem.toDouble()
        : (tank != null && tank.km > 0 ? tank.km : odo);
    if (km == null || km <= 0) return 'нет пробега';
    if (km < 10) return 'мало км';
    return 'мало данных';
  }

  double _refuelLitersInRange(DateTime start, DateTime end) {
    return _refuels
        .where((r) => _isInRange(r.date, start, end))
        .fold<double>(0, (s, r) => s + r.volumeLiters);
  }

  /// Пробег за период (стоимость 1 км и др.).
  double? _resolvePeriodDistanceKm(
    DateTime start,
    DateTime end,
    Iterable<RefuelEntry> refuels,
  ) {
    final telem = _mileageKmInRange(start, end);
    if (telem > 0) return telem.toDouble();
    return _distanceKmFromRefuelOdometerAnchored(start, end);
  }

  String? _formatLitersPer100Km(double refueledL, double distanceKm) {
    if (refueledL <= 0 || distanceKm <= 0) return null;
    return (refueledL / (distanceKm / 100)).toStringAsFixed(1);
  }

  String? _formatCostPerKmRub(int totalRub, double distanceKm) {
    if (totalRub <= 0 || distanceKm <= 0) return null;
    final dist = _df.fromKm(distanceKm);
    if (dist <= 0) return null;
    return (totalRub / dist).toStringAsFixed(1);
  }

  int get _totalMileageKmInExpensePeriod {
    final (start, end) = _effectiveExpensePeriod();
    return _mileageKmInRange(start, end);
  }

  double get _averageMileageKmPerDayInExpensePeriod =>
      _totalMileageKmInExpensePeriod / _expensePeriodDayCount;

  String _formatAvgKmPerDay(double v) {
    final d = _df.fromKm(v);
    if (d >= 100) return '${d.round()} ${_df.unitPerDay}';
    if (d >= 10) return '${d.toStringAsFixed(1)} ${_df.unitPerDay}';
    return '${d.toStringAsFixed(2)} ${_df.unitPerDay}';
  }

  Widget _buildMileageDataBlock(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bgColor = Theme.of(context).brightness == Brightness.dark
        ? scheme.surfaceContainerHighest.withValues(alpha: 0.9)
        : HubTheme.softPanel;
    final (start, end) = _effectiveExpensePeriod();
    final (series, overlay) = _mileageChartDataForPeriod(start, end);

    if (_telemetryMileageLoading && series.isEmpty) {
      return Card(
        elevation: HubTheme.cardElevation,
        color: bgColor,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(
                width: 36,
                height: 36,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
              const SizedBox(height: 20),
              Text(
                'Загружаем график пробега…',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Первый раз может занять до минуты',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_telemetryMileageError != null && series.isEmpty) {
      return Card(
        elevation: HubTheme.cardElevation,
        color: bgColor,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Text(
            'Не удалось загрузить пробег: ${_telemetryMileageError!}',
            style: TextStyle(color: scheme.error, fontSize: 13),
          ),
        ),
      );
    }

    String fmtKmAxis(int v) {
      return _df.mileage(v);
    }

    String fmtKmTip(DateTime d, int km) {
      final dd = d.day.toString().padLeft(2, '0');
      final mm = d.month.toString().padLeft(2, '0');
      return '$dd.$mm.${d.year} · ${_df.mileage(km)}';
    }

    String fmtOdoAxis(int km) {
      return _df.mileage(km);
    }

    final periodKm = _mileageKmInRange(start, end);
    // Показываем линию одометра, если есть хотя бы одно осмысленное значение.
    // Не требуем periodKm > 0, потому что даже при нулевом пробеге за выбранный
    // "срез" мы хотим видеть текущий общий пробег на правом краю.
    final hasAnyOdo = overlay.any((e) => e != null);
    final alignedOverlay = (hasAnyOdo && overlay.length == series.length)
        ? overlay
        : null;

    final chart = EconomyDailyChart(
      series: series,
      periodStart: start,
      periodEnd: end,
      primaryColor: scheme.primary,
      trackColor: scheme.surfaceContainerHighest,
      gridColor: Colors.grey.shade400,
      emptyLabel:
          'Нет данных по пробегу из телематики. Нужны точки трека с полем пробега (после поездок данные появятся автоматически).',
      dayMode: _expensePeriod == _ExpensePeriod.day,
      formatYAxis: fmtKmAxis,
      formatTooltip: fmtKmTip,
      overlayEndOdometerKm: alignedOverlay,
      overlayLineColor: scheme.tertiary,
      formatOverlayYAxis: fmtOdoAxis,
    );

    if (_expensePeriod == _ExpensePeriod.day) {
      return Card(
        elevation: HubTheme.cardElevation,
        color: bgColor,
        child: Padding(padding: const EdgeInsets.all(16.0), child: chart),
      );
    }

    final days = _expensePeriodDayCount;
    final avg = _averageMileageKmPerDayInExpensePeriod;
    final totalKm = periodKm;

    return Card(
      elevation: HubTheme.cardElevation,
      color: bgColor,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_telemetryMileageRefreshing)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Обновляем пробег с сервера…',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.route_outlined, color: scheme.primary, size: 28),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Средний пробег',
                        style: TextStyle(fontSize: 14, color: Colors.grey),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _formatAvgKmPerDay(avg),
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${_df.mileage(totalKm)} за $days ${_daysWordRu(days)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            chart,
          ],
        ),
      ),
    );
  }

  Widget _buildAverageExpenseBlock(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bgColor = Theme.of(context).brightness == Brightness.dark
        ? scheme.surfaceContainerHighest.withValues(alpha: 0.9)
        : HubTheme.softPanel;
    final (start, end) = _effectiveExpensePeriod();
    final series = _dailyExpenseSeries();

    final chart = EconomyDailyChart(
      series: series,
      periodStart: start,
      periodEnd: end,
      primaryColor: scheme.primary,
      trackColor: scheme.surfaceContainerHighest,
      gridColor: Colors.grey.shade400,
      dayMode: _expensePeriod == _ExpensePeriod.day,
    );

    if (_expensePeriod == _ExpensePeriod.day) {
      return Card(
        elevation: HubTheme.cardElevation,
        color: bgColor,
        child: Padding(padding: const EdgeInsets.all(16.0), child: chart),
      );
    }

    final days = _expensePeriodDayCount;
    final avg = _averageExpensePerDay;

    return Card(
      elevation: HubTheme.cardElevation,
      color: bgColor,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.trending_up_outlined, color: scheme.primary, size: 28),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Средние траты',
                        style: TextStyle(fontSize: 14, color: Colors.grey),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _formatAvgPerDayRub(avg),
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$_totalInPeriod ₽ за $days ${_daysWordRu(days)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            chart,
          ],
        ),
      ),
    );
  }

  String get _periodLabel {
    switch (_expensePeriod) {
      case _ExpensePeriod.day:
        return 'День';
      case _ExpensePeriod.week:
        return 'Неделя';
      case _ExpensePeriod.month:
        return 'Месяц';
      case _ExpensePeriod.year:
        return 'Год';
    }
  }

  String get _costPerKm {
    final total = _totalInPeriod;
    if (total <= 0) return '—';
    final (start, end) = _effectiveExpensePeriod();
    final periodRefuels = _refuels
        .where((r) => _isInRange(r.date, start, end))
        .toList();
    final km = _resolvePeriodDistanceKm(start, end, periodRefuels);
    if (km == null || km <= 0) return '—';
    return '${_formatCostPerKmRub(total, km)} ₽';
  }

  String get _costPerKmSubtitle {
    final (start, end) = _effectiveExpensePeriod();
    final periodRefuels = _refuels
        .where((r) => _isInRange(r.date, start, end))
        .toList();
    final km = _resolvePeriodDistanceKm(start, end, periodRefuels);
    if (km == null || km <= 0) {
      return 'Нужен пробег за период (телематика или одометр на заправках)';
    }
    final days = _daysInRange(start, end);
    final telem = _mileageKmInRange(start, end);
    final base = telem > 0
        ? 'Все расходы за период ÷ ${_df.mileage(telem)} по телематике'
        : 'Все расходы за период ÷ пробег между заправками';
    if (_expensePeriodClipped) {
      return '$base · $days ${_daysWordRu(days)} с начала учёта';
    }
    return base;
  }

  Future<void> _scanFuelReceipt() async {
    final scanned = await showDocumentScanFlow(
      context: context,
      kind: DocumentScanKind.fuelReceipt,
    );
    if (scanned == null || !mounted) return;
    final amount = parseRubRounded(scanned.amountRub) ?? 0;
    final liters = double.tryParse(
      (scanned.liters ?? '').replaceAll(',', '.'),
    );
    await _openAddExpense(
      'fuel',
      'Топливо',
      initialAmountRub: amount > 0 ? amount : null,
      initialVolumeLiters: liters != null && liters > 0 ? liters : null,
    );
    if (!mounted) return;
    final bits = <String>[
      if (scanned.title != null) scanned.title!,
      if (scanned.fuelType != null) scanned.fuelType!,
      if (scanned.address != null) scanned.address!,
    ];
    if (bits.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('С чека: ${bits.join(' · ')}')),
      );
    }
  }

  Future<void> _openAddExpense(
    String categoryId,
    String categoryTitle, {
    int? initialAmountRub,
    double? initialVolumeLiters,
  }) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => _AddExpenseDialog(
        categoryId: categoryId,
        categoryTitle: categoryTitle,
        initialAmountRub: initialAmountRub,
        initialVolumeLiters: initialVolumeLiters,
        onSave: (date, amount, volumeLiters) async {
          final list = List<ExpenseEntry>.from(
            _expensesByCategory[categoryId] ?? [],
          );
          final entry = ExpenseEntry(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            categoryId: categoryId,
            date: date,
            amountRub: amount,
          );
          list.add(entry);
          // Важно: для топлива мы дописываем RefuelEntry в отдельное хранилище.
          // Поэтому сначала сохраняем refuels, затем expenses, затем перезагружаем всё разом,
          // чтобы пересчёт в карточке "Данные по топливу" был мгновенным.

          // Топливо: параллельно ведём refuels, иначе FuelDetail/калькуляции будут "пустые".
          if (categoryId == 'fuel' && amount > 0) {
            final prefs = await SharedPreferences.getInstance();
            final refuelsKey = '$_keyRefuelsPrefix${widget.car.id}';
            final raw = prefs.getStringList(refuelsKey) ?? <String>[];
            final refuel = RefuelEntry(
              id: 'fuel_${entry.id}',
              date: date,
              place: RefuelEntry.defaultPlaceLabel,
              volumeLiters: (volumeLiters != null && volumeLiters > 0)
                  ? volumeLiters
                  : 0.0,
              costRub: amount,
              mileageKm: widget.car.currentMileage > 0
                  ? widget.car.currentMileage
                  : null,
            );
            raw.insert(0, jsonEncode(refuel.toJson()));
            await prefs.setStringList(refuelsKey, raw);
          }

          await _saveExpenses(categoryId, list, reload: false);
          await _loadExpenses();
        },
      ),
    );
    if (saved == true && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    context.watch<DistanceUnitProvider>();
    if (_isLoading && _expensesByCategory.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    final total = _totalInPeriod;

    final bottomReserve =
        74.0 + MediaQuery.paddingOf(context).bottom;

    return Stack(
      children: [
        Positioned.fill(
          child: RefreshIndicator(
            onRefresh: _loadExpenses,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(16, 16, 16, bottomReserve),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Период',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.15,
                      color: HubTheme.mutedTextOf(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<_ExpensePeriod>(
                    segments: const [
                      ButtonSegment(
                        value: _ExpensePeriod.day,
                        label: Text('Дн'),
                      ),
                      ButtonSegment(
                        value: _ExpensePeriod.week,
                        label: Text('Нед'),
                      ),
                      ButtonSegment(
                        value: _ExpensePeriod.month,
                        label: Text('Мес'),
                      ),
                      ButtonSegment(
                        value: _ExpensePeriod.year,
                        label: Text('Год'),
                      ),
                    ],
                    selected: {_expensePeriod},
                    style: _segmentedStyle(context),
                    onSelectionChanged: (Set<_ExpensePeriod> selected) {
                      setState(() => _expensePeriod = selected.first);
                      unawaited(_loadTelemetryMileageForEconomy());
                    },
                  ),
                  const SizedBox(height: 20),

                  _buildStatCard(
                    title: 'Расходы за $_periodLabel',
                    value: '${_totalInPeriod} ₽',
                    subtitle: _expensePeriodSubtitle,
                    icon: Icons.calendar_month_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  _buildAverageExpenseBlock(context),
                  const SizedBox(height: 16),
                  _buildStatCard(
                    title: 'Стоимость ${_df.perUnitTitle} пробега',
                    value: _costPerKm,
                    subtitle: _costPerKmSubtitle,
                    icon: Icons.straighten_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Данные по пробегу',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Поделиться',
                        onPressed: _shareMileageSnapshot,
                        icon: const Icon(Icons.ios_share_outlined),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _buildMileageDataBlock(context),
                  const SizedBox(height: 20),

                  const Text(
                    'Данные по топливу',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  _buildFuelDataCard(context),
                  const SizedBox(height: 20),

                  const Text(
                    'Расходы по категориям',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),

                  ..._categories.map((c) {
                    final amount = _sumForCategoryInPeriod(c.id);
                    return _buildCategoryCard(
                      context,
                      title: c.title,
                      amount: amount,
                      total: total > 0 ? total : 1,
                      icon: c.icon,
                      color: c.color,
                      categoryId: c.id,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => c.id == 'fuel'
                              ? _fuelDetailScreen()
                              : c.detailScreen(context, widget.car),
                        ),
                      ),
                      onAdd: () => _openAddExpense(c.id, c.title),
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: SafeArea(
            top: false,
            child: EconomyActionsBar(
                showDocumentsEntry: widget.showDocumentsEntry,
                onScanReceipt: () => unawaited(_scanFuelReceipt()),
                onFuelDeals: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => EconomyFuelDealsScreen(car: widget.car),
                    ),
                  );
                },
                onInsuranceDeals: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          EconomyInsuranceDealsScreen(car: widget.car),
                    ),
                  );
                },
                onSavingsAnalytics: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => EconomySavingsScreen(car: widget.car),
                    ),
                  );
                },
                onOpenDocument: (kind) => unawaited(_openCarDocument(kind)),
                documentSubtitles: _documentSubtitles,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFuelDataCard(BuildContext context) {
    String periodLabel;
    switch (_fuelPeriod) {
      case _FuelPeriod.day:
        periodLabel = 'День';
        break;
      case _FuelPeriod.week:
        periodLabel = 'Неделя';
        break;
      case _FuelPeriod.month:
        periodLabel = 'Месяц';
        break;
      case _FuelPeriod.year:
        periodLabel = 'Год';
        break;
    }
    // Период для топливных расчётов (с учётом даты начала использования).
    final (calStart, _) = _periodRange(_fuelPeriodToExpense(_fuelPeriod));
    final (start, end) = _effectiveFuelPeriod(_fuelPeriod);
    final periodClipped = start.isAfter(calStart);

    final periodRefuels = _refuels
        .where((r) => _isInRange(r.date, start, end))
        .toList();
    // Расходы fuel без зеркала в refuels (добавление из деталки категории).
    final mirroredRefuelIds = _refuels.map((r) => r.id).toSet();
    final orphanFuelExpenses = (_expensesByCategory['fuel'] ?? const <ExpenseEntry>[])
        .where((e) => _isInRange(e.date, start, end))
        .where((e) => !mirroredRefuelIds.contains('fuel_${e.id}'))
        .toList();
    final tankStats = _fuelTankToTankStats(start, end);
    // Сумма литров всех заправок за выбранный период (карточка «Заправлено»).
    final refueledL =
        periodRefuels.fold<double>(0, (s, r) => s + r.volumeLiters);
    final fuelSum = periodRefuels.fold<int>(0, (s, r) => s + r.costRub) +
        orphanFuelExpenses.fold<int>(0, (s, e) => s + e.amountRub);
    final refuelsCount = periodRefuels.length + orphanFuelExpenses.length;

    // Пробег за период: телематика важнее коротких сегментов между заправками.
    final telemKm = _mileageKmInRange(start, end);
    final distanceKm = telemKm > 0
        ? telemKm.toDouble()
        : (tankStats?.km ?? _distanceKmFromRefuelOdometerAnchored(start, end));
    final avgConsumption = _formatAverageConsumptionLPer100(
      start: start,
      end: end,
      refueledL: refueledL,
    );

    final days = _daysInRange(start, end);
    final avgCostPerDay = fuelSum > 0
        ? (fuelSum / days).toStringAsFixed(0)
        : '—';
    final distanceLabel = distanceKm != null && distanceKm > 0
        ? '${_df.mileage(distanceKm.round())} за $days ${_daysWordRu(days)}'
        : null;
    final avgConsumptionText = avgConsumption != null
        ? '$avgConsumption л/100 км'
        : '— (${_consumptionMissingHint(start: start, end: end, refueledL: refueledL)})';
    return Card(
      elevation: HubTheme.cardElevation,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.local_gas_station_outlined,
                  color: Theme.of(context).colorScheme.primary,
                  size: 24,
                ),
                const SizedBox(width: 8),
                const Text(
                  'Период',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SegmentedButton<_FuelPeriod>(
              segments: const [
                ButtonSegment(value: _FuelPeriod.day, label: Text('Дн')),
                ButtonSegment(value: _FuelPeriod.week, label: Text('Нед')),
                ButtonSegment(value: _FuelPeriod.month, label: Text('Мес')),
                ButtonSegment(value: _FuelPeriod.year, label: Text('Год')),
              ],
              selected: {_fuelPeriod},
              style: _segmentedStyle(context),
              onSelectionChanged: (Set<_FuelPeriod> selected) {
                setState(() => _fuelPeriod = selected.first);
                unawaited(_loadTelemetryMileageForEconomy());
              },
            ),
            const SizedBox(height: 16),
            if (periodClipped)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Учёт с начала использования · $days ${_daysWordRu(days)}',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ),
            _fuelDataRow(
              'Заправлено',
              refueledL > 0 ? '${refueledL.toStringAsFixed(1)} л' : '—',
            ),
            const SizedBox(height: 8),
            _fuelDataRow('Общая стоимость', '$fuelSum ₽'),
            const SizedBox(height: 8),
            _fuelDataRow(
              'Количество заправок',
              refuelsCount > 0 ? '$refuelsCount' : '—',
            ),
            const SizedBox(height: 8),
            _fuelDataRow(
              'Средняя стоимость в день',
              avgCostPerDay != '—' ? '$avgCostPerDay ₽/день' : '—',
            ),
            if (distanceLabel != null) ...[
              const SizedBox(height: 8),
              _fuelDataRow('Пробег за период', distanceLabel),
            ],
            const SizedBox(height: 8),
            _fuelDataRow(
              'Средний расход за $periodLabel',
              avgConsumptionText,
            ),
          ],
        ),
      ),
    );
  }

  Widget _fuelDataRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 5,
          child: Text(
            label,
            style: TextStyle(color: HubTheme.mutedTextOf(context)),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 4,
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }

  /// Общий стиль для переключателей периода (без жёстких линий, только лёгкое затемнение)
  ButtonStyle _segmentedStyle(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ButtonStyle(
      shape: MaterialStateProperty.all(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      ),
      side: MaterialStateProperty.all(BorderSide(color: HubTheme.hairlineOf(context))),
      backgroundColor: MaterialStateProperty.resolveWith((states) {
        if (states.contains(MaterialState.selected)) {
          return scheme.primary;
        }
        return HubTheme.panelOf(context);
      }),
      foregroundColor: MaterialStateProperty.resolveWith((states) {
        if (states.contains(MaterialState.selected)) {
          return Colors.white;
        }
        return HubTheme.textOf(context);
      }),
      elevation: MaterialStateProperty.all(0),
      padding: MaterialStateProperty.all(
        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      ),
    );
  }

  Widget _buildStatCard({
    required String title,
    required String value,
    String? subtitle,
    required IconData icon,
    required Color color,
  }) {
    final bgColor = HubTheme.panelOf(context);
    return Card(
      elevation: 0,
      color: bgColor,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: HubTheme.subtleFillOf(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: HubTheme.textOf(context), size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontSize: 13.5, color: HubTheme.mutedTextOf(context)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                      color: HubTheme.textOf(context),
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: HubTheme.mutedTextOf(context),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryCard(
    BuildContext context, {
    required String title,
    required int amount,
    required int total,
    required IconData icon,
    required Color color,
    required String categoryId,
    required VoidCallback onTap,
    required VoidCallback onAdd,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: HubTheme.panelOf(context),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: HubTheme.subtleFillOf(context),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: HubTheme.textOf(context), size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                        color: HubTheme.textOf(context),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$amount ₽',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: HubTheme.mutedTextOf(context),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add_circle_outline, size: 22),
                onPressed: onAdd,
                tooltip: 'Добавить расход',
                color: HubTheme.mutedTextOf(context),
              ),
              Text(
                '$amount ₽',
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  color: HubTheme.textOf(context),
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right, size: 20, color: HubTheme.mutedTextOf(context)),
            ],
          ),
        ),
      ),
    );
  }
}

class ExpenseCategoryDetailScreen extends StatefulWidget {
  final Car car;
  final String categoryId;
  final String title;
  final IconData icon;

  const ExpenseCategoryDetailScreen({
    super.key,
    required this.car,
    required this.categoryId,
    required this.title,
    required this.icon,
  });

  @override
  State<ExpenseCategoryDetailScreen> createState() =>
      _ExpenseCategoryDetailScreenState();
}

class _ExpenseCategoryDetailScreenState
    extends State<ExpenseCategoryDetailScreen> {
  bool _loading = true;
  List<ExpenseEntry> _items = [];

  bool get _isInsurance => false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final prefs = await SharedPreferences.getInstance();
    final key = '$_keyExpensesPrefix${widget.car.id}_${widget.categoryId}';
    final list = prefs.getStringList(key) ?? <String>[];
    final out = <ExpenseEntry>[];
    for (final s in list) {
      try {
        out.add(
          ExpenseEntry.fromJson(
            Map<String, dynamic>.from(jsonDecode(s) as Map),
          ),
        );
      } catch (_) {}
    }
    out.sort((a, b) => _parseDate(b.date).compareTo(_parseDate(a.date)));
    if (!mounted) return;
    setState(() {
      _items = out;
      _loading = false;
    });
  }

  DateTime _parseDate(String dateStr) {
    final s = dateStr.trim();
    if (s.isEmpty) return DateTime.fromMillisecondsSinceEpoch(0);
    final dotted = RegExp(r'^(\d{1,2})\.(\d{1,2})\.(\d{4})$').firstMatch(s);
    if (dotted != null) {
      final d = int.tryParse(dotted.group(1) ?? '');
      final m = int.tryParse(dotted.group(2) ?? '');
      final y = int.tryParse(dotted.group(3) ?? '');
      if (d != null && m != null && y != null) return DateTime(y, m, d);
    }
    final iso = DateTime.tryParse(s);
    if (iso != null) {
      final local = iso.toLocal();
      return DateTime(local.year, local.month, local.day);
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    final key = '$_keyExpensesPrefix${widget.car.id}_${widget.categoryId}';
    await prefs.setStringList(
      key,
      _items.map((e) => jsonEncode(e.toJson())).toList(),
    );
  }

  Future<void> _upsertFuelRefuelMirror(ExpenseEntry entry) async {
    if (widget.categoryId != 'fuel' || entry.amountRub <= 0) return;
    final prefs = await SharedPreferences.getInstance();
    final refuelsKey = '$_keyRefuelsPrefix${widget.car.id}';
    final raw = prefs.getStringList(refuelsKey) ?? <String>[];
    final id = 'fuel_${entry.id}';
    final next = <String>[];
    var replaced = false;
    for (final s in raw) {
      try {
        final map = Map<String, dynamic>.from(jsonDecode(s) as Map);
        if ((map['id']?.toString() ?? '') == id) {
          final prevVol = (map['volumeLiters'] is num)
              ? (map['volumeLiters'] as num).toDouble()
              : double.tryParse(map['volumeLiters']?.toString() ?? '') ?? 0.0;
          final prevMileage = map['mileageKm'] as int?;
          next.add(
            jsonEncode(
              RefuelEntry(
                id: id,
                date: entry.date,
                place: (map['place']?.toString().trim().isNotEmpty == true)
                    ? map['place'].toString()
                    : RefuelEntry.defaultPlaceLabel,
                volumeLiters: prevVol,
                costRub: entry.amountRub,
                mileageKm: prevMileage,
              ).toJson(),
            ),
          );
          replaced = true;
          continue;
        }
      } catch (_) {}
      next.add(s);
    }
    if (!replaced) {
      next.insert(
        0,
        jsonEncode(
          RefuelEntry(
            id: id,
            date: entry.date,
            place: RefuelEntry.defaultPlaceLabel,
            volumeLiters: 0,
            costRub: entry.amountRub,
            mileageKm: widget.car.currentMileage > 0
                ? widget.car.currentMileage
                : null,
          ).toJson(),
        ),
      );
    }
    await prefs.setStringList(refuelsKey, next);
  }

  Future<void> _removeFuelRefuelMirror(String expenseId) async {
    if (widget.categoryId != 'fuel') return;
    final prefs = await SharedPreferences.getInstance();
    final refuelsKey = '$_keyRefuelsPrefix${widget.car.id}';
    final raw = prefs.getStringList(refuelsKey) ?? <String>[];
    final id = 'fuel_$expenseId';
    final next = raw.where((s) {
      try {
        final map = Map<String, dynamic>.from(jsonDecode(s) as Map);
        return (map['id']?.toString() ?? '') != id;
      } catch (_) {
        return true;
      }
    }).toList();
    await prefs.setStringList(refuelsKey, next);
  }

  Future<void> _add() async {
    final entryId = DateTime.now().millisecondsSinceEpoch.toString();
    final result = await showDialog<_ExpenseFormResult>(
      context: context,
      builder: (ctx) => _ExpenseEntryFormDialog(
        title: 'Добавить расход: ${widget.title}',
        isInsurance: _isInsurance,
        carId: widget.car.id,
        entryId: entryId,
      ),
    );
    if (result == null) return;

    final entry = ExpenseEntry(
      id: entryId,
      categoryId: widget.categoryId,
      date: result.date,
      amountRub: result.amountRub,
      note: result.note,
      insurer: result.insurer,
      policyNumber: result.policyNumber,
      policyValidFrom: result.policyValidFrom,
      policyValidTo: result.policyValidTo,
      policyFilePath: result.policyFilePath,
    );
    setState(() {
      _items.insert(0, entry);
      _items.sort((a, b) => _parseDate(b.date).compareTo(_parseDate(a.date)));
    });
    await _upsertFuelRefuelMirror(entry);
    await _save();
  }

  Future<void> _edit(ExpenseEntry entry) async {
    final result = await showDialog<_ExpenseFormResult>(
      context: context,
      builder: (ctx) => _ExpenseEntryFormDialog(
        title: 'Редактировать расход',
        isInsurance: _isInsurance,
        carId: widget.car.id,
        entryId: entry.id,
        initial: entry,
      ),
    );
    if (result == null) return;

    final updated = ExpenseEntry(
      id: entry.id,
      categoryId: widget.categoryId,
      date: result.date,
      amountRub: result.amountRub,
      note: result.note,
      insurer: result.insurer,
      policyNumber: result.policyNumber,
      policyValidFrom: result.policyValidFrom,
      policyValidTo: result.policyValidTo,
      policyFilePath: result.policyFilePath,
    );
    setState(() {
      final i = _items.indexWhere((e) => e.id == entry.id);
      if (i >= 0) {
        _items[i] = updated;
        _items.sort((a, b) => _parseDate(b.date).compareTo(_parseDate(a.date)));
      }
    });
    await _upsertFuelRefuelMirror(updated);
    await _save();
  }

  Future<void> _delete(ExpenseEntry entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить запись?'),
        content: Text('${entry.date} · ${entry.amountRub} ₽'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _items.removeWhere((e) => e.id == entry.id);
    });
    await _removeFuelRefuelMirror(entry.id);
    await _save();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        foregroundColor: Theme.of(context).colorScheme.primary,
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_isInsurance) ...[
                    _buildInsuranceCurrentCard(),
                    const SizedBox(height: 12),
                  ],
                  if (_items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Пока нет записей. Добавьте расход кнопкой "+" на экране экономики или здесь.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: HubTheme.mutedTextOf(context)),
                      ),
                    )
                  else
                    ..._items.map(
                      (e) => Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Icon(
                            widget.icon,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          title: Text(
                            e.note != null && e.note!.trim().isNotEmpty
                                ? e.note!.trim()
                                : (_isInsurance &&
                                          (e.policyNumber ?? '')
                                              .trim()
                                              .isNotEmpty
                                      ? 'Полис ${e.policyNumber}'
                                      : 'Расход'),
                          ),
                          subtitle: Text(
                            _isInsurance ? _insuranceSubtitle(e) : e.date,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${e.amountRub} ₽',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 20),
                                onPressed: () => _edit(e),
                                tooltip: 'Редактировать',
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 20,
                                  color: Colors.red,
                                ),
                                onPressed: () => _delete(e),
                                tooltip: 'Удалить',
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _add,
        child: const Icon(Icons.add_outlined),
      ),
    );
  }

  String _insuranceSubtitle(ExpenseEntry e) {
    final parts = <String>[];
    parts.add(e.date);
    if ((e.insurer ?? '').trim().isNotEmpty) parts.add(e.insurer!.trim());
    if ((e.policyValidFrom ?? '').trim().isNotEmpty ||
        (e.policyValidTo ?? '').trim().isNotEmpty) {
      parts.add(
        '${(e.policyValidFrom ?? '').trim().isEmpty ? '—' : e.policyValidFrom} → ${(e.policyValidTo ?? '').trim().isEmpty ? '—' : e.policyValidTo}',
      );
    }
    if ((e.policyFilePath ?? '').trim().isNotEmpty) {
      parts.add('📎 ${_policyFileDisplayName(e.policyFilePath)}');
    }
    return parts.join(' · ');
  }

  bool _hasInsuranceDetails(ExpenseEntry e) {
    return (e.policyNumber ?? '').trim().isNotEmpty ||
        (e.insurer ?? '').trim().isNotEmpty ||
        (e.policyValidFrom ?? '').trim().isNotEmpty ||
        (e.policyValidTo ?? '').trim().isNotEmpty ||
        (e.policyFilePath ?? '').trim().isNotEmpty;
  }

  bool _isInsuranceActive(ExpenseEntry e, DateTime today) {
    final from = _parseDateOptional(e.policyValidFrom);
    final to = _parseDateOptional(e.policyValidTo);
    if (from != null && today.isBefore(from)) return false;
    if (to != null && today.isAfter(to)) return false;
    return true;
  }

  int _compareInsuranceEntries(ExpenseEntry a, ExpenseEntry b) {
    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    final activeA = _isInsuranceActive(a, day);
    final activeB = _isInsuranceActive(b, day);
    if (activeA != activeB) return activeA ? -1 : 1;

    final endA = _parseDateOptional(a.policyValidTo) ?? _parseDate(a.date);
    final endB = _parseDateOptional(b.policyValidTo) ?? _parseDate(b.date);
    final byEnd = endB.compareTo(endA);
    if (byEnd != 0) return byEnd;

    final fileA = (a.policyFilePath ?? '').trim().isNotEmpty ? 1 : 0;
    final fileB = (b.policyFilePath ?? '').trim().isNotEmpty ? 1 : 0;
    if (fileA != fileB) return fileB - fileA;

    return _parseDate(b.date).compareTo(_parseDate(a.date));
  }

  ExpenseEntry? _currentInsuranceEntry() {
    final candidates = _items.where(_hasInsuranceDetails).toList();
    if (candidates.isEmpty) return null;
    candidates.sort(_compareInsuranceEntries);
    return candidates.first;
  }

  String? _resolvePolicyFilePath(ExpenseEntry? current) {
    bool hasFile(ExpenseEntry e) =>
        (e.policyFilePath ?? '').trim().isNotEmpty;

    if (current != null && hasFile(current)) {
      return current.policyFilePath!.trim();
    }

    if (current != null && (current.policyNumber ?? '').trim().isNotEmpty) {
      final number = current.policyNumber!.trim();
      for (final e in _items) {
        if (e.policyNumber?.trim() == number && hasFile(e)) {
          return e.policyFilePath!.trim();
        }
      }
    }

    final withFile = _items.where(hasFile).toList();
    if (withFile.isEmpty) return null;
    withFile.sort((a, b) => _parseDate(b.date).compareTo(_parseDate(a.date)));
    return withFile.first.policyFilePath!.trim();
  }

  Future<void> _attachPolicyToCurrent() async {
    final current = _currentInsuranceEntry();
    if (current == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Сначала добавьте запись о страховке'),
        ),
      );
      return;
    }

    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      withData: true,
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) return;

    final file = result.files.single;
    final saved = await _persistInsurancePolicyFile(
      file: file,
      carId: widget.car.id,
      entryId: current.id,
    );
    if (saved == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось сохранить файл полиса')),
      );
      return;
    }

    setState(() {
      final i = _items.indexWhere((e) => e.id == current.id);
      if (i >= 0) {
        final e = _items[i];
        _items[i] = ExpenseEntry(
          id: e.id,
          categoryId: e.categoryId,
          date: e.date,
          amountRub: e.amountRub,
          note: e.note,
          insurer: e.insurer,
          policyNumber: e.policyNumber,
          policyValidFrom: e.policyValidFrom,
          policyValidTo: e.policyValidTo,
          policyFilePath: saved,
        );
      }
    });
    await _save();
  }

  DateTime? _parseDateOptional(String? dateStr) {
    if (dateStr == null || dateStr.trim().isEmpty) return null;
    final parts = dateStr.trim().split('.');
    if (parts.length != 3) return null;
    final d = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final y = int.tryParse(parts[2]);
    if (d == null || m == null || y == null) return null;
    return DateTime(y, m, d);
  }

  Widget _buildInsuranceCurrentCard() {
    final current = _currentInsuranceEntry();
    final title = current == null
        ? 'Текущая страховка'
        : (current.policyNumber ?? '').trim().isNotEmpty
            ? 'Текущая страховка: ${current.policyNumber}'
            : 'Текущая страховка';
    final insurer = current?.insurer?.trim();
    final from = current?.policyValidFrom?.trim();
    final to = current?.policyValidTo?.trim();
    final filePath = _resolvePolicyFilePath(current);
    final hasFile = filePath != null && filePath.isNotEmpty;
    return Card(
      elevation: HubTheme.cardElevation,
      color: HubTheme.softPanel,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            _infoRow(
              'Страховая',
              (insurer != null && insurer.isNotEmpty) ? insurer : '—',
            ),
            _infoRow(
              'Срок действия',
              ((from != null && from.isNotEmpty) ||
                      (to != null && to.isNotEmpty))
                  ? '${from?.isNotEmpty == true ? from : '—'} → ${to?.isNotEmpty == true ? to : '—'}'
                  : '—',
            ),
            _infoRow(
              'Файл',
              hasFile ? _policyFileDisplayName(filePath) : '—',
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: hasFile
                        ? () => _openPolicyFile(context, filePath)
                        : null,
                    icon: const Icon(Icons.open_in_new_outlined, size: 18),
                    label: const Text('Открыть полис'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: current == null ? null : _attachPolicyToCurrent,
                    icon: const Icon(Icons.attach_file_outlined, size: 18),
                    label: Text(hasFile ? 'Заменить' : 'Прикрепить'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(label, style: TextStyle(color: HubTheme.mutedTextOf(context))),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 7,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddExpenseDialog extends StatefulWidget {
  final String categoryId;
  final String categoryTitle;
  final Future<void> Function(String date, int amount, double? volumeLiters)
  onSave;
  final int? initialAmountRub;
  final double? initialVolumeLiters;

  const _AddExpenseDialog({
    required this.categoryId,
    required this.categoryTitle,
    required this.onSave,
    this.initialAmountRub,
    this.initialVolumeLiters,
  });

  @override
  State<_AddExpenseDialog> createState() => _AddExpenseDialogState();
}

class _AddExpenseDialogState extends State<_AddExpenseDialog> {
  late TextEditingController _dateController;
  late TextEditingController _amountController;
  late TextEditingController _volumeController;
  bool _saving = false;

  static String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  @override
  void initState() {
    super.initState();
    _dateController = TextEditingController(text: _formatDate(DateTime.now()));
    _amountController = TextEditingController(
      text: widget.initialAmountRub != null ? '${widget.initialAmountRub}' : '',
    );
    _volumeController = TextEditingController(
      text: widget.initialVolumeLiters != null
          ? widget.initialVolumeLiters!.toStringAsFixed(2)
          : '',
    );
  }

  @override
  void dispose() {
    _dateController.dispose();
    _amountController.dispose();
    _volumeController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final parts = _dateController.text.split('.');
    DateTime initial = DateTime.now();
    if (parts.length == 3) {
      final d = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      final y = int.tryParse(parts[2]);
      if (d != null && m != null && y != null) initial = DateTime(y, m, d);
    }
    final picked = await showAppDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) _dateController.text = _formatDate(picked);
  }

  Future<void> _save() async {
    final amount = parseRubRounded(_amountController.text.trim());
    if (amount == null || amount < 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Введите сумму (₽)')));
      return;
    }
    double? volume;
    if (widget.categoryId == 'fuel') {
      volume = double.tryParse(
        _volumeController.text.trim().replaceAll(',', '.'),
      );
      if (volume == null || volume <= 0) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Укажите объём (л)')));
        return;
      }
    }
    setState(() => _saving = true);
    await widget.onSave(_dateController.text.trim(), amount, volume);
    setState(() => _saving = false);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Добавить расход: ${widget.categoryTitle}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _dateController,
                  decoration: const InputDecoration(
                    labelText: 'Дата',
                    border: OutlineInputBorder(),
                  ),
                  readOnly: true,
                  onTap: _pickDate,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.calendar_today_outlined),
                onPressed: _pickDate,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (widget.categoryId == 'fuel') ...[
            TextField(
              controller: _volumeController,
              decoration: const InputDecoration(
                labelText: 'Объём (л)',
                border: OutlineInputBorder(),
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
              ],
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _amountController,
            decoration: const InputDecoration(
              labelText: 'Сумма (₽)',
              border: OutlineInputBorder(),
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Отмена'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Сохранить'),
        ),
      ],
    );
  }
}
