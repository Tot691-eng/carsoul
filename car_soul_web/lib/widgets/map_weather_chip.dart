import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../api_client.dart';
import '../session.dart';
import '../ui/hub_theme.dart';
import '../utils/feature_flags.dart';

/// Погода на карте — Open-Meteo; по умолчанию скрыто (3.82).
class MapWeatherChip extends StatefulWidget {
  const MapWeatherChip({super.key, required this.carId, this.compact = true});

  final int carId;
  final bool compact;

  @override
  State<MapWeatherChip> createState() => _MapWeatherChipState();
}

class _MapWeatherChipState extends State<MapWeatherChip> {
  String? _label;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!FeatureFlags.mapWeatherEnabledFor(context)) return;
    try {
      final session = context.read<Session>();
      final loc = await session.api.carLocation(widget.carId);
      final (lat, lon) = ApiClient.parseLatLon(loc);
      if (lat == null || lon == null) {
        if (mounted) setState(() => _error = 'LIMIT');
        return;
      }
      final uri = Uri.parse(
        'https://api.open-meteo.com/v1/forecast'
        '?latitude=$lat&longitude=$lon&current=temperature_2m,weather_code',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) {
        if (mounted) setState(() => _error = 'LIMIT');
        return;
      }
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      if (data is! Map) return;
      final current = data['current'];
      if (current is! Map) return;
      final temp = (current['temperature_2m'] as num?)?.toStringAsFixed(0);
      if (mounted && temp != null) {
        setState(() => _label = '$temp°');
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'LIMIT');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!FeatureFlags.mapWeatherEnabledFor(context)) {
      return const SizedBox.shrink();
    }
    if (_label == null && _error == null) {
      return const SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    if (_error != null) {
      return Tooltip(
        message: 'Погода: ограничение браузера или сети',
        child: Chip(
          label: Text(
            'LIMIT',
            style: TextStyle(fontSize: 11, color: HubTheme.mutedTextOf(context)),
          ),
          visualDensity: VisualDensity.compact,
        ),
      );
    }
    return ActionChip(
      avatar: const Icon(Icons.wb_sunny_outlined, size: 18),
      label: Text(_label!),
      visualDensity: VisualDensity.compact,
      onPressed: _load,
    );
  }
}