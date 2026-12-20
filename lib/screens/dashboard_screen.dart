import 'package:flutter/material.dart';
import 'package:pandorax_auto_touch/models/automation_profile.dart';
import 'package:pandorax_auto_touch/screens/mode_setup_screen.dart';
import 'package:pandorax_auto_touch/screens/permissions_screen.dart';
import 'package:pandorax_auto_touch/screens/profile_detail_screen.dart';
import 'package:pandorax_auto_touch/screens/settings_screen.dart';
import 'package:pandorax_auto_touch/services/automation_bridge.dart';
import 'package:pandorax_auto_touch/services/app_preferences.dart';
import 'package:pandorax_auto_touch/services/profile_database.dart';
import 'package:pandorax_auto_touch/widgets/mode_card.dart';
import 'package:pandorax_auto_touch/widgets/status_indicator.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.database});

  final ProfileDatabase database;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _preferences = AppPreferences();
  late Future<List<AutomationProfile>> _profilesFuture;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _profilesFuture = widget.database.getProfiles();
  }

  Future<void> _openMode(AutomationMode mode) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ModeSetupScreen(mode: mode, database: widget.database),
      ),
    );
    if (mounted) setState(_reload);
  }

  Future<void> _openProfile(AutomationProfile profile) async {
    try {
      await _preferences.setRecentProfileId(profile.id);
      await widget.database.updateProfile(
        profile.copyWith(updatedAt: DateTime.now()),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update recent profile: $error')),
        );
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            ProfileDetailScreen(profile: profile, database: widget.database),
      ),
    );
    if (mounted) setState(_reload);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: const Text(
          'PANDORAX',
          style: TextStyle(
            letterSpacing: 2.2,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Settings',
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
            icon: const Icon(Icons.tune_rounded),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<List<AutomationProfile>>(
          future: _profilesFuture,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _LoadError(
                error: snapshot.error!,
                onRetry: () => setState(_reload),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final profiles = snapshot.data!;
            final gamingCount = profiles
                .where((p) => p.mode == AutomationMode.gaming)
                .length;
            final socialCount = profiles.length - gamingCount;
            return RefreshIndicator(
              onRefresh: () async => setState(_reload),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
                children: [
                  Text(
                    'Auto Touch',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Configure touch profiles for your apps.',
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: Colors.white60),
                  ),
                  const SizedBox(height: 22),
                  _AutomationStatusCard(
                    onPermissionsTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => const PermissionsScreen(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'MODES',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Colors.white54,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 188,
                    child: Row(
                      children: [
                        Expanded(
                          child: ModeCard(
                            title: 'Gaming',
                            description: 'Configure sequential tap points.',
                            icon: Icons.sports_esports_outlined,
                            profileCount: gamingCount,
                            onTap: () => _openMode(AutomationMode.gaming),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ModeCard(
                            title: 'Social',
                            description: 'Save swipe gesture shortcuts.',
                            icon: Icons.swipe_rounded,
                            profileCount: socialCount,
                            onTap: () => _openMode(AutomationMode.social),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 26),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'SAVED PROFILES',
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: Colors.white54,
                                letterSpacing: 1.2,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      TextButton(
                        onPressed: () => _openMode(AutomationMode.gaming),
                        child: const Text('Create'),
                      ),
                    ],
                  ),
                  if (profiles.isEmpty)
                    const _EmptyProfiles()
                  else
                    ...profiles
                        .take(8)
                        .map(
                          (profile) => _ProfileTile(
                            profile: profile,
                            onTap: () => _openProfile(profile),
                          ),
                        ),
                  const SizedBox(height: 20),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _AutomationStatusCard extends StatefulWidget {
  const _AutomationStatusCard({required this.onPermissionsTap});

  final VoidCallback onPermissionsTap;

  @override
  State<_AutomationStatusCard> createState() => _AutomationStatusCardState();
}

class _AutomationStatusCardState extends State<_AutomationStatusCard>
    with WidgetsBindingObserver {
  final _bridge = AutomationBridge();
  Future<bool>? _running;
  Future<AutomationPermissionStatus>? _permissions;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() {
    setState(() {
      _running = _bridge.automationRunning;
      _permissions = _bridge.getPermissionStatus();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FutureBuilder<bool>(
              future: _running,
              builder: (context, snapshot) => StatusIndicator(
                label: snapshot.data == true
                    ? 'Running'
                    : snapshot.hasError
                    ? 'Status unavailable'
                    : 'Stopped',
              ),
            ),
            const SizedBox(height: 10),
            FutureBuilder<AutomationPermissionStatus>(
              future: _permissions,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Text(
                    'Could not check permissions: ${snapshot.error}',
                    style: const TextStyle(
                      color: Colors.orangeAccent,
                      fontSize: 13,
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Text(
                    'Checking Android permission status…',
                    style: TextStyle(color: Colors.white60, fontSize: 13),
                  );
                }
                final status = snapshot.data!;
                return Text(
                  status.allGranted
                      ? 'Permissions ready. Start a saved profile to run it.'
                      : 'Enable required Android permissions to run a profile.',
                  style: const TextStyle(color: Colors.white60, fontSize: 13),
                );
              },
            ),
            const SizedBox(height: 15),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: widget.onPermissionsTap,
                icon: const Icon(Icons.shield_outlined, size: 18),
                label: const Text('Permission setup'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({required this.profile, required this.onTap});

  final AutomationProfile profile;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 9),
      child: ListTile(
        onTap: onTap,
        leading: Icon(
          profile.mode == AutomationMode.gaming
              ? Icons.sports_esports_outlined
              : Icons.swipe_rounded,
          color: const Color(0xFFB8F34A),
        ),
        title: Text(profile.name),
        subtitle: Text(
          profile.mode == AutomationMode.gaming &&
                  profile.targetPackageName.isNotEmpty
              ? '${modeLabel(profile.mode)} · ${profile.targetPackageName}'
              : profile.mode == AutomationMode.gaming
              ? '${modeLabel(profile.mode)} · Choose an app'
              : '${modeLabel(profile.mode)} · Universal controls',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white54),
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}

class _EmptyProfiles extends StatelessWidget {
  const _EmptyProfiles();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 18),
        child: Column(
          children: [
            const Icon(Icons.layers_outlined, color: Colors.white38, size: 28),
            const SizedBox(height: 10),
            Text(
              'No profiles yet',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            const Text(
              'Create a profile to begin setting up a mode.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white54),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, color: Colors.redAccent, size: 32),
          const SizedBox(height: 12),
          const Text('Could not load saved profiles.'),
          const SizedBox(height: 5),
          Text(
            '$error',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 14),
          OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}
