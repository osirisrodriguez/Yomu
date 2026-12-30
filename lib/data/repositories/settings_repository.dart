import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/app_constants.dart';
import '../models/user_settings.dart';

/// Persistencia de los ajustes de usuario.
class SettingsRepository {
  SettingsRepository(this._prefs);

  final SharedPreferences _prefs;

  UserSettings load() {
    final raw = _prefs.getString(AppConstants.prefsSettingsKey);
    if (raw == null) return const UserSettings();
    try {
      return UserSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const UserSettings();
    }
  }

  Future<void> save(UserSettings settings) {
    return _prefs.setString(
      AppConstants.prefsSettingsKey,
      jsonEncode(settings.toJson()),
    );
  }
}
