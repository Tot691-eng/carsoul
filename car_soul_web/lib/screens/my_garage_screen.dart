import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../ui/hub_theme.dart';
import 'cars_screen.dart';
import 'garage_chat_list_screen.dart';
import 'garage_friends_screen.dart';

/// «Мой гараж» — соц. раздел как в Android (лента / чаты / магазин).
class MyGarageScreen extends StatefulWidget {
  const MyGarageScreen({super.key});

  @override
  State<MyGarageScreen> createState() => _MyGarageScreenState();
}

class _MyGarageScreenState extends State<MyGarageScreen> {
  int _tab = 0;
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _posts = [];
  List<Map<String, dynamic>> _listings = [];
  int _unreadMessages = 0;
  final GlobalKey<GarageChatListScreenState> _chatListKey =
      GlobalKey<GarageChatListScreenState>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _refreshUnread() async {
    try {
      final unread =
          await context.read<Session>().api.socialMessagesUnread();
      if (!mounted) return;
      setState(() => _unreadMessages = unread);
    } catch (_) {}
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = context.read<Session>().api;
    try {
      final posts = await api.socialPosts();
      final listings = await api.listings();
      final unread = await api.socialMessagesUnread();
      if (!mounted) return;
      setState(() {
        _posts = posts;
        _listings = listings;
        _unreadMessages = unread;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
        // Без демо-постов: пустая лента + ошибка.
        _posts = const [];
      });
      await _refreshUnread();
    }
  }

  Future<void> _compose() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Новая запись'),
        content: TextField(
          controller: ctrl,
          maxLines: 4,
          decoration: const InputDecoration(
            hintText: 'Что нового у машины?',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Опубликовать'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final text = ctrl.text.trim();
    if (text.isEmpty) return;
    final session = context.read<Session>();
    try {
      await session.api.createSocialPost(
        content: text,
        carId: session.selectedCar?['id'] is int
            ? session.selectedCar!['id'] as int
            : int.tryParse('${session.selectedCar?['id']}'),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _posts.insert(0, {
          'content': text,
          'author_name': 'Вы',
          'created_at': DateTime.now().toIso8601String(),
          'local': true,
        });
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Сохранено локально: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Мой гараж',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Друзья',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const GarageFriendsScreen()),
              );
            },
            icon: const Icon(Icons.people_outline),
          ),
          IconButton(
            tooltip: 'Мои авто',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const CarsScreen()),
              );
            },
            icon: const Icon(Icons.directions_car_outlined),
          ),
          IconButton(
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      floatingActionButton: (_tab == 0 || _tab == 2)
          ? FloatingActionButton(
              backgroundColor: HubTheme.primary,
              onPressed: _compose,
              child: const Icon(Icons.add, color: Colors.white),
            )
          : null,
      body: Column(
        children: [
          if (_error != null && _posts.isNotEmpty)
            Material(
              color: const Color(0xFFFFF4E5),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Text(
                  'Сервер: $_error',
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : IndexedStack(
                    index: _tab,
                    children: [
                      _Feed(posts: _posts, onRefresh: _load),
                      GarageChatListScreen(
                        key: _chatListKey,
                        embedded: true,
                        onActivity: _refreshUnread,
                      ),
                      _Shop(listings: _listings),
                      _FavoritesStub(carTitle: session.carTitle),
                    ],
                  ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) {
          setState(() => _tab = i);
          if (i == 1) {
            _chatListKey.currentState?.reload(silent: true);
            _refreshUnread();
          }
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.dynamic_feed_outlined),
            label: 'Лента',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: _unreadMessages > 0,
              label: Text(
                _unreadMessages > 99 ? '99+' : '$_unreadMessages',
              ),
              child: const Icon(Icons.chat_bubble_outline),
            ),
            selectedIcon: Badge(
              isLabelVisible: _unreadMessages > 0,
              label: Text(
                _unreadMessages > 99 ? '99+' : '$_unreadMessages',
              ),
              child: const Icon(Icons.chat_bubble),
            ),
            label: 'Чаты',
          ),
          const NavigationDestination(
            icon: Icon(Icons.storefront_outlined),
            label: 'Магазин',
          ),
          const NavigationDestination(
            icon: Icon(Icons.favorite_border),
            label: 'Избранное',
          ),
        ],
      ),
    );
  }
}

class _Feed extends StatelessWidget {
  const _Feed({required this.posts, required this.onRefresh});
  final List<Map<String, dynamic>> posts;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    if (posts.isEmpty) {
      return Center(
        child: Text(
          'Лента пуста. Нажми +, чтобы написать.',
          style: TextStyle(color: HubTheme.mutedTextOf(context)),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 88),
        itemCount: posts.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, i) {
          final p = posts[i];
          final author = (p['author_name'] ??
                  p['display_name'] ??
                  p['username'] ??
                  'Участник')
              .toString();
          final content = (p['content'] ?? p['text'] ?? '').toString();
          final when = (p['created_at'] ?? p['createdAt'] ?? '').toString();
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: HubTheme.hairlineOf(context)),
              boxShadow: HubTheme.softShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: HubTheme.primary.withValues(alpha: 0.12),
                      child: Text(
                        author.isNotEmpty ? author[0].toUpperCase() : '?',
                        style: const TextStyle(
                          color: HubTheme.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            author,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          if (when.isNotEmpty)
                            Text(
                              when,
                              style: TextStyle(
                                fontSize: 12,
                                color: HubTheme.mutedTextOf(context),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(content, style: const TextStyle(height: 1.35, fontSize: 15)),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Shop extends StatelessWidget {
  const _Shop({required this.listings});
  final List<Map<String, dynamic>> listings;

  @override
  Widget build(BuildContext context) {
    if (listings.isEmpty) {
      return Center(
        child: Text(
          'Объявлений пока нет.',
          style: TextStyle(color: HubTheme.mutedTextOf(context)),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 88),
      itemCount: listings.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final l = listings[i];
        final title = (l['title'] ?? l['name'] ?? 'Объявление').toString();
        final price = l['price']?.toString() ?? '';
        return ListTile(
          tileColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: HubTheme.hairlineOf(context)),
          ),
          leading: const Icon(Icons.storefront, color: HubTheme.primary),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: price.isEmpty ? null : Text('$price ₽'),
        );
      },
    );
  }
}

class _FavoritesStub extends StatelessWidget {
  const _FavoritesStub({required this.carTitle});
  final String carTitle;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: HubTheme.hairlineOf(context)),
          ),
          child: Row(
            children: [
              const Icon(Icons.favorite, color: HubTheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Избранное для «$carTitle» появится здесь.',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
