import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Pumps in short bursts until [finder] resolves to at least one widget.
Future<void> pumpUntilVisible(
  WidgetTester tester,
  Finder finder, {
  Duration pumpInterval = const Duration(milliseconds: 50),
  Duration timeout = const Duration(seconds: 5),
}) async {
  final stopwatch = Stopwatch()..start();
  while (finder.evaluate().isEmpty) {
    if (stopwatch.elapsed >= timeout) {
      throw TestFailure(
        'Timed out waiting for ${finder.describeMatch(Plurality.one)}.',
      );
    }
    await tester.pump(pumpInterval);
  }
}

/// Waits for a Material button containing [label] and returns it.
Future<ButtonStyleButton> pumpUntilMaterialButtonWithLabel(
  WidgetTester tester,
  String label, {
  Duration pumpInterval = const Duration(milliseconds: 50),
  Duration timeout = const Duration(seconds: 5),
}) async {
  final textFinder = find.text(label);
  await pumpUntilVisible(
    tester,
    textFinder,
    pumpInterval: pumpInterval,
    timeout: timeout,
  );

  final buttonFinder = find.ancestor(
    of: textFinder,
    matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
  );
  await pumpUntilVisible(
    tester,
    buttonFinder,
    pumpInterval: pumpInterval,
    timeout: timeout,
  );

  return tester.widget<ButtonStyleButton>(buttonFinder);
}
