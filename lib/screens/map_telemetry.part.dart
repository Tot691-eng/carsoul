part of 'map_screen.dart';

extension _MapScreenTelemetry on _MapScreenState {
  /// Снимок телематики для панели карты и виджета.
  Future<Map<String, dynamic>?> _fetchMergedTelemetrySnapshot({int? carId}) async {
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    if (api.token == 'demo_token' || api.token == 'test2_token') return null;
    final id = carId ?? widget.car.id;

    final merged = Map<String, dynamic>.from(
      await TelemetrySnapshotService.fetchMerged(
        api: api,
        carId: id,
      ),
    );

    try {
      final sp = await SharedPreferences.getInstance();
      await TelemetrySnapshotService.persistMergedLocally(
        carId: id,
        merged: merged,
        prefs: sp,
        carForWidget: id == widget.car.id ? widget.car : null,
      );
    } catch (_) {}

    // Пробег: приоритет cars.current_mileage (админка), не завышенный mileage старой точки.
    int? telMileage;
    final mRaw = merged['mileage'] ?? merged['current_mileage'];
    if (mRaw is int) {
      telMileage = mRaw;
    } else if (mRaw is num) {
      telMileage = mRaw.toInt();
    } else if (mRaw is String) {
      telMileage = int.tryParse(mRaw.trim());
    }
    int? serverMileage;
    try {
      final carJson = await api.getCarById(id);
      final raw = carJson['current_mileage'];
      if (raw is int) {
        serverMileage = raw;
      } else if (raw is num) {
        serverMileage = raw.toInt();
      } else if (raw is String) {
        serverMileage = int.tryParse(raw.trim());
      }
    } catch (_) {}
    final displayMileage =
        serverMileage ?? telMileage ?? (id == widget.car.id ? widget.car.currentMileage : 0);
    merged['mileage'] = displayMileage;
    if (displayMileage > 0 && id == widget.car.id) {
      try {
        final locked = await VirtualOdometerService.isManualMileageLocked(id);
        final effective = await VirtualOdometerService.getEffectiveMileage(
          carId: id,
          fallbackBaseMileage: displayMileage,
        );
        if (locked) {
          merged['mileage'] = effective;
        } else {
          merged['mileage'] = effective > 0 ? effective : displayMileage;
          final sp = await SharedPreferences.getInstance();
          final cacheKey = 'car_${id}_server_current_mileage';
          final prev = prefsGetInt(sp, cacheKey, fallback: -1);
          final prevKnown = prev >= 0 ? prev : null;
          final serverVal = serverMileage ?? displayMileage;
          final lowered = prevKnown != null &&
              serverVal < prevKnown &&
              (prevKnown - serverVal) > 5;
          final jumpedUp = prevKnown != null &&
              serverVal > prevKnown &&
              (serverVal - prevKnown) >= 2;
          if (lowered || prevKnown == null || jumpedUp) {
            await MileageSyncService.syncOdometerAuthoritativeWithApi(
              api: api,
              carId: id,
              fallbackBaseMileage: displayMileage,
              includeTelemetryLocation: false,
            );
            merged['mileage'] = await VirtualOdometerService.getEffectiveMileage(
              carId: id,
              fallbackBaseMileage: displayMileage,
            );
          }
          await sp.setInt(cacheKey, serverVal);
        }
      } catch (_) {
        merged['mileage'] = displayMileage;
      }
    }
    return merged;
  }

  Future<void> _refreshTelemetryPanelBody() async {
    if (!mounted || !_telemetryPanelVisible) return;
    try {
      final merged = await _fetchMergedTelemetrySnapshot(
        carId: _telemetryPanelCarId ?? widget.car.id,
      );
      if (merged == null || !mounted) return;
      // Панель могли закрыть / переключить машину, пока шёл запрос.
      if (!_telemetryPanelVisible) return;
      final widgets = _buildInternalTelemetryPanelWidgets(merged);
      if (widgets.isEmpty) return;
      setState(() => _telemetryPanelBodyWidgets = widgets);
    } catch (_) {}
  }

