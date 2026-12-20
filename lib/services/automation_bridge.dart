import 'package:flutter/services.dart';
import 'package:pandorax_auto_touch/models/automation_profile.dart';
import 'package:pandorax_auto_touch/models/saved_gesture.dart';
import 'package:pandorax_auto_touch/models/tap_point.dart';

class AutomationApp {
  const AutomationApp({required this.packageName, required this.label});

  final String packageName;
  final String label;
}

class AutomationPermissionStatus {
  const AutomationPermissionStatus({
    required this.overlay,
    required this.accessibility,
  });

  final bool overlay;
  final bool accessibility;

  bool get allGranted => overlay && accessibility;
}

class AutomationBridge {
  static const _channel = MethodChannel('com.pandorax.auto_touch/automation');

  Future<AutomationPermissionStatus> getPermissionStatus() async {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'permissionStatus',
    );
    if (result == null ||
        result['overlay'] is! bool ||
        result['accessibility'] is! bool) {
      throw const FormatException(
        'Android returned an invalid permission status.',
      );
    }
    return AutomationPermissionStatus(
      overlay: result['overlay']! as bool,
      accessibility: result['accessibility']! as bool,
    );
  }

  Future<void> openOverlaySettings() =>
      _channel.invokeMethod<void>('openOverlaySettings');

  Future<void> openAccessibilitySettings() =>
      _channel.invokeMethod<void>('openAccessibilitySettings');

  Future<List<AutomationApp>> getLaunchableApps() async {
    final result = await _channel.invokeListMethod<Object?>('listApps');
    if (result == null) {
      throw const FormatException('Android returned no installed apps.');
    }
    return result
        .map((entry) {
          if (entry is! Map ||
              entry['packageName'] is! String ||
              entry['label'] is! String) {
            throw const FormatException(
              'Android returned an invalid app entry.',
            );
          }
          return AutomationApp(
            packageName: entry['packageName']! as String,
            label: entry['label']! as String,
          );
        })
        .toList(growable: false);
  }

  Future<void> startAutomation({
    required AutomationProfile profile,
    required List<TapPoint> tapPoints,
    required List<SavedGesture> gestures,
    required bool showFloatingShortcuts,
    required bool setupOnly,
  }) {
    return _channel.invokeMethod<void>('startAutomation', {
      'profileName': profile.name,
      'profileId': profile.id,
      'mode': profile.mode.name,
      'targetPackageName': profile.targetPackageName,
      'setupOnly': setupOnly,
      'showFloatingShortcuts': showFloatingShortcuts,
      'tapPoints': tapPoints
          .map(
            (point) => {
              'x': point.normalizedX,
              'y': point.normalizedY,
              'intervalMs': point.intervalMs,
              'durationMs': point.durationMs,
              'repeatCount': point.repeatCount,
              'executionOrder': point.executionOrder,
            },
          )
          .toList(growable: false),
      'gestures': gestures
          .map(
            (gesture) => {
              'name': gesture.name,
              'startX': gesture.startX,
              'startY': gesture.startY,
              'endX': gesture.endX,
              'endY': gesture.endY,
              'durationMs': gesture.durationMs,
              'pathPoints': gesture.effectivePathPoints
                  .map((point) => {'x': point.x, 'y': point.y})
                  .toList(growable: false),
            },
          )
          .toList(growable: false),
    });
  }

  Future<void> stopAutomation() =>
      _channel.invokeMethod<void>('stopAutomation');

  Future<void> updateActiveTapPoints({
    required int profileId,
    required List<TapPoint> tapPoints,
  }) {
    return _channel.invokeMethod<void>('updateTapPoints', {
      'profileId': profileId,
      'tapPoints': tapPoints
          .map(
            (point) => {
              'x': point.normalizedX,
              'y': point.normalizedY,
              'intervalMs': point.intervalMs,
              'durationMs': point.durationMs,
              'repeatCount': point.repeatCount,
              'executionOrder': point.executionOrder,
            },
          )
          .toList(growable: false),
    });
  }

  Future<bool> get automationRunning async {
    final value = await _channel.invokeMethod<bool>('automationRunning');
    if (value == null) {
      throw const FormatException('Android returned no automation status.');
    }
    return value;
  }

  Future<List<Map<String, Object?>>> consumeCapturedTapPoints(
    int profileId,
  ) async {
    final result = await _channel.invokeListMethod<Object?>(
      'consumeCapturedTapPoints',
      {'profileId': profileId},
    );
    if (result == null) return const [];
    return result
        .map((point) {
          if (point is! Map) {
            throw const FormatException(
              'Android returned an invalid tap point.',
            );
          }
          return Map<String, Object?>.from(point);
        })
        .toList(growable: false);
  }
}
