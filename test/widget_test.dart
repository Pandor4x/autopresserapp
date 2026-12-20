import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pandorax_auto_touch/models/automation_profile.dart';
import 'package:pandorax_auto_touch/screens/dashboard_screen.dart';
import 'package:pandorax_auto_touch/screens/profile_detail_screen.dart';
import 'package:pandorax_auto_touch/screens/privacy_policy_screen.dart';
import 'package:pandorax_auto_touch/services/profile_database.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  sqflite.databaseFactory = databaseFactoryFfi;

  testWidgets('privacy policy displays its data practices and contact', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: PrivacyPolicyScreen()));

    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(
      find.text('Accessibility service and screen activity'),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.textContaining('justin.carl.anonuevo.moslares@gmail.com'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Retention and deletion'), findsOneWidget);
    expect(
      find.textContaining('justin.carl.anonuevo.moslares@gmail.com'),
      findsOneWidget,
    );
  });

  testWidgets('dashboard reports stopped when no session is active', (
    tester,
  ) async {
    final database = ProfileDatabase(path: inMemoryDatabasePath);
    addTearDown(database.close);
    await tester.runAsync(() => database.getProfiles());

    await tester.pumpWidget(
      MaterialApp(home: DashboardScreen(database: database)),
    );
    await tester.runAsync(() => database.getProfiles());
    await tester.pump();

    expect(find.text('Stopped'), findsOneWidget);
    expect(find.text('Running'), findsNothing);
  });

  testWidgets(
    'captured Gaming point saves on resume without opening a dialog',
    (tester) async {
      final database = ProfileDatabase(path: inMemoryDatabasePath);
      addTearDown(database.close);
      final now = DateTime.now();
      final profileId = await tester.runAsync(
        () => database.createProfile(
          AutomationProfile(
            name: 'Gaming test',
            mode: AutomationMode.gaming,
            targetPackageName: 'com.example.game',
            createdAt: now,
            updatedAt: now,
          ),
        ),
      );
      final profile = await tester.runAsync(
        () => database.getProfile(profileId!),
      );
      expect(profile, isNotNull);

      var pointConsumed = false;
      const channel = MethodChannel('com.pandorax.auto_touch/automation');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'consumeCapturedTapPoints') {
              if (pointConsumed) return [];
              pointConsumed = true;
              return [
                {'x': 0.25, 'y': 0.75},
              ];
            }
            if (call.method == 'updateTapPoints') return null;
            fail('Unexpected automation method: ${call.method}');
          });
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ProfileDetailScreen(profile: profile!, database: database),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      final points = await tester.runAsync(
        () => database.getTapPoints(profileId!),
      );
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(AlertDialog), findsNothing);
      expect(points, hasLength(1));
      expect(points!.single.normalizedX, 0.25);
      expect(points.single.normalizedY, 0.75);
    },
  );
}