  /// Показать окно телематики по тапу на иконку авто (или FAB «Построить трек»).
  /// [force] — явный FAB; без него во время навигации тап по стрелке игнорируется.
  Future<void> _onCarMarkerTap({
    latlng.LatLng? point,
    int? carId,
    bool force = false,
  }) async {
    // Стрелка ведения / центр карты при pan — не открывать телематику поверх вариантов маршрута.
    if (!force && _navTask != null) {
      return;
    }
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isFreeTier) {
      if (!mounted) return;
      FreeTierLock.showLockedHint(
        context,
        message:
            'Телематика автомобиля доступна после подключения трекера.',
      );
      return;
    }
    final api = auth.apiService;
    final targetId = carId ?? widget.car.id;
    if (api.token == 'demo_token' || api.token == 'test2_token') {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Данные телематики доступны только при подключении к серверу',
          ),
        ),
      );
      return;
    }

    // Камера не блокирует загрузку телематики — панель открывается быстрее.
    final focus = point ?? _pointForCarId(targetId) ?? _carLocationPoint;
    if (focus != null) {
      unawaited(_moveCameraTo(focus.latitude, focus.longitude, zoom: 15));
    }

    try {
      final merged = await _fetchMergedTelemetrySnapshot(carId: targetId);
      if (merged == null) return;
      // Если пользователь успел открыть другую машину — не затираем.
      if (_telemetryPanelVisible &&
          _telemetryPanelCarId != null &&
          _telemetryPanelCarId != targetId) {
        return;
      }

      final widgets = _buildInternalTelemetryPanelWidgets(merged);
      if (widgets.isNotEmpty) {
        final title = targetId == widget.car.id
            ? _carPanelTitle()
            : (_overlayCarLabels[targetId] ?? 'Авто $targetId');
        _openTelemetryPanel(
          title: title,
          bodyWidgets: widgets,
          carId: targetId,
        );
        return;
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Нет данных внутренней телематики. Проверьте IMEI устройства, привязку к авто и отправку точек на сервер.',
            ),
            duration: Duration(seconds: 6),
          ),
        );
      }
    } catch (e) {
      if (kDebugMode) debugPrint('Internal telemetry sensors error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка запроса телеметрии: $e')),
        );
      }
    }
  }

  /// FAB «Построить трек» — то же окно, что по тапу на маркер авто.
  Future<void> _openTrackBuildPanelFromFab() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (auth.isFreeTier) {
      if (!mounted) return;
      FreeTierLock.showLockedHint(context);
      return;
    }
    await _tryShowCarLocationViaTelemetry(
      moveCamera: true,
      showSnackBarOnError: false,
      zoomToCar: true,
    );
    if (!mounted) return;
    await _onCarMarkerTap(point: _carLocationPoint, force: true);
  }

  void _openTelemetryPanel({
    required String title,
    required List<Widget> bodyWidgets,
    int? carId,
  }) {
    if (!mounted) return;
    _telemetryPanelRefreshTimer?.cancel();
    setState(() {
      _telemetryPanelVisible = true;
      _telemetryPanelTitle = title;
      _telemetryPanelBodyWidgets = bodyWidgets;
      _telemetryPanelCarId = carId ?? widget.car.id;
    });
    unawaited(_refreshTelemetryPanelBody());
  }

  void _closeTelemetryPanel() {
    _telemetryPanelRefreshTimer?.cancel();
    _telemetryPanelRefreshTimer = null;
    if (!mounted) return;
    setState(() {
      _telemetryPanelVisible = false;
      _telemetryPanelCarId = null;
    });
  }

  /// Безопасный разбор номера входа (JSON может отдать double).
  int? _parseTelemetryInputNumber(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.round();
    if (v is String) return int.tryParse(v.trim());
    return null;
  }

  List<Map<String, dynamic>> _parseTelemetrySensorConfigs(dynamic raw) {
    if (raw is! List<dynamic>) return const [];
    final out = <Map<String, dynamic>>[];
    for (final e in raw) {
      if (e is Map<String, dynamic>) {
        out.add(Map<String, dynamic>.from(e));
      } else if (e is Map) {
        out.add(Map<String, dynamic>.from(e));
      }
    }
    return out;
  }

  String? _telemetryTimestampToString(dynamic v) {
    if (v == null) return null;
    if (v is String) return v.isEmpty ? null : v;
    return v.toString();
  }

  String _formatTelemetryTimeToLocal(String raw) {
    DateTime? parsed = DateTime.tryParse(raw);
    // Ключевой момент: строка может быть без таймзоны, но при этом содержать '-' из даты
    // (например "2026-03-31 17:15:00"). Такое надо трактовать как UTC и конвертировать в local.
    final hasExplicitTz = RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(raw.trim());
    if (parsed != null && !hasExplicitTz) {
      // Принудительно считаем, что это UTC.
      parsed = DateTime.tryParse('${raw.trim()}Z');
    }
    if (parsed == null) return raw;
    final local = parsed.toLocal();
    final dd = local.day.toString().padLeft(2, '0');
    final mm = local.month.toString().padLeft(2, '0');
    final yyyy = local.year.toString();
    final hh = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    final ss = local.second.toString().padLeft(2, '0');
    return '$dd.$mm.$yyyy $hh:$min:$ss';
  }

  DateTime? _parseTelemetryTimestampAsUtc(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    // Сервер иногда присылает без timezone (например "2026-03-31 17:15:00") — трактуем как UTC.
    DateTime? parsed = DateTime.tryParse(s);
    if (parsed == null) return null;
    final hasTz =
        s.contains('Z') ||
        s.contains('+') ||
        RegExp(r'-\d{2}:\d{2}$').hasMatch(s);
    if (!hasTz && !parsed.isUtc) {
      // Перепарсим как UTC.
      parsed = DateTime.tryParse('${s}Z') ?? parsed;
    }
    return parsed.isUtc ? parsed : parsed.toUtc();
  }

  bool? _telemetryIgnitionToBool(dynamic v) {
    if (v == null) return null;
    if (v is bool) return v;
    if (v is int) return v != 0;
    if (v is num) return v != 0;
    if (v is String) {
      final s = v.toLowerCase().trim();
      if (s == 'true' || s == '1' || s == 'on') return true;
      if (s == 'false' || s == '0' || s == 'off') return false;
    }
    return null;
  }

  /// Фолбэк, если `ignition` в ответе API пустой, а в `inputs` уже есть in0.. / mask (Galileosky).
  bool? _telemetryIgnitionFromInputsMap(Map<String, dynamic> inputs) {
    if (inputs.isEmpty) return null;
    var anyChannel = false;
    for (final k in ['in1', 'in0', 'in2', 'in3', 'in4', 'in5', 'in6', 'in7']) {
      final v = inputs[k];
      if (v == null) continue;
      if (v is bool) {
        if (v) return true;
        anyChannel = true;
        continue;
      }
      if (v is num) {
        anyChannel = true;
        final n = v.toDouble();
        if (n > 100) {
          // Согласовано с backend galileo_input_utils: аналоговые in* в мВ, «вкл» от 11 В.
          if (n >= 11000) return true;
        } else if (n != 0) {
          return true;
        }
      }
    }
    if (anyChannel) return false;
    final mask = inputs['mask'];
    if (mask is num) {
      final m = mask.toInt();
      if (m & 0x2 != 0 || m & 0x1 != 0 || m & 0x4 != 0 || m & 0x8 != 0)
        return true;
      if (m & 0x10 != 0 || m & 0x20 != 0 || m & 0x40 != 0 || m & 0x80 != 0)
        return true;
      return false;
    }
    return null;
  }

  /// Человекочитаемое значение датчика (в т.ч. маска DTM `pin` как число для зажигания).
  String _sensorScalarDisplay(
    String sensorType,
    dynamic resolvedValue,
    String resolvedUnit, {
    String title = '',
  }) {
    if (resolvedValue is bool) {
      return resolvedValue ? 'Включено' : 'Выключено';
    }
    final st = sensorType.toLowerCase();
    final tl = title.toLowerCase();
    final ignitionLike =
        st == 'ignition' ||
        st == 'engine' ||
        st == 'engine_on' ||
        tl.contains('зажиган') ||
        tl.contains('ignition');

    int? mask;
    if (resolvedValue is num) {
      mask = resolvedValue.toInt();
    } else if (resolvedValue is String) {
      final s = resolvedValue.trim();
      if (s.isNotEmpty) {
        final sl = s.toLowerCase();
        if (sl.startsWith('0x')) {
          mask = int.tryParse(sl.substring(2), radix: 16);
        } else {
          mask = int.tryParse(s);
        }
      }
    }
    if (ignitionLike && mask != null) {
      final on = (mask & 0x01) != 0 || (mask & 0x04) != 0;
      return on ? 'Включено' : 'Выключено';
    }
    var s = resolvedValue.toString();
    if (resolvedUnit.isNotEmpty) {
      s = '$s $resolvedUnit';
    }
    return s;
  }

  /// Данные внутренней телематики (Galileosky/DTM) -> содержимое панели.
  List<Widget> _buildInternalTelemetryPanelWidgets(Map<String, dynamic> data) {
    final timestamp = _telemetryTimestampToString(data['timestamp']);
    final ignitionRaw = data['ignition'];
    final inputs = (data['inputs'] as Map?) != null
        ? Map<String, dynamic>.from(data['inputs'] as Map)
        : <String, dynamic>{};
    final ignitionBool =
        _telemetryIgnitionToBool(ignitionRaw) ??
        _telemetryIgnitionFromInputsMap(inputs);
    final sensors = _parseTelemetrySensorConfigs(data['sensors']);

    final rows = <Widget>[];
    if (timestamp != null && timestamp.isNotEmpty) {
      rows.add(_infoRow('Время', _formatTelemetryTimeToLocal(timestamp)));
    }
    final lat = CarTelemetryCache.parseCoord(data['latitude']);
    final lon = CarTelemetryCache.parseCoord(data['longitude']);
    if (lat != null && lon != null) {
      rows.add(
        _infoRow(
          'Координаты',
          '${lat.toStringAsFixed(6)}, ${lon.toStringAsFixed(6)}',
        ),
      );
    }
    final address =
        (data['address'] ?? data['addr'] ?? data['location_address'])
            ?.toString();
    if (address != null && address.trim().isNotEmpty) {
      rows.add(_infoRow('Адрес', address.trim()));
    }

    // Строка "Пробег" должна быть под адресом и над датчиками.
    final mileageRaw =
        data['mileage'] ??
        data['Mileage'] ??
        data['current_mileage'] ??
        data['currentMileage'];
    int? mileage;
    if (mileageRaw is num) {
      mileage = mileageRaw.toInt();
    } else if (mileageRaw is String) {
      mileage = int.tryParse(mileageRaw.trim());
    }
    if (mileage != null) {
      rows.add(_infoRow('Пробег', DistanceFormat.of(context).mileage(mileage)));
    }

    final speedRaw = data['speed'] ?? data['Speed'];
    double? speed;
    if (speedRaw is num) {
      speed = speedRaw.toDouble();
    } else if (speedRaw is String) {
      speed = double.tryParse(speedRaw.trim());
    }
    // Fallback: иногда бэкенд может назвать поле иначе (например, current_speed/speed_kmh).
    if (speed == null) {
      for (final e in data.entries) {
        final keyLower = e.key.toLowerCase();
        if (!keyLower.contains('speed')) continue;
        final v = e.value;
        if (v is num) {
          speed = v.toDouble();
          break;
        }
        if (v is String) {
          final parsed = double.tryParse(v.trim());
          if (parsed != null) {
            speed = parsed;
            break;
          }
        }
      }
    }
    if (speed != null) {
      rows.add(_infoRow('Скорость', '${speed.toStringAsFixed(1)} км/ч'));
    }

    // Показываем все скалярные значения из ответа, кроме служебных полей/карт.
    // Это покрывает speed/mileage/temperature и прочие добавленные датчики.
    const skipScalarKeys = <String>{
      'car_id',
      'timestamp',
      'ignition',
      'inputs',
      'sensors',
      'latitude',
      'longitude',
      'course',
      'altitude',
      'address',
      'addr',
      'location_address',
      'mileage',
      'Mileage',
      'current_mileage',
      'currentMileage',
      'speed',
      'Speed',
      'device_type',
      'DeviceType',
      'type_device',
      'telemetry_device_type',
      'typedevice',
    };
    for (final e in data.entries) {
      if (skipScalarKeys.contains(e.key)) continue;
      final keyLower = e.key.toLowerCase();
      if (keyLower == 'device_type' ||
          keyLower == 'typedevice' ||
          keyLower == 'type_device' ||
          keyLower == 'telemetry_device_type') {
        continue;
      }
      if (keyLower.contains('ignition') || keyLower.contains('зажиган'))
        continue;
      final v = e.value;
      if (v == null || v is Map || v is List) continue;
      rows.add(_infoRow(_formatKey(e.key), v.toString()));
    }

    // "Входы/выходы" (in0/in1/...) пользователю не показываем — отображаем только настроенные "Датчики".

    if (sensors.isNotEmpty) {
      rows.add(const SizedBox(height: 8));
      rows.add(
        const Text(
          'Датчики',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      );
    } else {
      // Пользователь видит только координаты/адрес и может решить, что UI сломан.
      // Если конфигураций датчиков для устройства действительно нет — покажем причину.
      rows.add(const SizedBox(height: 8));
      rows.add(
        const Text(
          'Датчики',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      );
      rows.add(
        _infoRow(
          'Статус',
          'Нет конфигурации датчиков для этого устройства. Проверьте привязку устройства и настройки датчиков в админке.',
        ),
      );
    }
    for (final sensor in sensors) {
      final type = (sensor['sensor_type'] ?? sensor['type'] ?? '').toString();
      final title = (sensor['title'] ?? '').toString();
      final inputNum = _parseTelemetryInputNumber(sensor['input_number']);
      final resolvedValue = sensor['value'];
      final resolvedUnit = (sensor['unit'] ?? '').toString().trim();

      if (resolvedValue != null) {
        final label = title.isNotEmpty
            ? title
            : (inputNum != null
                  ? 'IN$inputNum'
                  : (type.isNotEmpty ? _formatKey(type) : 'Датчик'));
        rows.add(
          _infoRow(
            label,
            _sensorScalarDisplay(
              type,
              resolvedValue,
              resolvedUnit,
              title: title,
            ),
          ),
        );
        continue;
      }

      if (type.toLowerCase() == 'ignition') {
        final label = title.isNotEmpty ? title : 'Зажигание';
        final valueStr = ignitionBool == null
            ? 'нет данных'
            : (ignitionBool ? 'Включено' : 'Выключено');
        rows.add(_infoRow(label, valueStr));
      } else if (inputNum != null) {
        final key = 'in$inputNum';
        final rawVal = inputs[key];
        final label = title.isNotEmpty ? title : 'IN$inputNum';
        final valueStr = rawVal == null ? 'нет данных' : rawVal.toString();
        rows.add(_infoRow(label, valueStr));
      } else {
        final label = title.isNotEmpty ? title : 'Датчик';
        rows.add(
          _infoRow(label, type.isNotEmpty ? 'тип: $type' : 'нет номера входа'),
        );
      }
    }

    final hasAnyInternalTelemetry =
        (timestamp != null && timestamp.isNotEmpty) ||
        ignitionBool != null ||
        inputs.isNotEmpty ||
        sensors.isNotEmpty ||
        speed != null ||
        mileage != null ||
        (lat != null && lon != null) ||
        (address != null && address.trim().isNotEmpty);

    if (!hasAnyInternalTelemetry) return const <Widget>[];
    if (rows.isEmpty) {
      return [
        const Text(
          'Нет данных для отображения. Проверьте привязку устройства и конфигурацию датчиков в админке.',
        ),
      ];
    }

    return rows;
  }
}
