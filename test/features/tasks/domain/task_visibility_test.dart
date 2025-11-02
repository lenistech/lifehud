import 'package:flutter_test/flutter_test.dart';
import 'package:lifehud/features/tasks/domain/task_models.dart';
import 'package:lifehud/features/tasks/domain/task_visibility.dart';

void main() {
  group('TaskOpacityCalculator', () {
    test('returns 1.0 for tasks due today or overdue', () {
      final calculator = TaskOpacityCalculator.defaultTiers(const []);
      final now = DateTime.utc(2025, 11, 1, 12);
      final due = DateTime.utc(2025, 11, 1, 10);

      expect(calculator.opacityFor(reference: now, dueAt: due), 1.0);
    });

    test('uses the first matching tier', () {
      final calculator = TaskOpacityCalculator.defaultTiers(const [
        OpacityTier(maxDaysUntilDue: 3, opacity: 0.8),
        OpacityTier(maxDaysUntilDue: 7, opacity: 0.6),
      ]);

      final now = DateTime.utc(2025, 11, 1);
      final due = DateTime.utc(2025, 11, 3);

      expect(calculator.opacityFor(reference: now, dueAt: due), 0.8);
    });

    test('falls back to lowest tier when days exceed configured range', () {
      final calculator = TaskOpacityCalculator.defaultTiers(const [
        OpacityTier(maxDaysUntilDue: 7, opacity: 0.6),
      ]);

      final now = DateTime.utc(2025, 11, 1);
      final due = DateTime.utc(2025, 12, 1);

      expect(calculator.opacityFor(reference: now, dueAt: due), 0.6);
    });
  });
}
