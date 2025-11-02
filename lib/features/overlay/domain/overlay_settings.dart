class OverlaySettings {
  const OverlaySettings({
    required this.corner,
    required this.hoverActivation,
    required this.inactiveOpacity,
    required this.activeOpacity,
    required this.maxVisibleTasks,
  });

  final OverlayCorner corner;
  final Duration hoverActivation;
  final double inactiveOpacity;
  final double activeOpacity;
  final int maxVisibleTasks;

  OverlaySettings copyWith({
    OverlayCorner? corner,
    Duration? hoverActivation,
    double? inactiveOpacity,
    double? activeOpacity,
    int? maxVisibleTasks,
  }) {
    return OverlaySettings(
      corner: corner ?? this.corner,
      hoverActivation: hoverActivation ?? this.hoverActivation,
      inactiveOpacity: inactiveOpacity ?? this.inactiveOpacity,
      activeOpacity: activeOpacity ?? this.activeOpacity,
      maxVisibleTasks: maxVisibleTasks ?? this.maxVisibleTasks,
    );
  }

  Map<String, dynamic> toJson() => {
    'corner': corner.name,
    'hoverActivationSeconds': hoverActivation.inSeconds,
    'inactiveOpacity': inactiveOpacity,
    'activeOpacity': activeOpacity,
    'maxVisibleTasks': maxVisibleTasks,
  };

  factory OverlaySettings.fromJson(Map<String, dynamic> json) {
    final cornerName = json['corner'] as String? ?? OverlayCorner.topRight.name;
    final hoverSeconds = (json['hoverActivationSeconds'] as num?)?.toInt();
    return OverlaySettings(
      corner: OverlayCorner.values.firstWhere(
        (value) => value.name == cornerName,
        orElse: () => OverlayCorner.topRight,
      ),
      hoverActivation: Duration(
        seconds: _clampInt(hoverSeconds, 0, 10 * 60, fallback: 2),
      ),
      inactiveOpacity: _clampDouble(
        json['inactiveOpacity'],
        0.0,
        1.0,
        fallback: 0.2,
      ),
      activeOpacity: _clampDouble(
        json['activeOpacity'],
        0.0,
        1.0,
        fallback: 0.95,
      ),
      maxVisibleTasks: _clampInt(json['maxVisibleTasks'], 1, 20, fallback: 5),
    );
  }

  static const defaultSettings = OverlaySettings(
    corner: OverlayCorner.topRight,
    hoverActivation: Duration(seconds: 2),
    inactiveOpacity: 0.2,
    activeOpacity: 0.95,
    maxVisibleTasks: 5,
  );
}

enum OverlayCorner { topLeft, topRight }

int _clampInt(Object? value, int min, int max, {int? fallback}) {
  final parsed = value is num ? value.toInt() : fallback ?? min;
  if (parsed < min) return min;
  if (parsed > max) return max;
  return parsed;
}

double _clampDouble(
  Object? value,
  double min,
  double max, {
  required double fallback,
}) {
  final parsed = value is num ? value.toDouble() : fallback;
  if (parsed < min) return min;
  if (parsed > max) return max;
  return parsed;
}
