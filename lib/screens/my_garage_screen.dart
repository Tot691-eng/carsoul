import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/garage_post.dart';
import '../models/shop_listing.dart';
import '../models/user_account_profile.dart';
import '../providers/auth_provider.dart';
import '../services/garage_route_service.dart';
import '../services/garage_favorites_store.dart';
import '../services/garage_local_store.dart';
import '../services/garage_remote_store.dart';
import '../services/listings_remote_store.dart';
import '../services/my_garage_activity_service.dart';
import '../services/app_icon_badge_service.dart';
import '../services/shop_local_store.dart';
import '../services/user_account_store.dart';
import '../utils/constants.dart';
import '../widgets/content_report_sheet.dart';
import '../widgets/garage_onboarding.dart';
import '../widgets/tab_circle_action_button.dart';
import '../widgets/threaded_local_comments_sheet.dart';
import 'add_garage_post_screen.dart';
import 'add_shop_listing_screen.dart';
import 'garage_chat_list_screen.dart';
import 'garage_friends_screen.dart';
import 'garage_user_profile_screen.dart';
import 'user_account_screen.dart';

/// Раздел «Мой гараж»: лента и объявления синхронизируются с сервером.
class MyGarageScreen extends StatefulWidget {
  const MyGarageScreen({super.key});

  @override
  State<MyGarageScreen> createState() => _MyGarageScreenState();
}

class _MyGarageScreenState extends State<MyGarageScreen> {
  bool _loading = true;
  bool _publishing = false;
  int _navIndex = 0;
  List<GaragePost> _posts = [];
  List<ShopListing> _shopListings = [];
  UserAccountProfile _profile = const UserAccountProfile();
  String? _feedError;
  List<({String name, String? avatarUrl, int? userId, bool isOnline})> _friends = [];
  int _unreadMessages = 0;
  String _feedQuery = '';
  String _feedSort = 'interest';
  /// all | stories | shop
  String _feedType = 'all';
  /// all | sale | wanted
  String _shopKindFilter = 'all';
  /// all | part | accessory | car | service
  String _shopCategoryFilter = 'all';
  Timer? _presenceTimer;
  final GlobalKey<GarageChatListScreenState> _chatListKey = GlobalKey<GarageChatListScreenState>();

  bool get _useRemote {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    return auth.isAuthenticated &&
        !auth.isDemoAccount &&
        !auth.isTestAccount &&
        !auth.isTest2Account;
  }

  bool get _showComposeFab => _navIndex == 0 || _navIndex == 2 || _navIndex == 3;

  @override
  void initState() {
    super.initState();
    _load().then((_) {
      if (mounted) showGarageOnboardingIfNeeded(context);
    });
    _presenceTimer = Timer.periodic(const Duration(seconds: 25), (_) => _tickPresence());
  }

  @override
  void dispose() {
    _presenceTimer?.cancel();
    super.dispose();
  }

  Future<void> _tickPresence() async {
    if (!_useRemote || !mounted) return;
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final api = auth.apiService;
      final userId = auth.userId;
      if (userId == null || userId <= 0) return;
      await api.socialHeartbeat();
      final total = await MyGarageActivityService.refresh(
        api,
        currentUserId: userId,
      );
      final unread = await api.getSocialMessagesUnread();
      if (mounted) {
        setState(() => _unreadMessages = unread);
        if (_navIndex != 2 && total != _unreadMessages) {
          MyGarageActivityService.badgeCount.value = total;
        }
      }
    } catch (_) {}
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _loadProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    var p = await UserAccountStore.load(prefs, auth.email);
    if (_useRemote) {
      try {
        final me = await auth.apiService.getAuthMe();
        p = p.copyWith(
          displayName: (me['full_name'] ?? '').toString().trim().isNotEmpty
              ? (me['full_name'] ?? '').toString().trim()
              : p.displayName,
          username: (me['username'] ?? '').toString().trim().isNotEmpty
              ? (me['username'] ?? '').toString().trim()
              : p.username,
          bio: (me['bio'] ?? '').toString().trim().isNotEmpty
              ? (me['bio'] ?? '').toString().trim()
              : p.bio,
          website: (me['website'] ?? '').toString().trim().isNotEmpty
              ? (me['website'] ?? '').toString().trim()
              : p.website,
          avatarUrl: (me['avatar'] ?? '').toString().trim().isNotEmpty
              ? (me['avatar'] ?? '').toString().trim()
              : p.avatarUrl,
        );
        await UserAccountStore.save(prefs, auth.email, p);
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() => _profile = p);
  }

  Future<void> _load({bool soft = false}) async {
    // Soft-refresh: не прячем уже показанную ленту за кружком (меньше «зависания»).
    final blank = !soft || _posts.isEmpty;
    if (mounted) {
      setState(() {
        if (blank) _loading = true;
        _feedError = null;
      });
    }
    try {
      await _loadProfile();
      await _syncLocalProfileToServer();

      List<GaragePost> posts = [];
      List<ShopListing> shop = [];
      List<({String name, String? avatarUrl, int? userId, bool isOnline})> friends = [];
      var unread = 0;
      String? feedError;
      if (_useRemote) {
        final auth = Provider.of<AuthProvider>(context, listen: false);
        final api = auth.apiService;
        await api.socialHeartbeat();

        try {
          posts = await GarageRemoteStore.loadPosts(api);
          // Только объявления текущего пользователя — не общая витрина всех.
          shop = await ListingsRemoteStore.loadListings(
            api,
            userId: auth.userId,
          );
          await ShopLocalStore.saveListings(shop);
        } catch (e) {
          posts = await GarageLocalStore.loadPosts();
          final uid = auth.userId;
          shop = uid != null && uid > 0
              ? await ShopLocalStore.loadListingsForUser(uid)
              : await ShopLocalStore.loadListings();
          final msg = e.toString().replaceFirst('Exception: ', '');
          if (msg.contains('Сессия') ||
              msg.contains('Unauthorized') ||
              msg.contains('401')) {
            feedError = 'Сессия истекла — выйдите и войдите снова.';
          } else {
            feedError = 'Лента: $msg';
          }
          if (mounted) _snack(feedError);
        }

        try {
          final rawFriends = await api.getSocialFriends();
          friends = rawFriends
              .map((e) {
                final name =
                    (e['full_name'] ?? e['username'] ?? 'Друг').toString();
                final uid = _parseUserId(e['user_id'] ?? e['id']);
                return (
                  name: name.trim().isEmpty ? 'Друг' : name.trim(),
                  avatarUrl: e['avatar']?.toString(),
                  userId: uid,
                  isOnline: e['is_online'] == true,
                );
              })
              .where((f) => f.userId != null)
              .toList();
        } catch (_) {
          // друзья не блокируют ленту
        }

        try {
          unread = await api.getSocialMessagesUnread();
        } catch (_) {}
      } else {
        final localAuth = Provider.of<AuthProvider>(context, listen: false);
        posts = await GarageLocalStore.loadPosts();
        final uid = localAuth.userId;
        shop = uid != null && uid > 0
            ? await ShopLocalStore.loadListingsForUser(uid)
            : await ShopLocalStore.loadListings();
      }

      if (!mounted) return;
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final userId = auth.userId;
      // Защита от старого локального кэша «все объявления сразу».
      if (userId != null && userId > 0) {
        shop = shop
            .where((e) => e.ownerUserId == null || e.ownerUserId == userId)
            .toList();
      }
      // Подтянуть локальные лайки/избранное и снимки избранного (только текущего пользователя).
      final favPostIds = await GarageFavoritesStore.favoritePostIds(userId);
      posts = [
        for (final p in posts)
          p.copyWith(
            isFavorite: favPostIds.contains(p.id),
            favoriteCount: favPostIds.contains(p.id)
                ? (p.favoriteCount > 0 ? p.favoriteCount : 1)
                : p.favoriteCount,
          ),
      ];
      final mergedShop = <ShopListing>[];
      for (final item in shop) {
        var next = await ShopLocalStore.mergeLocalEngagement(item);
        next = await GarageFavoritesStore.applyListingFavoriteState(userId, next);
        mergedShop.add(next);
      }
      shop = mergedShop;
      if (_useRemote) {
        if (userId != null && userId > 0) {
          await MyGarageActivityService.markSeenFromPosts(
            posts,
            currentUserId: userId,
          );
        }
        MyGarageActivityService.badgeCount.value = unread;
        await AppIconBadgeService.update(unread);
      }
      if (!mounted) return;
      setState(() {
        _posts = posts;
        _shopListings = shop;
        _friends = friends;
        _unreadMessages = unread;
        _feedError = feedError;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _feedError = 'Лента: ${e.toString().replaceFirst('Exception: ', '')}';
      });
    }
  }

