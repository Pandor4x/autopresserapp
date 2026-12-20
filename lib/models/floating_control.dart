enum FloatingControlType { main, gestureShortcut }

class FloatingControl {
  const FloatingControl({
    this.id,
    required this.type,
    this.assignedGestureId,
    required this.normalizedX,
    required this.normalizedY,
    required this.isVisible,
  });

  final int? id;
  final FloatingControlType type;
  final int? assignedGestureId;
  final double normalizedX;
  final double normalizedY;
  final bool isVisible;

  Map<String, Object?> toMap() => {
    'id': id,
    'control_type': type.name,
    'assigned_gesture_id': assignedGestureId,
    'normalized_x': normalizedX,
    'normalized_y': normalizedY,
    'is_visible': isVisible ? 1 : 0,
  };

  factory FloatingControl.fromMap(Map<String, Object?> map) => FloatingControl(
    id: map['id'] as int,
    type: FloatingControlType.values.byName(map['control_type'] as String),
    assignedGestureId: map['assigned_gesture_id'] as int?,
    normalizedX: (map['normalized_x'] as num).toDouble(),
    normalizedY: (map['normalized_y'] as num).toDouble(),
    isVisible: map['is_visible'] == 1,
  );
}
