part of 'map_screen.dart';

extension _MapScreenSos on _MapScreenState {
  Future<void> _initSosLayer() async {
    // Один сетевой poll при открытии карты; периодический — только MainScreen (90 с),
    // чтобы не дублировать wakeups / нагрев (P-BG-03).
    _sosPollTimer?.cancel();
    _sosPollTimer = null;
    if (!widget.active) return;
    unawaited(_refreshActiveSos(focusPending: true));
  }

  Future<void> _refreshActiveSos({bool focusPending = false}) async {
    if (!mounted) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final api = auth.apiService;
    if (api.token == null ||
        api.token == 'demo_token' ||
        api.token == 'test2_token') {
      return;
    }
    try {
      final myId = auth.userId ?? 0;
      final items = await SosClient.pollFriendSosAlerts(
        api: api,
        myUserId: myId,
        carId: widget.car.id,
      );
      if (!mounted) return;
      _replaceActiveSosAlerts(items);
      await _prepareSosYandexIcons();
      if (mounted) _invalidateYandexMapObjectsCache();
      if (focusPending) {
        await _applyPendingSosFocus();
      }
    } catch (_) {}
  }

  Future<void> _applyPendingSosFocus() async {
    final pending = await SosClient.peekPendingFocus();
    if (pending == null || !mounted) return;
    SosAlert? match;
    for (final a in _activeSosAlerts) {
      if (a.id == pending.sosId) {
        match = a;
        break;
      }
    }
    // Если список ещё не подтянулся — один повторный poll.
    if (match == null && pending.lat == null) {
      try {
        final items = await SosClient.listActive(
          Provider.of<AuthProvider>(context, listen: false).apiService,
        );
        if (!mounted) return;
        _replaceActiveSosAlerts(items);
        for (final a in items) {
          if (a.id == pending.sosId) {
            match = a;
            break;
          }
        }
      } catch (_) {}
    }
    final lat = pending.lat ?? match?.latitude;
    final lon = pending.lon ?? match?.longitude;
    var focused = false;
    if (lat != null && lon != null) {
      await _moveCameraTo(lat, lon, zoom: 16, animate: true);
      focused = true;
    }
    if (match != null && mounted) {
      await _showSosDetailsSheet(match);
      focused = true;
    }
    if (focused) {
      await SosClient.clearPendingFocus();
    }
  }

  String _sosYandexCacheKey(SosAlert a, double dpr) =>
      'sos_mark_${a.id}_${a.requesterName}_${dpr.toStringAsFixed(2)}';

  Future<void> _prepareSosYandexIcons() async {
    if (!mounted || _activeSosAlerts.isEmpty) return;
    final dpr = _mapDevicePixelRatio();
    for (final a in _activeSosAlerts) {
      final cacheKey = _sosYandexCacheKey(a, dpr);
      if (_mapkitIconCache.containsKey(cacheKey)) continue;
      await _sosNamedBitmapDescriptor(
        cacheKey: cacheKey,
        name: a.requesterName,
        devicePixelRatio: dpr,
      );
    }
  }

