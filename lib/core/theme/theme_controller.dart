import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide persisted theme controller supporting Light, Dark, and System Default.
class ThemeController extends ChangeNotifier {
  ThemeController({ThemeMode initialMode = ThemeMode.system})
      : _themeMode = initialMode;

  static const String _prefsKey = 'intellicareer_theme_mode';

  /// Shared instance used across the running IntelliCareer application.
  static final ThemeController instance = ThemeController();

  ThemeMode _themeMode;
  ThemeMode get themeMode => _themeMode;

  /// Loads the persisted [ThemeMode] from local storage (defaults to System).
  Future<void> loadSavedTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      final parsed = _fromStorageValue(raw);
      if (parsed != _themeMode) {
        _themeMode = parsed;
        notifyListeners();
      }
    } catch (_) {
      // Retain current theme mode if local preferences are unavailable.
    }
  }

  /// Updates the active [ThemeMode], notifies the entire app immediately,
  /// and persists the selection for future sessions.
  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode != mode) {
      _themeMode = mode;
      notifyListeners();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, _toStorageValue(mode));
    } catch (_) {
      // Ignore storage write failures without reverting the active UI theme.
    }
  }

  static String _toStorageValue(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
  }

  static ThemeMode _fromStorageValue(String? raw) {
    return switch (raw) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }
}
