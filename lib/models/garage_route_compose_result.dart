import 'saved_route.dart';

/// Результат экрана нового поста с прикреплённым маршрутом.
class GarageRouteComposeResult {
  const GarageRouteComposeResult({
    required this.description,
    required this.localImagePaths,
    required this.route,
  });

  final String description;
  final List<String> localImagePaths;
  final SavedRoute route;
}
