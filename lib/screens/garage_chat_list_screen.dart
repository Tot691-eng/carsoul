import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import 'garage_chat_thread_screen.dart';
import 'garage_user_profile_screen.dart';

/// Список диалогов «Мой гараж».
class GarageChatListScreen extends StatefulWidget {
  final bool embedded;

  const GarageChatListScreen({super.key, this.embedded = false});

  @override
  State<GarageChatListScreen> createState() => GarageChatListScreenState();
}

class GarageChatListScreenState extends State<GarageChatListScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _items = [];
  String _query = '';
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    reload();
    _poll = Timer.periodic(const Duration(seconds: 12), (_) => reload(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> reload({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      await api.socialHeartbeat();
      final items = await api.getSocialConversations();
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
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
    reload(silent: true);
  }

  Widget _searchField(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 10),
      child: TextField(
        onChanged: (value) => setState(() => _query = value),
        decoration: InputDecoration(
          hintText: 'Поиск по чатам и сообщениям',
          prefixIcon: const Icon(Icons.search),
          filled: true,
          fillColor: cs.surfaceContainerHighest,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide.none,
          ),
          isDense: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final visibleItems = _items.where((c) {
      final q = _query.trim().toLowerCase();
      if (q.isEmpty) return true;
      final peer = Map<String, dynamic>.from(c['peer'] as Map? ?? {});
      final last = Map<String, dynamic>.from(c['last_message'] as Map? ?? {});
      final fullName = (peer['full_name'] ?? '').toString().toLowerCase();
      final username = (peer['username'] ?? '').toString().toLowerCase();
      final lastText = (last['text'] ?? '').toString().toLowerCase();
      return fullName.contains(q) || username.contains(q) || lastText.contains(q);
    }).toList();

    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : RefreshIndicator(
            onRefresh: reload,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 100),
              itemCount: 1 +
                  (_items.isEmpty || visibleItems.isEmpty
                      ? 1
                      : visibleItems.length),
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                if (i == 0) return _searchField(cs);
                if (_items.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 48, 16, 24),
                    child: Column(
                      children: [
                        Icon(Icons.chat_bubble_outline, size: 64, color: cs.onSurface.withOpacity(0.3)),
                        const SizedBox(height: 12),
                        Text(
                          'Пока нет сообщений',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface.withOpacity(0.8),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Напишите другу со страницы профиля,\nчтобы быстро начать общение.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: cs.onSurface.withOpacity(0.55)),
                        ),
                      ],
                    ),
                  );
                }
                if (visibleItems.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 40, 16, 24),
                    child: Text(
                      'Ничего не найдено',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: cs.onSurface.withOpacity(0.55)),
                    ),
                  );
                }
                final c = visibleItems[i - 1];
                final peer = Map<String, dynamic>.from(c['peer'] as Map? ?? {});
                final last = Map<String, dynamic>.from(c['last_message'] as Map? ?? {});
                final unread = (c['unread_count'] as num?)?.toInt() ?? 0;
                final name = (peer['full_name'] ?? 'Пользователь').toString();
                final avatarUrl = (peer['avatar'] ?? '').toString().trim();
                final online = peer['is_online'] == true;
                final preview = (last['text'] ?? '').toString();
                return ListTile(
                  onTap: () => _openThread(c),
                  onLongPress: () {
                    final id = peer['user_id'];
                    final uid = id is int ? id : int.tryParse('$id');
                    if (uid == null) return;
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => GarageUserProfileScreen(
                          userId: uid,
                          initialName: name,
                        ),
                      ),
                    );
                  },
                  leading: Stack(
                    children: [
                      CircleAvatar(
                        radius: 24,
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
                              border: Border.all(color: cs.surface, width: 2),
                            ),
                          ),
                        ),
                    ],
                  ),
                  title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    preview.isEmpty ? 'Нет сообщений' : preview,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: unread > 0
                      ? CircleAvatar(
                          radius: 11,
                          backgroundColor: cs.primary,
                          child: Text(
                            unread > 99 ? '99+' : '$unread',
                            style: TextStyle(
                              color: cs.onPrimary,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        )
                      : null,
                );
              },
            ),
          );

    if (widget.embedded) return body;
    return Scaffold(
      appBar: AppBar(title: const Text('Чаты')),
      body: body,
    );
  }
}
