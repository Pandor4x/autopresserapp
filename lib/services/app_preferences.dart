import 'package:shared_preferences/shared_preferences.dart';

class AppPreferences {
  static const _recentProfileKey = 'recent_profile_id';
  static const _showFloatingShortcutsKey = 'show_floating_shortcuts';

  Future<int?> getRecentProfileId() async {
    return (await SharedPreferences.getInstance()).getInt(_recentProfileKey);
  }

  Future<void> setRecentProfileId(int? id) async {
    final preferences = await SharedPreferences.getInstance();
    if (id == null) {
      await preferences.remove(_recentProfileKey);
    } else {
      await preferences.setInt(_recentProfileKey, id);
    }
  }

  Future<bool> get showFloatingShortcuts async =>
      (await SharedPreferences.getInstance()).getBool(
        _showFloatingShortcutsKey,
      ) ??
      true;

  Future<void> setShowFloatingShortcuts(bool value) async {
    await (await SharedPreferences.getInstance()).setBool(
      _showFloatingShortcutsKey,
      value,
    );
  }
}
