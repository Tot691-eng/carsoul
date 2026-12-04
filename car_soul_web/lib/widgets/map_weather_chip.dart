import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';

import '../api_client.dart';
import '../session.dart';
import '../ui/hub_theme.dart';
import '../utils/feature_flags.dart';

/// Погода на карте — Open-Meteo; по умолчанию скрыто (opt-in в Настройках).
class MapWeatherChip extends StatefulWidget {
  const MapWeatherChip({super.key, required this.carId, this.compact = true});

  final int carId;
  final bool compact;

  @override
  State<MapWeatherChip> createState() => _MapWeatherChipState();
}

class _MapWeatherChipState extends State<MapWeatherChip> {
  bool _enabled = false;
  String? _label;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _boot());
  }

  Future<void> _boot() async {
    final optIn = await FeatureFlags.mapWeatherAllowed();
    if (!mounted) return;
    setState(() => _enabled = optIn);
    if (optIn) await _load();
  }

  Future<void> _load() async {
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
    if (!_enabled) return const SizedBox.shrink();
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
            '—°',
            style: TextStyle(color: HubTheme.mutedTextOf(context), fontSize: 12),
          ),
          visualDensity: VisualDensity.compact,
        ),
      );
    }
    return Chip(
      label: Text(_label!, style: const TextStyle(fontSize: 12)),
      visualDensity: VisualDensity.compact,
      avatar: const Icon(Icons.wb_cloudy_outlined, size: 16),
    );
  }
}
