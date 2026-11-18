import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/garage_post.dart';
import '../models/shop_listing.dart';
import '../providers/auth_provider.dart';
import '../services/garage_favorites_store.dart';
import '../services/shop_local_store.dart';
import '../services/user_account_store.dart';
import '../widgets/tab_circle_action_button.dart';
import '../widgets/threaded_local_comments_sheet.dart';
import 'garage_chat_thread_screen.dart';

/// Страница пользователя в «Мой гараж».
class GarageUserProfileScreen extends StatefulWidget {
  final int userId;
  final String? initialName;

  const GarageUserProfileScreen({
    super.key,
    required this.userId,
    this.initialName,
  });

  @override
  State<GarageUserProfileScreen> createState() => _GarageUserProfileScreenState();
}

class _GarageUserProfileScreenState extends State<GarageUserProfileScreen> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _profile;
  List<ShopListing> _shopItems = [];
  bool _busy = false;
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      final data = await api.getSocialUserProfile(widget.userId);
      final rawShop = (data['shop_items'] as List?) ?? const [];
      final shopItems = <ShopListing>[];
      for (final e in rawShop.whereType<Map>()) {
        var item = ShopListing.fromApi(Map<String, dynamic>.from(e));
        item = await ShopLocalStore.mergeLocalEngagement(item);
        final viewerId =
            Provider.of<AuthProvider>(context, listen: false).userId;
        item = await GarageFavoritesStore.applyListingFavoriteState(
          viewerId,
          item,
        );
        shopItems.add(item);
      }
      if (!mounted) return;
      setState(() {
        _profile = data;
        _shopItems = shopItems;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Не удалось открыть профиль: ${e.toString().replaceFirst('Exception: ', '')}';
        _loading = false;
      });
    }
  }

  String get _status => (_profile?['friendship_status'] ?? 'none').toString();

  Future<void> _toggleShopLike(ShopListing item) async {
    final next = await ShopLocalStore.toggleLikeListing(item);
    if (!mounted) return;
    setState(() {
      _shopItems = _shopItems.map((e) => e.id == item.id ? next : e).toList();
    });
  }

  Future<void> _toggleShopFavorite(ShopListing item) async {
    final viewerId = Provider.of<AuthProvider>(context, listen: false).userId;
    final next = await ShopLocalStore.toggleFavoriteListing(item);
    await GarageFavoritesStore.setListingFavorite(
      viewerId,
      next,
      next.isFavorite,
    );
    if (!mounted) return;
    setState(() {
      _shopItems = _shopItems.map((e) => e.id == item.id ? next : e).toList();
    });
  }

  Future<void> _openShopComments(ShopListing item) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final prefs = await SharedPreferences.getInstance();
    final profile = await UserAccountStore.load(prefs, auth.email);
    final author = profile.displayName.trim().isNotEmpty
        ? profile.displayName.trim()
        : (auth.userFullName?.trim().isNotEmpty == true
            ? auth.userFullName!.trim()
            : 'Пользователь');
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => ThreadedLocalCommentsSheet(
        title: 'Вопросы и комментарии',
        inputHint: 'Ваш вопрос…',
        emptyMessage: 'Пока нет вопросов.\nНапишите первый.',
        authorName: author,
        loadComments: () => ShopLocalStore.loadComments(item.id),
        onAddComment: (text, parentId) => ShopLocalStore.addComment(
          item.id,
          text,
          parentId: parentId,
          authorName: author,
        ),
        onChanged: () async {
          final next = await ShopLocalStore.mergeLocalEngagement(item);
          if (!mounted) return;
          setState(() {
            _shopItems =
                _shopItems.map((e) => e.id == item.id ? next : e).toList();
          });
        },
      ),
    );
  }

  Future<void> _sendRequest() async {
    setState(() => _busy = true);
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      final res = await api.addSocialFriend(widget.userId);
      final st = (res['status'] ?? '').toString();
      _snack(st == 'accepted' ? 'Вы теперь друзья' : 'Заявка отправлена — пользователь получит сообщение в чат');
      await _load();
    } catch (e) {
      _snack('Не удалось отправить заявку');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _accept() async {
    setState(() => _busy = true);
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      await api.acceptSocialFriend(widget.userId);
      _snack('Заявка принята');
      await _load();
    } catch (e) {
      _snack('Не удалось принять заявку');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _reject() async {
    setState(() => _busy = true);
    try {
      final api = Provider.of<AuthProvider>(context, listen: false).apiService;
      await api.rejectSocialFriend(widget.userId);
      _snack('Заявка отклонена');
      await _load();
    } catch (e) {
      _snack('Не удалось отклонить');
    }
    if (mounted) setState(() => _busy = false);
  }

  void _openChat(
    String name,
    bool online, {
    String? avatarUrl,
    String? initialDraft,
    bool showMarketplaceDisclaimer = false,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GarageChatThreadScreen(
          peerUserId: widget.userId,
          peerName: name,
          peerAvatarUrl: avatarUrl,
          peerOnline: online,
          initialDraft: initialDraft,
          showMarketplaceDisclaimer: showMarketplaceDisclaimer,
        ),
      ),
    );
  }

  Future<void> _openWebsite(String raw) async {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return;
    final uri = Uri.tryParse(trimmed.contains('://') ? trimmed : 'https://$trimmed');
    if (uri == null) return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) _snack('Не удалось открыть ссылку');
  }

  void _showAvatarFullscreen(String? avatarUrl, String name) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.92),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(20),
        child: Stack(
          alignment: Alignment.center,
          children: [
            InteractiveViewer(
              minScale: 0.5,
              maxScale: 4,
              child: avatarUrl != null && avatarUrl.isNotEmpty
                  ? Image.network(avatarUrl, fit: BoxFit.contain)
                  : CircleAvatar(
                      radius: 72,
                      child: Text(
                        name.isNotEmpty ? name[0].toUpperCase() : '?',
                        style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w700),
                      ),
                    ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: IconButton(
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close, color: Colors.white, size: 28),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget? _friendAction(ColorScheme cs, String name) {
    if (_busy) {
      return const SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    switch (_status) {
      case 'self':
        return null;
      case 'blocked':
        return Text(
          'Пользователь заблокирован',
          style: TextStyle(fontSize: 13, color: cs.onSurface.withValues(alpha: 0.55)),
        );
      case 'friends':
        return null;
      case 'pending_out':
        return Text(
          'Заявка отправлена',
          style: TextStyle(fontSize: 13, color: cs.primary, fontWeight: FontWeight.w600),
        );
      case 'pending_in':
        return Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            FilledButton(
              onPressed: _accept,
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
              child: const Text('Принять'),
            ),
            OutlinedButton(
              onPressed: _reject,
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
              child: const Text('Отклонить'),
            ),
          ],
        );
      default:
        return FilledButton.tonal(
          onPressed: _sendRequest,
          style: FilledButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          ),
          child: const Text('Добавить в друзья'),
        );
    }
  }

  Widget _profileHeader({
    required ColorScheme cs,
    required Map<String, dynamic>? p,
    required String name,
    required String username,
    required String bio,
    required String website,
    required bool online,
  }) {
    final avatarUrl = p?['avatar']?.toString();
    final hasAvatar = avatarUrl != null && avatarUrl.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () => _showAvatarFullscreen(hasAvatar ? avatarUrl : null, name),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              CircleAvatar(
                radius: 40,
                backgroundImage: hasAvatar ? NetworkImage(avatarUrl) : null,
                child: !hasAvatar
                    ? Text(
                        name.isNotEmpty ? name[0].toUpperCase() : '?',
                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
                      )
                    : null,
              ),
              if (online)
                Positioned(
                  right: 2,
                  bottom: 2,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2E7D32),
                      shape: BoxShape.circle,
                      border: Border.all(color: cs.surface, width: 2),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          name,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, height: 1.2),
        ),
        if (username.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            '@$username',
            style: TextStyle(fontSize: 13, color: cs.onSurface.withValues(alpha: 0.55)),
          ),
        ],
        const SizedBox(height: 4),
        Text(
          online ? 'в сети' : 'не в сети',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: online ? const Color(0xFF2E7D32) : cs.onSurface.withValues(alpha: 0.45),
          ),
        ),
        if (p?['profile_private'] == true) ...[
          const SizedBox(height: 4),
          Text('Закрытый аккаунт', style: TextStyle(fontSize: 12, color: cs.primary)),
        ],
        if (bio.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            bio,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.35,
              color: cs.onSurface.withValues(alpha: 0.88),
            ),
          ),
        ],
        if (website.isNotEmpty) ...[
          const SizedBox(height: 6),
          InkWell(
            onTap: () => _openWebsite(website),
            borderRadius: BorderRadius.circular(4),
            child: Text(
              website,
              style: TextStyle(
                fontSize: 13,
                color: cs.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        if (_status != 'self') ...[
          const SizedBox(height: 12),
          Builder(
            builder: (ctx) {
              final action = _friendAction(cs, name);
              if (action == null) return const SizedBox.shrink();
              return action;
            },
          ),
        ],
      ],
    );
  }

  String _formatDate(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final y = dt.year.toString();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$d.$m.$y $hh:$mm';
  }

  Widget _tabButton(ColorScheme cs, int index, String title, IconData icon) {
    final selected = _tabIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _tabIndex = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? cs.primary : cs.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? cs.onPrimary : cs.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: selected ? cs.onPrimary : cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStoriesTab(
    ColorScheme cs,
    String emptyMsg,
    String name,
    String? avatarUrl,
    List<GaragePost> posts,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Истории',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cs.onSurface),
        ),
        const SizedBox(height: 4),
        Text(
          'Полные публикации пользователя',
          style: TextStyle(fontSize: 13, color: cs.onSurface.withOpacity(0.55)),
        ),
        const SizedBox(height: 12),
        if (posts.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text(
              emptyMsg.isNotEmpty ? emptyMsg : 'Пока нет публикаций в «Мой гараж».',
              textAlign: TextAlign.center,
              style: TextStyle(color: cs.onSurface.withOpacity(0.55)),
            ),
          )
        else
          ...posts.map(
            (post) => Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _ProfilePostCard(
                post: post,
                authorLabel: name,
                authorAvatarUrl: avatarUrl,
                dateText: _formatDate(post.createdAt.toLocal()),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildShopTab(
    ColorScheme cs,
    bool isSelf, {
    required bool canMessage,
    required String peerName,
    required bool online,
    String? peerAvatarUrl,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Магазин',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: cs.onSurface),
        ),
        const SizedBox(height: 4),
        Text(
          'Объявления пользователя: продажа, поиск и услуги',
          style: TextStyle(fontSize: 13, color: cs.onSurface.withOpacity(0.55)),
        ),
        const SizedBox(height: 12),
        if (_shopItems.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Center(
              child: Column(
                children: [
                  Icon(Icons.storefront_outlined, size: 44, color: cs.onSurface.withOpacity(0.35)),
                  const SizedBox(height: 10),
                  Text(
                    isSelf
                        ? 'У вас пока нет объявлений в магазине.'
                        : 'У пользователя пока нет объявлений в магазине.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: cs.onSurface.withOpacity(0.6)),
                  ),
                ],
              ),
            ),
          )
        else
          ..._shopItems.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _ProfileShopCard(
                listing: item,
                dateText: _formatDate(item.createdAt.toLocal()),
                onLike: () => _toggleShopLike(item),
                onFavorite: () => _toggleShopFavorite(item),
                onComment: () => _openShopComments(item),
                onReplyToListing: !isSelf && canMessage
                    ? () => _openChat(
                          peerName,
                          online,
                          avatarUrl: peerAvatarUrl,
                          initialDraft:
                              'Здравствуйте! Пишу по объявлению "${item.title}".',
                          showMarketplaceDisclaimer: true,
                        )
                    : null,
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final p = _profile;
    final name = (p?['full_name'] ?? widget.initialName ?? 'Пользователь').toString();
    final username = (p?['username'] ?? '').toString().trim();
    final bio = (p?['bio'] ?? '').toString().trim();
    final website = (p?['website'] ?? '').toString().trim();
    final canView = p?['can_view'] != false;
    final lockedMsg = (p?['message'] ?? '').toString();
    final emptyMsg = (p?['posts_empty_message'] ?? '').toString();
    final online = p?['is_online'] == true;
    final postsRaw = (p?['posts'] as List?) ?? const [];
    final posts = postsRaw
        .whereType<Map>()
        .map((e) => GaragePost.fromApi(Map<String, dynamic>.from(e)))
        .toList();
    final canMessage = _status != 'self' && canView && _status != 'blocked';
    final isSelf = auth.userId == widget.userId;
    final appBarTitle = username.isNotEmpty ? '@$username' : name;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          appBarTitle,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(onPressed: _load, child: const Text('Повторить')),
                      ],
                    ),
                  ),
                )
              : Stack(
                  children: [
                    RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        padding: EdgeInsets.fromLTRB(
                          20,
                          8,
                          20,
                          TabCircleActionAnchor.listBottomClearance(context) + 16,
                        ),
                        children: [
                          _profileHeader(
                            cs: cs,
                            p: p,
                            name: name,
                            username: username,
                            bio: bio,
                            website: website,
                            online: online,
                          ),
                          const SizedBox(height: 20),
                          if (!canView) ...[
                            const SizedBox(height: 12),
                            Icon(Icons.lock_outline, size: 44, color: cs.onSurface.withValues(alpha: 0.35)),
                            const SizedBox(height: 12),
                            Text(
                              lockedMsg.isNotEmpty
                                  ? lockedMsg
                                  : 'Это закрытый аккаунт. Добавьте пользователя в друзья, чтобы увидеть профиль.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: cs.onSurface.withValues(alpha: 0.7), height: 1.35),
                            ),
                          ] else ...[
                            Row(
                              children: [
                                _tabButton(cs, 0, 'Истории', Icons.auto_stories_outlined),
                                const SizedBox(width: 10),
                                _tabButton(cs, 1, 'Магазин', Icons.storefront_outlined),
                              ],
                            ),
                            const SizedBox(height: 16),
                            if (_tabIndex == 0)
                              _buildStoriesTab(cs, emptyMsg, name, p?['avatar']?.toString(), posts)
                            else
                              _buildShopTab(
                                cs,
                                isSelf,
                                canMessage: canMessage,
                                peerName: name,
                                online: online,
                                peerAvatarUrl: p?['avatar']?.toString(),
                              ),
                          ],
                        ],
                      ),
                    ),
                    if (canMessage)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: SafeArea(
                          top: false,
                          child: TabCircleActionAnchor(
                            child: TabCircleActionButton(
                              icon: Icons.chat_bubble_outline,
                              label: 'Написать',
                              onTap: () => _openChat(
                                name,
                                online,
                                avatarUrl: p?['avatar']?.toString(),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}

class _ProfilePostCard extends StatefulWidget {
  final GaragePost post;
  final String authorLabel;
  final String? authorAvatarUrl;
  final String dateText;

  const _ProfilePostCard({
    required this.post,
    required this.authorLabel,
    this.authorAvatarUrl,
    required this.dateText,
  });

  @override
  State<_ProfilePostCard> createState() => _ProfilePostCardState();
}

class _ProfilePostCardState extends State<_ProfilePostCard> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final images = widget.post.imagePaths.take(5).toList();
    final count = images.length;
    final av = widget.authorAvatarUrl;

    return Material(
      color: cs.surface,
      elevation: 0.5,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundImage: (av != null && av.isNotEmpty) ? NetworkImage(av) : null,
                  child: (av == null || av.isEmpty)
                      ? Text(widget.authorLabel.isNotEmpty ? widget.authorLabel[0].toUpperCase() : '?')
                      : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.authorLabel, style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text(widget.dateText, style: TextStyle(fontSize: 12, color: cs.onSurface.withOpacity(0.5))),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (count > 0)
            AspectRatio(
              aspectRatio: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PageView.builder(
                    itemCount: count,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemBuilder: (_, i) => Image.network(
                      images[i],
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => ColoredBox(
                        color: cs.surfaceContainerHighest,
                        child: const Icon(Icons.broken_image_outlined, size: 48),
                      ),
                    ),
                  ),
                  if (count > 1)
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.55),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${_page + 1}/$count',
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.post.description.trim().isNotEmpty)
                  Text(widget.post.description, style: const TextStyle(height: 1.35, fontSize: 15)),
                if (widget.post.description.trim().isNotEmpty) const SizedBox(height: 10),
                Text(
                  '${widget.post.likeCount} ❤  ·  ${widget.post.commentCount} комм.',
                  style: TextStyle(color: cs.onSurface.withOpacity(0.55), fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileShopCard extends StatefulWidget {
  final ShopListing listing;
  final String dateText;
  final VoidCallback onLike;
  final VoidCallback onFavorite;
  final VoidCallback onComment;
  final VoidCallback? onReplyToListing;

  const _ProfileShopCard({
    required this.listing,
    required this.dateText,
    required this.onLike,
    required this.onFavorite,
    required this.onComment,
    this.onReplyToListing,
  });

  @override
  State<_ProfileShopCard> createState() => _ProfileShopCardState();
}

class _ProfileShopCardState extends State<_ProfileShopCard> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final item = widget.listing;
    final images = item.imagePaths.take(5).toList();
    final priceText = item.priceLabel.trim().isEmpty ? 'Цена не указана' : item.priceLabel.trim();

    return Material(
      color: cs.surface,
      elevation: 0.5,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: cs.primaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    ShopListing.kindTitleRu(item.kind),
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
          if (images.isNotEmpty)
            AspectRatio(
              aspectRatio: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  PageView.builder(
                    itemCount: images.length,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemBuilder: (_, i) {
                      final path = images[i];
                      final isNetwork = path.startsWith('http://') || path.startsWith('https://');
                      return isNetwork
                          ? Image.network(
                              path,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => ColoredBox(
                                color: cs.surfaceContainerHighest,
                                child: const Icon(Icons.broken_image_outlined, size: 48),
                              ),
                            )
                          : Image.file(
                              File(path),
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => ColoredBox(
                                color: cs.surfaceContainerHighest,
                                child: const Icon(Icons.broken_image_outlined, size: 48),
                              ),
                            );
                    },
                  ),
                  if (images.length > 1)
                    Positioned(
                      top: 10,
                      right: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.55),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${_page + 1}/${images.length}',
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(widget.dateText, style: TextStyle(fontSize: 12, color: cs.onSurface.withOpacity(0.5))),
                if (item.description.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(item.description, style: const TextStyle(height: 1.35, fontSize: 15)),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    IconButton(
                      onPressed: widget.onLike,
                      icon: Icon(
                        item.isLiked ? Icons.favorite : Icons.favorite_border,
                      ),
                      color: item.isLiked ? cs.error : cs.onSurface.withOpacity(0.85),
                      tooltip: 'Нравится',
                    ),
                    Text(
                      '${item.likeCount}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface.withOpacity(0.88),
                      ),
                    ),
                    IconButton(
                      onPressed: widget.onFavorite,
                      icon: Icon(
                        item.isFavorite
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                      ),
                      color: item.isFavorite
                          ? const Color(0xFFF9A825)
                          : cs.onSurface.withOpacity(0.85),
                      tooltip: 'В избранное',
                    ),
                    Text(
                      '${item.favoriteCount}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface.withOpacity(0.88),
                      ),
                    ),
                    IconButton(
                      onPressed: widget.onComment,
                      icon: const Icon(Icons.chat_bubble_outline),
                      tooltip: 'Комментарии',
                    ),
                    Text(
                      '${item.commentCount}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface.withOpacity(0.88),
                      ),
                    ),
                  ],
                ),
                if (widget.onReplyToListing != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: widget.onReplyToListing,
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: const Text('Ответить по объявлению'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
