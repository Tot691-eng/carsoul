import 'package:flutter/material.dart';

import '../api_client.dart';
import '../models/route_difficulty.dart';
import '../screens/add_garage_post_screen.dart';
import 'garage_route_service.dart';

class GarageRouteComposeResult {
  const GarageRouteComposeResult({
    required this.description,
    this.difficulty = RouteDifficulty.medium,
  });

  final String description;
  final RouteDifficulty difficulty;
}

/// Prefill + publish маршрут в гараж (slim Android composeAndPublishRouteToGarage).
class GarageRouteComposeFlow {
  GarageRouteComposeFlow._();

  static String friendlyTitle({
    required String title,
    String? notes,
    int? createdMs,
  }) {
    final n = (notes ?? '').trim().toLowerCase();
    if (n.startsWith('telemetry:') || n.startsWith('phone:')) {
      // fall through
    } else if ((notes ?? '').trim().isNotEmpty) {
      return notes!.trim();
    }
    final t = title.trim();
    if (t.isNotEmpty && !t.toLowerCase().startsWith('telemetry:')) return t;
    if (createdMs != null && createdMs > 0) {
      final at = DateTime.fromMillisecondsSinceEpoch(createdMs);
      final d = at.day.toString().padLeft(2, '0');
      final m = at.month.toString().padLeft(2, '0');
      return 'Наша поездка $d.$m.${at.year}';
    }
    return 'Наша поездка';
  }

  static Future<bool> composeAndPublish({
    required BuildContext context,
    required ApiClient api,
    required String title,
    required List<({double lat, double lon})> track,
    String? notes,
    int? createdMs,
    int? carId,
    RouteDifficulty difficulty = RouteDifficulty.medium,
  }) async {
    if (track.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('В маршруте нужно минимум 2 точки')),
      );
      return false;
    }
    final initial = friendlyTitle(
      title: title,
      notes: notes,
      createdMs: createdMs,
    );
    if (!context.mounted) return false;
    final result = await Navigator.of(context).push<GarageRouteComposeResult?>(
      MaterialPageRoute(
        builder: (_) => AddGaragePostScreen(
          composeRouteTitle: initial,
          composeInitialDescription: initial,
          composeTrack: track,
          composeDifficulty: difficulty,
        ),
      ),
    );
    if (result == null) return false;
    try {
      await GarageRouteService.publishTrip(
        api: api,
        title: result.description.trim().isEmpty ? initial : result.description,
        track: track,
        meta: result.difficulty.label,
        carId: carId,
        difficulty: result.difficulty,
      );
      if (!context.mounted) return true;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Маршрут опубликован в «Мой гараж»')),
      );
      return true;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось опубликовать: $e')),
        );
      }
      return false;
    }
  }
}
