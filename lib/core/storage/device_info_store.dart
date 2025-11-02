import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import 'json_atomic_writer.dart';
import 'lifehud_paths.dart';

class DeviceInfo {
  DeviceInfo({
    required this.deviceId,
    required this.createdAt,
    required this.platform,
    required this.appVersion,
  });

  final String deviceId;
  final DateTime createdAt;
  final String platform;
  final String appVersion;

  Map<String, dynamic> toJson() => {
    'deviceId': deviceId,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'platform': platform,
    'appVersion': appVersion,
  };

  static DeviceInfo fromJson(Map<String, dynamic> json) => DeviceInfo(
    deviceId: json['deviceId'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
    platform: json['platform'] as String? ?? 'unknown',
    appVersion: json['appVersion'] as String? ?? '0.0.0',
  );
}

class DeviceInfoStore {
  DeviceInfoStore({required LifeHudPaths paths}) : _paths = paths;

  final LifeHudPaths _paths;
  final _uuid = const Uuid();

  Future<DeviceInfo> loadOrCreate({required String appVersion}) async {
    final file = _paths.deviceInfoFile;
    if (await file.exists()) {
      final raw = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return DeviceInfo.fromJson(raw);
    }

    final info = DeviceInfo(
      deviceId: _uuid.v7(),
      createdAt: DateTime.now().toUtc(),
      platform: _platformName(),
      appVersion: appVersion,
    );

    await writeJsonAtomically(target: file, json: info.toJson());
    return info;
  }

  String _platformName() {
    if (Platform.isWindows) return 'windows';
    if (Platform.isMacOS) return 'macos';
    if (Platform.isAndroid) return 'android';
    if (Platform.isIOS) return 'ios';
    if (Platform.isLinux) return 'linux';
    return 'unknown';
  }
}
