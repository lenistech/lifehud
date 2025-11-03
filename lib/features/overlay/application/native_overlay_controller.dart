import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/overlay_settings.dart';

class NativeOverlayController {
  NativeOverlayController._();

  static final NativeOverlayController instance = NativeOverlayController._();
  static const MethodChannel _channel = MethodChannel(
    'lifehud/desktop_overlay',
  );

  bool _visible = false;
  bool _hostActive = false;

  Future<void> ensureVisible(OverlaySettings settings) async {
    if (!Platform.isMacOS || kIsWeb) {
      return;
    }

    final config = _encodeConfig(settings);
    try {
      await _channel.invokeMethod('createOrShow', config);
      _visible = true;
    } on MissingPluginException {
      try {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await _channel.invokeMethod('createOrShow', config);
        _visible = true;
        return;
      } catch (error, stack) {
        debugPrint('Failed to show native overlay after retry: $error\n$stack');
      }
    } catch (error, stack) {
      debugPrint('Failed to show native overlay: $error\n$stack');
    }
  }

  Future<void> update(OverlaySettings settings) async {
    if (!Platform.isMacOS || kIsWeb || !_visible) {
      return;
    }

    try {
      await _channel.invokeMethod('update', _encodeConfig(settings));
    } on MissingPluginException {
      try {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await _channel.invokeMethod('update', _encodeConfig(settings));
        return;
      } catch (error, stack) {
        debugPrint(
          'Failed to update native overlay after retry: $error\n$stack',
        );
      }
    } catch (error, stack) {
      debugPrint('Failed to update native overlay: $error\n$stack');
    }
  }

  Future<void> hide() async {
    if (!Platform.isMacOS || kIsWeb || !_visible) {
      return;
    }

    try {
      await _channel.invokeMethod('hide');
      _visible = false;
    } catch (error, stack) {
      debugPrint('Failed to hide native overlay: $error\n$stack');
    }
  }

  Future<void> requestFocus() async {
    if (!Platform.isMacOS || kIsWeb) {
      return;
    }

    try {
      await _channel.invokeMethod('activate');
    } catch (error, stack) {
      debugPrint('Failed to focus native overlay: $error\n$stack');
    }
  }

  Future<void> setHostActive(bool active) async {
    if (!Platform.isMacOS || kIsWeb) {
      return;
    }
    if (_hostActive == active) {
      return;
    }
    _hostActive = active;
    try {
      await _channel.invokeMethod('setHostActive', active);
    } catch (error, stack) {
      debugPrint('Failed to update overlay focus: $error\n$stack');
    }
  }

  Map<String, dynamic> _encodeConfig(OverlaySettings settings) {
    const baseWidth = 320.0;
    const baseHeight = 420.0;

    return {
      'width': baseWidth,
      'height': baseHeight,
      'corner': settings.corner.name,
      'margin': 24,
      'inactiveOpacity': settings.inactiveOpacity,
      'activeOpacity': settings.activeOpacity,
      'hoverActivationMs': settings.hoverActivation.inMilliseconds,
    };
  }
}
