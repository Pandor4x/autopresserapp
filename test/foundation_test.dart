import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pandorax_auto_touch/models/automation_profile.dart';
import 'package:pandorax_auto_touch/models/floating_control.dart';
import 'package:pandorax_auto_touch/models/saved_gesture.dart';
import 'package:pandorax_auto_touch/models/tap_point.dart';
import 'package:pandorax_auto_touch/services/profile_database.dart';
import 'package:pandorax_auto_touch/utils/coordinate_utils.dart';
import 'package:pandorax_auto_touch/utils/validators.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  sqflite.databaseFactory = databaseFactoryFfi;

  group('profile database', () {
    late ProfileDatabase database;

    setUp(() {
      database = ProfileDatabase(path: inMemoryDatabasePath);
    });

    tearDown(() async {
      await database.close();
    });

    test(
      'creates, reads, updates, and deletes profiles and child data',
      () async {
        final now = DateTime(2026, 1, 1);
        final profileId = await database.createProfile(
          AutomationProfile(
            name: 'Arena',
            mode: AutomationMode.gaming,
            targetPackageName: 'com.example.arena',
            createdAt: now,
            updatedAt: now,
          ),
        );
        await database.createTapPoint(_point(profileId));
        await database.createGesture(_gesture(profileId));

        final created = await database.getProfile(profileId);
        expect(created?.name, 'Arena');
        expect((await database.getTapPoints(profileId)).single.repeatCount, 0);
        expect((await database.getGestures(profileId)).single.name, 'Swipe up');

        await database.updateProfile(
          created!.copyWith(
            name: 'Arena updated',
            updatedAt: now.add(const Duration(minutes: 1)),
          ),
        );
        expect((await database.getProfile(profileId))?.name, 'Arena updated');

        await database.deleteProfile(profileId);
        expect(await database.getProfile(profileId), isNull);
        expect(await database.getTapPoints(profileId), isEmpty);
        expect(await database.getGestures(profileId), isEmpty);
      },
    );

    test(
      'duplicates a profile and its tap points and saved gestures',
      () async {
        final now = DateTime(2026, 1, 1);
        final sourceId = await database.createProfile(
          AutomationProfile(
            name: 'Source',
            mode: AutomationMode.social,
            targetPackageName: '',
            createdAt: now,
            updatedAt: now,
          ),
        );
        await database.createTapPoint(_point(sourceId));
        await database.createGesture(_gesture(sourceId));
        final source = (await database.getProfile(sourceId))!;

        final copyId = await database.duplicateProfile(source);
        final copy = await database.getProfile(copyId);
        expect(copy?.name, 'Source copy');
        expect(copy?.mode, AutomationMode.social);
        expect((await database.getTapPoints(copyId)).length, 1);
        expect((await database.getGestures(copyId)).length, 1);
        expect(
          (await database.getTapPoints(copyId)).single.id,
          isNot((await database.getTapPoints(sourceId)).single.id),
        );
      },
    );

    test('duplicates a saved gesture with a new stable ID', () async {
      final now = DateTime(2026, 1, 1);
      final profileId = await database.createProfile(
        AutomationProfile(
          name: 'Social',
          mode: AutomationMode.social,
          targetPackageName: '',
          createdAt: now,
          updatedAt: now,
        ),
      );
      await database.createGesture(_gesture(profileId));
      final original = (await database.getGestures(profileId)).single;

      final copyId = await database.duplicateGesture(original);
      final gestures = await database.getGestures(profileId);

      expect(gestures, hasLength(2));
      expect(
        gestures.singleWhere((gesture) => gesture.id == copyId).name,
        'Swipe up copy',
      );
      expect(copyId, isNot(original.id));
    });

    test('persists a drawn swipe path through edits and duplication', () async {
      final now = DateTime(2026, 1, 1);
      final profileId = await database.createProfile(
        AutomationProfile(
          name: 'Social',
          mode: AutomationMode.social,
          targetPackageName: '',
          createdAt: now,
          updatedAt: now,
        ),
      );
      const path = [
        GesturePoint(x: 0.2, y: 0.8),
        GesturePoint(x: 0.35, y: 0.55),
        GesturePoint(x: 0.7, y: 0.2),
      ];
      final gesture = SavedGesture(
        profileId: profileId,
        name: 'Drawn swipe',
        startX: path.first.x,
        startY: path.first.y,
        endX: path.last.x,
        endY: path.last.y,
        durationMs: 500,
        pathPoints: path,
      );
      await database.createGesture(gesture);
      final saved = (await database.getGestures(profileId)).single;

      expect(saved.pathPoints, gesture.pathPoints);
      expect(saved.effectivePathPoints, gesture.pathPoints);

      final copyId = await database.duplicateGesture(saved);
      final duplicate = (await database.getGestures(
        profileId,
      )).singleWhere((item) => item.id == copyId);
      expect(duplicate.pathPoints, gesture.pathPoints);
    });

    test(
      'updates floating control positions and clears deleted assignments',
      () async {
        final now = DateTime(2026, 1, 1);
        final profileId = await database.createProfile(
          AutomationProfile(
            name: 'Social',
            mode: AutomationMode.social,
            targetPackageName: '',
            createdAt: now,
            updatedAt: now,
          ),
        );
        final gestureId = await database.createGesture(_gesture(profileId));
        final controlId = await database.createFloatingControl(
          FloatingControl(
            type: FloatingControlType.gestureShortcut,
            assignedGestureId: gestureId,
            normalizedX: 0.5,
            normalizedY: 0.5,
            isVisible: true,
          ),
        );
        await database.updateFloatingControl(
          FloatingControl(
            id: controlId,
            type: FloatingControlType.gestureShortcut,
            assignedGestureId: gestureId,
            normalizedX: 0.9,
            normalizedY: 0.2,
            isVisible: false,
          ),
        );

        var control = (await database.getFloatingControls()).single;
        expect(control.normalizedX, 0.9);
        expect(control.normalizedY, 0.2);
        expect(control.isVisible, isFalse);
        await database.deleteGesture(gestureId);
        control = (await database.getFloatingControls()).single;
        expect(control.assignedGestureId, isNull);
        await database.deleteFloatingControl(controlId);
        expect(await database.getFloatingControls(), isEmpty);
      },
    );

    test('rejects invalid profile names and point coordinates', () async {
      final now = DateTime(2026, 1, 1);
      expect(
        () => database.createProfile(
          AutomationProfile(
            name: ' ',
            mode: AutomationMode.gaming,
            targetPackageName: '',
            createdAt: now,
            updatedAt: now,
          ),
        ),
        throwsArgumentError,
      );
      expect(
        () => Validators.validateTapPoint(
          const TapPoint(
            profileId: 1,
            normalizedX: 1.1,
            normalizedY: 0.5,
            intervalMs: 500,
            durationMs: 50,
            repeatCount: 1,
            executionOrder: 0,
          ),
        ),
        throwsArgumentError,
      );
    });
  });

  test(
    'upgrades saved gestures created before path recording was added',
    () async {
      final path =
          '${Directory.systemTemp.path}\\pandorax_legacy_${DateTime.now().microsecondsSinceEpoch}.db';
      final legacy = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute('''
            CREATE TABLE saved_gestures (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              profile_id INTEGER NOT NULL,
              name TEXT NOT NULL,
              start_x REAL NOT NULL,
              start_y REAL NOT NULL,
              end_x REAL NOT NULL,
              end_y REAL NOT NULL,
              duration_ms INTEGER NOT NULL
            )
          ''');
            await db.insert('saved_gestures', {
              'profile_id': 1,
              'name': 'Legacy swipe',
              'start_x': 0.5,
              'start_y': 0.8,
              'end_x': 0.5,
              'end_y': 0.2,
              'duration_ms': 400,
            });
          },
        ),
      );
      await legacy.close();
      final upgraded = ProfileDatabase(path: path);
      try {
        final gesture = (await upgraded.getGestures(1)).single;
        expect(gesture.pathPoints, isEmpty);
        expect(gesture.effectivePathPoints, hasLength(2));
        expect(gesture.name, 'Legacy swipe');
      } finally {
        await upgraded.close();
        await File(path).delete();
      }
    },
  );

  group('configuration validation', () {
    test('validates normalized gesture coordinates and duration', () {
      expect(() => Validators.validateGesture(_gesture(1)), returnsNormally);
      expect(
        () => Validators.validateGesture(
          const SavedGesture(
            profileId: 1,
            name: 'Bad swipe',
            startX: 0,
            startY: 0,
            endX: 1.01,
            endY: 1,
            durationMs: 400,
          ),
        ),
        throwsArgumentError,
      );
      expect(
        () => Validators.validateGesture(
          const SavedGesture(
            profileId: 1,
            name: 'Too long',
            startX: 0,
            startY: 0,
            endX: 1,
            endY: 1,
            durationMs: 10001,
          ),
        ),
        throwsArgumentError,
      );
    });

    test('converts normalized coordinates to inclusive display bounds', () {
      expect(
        CoordinateUtils.toPixels(
          normalizedX: 0,
          normalizedY: 1,
          width: 1080,
          height: 2400,
        ),
        const PixelCoordinate(0, 2399),
      );
      expect(
        CoordinateUtils.toPixels(
          normalizedX: 0.5,
          normalizedY: 0.5,
          width: 100,
          height: 200,
        ),
        const PixelCoordinate(50, 100),
      );
      expect(
        () => CoordinateUtils.toPixels(
          normalizedX: 0.5,
          normalizedY: 0.5,
          width: 0,
          height: 200,
        ),
        throwsArgumentError,
      );
    });

    test('zero repetition count is valid for one tap per cycle', () {
      const point = TapPoint(
        profileId: 1,
        normalizedX: 0.5,
        normalizedY: 0.5,
        intervalMs: 500,
        durationMs: 50,
        repeatCount: 0,
        executionOrder: 0,
      );

      Validators.validateTapPoint(point);
      expect(point.repeatCount, 0);
    });
  });
}

TapPoint _point(int profileId) => TapPoint(
  profileId: profileId,
  normalizedX: 0.25,
  normalizedY: 0.75,
  intervalMs: 500,
  durationMs: 50,
  repeatCount: 0,
  executionOrder: 0,
);

SavedGesture _gesture(int profileId) => SavedGesture(
  profileId: profileId,
  name: 'Swipe up',
  startX: 0.5,
  startY: 0.8,
  endX: 0.5,
  endY: 0.2,
  durationMs: 400,
);
