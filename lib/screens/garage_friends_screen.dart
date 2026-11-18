import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../providers/auth_provider.dart';
import '../utils/constants.dart';
import 'garage_chat_thread_screen.dart';
import 'garage_user_profile_screen.dart';

/// Друзья, заявки, поиск и телефонная книга.
class GarageFriendsScreen extends StatefulWidget {
  const GarageFriendsScreen({super.key});

  @override
  State<GarageFriendsScreen> createState() => _GarageFriendsScreenState();
}

class _GarageFriendsScreenState extends State<GarageFriendsScreen> {
  final _searchC = TextEditingController();
  Timer? _debounce;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _friends = [];
  List<Map<String, dynamic>> _incoming = [];
  List<Map<String, dynamic>> _outgoing = [];
  List<Map<String, dynamic>> _matched = [];
  List<Map<String, dynamic>> _searchResults = [];
  List<_InviteContact> _invite = [];
  bool _scanning = false;
  bool _searching = false;

  static String get _inviteText => AppConstants.appInviteShareText();

  @override
  void initState() {
    super.initState();
    _bootstrap();
    _searchC.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchC.dispose();
    super.dispose();
  }

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  void _onSearchChanged() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _runSearch);
  }

  String get _query => _searchC.text.trim().toLowerCase();

  bool _matchesQuery(Map<String, dynamic> u) {
    final q = _query;
    if (q.isEmpty) return true;
    final name = (u['full_name'] ?? '').toString().toLowerCase();
    final uname = (u['username'] ?? '').toString().toLowerCase();
    final phone = (u['phone'] ?? '').toString().toLowerCase();
    return name.contains(q) || uname.contains(q) || phone.contains(q);
  }

  Future<void> _bootstrap() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      final friends = await api.getSocialFriends();
      final req = await api.getSocialFriendRequests();
      final incoming = ((req['incoming'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final outgoing = ((req['outgoing'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _friends = friends;
        _incoming = incoming;
        _outgoing = outgoing;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Не удалось загрузить друзей';
        _loading = false;
      });
    }
  }

  Future<void> _runSearch() async {
    final q = _searchC.text.trim();
    if (q.length < 2) {
      setState(() {
        _searchResults = [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      final items = await api.searchSocialUsers(q);
      if (!mounted) return;
      setState(() {
        _searchResults = items;
        _searching = false;
      });
    } catch (_) {
      if (mounted) setState(() => _searching = false);
    }
  }

  String? _normalizePhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return null;
    var d = digits;
    if (d.startsWith('8') && d.length == 11) d = '7${d.substring(1)}';
    if (d.startsWith('7') && d.length == 11) return '+$d';
    if (d.length >= 10) return '+$d';
    return null;
  }

  Future<void> _scanContacts() async {
    setState(() => _scanning = true);
    try {
      var status = await Permission.contacts.status;
      if (!status.isGranted) status = await Permission.contacts.request();
      if (!status.isGranted) {
        _snack('Нужен доступ к контактам');
        setState(() => _scanning = false);
        return;
      }

      final contacts = await FlutterContacts.getContacts(withProperties: true);
      final uniquePhones = <String>{};
      final byPhone = <String, _InviteContact>{};
      for (final c in contacts) {
        for (final p in c.phones) {
          final n = _normalizePhone(p.number);
          if (n == null) continue;
          uniquePhones.add(n);
          byPhone.putIfAbsent(n, () => _InviteContact(name: c.displayName, phone: n));
        }
      }

      final phones = uniquePhones.toList();
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      final matchedById = <int, Map<String, dynamic>>{};
      const batchSize = 500;
      for (var i = 0; i < phones.length; i += batchSize) {
        final end = (i + batchSize < phones.length) ? i + batchSize : phones.length;
        final chunk = phones.sublist(i, end);
        final result = await api.matchSocialContacts(chunk);
        final matchedRaw = (result['matched'] as List?) ?? const [];
        for (final raw in matchedRaw) {
          if (raw is! Map) continue;
          final m = Map<String, dynamic>.from(raw);
          final id = m['user_id'];
          final uid = id is int ? id : int.tryParse('$id');
          if (uid == null) continue;
          matchedById[uid] = m;
        }
      }
      final matched = matchedById.values.toList();
      final matchedNorms = <String>{};
      for (final m in matched) {
        final n = _normalizePhone((m['phone'] ?? '').toString());
        if (n != null) matchedNorms.add(n);
      }
      final invite = byPhone.values
          .where((c) => !matchedNorms.contains(c.phone))
          .take(80)
          .toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

      if (!mounted) return;
      setState(() {
        _matched = matched;
        _invite = invite;
        _scanning = false;
      });
      _snack(
        matched.isEmpty
            ? 'В контактах пока нет пользователей Car Soul'
            : 'Найдено в Car Soul: ${matched.length}',
      );
    } catch (_) {
      if (mounted) {
        setState(() => _scanning = false);
        _snack('Не удалось проверить контакты. Попробуйте ещё раз.');
      }
    }
  }

  Future<void> _openProfile(Map<String, dynamic> user) async {
    final id = user['user_id'] ?? user['id'];
    final uid = id is int ? id : int.tryParse('$id');
    if (uid == null) {
      _snack('Не удалось открыть профиль: нет id пользователя');
      return;
    }
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => GarageUserProfileScreen(
          userId: uid,
          initialName: (user['full_name'] ?? '').toString(),
        ),
      ),
    );
    await _bootstrap();
  }

  Future<void> _sendRequest(Map<String, dynamic> user) async {
    final uid = _userId(user);
    if (uid == null) return;
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      final res = await api.addSocialFriend(uid);
      _snack((res['status'] ?? '') == 'accepted' ? 'Вы теперь друзья' : 'Заявка отправлена — пользователь получит сообщение в чат');
      await _bootstrap();
    } catch (_) {
      _snack('Не удалось отправить заявку');
    }
  }

  int? _userId(Map<String, dynamic> u) {
    final id = u['user_id'] ?? u['id'];
    if (id is int) return id;
    return int.tryParse('$id');
  }

  Future<void> _openChat(Map<String, dynamic> user) async {
    final uid = _userId(user);
    if (uid == null) return;
    final name = (user['full_name'] ?? 'Пользователь').toString();
    final online = user['is_online'] == true;
    final avatar = user['avatar']?.toString();
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GarageChatThreadScreen(
          peerUserId: uid,
          peerName: name,
          peerAvatarUrl: avatar,
          peerOnline: online,
        ),
      ),
    );
  }

  Future<void> _removeFriend(Map<String, dynamic> user) async {
    final uid = _userId(user);
    if (uid == null) return;
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      await api.removeSocialFriend(uid);
      _snack('Удалено из друзей');
      await _bootstrap();
    } catch (_) {
      _snack('Не удалось удалить из друзей');
    }
  }

  Future<void> _blockUser(Map<String, dynamic> user) async {
    final uid = _userId(user);
    if (uid == null) return;
    final name = (user['full_name'] ?? 'Пользователь').toString();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Заблокировать?'),
        content: Text(
          'Пользователь $name не сможет писать вам и добавлять в друзья. Дружба будет удалена.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Заблокировать')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      await api.blockSocialUser(uid);
      _snack('Пользователь заблокирован');
      await _bootstrap();
    } catch (_) {
      _snack('Не удалось заблокировать');
    }
  }

  Future<void> _handleUserMenu(String action, Map<String, dynamic> user) async {
    switch (action) {
      case 'chat':
        await _openChat(user);
        break;
      case 'profile':
        await _openProfile(user);
        break;
      case 'add':
        await _sendRequest(user);
        break;
      case 'accept':
        await _accept(user);
        break;
      case 'reject':
        await _reject(user);
        break;
      case 'remove':
        await _removeFriend(user);
        break;
      case 'block':
        await _blockUser(user);
        break;
    }
  }

  List<PopupMenuEntry<String>> _userMenuItems(Map<String, dynamic> u) {
    final st = (u['friendship_status'] ?? '').toString();
    final isFriend = st == 'friends' || u['is_friend'] == true;
    final items = <PopupMenuEntry<String>>[
      const PopupMenuItem(value: 'chat', child: Text('Написать')),
      const PopupMenuItem(value: 'profile', child: Text('Открыть профиль')),
    ];
    if (st == 'none') {
      items.add(const PopupMenuItem(value: 'add', child: Text('Добавить в друзья')));
    }
    if (st == 'pending_in') {
      items.add(const PopupMenuItem(value: 'accept', child: Text('Принять заявку')));
      items.add(const PopupMenuItem(value: 'reject', child: Text('Отклонить заявку')));
    }
    if (isFriend) {
      items.add(const PopupMenuItem(value: 'remove', child: Text('Удалить из друзей')));
    }
    items.add(const PopupMenuDivider());
    items.add(const PopupMenuItem(value: 'block', child: Text('Заблокировать')));
    return items;
  }

  Future<void> _accept(Map<String, dynamic> user) async {
    final id = user['user_id'];
    final uid = id is int ? id : int.tryParse('$id');
    if (uid == null) return;
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      await api.acceptSocialFriend(uid);
      _snack('Заявка принята');
      await _bootstrap();
    } catch (_) {
      _snack('Не удалось принять');
    }
  }

  Future<void> _reject(Map<String, dynamic> user) async {
    final id = user['user_id'];
    final uid = id is int ? id : int.tryParse('$id');
    if (uid == null) return;
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      await api.rejectSocialFriend(uid);
      await _bootstrap();
    } catch (_) {
      _snack('Не удалось отклонить');
    }
  }

  Future<void> _inviteContact(_InviteContact c) async {
    await Share.share(
      AppConstants.appInviteShareText(contactName: c.name),
      subject: 'Приглашение в Car Soul',
    );
  }

  Widget _userTile(Map<String, dynamic> u) {
    final name = (u['full_name'] ?? 'Пользователь').toString();
    final uname = (u['username'] ?? u['phone'] ?? '').toString();
    final avatarUrl = (u['avatar'] ?? '').toString().trim();
    final online = u['is_online'] == true;
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
      onTap: () => _openProfile(u),
      leading: Stack(
        children: [
          CircleAvatar(
            backgroundImage: avatarUrl.isNotEmpty ? NetworkImage(avatarUrl) : null,
            child: avatarUrl.isEmpty ? Text(name.isNotEmpty ? name[0].toUpperCase() : '?') : null,
          ),
          if (online)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: const Color(0xFF2E7D32),
                  shape: BoxShape.circle,
                  border: Border.all(color: cs.surface, width: 2),
                ),
              ),
            ),
        ],
      ),
      title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(
        online ? (uname.isNotEmpty ? '$uname · в сети' : 'в сети') : uname,
        style: TextStyle(fontSize: 13, color: cs.onSurface.withValues(alpha: 0.58)),
      ),
      trailing: PopupMenuButton<String>(
        icon: Icon(Icons.more_horiz, color: cs.onSurface.withValues(alpha: 0.55)),
        onSelected: (v) => _handleUserMenu(v, u),
        itemBuilder: (ctx) => _userMenuItems(u),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final filteredFriends = _friends.where(_matchesQuery).toList();
    final filteredMatched = _matched.where(_matchesQuery).toList();
    final filteredInvite = _invite.where((c) {
      final q = _query;
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) || c.phone.contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Друзья и контакты'),
        actions: [
          IconButton(
            tooltip: 'Сканировать контакты',
            onPressed: _scanning ? null : _scanContacts,
            icon: _scanning
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.contact_phone_outlined),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _bootstrap,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  TextField(
                    controller: _searchC,
                    decoration: InputDecoration(
                      hintText: 'Поиск друзей и пользователей…',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searching
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            )
                          : (_searchC.text.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.clear),
                                  onPressed: () {
                                    _searchC.clear();
                                    setState(() => _searchResults = []);
                                  },
                                )),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(_error!, style: TextStyle(color: cs.error)),
                  ],
                  if (_searchResults.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text('Результаты поиска', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: cs.onSurface)),
                    ..._searchResults.map((u) => _userTile(u)),
                  ],
                  if (_incoming.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text('Заявки в друзья', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: cs.onSurface)),
                    ..._incoming.map((u) => _userTile(u)),
                  ],
                  if (_outgoing.isNotEmpty && _query.isEmpty) ...[
                    const SizedBox(height: 12),
                    Text('Исходящие заявки', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: cs.onSurface.withOpacity(0.7))),
                    ..._outgoing.map((u) => _userTile(u)),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _scanning ? null : _scanContacts,
                    icon: const Icon(Icons.contacts_outlined),
                    label: Text(_scanning ? 'Сканирование…' : 'Найти в телефонной книге'),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Сверим номера с Car Soul. Остальных можно пригласить. Для дружбы нужно согласие.',
                    style: TextStyle(fontSize: 13, color: cs.onSurface.withOpacity(0.6)),
                  ),
                  const SizedBox(height: 20),
                  Text('Мои друзья', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: cs.onSurface)),
                  const SizedBox(height: 8),
                  if (filteredFriends.isEmpty)
                    Text(
                      _query.isEmpty ? 'Пока пусто — найдите знакомых или отправьте заявку.' : 'Никого не найдено',
                      style: TextStyle(color: cs.onSurface.withOpacity(0.55)),
                    )
                  else
                    ...filteredFriends.map((f) => _userTile(f)),
                  if (filteredMatched.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text('Уже в Car Soul', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: cs.onSurface)),
                    ...filteredMatched.map((m) => _userTile(m)),
                  ],
                  if (filteredInvite.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: Text('Пригласить', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: cs.onSurface)),
                        ),
                        TextButton(
                          onPressed: () => Share.share(_inviteText, subject: 'Приглашение в Car Soul'),
                          child: const Text('Общая ссылка'),
                        ),
                      ],
                    ),
                    ...filteredInvite.map(
                      (c) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(c.name.isEmpty ? c.phone : c.name),
                        subtitle: Text(c.phone),
                        trailing: TextButton(onPressed: () => _inviteContact(c), child: const Text('Пригласить')),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _InviteContact {
  final String name;
  final String phone;
  const _InviteContact({required this.name, required this.phone});
}
