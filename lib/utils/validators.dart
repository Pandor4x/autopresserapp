import 'package:pandorax_auto_touch/models/saved_gesture.dart';
import 'package:pandorax_auto_touch/models/tap_point.dart';

class Validators {
  static const minimumIntervalMs = 50;
  static const maximumIntervalMs = 60000;
  static const minimumGestureDurationMs = 1;
  static const maximumGestureDurationMs = 10000;

  static void validateName(String name) {
    if (name.trim().isEmpty) {
      throw ArgumentError.value(name, 'name', 'Name cannot be empty.');
    }
    if (name.trim().length > 80) {
      throw ArgumentError.value(
        name,
        'name',
        'Name cannot exceed 80 characters.',
      );
    }
  }

  static void validateNormalizedCoordinate(double value, String field) {
    if (!value.isFinite || value < 0 || value > 1) {
      throw ArgumentError.value(
        value,
        field,
        'Coordinate must be a finite value between 0 and 1.',
      );
    }
  }

  static void validateTapPoint(TapPoint point) {
    validateNormalizedCoordinate(point.normalizedX, 'normalizedX');
    validateNormalizedCoordinate(point.normalizedY, 'normalizedY');
    if (point.profileId <= 0) {
      throw ArgumentError.value(point.profileId, 'profileId');
    }
    if (point.intervalMs < minimumIntervalMs ||
        point.intervalMs > maximumIntervalMs) {
      throw ArgumentError.value(
        point.intervalMs,
        'intervalMs',
        'Interval must be between $minimumIntervalMs and $maximumIntervalMs ms.',
      );
    }
    if (point.durationMs < 1 || point.durationMs > 1000) {
      throw ArgumentError.value(
        point.durationMs,
        'durationMs',
        'Tap duration must be between 1 and 1000 ms.',
      );
    }
    if (point.repeatCount < 0 || point.executionOrder < 0) {
      throw ArgumentError(
        'Repeat count and execution order cannot be negative.',
      );
    }
  }

  static void validateGesture(SavedGesture gesture) {
    validateName(gesture.name);
    if (gesture.profileId <= 0) {
      throw ArgumentError.value(gesture.profileId, 'profileId');
    }
    validateNormalizedCoordinate(gesture.startX, 'startX');
    validateNormalizedCoordinate(gesture.startY, 'startY');
    validateNormalizedCoordinate(gesture.endX, 'endX');
    validateNormalizedCoordinate(gesture.endY, 'endY');
    if (gesture.pathPoints.length > 100) {
      throw ArgumentError.value(
        gesture.pathPoints.length,
        'pathPoints',
        'A gesture cannot contain more than 100 points.',
      );
    }
    for (final point in gesture.pathPoints) {
      validateNormalizedCoordinate(point.x, 'path point x');
      validateNormalizedCoordinate(point.y, 'path point y');
    }
    if (gesture.durationMs < minimumGestureDurationMs ||
        gesture.durationMs > maximumGestureDurationMs) {
      throw ArgumentError.value(
        gesture.durationMs,
        'durationMs',
        'Swipe duration must be between $minimumGestureDurationMs and '
            '$maximumGestureDurationMs ms.',
      );
    }
  }
}
