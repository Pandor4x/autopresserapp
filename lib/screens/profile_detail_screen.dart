import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pandorax_auto_touch/models/automation_profile.dart';
import 'package:pandorax_auto_touch/models/saved_gesture.dart';
import 'package:pandorax_auto_touch/models/tap_point.dart';
import 'package:pandorax_auto_touch/screens/gesture_editor_screen.dart';
import 'package:pandorax_auto_touch/screens/permissions_screen.dart';
import 'package:pandorax_auto_touch/services/app_preferences.dart';
import 'package:pandorax_auto_touch/services/automation_bridge.dart';
import 'package:pandorax_auto_touch/services/profile_database.dart';
import 'package:pandorax_auto_touch/utils/validators.dart';
import 'package:pandorax_auto_touch/widgets/gesture_preview.dart';

class ProfileDetailScreen extends StatefulWidget {
  const ProfileDetailScreen({
    super.key,
    required this.profile,
    required this.database,
  });

  final AutomationProfile profile;
  final ProfileDatabase database;

  @override
  State<ProfileDetailScreen> createState() => _ProfileDetailScreenState();
}

class _ProfileDetailScreenState extends State<ProfileDetailScreen>
    with WidgetsBindingObserver {
  final _automation = AutomationBridge();
  late AutomationProfile _profile;
  late Future<List<TapPoint>> _pointsFuture;
  late Future<List<SavedGesture>> _gesturesFuture;
  bool _isSyncingCapturedPoints = false;

  bool get _isGaming => _profile.mode == AutomationMode.gaming;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _profile = widget.profile;
    _reload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isGaming) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncCapturedTapPoints();
      });
    }
  }

  Future<void> _syncCapturedTapPoints() async {
    if (_isSyncingCapturedPoints) return;
    final profileId = _profile.id;
    if (profileId == null) return;
    _isSyncingCapturedPoints = true;
    try {
      final captured = await _automation.consumeCapturedTapPoints(profileId);
      if (captured.isEmpty) return;
      var executionOrder = (await widget.database.getTapPoints(
        profileId,
      )).length;
      TapPoint? lastCreated;
      for (var index = 0; index < captured.length; index++) {
        final point = captured[index];
        final pointId = await widget.database.createTapPoint(
          TapPoint(
            profileId: profileId,
            normalizedX: (point['x']! as num).toDouble(),
            normalizedY: (point['y']! as num).toDouble(),
            intervalMs: 500,
            durationMs: 50,
            repeatCount: 1,
            executionOrder: executionOrder++,
          ),
        );
        lastCreated = TapPoint(
          id: pointId,
          profileId: profileId,
          normalizedX: (point['x']! as num).toDouble(),
          normalizedY: (point['y']! as num).toDouble(),
          intervalMs: 500,
          durationMs: 50,
          repeatCount: 1,
          executionOrder: executionOrder - 1,
        );
      }
      await _syncActiveTapPoints();
      if (!mounted) return;
      setState(_reload);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${captured.length} tap point(s) saved with default settings.',
          ),
          action: lastCreated == null
              ? null
              : SnackBarAction(
                  label: 'SETTINGS',
                  onPressed: () => _addTapPoint(lastCreated),
                ),
        ),
      );
    } catch (error) {
      if (mounted) _showError('Could not save tap points: $error');
    } finally {
      _isSyncingCapturedPoints = false;
    }
  }

  void _reload() {
    final id = _profile.id!;
    _pointsFuture = widget.database.getTapPoints(id);
    _gesturesFuture = widget.database.getGestures(id);
  }

  Future<void> _saveProfileName(String value) async {
    final updated = _profile.copyWith(
      name: value.trim(),
      updatedAt: DateTime.now(),
    );
    Validators.validateName(updated.name);
    await widget.database.updateProfile(updated);
    if (mounted) setState(() => _profile = updated);
  }

  Future<void> _selectGame() async {
    try {
      final apps = await _automation.getLaunchableApps();
      if (!mounted) return;
      final controller = TextEditingController();
      final selected = await showDialog<AutomationApp>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setDialogState) {
            final query = controller.text.trim().toLowerCase();
            final filtered = apps
                .where(
                  (app) =>
                      app.label.toLowerCase().contains(query) ||
                      app.packageName.toLowerCase().contains(query),
                )
                .toList(growable: false);
            return AlertDialog(
              title: const Text('Choose a game or app'),
              content: SizedBox(
                width: 420,
                height: 480,
                child: Column(
                  children: [
                    TextField(
                      controller: controller,
                      onChanged: (_) => setDialogState(() {}),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        hintText: 'Search installed apps',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: filtered.isEmpty
                          ? const Center(child: Text('No matching apps.'))
                          : ListView.builder(
                              itemCount: filtered.length,
                              itemBuilder: (context, index) {
                                final app = filtered[index];
                                return ListTile(
                                  title: Text(app.label),
                                  subtitle: Text(app.packageName),
                                  onTap: () => Navigator.pop(context, app),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
              ],
            );
          },
        ),
      );
      controller.dispose();
      if (selected == null || !mounted) return;
      final updated = _profile.copyWith(
        targetPackageName: selected.packageName,
        updatedAt: DateTime.now(),
      );
      await widget.database.updateProfile(updated);
      if (mounted) setState(() => _profile = updated);
    } catch (error) {
      if (mounted) _showError('Could not list installed apps: $error');
    }
  }

  Future<void> _startAutomation({bool setupOnly = false}) async {
    if (_isGaming && _profile.targetPackageName.isEmpty) {
      _showError('Choose an app to open before starting.');
      return;
    }
    try {
      final points = _isGaming
          ? await widget.database.getTapPoints(_profile.id!)
          : const <TapPoint>[];
      final gestures = _isGaming
          ? const <SavedGesture>[]
          : await widget.database.getGestures(_profile.id!);
      if (!_isGaming && gestures.isEmpty) {
        _showError('Add at least one swipe gesture before starting.');
        return;
      }
      final permissions = await _automation.getPermissionStatus();
      if (!permissions.allGranted) {
        if (!mounted) return;
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(builder: (_) => const PermissionsScreen()),
        );
        return;
      }
      await _automation.startAutomation(
        profile: _profile,
        tapPoints: points,
        gestures: gestures,
        showFloatingShortcuts: await AppPreferences().showFloatingShortcuts,
        setupOnly: setupOnly,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              setupOnly
                  ? 'App opened. Tap once to save a point. Add more from the PX menu, then single-tap PX to run them.'
                  : _isGaming
                  ? 'App opened. Tap the PandoraX ball to start or pause; tap again to resume. Double-tap or press and hold for options.'
                  : 'Universal Social controls are ready. Open any app to use them.',
            ),
          ),
        );
      }
    } on PlatformException catch (error) {
      if (mounted) {
        _showError(error.message ?? 'Android could not start automation.');
      }
    } catch (error) {
      if (mounted) _showError('Could not start automation: $error');
    }
  }

  Future<void> _duplicateProfile() async {
    try {
      final id = await widget.database.duplicateProfile(_profile);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Created profile copy #$id.')));
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted) _showError('Could not duplicate profile: $error');
    }
  }

  Future<void> _deleteProfile() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete profile?'),
        content: const Text(
          'This also deletes all tap points or gestures in this profile.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.database.deleteProfile(_profile.id!);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) _showError('Could not delete profile: $error');
    }
  }

  Future<void> _addTapPoint([TapPoint? existing]) async {
    if (existing == null) {
      await _startAutomation(setupOnly: true);
      return;
    }
    if (!mounted) return;
    final values = await _showValueDialog(
      title: 'Edit tap point',
      labels: const [
        'Interval (ms)',
        'Tap duration (ms)',
        'Repeat count (0 = once per cycle)',
        'Execution order',
      ],
      initial: [
        '${existing.intervalMs}',
        '${existing.durationMs}',
        '${existing.repeatCount}',
        '${existing.executionOrder}',
      ],
    );
    if (values == null) return;
    try {
      final point = TapPoint(
        id: existing.id,
        profileId: _profile.id!,
        normalizedX: existing.normalizedX,
        normalizedY: existing.normalizedY,
        intervalMs: int.parse(values[0]),
        durationMs: int.parse(values[1]),
        repeatCount: int.parse(values[2]),
        executionOrder: int.parse(values[3]),
      );
      await widget.database.updateTapPoint(point);
      await _syncActiveTapPoints();
      if (mounted) setState(_reload);
    } catch (error) {
      if (mounted) _showError('Invalid tap point: $error');
    }
  }

  Future<void> _addGesture([SavedGesture? existing]) async {
    final gesture = await Navigator.of(context).push<SavedGesture>(
      MaterialPageRoute<SavedGesture>(
        builder: (_) =>
            GestureEditorScreen(profileId: _profile.id!, existing: existing),
      ),
    );
    if (gesture == null || !mounted) return;
    try {
      if (existing == null) {
        await widget.database.createGesture(gesture);
      } else {
        await widget.database.updateGesture(gesture);
      }
      if (mounted) setState(_reload);
    } catch (error) {
      if (mounted) _showError('Invalid gesture: $error');
    }
  }

  Future<List<String>?> _showValueDialog({
    required String title,
    required List<String> labels,
    required List<String> initial,
  }) async {
    final controllers = initial
        .map((value) => TextEditingController(text: value))
        .toList();
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<List<String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 380,
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ...List.generate(labels.length, (index) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: TextFormField(
                        controller: controllers[index],
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(labelText: labels[index]),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Required';
                          }
                          if (int.tryParse(value.trim()) == null) {
                            return 'Enter a whole number';
                          }
                          return null;
                        },
                      ),
                    );
                  }),
                ],
              ),
            ),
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
                Navigator.pop(
                  context,
                  controllers
                      .map((controller) => controller.text.trim())
                      .toList(),
                );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    for (final controller in controllers) {
      controller.dispose();
    }
    return result;
  }

  Future<void> _deleteItem(
    String label,
    Future<void> Function() deletion,
  ) async {
    try {
      await deletion();
      if (label == 'tap point') await _syncActiveTapPoints();
      if (mounted) setState(_reload);
    } catch (error) {
      if (mounted) _showError('Could not delete $label: $error');
    }
  }

  Future<void> _syncActiveTapPoints() async {
    final profileId = _profile.id;
    if (profileId == null || !_isGaming) return;
    await _automation.updateActiveTapPoints(
      profileId: profileId,
      tapPoints: await widget.database.getTapPoints(profileId),
    );
  }

  Future<void> _duplicateGesture(SavedGesture gesture) async {
    try {
      await widget.database.duplicateGesture(gesture);
      if (mounted) setState(_reload);
    } catch (error) {
      if (mounted) _showError('Could not duplicate gesture: $error');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_profile.name),
        actions: [
          PopupMenuButton<String>(
            onSelected: (action) {
              if (action == 'rename') _rename();
              if (action == 'duplicate') _duplicateProfile();
              if (action == 'delete') _deleteProfile();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('Rename')),
              PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _isGaming
            ? () => _startAutomation(setupOnly: true)
            : _addGesture,
        icon: Icon(_isGaming ? Icons.add_location_alt_outlined : Icons.add),
        label: Text(_isGaming ? 'Add point in app' : 'Add gesture'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
        children: [
          if (_isGaming) ...[
            Card(
              child: ListTile(
                onTap: _selectGame,
                leading: const Icon(
                  Icons.sports_esports_rounded,
                  color: Color(0xFFB8F34A),
                ),
                title: Text(
                  _profile.targetPackageName.isEmpty
                      ? 'Choose initial app'
                      : _profile.targetPackageName,
                ),
                subtitle: const Text(
                  'Tap points run across apps after this app opens.',
                  style: TextStyle(color: Colors.white54),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _startAutomation(setupOnly: true),
                icon: const Icon(Icons.add_location_alt_outlined),
                label: const Text('1. Add one point in app'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _startAutomation,
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('2. Open initial app and controller'),
              ),
            ),
            const SizedBox(height: 10),
            const Card(
              child: Padding(
                padding: EdgeInsets.all(15),
                child: Text(
                  'Open the selected app with either step. Tap once to save a '
                  'point with default settings. Double-tap or press and hold PX in any app and '
                  'choose point setup to add another. Single-tap PX to start '
                  'all saved points; single-tap again to pause or resume. '
                  'All assigned points cycle in saved order until you '
                  'single-tap again to pause. Repeat count 0 runs that point '
                  'once per cycle, then advances to the next point. '
                  'Press and hold for setup and Stop options. Taps use the same '
                  'screen positions across apps and tabs, but suspend on '
                  'PandoraX, Home, and system screens; they resume when you '
                  'return to an app.',
                  style: TextStyle(color: Colors.white60, height: 1.4),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ] else ...[
            const Card(
              child: ListTile(
                leading: Icon(Icons.swipe_rounded, color: Color(0xFFB8F34A)),
                title: Text('Universal Social controls'),
                subtitle: Text(
                  'Use saved gestures in any user app.',
                  style: TextStyle(color: Colors.white54),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _startAutomation,
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Start Social controls'),
              ),
            ),
          ],
          const SizedBox(height: 20),
          Text(
            _isGaming ? 'GAME TAP POINTS' : 'SOCIAL GESTURES',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Colors.white54,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          if (_isGaming)
            FutureBuilder<List<TapPoint>>(
              future: _pointsFuture,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return _ContentError(error: snapshot.error!);
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.data!.isEmpty) {
                  return const _EmptyItems(label: 'No tap points configured.');
                }
                return Column(
                  children: snapshot.data!
                      .map(
                        (point) => _TapPointTile(
                          point: point,
                          onEdit: () => _addTapPoint(point),
                          onDelete: () => _deleteItem(
                            'tap point',
                            () => widget.database.deleteTapPoint(point.id!),
                          ),
                        ),
                      )
                      .toList(),
                );
              },
            )
          else
            FutureBuilder<List<SavedGesture>>(
              future: _gesturesFuture,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return _ContentError(error: snapshot.error!);
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.data!.isEmpty) {
                  return const _EmptyItems(label: 'No gestures configured.');
                }
                return Column(
                  children: snapshot.data!
                      .map(
                        (gesture) => _GestureTile(
                          gesture: gesture,
                          onEdit: () => _addGesture(gesture),
                          onDuplicate: () => _duplicateGesture(gesture),
                          onDelete: () => _deleteItem(
                            'gesture',
                            () => widget.database.deleteGesture(gesture.id!),
                          ),
                        ),
                      )
                      .toList(),
                );
              },
            ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Text(
                _isGaming
                    ? 'Gaming taps work across apps and tabs. They pause outside apps, resume when an app returns, and stop only when you choose Stop. Tap PX to start or pause/resume; double-tap or press and hold for setup and Stop options.'
                    : 'Social controls work across apps. Single-tap the ball to run a swipe, double-tap for gesture options, and triple-tap to save a screenshot.',
                style: const TextStyle(color: Colors.white60, height: 1.4),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _rename() async {
    final controller = TextEditingController(text: _profile.name);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename profile'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 80,
          decoration: const InputDecoration(labelText: 'Profile name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    try {
      await _saveProfileName(value);
    } catch (error) {
      if (mounted) _showError('Could not rename profile: $error');
    }
  }
}

class _TapPointTile extends StatelessWidget {
  const _TapPointTile({
    required this.point,
    required this.onEdit,
    required this.onDelete,
  });

  final TapPoint point;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 9),
    child: ListTile(
      onTap: onEdit,
      leading: CircleAvatar(
        radius: 17,
        backgroundColor: const Color(0xFF282E24),
        child: Text(
          '${point.executionOrder + 1}',
          style: const TextStyle(color: Color(0xFFB8F34A)),
        ),
      ),
      title: Text('Tap point ${point.executionOrder + 1}'),
      subtitle: Text(
        '${point.intervalMs} ms interval · ${point.repeatCount == 0 ? 'Once per cycle' : '${point.repeatCount} reps'}',
        style: const TextStyle(color: Colors.white54),
      ),
      trailing: IconButton(
        tooltip: 'Delete tap point',
        onPressed: onDelete,
        icon: const Icon(Icons.delete_outline, color: Colors.white54),
      ),
    ),
  );
}

class _GestureTile extends StatelessWidget {
  const _GestureTile({
    required this.gesture,
    required this.onEdit,
    required this.onDuplicate,
    required this.onDelete,
  });

  final SavedGesture gesture;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 9),
    child: ListTile(
      onTap: onEdit,
      leading: SizedBox(
        width: 40,
        height: 36,
        child: CustomPaint(
          painter: GesturePreviewPainter(
            startX: gesture.startX,
            startY: gesture.startY,
            endX: gesture.endX,
            endY: gesture.endY,
            pathPoints: gesture.effectivePathPoints,
          ),
        ),
      ),
      title: Text(gesture.name),
      subtitle: Text(
        'Drawn path · ${gesture.durationMs} ms · '
        '${gesture.effectivePathPoints.length} path points',
        style: const TextStyle(color: Colors.white54),
      ),
      trailing: PopupMenuButton<String>(
        onSelected: (action) {
          if (action == 'edit') onEdit();
          if (action == 'duplicate') onDuplicate();
          if (action == 'delete') onDelete();
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: Text('Edit')),
          PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
          PopupMenuItem(value: 'delete', child: Text('Delete')),
        ],
      ),
    ),
  );
}

class _EmptyItems extends StatelessWidget {
  const _EmptyItems({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Center(
        child: Text(label, style: const TextStyle(color: Colors.white54)),
      ),
    ),
  );
}

class _ContentError extends StatelessWidget {
  const _ContentError({required this.error});

  final Object error;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Text('Could not load configuration: $error'),
    ),
  );
}
