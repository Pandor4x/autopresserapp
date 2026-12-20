enum AutomationMode { gaming, social }

class AutomationProfile {
  const AutomationProfile({
    this.id,
    required this.name,
    required this.mode,
    required this.targetPackageName,
    required this.createdAt,
    required this.updatedAt,
  });

  final int? id;
  final String name;
  final AutomationMode mode;
  final String targetPackageName;
  final DateTime createdAt;
  final DateTime updatedAt;

  AutomationProfile copyWith({
    int? id,
    String? name,
    AutomationMode? mode,
    String? targetPackageName,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return AutomationProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      mode: mode ?? this.mode,
      targetPackageName: targetPackageName ?? this.targetPackageName,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'mode': mode.name,
    'target_package_name': targetPackageName,
    'created_at': createdAt.millisecondsSinceEpoch,
    'updated_at': updatedAt.millisecondsSinceEpoch,
  };

  factory AutomationProfile.fromMap(Map<String, Object?> map) {
    return AutomationProfile(
      id: map['id'] as int,
      name: map['name'] as String,
      mode: AutomationMode.values.byName(map['mode'] as String),
      targetPackageName: map['target_package_name'] as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
    );
  }
}
