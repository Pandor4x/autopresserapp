import 'dart:convert';

class GesturePoint {
  const GesturePoint({required this.x, required this.y});

  final double x;
  final double y;

  @override
  bool operator ==(Object other) =>
      other is GesturePoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  Map<String, double> toJson() => {'x': x, 'y': y};

  factory GesturePoint.fromJson(Map<String, dynamic> json) => GesturePoint(
    x: (json['x'] as num).toDouble(),
    y: (json['y'] as num).toDouble(),
  );
}

class SavedGesture {
  const SavedGesture({
    this.id,
    required this.profileId,
    required this.name,
    required this.startX,
    required this.startY,
    required this.endX,
    required this.endY,
    required this.durationMs,
    this.pathPoints = const [],
  });

  final int? id;
  final int profileId;
  final String name;
  final double startX;
  final double startY;
  final double endX;
  final double endY;
  final int durationMs;
  final List<GesturePoint> pathPoints;

  List<GesturePoint> get effectivePathPoints => pathPoints.isEmpty
      ? [GesturePoint(x: startX, y: startY), GesturePoint(x: endX, y: endY)]
      : pathPoints;

  Map<String, Object?> toMap() => {
    'id': id,
    'profile_id': profileId,
    'name': name,
    'start_x': startX,
    'start_y': startY,
    'end_x': endX,
    'end_y': endY,
    'duration_ms': durationMs,
    'path_points': jsonEncode(
      pathPoints.map((point) => point.toJson()).toList(),
    ),
  };

  factory SavedGesture.fromMap(Map<String, Object?> map) {
    final encodedPath = map['path_points'] as String?;
    final decodedPath = encodedPath == null || encodedPath.isEmpty
        ? const <GesturePoint>[]
        : (jsonDecode(encodedPath) as List<dynamic>)
              .map(
                (point) => GesturePoint.fromJson(
                  Map<String, dynamic>.from(point as Map),
                ),
              )
              .toList(growable: false);
    return SavedGesture(
      id: map['id'] as int,
      profileId: map['profile_id'] as int,
      name: map['name'] as String,
      startX: (map['start_x'] as num).toDouble(),
      startY: (map['start_y'] as num).toDouble(),
      endX: (map['end_x'] as num).toDouble(),
      endY: (map['end_y'] as num).toDouble(),
      durationMs: map['duration_ms'] as int,
      pathPoints: decodedPath,
    );
  }
}
