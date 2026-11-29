import 'package:flutter/material.dart';

import '../models/garage_route_compose_result.dart';
import '../models/saved_route.dart';
import '../screens/add_garage_post_screen.dart';
import 'api_service.dart';
import 'garage_route_service.dart';
import 'route_map_preview_service.dart';

/// Открывает создание поста (как в Motorheart) и публикует маршрут + фото.
Future<bool> composeAndPublishRouteToGarage({
  required BuildContext context,
  required ApiService api,
  required SavedRoute route,
  int? carId,
}) async {
  if (route.track.length < 2) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('В маршруте нужно минимум 2 точки')),
    );
    return false;
  }

  String? coverPath;
  try {
    final cover = await RouteMapPreviewService.writeTempFile(
      route.track,
      title: route.title,
    );
    coverPath = cover.path;
  } catch (_) {
    coverPath = null;
  }

  final notes = route.notes.trim();
  // Внутренние ключи синка поездок не годятся как текст поста.
  final nLower = notes.toLowerCase();
  final looksInternal = nLower.startsWith('telemetry:') ||
      nLower.startsWith('phone:') ||
      RegExp(r'^telemetry:\d+$', caseSensitive: false).hasMatch(notes);
  String friendlyTitle() {
    final ms = route.createdMs > 0
        ? route.createdMs
        : (route.trackTimesMs.isNotEmpty ? route.trackTimesMs.first : 0);
    if (ms > 0) {
      final at = DateTime.fromMillisecondsSinceEpoch(ms);
      final d = at.day.toString().padLeft(2, '0');
      final m = at.month.toString().padLeft(2, '0');
      return 'Наша поездка $d.$m.${at.year}';
    }
    final t = route.title.trim();
    if (t.isNotEmpty && !t.toLowerCase().startsWith('telemetry:')) return t;
    return 'Наша поездка';
  }

  final initialDesc = (!looksInternal && notes.isNotEmpty)
      ? notes
      : friendlyTitle();

  if (!context.mounted) return false;
  final result = await Navigator.of(context).push<Object?>(
    MaterialPageRoute(
      builder: (_) => AddGaragePostScreen(
        composeRoute: route,
        composeCoverPath: coverPath,
        composeInitialDescription: initialDesc,
      ),
    ),
  );
  if (result is! GarageRouteComposeResult) return false;

  try {
    await GarageRouteService.publishRouteToGarage(
      api: api,
      route: route,
      carId: carId,
      comment: result.description,
      localPhotoPaths: result.localImagePaths,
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
