import 'package:flutter/material.dart';
import 'package:pandorax_auto_touch/services/automation_bridge.dart';

class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({super.key});

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen>
    with WidgetsBindingObserver {
  final _bridge = AutomationBridge();
  Future<AutomationPermissionStatus>? _status;
  Object? _error;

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
      _error = null;
      _status = _bridge.getPermissionStatus();
    });
  }

  Future<void> _openSettings(Future<void> Function() open) async {
    try {
      await open();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _openAccessibilitySettings() async {
    final continueToSettings = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Accessibility service disclosure'),
        content: const Text(
          'PandoraX Auto Touch uses Android Accessibility Service to show or '
          'hide its floating control when apps change and, while you run a '
          'session, perform the taps and swipes you configured. It does not '
          'read app-window text or send screen data to PandoraX or others. '
          'Triple-tapping the Social control can optionally capture a '
          'screenshot, saved on this device in Pictures/PandoraX.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (continueToSettings == true) {
      await _openSettings(_bridge.openAccessibilitySettings);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Permission setup')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Review access',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          const Text(
            'Android requires you to enable these permissions yourself. '
            'Gaming automation stays available until you choose Stop. Social '
            'sessions stop automatically after 15 minutes.',
            style: TextStyle(color: Colors.white60, height: 1.45),
          ),
          const SizedBox(height: 20),
          FutureBuilder<AutomationPermissionStatus>(
            future: _status,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Could not check Android permissions: ${snapshot.error}',
                    ),
                  ),
                );
              }
              if (!snapshot.hasData) {
                return const Card(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                );
              }
              final status = snapshot.data!;
              return Column(
                children: [
                  _PermissionCard(
                    icon: Icons.picture_in_picture_alt_outlined,
                    title: 'Display over other apps',
                    description:
                        'Keeps the movable control ball visible over apps where you want to use the profile.',
                    enabled: status.overlay,
                    onPressed: () => _openSettings(_bridge.openOverlaySettings),
                  ),
                  const SizedBox(height: 10),
                  _PermissionCard(
                    icon: Icons.accessibility_new_rounded,
                    title: 'Accessibility service',
                    description:
                        'Performs only the configured taps and swipes. Android displays this service and requires explicit activation here.',
                    enabled: status.accessibility,
                    onPressed: _openAccessibilitySettings,
                  ),
                ],
              );
            },
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              'Could not open Android settings: $_error',
              style: const TextStyle(color: Colors.redAccent),
            ),
          ],
          const SizedBox(height: 18),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: Colors.white54, size: 19),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Gaming taps work across user apps and tabs. They suspend on PandoraX, Home, and system screens, then resume when you return to an app. Gaming stays active until Stop. Tap the ball to pause or resume; double-tap or press and hold for actions. Social sessions are capped at 15 minutes.',
                      style: TextStyle(color: Colors.white60, height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.enabled,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: const Color(0xFFB8F34A)),
              const SizedBox(width: 13),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Icon(
                enabled ? Icons.check_circle : Icons.error_outline,
                color: enabled ? const Color(0xFFB8F34A) : Colors.orangeAccent,
                size: 20,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: const TextStyle(color: Colors.white60, height: 1.4),
          ),
          const SizedBox(height: 8),
          Text(
            enabled ? 'Enabled' : 'Not enabled',
            style: TextStyle(
              color: enabled ? const Color(0xFFB8F34A) : Colors.orangeAccent,
              fontSize: 12,
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton(
              onPressed: onPressed,
              child: Text(enabled ? 'Open settings' : 'Enable in settings'),
            ),
          ),
        ],
      ),
    ),
  );
}