  Future<ym.BitmapDescriptor> _sosNamedBitmapDescriptor({
    required String cacheKey,
    required String name,
    required double devicePixelRatio,
  }) async {
    final existing = _mapkitIconCache[cacheKey];
    if (existing != null) return existing;

    final pr = devicePixelRatio.clamp(1.0, 4.0);
    final iconSize = (44 * pr).round().clamp(44, 128);
    final label = name.trim().isEmpty ? 'SOS' : name.trim();
    final tp = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontSize: (10 * pr).clamp(10.0, 22.0),
          fontWeight: FontWeight.w700,
          color: const Color(0xFFB71C1C),
        ),
      ),
    )..layout(maxWidth: 110 * pr);

    final w = math.max(iconSize.toDouble(), tp.width + 8 * pr).ceil();
    final h = (iconSize + 4 * pr + tp.height + 4 * pr).ceil();
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);

    final cx = w / 2.0;
    final cy = iconSize / 2.0;
    final r = iconSize / 2.0;

    final shadow = ui.Paint()..color = const Color(0x33000000);
    canvas.drawCircle(ui.Offset(cx, cy + 1.5), r * 0.92, shadow);
    final bg = ui.Paint()..color = const Color(0xFFB71C1C);
    canvas.drawCircle(ui.Offset(cx, cy), r * 0.92, bg);
    final border = ui.Paint()
      ..color = Colors.white
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = (iconSize * 0.08).clamp(2.0, 5.0);
    canvas.drawCircle(ui.Offset(cx, cy), r * 0.92, border);

    final iconTp = TextPainter(
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
      text: TextSpan(
        text: String.fromCharCode(Icons.sos.codePoint),
        style: TextStyle(
          fontSize: iconSize * 0.55,
          fontFamily: Icons.sos.fontFamily,
          package: Icons.sos.fontPackage,
          color: Colors.white,
        ),
      ),
    )..layout();
    iconTp.paint(
      canvas,
      ui.Offset(cx - iconTp.width / 2, cy - iconTp.height / 2),
    );

    // Имя строго под кружком — не перекрывает иконку.
    final labelBg = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, iconSize + 2 * pr + tp.height / 2),
        width: tp.width + 10 * pr,
        height: tp.height + 4 * pr,
      ),
      Radius.circular(6 * pr),
    );
    canvas.drawRRect(
      labelBg,
      ui.Paint()..color = Colors.white.withValues(alpha: 0.94),
    );
    tp.paint(
      canvas,
      ui.Offset(cx - tp.width / 2, iconSize + 2 * pr),
    );

    final picture = recorder.endRecording();
    final img = await picture.toImage(w, h);
    final bd = await img.toByteData(format: ui.ImageByteFormat.png);
    final bytes = bd?.buffer.asUint8List() ?? Uint8List(0);
    final icon = ym.BitmapDescriptor.fromBytes(bytes);
    _mapkitIconCache[cacheKey] = icon;
    return icon;
  }

  Future<void> _onSosFabTap() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final myId = auth.userId;
    SosAlert? mine;
    if (myId != null) {
      for (final a in _activeSosAlerts) {
        if (a.requesterUserId == myId && a.isActive) {
          mine = a;
          break;
        }
      }
    }
    if (mine != null) {
      final cancel = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Ваш сигнал SOS активен'),
          content: Text(
            mine!.message?.isNotEmpty == true
                ? 'Сообщение: ${mine.message}\n\nДрузья видят вашу точку на карте ещё около 30 минут.'
                : 'Друзья видят вашу точку на карте ещё около 30 минут.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Закрыть'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Отменить SOS'),
            ),
          ],
        ),
      );
      if (cancel == true && mounted) {
        try {
          await SosClient.cancel(auth.apiService, sosId: mine.id);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Сигнал SOS отменён')),
          );
          await _refreshActiveSos();
        } catch (e) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Не удалось отменить: $e')),
          );
        }
      }
      return;
    }
    await _showSosHelpFromMap();
  }

  Future<void> _showSosHelpFromMap() async {
    await showSosHelpSheet(
      context: context,
      vehicleLabel: widget.car.getDisplayName(),
      onMapSos: (message) => _sendMapSosAlert(message),
    );
  }

  Future<void> _sendMapSosAlert(String? message) async {
    double? lat;
    double? lon;
    final me = _myLocationPoint;
    if (me != null) {
      lat = me.latitude;
      lon = me.longitude;
    } else {
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 8),
          ),
        );
        lat = pos.latitude;
        lon = pos.longitude;
      } catch (_) {
        final car = _carLocationPoint;
        if (car != null) {
          lat = car.latitude;
          lon = car.longitude;
        }
      }
    }
    if (lat == null || lon == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Не удалось определить координаты. Включите геолокацию или покажите авто на карте.',
          ),
        ),
      );
      return;
    }
    final auth = Provider.of<AuthProvider>(context, listen: false);
    try {
      final raw = await SosClient.create(
        api: auth.apiService,
        latitude: lat,
        longitude: lon,
        message: message,
        carId: widget.car.id,
      );
      if (!mounted) return;
      final notified = (raw['notified_friends'] as num?)?.toInt() ?? 0;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            notified > 0
                ? 'SOS отправлен ($notified друзей)'
                : 'SOS активен — добавьте друзей в «Мой гараж»',
          ),
        ),
      );
      await _refreshActiveSos();
      await _moveCameraTo(lat, lon, zoom: 16, animate: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('SOS: $e')),
      );
    }
  }

  Future<void> _showSosConfirmDialog() async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Отправить SOS?'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Друзья из «Мой гараж» получат уведомление и увидят вашу точку на карте. '
                  'Сигнал действует около 30 минут — его можно отменить повторным нажатием SOS.',
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: controller,
                  maxLength: 280,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Сообщение друзьям',
                    hintText: 'Например: сломался на трассе, нужна помощь',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFB71C1C),
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Отправить SOS'),
            ),
          ],
        );
      },
    );
    final message = controller.text.trim();
    controller.dispose();
    if (confirmed != true || !mounted) return;

    double? lat;
    double? lon;
    final me = _myLocationPoint;
    if (me != null) {
      lat = me.latitude;
      lon = me.longitude;
    } else {
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 8),
          ),
        );
        lat = pos.latitude;
        lon = pos.longitude;
      } catch (_) {
        final car = _carLocationPoint;
        if (car != null) {
          lat = car.latitude;
          lon = car.longitude;
        }
      }
    }
    if (lat == null || lon == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Не удалось определить координаты. Включите геолокацию или покажите авто на карте.',
          ),
        ),
      );
      return;
    }

    final auth = Provider.of<AuthProvider>(context, listen: false);
    try {
      final raw = await SosClient.create(
        api: auth.apiService,
        latitude: lat,
        longitude: lon,
        message: message.isEmpty ? null : message,
        carId: widget.car.id,
      );
      if (!mounted) return;
      final notified = (raw['notified_friends'] as num?)?.toInt() ?? 0;
      final warning = (raw['warning'] ?? '').toString().trim();
      final dmSent = (raw['dm_sent'] as num?)?.toInt() ?? 0;
      final fcmSent = (raw['fcm_sent'] as num?)?.toInt() ?? 0;
      String text;
      if (warning.isNotEmpty) {
        text = warning;
      } else if (notified <= 0) {
        text =
            'SOS активен у вас на карте, но принятых друзей нет — им нечего получать.';
      } else if (fcmSent > 0 || dmSent > 0) {
        text =
            'SOS отправлен ($notified друзей). FCM: $fcmSent, чат гаража: $dmSent.';
      } else {
        text =
            'SOS активен ($notified друзей). Уведомления могут прийти с задержкой — пусть откроют карту.';
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
      await _refreshActiveSos();
      await _moveCameraTo(lat, lon, zoom: 16, animate: true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Не удалось отправить SOS: ${ApiService.userMessage(e)}',
          ),
        ),
      );
    }
  }

  Widget _buildSosFlutterMarker(SosAlert alert) {
    return GestureDetector(
      onTap: () => unawaited(_showSosDetailsSheet(alert)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0xFFB71C1C),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.sos, color: Colors.white, size: 28),
          ),
          const SizedBox(height: 3),
          Container(
            constraints: const BoxConstraints(maxWidth: 110),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              alert.requesterName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  List<Marker> _buildSosFlutterMarkers() {
    return _activeSosAlerts
        .map(
          (a) => Marker(
            key: ValueKey('sos_${a.id}'),
            point: latlng.LatLng(a.latitude, a.longitude),
            width: 112,
            height: 78,
            alignment: Alignment.topCenter,
            child: _buildSosFlutterMarker(a),
          ),
        )
        .toList();
  }

  void _appendSosYandexObjects(List<ym.MapObject> objects) {
    if (_activeSosAlerts.isEmpty) return;
    final dpr = _mapDevicePixelRatio();
    for (final a in _activeSosAlerts) {
      final sosIcon = _mapkitIconCache[_sosYandexCacheKey(a, dpr)];
      objects.add(
        ym.PlacemarkMapObject(
          mapId: ym.MapObjectId('sos_mark_${a.id}'),
          point: ym.Point(latitude: a.latitude, longitude: a.longitude),
          opacity: 1,
          icon: sosIcon != null
              ? ym.PlacemarkIcon.single(
                  ym.PlacemarkIconStyle(
                    image: sosIcon,
                    scale: 1.0,
                    // Точка привязки у низа круга (имя уже нарисовано ниже).
                    anchor: const Offset(0.5, 0.55),
                  ),
                )
              : null,
          onTap: (_, __) => unawaited(_showSosDetailsSheet(a)),
        ),
      );
    }
  }

  Future<void> _showSosDetailsSheet(SosAlert alert) async {
    if (!mounted) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final isMine = auth.userId != null && auth.userId == alert.requesterUserId;
    final phone = alert.requesterPhone?.trim();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFB71C1C),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'SOS',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        alert.requesterName,
                        style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (alert.message != null && alert.message!.isNotEmpty)
                  Text(
                    alert.message!,
                    style: Theme.of(ctx).textTheme.bodyLarge,
                  )
                else
                  Text(
                    isMine
                        ? 'Вы отправили сигнал помощи.'
                        : 'Друг просит помощь. Сообщение не указано.',
                    style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                          color: Colors.black54,
                        ),
                  ),
                const SizedBox(height: 8),
                Text(
                  'Координаты: ${alert.latitude.toStringAsFixed(5)}, '
                  '${alert.longitude.toStringAsFixed(5)}',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        color: Colors.black45,
                      ),
                ),
                const SizedBox(height: 16),
                if (!isMine) ...[
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      unawaited(
                        _openExternalMaps(alert.latitude, alert.longitude),
                      );
                    },
                    icon: const Icon(Icons.directions),
                    label: const Text('Построить маршрут в навигаторе'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      unawaited(_openSosFriendChat(alert));
                    },
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: const Text('Написать в чат'),
                  ),
                  const SizedBox(height: 8),
                  if (phone != null && phone.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        unawaited(_launchTel(phone));
                      },
                      icon: const Icon(Icons.phone),
                      label: const Text('Позвонить'),
                    ),
                  if (phone != null && phone.isNotEmpty)
                    const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      unawaited(_launchTel('112'));
                    },
                    icon: const Icon(Icons.emergency_outlined),
                    label: const Text('Вызов 112'),
                  ),
                ] else ...[
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFB71C1C),
                    ),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      try {
                        await SosClient.cancel(
                          auth.apiService,
                          sosId: alert.id,
                        );
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Сигнал SOS отменён')),
                        );
                        await _refreshActiveSos();
                      } catch (e) {
                        if (!mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Ошибка: $e')),
                        );
                      }
                    },
                    child: const Text('Отменить мой SOS'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openSosFriendChat(SosAlert alert) async {
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GarageChatThreadScreen(
          peerUserId: alert.requesterUserId,
          peerName: alert.requesterName,
          peerAvatarUrl: alert.requesterAvatar,
          initialDraft:
              'Увидел твой SOS. Ты в порядке? Могу помочь / выехать.',
        ),
      ),
    );
  }

  Future<void> _launchTel(String raw) async {
    final digits = raw.replaceAll(RegExp(r'[^\d+]'), '');
    if (digits.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: digits);
    try {
      await launchUrl(uri);
    } catch (_) {}
  }

  Future<void> _openExternalMaps(double lat, double lon) async {
    final candidates = <Uri>[
      Uri.parse('yandexnavi://build_route_on_map?lat_to=$lat&lon_to=$lon'),
      Uri.parse(
        'yandexmaps://maps.yandex.ru/?rtext=~$lat,$lon&rtt=auto',
      ),
      Uri.parse(
        'https://yandex.ru/maps/?rtext=~$lat,$lon&rtt=auto',
      ),
      Uri.parse('geo:$lat,$lon?q=$lat,$lon'),
    ];
    for (final uri in candidates) {
      try {
        final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (ok) return;
      } catch (_) {}
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Не удалось открыть навигатор'),
      ),
    );
  }
}
