import 'task_models.dart';

class TaskOpacityCalculator {
  TaskOpacityCalculator({required this.tiers});

  final List<OpacityTier> tiers;

  factory TaskOpacityCalculator.defaultTiers(List<OpacityTier> overrides) {
    final sorted = [...overrides]
      ..sort((a, b) => a.maxDaysUntilDue.compareTo(b.maxDaysUntilDue));
    return TaskOpacityCalculator(tiers: sorted);
  }

  double opacityFor({required DateTime reference, required DateTime dueAt}) {
    final days = dueAt.difference(reference).inDays;
    if (days <= 0) {
      return 1.0;
    }

    for (final tier in tiers) {
      if (days <= tier.maxDaysUntilDue) {
        return tier.opacity.clamp(0.0, 1.0);
      }
    }

    // Future tasks outside configured range get the lowest opacity tier if provided.
    if (tiers.isNotEmpty) {
      return tiers.last.opacity.clamp(0.0, 1.0);
    }

    return 1.0;
  }
}
