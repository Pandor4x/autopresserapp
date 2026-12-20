import 'package:flutter/material.dart';
import 'package:pandorax_auto_touch/services/app_preferences.dart';
import 'package:pandorax_auto_touch/screens/privacy_policy_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _preferences = AppPreferences();
  bool? _showShortcuts;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final value = await _preferences.showFloatingShortcuts;
      if (mounted) setState(() => _showShortcuts = value);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _setShortcuts(bool value) async {
    setState(() {
      _showShortcuts = value;
      _error = null;
    });
    try {
      await _preferences.setShowFloatingShortcuts(value);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Preferences',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          Card(
            child: _showShortcuts == null
                ? const Padding(
                    padding: EdgeInsets.all(20),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : SwitchListTile(
                    value: _showShortcuts!,
                    onChanged: _setShortcuts,
                    title: const Text('Show all gestures in ball options'),
                    subtitle: const Text(
                      'When off, only the first saved swipe is available from the ball.',
                      style: TextStyle(color: Colors.white54),
                    ),
                    activeColor: const Color(0xFFB8F34A),
                  ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              'Could not save preference: $_error',
              style: const TextStyle(color: Colors.redAccent),
            ),
          ],
          const SizedBox(height: 22),
          Card(
            child: ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('Privacy Policy'),
              subtitle: const Text('How PandoraX Auto Touch handles data'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => const PrivacyPolicyScreen(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          const Card(
            child: ListTile(
              title: Text('PandoraX Auto Touch'),
              subtitle: Text(
                'Version 1.0.0 · Android foundation',
                style: TextStyle(color: Colors.white54),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
