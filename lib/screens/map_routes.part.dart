part of 'map_screen.dart';

extension _MapScreenRoutes on _MapScreenState {
  Future<void> _openRoutesMenu() async {
    if (!mounted) return;
    await showRoutesMenuSheet(
      context,
      onShowRouteOnMap: _displaySavedRouteOnMap,
    );
  }

  Future<void> _displaySavedRouteOnMap(SavedRoute route) async {
    if (!mounted) return;
    if (route.track.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('В маршруте мало точек для отображения')),
      );
      return;
    }
    SavedRouteMapPreview.instance.show(route);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('«${route.title}» на карте')),
    );
  }

  Future<void> _sendLoadedTrackToRoutes() async {
    if (_trackData.length < 2) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сначала постройте трек на карте')),
      );
      return;
    }
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final points = _trackData
        .map((e) => GeoPoint(e.latLng.latitude, e.latLng.longitude))
        .toList();
    final times = _trackData
        .map((e) => e.timestamp?.toUtc().millisecondsSinceEpoch ?? 0)
        .toList();
    final km = _trackSummaryPathKm ?? GpxService.trackLengthKm(points);
    final title = (_telemetryPanelTitle ?? widget.car.getDisplayName()).trim();
    await showSaveRouteSheet(
      context: context,
      track: points,
      timesMs: times,
      distanceKm: km,
      suggestedTitle: title.isEmpty ? 'Трек с карты' : title,
      userId: auth.userId,
      api: auth.apiService,
      carId: widget.car.id,
    );
  }
}
