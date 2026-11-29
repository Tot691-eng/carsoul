import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import '../models/car.dart';
import '../models/repair_entry.dart';
import '../models/expense_entry.dart';
import '../providers/auth_provider.dart';
import '../services/app_context_service.dart';
import '../services/car_cloud_sync_service.dart';
import '../services/my_garage_activity_service.dart';
import '../services/repair_component_update_service.dart';
import '../widgets/tab_circle_action_button.dart';
import '../utils/distance_format.dart';
import '../ui/hub_theme.dart';
import 'add_edit_repair_screen.dart';

const _keyRepairsPrefix = 'repairs_car_';
const _keyTrashPrefix = 'repairs_trash_car_';

/// Экран истории ремонтов
class HistoryScreen extends StatefulWidget {
  final Car car;
  /// Вызывается при нажатии «Показать на карте» в экране ближайших СТО — переключает на карту и запускает поиск СТО.
  final VoidCallback? onShowStoOnMap;
  /// После обновления компонентов из записи ремонта — чтобы экран «Сервис» перечитал SharedPreferences.
  final VoidCallback? onServiceComponentsChanged;
  /// Без собственного AppBar — внутри [HubTabHostScreen].
  final bool embedInParent;

  const HistoryScreen({
    super.key,
    required this.car,
    this.onShowStoOnMap,
    this.onServiceComponentsChanged,
    this.embedInParent = false,
  });

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _isLoading = false;
  List<RepairEntry> _repairs = [];
  List<RepairEntry> _trash = [];
  Timer? _garageBadgeTimer;
  /// Показать записи из корзины внизу списка (по умолчанию скрыто).
  bool _trashSectionVisible = false;

  @override
  void initState() {
    super.initState();
    _loadRepairs();
    _refreshGarageBadge();
    _garageBadgeTimer = Timer.periodic(
      const Duration(minutes: 2),
      (_) => _refreshGarageBadge(),
    );
  }

  @override
  void dispose() {
    _garageBadgeTimer?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _refreshGarageBadge() async {
    if (!mounted) return;
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final userId = auth.userId;
      if (!auth.isAuthenticated ||
          auth.isDemoAccount ||
          auth.isTestAccount ||
          auth.isTest2Account ||
          userId == null ||
          userId <= 0) {
        MyGarageActivityService.badgeCount.value = 0;
        return;
      }
      await MyGarageActivityService.refresh(
        auth.apiService,
        currentUserId: userId,
      );
    } catch (_) {}
  }

