import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/car.dart';
import '../providers/auth_provider.dart';
import '../ui/hub_theme.dart';

/// Семейный доступ: владелец показывает код, второй телефон его вводит.
class FamilyAccessScreen extends StatefulWidget {
  const FamilyAccessScreen({super.key, required this.car});

  final Car car;

  @override
  State<FamilyAccessScreen> createState() => _FamilyAccessScreenState();
}

class _FamilyAccessScreenState extends State<FamilyAccessScreen> {
  final _code = TextEditingController();
  String? _invite;
  String? _status;
  bool _busy = false;
  bool _loading = true;
  bool _isOwner = true;
  bool _garageChanged = false;
  List<_ShareMember> _members = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_refreshStatus());
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _refreshStatus() async {
    setState(() {
      _loading = true;
      _status = null;
    });
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      final res = await api.getCarShareStatus(widget.car.id);
      if (!mounted) return;
      final membersRaw = (res['members'] as List?) ?? const [];
      setState(() {
        _isOwner = res['is_owner'] == true;
        _invite = (res['active_code'] ?? '').toString().trim().isEmpty
            ? null
            : (res['active_code'] ?? '').toString().trim();
        _members = membersRaw
            .whereType<Map>()
            .map((e) => _ShareMember.fromJson(Map<String, dynamic>.from(e)))
            .toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      // Старый сервер без /share — экран всё равно даёт создать/ввести код.
      setState(() {
        _loading = false;
        _isOwner = true;
        _members = const [];
      });
    }
  }

  Future<void> _create() async {
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      final res = await api.createCarShareInvite(widget.car.id);
      final code = (res['code'] ?? '').toString().trim();
      if (!mounted) return;
      setState(() {
        _invite = code.isEmpty ? null : code;
        _isOwner = true;
        _status = code.isEmpty
            ? 'Сервер вернул пустой код. Попробуйте ещё раз.'
            : 'Покажите этот код второму телефону — он введёт его в поле ниже.';
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '').trim();
      setState(() {
        _status = msg.isNotEmpty
            ? msg
            : 'Не удалось создать код. Проверьте интернет и попробуйте снова.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _redeem() async {
    final raw = _code.text.trim();
    if (raw.length < 4) {
      setState(() => _status = 'Введите код с телефона владельца.');
      return;
    }
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      final res = await api.redeemCarShare(raw);
      final name = (res['nickname'] ?? res['brand'] ?? 'машина').toString();
      if (!mounted) return;
      _garageChanged = true;
      setState(() {
        _status = 'Готово: «$name» в вашем гараже. Обновите список машин.';
        _code.clear();
      });
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '').trim();
      setState(() {
        _status = msg.isNotEmpty ? msg : 'Код не подошёл или уже не действует.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke(_ShareMember m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Отозвать доступ?'),
        content: Text(
          'У ${m.displayName} пропадёт эта машина из гаража.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Отозвать'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      await api.revokeCarShareMember(widget.car.id, m.userId);
      if (!mounted) return;
      setState(() => _status = 'Доступ для ${m.displayName} отозван.');
      await _refreshStatus();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _status = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leave() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Убрать машину?'),
        content: const Text(
          'Авто пропадёт из вашего гаража. Владелец сможет снова пригласить по коду.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Убрать'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      await api.leaveCarShare(widget.car.id);
      if (!mounted) return;
      _garageChanged = true;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _status = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.of(context).pop(_garageChanged ? true : null);
      },
      child: Scaffold(
        backgroundColor: HubTheme.pageOf(context),
        appBar: AppBar(
          backgroundColor: HubTheme.pageOf(context),
          foregroundColor: HubTheme.textOf(context),
          elevation: 0,
          title: const Text('Семья'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () =>
                Navigator.of(context).pop(_garageChanged ? true : null),
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                children: [
                  Text(
                    'Один автомобиль на несколько телефонов. Команды трекеру — только у владельца. '
                    'Расходы и чат на каждом телефоне свои.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: HubTheme.mutedTextOf(context),
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (_isOwner) ...[
                    Text(
                      'Пригласить в семью',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: _busy ? null : _create,
                      child: Text(
                        (_invite ?? '').isEmpty
                            ? 'Создать код для семьи'
                            : 'Показать / обновить код',
                      ),
                    ),
                    if ((_invite ?? '').isNotEmpty) ...[
                      const SizedBox(height: 12),
                      SelectableText(
                        _invite!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          letterSpacing: 3,
                          fontWeight: FontWeight.w700,
                          color: HubTheme.textOf(context),
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: _invite!),
                          );
                          if (!mounted) return;
                          setState(() => _status = 'Код скопирован.');
                        },
                        child: const Text('Скопировать'),
                      ),
                    ],
                    if (_members.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Text(
                        'У кого есть доступ',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ..._members.map(
                        (m) => ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            Icons.person_outline,
                            color: HubTheme.primary,
                          ),
                          title: Text(m.displayName),
                          subtitle: m.email == null || m.email!.isEmpty
                              ? null
                              : Text(m.email!),
                          trailing: TextButton(
                            onPressed: _busy ? null : () => _revoke(m),
                            child: const Text('Отозвать'),
                          ),
                        ),
                      ),
                    ],
                  ] else ...[
                    Text(
                      'Вы открыли эту машину по семейному коду.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: HubTheme.textOf(context),
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _busy ? null : _leave,
                      child: const Text('Убрать машину из моего гаража'),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Text(
                    'Есть код с другого телефона?',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _code,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Код с другого телефона',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: _busy ? null : _redeem,
                    child: const Text('Открыть машину по коду'),
                  ),
                  if ((_status ?? '').isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      _status!,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        height: 1.35,
                        color: HubTheme.textOf(context),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

class _ShareMember {
  const _ShareMember({
    required this.userId,
    required this.fullName,
    required this.email,
  });

  final int userId;
  final String? fullName;
  final String? email;

  String get displayName {
    final n = (fullName ?? '').trim();
    if (n.isNotEmpty) return n;
    final e = (email ?? '').trim();
    if (e.isNotEmpty) return e;
    return 'Пользователь #$userId';
  }

  factory _ShareMember.fromJson(Map<String, dynamic> j) {
    return _ShareMember(
      userId: (j['user_id'] as num?)?.toInt() ?? 0,
      fullName: j['full_name']?.toString(),
      email: j['email']?.toString(),
    );
  }
}
