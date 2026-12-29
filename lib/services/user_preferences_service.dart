import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/theme_controller.dart';

/// User-scoped notification preferences stored locally (SharedPreferences) and
/// synced to the authenticated user's own `users/{uid}` Firestore document when
/// Firebase is connected.
class NotificationPreferences {
  const NotificationPreferences({
    this.enabled = true,
    this.placementAnnouncements = true,
    this.assessmentReminders = true,
    this.roleUpdates = true,
    this.importantUpdates = true,
  });

  final bool enabled;
  final bool placementAnnouncements;
  final bool assessmentReminders;
  final bool roleUpdates;
  final bool importantUpdates;

  NotificationPreferences copyWith({
    bool? enabled,
    bool? placementAnnouncements,
    bool? assessmentReminders,
    bool? roleUpdates,
    bool? importantUpdates,
  }) {
    return NotificationPreferences(
      enabled: enabled ?? this.enabled,
      placementAnnouncements:
          placementAnnouncements ?? this.placementAnnouncements,
      assessmentReminders: assessmentReminders ?? this.assessmentReminders,
      roleUpdates: roleUpdates ?? this.roleUpdates,
      importantUpdates: importantUpdates ?? this.importantUpdates,
    );
  }

  Map<String, dynamic> toMap() => {
        'enabled': enabled,
        'placementAnnouncements': placementAnnouncements,
        'assessmentReminders': assessmentReminders,
        'roleUpdates': roleUpdates,
        'importantUpdates': importantUpdates,
      };

  factory NotificationPreferences.fromMap(Map<String, dynamic> map) {
    return NotificationPreferences(
      enabled: map['enabled'] is bool ? map['enabled'] as bool : true,
      placementAnnouncements: map['placementAnnouncements'] is bool
          ? map['placementAnnouncements'] as bool
          : true,
      assessmentReminders: map['assessmentReminders'] is bool
          ? map['assessmentReminders'] as bool
          : true,
      roleUpdates:
          map['roleUpdates'] is bool ? map['roleUpdates'] as bool : true,
      importantUpdates: map['importantUpdates'] is bool
          ? map['importantUpdates'] as bool
          : true,
    );
  }
}

/// Manages persisted user preferences (theme mode + notification preferences)
/// across sessions and devices using SharedPreferences and Cloud Firestore.
class UserPreferencesService extends ChangeNotifier {
  UserPreferencesService();

  static final UserPreferencesService instance = UserPreferencesService();

  static String _notifKey(String uid) => 'intellicareer_notif_prefs_$uid';
  static String _themeKey(String uid) => 'intellicareer_theme_mode_$uid';

  String? _loadedUid;
  final Map<String, NotificationPreferences> _prefsByUid = {};

  NotificationPreferences preferencesFor(String uid) {
    return _prefsByUid[uid] ?? const NotificationPreferences();
  }

  /// Loads saved notification and theme preferences for [uid] from local storage
  /// and Cloud Firestore (when [isFirebaseReady] is true).
  Future<void> loadForUser(
    String uid, {
    required bool isFirebaseReady,
    ThemeController? themeController,
  }) async {
    if (uid.trim().isEmpty) return;
    _loadedUid = uid;
    final activeTheme = themeController ?? ThemeController.instance;

    // 1. Read local cache immediately for instant UI responsiveness.
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawNotif = prefs.getString(_notifKey(uid));
      if (rawNotif != null && rawNotif.isNotEmpty) {
        final decoded = jsonDecode(rawNotif);
        if (decoded is Map<String, dynamic>) {
          _prefsByUid[uid] = NotificationPreferences.fromMap(decoded);
        }
      }
      final rawTheme = prefs.getString(_themeKey(uid));
      if (rawTheme != null) {
        await activeTheme.setThemeMode(_parseThemeMode(rawTheme));
      }
    } catch (_) {
      // Fall back to defaults / Firestore values.
    }

    // 2. Sync from Firestore owner document if Firebase is active.
    if (isFirebaseReady) {
      try {
        final doc = await FirebaseFirestore.instance
            .collection(AppConstants.usersCollection)
            .doc(uid)
            .get();
        final data = doc.data();
        if (data != null) {
          final remoteNotif = data['notificationPreferences'];
          if (remoteNotif is Map<String, dynamic>) {
            final parsed = NotificationPreferences.fromMap(remoteNotif);
            _prefsByUid[uid] = parsed;
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_notifKey(uid), jsonEncode(parsed.toMap()));
          }
          final remoteTheme = data['themePreference'];
          if (remoteTheme is String && remoteTheme.isNotEmpty) {
            final mode = _parseThemeMode(remoteTheme);
            await activeTheme.setThemeMode(mode);
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_themeKey(uid), remoteTheme);
          }
        }
      } catch (_) {
        // Keep local preference cache if Firestore sync is unavailable.
      }
    }

    notifyListeners();
  }

  /// Ensures preferences are loaded once when a user session opens.
  void ensureLoadedForUser(
    String uid, {
    required bool isFirebaseReady,
    ThemeController? themeController,
  }) {
    if (_loadedUid == uid) return;
    loadForUser(
      uid,
      isFirebaseReady: isFirebaseReady,
      themeController: themeController,
    );
  }

  /// Clears the cached loaded-user marker on sign out so the next user's
  /// preferences are freshly loaded when they log in.
  void clearSessionCache() {
    _loadedUid = null;
  }

  /// Saves [updated] notification preferences locally and syncs to Firestore
  /// when [isFirebaseReady] is true.
  Future<void> saveNotificationPreferences({
    required String uid,
    required NotificationPreferences updated,
    required bool isFirebaseReady,
  }) async {
    _prefsByUid[uid] = updated;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_notifKey(uid), jsonEncode(updated.toMap()));

    if (isFirebaseReady) {
      await FirebaseFirestore.instance
          .collection(AppConstants.usersCollection)
          .doc(uid)
          .update({
        'notificationPreferences': updated.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  /// Saves the selected [ThemeMode] globally, per-user locally, and in
  /// Firestore when [isFirebaseReady] is true.
  Future<void> saveThemePreference({
    required String uid,
    required ThemeMode mode,
    required bool isFirebaseReady,
    ThemeController? themeController,
  }) async {
    final activeTheme = themeController ?? ThemeController.instance;
    await activeTheme.setThemeMode(mode);

    final serialized = _serializeThemeMode(mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey(uid), serialized);

    if (isFirebaseReady) {
      try {
        await FirebaseFirestore.instance
            .collection(AppConstants.usersCollection)
            .doc(uid)
            .update({
          'themePreference': serialized,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } catch (_) {
        // Local persistence still succeeded; ignore offline Firestore sync errors.
      }
    }
  }

  static String _serializeThemeMode(ThemeMode mode) => switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
        ThemeMode.system => 'system',
      };

  static ThemeMode _parseThemeMode(String raw) => switch (raw) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
}
