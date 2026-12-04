import 'dart:async';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../local_store.dart';
import '../services/garage_favorites_store.dart';
import '../session.dart';
import '../ui/hub_state_widgets.dart';
import '../ui/hub_theme.dart';
import '../utils/feed_route_attachment.dart';
import '../utils/saved_routes_utils.dart';
import '../widgets/content_report_sheet.dart';
import '../widgets/shop_listing_detail_sheet.dart';
import '../widgets/social_comments_sheet.dart';
import 'map_screen.dart';
import 'add_garage_post_screen.dart';
import 'add_shop_listing_screen.dart';
import 'cars_screen.dart';
import 'garage_chat_list_screen.dart';
import 'garage_friends_screen.dart';
import 'garage_user_profile_screen.dart';
import '../widgets/garage_onboarding.dart';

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
  List<Map<String, dynamic>> _favPosts = [];
  List<Map<String, dynamic>> _favListings = [];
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(showGarageOnboardingIfNeeded(context));
    });
  }

  Future<void> _refreshUnread() async {
    try {
      final unread =
          await context.read<Session>().api.socialMessagesUnread();
      if (!mounted) return;
      setState(() => _unreadMessages = unread);
    } catch (_) {}
  }

  Future<void> _reloadFavorites() async {
    final uid = _myUserId;
    final posts = await GarageFavoritesStore.loadFavoritePosts(uid);
    final listings = await GarageFavoritesStore.loadFavoriteListings(uid);
    if (!mounted) return;
    setState(() {
      _favPosts = posts;
      _favListings = listings;
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = context.read<Session>().api;
    final uid = _myUserId;
    try {
      final posts = await api.socialPosts();
      final listings = await api.listings();
      final unread = await api.socialMessagesUnread();
      final flaggedPosts =
          await GarageFavoritesStore.applyPostFavoriteFlags(uid, posts);
      final flaggedListings =
          await GarageFavoritesStore.applyListingFavoriteFlags(uid, listings);
      final favPosts = await GarageFavoritesStore.loadFavoritePosts(uid);
      final favListings =
          await GarageFavoritesStore.loadFavoriteListings(uid);
      if (!mounted) return;
      setState(() {
        _posts = flaggedPosts;
        _listings = flaggedListings;
        _favPosts = favPosts;
        _favListings = favListings;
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
      await _reloadFavorites();
    }
  }

  void _patchPost(String id, Map<String, dynamic> patch) {
    setState(() {
      _posts = [
        for (final p in _posts)
          if ('${p['id']}' == id) {...p, ...patch} else p,
      ];
    });
  }

  int? _postId(Map<String, dynamic> p) {
    final id = p['id'];
    if (id is int) return id;
    return int.tryParse('$id');
  }

  bool _postLiked(Map<String, dynamic> p) =>
      p['is_liked'] == true || p['isLiked'] == true;

  int _postLikeCount(Map<String, dynamic> p) =>
      ((p['likes_count'] ?? p['like_count'] ?? 0) as num).toInt();

  Future<void> _togglePostLike(Map<String, dynamic> post) async {
    final postId = _postId(post);
    if (postId == null) return;
    final id = '$postId';
    final wasLiked = _postLiked(post);
    final prevCount = _postLikeCount(post);
    final nextLiked = !wasLiked;
    final nextCount =
        (prevCount + (nextLiked ? 1 : -1)).clamp(0, 1 << 30);
    _patchPost(id, {
      'is_liked': nextLiked,
      'isLiked': nextLiked,
      'likes_count': nextCount,
      'like_count': nextCount,
    });
    try {
      final api = context.read<Session>().api;
      if (nextLiked) {
        await api.likeSocialPost(postId);
      } else {
        await api.unlikeSocialPost(postId);
      }
    } catch (_) {
      _patchPost(id, {
        'is_liked': wasLiked,
        'isLiked': wasLiked,
        'likes_count': prevCount,
        'like_count': prevCount,
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось обновить лайк')),
        );
      }
    }
  }

  Future<void> _togglePostFavorite(Map<String, dynamic> post) async {
    final uid = _myUserId;
    final id = '${post['id'] ?? ''}';
    if (uid == null || id.isEmpty) return;
    final next = post['isFavorite'] != true;
    await GarageFavoritesStore.setPostFavorite(uid, post, next);
    if (!mounted) return;
    setState(() {
      _posts = [
        for (final p in _posts)
          if ('${p['id']}' == id) {...p, 'isFavorite': next} else p,
      ];
    });
    await _reloadFavorites();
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
    await _reloadFavorites();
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
    context.watch<Session>();
    return Scaffold(
      backgroundColor: HubTheme.pageOf(context),
      appBar: AppBar(
        backgroundColor: HubTheme.pageOf(context),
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
            HubErrorBanner(
              message: 'Сервер: $_error',
              onRetry: _load,
            ),
          Expanded(
            child: _loading
                ? const HubLoading()
                : HubContentWidth(
                    child: IndexedStack(
                      index: _tab,
                      children: [
                        _Feed(
                          posts: _visiblePosts,
                          onRefresh: _load,
                          onFavorite: _togglePostFavorite,
                          onLike: _togglePostLike,
                          onPatchPost: _patchPost,
                        ),
                        GarageChatListScreen(
                          key: _chatListKey,
                          embedded: true,
                          onActivity: _refreshUnread,
                        ),
                        _Shop(
                          listings: _visibleListings,
                          onFavorite: _toggleListingFavorite,
                        ),
                        _FavoritesTab(
                          posts: _favPosts,
                          listings: _favListings,
                          onRefresh: () async {
                            await _reloadFavorites();
                            await _load();
                          },
                          onTogglePost: _togglePostFavorite,
                          onToggleListing: _toggleListingFavorite,
                          onLike: _togglePostLike,
                          onPatchPost: _patchPost,
                        ),
                      ],
                    ),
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
          if (i == 3) {
            _reloadFavorites();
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
  const _Feed({
    required this.posts,
    required this.onRefresh,
    required this.onFavorite,
    required this.onLike,
    required this.onPatchPost,
    this.shrinkWrap = false,
  });
  final List<Map<String, dynamic>> posts;
  final Future<void> Function() onRefresh;
  final Future<void> Function(Map<String, dynamic> post) onFavorite;
  final Future<void> Function(Map<String, dynamic> post) onLike;
  final void Function(String postId, Map<String, dynamic> patch) onPatchPost;
  final bool shrinkWrap;

  static int? _authorId(Map<String, dynamic> p) {
    final id = p['user_id'] ??
        p['userId'] ??
        p['author_id'] ??
        p['owner_user_id'];
    if (id is int) return id;
    return int.tryParse('$id');
  }

  static List<String> _photos(Map<String, dynamic> p) {
    final raw = p['photos'] ?? p['images'] ?? p['media'] ?? p['imagePaths'];
    if (raw is! List) return const [];
    return [
      for (final e in raw)
        if ('$e'.startsWith('http')) '$e',
    ];
  }

  @override
  Widget build(BuildContext context) {
    if (posts.isEmpty) {
      return const HubEmptyState(
        icon: Icons.dynamic_feed_outlined,
        title: 'Лента пуста',
        subtitle: 'Нажми +, чтобы написать запись с фото.',
      );
    }
    final list = ListView.separated(
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: shrinkWrap
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(14, 12, 14, 88),
      itemCount: posts.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
          final p = posts[i];
          final author = (p['author_name'] ??
                  p['authorName'] ??
                  p['display_name'] ??
                  p['username'] ??
                  'Участник')
              .toString();
          final content = (p['content'] ??
                  p['text'] ??
                  p['description'] ??
                  '')
              .toString();
          final when = (p['created_at'] ??
                  p['createdAt'] ??
                  p['createdAtIso'] ??
                  '')
              .toString();
          final uid = _authorId(p);
          final photos = _photos(p);
          final postId = p['id'] is int
              ? p['id'] as int
              : int.tryParse('${p['id'] ?? ''}');
          final liked =
              p['is_liked'] == true || p['isLiked'] == true;
          final likeCount =
              ((p['likes_count'] ?? p['like_count'] ?? 0) as num).toInt();
          final commentCount = ((p['comments_count'] ??
                  p['comment_count'] ??
                  0) as num)
              .toInt();
          final route = FeedRouteAttachment.fromPost(p);
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: HubTheme.panelOf(context),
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
                      IconButton(
                        tooltip: 'Избранное',
                        onPressed: () => onFavorite(p),
                        icon: Icon(
                          p['isFavorite'] == true
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          color: p['isFavorite'] == true
                              ? const Color(0xFFF9A825)
                              : HubTheme.mutedTextOf(context),
                        ),
                      ),
                      PopupMenuButton<String>(
                        onSelected: (v) {
                          if (v == 'report' && postId != null) {
                            showContentReportSheet(
                              context: context,
                              contentType: 'post',
                              contentId: '$postId',
                              contentTitle: content.length > 80
                                  ? '${content.substring(0, 80)}…'
                                  : content,
                              ownerName: author,
                            );
                          }
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: 'report',
                            child: Text('Пожаловаться'),
                          ),
                        ],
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
                if (route != null) ...[
                  const SizedBox(height: 10),
                  _FeedRouteCard(route: route),
                ],
                if (postId != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: () => onLike(p),
                        icon: Icon(
                          liked
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 20,
                          color: liked ? HubTheme.primary : null,
                        ),
                        label: Text('$likeCount'),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          showSocialCommentsSheet(
                            context: context,
                            postId: postId,
                            initialCount: commentCount,
                            onCountChanged: (n) => onPatchPost(
                              '$postId',
                              {
                                'comments_count': n,
                                'comment_count': n,
                              },
                            ),
                          );
                        },
                        icon: const Icon(Icons.chat_bubble_outline, size: 20),
                        label: Text('$commentCount'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
    );
    if (shrinkWrap) return list;
    return RefreshIndicator(onRefresh: onRefresh, child: list);
  }
}

class _FeedRouteCard extends StatelessWidget {
  const _FeedRouteCard({required this.route});

  final FeedRouteAttachment route;

  Future<void> _saveToLibrary(BuildContext context) async {
    final session = context.read<Session>();
    final carId = session.selectedCar?['id'];
    final track = [
      for (final p in route.preview) (lat: p.latitude, lon: p.longitude),
    ];
    final items = await LocalStore.loadRoutes(carId);
    final item = SavedRoutesUtils.buildLibraryItem(
      title: route.title,
      track: track,
      difficulty: route.difficultyEnum,
    );
    items.insert(0, item);
    await LocalStore.saveRoutes(
      carId,
      SavedRoutesUtils.capKept(items),
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Сохранено: ${route.title}')),
      );
    }
  }

  void _openMap(BuildContext context) {
    if (route.preview.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Нет точек маршрута для карты')),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => MapScreen(
          initialTrack: [
            for (final p in route.preview) LatLng(p.latitude, p.longitude),
          ],
          trackLabel: route.title,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final diff = route.difficultyEnum.label;
    final dist = route.distanceKm > 0
        ? '${route.distanceKm.toStringAsFixed(1)} км'
        : null;
    final muted = HubTheme.mutedTextOf(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: HubTheme.pageOf(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: HubTheme.hairlineOf(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.route_outlined, color: HubTheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  route.title,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            [
              if (dist != null) dist,
              if (route.pointsCount > 0) '${route.pointsCount} тчк',
              if (diff.isNotEmpty) diff,
            ].join(' · '),
            style: TextStyle(fontSize: 13, color: muted),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _openMap(context),
                  child: const Text('На карте'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: HubTheme.primary,
                  ),
                  onPressed: () => _saveToLibrary(context),
                  child: const Text('В маршруты'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Shop extends StatelessWidget {
  const _Shop({required this.listings, required this.onFavorite});
  final List<Map<String, dynamic>> listings;
  final Future<void> Function(Map<String, dynamic> listing) onFavorite;

  @override
  Widget build(BuildContext context) {
    if (listings.isEmpty) {
      return const HubEmptyState(
        icon: Icons.storefront_outlined,
        title: 'Объявлений пока нет',
        subtitle: 'Нажми +, чтобы добавить товар или услугу.',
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
        final condition = (l['condition'] ?? l['state'] ?? '').toString().trim();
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
        final fav = l['isFavorite'] == true;
        return ListTile(
          tileColor: HubTheme.panelOf(context),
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
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (price.isNotEmpty || condition.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (price.isNotEmpty)
                      Chip(
                        label: Text(price),
                        visualDensity: VisualDensity.compact,
                        labelStyle: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    if (condition.isNotEmpty)
                      Chip(
                        label: Text(condition),
                        visualDensity: VisualDensity.compact,
                        labelStyle: const TextStyle(fontSize: 12),
                      ),
                  ],
                ),
              Text(
                [
                  if (kind.isNotEmpty) kind,
                  if (cat.isNotEmpty) cat,
                ].join(' · '),
                style: TextStyle(
                  fontSize: 12,
                  color: HubTheme.mutedTextOf(context),
                ),
              ),
            ],
          ),
          isThreeLine: true,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Подробнее',
                onPressed: () => showShopListingDetailSheet(context, l),
                icon: Icon(
                  Icons.info_outline,
                  color: HubTheme.mutedTextOf(context),
                ),
              ),
              IconButton(
                tooltip: 'Избранное',
                onPressed: () => onFavorite(l),
                icon: Icon(
                  fav ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: fav
                      ? const Color(0xFFF9A825)
                      : HubTheme.mutedTextOf(context),
                ),
              ),
            ],
          ),
          onTap: () => showShopListingDetailSheet(context, l),
          onLongPress: oid == null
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

class _FavoritesTab extends StatelessWidget {
  const _FavoritesTab({
    required this.posts,
    required this.listings,
    required this.onRefresh,
    required this.onTogglePost,
    required this.onToggleListing,
    required this.onLike,
    required this.onPatchPost,
  });

  final List<Map<String, dynamic>> posts;
  final List<Map<String, dynamic>> listings;
  final Future<void> Function() onRefresh;
  final Future<void> Function(Map<String, dynamic> post) onTogglePost;
  final Future<void> Function(Map<String, dynamic> listing) onToggleListing;
  final Future<void> Function(Map<String, dynamic> post) onLike;
  final void Function(String postId, Map<String, dynamic> patch) onPatchPost;

  @override
  Widget build(BuildContext context) {
    final muted = HubTheme.mutedTextOf(context);
    if (posts.isEmpty && listings.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 48),
            Icon(Icons.star_outline_rounded, size: 72, color: muted),
            const SizedBox(height: 12),
            const Text(
              'Пока пусто',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'Отмечайте звёздочкой посты и товары — они появятся здесь.',
              textAlign: TextAlign.center,
              style: TextStyle(color: muted),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
        children: [
          const Text(
            'Избранное',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 18,
              color: HubTheme.primary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Сохранённые истории и объявления (локально на устройстве)',
            style: TextStyle(fontSize: 13, color: muted),
          ),
          if (posts.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text(
              'Истории',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 8),
            _Feed(
              posts: posts,
              onRefresh: onRefresh,
              onFavorite: onTogglePost,
              shrinkWrap: true,
              onLike: onLike,
              onPatchPost: onPatchPost,
            ),
          ],
          if (listings.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text(
              'Магазин',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
            const SizedBox(height: 8),
            ...listings.map((l) {
              final title =
                  (l['title'] ?? l['name'] ?? 'Объявление').toString();
              final price = (l['price_label'] ??
                      l['priceLabel'] ??
                      l['price'] ??
                      '')
                  .toString()
                  .trim();
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.storefront, color: HubTheme.primary),
                title: Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: price.isEmpty ? null : Text(price),
                trailing: IconButton(
                  onPressed: () => onToggleListing(l),
                  icon: const Icon(
                    Icons.star_rounded,
                    color: Color(0xFFF9A825),
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