  Future<void> _loadRepairs() async {
    setState(() => _isLoading = true);
    final prefs = await SharedPreferences.getInstance();
    final key = '$_keyRepairsPrefix${widget.car.id}';
    final trashKey = '$_keyTrashPrefix${widget.car.id}';
    final jsonList = prefs.getStringList(key);
    final trashList = prefs.getStringList(trashKey);
    setState(() {
      _repairs = (jsonList ?? [])
          .map((s) => RepairEntry.fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map)))
          .toList();
      _repairs.sort((a, b) => _parseDate(b.date).compareTo(_parseDate(a.date)));
      _trash = (trashList ?? [])
          .map((s) => RepairEntry.fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map)))
          .toList();
      _trash.sort((a, b) => _parseDate(b.date).compareTo(_parseDate(a.date)));
      _isLoading = false;
    });
  }

  Future<void> _saveTrash(List<RepairEntry> list) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '$_keyTrashPrefix${widget.car.id}';
    await prefs.setStringList(key, list.map((e) => jsonEncode(e.toJson())).toList());
  }

  Future<void> _moveAllToTrash() async {
    for (final r in _repairs) {
      await AppContextService.removeMaintenanceExpenseForRepair(widget.car.id, r.id);
    }
    setState(() {
      _trash = [..._trash, ..._repairs];
      _repairs = [];
    });
    await _saveRepairsToList(_repairs);
    await _saveTrash(_trash);
  }

  Future<void> _deleteRepair(RepairEntry repair) async {
    await AppContextService.removeMaintenanceExpenseForRepair(widget.car.id, repair.id);
    setState(() {
      _repairs = _repairs.where((e) => e.id != repair.id).toList();
      _trash = [..._trash, repair]..sort((a, b) => _parseDate(b.date).compareTo(_parseDate(a.date)));
    });
    await _saveRepairsToList(_repairs);
    await _saveTrash(_trash);
  }

  Future<void> _restoreFromTrash(RepairEntry repair) async {
    await AppContextService.restoreMaintenanceExpenseForRepair(widget.car.id, repair);
    setState(() {
      _trash = _trash.where((e) => e.id != repair.id).toList();
      if (_trash.isEmpty) _trashSectionVisible = false;
      _repairs = [..._repairs, repair]..sort((a, b) => _parseDate(b.date).compareTo(_parseDate(a.date)));
    });
    await _saveRepairsToList(_repairs);
    await _saveTrash(_trash);
  }

  DateTime _parseDate(String dateStr) {
    final parts = dateStr.split('.');
    if (parts.length != 3) return DateTime.now();
    final d = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final y = int.tryParse(parts[2]);
    if (d == null || m == null || y == null) return DateTime.now();
    return DateTime(y, m, d);
  }

  Future<void> _saveRepairsToList(List<RepairEntry> list) async {
    final prefs = await SharedPreferences.getInstance();
    final key = '$_keyRepairsPrefix${widget.car.id}';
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
  }

  Future<void> _refreshData() async {
    await _loadRepairs();
  }

  Future<void> _promptComponentUpdatesAfterNewRepair(RepairEntry entry) async {
    final names = entry.services.map((s) => s.name).where((n) => n.trim().isNotEmpty).toList();
    final matched = RepairComponentUpdateService.matchComponentsFromWorkNames(names);
    if (matched.isEmpty) return;

    final eligible = await RepairComponentUpdateService.listEligibleUpdates(
      car: widget.car,
      repair: entry,
      matchedIds: matched,
    );
    if (eligible.isEmpty || !mounted) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Обновить состояние компонентов?'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'По названиям работ распознаны компоненты из раздела «Сервис». '
                'Записать для них пробег и дату из этой записи ремонта?',
              ),
              const SizedBox(height: 12),
              ...eligible.map(
                (e) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('• ${e.title}'),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Если для компонента в «Сервисе» уже указана более поздняя замена, он не предлагается к обновлению.',
                style: TextStyle(fontSize: 12, color: HubTheme.mutedTextOf(context)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Нет')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Да, обновить')),
        ],
      ),
    );

    if (ok == true && mounted) {
      await RepairComponentUpdateService.applyRepairToComponents(
        car: widget.car,
        repair: entry,
        componentIds: eligible.map((e) => e.id).toList(),
      );
      widget.onServiceComponentsChanged?.call();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Данные компонентов обновлены')),
        );
      }
    }
  }

  Future<void> _addRepair() async {
    final entry = await Navigator.of(context).push<RepairEntry?>(
      MaterialPageRoute(
        builder: (context) => const AddEditRepairScreen(repair: null),
      ),
    );
    if (entry == null || !mounted) return;
    setState(() {
      _repairs.insert(0, entry);
      _repairs.sort((a, b) => _parseDate(b.date).compareTo(_parseDate(a.date)));
    });
    await _saveRepairsToList(_repairs);
    final expense = ExpenseEntry(
      id: 'rep_${entry.id}',
      categoryId: 'maintenance',
      date: entry.date,
      amountRub: entry.cost,
      note: 'Ремонт: ${entry.station}',
    );
    await AppContextService.addExpense(widget.car.id, 'maintenance', expense);
    await _promptComponentUpdatesAfterNewRepair(entry);
  }

  Future<void> _syncMaintenanceExpenseForRepair(RepairEntry repair) async {
    if (repair.id.startsWith('exp_')) {
      final eid = repair.id.substring(4);
      await AppContextService.updateExpense(
        widget.car.id,
        'maintenance',
        ExpenseEntry(
          id: eid,
          categoryId: 'maintenance',
          date: repair.date,
          amountRub: repair.cost,
          note: 'Ремонт: ${repair.station}',
        ),
      );
    } else {
      await AppContextService.updateExpense(
        widget.car.id,
        'maintenance',
        ExpenseEntry(
          id: 'rep_${repair.id}',
          categoryId: 'maintenance',
          date: repair.date,
          amountRub: repair.cost,
          note: 'Ремонт: ${repair.station}',
        ),
      );
    }
  }

  Future<void> _editRepair(RepairEntry repair) async {
    final updated = await Navigator.of(context).push<RepairEntry?>(
      MaterialPageRoute(
        builder: (context) => AddEditRepairScreen(repair: repair),
      ),
    );
    if (updated == null || !mounted) return;
    setState(() {
      final i = _repairs.indexWhere((e) => e.id == updated.id);
      if (i >= 0) {
        _repairs[i] = updated;
      } else {
        _repairs.insert(0, updated);
      }
      _repairs.sort((a, b) => _parseDate(b.date).compareTo(_parseDate(a.date)));
    });
    await _saveRepairsToList(_repairs);
    await _syncMaintenanceExpenseForRepair(updated);
  }

  Future<void> _downloadOrder(RepairEntry repair) async {
    final buffer = StringBuffer();
    buffer.writeln('ЗАКАЗ-НАРЯД');
    buffer.writeln('Дата: ${repair.date}');
    buffer.writeln('Пробег: ${DistanceFormat.of(context, listen: false).mileage(repair.mileage)}');
    buffer.writeln('СТО: ${repair.station}');
    buffer.writeln('');
    buffer.writeln('Выполненные работы:');
    for (final s in repair.services) {
      buffer.writeln('  • ${s.name} — ${s.cost} ₽');
    }
    buffer.writeln('');
    buffer.writeln('Итого: ${repair.cost} ₽');
    final text = buffer.toString();

    try {
      await Share.share(
        text,
        subject: 'Заказ-наряд ${repair.station} ${repair.date}',
        sharePositionOrigin: Rect.zero,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Заказ-наряд готов к отправке')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка: $e')),
        );
      }
    }
  }

  void _launchUrl(String? url) async {
    if (url == null || url.isEmpty) return;
    String u = url.trim();
    if (!u.startsWith('http') && !u.startsWith('tel:') && !u.startsWith('mailto:')) {
      if (u.contains('@')) {
        u = 'mailto:$u';
      } else if (RegExp(r'^[\d\s\+\-\(\)]+$').hasMatch(u.replaceAll(' ', ''))) {
        u = 'tel:${u.replaceAll(RegExp(r'[\s\-\(\)]'), '')}';
      } else {
        u = 'https://t.me/${u.replaceFirst(RegExp(r'^@?'), '')}';
      }
    }
    final uri = Uri.tryParse(u);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final hasTrash = _trash.isNotEmpty;
    final showTrashBlock = hasTrash && _trashSectionVisible;
    final trashCount = showTrashBlock ? (1 + _trash.length) : 0;
    final emptyAll = _repairs.isEmpty && !hasTrash;

    final bottomReserve = TabCircleActionAnchor.listBottomClearance(context);
    final showActionsRow = _repairs.isNotEmpty || hasTrash;

    Widget content;
    if (emptyAll) {
      content = Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.build_circle_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'Нет записей о ремонтах',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              'Нажмите «Добавить» внизу экрана',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      );
    } else {
      content = RefreshIndicator(
        onRefresh: _refreshData,
        child: ListView.builder(
          controller: _scrollController,
          padding: EdgeInsets.fromLTRB(16, 16, 16, bottomReserve),
          itemCount: (showActionsRow ? 1 : 0) + _repairs.length + trashCount,
          itemBuilder: (context, index) {
            if (showActionsRow && index == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (hasTrash) ...[
                      IconButton(
                        onPressed: () {
                          setState(() => _trashSectionVisible = !_trashSectionVisible);
                        },
                        tooltip: _trashSectionVisible ? 'Скрыть корзину' : 'Показать корзину',
                        icon: Badge(
                          label: Text('${_trash.length}'),
                          child: Icon(
                            _trashSectionVisible
                                ? Icons.visibility_off_outlined
                                : Icons.delete_sweep_outlined,
                            size: 22,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    TextButton.icon(
                      onPressed: _repairs.isEmpty ? null : () async {
                        final confirm = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Удалить всё?'),
                            content: const Text(
                              'Все записи о ремонтах по этому автомобилю будут перемещены в корзину. Их можно восстановить.',
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
                              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить всё')),
                            ],
                          ),
                        );
                        if (confirm == true && mounted) {
                          await _moveAllToTrash();
                        }
                      },
                      icon: const Icon(Icons.delete_outline, size: 20),
                      label: const Text('Удалить всё'),
                    ),
                  ],
                ),
              );
            }
            final repairStart = showActionsRow ? 1 : 0;
            if (index < repairStart + _repairs.length) {
              final repair = _repairs[index - repairStart];
              return _buildRepairCard(repair);
            }
            if (showTrashBlock && index == repairStart + _repairs.length) {
              return Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 8),
                child: Row(
                  children: [
                    Icon(Icons.delete_sweep_outlined, size: 20, color: Colors.grey.shade600),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Корзина',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: HubTheme.mutedTextOf(context),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(() => _trashSectionVisible = false),
                      tooltip: 'Скрыть корзину',
                      icon: const Icon(Icons.visibility_off_outlined, size: 22),
                    ),
                  ],
                ),
              );
            }
            if (showTrashBlock && index > repairStart + _repairs.length) {
              final trashIndex = index - (repairStart + _repairs.length + 1);
              return _buildTrashCard(_trash[trashIndex]);
            }
            return const SizedBox.shrink();
          },
        ),
      );
    }

    final stack = Stack(
      children: [
        Positioned.fill(child: content),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                TabCircleActionAnchor.cornerSideInset,
                0,
                TabCircleActionAnchor.cornerSideInset,
                TabCircleActionAnchor.bottomInset,
              ),
              child: Builder(
                builder: (context) {
                  return Align(
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TabCircleActionButton(
                          icon: Icons.add_outlined,
                          label: 'Добавить',
                          onTap: _addRepair,
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );

    if (widget.embedInParent) {
      return ColoredBox(
        color: HubTheme.pageOf(context),
        child: stack,
      );
    }

    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        title: const Text('История ремонтов'),
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
      ),
      body: stack,
    );
  }

  Widget _buildTrashCard(RepairEntry repair) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: HubTheme.cardElevation,
      color: HubTheme.panelOf(context),
      child: ListTile(
        title: Text(repair.date, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text('${repair.station} · ${repair.cost} ₽'),
        trailing: FilledButton.tonalIcon(
          icon: const Icon(Icons.restore_outlined, size: 20),
          label: const Text('Восстановить'),
          onPressed: () => _restoreFromTrash(repair),
        ),
      ),
    );
  }

  Widget _buildRepairCard(RepairEntry repair) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: HubTheme.panelOf(context),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        title: Text(
          repair.date,
          style: TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.w600,
            color: HubTheme.textOf(context),
          ),
        ),
        subtitle: Text(
          DistanceFormat.of(context).mileage(repair.mileage),
          style: TextStyle(
            color: HubTheme.mutedTextOf(context),
            fontSize: 13.5,
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: Icon(Icons.delete_outline, size: 20, color: HubTheme.mutedTextOf(context)),
              tooltip: 'Удалить (в корзину)',
              onPressed: () async {
                final confirm = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Удалить запись?'),
                    content: Text('Ремонт ${repair.date} (${repair.station}) будет перемещён в корзину. Можно восстановить.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
                    ],
                  ),
                );
                if (confirm == true && mounted) await _deleteRepair(repair);
              },
            ),
            Text(
              '${repair.cost} ₽',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: HubTheme.textOf(context),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down,
              color: HubTheme.mutedTextOf(context),
            ),
          ],
        ),
        children: [
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                Icons.build_outlined,
                size: 16,
                color: HubTheme.mutedTextOf(context),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  repair.station,
                  style: TextStyle(
                    color: HubTheme.mutedTextOf(context),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (repair.phone != null || repair.telegram != null || repair.email != null) ...[
                if (repair.phone != null)
                  IconButton(
                    icon: const Icon(Icons.phone_outlined),
                    onPressed: () => _launchUrl(repair.phone),
                    tooltip: 'Позвонить',
                    style: IconButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                if (repair.telegram != null)
                  IconButton(
                    icon: const Icon(Icons.send_outlined),
                    onPressed: () => _launchUrl(repair.telegram!.startsWith('http') ? repair.telegram : 'https://t.me/${repair.telegram!.replaceFirst(RegExp(r'^@'), '')}'),
                    tooltip: 'Telegram',
                    style: IconButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                if (repair.email != null)
                  IconButton(
                    icon: const Icon(Icons.email_outlined),
                    onPressed: () => _launchUrl('mailto:${repair.email}'),
                    tooltip: 'Написать',
                    style: IconButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.primary,
                    ),
                  ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: () => _downloadOrder(repair),
                icon: const Icon(Icons.download_outlined, size: 20),
                label: const Text('Скачать заказ-наряд'),
              ),
              if (repair.isManual)
                IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _editRepair(repair),
                  tooltip: 'Редактировать',
                ),
            ],
          ),
          Text(
            'Выполненные работы:',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: HubTheme.mutedTextOf(context),
            ),
          ),
          const SizedBox(height: 6),
          ...repair.services.map((service) {
            return Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const Icon(
                          Icons.check_circle_outline,
                          size: 16,
                          color: HubTheme.statusOk,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            service.name,
                            style: TextStyle(color: HubTheme.textOf(context)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${service.cost} ₽',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: HubTheme.textOf(context),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
