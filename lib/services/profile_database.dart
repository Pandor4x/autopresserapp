import 'package:path/path.dart' as p;
import 'package:pandorax_auto_touch/models/automation_profile.dart';
import 'package:pandorax_auto_touch/models/floating_control.dart';
import 'package:pandorax_auto_touch/models/saved_gesture.dart';
import 'package:pandorax_auto_touch/models/tap_point.dart';
import 'package:pandorax_auto_touch/utils/validators.dart';
import 'package:sqflite/sqflite.dart';

class ProfileDatabase {
  ProfileDatabase({String? path}) : _path = path;

  static final instance = ProfileDatabase();
  static const databaseName = 'pandorax_auto_touch.db';
  static const schemaVersion = 2;

  final String? _path;
  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    final path = _path ?? p.join(await getDatabasesPath(), databaseName);
    _database = await openDatabase(
      path,
      version: schemaVersion,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: _createSchema,
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute(
            "ALTER TABLE saved_gestures ADD COLUMN path_points TEXT NOT NULL DEFAULT '[]'",
          );
        }
      },
    );
    return _database!;
  }

  Future<void> _createSchema(Database db, int version) async {
    await db.execute('''
      CREATE TABLE profiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        mode TEXT NOT NULL CHECK (mode IN ('gaming', 'social')),
        target_package_name TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE tap_points (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        profile_id INTEGER NOT NULL,
        normalized_x REAL NOT NULL,
        normalized_y REAL NOT NULL,
        interval_ms INTEGER NOT NULL,
        duration_ms INTEGER NOT NULL,
        repeat_count INTEGER NOT NULL,
        execution_order INTEGER NOT NULL,
        FOREIGN KEY (profile_id) REFERENCES profiles(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE saved_gestures (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        profile_id INTEGER NOT NULL,
        name TEXT NOT NULL,
        start_x REAL NOT NULL,
        start_y REAL NOT NULL,
        end_x REAL NOT NULL,
        end_y REAL NOT NULL,
        duration_ms INTEGER NOT NULL,
        path_points TEXT NOT NULL DEFAULT '[]',
        FOREIGN KEY (profile_id) REFERENCES profiles(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE floating_controls (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        control_type TEXT NOT NULL
          CHECK (control_type IN ('main', 'gestureShortcut')),
        assigned_gesture_id INTEGER,
        normalized_x REAL NOT NULL,
        normalized_y REAL NOT NULL,
        is_visible INTEGER NOT NULL DEFAULT 1 CHECK (is_visible IN (0, 1)),
        FOREIGN KEY (assigned_gesture_id) REFERENCES saved_gestures(id)
          ON DELETE SET NULL
      )
    ''');
  }

  Future<int> createProfile(AutomationProfile profile) async {
    Validators.validateName(profile.name);
    final db = await database;
    return db.insert(
      'profiles',
      profile.toMap()..remove('id'),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  Future<void> updateProfile(AutomationProfile profile) async {
    Validators.validateName(profile.name);
    final id = profile.id;
    if (id == null) {
      throw ArgumentError('Cannot update a profile without an ID.');
    }
    final db = await database;
    final count = await db.update(
      'profiles',
      profile.toMap()..remove('id'),
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count == 0) throw StateError('Profile $id does not exist.');
  }

  Future<List<AutomationProfile>> getProfiles({AutomationMode? mode}) async {
    final rows = await (await database).query(
      'profiles',
      where: mode == null ? null : 'mode = ?',
      whereArgs: mode == null ? null : [mode.name],
      orderBy: 'updated_at DESC',
    );
    return rows.map(AutomationProfile.fromMap).toList(growable: false);
  }

  Future<AutomationProfile?> getProfile(int id) async {
    final rows = await (await database).query(
      'profiles',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : AutomationProfile.fromMap(rows.first);
  }

  Future<void> deleteProfile(int id) async {
    final count = await (await database).delete(
      'profiles',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count == 0) throw StateError('Profile $id does not exist.');
  }

  Future<int> duplicateProfile(AutomationProfile profile) async {
    final sourceId = profile.id;
    if (sourceId == null) {
      throw ArgumentError('Cannot duplicate a profile without an ID.');
    }
    final db = await database;
    return db.transaction((txn) async {
      final now = DateTime.now();
      final newId = await txn.insert(
        'profiles',
        profile
            .copyWith(
              id: null,
              name: '${profile.name} copy',
              createdAt: now,
              updatedAt: now,
            )
            .toMap()
          ..remove('id'),
      );
      final points = await txn.query(
        'tap_points',
        where: 'profile_id = ?',
        whereArgs: [sourceId],
      );
      for (final row in points) {
        final copy = Map<String, Object?>.from(row)
          ..remove('id')
          ..['profile_id'] = newId;
        await txn.insert('tap_points', copy);
      }
      final gestures = await txn.query(
        'saved_gestures',
        where: 'profile_id = ?',
        whereArgs: [sourceId],
      );
      for (final row in gestures) {
        final copy = Map<String, Object?>.from(row)
          ..remove('id')
          ..['profile_id'] = newId;
        await txn.insert('saved_gestures', copy);
      }
      return newId;
    });
  }

  Future<int> createTapPoint(TapPoint point) async {
    Validators.validateTapPoint(point);
    return (await database).insert('tap_points', point.toMap()..remove('id'));
  }

  Future<void> updateTapPoint(TapPoint point) async {
    Validators.validateTapPoint(point);
    final id = point.id;
    if (id == null) {
      throw ArgumentError('Cannot update a tap point without an ID.');
    }
    final count = await (await database).update(
      'tap_points',
      point.toMap()..remove('id'),
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count == 0) throw StateError('Tap point $id does not exist.');
  }

  Future<List<TapPoint>> getTapPoints(int profileId) async {
    final rows = await (await database).query(
      'tap_points',
      where: 'profile_id = ?',
      whereArgs: [profileId],
      orderBy: 'execution_order, id',
    );
    return rows.map(TapPoint.fromMap).toList(growable: false);
  }

  Future<void> deleteTapPoint(int id) async {
    final count = await (await database).delete(
      'tap_points',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count == 0) throw StateError('Tap point $id does not exist.');
  }

  Future<int> createGesture(SavedGesture gesture) async {
    Validators.validateGesture(gesture);
    return (await database).insert(
      'saved_gestures',
      gesture.toMap()..remove('id'),
    );
  }

  Future<void> updateGesture(SavedGesture gesture) async {
    Validators.validateGesture(gesture);
    final id = gesture.id;
    if (id == null) {
      throw ArgumentError('Cannot update a gesture without an ID.');
    }
    final count = await (await database).update(
      'saved_gestures',
      gesture.toMap()..remove('id'),
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count == 0) throw StateError('Gesture $id does not exist.');
  }

  Future<List<SavedGesture>> getGestures(int profileId) async {
    final rows = await (await database).query(
      'saved_gestures',
      where: 'profile_id = ?',
      whereArgs: [profileId],
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(SavedGesture.fromMap).toList(growable: false);
  }

  Future<void> deleteGesture(int id) async {
    final count = await (await database).delete(
      'saved_gestures',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count == 0) throw StateError('Gesture $id does not exist.');
  }

  Future<int> duplicateGesture(SavedGesture gesture) async {
    Validators.validateGesture(gesture);
    return (await database).insert(
      'saved_gestures',
      gesture.toMap()
        ..remove('id')
        ..['name'] = '${gesture.name} copy',
    );
  }

  Future<int> createFloatingControl(FloatingControl control) async {
    Validators.validateNormalizedCoordinate(control.normalizedX, 'normalizedX');
    Validators.validateNormalizedCoordinate(control.normalizedY, 'normalizedY');
    return (await database).insert(
      'floating_controls',
      control.toMap()..remove('id'),
    );
  }

  Future<void> updateFloatingControl(FloatingControl control) async {
    Validators.validateNormalizedCoordinate(control.normalizedX, 'normalizedX');
    Validators.validateNormalizedCoordinate(control.normalizedY, 'normalizedY');
    final id = control.id;
    if (id == null) {
      throw ArgumentError('Cannot update a floating control without an ID.');
    }
    final count = await (await database).update(
      'floating_controls',
      control.toMap()..remove('id'),
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count == 0) throw StateError('Floating control $id does not exist.');
  }

  Future<List<FloatingControl>> getFloatingControls() async {
    final rows = await (await database).query(
      'floating_controls',
      orderBy: 'id',
    );
    return rows.map(FloatingControl.fromMap).toList(growable: false);
  }

  Future<void> deleteFloatingControl(int id) async {
    final count = await (await database).delete(
      'floating_controls',
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count == 0) throw StateError('Floating control $id does not exist.');
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }
}
