import 'package:flutter/material.dart';
import 'package:pandorax_auto_touch/models/automation_profile.dart';
import 'package:pandorax_auto_touch/screens/profile_detail_screen.dart';
import 'package:pandorax_auto_touch/services/profile_database.dart';
import 'package:pandorax_auto_touch/widgets/mode_card.dart';

class ModeSetupScreen extends StatefulWidget {
  const ModeSetupScreen({
    super.key,
    required this.mode,
    required this.database,
  });

  final AutomationMode mode;
  final ProfileDatabase database;

  @override
  State<ModeSetupScreen> createState() => _ModeSetupScreenState();
}

class _ModeSetupScreenState extends State<ModeSetupScreen> {
  late Future<List<AutomationProfile>> _profilesFuture;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _profilesFuture = widget.database.getProfiles(mode: widget.mode);
  }

  Future<void> _createProfile() async {
    final nameController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('New ${modeLabel(widget.mode)} profile'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameController,
                autofocus: true,
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'Profile name'),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Enter a profile name.';
                  }
                  if (value.trim().length > 80) {
                    return 'Use 80 characters or fewer.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 8),
              const Text(
                'Profiles are saved on this device. '
                'Gaming points run across apps after you open an initial app; Social gestures work across apps.',
                style: TextStyle(color: Colors.white54),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(context, nameController.text.trim());
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    nameController.dispose();
    if (result == null || !mounted) return;
    final now = DateTime.now();
    try {
      final id = await widget.database.createProfile(
        AutomationProfile(
          name: result,
          mode: widget.mode,
          targetPackageName: '',
          createdAt: now,
          updatedAt: now,
        ),
      );
      if (!mounted) return;
      final profile = await widget.database.getProfile(id);
      if (!mounted) return;
      if (profile == null) {
        throw StateError('Created profile could not be read.');
      }
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) =>
              ProfileDetailScreen(profile: profile, database: widget.database),
        ),
      );
      if (mounted) setState(_reload);
    } on ArgumentError catch (error) {
      if (mounted) _showError(error.message.toString());
    } catch (error) {
      if (mounted) _showError('Could not create profile: $error');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final isGaming = widget.mode == AutomationMode.gaming;
    return Scaffold(
      appBar: AppBar(title: Text(modeLabel(widget.mode))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createProfile,
        icon: const Icon(Icons.add),
        label: const Text('New profile'),
      ),
      body: FutureBuilder<List<AutomationProfile>>(
        future: _profilesFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Could not load profiles: ${snapshot.error}'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final profiles = snapshot.data!;
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 96),
            children: [
              Text(
                isGaming ? 'Tap point profiles' : 'Saved swipe gestures',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                isGaming
                    ? 'Create a profile and define its ordered tap points.'
                    : 'Keep reusable swipe configurations grouped by app.',
                style: const TextStyle(color: Colors.white60),
              ),
              const SizedBox(height: 22),
              if (profiles.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      children: [
                        Icon(
                          isGaming
                              ? Icons.touch_app_outlined
                              : Icons.swipe_rounded,
                          color: const Color(0xFFB8F34A),
                          size: 30,
                        ),
                        const SizedBox(height: 12),
                        const Text('Nothing saved here yet'),
                        const SizedBox(height: 5),
                        const Text(
                          'Create your first profile to start configuring.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white54),
                        ),
                        const SizedBox(height: 14),
                        OutlinedButton(
                          onPressed: _createProfile,
                          child: const Text('Create profile'),
                        ),
                      ],
                    ),
                  ),
                )
              else
                ...profiles.map(
                  (profile) => Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      onTap: () async {
                        await Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => ProfileDetailScreen(
                              profile: profile,
                              database: widget.database,
                            ),
                          ),
                        );
                        if (mounted) setState(_reload);
                      },
                      leading: const Icon(
                        Icons.folder_open_outlined,
                        color: Color(0xFFB8F34A),
                      ),
                      title: Text(profile.name),
                      subtitle: Text(
                        isGaming
                            ? profile.targetPackageName.isEmpty
                                  ? 'Choose an app'
                                  : profile.targetPackageName
                            : 'Universal controls',
                        style: const TextStyle(color: Colors.white54),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              const _NativePhaseNotice(),
            ],
          );
        },
      ),
    );
  }
}

class _NativePhaseNotice extends StatelessWidget {
  const _NativePhaseNotice();

  @override
  Widget build(BuildContext context) => const Card(
    child: Padding(
      padding: EdgeInsets.all(15),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: Colors.white54, size: 19),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Profiles are saved on this device. Enable Android permissions, '
              'then start a session and open any app to use its controls.',
              style: TextStyle(color: Colors.white60, height: 1.4),
            ),
          ),
        ],
      ),
    ),
  );
}
