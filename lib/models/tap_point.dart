class TapPoint {
  const TapPoint({
    this.id,
    required this.profileId,
    required this.normalizedX,
    required this.normalizedY,
    required this.intervalMs,
    required this.durationMs,
    required this.repeatCount,
    required this.executionOrder,
  });

  final int? id;
  final int profileId;
  final double normalizedX;
  final double normalizedY;
  final int intervalMs;
  final int durationMs;
  final int repeatCount;
  final int executionOrder;

  Map<String, Object?> toMap() => {
    'id': id,
    'profile_id': profileId,
    'normalized_x': normalizedX,
    'normalized_y': normalizedY,
    'interval_ms': intervalMs,
    'duration_ms': durationMs,
    'repeat_count': repeatCount,
    'execution_order': executionOrder,
  };

  factory TapPoint.fromMap(Map<String, Object?> map) => TapPoint(
    id: map['id'] as int,
    profileId: map['profile_id'] as int,
    normalizedX: (map['normalized_x'] as num).toDouble(),
    normalizedY: (map['normalized_y'] as num).toDouble(),
    intervalMs: map['interval_ms'] as int,
    durationMs: map['duration_ms'] as int,
    repeatCount: map['repeat_count'] as int,
    executionOrder: map['execution_order'] as int,
  );
}
