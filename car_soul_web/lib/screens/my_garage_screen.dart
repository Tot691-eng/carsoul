import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../ui/hub_theme.dart';
import 'add_garage_post_screen.dart';
import 'add_shop_listing_screen.dart';
import 'cars_screen.dart';
import 'garage_chat_list_screen.dart';
import 'garage_friends_screen.dart';
import 'garage_user_profile_screen.dart';

/// «Мой гараж» — лента / чаты / магазин / избранное + filters (3.6.7).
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

  /// feed: all | stories | mine
  String _feedFilter = 'all';
  /// recent | interest
  String _feedSort = 'recent';
  String _shopKind = 'all';
  String _shopCategory = 'all';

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
        _posts = const [];
      });
      await _refreshUnread();
    }
  }

  Future<void> _compose() async {
    if (_tab == 2) {
      final ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => const AddShopListingScreen()),
      );
      if (ok == true) await _load();
      return;
    }
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const AddGaragePostScreen()),
    );
    if (ok == true) await _load();
  }

  int? get _myUserId {
    final me = context.read<Session>().me;
    final id = me?['id'] ?? me?['user_id'];
    if (id is int) return id;
    return int.tryParse('$id');
  }

  List<Map<String, dynamic>> get _visiblePosts {
    var list = List<Map<String, dynamic>>.from(_posts);
    final myId = _myUserId;
    if (_feedFilter == 'stories') {
      list = list
          .where((p) {
            final c = (p['content'] ?? p['text'] ?? '').toString();
            return !c.contains('#объявление');
          })
          .toList();
    } else if (_feedFilter == 'mine' && myId != null) {
      list = list.where((p) => _authorId(p) == myId).toList();
    }
    if (_feedSort == 'interest') {
      list.sort((a, b) {
        final la = ((a['like_count'] ?? a['likes'] ?? 0) as num).toInt();
        final lb = ((b['like_count'] ?? b['likes'] ?? 0) as num).toInt();
        if (la != lb) return lb.compareTo(la);
        return _createdMs(b).compareTo(_createdMs(a));
      });
    } else {
      list.sort((a, b) => _createdMs(b).compareTo(_createdMs(a)));
    }
    return list;
  }

  List<Map<String, dynamic>> get _visibleListings {
    var list = List<Map<String, dynamic>>.from(_listings);
    if (_shopKind != 'all') {
      list = list
          .where((l) => (l['kind'] ?? '').toString() == _shopKind)
          .toList();
    }
    if (_shopCategory != 'all') {
      list = list
          .where((l) => (l['category'] ?? '').toString() == _shopCategory)
          .toList();
    }
    return list;
  }

  static int? _authorId(Map<String, dynamic> p) {
    final id = p['user_id'] ?? p['author_id'] ?? p['owner_user_id'];
    if (id is int) return id;
    return int.tryParse('$id');
  }

  static int _createdMs(Map<String, dynamic> m) {
    final raw = (m['created_at'] ?? m['createdAt'] ?? '').toString();
    return DateTime.tryParse(raw)?.millisecondsSinceEpoch ?? 0;
  }

  Future<void> _openFilters() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: HubTheme.panelOf(context),
      builder: (ctx) {
        var feedFilter = _feedFilter;
        var feedSort = _feedSort;
        var shopKind = _shopKind;
        var shopCategory = _shopCategory;
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            Widget chips(
              String title,
              List<(String, String)> options,
              String selected,
              ValueChanged<String> onSelect,
            ) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final o in options)
                          ChoiceChip(
                            label: Text(o.$2),
                            selected: selected == o.$1,
                            onSelected: (_) => onSelect(o.$1),
                          ),
                      ],
                    ),
                  ],
                ),
              );
            }

            return SafeArea(
              child: ListView(
                shrinkWrap: true,
                children: [
                  if (_tab == 0) ...[
                    chips(
                      'Лента',
                      const [
                        ('all', 'Все'),
                        ('stories', 'Без объявлений'),
                        ('mine', 'Только мои'),
                      ],
                      feedFilter,
                      (v) => setLocal(() => feedFilter = v),
                    ),
                    chips(
                      'Сортировка',
                      const [
                        ('recent', 'Сначала новые'),
                        ('interest', 'По интересу'),
                      ],
                      feedSort,
                      (v) => setLocal(() => feedSort = v),
                    ),
                  ] else if (_tab == 2) ...[
                    chips(
                      'Тип объявления',
                      const [
                        ('all', 'Все'),
                        ('sale', 'Продаю'),
                        ('wanted', 'Куплю'),
                      ],
                      shopKind,
                      (v) => setLocal(() => shopKind = v),
                    ),
                    chips(
                      'Категория',
                      const [
                        ('all', 'Все'),
                        ('part', 'Запчасть'),
                        ('accessory', 'Аксессуар'),
                        ('car', 'Авто'),
                        ('service', 'Услуга'),
                      ],
                      shopCategory,
                      (v) => setLocal(() => shopCategory = v),
                    ),
                  ] else
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text(
                        'Фильтры доступны на вкладках Лента и Магазин.',
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: FilledButton(
                      onPressed: () {
                        setState(() {
                          _feedFilter = feedFilter;
                          _feedSort = feedSort;
                          _shopKind = shopKind;
                          _shopCategory = shopCategory;
                        });
                        Navigator.pop(ctx);
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: HubTheme.primary,
                      ),
                      child: const Text('Применить'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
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
          if (_tab == 0 || _tab == 2)
            IconButton(
              tooltip: 'Фильтры',
              onPressed: _openFilters,
              icon: const Icon(Icons.tune),
            ),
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
                      _Feed(
                        posts: _visiblePosts,
                        onRefresh: _load,
                      ),
                      GarageChatListScreen(
                        key: _chatListKey,
                        embedded: true,
                        onActivity: _refreshUnread,
                      ),
                      _Shop(listings: _visibleListings),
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

  static int? _authorId(Map<String, dynamic> p) {
    final id = p['user_id'] ?? p['author_id'] ?? p['owner_user_id'];
    if (id is int) return id;
    return int.tryParse('$id');
  }

  static List<String> _photos(Map<String, dynamic> p) {
    final raw = p['photos'] ?? p['images'] ?? p['media'];
    if (raw is! List) return const [];
    return [
      for (final e in raw)
        if ('$e'.startsWith('http')) '$e',
    ];
  }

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
          final uid = _authorId(p);
          final photos = _photos(p);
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
                InkWell(
                  onTap: uid == null
                      ? null
                      : () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => GarageUserProfileScreen(
                                userId: uid,
                                initialName: author,
                              ),
                            ),
                          );
                        },
                  borderRadius: BorderRadius.circular(12),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor:
                            HubTheme.primary.withValues(alpha: 0.12),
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
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700),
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
                      if (uid != null)
                        Icon(
                          Icons.chevron_right,
                          color: HubTheme.mutedTextOf(context),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(content,
                    style: const TextStyle(height: 1.35, fontSize: 15)),
                if (photos.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 140,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: photos.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, j) => ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.network(
                          photos[j],
                          width: 180,
                          height: 140,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            width: 180,
                            height: 140,
                            color: Colors.black12,
                            child: const Icon(Icons.broken_image_outlined),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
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
          'Объявлений пока нет. Нажми +, чтобы добавить.',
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
        final price =
            (l['price_label'] ?? l['price'] ?? '').toString().trim();
        final kind = (l['kind'] ?? '').toString();
        final cat = (l['category'] ?? '').toString();
        final photos = (l['photos'] is List)
            ? [
                for (final e in (l['photos'] as List))
                  if ('$e'.startsWith('http')) '$e',
              ]
            : const <String>[];
        final ownerId = l['owner_user_id'] ?? l['user_id'] ?? l['author_id'];
        final oid = ownerId is int ? ownerId : int.tryParse('$ownerId');
        return ListTile(
          tileColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: HubTheme.hairlineOf(context)),
          ),
          leading: photos.isNotEmpty
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    photos.first,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        const Icon(Icons.storefront, color: HubTheme.primary),
                  ),
                )
              : const Icon(Icons.storefront, color: HubTheme.primary),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(
            [
              if (price.isNotEmpty) price,
              if (kind.isNotEmpty) kind,
              if (cat.isNotEmpty) cat,
            ].join(' · '),
          ),
          onTap: oid == null
              ? null
              : () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => GarageUserProfileScreen(userId: oid),
                    ),
                  );
                },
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
                  'Избранное для «$carTitle» — LIMIT: синхронизация '
                  'избранного как на Android ещё не перенесена.',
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
