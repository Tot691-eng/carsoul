part of 'map_screen.dart';

extension _MapScreenCommunity on _MapScreenState {
  String _emojiForCommunityCategory(String categoryId) {
    switch (categoryId) {
      case CommunityMapCategories.pothole:
        return '🕳';
      case CommunityMapCategories.dpsPost:
        return '👮';
      case CommunityMapCategories.mobileCamera:
        return '📷';
      case CommunityMapCategories.roadWork:
        return '🚧';
      case CommunityMapCategories.landmark:
        return '🏛';
      case CommunityMapCategories.accident:
        return '💥';
      case CommunityMapCategories.trafficJam:
        return '🚗';
      case CommunityMapCategories.hazard:
        return '⚠';
      case CommunityMapCategories.ice:
        return '❄';
      case CommunityMapCategories.flooding:
        return '💧';
      case CommunityMapCategories.animal:
        return '🦌';
      case CommunityMapCategories.cheapFuel:
        return '⛽';
      case CommunityMapCategories.parking:
        return '🅿';
      default:
        return '📍';
    }
  }

  void _ensureCommunityCategoriesInitialized() {
    if (_communityEnabledCategories.isEmpty) {
      _communityEnabledCategories = CommunityMapCategories.list
          .map((e) => e['id']!)
          .toSet();
    }
  }

  /// Пустой набор = все категории скрыты; полный набор = показать все.
  List<CommunityMapPoint> get _filteredCommunityPoints {
    if (_communityEnabledCategories.isEmpty) return const [];
    return _communityPoints
        .where((p) => _communityEnabledCategories.contains(p.category))
        .toList();
  }

  void _applyCommunityCategoryFilter(void Function() update) {
    _withPreservedYandexCamera(() {
      if (mounted) setState(update);
    });
  }

  void _scheduleCommunityReload() {
    if (!_communityLayerVisible) return;
    _communityReloadDebounce?.cancel();
    _communityReloadDebounce = Timer(const Duration(milliseconds: 600), () {
      unawaited(_loadCommunityPoints());
    });
  }