  Future<void> _openAccount() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const UserAccountScreen()),
    );
    if (mounted) await _loadProfile();
  }

  String _feedAuthorLabel([GaragePost? post]) {
    if (post != null) {
      final remote = post.authorName?.trim();
      if (remote != null && remote.isNotEmpty) return remote;
    }
    final n = _profile.displayName.trim();
    if (n.isNotEmpty) return n;
    return 'Вы';
  }

  String _shopAuthorLabel(ShopListing item) {
    final owner = item.ownerName?.trim();
    if (owner != null && owner.isNotEmpty) return owner;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (item.ownerUserId != null && item.ownerUserId == auth.userId) {
      return _feedAuthorLabel();
    }
    return 'Пользователь';
  }

  bool _isMyShopListing(ShopListing item) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final uid = auth.userId;
    if (uid == null || uid <= 0) return true;
    if (item.ownerUserId == null) return true;
    return item.ownerUserId == uid;
  }

  List<GaragePost> _visibleFeedPosts() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final query = _feedQuery.trim().toLowerCase();
    var posts = _posts.where((post) {
      final isShop = post.isMarketplaceListing;
      if (_feedType == 'stories' && isShop) return false;
      if (_feedType == 'shop') {
        // Только объявления других пользователей.
        if (!isShop) return false;
        if (post.isOwnedBy(auth.userId)) return false;
      }
      if (query.isEmpty) return true;
      final text = [
        post.description,
        post.authorName ?? '',
      ].join(' ').toLowerCase();
      return text.contains(query);
    }).toList();
    if (_feedSort == 'recent') {
      posts.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return posts;
    }
    int score(GaragePost post) {
      var total = post.likeCount * 3 + post.commentCount * 5;
      if (post.isOwnedBy(auth.userId)) total -= 2;
      final ageHours = DateTime.now().difference(post.createdAt).inHours.clamp(0, 240);
      total += (240 - ageHours) ~/ 6;
      if (query.isNotEmpty && post.description.toLowerCase().contains(query)) {
        total += 12;
      }
      if (post.description.contains('#')) total += 2;
      return total;
    }

    posts.sort((a, b) {
      final byScore = score(b).compareTo(score(a));
      if (byScore != 0) return byScore;
      return b.createdAt.compareTo(a.createdAt);
    });
    return posts;
  }

  Future<void> _addPost() async {
    if (_publishing) return;
    final created = await Navigator.of(context).push<GaragePost>(
      MaterialPageRoute(builder: (_) => const AddGaragePostScreen()),
    );
    if (created == null) return;

    if (_useRemote) {
      setState(() => _publishing = true);
      try {
        final auth = Provider.of<AuthProvider>(context, listen: false);
        await GarageRemoteStore.publish(
          auth.apiService,
          description: created.description,
          localImagePaths: created.imagePaths,
        );
        _snack('Пост опубликован');
      } catch (e) {
        _snack('Не удалось опубликовать: $e');
        if (mounted) setState(() => _publishing = false);
        return;
      }
      if (mounted) setState(() => _publishing = false);
    } else {
      await GarageLocalStore.addPost(created);
    }
    await _load(soft: true);
  }

  Future<void> _addShopListing() async {
    final created = await Navigator.of(context).push<ShopListing>(
      MaterialPageRoute(builder: (_) => const AddShopListingScreen()),
    );
    if (created == null) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (_useRemote) {
      try {
        final saved = await ListingsRemoteStore.create(
          auth.apiService,
          created.copyWith(
            ownerUserId: auth.userId,
            ownerName: _feedAuthorLabel(),
            ownerAvatarUrl: _profile.avatarUrl,
          ),
        );
        await ShopLocalStore.addListing(saved);
      } catch (e) {
        _snack('Не удалось опубликовать объявление: $e');
        return;
      }
    } else {
      final listing = created.copyWith(
        ownerUserId: auth.userId,
        ownerName: _feedAuthorLabel(),
        ownerAvatarUrl: _profile.avatarUrl,
      );
      await ShopLocalStore.addListing(listing);
    }
    await _load(soft: true);
  }

  Future<void> _editShopListing(ShopListing item) async {
    final updated = await Navigator.of(context).push<ShopListing>(
      MaterialPageRoute(builder: (_) => AddShopListingScreen(editing: item)),
    );
    if (updated == null) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final next = updated.copyWith(
      ownerUserId: item.ownerUserId,
      ownerName: item.ownerName,
      ownerAvatarUrl: _profile.avatarUrl ?? item.ownerAvatarUrl,
      feedPostId: item.feedPostId,
    );
    if (_useRemote) {
      try {
        final saved = await ListingsRemoteStore.update(
          auth.apiService,
          next,
        );
        await ShopLocalStore.updateListing(saved);
      } catch (e) {
        _snack('Не удалось обновить объявление: $e');
        return;
      }
    } else {
      await ShopLocalStore.updateListing(next);
    }
    await _load(soft: true);
  }

  Future<void> _confirmDeleteShop(ShopListing item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить объявление?'),
        content: const Text('Объявление и фото будут удалены с устройства.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (_useRemote) {
      try {
        final auth = Provider.of<AuthProvider>(context, listen: false);
        await ListingsRemoteStore.delete(auth.apiService, item.id);
      } catch (_) {}
    }
    await ShopLocalStore.deleteListing(item.id);
    await _load(soft: true);
  }

  void _openShopMenu(ShopListing item) {
    final mine = _isMyShopListing(item);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (mine) ...[
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Редактировать'),
                onTap: () {
                  Navigator.pop(ctx);
                  _editShopListing(item);
                },
              ),
              ListTile(
                leading: Icon(Icons.delete_outline, color: Theme.of(ctx).colorScheme.error),
                title: Text('Удалить', style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                onTap: () {
                  Navigator.pop(ctx);
                  _confirmDeleteShop(item);
                },
              ),
            ],
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: const Text('Пожаловаться'),
              onTap: () {
                Navigator.pop(ctx);
                final auth = Provider.of<AuthProvider>(context, listen: false);
                unawaited(showContentReportSheet(
                  context: context,
                  api: auth.apiService,
                  contentType: 'объявление',
                  contentId: item.id,
                  contentTitle: item.title,
                  ownerName: item.ownerName ?? _shopAuthorLabel(item),
                ));
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openShopComments(ShopListing item) async {
    final author = _feedAuthorLabel();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => ThreadedLocalCommentsSheet(
        title: 'Вопросы и комментарии',
        inputHint: 'Ваш вопрос…',
        emptyMessage: 'Пока нет вопросов.\nНапишите первый — локально, для теста.',
        authorName: author,
        loadComments: () => ShopLocalStore.loadComments(item.id),
        onAddComment: (text, parentId) => ShopLocalStore.addComment(
          item.id,
          text,
          parentId: parentId,
          authorName: author,
        ),
        onChanged: _load,
      ),
    );
  }

  Future<void> _toggleShopLike(ShopListing item) async {
    final next = await ShopLocalStore.toggleLikeListing(item);
    setState(() {
      _shopListings = _shopListings.map((p) => p.id == item.id ? next : p).toList();
    });
  }

  Future<void> _toggleShopFavorite(ShopListing item) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final next = await ShopLocalStore.toggleFavoriteListing(item);
    await GarageFavoritesStore.setListingFavorite(
      auth.userId,
      next,
      next.isFavorite,
    );
    setState(() {
      _shopListings = _shopListings.map((p) => p.id == item.id ? next : p).toList();
    });
  }

  Future<void> _toggleFavorite(GaragePost post) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final nextFav = !post.isFavorite;
    final nextCount = (post.favoriteCount + (nextFav ? 1 : -1)).clamp(0, 1 << 30);
    final updated = post.copyWith(isFavorite: nextFav, favoriteCount: nextCount);
    setState(() {
      _posts = _posts.map((p) => p.id == post.id ? updated : p).toList();
    });
    await GarageFavoritesStore.setPostFavorite(auth.userId, updated, nextFav);
    if (!post.isRemote) {
      final local = await GarageLocalStore.loadPosts();
      final idx = local.indexWhere((p) => p.id == post.id);
      if (idx >= 0) {
        final merged = [...local]..[idx] = updated;
        await GarageLocalStore.savePosts(merged);
      }
    }
  }

  Future<void> _editPost(GaragePost post) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (post.isRemote && !post.isOwnedBy(auth.userId)) {
      _snack('Можно редактировать только свои посты');
      return;
    }
    final updated = await Navigator.of(context).push<GaragePost>(
      MaterialPageRoute(builder: (_) => AddGaragePostScreen(editing: post)),
    );
    if (updated == null) return;

    if (post.isRemote && _useRemote) {
      setState(() => _publishing = true);
      try {
        await GarageRemoteStore.update(
          auth.apiService,
          postId: post.id,
          description: updated.description,
          imagePaths: updated.imagePaths,
          previousRemoteUrls: post.imagePaths
              .where((p) => p.startsWith('http://') || p.startsWith('https://'))
              .toList(),
        );
        _snack('Пост обновлён');
      } catch (e) {
        _snack('Не удалось сохранить: $e');
      }
      if (mounted) setState(() => _publishing = false);
    } else {
      await GarageLocalStore.updatePost(updated);
    }
    await _load(soft: true);
  }

  Future<void> _confirmDeletePost(GaragePost post) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (post.isRemote && !post.isOwnedBy(auth.userId)) {
      _snack('Можно удалять только свои посты');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить пост?'),
        content: const Text('Пост и фото будут удалены.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    if (post.isRemote && _useRemote) {
      try {
        await GarageRemoteStore.delete(auth.apiService, post.id);
        _snack('Пост удалён');
      } catch (e) {
        _snack('Не удалось удалить: $e');
        return;
      }
    } else {
      await GarageLocalStore.deletePost(post.id);
    }
    await _load(soft: true);
  }

  void _openPostMenu(GaragePost post) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final canManage = !post.isRemote || post.isOwnedBy(auth.userId);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (canManage) ...[
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Редактировать'),
                onTap: () {
                  Navigator.pop(ctx);
                  _editPost(post);
                },
              ),
              ListTile(
                leading: Icon(Icons.delete_outline, color: Theme.of(ctx).colorScheme.error),
                title: Text('Удалить', style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                onTap: () {
                  Navigator.pop(ctx);
                  _confirmDeletePost(post);
                },
              ),
            ],
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: const Text('Пожаловаться'),
              onTap: () {
                Navigator.pop(ctx);
                unawaited(showContentReportSheet(
                  context: context,
                  api: auth.apiService,
                  contentType: 'пост',
                  contentId: post.id,
                  contentTitle: post.description.length > 80
                      ? '${post.description.substring(0, 80)}…'
                      : post.description,
                  ownerName: post.authorName,
                ));
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _shareListing(ShopListing item) async {
    final text = AppConstants.garageListingExternalShareText(
      listingId: item.id,
      title: item.title,
      priceLabel: item.priceLabel,
      description: item.description,
    );

    if (!_useRemote) {
      await Share.share(text, subject: 'Car Soul — объявление');
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.chat_bubble_outline),
              title: const Text('Друзьям в чат Car Soul'),
              subtitle: const Text('Ссылка на объявление уйдёт в личные сообщения'),
              onTap: () {
                Navigator.pop(ctx);
                _shareListingToFriends(item);
              },
            ),
            ListTile(
              leading: const Icon(Icons.ios_share),
              title: const Text('В другое приложение'),
              subtitle: const Text('WhatsApp, Telegram, SMS — со ссылкой на скачивание'),
              onTap: () async {
                Navigator.pop(ctx);
                await Share.share(text, subject: 'Car Soul — объявление');
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _shareListingToFriends(ShopListing item) async {
    if (!_useRemote) {
      _snack('Войдите в аккаунт, чтобы делиться в чат');
      return;
    }
    final auth = Provider.of<AuthProvider>(context, listen: false);
    List<Map<String, dynamic>> friends;
    try {
      friends = await auth.apiService.getSocialFriends();
    } catch (_) {
      _snack('Не удалось загрузить друзей');
      return;
    }
    if (friends.isEmpty) {
      _snack('Сначала добавьте друзей');
      return;
    }
    final selected = <int>{};
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return AlertDialog(
              title: const Text('Отправить в чат'),
              content: SizedBox(
                width: double.maxFinite,
                child: ListView(
                  shrinkWrap: true,
                  children: friends.map((f) {
                    final id = f['user_id'] ?? f['id'];
                    final uid = id is int ? id : int.tryParse('$id');
                    if (uid == null) return const SizedBox.shrink();
                    final name = (f['full_name'] ?? 'Друг').toString();
                    final checked = selected.contains(uid);
                    return CheckboxListTile(
                      value: checked,
                      title: Text(name),
                      onChanged: (v) {
                        setLocal(() {
                          if (v == true) {
                            selected.add(uid);
                          } else {
                            selected.remove(uid);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Отправить'),
                ),
              ],
            );
          },
        );
      },
    );
    if (ok != true || selected.isEmpty || !mounted) return;
    final body = AppConstants.garageListingChatShareText(
      listingId: item.id,
      title: item.title,
      priceLabel: item.priceLabel,
    );
    var sent = 0;
    for (final uid in selected) {
      try {
        await auth.apiService.sendSocialMessage(uid, body);
        sent++;
      } catch (_) {}
    }
    _snack(sent > 0 ? 'Отправлено: $sent' : 'Не удалось отправить');
  }

  Future<void> _sharePost(GaragePost post) async {
    if (!post.isRemote || !_useRemote) {
      final text = AppConstants.garagePostExternalShareText(
        postId: post.id,
        description: post.description,
      );
      await Share.share(text, subject: 'Car Soul — Мой гараж');
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.chat_bubble_outline),
              title: const Text('Друзьям в чат Car Soul'),
              subtitle: const Text('Ссылка на пост уйдёт в личные сообщения'),
              onTap: () {
                Navigator.pop(ctx);
                _sharePostToFriends(post);
              },
            ),
            ListTile(
              leading: const Icon(Icons.ios_share),
              title: const Text('В другое приложение'),
              subtitle: const Text('WhatsApp, Telegram, SMS — со ссылкой на скачивание'),
              onTap: () async {
                Navigator.pop(ctx);
                final text = AppConstants.garagePostExternalShareText(
                  postId: post.id,
                  description: post.description,
                );
                await Share.share(text, subject: 'Car Soul — Мой гараж');
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _sharePostToFriends(GaragePost post) async {
    if (!post.isRemote || !_useRemote) {
      _snack('Войдите в аккаунт, чтобы делиться в чат');
      return;
    }
    final auth = Provider.of<AuthProvider>(context, listen: false);
    List<Map<String, dynamic>> friends;
    try {
      friends = await auth.apiService.getSocialFriends();
    } catch (_) {
      _snack('Не удалось загрузить друзей');
      return;
    }
    if (friends.isEmpty) {
      _snack('Сначала добавьте друзей');
      return;
    }
    final selected = <int>{};
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return AlertDialog(
              title: const Text('Отправить в чат'),
              content: SizedBox(
                width: double.maxFinite,
                child: ListView(
                  shrinkWrap: true,
                  children: friends.map((f) {
                    final id = f['user_id'] ?? f['id'];
                    final uid = id is int ? id : int.tryParse('$id');
                    if (uid == null) return const SizedBox.shrink();
                    final name = (f['full_name'] ?? 'Друг').toString();
                    final checked = selected.contains(uid);
                    return CheckboxListTile(
                      value: checked,
                      title: Text(name),
                      onChanged: (v) {
                        setLocal(() {
                          if (v == true) {
                            selected.add(uid);
                          } else {
                            selected.remove(uid);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
                FilledButton(
                  onPressed: selected.isEmpty ? null : () => Navigator.pop(ctx, true),
                  child: const Text('Отправить'),
                ),
              ],
            );
          },
        );
      },
    );
    if (ok != true || selected.isEmpty) return;

    final text = AppConstants.garagePostChatShareText(
      postId: post.id,
      description: post.description,
    );
    var sent = 0;
    var failed = 0;
    for (final uid in selected) {
      try {
        await auth.apiService.sendSocialMessage(uid, text);
        sent++;
      } catch (_) {
        failed++;
      }
    }
    // Дополнительно фиксируем шаринг в inbox API (если доступен).
    final postId = int.tryParse(post.id);
    if (postId != null) {
      try {
        await auth.apiService.shareSocialPostToFriends(postId, selected.toList());
      } catch (_) {}
    }
    if (sent > 0) {
      _snack(failed == 0 ? 'Отправлено в чат: $sent' : 'Отправлено: $sent, ошибок: $failed');
      if (mounted) setState(() => _navIndex = 1);
    } else {
      _snack('Не удалось отправить в чат');
    }
  }

  Future<void> _openFriends() async {
    if (!_useRemote) {
      _snack('Войдите в аккаунт, чтобы искать друзей');
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const GarageFriendsScreen()),
    );
    if (mounted) await _load(soft: true);
  }

  Future<void> _openFriendProfile(int? userId, String name) async {
    if (userId == null) {
      _snack('Не удалось открыть профиль: у пользователя нет id');
      return;
    }
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => GarageUserProfileScreen(userId: userId, initialName: name),
      ),
    );
    if (mounted) await _load(soft: true);
  }

  int? _parseUserId(dynamic raw) {
    if (raw == null) return null;
    if (raw is int) return raw;
    return int.tryParse('$raw');
  }

  /// Локальный профиль (имя/@/о себе/сайт) раньше мог не уйти на сервер —
  /// тогда друзья видят пустую карточку. Подтягиваем при входе в гараж.
  Future<void> _syncLocalProfileToServer() async {
    if (!_useRemote) return;
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final prefs = await SharedPreferences.getInstance();
      final local = await UserAccountStore.load(prefs, auth.email);
      final me = await auth.apiService.getAuthMe();
      final serverName = (me['full_name'] ?? '').toString().trim();
      final serverUser = (me['username'] ?? '').toString().trim();
      final serverBio = (me['bio'] ?? '').toString().trim();
      final serverWeb = (me['website'] ?? '').toString().trim();
      final serverAvatar = (me['avatar'] ?? '').toString().trim();
      final payload = <String, dynamic>{};
      if (local.displayName.trim().isNotEmpty && serverName.isEmpty) {
        payload['full_name'] = local.displayName.trim();
      }
      if (local.username.trim().isNotEmpty && serverUser.isEmpty) {
        payload['username'] = local.username.trim().replaceFirst(RegExp(r'^@+'), '');
      }
      if (local.bio.trim().isNotEmpty && serverBio.isEmpty) {
        payload['bio'] = local.bio.trim();
      }
      if (local.website.trim().isNotEmpty && serverWeb.isEmpty) {
        payload['website'] = local.website.trim();
      }
      if (local.avatarUrl?.trim().isNotEmpty == true && serverAvatar.isEmpty) {
        payload['avatar'] = local.avatarUrl!.trim();
      } else if (local.avatarPhotoPath?.trim().isNotEmpty == true && serverAvatar.isEmpty) {
        try {
          final remoteAvatar = await auth.apiService.uploadGarageMedia(
            local.avatarPhotoPath!,
            purpose: 'avatar',
          );
          payload['avatar'] = remoteAvatar;
          await UserAccountStore.save(
            prefs,
            auth.email,
            local.copyWith(avatarUrl: remoteAvatar),
          );
        } catch (_) {}
      }
      if (payload.isEmpty) return;
      try {
        await auth.apiService.updateAuthMe(payload);
      } catch (_) {
        payload.remove('website');
        if (payload.isEmpty) return;
        await auth.apiService.updateAuthMe(payload);
      }
    } catch (_) {}
  }

  Future<void> _openComments(GaragePost post) async {
    final author = _feedAuthorLabel();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final remote = post.isRemote && _useRemote;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => ThreadedLocalCommentsSheet(
        title: 'Комментарии',
        inputHint: 'Комментарий…',
        emptyMessage: remote
            ? 'Пока нет комментариев.\nНапишите первый.'
            : 'Пока нет комментариев.\nНапишите первый — локально, для теста.',
        authorName: author,
        loadComments: () => remote
            ? GarageRemoteStore.loadComments(auth.apiService, post.id)
            : GarageLocalStore.loadComments(post.id),
        onAddComment: (text, parentId) => remote
            ? GarageRemoteStore.addComment(auth.apiService, post.id, text, parentId: parentId)
            : GarageLocalStore.addComment(
                post.id,
                text,
                parentId: parentId,
                authorName: author,
              ),
        onChanged: _load,
      ),
    );
  }

  Future<void> _toggleLike(GaragePost post) async {
    setState(() {
      _posts = _posts.map((p) {
        if (p.id != post.id) return p;
        final nextLiked = !p.isLiked;
        final nextCount = (p.likeCount + (nextLiked ? 1 : -1)).clamp(0, 1 << 30);
        return p.copyWith(isLiked: nextLiked, likeCount: nextCount);
      }).toList();
    });
    if (post.isRemote && _useRemote) {
      try {
        final auth = Provider.of<AuthProvider>(context, listen: false);
        await GarageRemoteStore.toggleLike(auth.apiService, post);
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _posts = _posts.map((p) {
            if (p.id != post.id) return p;
            return p.copyWith(isLiked: post.isLiked, likeCount: post.likeCount);
          }).toList();
        });
        _snack('Не удалось обновить лайк');
      }
    } else {
      await GarageLocalStore.toggleLike(post.id);
    }
  }

  Future<void> _openFeedFilters() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: StatefulBuilder(
            builder: (context, setModal) {
              Widget section(String title, List<Widget> children) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.55),
                        ),
                      ),
                      const SizedBox(height: 4),
                      ...children,
                    ],
                  ),
                );
              }

              Widget option({
                required String label,
                required bool selected,
                required VoidCallback onTap,
              }) {
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    label,
                    style: TextStyle(
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                    ),
                  ),
                  trailing: selected
                      ? Icon(Icons.check, color: Theme.of(context).colorScheme.primary)
                      : null,
                  onTap: () {
                    onTap();
                    setModal(() {});
                  },
                );
              }

              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
                    child: Text(
                      'Фильтры ленты',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                  ),
                  section('Тип', [
                    option(
                      label: 'Все',
                      selected: _feedType == 'all',
                      onTap: () => setState(() => _feedType = 'all'),
                    ),
                    option(
                      label: 'Истории',
                      selected: _feedType == 'stories',
                      onTap: () => setState(() => _feedType = 'stories'),
                    ),
                    option(
                      label: 'Магазин',
                      selected: _feedType == 'shop',
                      onTap: () => setState(() => _feedType = 'shop'),
                    ),
                  ]),
                  const Divider(height: 1),
                  section('Сортировка', [
                    option(
                      label: 'По интересу',
                      selected: _feedSort == 'interest',
                      onTap: () => setState(() => _feedSort = 'interest'),
                    ),
                    option(
                      label: 'Свежее',
                      selected: _feedSort == 'recent',
                      onTap: () => setState(() => _feedSort = 'recent'),
                    ),
                  ]),
                  if (_feedType == 'shop' || _navIndex == 3) ...[
                    const Divider(height: 1),
                    section('Тип объявления', [
                      option(
                        label: 'Все',
                        selected: _shopKindFilter == 'all',
                        onTap: () => setState(() => _shopKindFilter = 'all'),
                      ),
                      option(
                        label: 'Продаю',
                        selected: _shopKindFilter == ShopListing.kindSale,
                        onTap: () => setState(
                          () => _shopKindFilter = ShopListing.kindSale,
                        ),
                      ),
                      option(
                        label: 'Куплю',
                        selected: _shopKindFilter == ShopListing.kindWanted,
                        onTap: () => setState(
                          () => _shopKindFilter = ShopListing.kindWanted,
                        ),
                      ),
                    ]),
                    const Divider(height: 1),
                    section('Категория', [
                      option(
                        label: 'Все',
                        selected: _shopCategoryFilter == 'all',
                        onTap: () =>
                            setState(() => _shopCategoryFilter = 'all'),
                      ),
                      for (final cat in [
                        ShopListing.categoryPart,
                        ShopListing.categoryAccessory,
                        ShopListing.categoryCar,
                        ShopListing.categoryService,
                      ])
                        option(
                          label: ShopListing.categoryTitleRu(cat),
                          selected: _shopCategoryFilter == cat,
                          onTap: () =>
                              setState(() => _shopCategoryFilter = cat),
                        ),
                    ]),
                  ],
                  const SizedBox(height: 12),
                ],
              );
            },
          ),
        );
      },
    );
  }

  String _feedFiltersLabel() {
    final type = switch (_feedType) {
      'stories' => 'Истории',
      'shop' => 'Магазин',
      _ => 'Все',
    };
    final sort = _feedSort == 'recent' ? 'свежее' : 'интерес';
    return '$type · $sort';
  }

  String _formatDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final y = dt.year.toString();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$d.$m.$y $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titles = const [
      'Лента',
      'Сообщения',
      'Мои истории',
      'Мой магазин',
      'Избранное',
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_navIndex.clamp(0, titles.length - 1)]),
        actions: [
          IconButton(
            tooltip: 'Аккаунт',
            onPressed: _openAccount,
            icon: const Icon(Icons.people_alt_outlined),
          ),
        ],
      ),
      bottomNavigationBar: Material(
        elevation: 0,
        color: theme.scaffoldBackgroundColor,
        child: BottomNavigationBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          currentIndex: _navIndex,
          type: BottomNavigationBarType.fixed,
          selectedItemColor: theme.colorScheme.primary,
          unselectedItemColor: theme.brightness == Brightness.dark
              ? theme.colorScheme.onSurface.withValues(alpha: 0.55)
              : Colors.grey,
          onTap: (i) {
            setState(() => _navIndex = i);
            if (i == 1) {
              _chatListKey.currentState?.reload(silent: true);
              _tickPresence();
            }
          },
          items: [
            const BottomNavigationBarItem(
              icon: Icon(Icons.dynamic_feed_outlined),
              activeIcon: Icon(Icons.dynamic_feed),
              label: 'Лента',
            ),
            BottomNavigationBarItem(
              icon: Badge(
                isLabelVisible: _unreadMessages > 0,
                label: Text(_unreadMessages > 99 ? '99+' : '$_unreadMessages'),
                child: const Icon(Icons.chat_bubble_outline),
              ),
              activeIcon: Badge(
                isLabelVisible: _unreadMessages > 0,
                label: Text(_unreadMessages > 99 ? '99+' : '$_unreadMessages'),
                child: const Icon(Icons.chat_bubble),
              ),
              label: 'Чаты',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.auto_stories_outlined),
              activeIcon: Icon(Icons.auto_stories),
              label: 'История',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.storefront_outlined),
              activeIcon: Icon(Icons.storefront),
              label: 'Магазин',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.star_outline_rounded),
              activeIcon: Icon(Icons.star_rounded),
              label: 'Избранное',
            ),
          ],
        ),
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: SafeArea(
              bottom: false,
              child: IndexedStack(
                index: _navIndex,
                children: [
                  _buildFeedTab(theme),
                  GarageChatListScreen(key: _chatListKey, embedded: true),
                  _buildMyStoriesTab(theme),
                  _buildShopTab(theme),
                  _buildFavoritesTab(theme),
                ],
              ),
            ),
          ),
          if (_showComposeFab)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: TabCircleActionAnchor(
                  child: TabCircleActionButton(
                    icon: Icons.add,
                    label: _navIndex == 3 ? 'Товар' : 'История',
                    onTap: _publishing
                        ? () {}
                        : (_navIndex == 3 ? _addShopListing : _addPost),
                  ),
                ),
              ),
            ),
          if (_publishing)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black.withOpacity(0.35),
                child: const Center(
                  child: Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 14),
                          Text('Публикация…'),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sectionHeader({
    required String title,
    required String subtitle,
    IconData? icon,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, color: cs.primary, size: 22),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: cs.onSurface.withOpacity(0.95),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 13, color: cs.onSurface.withOpacity(0.55)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeedTab(ThemeData theme) {
    final visiblePosts = _visibleFeedPosts();
    // Шире и выше, чем прежний «подогнать в первый экран» (часто 2.5–3:1),
    // чтобы фото меньше обрезалось BoxFit.cover.
    const feedAspect = 4 / 3;
    return Builder(
      builder: (context) {
        final bottomClear =
            TabCircleActionAnchor.listBottomClearanceWithNavBar(context);

        return RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, 4, 16, bottomClear),
            children: [
              _GarageProfileStrip(
                profile: _profile,
                onTap: _openAccount,
                compact: true,
              ),
              const SizedBox(height: 6),
              _FriendsRow(
                friends: _friends,
                onOpenFriends: _openFriends,
                onTapFriend: _openFriendProfile,
                compact: true,
              ),
              // Same gap as between search field and first post below.
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(Icons.dynamic_feed, color: theme.colorScheme.primary, size: 20),
                  const SizedBox(width: 6),
                  Text(
                    'Лента',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.95),
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: _openFeedFilters,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: theme.colorScheme.onSurface,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Фильтры',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurface
                                .withValues(alpha: 0.9),
                          ),
                        ),
                        const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                      ],
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  _feedFiltersLabel(),
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                  ),
                ),
              ),
              TextField(
                onChanged: (value) => setState(() => _feedQuery = value),
                decoration: InputDecoration(
                  hintText: 'Поиск по ленте: слова и #хэштеги',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerHighest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
              if (_feedError != null) ...[
                const SizedBox(height: 6),
                Text(
                  _feedError!,
                  style: TextStyle(fontSize: 12, color: theme.colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.only(top: 22),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (visiblePosts.isEmpty)
                _EmptyGarage(
                  onCreate: _feedType == 'shop'
                      ? () => setState(() => _navIndex = 3)
                      : _addPost,
                  title: _feedType == 'shop'
                      ? 'Пока нет объявлений в ленте'
                      : _feedType == 'stories'
                          ? 'Пока нет историй'
                          : 'Пока нет постов',
                  subtitle: _feedType == 'shop'
                      ? 'Здесь появятся товары других пользователей.'
                      : 'Добавьте первую историю: фото машины, описание, эмоции.',
                  buttonLabel: _feedType == 'shop'
                      ? 'К своему магазину'
                      : 'Добавить историю',
                )
              else
                ...visiblePosts.map(
                  (p) {
                    final auth =
                        Provider.of<AuthProvider>(context, listen: false);
                    final mine = p.isOwnedBy(auth.userId);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _GaragePostCard(
                        post: p,
                        authorLabel: _feedAuthorLabel(p),
                        authorAvatarPath: (!p.isRemote && mine)
                            ? _profile.avatarPhotoPath
                            : null,
                        authorAvatarUrl: (p.authorAvatarUrl != null &&
                                p.authorAvatarUrl!.trim().isNotEmpty)
                            ? p.authorAvatarUrl
                            : ((!p.isRemote && mine)
                                ? _profile.avatarUrl
                                : null),
                        dateText: _formatDate(p.createdAt.toLocal()),
                        imageAspectRatio: feedAspect,
                        compact: true,
                        onLike: () => _toggleLike(p),
                        onFavorite: () => _toggleFavorite(p),
                        onComment: () => _openComments(p),
                        onShare: () => _sharePost(p),
                        onMore: () => _openPostMenu(p),
                        onAuthorTap: () {
                          final uid = p.userId;
                          if (uid != null) {
                            _openFriendProfile(uid, _feedAuthorLabel(p));
                          } else if (mine) {
                            _openAccount();
                          } else {
                            _snack('У этой публикации нет id автора');
                          }
                        },
                      ),
                    );
                  },
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMyStoriesTab(ThemeData theme) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final mine = _posts.where((p) => p.isOwnedBy(auth.userId)).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          TabCircleActionAnchor.listBottomClearanceWithNavBar(context),
        ),
        children: [
          _sectionHeader(
            title: 'Мои истории',
            subtitle: 'Ваши публикации — покажите машину миру',
            icon: Icons.auto_stories,
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(top: 22),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (mine.isEmpty)
            _EmptyGarage(
              onCreate: _addPost,
              title: 'У вас ещё нет историй',
              subtitle: 'Добавьте фото авто и расскажите о ней — друзья увидят это в ленте.',
              buttonLabel: 'Создать историю',
            )
          else
            ...mine.map(
              (p) => Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _GaragePostCard(
                  post: p,
                  authorLabel: _feedAuthorLabel(p),
                  authorAvatarPath: p.isRemote ? null : _profile.avatarPhotoPath,
                  authorAvatarUrl: (p.authorAvatarUrl != null &&
                          p.authorAvatarUrl!.trim().isNotEmpty)
                      ? p.authorAvatarUrl
                      : (p.isRemote ? null : _profile.avatarUrl),
                  dateText: _formatDate(p.createdAt.toLocal()),
                  onLike: () => _toggleLike(p),
                  onFavorite: () => _toggleFavorite(p),
                  onComment: () => _openComments(p),
                  onShare: () => _sharePost(p),
                  onMore: () => _openPostMenu(p),
                  onAuthorTap: () {
                    final uid = p.userId;
                    if (uid != null) {
                      _openFriendProfile(uid, _feedAuthorLabel(p));
                    } else {
                      _openAccount();
                    }
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFavoritesTab(ThemeData theme) {
    final cs = theme.colorScheme;
    return FutureBuilder<
        ({List<GaragePost> posts, List<ShopListing> listings})>(
      future: () async {
        final auth = Provider.of<AuthProvider>(context, listen: false);
        final posts =
            await GarageFavoritesStore.loadFavoritePosts(auth.userId);
        final listings =
            await GarageFavoritesStore.loadFavoriteListings(auth.userId);
        return (posts: posts, listings: listings);
      }(),
      builder: (context, snap) {
        final posts = snap.data?.posts ?? const <GaragePost>[];
        final listings = snap.data?.listings ?? const <ShopListing>[];
        final loading = snap.connectionState != ConnectionState.done;
        return RefreshIndicator(
          onRefresh: () async {
            setState(() {});
            await _load();
          },
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              12,
              16,
              TabCircleActionAnchor.listBottomClearanceWithNavBar(context),
            ),
            children: [
              _sectionHeader(
                title: 'Избранное',
                subtitle: 'Сохранённые истории и объявления',
                icon: Icons.star_rounded,
              ),
              if (loading)
                const Padding(
                  padding: EdgeInsets.only(top: 28),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (posts.isEmpty && listings.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 36),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(Icons.star_outline_rounded,
                            size: 72, color: cs.onSurface.withValues(alpha: 0.35)),
                        const SizedBox(height: 12),
                        Text(
                          'Пока пусто',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface.withValues(alpha: 0.88),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Отмечайте звёздочкой посты и товары — они появятся здесь.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: cs.onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                if (posts.isNotEmpty) ...[
                  Text(
                    'Истории',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface.withValues(alpha: 0.85),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ...posts.map(
                    (p) => Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _GaragePostCard(
                        post: p,
                        authorLabel: _feedAuthorLabel(p),
                        authorAvatarPath: null,
                        authorAvatarUrl: (p.authorAvatarUrl != null &&
                                p.authorAvatarUrl!.trim().isNotEmpty)
                            ? p.authorAvatarUrl
                            : null,
                        dateText: _formatDate(p.createdAt.toLocal()),
                        onLike: () => _toggleLike(p),
                        onFavorite: () async {
                          await _toggleFavorite(p);
                          if (mounted) setState(() {});
                        },
                        onComment: () => _openComments(p),
                        onShare: () => _sharePost(p),
                        onAuthorTap: p.userId == null
                            ? null
                            : () => _openFriendProfile(
                                  p.userId!,
                                  _feedAuthorLabel(p),
                                ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (listings.isNotEmpty) ...[
                  Text(
                    'Магазин',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface.withValues(alpha: 0.85),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ...listings.map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _ShopListingCard(
                        listing: item,
                        authorLabel: _shopAuthorLabel(item),
                        authorAvatarPath: null,
                        authorAvatarUrl: item.ownerAvatarUrl,
                        dateText: _formatDate(item.createdAt.toLocal()),
                        onLike: () async {
                          await _toggleShopLike(item);
                          if (mounted) setState(() {});
                        },
                        onFavorite: () async {
                          await _toggleShopFavorite(item);
                          if (mounted) setState(() {});
                        },
                        onComment: () => _openShopComments(item),
                        onShare: () => _shareListing(item),
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildShopTab(ThemeData theme) {
    final cs = theme.colorScheme;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          TabCircleActionAnchor.listBottomClearanceWithNavBar(context),
        ),
        children: [
          Text(
            'Объявления',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: cs.onSurface.withOpacity(0.9),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Ваши объявления. Чужие товары смотрите в ленте и в профиле пользователя.',
            style: TextStyle(fontSize: 13, color: cs.onSurface.withOpacity(0.58)),
          ),
          const SizedBox(height: 14),
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(top: 22),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_shopListings.isEmpty)
            _EmptyShop(onCreate: _addShopListing)
          else
            ..._shopListings.where((item) {
              if (_shopKindFilter != 'all' && item.kind != _shopKindFilter) {
                return false;
              }
              if (_shopCategoryFilter != 'all' &&
                  item.category != _shopCategoryFilter) {
                return false;
              }
              return true;
            }).map(
              (item) {
                final mine = _isMyShopListing(item);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: _ShopListingCard(
                    listing: item,
                    authorLabel: _shopAuthorLabel(item),
                    authorAvatarPath: mine ? _profile.avatarPhotoPath : null,
                    authorAvatarUrl: item.ownerAvatarUrl ??
                        (mine ? _profile.avatarUrl : null),
                    dateText: _formatDate(item.createdAt.toLocal()),
                    onLike: () => _toggleShopLike(item),
                    onFavorite: () => _toggleShopFavorite(item),
                    onComment: () => _openShopComments(item),
                    onShare: () => _shareListing(item),
                    onMore: () => _openShopMenu(item),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _EmptyShop extends StatelessWidget {
  final VoidCallback onCreate;

  const _EmptyShop({required this.onCreate});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 36),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.storefront_outlined, size: 76, color: cs.onSurface.withOpacity(0.35)),
            const SizedBox(height: 12),
            Text(
              'Пока нет объявлений',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: cs.onSurface.withOpacity(0.88)),
            ),
            const SizedBox(height: 6),
            Text(
              'Добавьте запчасть, запрос на покупку или услугу.',
              textAlign: TextAlign.center,
              style: TextStyle(color: cs.onSurface.withOpacity(0.65)),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add),
              label: const Text('Добавить объявление'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShopListingCard extends StatefulWidget {
  final ShopListing listing;
  final String authorLabel;
  final String? authorAvatarPath;
  final String? authorAvatarUrl;
  final String dateText;
  final VoidCallback onLike;
  final VoidCallback onFavorite;
  final VoidCallback onComment;
  final VoidCallback onShare;
  final VoidCallback? onMore;

  const _ShopListingCard({
    required this.listing,
    required this.authorLabel,
    this.authorAvatarPath,
    this.authorAvatarUrl,
    required this.dateText,
    required this.onLike,
    required this.onFavorite,
    required this.onComment,
    required this.onShare,
    this.onMore,
  });

  @override
  State<_ShopListingCard> createState() => _ShopListingCardState();
}

class _ShopListingCardState extends State<_ShopListingCard> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final item = widget.listing;
    final images = item.imagePaths.take(3).toList();
    final count = images.length;
    final avPath = widget.authorAvatarPath;
    final avUrl = widget.authorAvatarUrl;

    final Widget headerAvatar;
    if (avUrl != null && avUrl.isNotEmpty) {
      headerAvatar = Image.network(
        avUrl,
        fit: BoxFit.cover,
        width: 34,
        height: 34,
        errorBuilder: (_, __, ___) =>
            Icon(Icons.person_rounded, color: cs.primary, size: 18),
      );
    } else if (avPath != null && avPath.isNotEmpty) {
      headerAvatar = Image.file(
        File(avPath),
        fit: BoxFit.cover,
        width: 34,
        height: 34,
        errorBuilder: (_, __, ___) =>
            Icon(Icons.person_rounded, color: cs.primary, size: 18),
      );
    } else {
      headerAvatar = Icon(Icons.person_rounded, color: cs.primary, size: 18);
    }

    final priceText = item.priceLabel.trim().isEmpty ? 'Цена не указана' : item.priceLabel.trim();

    return Card(
      elevation: 2,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: cs.primaryContainer.withOpacity(0.65),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${ShopListing.kindTitleRu(item.kind)} · ${ShopListing.categoryTitleRu(item.category)}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: cs.onPrimaryContainer,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  priceText,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: cs.primary,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: cs.primary.withOpacity(0.10),
                    border: Border.all(color: Colors.black.withOpacity(0.05)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  alignment: Alignment.center,
                  child: headerAvatar,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.authorLabel,
                        style: TextStyle(fontWeight: FontWeight.w800, color: cs.onSurface.withOpacity(0.92)),
                      ),
                      Text(
                        widget.dateText,
                        style: TextStyle(fontSize: 12, color: cs.onSurface.withOpacity(0.55)),
                      ),
                    ],
                  ),
                ),
                if (widget.onMore != null)
                  IconButton(
                    onPressed: widget.onMore,
                    icon: const Icon(Icons.more_horiz),
                    tooltip: 'Меню',
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Text(
              item.title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: cs.onSurface.withOpacity(0.94),
              ),
            ),
          ),
          if (count > 0)
            AspectRatio(
              aspectRatio: 4 / 3,
              child: Stack(
                children: [
                  PageView.builder(
                    itemCount: count,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemBuilder: (context, i) {
                      return _GarageImage(
                        pathOrUrl: images[i],
                        colorScheme: cs,
                      );
                    },
                  ),
                  if (count > 1)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 10,
                      child: _Dots(count: count, index: _page),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 10, 0),
            child: Row(
              children: [
                IconButton(
                  onPressed: widget.onLike,
                  icon: Icon(item.isLiked ? Icons.favorite : Icons.favorite_border),
                  color: item.isLiked ? cs.error : cs.onSurface.withOpacity(0.85),
                  tooltip: 'Нравится',
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text(
                    '${item.likeCount}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface.withOpacity(0.88),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: widget.onFavorite,
                  icon: Icon(item.isFavorite ? Icons.star_rounded : Icons.star_outline_rounded),
                  color: item.isFavorite ? const Color(0xFFF9A825) : cs.onSurface.withOpacity(0.85),
                  tooltip: 'В избранное',
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    '${item.favoriteCount}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface.withOpacity(0.88),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: widget.onComment,
                  icon: const Icon(Icons.chat_bubble_outline),
                  tooltip: 'Вопросы',
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    '${item.commentCount}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface.withOpacity(0.88),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: widget.onShare,
                  icon: const Icon(Icons.share_outlined),
                  tooltip: 'Поделиться',
                ),
              ],
            ),
          ),
          if (item.description.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
              child: _ExpandablePostText(
                key: ValueKey('shop_${item.id}_${item.description}'),
                text: item.description.trim(),
                style: TextStyle(color: cs.onSurface.withOpacity(0.9), height: 1.25, fontSize: 15),
              ),
            )
          else
            const SizedBox(height: 12),
        ],
      ),
    );
  }
}

class _GarageProfileStrip extends StatelessWidget {
  final UserAccountProfile profile;
  final VoidCallback onTap;
  final bool compact;

  const _GarageProfileStrip({
    required this.profile,
    required this.onTap,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final photoPath = profile.avatarPhotoPath;
    final title = profile.mapLabel();
    final avatarSize = compact ? 36.0 : 48.0;

    final Widget avatarChild;
    if (photoPath != null && photoPath.isNotEmpty) {
      avatarChild = Image.file(
        File(photoPath),
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) =>
            Icon(Icons.person_rounded, color: cs.primary, size: compact ? 20 : 28),
      );
    } else {
      avatarChild = Icon(Icons.person_rounded, color: cs.primary, size: compact ? 20 : 28);
    }

    return Material(
      color: cs.surfaceContainerHighest.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(compact ? 12 : 14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: compact ? 6 : 10,
          ),
          child: Row(
            children: [
              Container(
                width: avatarSize,
                height: avatarSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: cs.surface,
                  border: Border.all(color: Colors.black.withValues(alpha: 0.08)),
                ),
                clipBehavior: Clip.antiAlias,
                child: avatarChild,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 15 : 17,
                        fontWeight: FontWeight.w800,
                        color: cs.onSurface.withValues(alpha: 0.92),
                      ),
                    ),
                    if (!compact) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Нажмите, чтобы изменить профиль',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurface.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: cs.onSurface.withValues(alpha: 0.35)),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyGarage extends StatelessWidget {
  final VoidCallback onCreate;
  final String title;
  final String subtitle;
  final String buttonLabel;

  const _EmptyGarage({
    required this.onCreate,
    this.title = 'Пока нет постов',
    this.subtitle = 'Добавьте первую историю: фото машины, описание, эмоции.',
    this.buttonLabel = 'Добавить историю',
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 36),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.garage_outlined, size: 76, color: cs.onSurface.withOpacity(0.35)),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: cs.onSurface.withOpacity(0.88)),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(color: cs.onSurface.withOpacity(0.65)),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add),
              label: Text(buttonLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _FriendsRow extends StatelessWidget {
  final List<({String name, String? avatarUrl, int? userId, bool isOnline})> friends;
  final VoidCallback onOpenFriends;
  final void Function(int? userId, String name)? onTapFriend;
  final bool compact;

  const _FriendsRow({
    required this.friends,
    required this.onOpenFriends,
    this.onTapFriend,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'Друзья',
              style: TextStyle(
                fontSize: compact ? 14 : 16,
                fontWeight: FontWeight.w800,
                color: cs.onSurface.withOpacity(0.9),
              ),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: onOpenFriends,
              icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
              label: const Text('Контакты'),
              style: TextButton.styleFrom(
                foregroundColor: cs.primary,
                visualDensity: VisualDensity.compact,
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 4 : 8),
        if (friends.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: compact ? 2 : 8),
            child: Text(
              compact
                  ? 'Пока нет друзей — откройте контакты.'
                  : 'Пока нет друзей. Откройте контакты, чтобы найти знакомых в Car Soul.',
              style: TextStyle(fontSize: 12, color: cs.onSurface.withOpacity(0.58)),
            ),
          )
        else
          // Avatar 46 + gap 6 + name line ≈ 68; keep room so names aren't clipped
          // into the spacing before «Лента».
          SizedBox(
            height: compact ? 72 : 84,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: friends.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, i) {
                final f = friends[i];
                return GestureDetector(
                  onTap: () => onTapFriend?.call(f.userId, f.name),
                  child: _FriendBubble(
                    name: f.name,
                    avatarUrl: f.avatarUrl,
                    isOnline: f.isOnline,
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _FriendBubble extends StatelessWidget {
  final String name;
  final String? avatarUrl;
  final bool isOnline;

  const _FriendBubble({
    required this.name,
    this.avatarUrl,
    this.isOnline = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = cs.surface;
    final border = Colors.black.withOpacity(0.07);
    final Widget avatar;
    if (avatarUrl != null && avatarUrl!.isNotEmpty) {
      avatar = Image.network(
        avatarUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Text(
          name.isNotEmpty ? name.characters.first : '?',
          style: TextStyle(fontWeight: FontWeight.w800, color: cs.primary),
        ),
      );
    } else {
      avatar = Text(
        name.isNotEmpty ? name.characters.first : '?',
        style: TextStyle(fontWeight: FontWeight.w800, color: cs.primary),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: bg,
                border: Border.all(color: border),
                boxShadow: [
                  BoxShadow(color: Colors.black.withOpacity(0.06), blurRadius: 6, offset: const Offset(0, 2)),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              alignment: Alignment.center,
              child: avatar,
            ),
            if (isOnline)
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
        const SizedBox(height: 6),
        SizedBox(
          width: 52,
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: cs.onSurface.withOpacity(0.75), fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

class _GaragePostCard extends StatefulWidget {
  final GaragePost post;
  final String authorLabel;
  final String? authorAvatarPath;
  final String? authorAvatarUrl;
  final String dateText;
  final VoidCallback onLike;
  final VoidCallback onFavorite;
  final VoidCallback onComment;
  final VoidCallback onShare;
  final VoidCallback? onMore;
  final VoidCallback? onAuthorTap;
  final double imageAspectRatio;
  final bool compact;

  const _GaragePostCard({
    required this.post,
    required this.authorLabel,
    this.authorAvatarPath,
    this.authorAvatarUrl,
    required this.dateText,
    required this.onLike,
    required this.onFavorite,
    required this.onComment,
    required this.onShare,
    this.onMore,
    this.onAuthorTap,
    this.imageAspectRatio = 4 / 3,
    this.compact = false,
  });

  @override
  State<_GaragePostCard> createState() => _GaragePostCardState();
}

class _GaragePostCardState extends State<_GaragePostCard> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final images = widget.post.imagePaths.take(5).toList();
    final count = images.length;
    final avPath = widget.authorAvatarPath;
    final avUrl = widget.authorAvatarUrl;

    final Widget headerAvatar;
    if (avUrl != null && avUrl.isNotEmpty) {
      headerAvatar = Image.network(
        avUrl,
        fit: BoxFit.cover,
        width: 34,
        height: 34,
        errorBuilder: (_, __, ___) =>
            Icon(Icons.person_rounded, color: cs.primary, size: 18),
      );
    } else if (avPath != null && avPath.isNotEmpty) {
      headerAvatar = Image.file(
        File(avPath),
        fit: BoxFit.cover,
        width: 34,
        height: 34,
        errorBuilder: (_, __, ___) =>
            Icon(Icons.person_rounded, color: cs.primary, size: 18),
      );
    } else {
      headerAvatar = Icon(Icons.person_rounded, color: cs.primary, size: 18);
    }

    return Card(
      elevation: 2,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // header
          Padding(
            padding: EdgeInsets.fromLTRB(12, widget.compact ? 8 : 12, 4, widget.compact ? 6 : 10),
            child: Row(
              children: [
                Expanded(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: widget.onAuthorTap,
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 0, 8, 0),
                        child: Row(
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: cs.primary.withOpacity(0.10),
                                border: Border.all(color: Colors.black.withOpacity(0.05)),
                              ),
                              clipBehavior: Clip.antiAlias,
                              alignment: Alignment.center,
                              child: headerAvatar,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.authorLabel,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: cs.onSurface.withOpacity(0.92),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    widget.dateText,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurface.withOpacity(0.55),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (widget.onMore != null)
                  IconButton(
                    onPressed: widget.onMore,
                    icon: const Icon(Icons.more_horiz),
                    tooltip: 'Меню',
                  ),
              ],
            ),
          ),

          // photos
          if (count > 0)
            AspectRatio(
              aspectRatio: widget.imageAspectRatio,
              child: Stack(
                children: [
                  PageView.builder(
                    itemCount: count,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemBuilder: (context, i) {
                      return _GarageImage(
                        pathOrUrl: images[i],
                        colorScheme: cs,
                      );
                    },
                  ),
                  if (count > 1)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 10,
                      child: _Dots(count: count, index: _page),
                    ),
                ],
              ),
            ),

          // actions
          Padding(
            padding: EdgeInsets.fromLTRB(4, widget.compact ? 2 : 8, 10, 0),
            child: Row(
              children: [
                IconButton(
                  onPressed: widget.onLike,
                  icon: Icon(widget.post.isLiked ? Icons.favorite : Icons.favorite_border),
                  color: widget.post.isLiked ? cs.error : cs.onSurface.withOpacity(0.85),
                  tooltip: 'Нравится',
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Text(
                    '${widget.post.likeCount}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface.withOpacity(0.88),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: widget.onFavorite,
                  icon: Icon(
                    widget.post.isFavorite
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                  ),
                  color: widget.post.isFavorite
                      ? const Color(0xFFF9A825)
                      : cs.onSurface.withOpacity(0.85),
                  tooltip: 'В избранное',
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    '${widget.post.favoriteCount}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface.withOpacity(0.88),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: widget.onComment,
                  icon: const Icon(Icons.chat_bubble_outline),
                  tooltip: 'Комментарии',
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    '${widget.post.commentCount}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface.withOpacity(0.88),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: widget.onShare,
                  icon: const Icon(Icons.share_outlined),
                  tooltip: 'Поделиться',
                ),
              ],
            ),
          ),

          if (widget.post.routeAttachment != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: cs.primary.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      Icon(Icons.route, color: cs.primary, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.post.routeAttachment!.title,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              '${widget.post.routeAttachment!.distanceKm.toStringAsFixed(1)} км · '
                              '${widget.post.routeAttachment!.pointsCount} точек',
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurface.withOpacity(0.6),
                              ),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          final auth = Provider.of<AuthProvider>(context, listen: false);
                          final saved = await GarageRouteService.saveRouteFromGaragePost(
                            attachment: widget.post.routeAttachment!,
                            authorNote: 'Из «Мой гараж» · ${widget.authorLabel}',
                            userId: auth.userId,
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                saved != null
                                    ? 'Маршрут сохранён локально'
                                    : 'Не удалось загрузить GPX',
                              ),
                            ),
                          );
                        },
                        child: const Text('Скачать'),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // description (в ленте тоже «ещё» / «Скрыть», не только в историях)
          if (widget.post.description.trim().isNotEmpty)
            Padding(
              padding: EdgeInsets.fromLTRB(14, widget.compact ? 0 : 4, 14, widget.compact ? 8 : 14),
              child: _ExpandablePostText(
                key: ValueKey('${widget.post.id}_${widget.post.description}'),
                text: widget.post.description.trim(),
                style: TextStyle(
                  color: cs.onSurface.withOpacity(0.9),
                  height: widget.compact ? 1.2 : 1.25,
                  fontSize: widget.compact ? 14 : 15,
                ),
              ),
            )
          else
            SizedBox(height: widget.compact ? 6 : 12),
        ],
      ),
    );
  }
}

class _GarageImage extends StatelessWidget {
  final String pathOrUrl;
  final ColorScheme colorScheme;

  const _GarageImage({
    required this.pathOrUrl,
    required this.colorScheme,
  });

  bool get _isNetwork =>
      pathOrUrl.startsWith('http://') || pathOrUrl.startsWith('https://');

  @override
  Widget build(BuildContext context) {
    final broken = Container(
      color: colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(Icons.broken_image_outlined, color: colorScheme.onSurface.withOpacity(0.5)),
    );
    if (_isNetwork) {
      return Image.network(
        pathOrUrl,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => broken,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return Container(
            color: colorScheme.surfaceContainerHighest,
            alignment: Alignment.center,
            child: const CircularProgressIndicator(strokeWidth: 2),
          );
        },
      );
    }
    return Image.file(
      File(pathOrUrl),
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => broken,
    );
  }
}

class _ExpandablePostText extends StatefulWidget {
  final String text;
  final TextStyle style;

  const _ExpandablePostText({
    super.key,
    required this.text,
    required this.style,
  });

  @override
  State<_ExpandablePostText> createState() => _ExpandablePostTextState();
}

class _ExpandablePostTextState extends State<_ExpandablePostText> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dir = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final tp = TextPainter(
          text: TextSpan(text: widget.text, style: widget.style),
          maxLines: 2,
          textDirection: dir,
        )..layout(maxWidth: constraints.maxWidth);
        final needsMore = tp.didExceedMaxLines;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.text,
              style: widget.style,
              maxLines: _expanded ? null : 2,
              overflow: _expanded ? TextOverflow.visible : TextOverflow.ellipsis,
            ),
            if (needsMore) ...[
              const SizedBox(height: 2),
              GestureDetector(
                onTap: () => setState(() => _expanded = !_expanded),
                child: Text(
                  _expanded ? 'Скрыть' : 'ещё',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: cs.primary,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _Dots extends StatelessWidget {
  final int count;
  final int index;

  const _Dots({required this.count, required this.index});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(count, (i) {
        final active = i == index;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: active ? 16 : 6,
          height: 6,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            color: active ? cs.primary : Colors.white.withOpacity(0.75),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(0.18), blurRadius: 4, offset: const Offset(0, 1)),
            ],
          ),
        );
      }),
    );
  }
}

