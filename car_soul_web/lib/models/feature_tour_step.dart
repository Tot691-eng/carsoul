enum FeatureTourTarget {
  none,
  hubCar,
  hubWave,
  hubChat,
  hubComposer,
  hubPlus,
  hubDock,
  appBarSettings,
}

class FeatureTourStep {
  const FeatureTourStep({
    required this.id,
    required this.title,
    required this.description,
    this.target = FeatureTourTarget.none,
    this.highlight,
    this.isLast = false,
  });

  final String id;
  final String title;
  final String description;
  final FeatureTourTarget target;
  final String? highlight;
  final bool isLast;
}