  Future<void> _toggleCommunityLayer() async {
    final next = !_communityLayerVisible;
    setState(() {
      _communityLayerVisible = next;
      if (!next) {
        _communityPoints = [];
      } else {
        // При повторном включении сбрасываем фильтр категорий — иначе метки не видны.
        _communityEnabledCategories = CommunityMapCategories.list
            .map((e) => e['id']!)
            .toSet();
      }
    });
    if (next) {
      _ensureCommunityCategoriesInitialized();
      await _loadCommunityPoints();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Общие метки: тап по иконке — подтвердить. Долгое нажатие на карту — добавить.',
            ),
            duration: Duration(seconds: 4),
          ),
        );
      }
    }
  }

  Future<void> _loadCommunityPoints() async {
    if (!_communityLayerVisible || !mounted) return;
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    if (api.token == 'demo_token' || api.token == 'test2_token') {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Общие метки доступны при входе на сервер'),
          ),
        );
      }
      return;
    }
    final center = _lastMapCenter ??
        _carLocationPoint ??
        const latlng.LatLng(_kMapDefaultLat, _kMapDefaultLon);
    setState(() => _communityLoading = true);
    try {
      final rows = await api.getCommunityMapPoints(
        lat: center.latitude,
        lon: center.longitude,
        radiusKm: 45,
      );
      final list = rows.map(CommunityMapPoint.fromJson).toList();
      if (!mounted) return;
      setState(() => _communityPoints = list);
      await _prepareCommunityYandexIcons();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Не удалось загрузить общие метки: ${ApiService.userMessage(e)}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _communityLoading = false);
    }
  }

  String _communityYandexCacheKey(CommunityMapPoint p, double dpr) =>
      'community_${p.id}_${p.trustLevel}_${dpr.toStringAsFixed(2)}';

  Future<void> _prepareCommunityYandexIcons() async {
    if (!mounted || !_communityLayerVisible) return;
    final dpr = _mapDevicePixelRatio();
    for (final p in _filteredCommunityPoints) {
      final icon = await _communitySquareYandexIcon(
        point: p,
        devicePixelRatio: dpr,
      );
      _mapkitIconCache[_communityYandexCacheKey(p, dpr)] = icon;
    }
  }

  Future<ym.BitmapDescriptor> _communitySquareYandexIcon({
    required CommunityMapPoint point,
    required double devicePixelRatio,
  }) async {
    final pr = devicePixelRatio.clamp(1.0, 4.0);
    final cacheKey = _communityYandexCacheKey(point, pr);
    final cached = _mapkitIconCache[cacheKey];
    if (cached != null) return cached;

    const L = 40.0;
    final sizePx = (L * pr).round();
    final borderColor =
        point.isRed ? const Color(0xFFD32F2F) : const Color(0xFFFFC107);
    final emoji = _emojiForCommunityCategory(point.category);

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..isAntiAlias = true;
    final cx = sizePx / 2.0;
    final cy = sizePx / 2.0;
    final r = sizePx * 0.38;
    paint.color = Colors.white;
    canvas.drawCircle(Offset(cx, cy), r, paint);
    paint.color = borderColor;
    paint.style = PaintingStyle.stroke;
    paint.strokeWidth = sizePx * 0.08;
    canvas.drawCircle(Offset(cx, cy), r, paint);

    final tp = TextPainter(
      text: TextSpan(text: emoji, style: TextStyle(fontSize: sizePx * 0.34)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(cx - tp.width / 2, cy - tp.height / 2));

    final picture = recorder.endRecording();
    final img = await picture.toImage(sizePx, sizePx);
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    final bytes = bd?.buffer.asUint8List() ?? Uint8List(0);
    final icon = ym.BitmapDescriptor.fromBytes(bytes);
    _mapkitIconCache[cacheKey] = icon;
    return icon;
  }

  Future<void> _showCommunityVoteDialog(CommunityMapPoint point) async {
    final trustHint = point.isRed
        ? 'Подтвердили несколько человек'
        : 'Подтвердил один человек';
    final choice = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          point.displayTitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        content: Text(
          'Объект всё ещё на этом месте?\n$trustHint',
          style: const TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Нет'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Да'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    try {
      final res = await api.voteCommunityMapPoint(
        pointId: point.id,
        exists: choice,
      );
      if (res['status'] == 'hidden') {
        setState(() {
          _communityPoints =
              _communityPoints.where((p) => p.id != point.id).toList();
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Метка снята по голосам пользователей'),
            ),
          );
        }
      } else {
        await _loadCommunityPoints();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Не удалось отправить голос: ${ApiService.userMessage(e)}',
            ),
            duration: const Duration(seconds: 6),
          ),
        );
      }
    }
  }

  Future<void> _showAddCommunityPointDialog({
    required double lat,
    required double lon,
  }) async {
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    if (api.token == 'demo_token' || api.token == 'test2_token') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Добавление меток — только с серверным входом'),
        ),
      );
      return;
    }

    var quotaUsed = 0;
    var quotaLimit = 100;
    try {
      final q = await api.getCommunityMapQuota();
      quotaUsed = (q['used'] as num?)?.toInt() ?? 0;
      quotaLimit = (q['limit'] as num?)?.toInt() ?? 100;
    } catch (_) {}
    if (!mounted) return;

    String selectedCategory = CommunityMapCategories.pothole;
    final customTitleCtrl = TextEditingController();
    final atLimit = quotaUsed >= quotaLimit;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Общая метка для всех'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Увидели на дороге — отметьте. Другие пользователи подтвердят.',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 8),
                Text(
                  'Ваши активные метки: $quotaUsed / $quotaLimit'
                  '${atLimit ? ' (лимит). Слот освободится, когда подтвердят, что объекта больше нет.' : ''}',
                  style: TextStyle(
                    fontSize: 12,
                    color: atLimit
                        ? Colors.orange.shade800
                        : HubTheme.mutedTextOf(context),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: selectedCategory,
                  decoration: const InputDecoration(labelText: 'Тип'),
                  items: CommunityMapCategories.list
                      .map(
                        (e) => DropdownMenuItem(
                          value: e['id'],
                          child: Row(
                            children: [
                              Icon(
                                CommunityMapCategories.iconFor(e['id']!),
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(e['label']!),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: atLimit
                      ? null
                      : (v) {
                          if (v != null) {
                            setLocal(() => selectedCategory = v);
                          }
                        },
                ),
                if (selectedCategory == CommunityMapCategories.custom) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: customTitleCtrl,
                    enabled: !atLimit,
                    decoration: const InputDecoration(
                      labelText: 'Название',
                      hintText: 'Например: Узкий проезд',
                    ),
                    maxLength: 60,
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: atLimit
                  ? null
                  : () async {
                      Navigator.pop(ctx);
                      try {
                        await api.createCommunityMapPoint(
                          category: selectedCategory,
                          latitude: lat,
                          longitude: lon,
                          title: selectedCategory ==
                                  CommunityMapCategories.custom
                              ? customTitleCtrl.text
                              : null,
                        );
                        if (!mounted) return;
                        if (!_communityLayerVisible) {
                          setState(() => _communityLayerVisible = true);
                          _ensureCommunityCategoriesInitialized();
                        }
                        await _loadCommunityPoints();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Метка добавлена (жёлтая — ждёт подтверждений)',
                              ),
                            ),
                          );
                        }
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Ошибка: ${ApiService.userMessage(e)}',
                              ),
                            ),
                          );
                        }
                      }
                    },
              child: const Text('Добавить'),
            ),
          ],
        ),
      ),
    ).whenComplete(customTitleCtrl.dispose);
  }

  Widget _buildCommunityMarkerChild(CommunityMapPoint p) {
    final border = p.isRed ? const Color(0xFFD32F2F) : const Color(0xFFFFC107);
    return GestureDetector(
      onTap: () => _showCommunityVoteDialog(p),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              border: Border.all(color: border, width: 3),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: Text(
              _emojiForCommunityCategory(p.category),
              style: const TextStyle(fontSize: 18),
            ),
          ),
          const SizedBox(height: 2),
          SizedBox(
            width: 72,
            child: Text(
              p.displayTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: border,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Marker> _buildCommunityFlutterMarkers() {
    if (!_communityLayerVisible) return const [];
    return _filteredCommunityPoints
        .map(
          (cp) => Marker(
            key: ValueKey('community_${cp.id}'),
            point: latlng.LatLng(cp.latitude, cp.longitude),
            width: 80,
            height: 56,
            alignment: Alignment.topCenter,
            child: _buildCommunityMarkerChild(cp),
          ),
        )
        .toList();
  }

  void _appendCommunityYandexObjects(List<ym.MapObject> objects) {
    if (!_communityLayerVisible) return;
    final dpr = _mapDevicePixelRatio();
    for (final cp in _filteredCommunityPoints) {
      final cIcon = _mapkitIconCache[_communityYandexCacheKey(cp, dpr)];
      final emoji = _emojiForCommunityCategory(cp.category);
      objects.add(
        ym.PlacemarkMapObject(
          mapId: ym.MapObjectId('community_${cp.id}'),
          point: ym.Point(latitude: cp.latitude, longitude: cp.longitude),
          opacity: 0.98,
          icon: cIcon != null
              ? ym.PlacemarkIcon.single(
                  ym.PlacemarkIconStyle(
                    image: cIcon!,
                    scale: 1.0,
                    anchor: const Offset(0.5, 0.5),
                  ),
                )
              : null,
          text: cIcon == null
              ? ym.PlacemarkText(
                  text: emoji,
                  style: ym.PlacemarkTextStyle(size: 14),
                )
              : null,
          onTap: (_, __) => _showCommunityVoteDialog(cp),
        ),
      );
    }
  }

  void _onMapLongPressAt(double lat, double lon) {
    // Уже выбрано «откуда» — следующее долгое нажатие задаёт «куда».
    final pendingFrom = _routeFromPending;
    if (pendingFrom != null) {
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: const Text('Сюда — конец маршрута'),
                subtitle: const Text('От выбранной точки на карте'),
                onTap: () {
                  Navigator.pop(ctx);
                  unawaited(
                    _startBackendRouteTo(
                      lat: lat,
                      lon: lon,
                      label: 'Точка на карте',
                      originOverride: pendingFrom,
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.close_rounded),
                title: const Text('Отменить «маршрут отсюда»'),
                onTap: () {
                  Navigator.pop(ctx);
                  _cancelRouteFromPending();
                },
              ),
            ],
          ),
        ),
      );
      return;
    }

    // Пока идёт навигация / выбор варианта маршрута — не всплывать «построить маршрут».
    final nav = _navTask;
    if (nav != null &&
        (nav.phase == NavigationTaskPhase.building ||
            nav.phase == NavigationTaskPhase.ready ||
            nav.routes.isNotEmpty)) {
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: const Text('Маршрут до'),
              subtitle: const Text('От телефона к этой точке'),
              onTap: () {
                Navigator.pop(ctx);
                unawaited(
                  _startBackendRouteTo(
                    lat: lat,
                    lon: lon,
                    label: 'Точка на карте',
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.trip_origin_rounded),
              title: const Text('Построить маршрут отсюда'),
              subtitle: const Text('Потом укажите куда — карта или строка поиска'),
              onTap: () {
                Navigator.pop(ctx);
                _beginRouteFromHere(lat, lon);
              },
            ),
            ListTile(
              leading: const Icon(Icons.bookmark_add_outlined),
              title: const Text('Личная точка'),
              subtitle: const Text('Только для вас'),
              onTap: () {
                Navigator.pop(ctx);
                _showAddPlaceDialog(lat: lat, lon: lon);
              },
            ),
            if (_communityLayerVisible)
              ListTile(
                leading: const Icon(Icons.groups),
                title: const Text('Общественная точка'),
                subtitle: const Text('Для всех пользователей'),
                onTap: () {
                  Navigator.pop(ctx);
                  _showAddCommunityPointDialog(lat: lat, lon: lon);
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCommunityCategoryFilterRail() {
    final cs = Theme.of(context).colorScheme;
    final allIds =
        CommunityMapCategories.list.map((e) => e['id']!).toList();
    final allOn = _communityEnabledCategories.length >= allIds.length;

    return Material(
      elevation: 3,
      color: cs.surface.withValues(alpha: 0.94),
      borderRadius: const BorderRadius.only(
        topRight: Radius.circular(12),
        bottomRight: Radius.circular(12),
      ),
      child: SizedBox(
        width: 46,
        child: Column(
          children: [
            Tooltip(
              message: allOn ? 'Скрыть все' : 'Показать все',
              child: InkWell(
                onTap: () {
                  _applyCommunityCategoryFilter(() {
                    if (allOn) {
                      _communityEnabledCategories = {};
                    } else {
                      _communityEnabledCategories = allIds.toSet();
                    }
                  });
                  unawaited(_prepareCommunityYandexIcons());
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Icon(
                    allOn ? Icons.layers_clear : Icons.layers,
                    size: 20,
                    color: cs.primary,
                  ),
                ),
              ),
            ),
            Container(
              height: 1,
              color: cs.outlineVariant.withValues(alpha: 0.5),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: CommunityMapCategories.list.length,
                itemBuilder: (context, index) {
                  final e = CommunityMapCategories.list[index];
                  final id = e['id']!;
                  final on = _communityEnabledCategories.contains(id);
                  return Tooltip(
                    message: e['label']!,
                    preferBelow: false,
                    child: InkWell(
                      onTap: () {
                        _applyCommunityCategoryFilter(() {
                          final next =
                              Set<String>.from(_communityEnabledCategories);
                          if (on) {
                            next.remove(id);
                          } else {
                            next.add(id);
                          }
                          _communityEnabledCategories = next;
                        });
                        unawaited(_prepareCommunityYandexIcons());
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Center(
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: on
                                  ? cs.primary.withValues(alpha: 0.12)
                                  : Colors.transparent,
                              border: Border.all(
                                color: on
                                    ? cs.primary
                                    : cs.outline.withValues(alpha: 0.35),
                                width: on ? 2 : 1,
                              ),
                            ),
                            child: Icon(
                              CommunityMapCategories.iconFor(id),
                              size: 17,
                              color: on ? cs.primary : cs.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
