import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/garage_favorites_store.dart';
import '../session.dart';
import '../ui/hub_theme.dart';
import 'garage_chat_thread_screen.dart';

/// Профиль пользователя гаража (slim): API-профиль + дружба + чат + shop favorites.
class GarageUserProfileScreen extends StatefulWidget {
  const GarageUserProfileScreen({
    super.key,
    required this.userId,
    this.initialName,
  });

  final int userId;
  final String? initialName;

  @override
  State<GarageUserProfileScreen> createState() =>
      _GarageUserProfileScreenState();
}

class _GarageUserProfileScreenState extends State<GarageUserProfileScreen> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _profile;
  List<Map<String, dynamic>> _listings = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  int? get _myUserId {
    final me = context.read<Session>().me;
    final id = me?['id'] ?? me?['user_id'];
    if (id is int) return id;
    return int.tryParse('$id');
  }

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  static List<Map<String, dynamic>> _profilePostsFrom(
    Map<String, dynamic> data,
  ) {
    return ((data['posts'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<Session>().api;
      final data = await api.getSocialUserProfile(widget.userId);
      var posts = ((_profilePostsFrom(data)));
      if (posts.isEmpty) {
        try {
          final feed = await api.socialPosts(pageSize: 80);
          posts = feed.where((p) {
            final uid = p['user_id'] ?? p['userId'];
            final id = uid is int ? uid : int.tryParse('$uid');
            return id == widget.userId;
          }).toList();
        } catch (_) {}
      }
      final all = await api.listings();
      final owned = all.where((l) {
        final oid = l['owner_user_id'] ?? l['user_id'] ?? l['author_id'];
        final id = oid is int ? oid : int.tryParse('$oid');
        return id == widget.userId;
      }).toList();
      final flagged = await GarageFavoritesStore.applyListingFavoriteFlags(
        _myUserId,
        owned,
      );
      if (!mounted) return;
      setState(() {
        _profile = {...data, if (posts.isNotEmpty) 'posts': posts};
        _listings = flagged;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Не удалось открыть профиль';
        _loading = false;
      });
    }
  }

  Future<void> _toggleListingFavorite(Map<String, dynamic> listing) async {
    final uid = _myUserId;
    final id = '${listing['id'] ?? ''}';
    if (uid == null || id.isEmpty) return;
    final next = listing['isFavorite'] != true;
    await GarageFavoritesStore.setListingFavorite(uid, listing, next);
    if (!mounted) return;
    setState(() {
      _listings = [
        for (final p in _listings)
          if ('${p['id']}' == id) {...p, 'isFavorite': next} else p,
      ];
    });
  }

  String get _status => (_profile?['friendship_status'] ?? 'none').toString();
  String get _name =>
      (_profile?['full_name'] ?? widget.initialName ?? 'Пользователь')
          .toString();

  Future<void> _add() async {
    setState(() => _busy = true);
    try {
      final res =
          await context.read<Session>().api.addSocialFriend(widget.userId);
      _snack((res['status'] ?? '') == 'accepted'
          ? 'Вы теперь друзья'
          : 'Заявка отправлена');
      await _load();
    } catch (_) {
      _snack('Не удалось отправить заявку');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _accept() async {
    setState(() => _busy = true);
    try {
      await context.read<Session>().api.acceptSocialFriend(widget.userId);
      _snack('Заявка принята');
      await _load();
    } catch (_) {
      _snack('Не удалось принять');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    setState(() => _busy = true);
    try {
      await context.read<Session>().api.removeSocialFriend(widget.userId);
      _snack('Удалено из друзей');
      await _load();
    } catch (_) {
      _snack('Не удалось удалить');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _block() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Заблокировать?'),
        content: Text('$_name не сможет писать вам и добавлять в друзья.'),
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
    final api = context.read<Session>().api;
    setState(() => _busy = true);
    try {
      await api.blockSocialUser(widget.userId);
      _snack('Пользователь заблокирован');
      if (mounted) Navigator.pop(context);
    } catch (_) {
      _snack('Не удалось заблокировать');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openChat() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GarageChatThreadScreen(
          peerUserId: widget.userId,
          peerName: _name,
          peerAvatarUrl: _profile?['avatar']?.toString(),
          peerOnline: _profile?['is_online'] == true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final muted = HubTheme.mutedTextOf(context);
    final avatar = (_profile?['avatar'] ?? '').toString().trim();
    final bio = (_profile?['bio'] ?? '').toString().trim();
    final uname = (_profile?['username'] ?? '').toString().trim();
    final canView = _profile?['can_view'] != false;
    final posts = ((_profile?['posts'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
        surfaceTintColor: Colors.transparent,
        title: Text(_name),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'block') _block();
              if (v == 'remove') _remove();
            },
            itemBuilder: (_) => [
              if (_status == 'friends')
                const PopupMenuItem(
                  value: 'remove',
                  child: Text('Удалить из друзей'),
                ),
              const PopupMenuItem(
                value: 'block',
                child: Text('Заблокировать'),
              ),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : (_error != null
              ? Center(child: Text(_error!))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 36,
                          backgroundImage:
                              avatar.isNotEmpty ? NetworkImage(avatar) : null,
                          child: avatar.isEmpty
                              ? Text(
                                  _name.isNotEmpty
                                      ? _name[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(fontSize: 28),
                                )
                              : null,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 20,
                                ),
                              ),
                              if (uname.isNotEmpty)
                                Text('@$uname', style: TextStyle(color: muted)),
                              if (_profile?['is_online'] == true)
                                Text(
                                  'в сети',
                                  style: TextStyle(
                                    color: HubTheme.statusOk,
                                    fontSize: 13,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (bio.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(bio),
                    ],
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: _busy ? null : _openChat,
                          icon: const Icon(Icons.chat_bubble_outline),
                          label: const Text('Написать'),
                          style: FilledButton.styleFrom(
                            backgroundColor: HubTheme.primary,
                          ),
                        ),
                        if (_status == 'none')
                          OutlinedButton(
                            onPressed: _busy ? null : _add,
                            child: const Text('В друзья'),
                          ),
                        if (_status == 'pending_out')
                          OutlinedButton(
                            onPressed: null,
                            child: const Text('Заявка отправлена'),
                          ),
                        if (_status == 'pending_in')
                          FilledButton(
                            onPressed: _busy ? null : _accept,
                            child: const Text('Принять заявку'),
                          ),
                      ],
                    ),
                    if (!canView) ...[
                      const SizedBox(height: 16),
                      Text(
                        (_profile?['message'] ??
                                'Профиль закрыт или недоступен')
                            .toString(),
                        style: TextStyle(color: muted),
                      ),
                    ] else ...[
                      const SizedBox(height: 20),
                      Text(
                        'Публикации',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                          color: HubTheme.textOf(context),
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (posts.isEmpty)
                        Text('Пока нет записей', style: TextStyle(color: muted))
                      else
                        for (final p in posts)
                          Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: HubTheme.panelOf(context),
                              borderRadius: HubTheme.panelRadius,
                              boxShadow: HubTheme.softShadowOf(context),
                            ),
                            child: Text(
                              (p['content'] ?? p['text'] ?? '').toString(),
                            ),
                          ),
                      const SizedBox(height: 20),
                      Text(
                        'Объявления',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                          color: HubTheme.textOf(context),
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (_listings.isEmpty)
                        Text(
                          'Пока нет объявлений',
                          style: TextStyle(color: muted),
                        )
                      else
                        for (final l in _listings)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(
                              Icons.storefront,
                              color: HubTheme.primary,
                            ),
                            title: Text(
                              (l['title'] ?? l['name'] ?? 'Объявление')
                                  .toString(),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              (l['price_label'] ??
                                      l['priceLabel'] ??
                                      l['price'] ??
                                      '')
                                  .toString(),
                            ),
                            trailing: IconButton(
                              tooltip: 'Избранное',
                              onPressed: () => _toggleListingFavorite(l),
                              icon: Icon(
                                l['isFavorite'] == true
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                color: l['isFavorite'] == true
                                    ? const Color(0xFFF9A825)
                                    : muted,
                              ),
                            ),
                          ),
                    ],
                  ],
                )),
    );
  }
}
