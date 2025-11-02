import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifehud/features/overlay/domain/overlay_settings.dart';

void main() {
  test('OverlaySettings serializes and clamps values', () {
    final settings = OverlaySettings.defaultSettings.copyWith(
      corner: OverlayCorner.topLeft,
      hoverActivation: const Duration(seconds: 5),
      inactiveOpacity: 0.8,
      activeOpacity: 0.9,
      maxVisibleTasks: 10,
    );

    final jsonMap = settings.toJson();
    final roundTripped = OverlaySettings.fromJson(jsonMap);

    expect(roundTripped.corner, OverlayCorner.topLeft);
    expect(roundTripped.hoverActivation.inSeconds, 5);
    expect(roundTripped.inactiveOpacity, closeTo(0.8, 0.001));
    expect(roundTripped.activeOpacity, closeTo(0.9, 0.001));
    expect(roundTripped.maxVisibleTasks, 10);
  });

  test('OverlaySettings clamps out-of-range values', () {
    final jsonString = jsonEncode({
      'corner': 'bottomLeft',
      'hoverActivationSeconds': 999,
      'inactiveOpacity': -1,
      'activeOpacity': 5,
      'maxVisibleTasks': 100,
    });
    final parsed = jsonDecode(jsonString) as Map<String, dynamic>;
    final settings = OverlaySettings.fromJson(parsed);

    expect(settings.corner, OverlayCorner.topRight);
    expect(settings.hoverActivation.inSeconds, 600);
    expect(settings.inactiveOpacity, 0.0);
    expect(settings.activeOpacity, 1.0);
    expect(settings.maxVisibleTasks, 20);
  });
}
