import 'package:flutter/material.dart';
import 'package:pandorax_auto_touch/screens/dashboard_screen.dart';
import 'package:pandorax_auto_touch/services/profile_database.dart';
import 'package:pandorax_auto_touch/theme/app_theme.dart';

class PandoraXApp extends StatelessWidget {
  const PandoraXApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PandoraX Auto Touch',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: DashboardScreen(database: ProfileDatabase.instance),
    );
  }
}
