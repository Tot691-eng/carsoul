import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../ui/hub_state_widgets.dart';
import '../ui/hub_theme.dart';
import 'garage_chat_thread_screen.dart';
import 'garage_user_profile_screen.dart';

/// Друзья, заявки и поиск (без телефонной книги — BROWSER_LIMIT).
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
  List<Map<String, dynamic>> _searchResults = [];
  bool _searching = false;

  static const _inviteText =
      'Присоединяйся к Car Soul — приложение для жизни с машиной: '
      'https://carsoul.ru';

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
      final api = context.read<Session>().api;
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
    } catch (_) {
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
      final items = await context.read<Session>().api.searchSocialUsers(q);
      if (!mounted) return;
      setState(() {
        _searchResults = items;
        _searching = false;
      });
    } catch (_) {
      if (mounted) setState(() => _searching = false);
    }
  }

  int? _userId(Map<String, dynamic> u) {
    final id = u['user_id'] ?? u['id'];
    if (id is int) return id;
    return int.tryParse('$id');
  }

  Future<void> _openProfile(Map<String, dynamic> user) async {
    final uid = _userId(user);
    if (uid == null) {
      _snack('Не удалось открыть профиль: нет id');
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GarageUserProfileScreen(
          userId: uid,
          initialName: (user['full_name'] ?? '').toString(),
        ),
      ),
    );
    await _bootstrap();
  }

  Future<void> _openChat(Map<String, dynamic> user) async {
    final uid = _userId(user);
    if (uid == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GarageChatThreadScreen(
          peerUserId: uid,
          peerName: (user['full_name'] ?? 'Пользователь').toString(),
          peerAvatarUrl: user['avatar']?.toString(),
          peerOnline: user['is_online'] == true,
        ),
      ),
    );
  }

  Future<void> _sendRequest(Map<String, dynamic> user) async {
    final uid = _userId(user);
    if (uid == null) return;
    try {
      final res = await context.read<Session>().api.addSocialFriend(uid);
      _snack((res['status'] ?? '') == 'accepted'
          ? 'Вы теперь друзья'
          : 'Заявка отправлена');
      await _bootstrap();
    } catch (_) {
      _snack('Не удалось отправить заявку');
    }
  }

  Future<void> _accept(Map<String, dynamic> user) async {
    final uid = _userId(user);
    if (uid == null) return;
    try {
      await context.read<Session>().api.acceptSocialFriend(uid);
      _snack('Заявка принята');
      await _bootstrap();
    } catch (_) {
      _snack('Не удалось принять');
    }
  }

  Future<void> _reject(Map<String, dynamic> user) async {
    final uid = _userId(user);
    if (uid == null) return;
    try {
      await context.read<Session>().api.rejectSocialFriend(uid);
      await _bootstrap();
    } catch (_) {
      _snack('Не удалось отклонить');
    }
  }

  Future<void> _removeFriend(Map<String, dynamic> user) async {
    final uid = _userId(user);
    if (uid == null) return;
    try {
      await context.read<Session>().api.removeSocialFriend(uid);
      _snack('Удалено из друзей');
      await _bootstrap();
    } catch (_) {
      _snack('Не удалось удалить');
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
          'Пользователь $name не сможет писать вам и добавлять в друзья.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Заблокировать'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final api = context.read<Session>().api;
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
        return;
      case 'profile':
        await _openProfile(user);
        return;
      case 'add':
        await _sendRequest(user);
        return;
      case 'accept':
        await _accept(user);
        return;
      case 'reject':
        await _reject(user);
        return;
      case 'remove':
        await _removeFriend(user);
        return;
      case 'block':
        await _blockUser(user);
        return;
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
      items.add(
        const PopupMenuItem(value: 'add', child: Text('Добавить в друзья')),
      );
    }
    if (st == 'pending_in') {
      items.add(
        const PopupMenuItem(value: 'accept', child: Text('Принять заявку')),
      );
      items.add(
        const PopupMenuItem(value: 'reject', child: Text('Отклонить заявку')),
      );
    }
    if (isFriend) {
      items.add(
        const PopupMenuItem(value: 'remove', child: Text('Удалить из друзей')),
      );
    }
    items.add(const PopupMenuDivider());
    items.add(const PopupMenuItem(value: 'block', child: Text('Заблокировать')));
    return items;
  }

  Widget _userTile(Map<String, dynamic> u) {
    final name = (u['full_name'] ?? 'Пользователь').toString();
    final uname = (u['username'] ?? u['phone'] ?? '').toString();
    final avatarUrl = (u['avatar'] ?? '').toString().trim();
    final online = u['is_online'] == true;
    final muted = HubTheme.mutedTextOf(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
      onTap: () => _openProfile(u),
      leading: Stack(
        children: [
          CircleAvatar(
            backgroundImage:
                avatarUrl.isNotEmpty ? NetworkImage(avatarUrl) : null,
            child: avatarUrl.isEmpty
                ? Text(name.isNotEmpty ? name[0].toUpperCase() : '?')
                : null,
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
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
        ],
      ),
      title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(
        online
            ? (uname.isNotEmpty ? '$uname · в сети' : 'в сети')
            : uname,
        style: TextStyle(fontSize: 13, color: muted),
      ),
      trailing: PopupMenuButton<String>(
        icon: Icon(Icons.more_horiz, color: muted),
        onSelected: (v) => _handleUserMenu(v, u),
        itemBuilder: (_) => _userMenuItems(u),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filteredFriends = _friends.where(_matchesQuery).toList();
    final text = HubTheme.textOf(context);
    final muted = HubTheme.mutedTextOf(context);

    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        title: const Text('Друзья'),
        actions: [
          IconButton(
            tooltip: 'Скопировать приглашение',
            onPressed: () async {
              await Clipboard.setData(const ClipboardData(text: _inviteText));
              _snack('Текст приглашения скопирован');
            },
            icon: const Icon(Icons.share_outlined),
          ),
        ],
      ),
      body: _loading
          ? const HubLoading()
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
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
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
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Поиск по имени или username. Сканирование телефонной книги '
                    'на Web недоступно (BROWSER_LIMIT).',
                    style: TextStyle(fontSize: 13, color: muted),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    HubErrorBanner(
                      message: _error!,
                      onRetry: _bootstrap,
                    ),
                  ],
                  if (_searchResults.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Результаты поиска',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: text,
                      ),
                    ),
                    ..._searchResults.map(_userTile),
                  ],
                  if (_incoming.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Заявки в друзья',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: text,
                      ),
                    ),
                    ..._incoming.map(_userTile),
                  ],
                  if (_outgoing.isNotEmpty && _query.isEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Исходящие заявки',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: muted,
                      ),
                    ),
                    ..._outgoing.map(_userTile),
                  ],
                  const SizedBox(height: 20),
                  Text(
                    'Мои друзья',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (filteredFriends.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: HubEmptyState(
                        icon: Icons.people_outline,
                        title: _query.isEmpty
                            ? 'Пока нет друзей'
                            : 'Никого не найдено',
                        subtitle: _query.isEmpty
                            ? 'Найдите знакомых поиском или отправьте заявку.'
                            : null,
                      ),
                    )
                  else
                    ...filteredFriends.map(_userTile),
                ],
              ),
            ),
    );
  }
}
