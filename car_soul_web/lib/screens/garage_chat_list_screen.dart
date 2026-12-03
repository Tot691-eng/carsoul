import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../ui/hub_theme.dart';
import 'garage_chat_thread_screen.dart';

/// Список диалогов «Мой гараж» — паритет Android GarageChatListScreen.
class GarageChatListScreen extends StatefulWidget {
  const GarageChatListScreen({
    super.key,
    this.embedded = false,
    this.onActivity,
  });

  final bool embedded;
  final VoidCallback? onActivity;

  @override
  State<GarageChatListScreen> createState() => GarageChatListScreenState();
}

class GarageChatListScreenState extends State<GarageChatListScreen> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _items = [];
  String _query = '';
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    reload();
    _poll = Timer.periodic(const Duration(seconds: 12), (_) {
      reload(silent: true);
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> reload({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final api = context.read<Session>().api;
      await api.socialHeartbeat();
      final items = await api.socialConversations();
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (!silent) _error = '$e';
      });
    }
  }

  Future<void> _openThread(Map<String, dynamic> conv) async {
    final peer = Map<String, dynamic>.from(conv['peer'] as Map? ?? {});
    final id = peer['user_id'];
    final uid = id is int ? id : int.tryParse('$id');
    if (uid == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GarageChatThreadScreen(
          peerUserId: uid,
          peerName: (peer['full_name'] ?? 'Диалог').toString(),
          peerAvatarUrl: peer['avatar']?.toString(),
          peerOnline: peer['is_online'] == true,
        ),
      ),
    );
    await reload(silent: true);
    widget.onActivity?.call();
  }

  @override
  Widget build(BuildContext context) {
    final muted = HubTheme.mutedTextOf(context);
    final visible = _items.where((c) {
      final q = _query.trim().toLowerCase();
      if (q.isEmpty) return true;
      final peer = Map<String, dynamic>.from(c['peer'] as Map? ?? {});
      final last = Map<String, dynamic>.from(c['last_message'] as Map? ?? {});
      final fullName = (peer['full_name'] ?? '').toString().toLowerCase();
      final username = (peer['username'] ?? '').toString().toLowerCase();
      final lastText = (last['text'] ?? '').toString().toLowerCase();
      return fullName.contains(q) ||
          username.contains(q) ||
          lastText.contains(q);
    }).toList();

    if (_loading && _items.isEmpty) {
      final loading = const Center(child: CircularProgressIndicator());
      if (widget.embedded) return loading;
      return Scaffold(
        appBar: AppBar(title: const Text('Чаты')),
        body: loading,
      );
    }

    final body = Column(
      children: [
        if (_error != null)
          Material(
            color: const Color(0xFFFFF4E5),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Text('Чаты: $_error', style: const TextStyle(fontSize: 12.5)),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: 'Поиск по чатам и сообщениям',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: HubTheme.subtleFillOf(context),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              isDense: true,
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: reload,
            child: _items.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      const SizedBox(height: 64),
                      Icon(
                        Icons.chat_bubble_outline,
                        size: 64,
                        color: muted.withValues(alpha: 0.5),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Пока нет сообщений',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: HubTheme.textOf(context),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Напишите другу со страницы профиля,\n'
                        'чтобы быстро начать общение.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted),
                      ),
                    ],
                  )
                : visible.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          const SizedBox(height: 48),
                          Text(
                            'Ничего не найдено',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: muted),
                          ),
                        ],
                      )
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                        itemCount: visible.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, i) {
                          final c = visible[i];
                          final peer = Map<String, dynamic>.from(
                            c['peer'] as Map? ?? {},
                          );
                          final last = Map<String, dynamic>.from(
                            c['last_message'] as Map? ?? {},
                          );
                          final unread =
                              (c['unread_count'] as num?)?.toInt() ?? 0;
                          final name =
                              (peer['full_name'] ?? 'Пользователь').toString();
                          final avatarUrl =
                              (peer['avatar'] ?? '').toString().trim();
                          final online = peer['is_online'] == true;
                          final preview = (last['text'] ?? '').toString();
                          return ListTile(
                            onTap: () => _openThread(c),
                            leading: Stack(
                              children: [
                                CircleAvatar(
                                  backgroundColor: HubTheme.primary
                                      .withValues(alpha: 0.12),
                                  backgroundImage: avatarUrl.isNotEmpty
                                      ? NetworkImage(avatarUrl)
                                      : null,
                                  child: avatarUrl.isEmpty
                                      ? Text(
                                          name.isNotEmpty
                                              ? name[0].toUpperCase()
                                              : '?',
                                          style: const TextStyle(
                                            color: HubTheme.primary,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        )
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
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            title: Text(
                              name,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              preview.isEmpty ? 'Нет сообщений' : preview,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: muted),
                            ),
                            trailing: unread > 0
                                ? Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: HubTheme.primary,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      unread > 99 ? '99+' : '$unread',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  )
                                : null,
                          );
                        },
                      ),
          ),
        ),
      ],
    );

    if (widget.embedded) return body;
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text('Чаты'),
      ),
      body: body,
    );
  }
}
