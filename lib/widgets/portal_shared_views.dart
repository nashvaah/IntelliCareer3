import 'package:material_ui/material_ui.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/theme_controller.dart';
import '../models/placement_models.dart';
import '../models/user_profile.dart';
import '../models/user_role.dart';
import '../screens/student/widgets/student_portal_widgets.dart';
import '../services/auth_controller.dart';
import '../services/placement_service.dart';
import '../services/user_preferences_service.dart';
import 'portal_shell.dart';
import 'status_banner.dart';

/// Unified Settings page shared by Student, Student Coordinator, Staff Advisor,
/// Placement Coordinator, and Administrator portals.
///
/// Contains EXACTLY these five sections:
/// 1. Appearance (Light Theme, Dark Theme, System Default)
/// 2. Security & Password (Firebase Password Reset Email)
/// 3. Notifications (Master toggle + role-relevant notification categories)
/// 4. About IntelliCareer (Name, Description, Version, Privacy & Terms status)
/// 5. Account / Session Management (Confirmed Sign Out)
///
/// Strictly excludes Language selection, separate Accessibility controls,
/// text-size controls, personal/academic account details, and internal IDs.
class PortalSettingsView extends StatefulWidget {
  const PortalSettingsView({
    super.key,
    required this.user,
    required this.authController,
    required this.onLogout,
    this.activeRole,
    this.activeRoleLabel,
    this.themeController,
    this.preferencesService,
  });

  final UserProfile user;
  final AuthController authController;
  final VoidCallback onLogout;
  final UserRole? activeRole;
  final String? activeRoleLabel;
  final ThemeController? themeController;
  final UserPreferencesService? preferencesService;

  @override
  State<PortalSettingsView> createState() => _PortalSettingsViewState();
}

class _PortalSettingsViewState extends State<PortalSettingsView> {
  bool _sendingReset = false;
  String? _resetMessage;
  bool _resetIsError = false;
  bool _savingNotificationPref = false;
  String? _notifError;

  ThemeController get _themeController =>
      widget.themeController ?? ThemeController.instance;

  UserPreferencesService get _prefsService =>
      widget.preferencesService ?? UserPreferencesService.instance;

  UserRole get _resolvedRole =>
      widget.activeRole ?? widget.authController.activeRole ?? widget.user.role;

  @override
  void initState() {
    super.initState();
    _prefsService.ensureLoadedForUser(
      widget.user.uid,
      isFirebaseReady: widget.authController.isFirebaseReady,
      themeController: _themeController,
    );
  }

  Future<void> _selectTheme(ThemeMode mode) async {
    await _prefsService.saveThemePreference(
      uid: widget.user.uid,
      mode: mode,
      isFirebaseReady: widget.authController.isFirebaseReady,
      themeController: _themeController,
    );
  }

  Future<void> _updateNotifPrefs(NotificationPreferences updated) async {
    if (_savingNotificationPref) return;
    setState(() {
      _savingNotificationPref = true;
      _notifError = null;
    });
    try {
      await _prefsService.saveNotificationPreferences(
        uid: widget.user.uid,
        updated: updated,
        isFirebaseReady: widget.authController.isFirebaseReady,
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _notifError = 'Could not sync notification preference to the cloud. Local preference was retained.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _savingNotificationPref = false);
      }
    }
  }

  Future<void> _sendPasswordReset() async {
    if (_sendingReset) return;
    setState(() {
      _sendingReset = true;
      _resetMessage = null;
    });
    final res = await widget.authController.sendPasswordReset(
      widget.user.email,
    );
    if (!mounted) return;
    setState(() {
      _sendingReset = false;
      _resetMessage = res.message;
      _resetIsError = !res.success;
    });
  }

  Future<void> _confirmAndSignOut() async {
    final confirmed = await showSignOutConfirmationDialog(context);
    if (!confirmed || !mounted) return;
    _prefsService.clearSessionCache();
    widget.onLogout();
  }

  void _showPolicyNotice(String title) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: dialogContext.appSurface,
        title: Text(
          title,
          style: TextStyle(
            color: dialogContext.appTextPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          'An official $title document has not been published in this repository yet. It will be linked here once approved by the institution.',
          style: TextStyle(
            color: dialogContext.appTextSecondary,
            fontSize: 13.5,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final role = _resolvedRole;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const PortalSectionHeader(
              title: 'Settings',
              subtitle: 'Manage appearance, security, notifications, application info, and session preferences.',
            ),
            const SizedBox(height: 18),

            // 1. Appearance
            PortalCard(
              key: const Key('settings_section_appearance'),
              child: ListenableBuilder(
                listenable: _themeController,
                builder: (context, _) {
                  final mode = _themeController.themeMode;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _SectionHeaderRow(
                        icon: Icons.palette_outlined,
                        title: 'Appearance',
                        subtitle: 'Choose how IntelliCareer looks across all dashboards and pages. Saved automatically.',
                      ),
                      const SizedBox(height: 16),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final isWide = constraints.maxWidth >= 560;
                          final options = [
                            _ThemeOptionTile(
                              tileKey: const Key('theme_option_light'),
                              icon: Icons.light_mode_outlined,
                              label: 'Light Theme',
                              description: 'Bright blue & white workspace',
                              selected: mode == ThemeMode.light,
                              onTap: () => _selectTheme(ThemeMode.light),
                            ),
                            _ThemeOptionTile(
                              tileKey: const Key('theme_option_dark'),
                              icon: Icons.dark_mode_outlined,
                              label: 'Dark Theme',
                              description: 'Low-glare dark navy workspace',
                              selected: mode == ThemeMode.dark,
                              onTap: () => _selectTheme(ThemeMode.dark),
                            ),
                            _ThemeOptionTile(
                              tileKey: const Key('theme_option_system'),
                              icon: Icons.settings_suggest_outlined,
                              label: 'System Default',
                              description: 'Match your device setting',
                              selected: mode == ThemeMode.system,
                              onTap: () => _selectTheme(ThemeMode.system),
                            ),
                          ];

                          if (isWide) {
                            return Row(
                              children: [
                                Expanded(child: options[0]),
                                const SizedBox(width: 12),
                                Expanded(child: options[1]),
                                const SizedBox(width: 12),
                                Expanded(child: options[2]),
                              ],
                            );
                          }
                          return Column(
                            children: [
                              options[0],
                              const SizedBox(height: 10),
                              options[1],
                              const SizedBox(height: 10),
                              options[2],
                            ],
                          );
                        },
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 16),

            // 2. Security & Password
            PortalCard(
              key: const Key('settings_section_security'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _SectionHeaderRow(
                    icon: Icons.shield_outlined,
                    title: 'Security & Password',
                    subtitle: 'Passwords are never displayed or stored in IntelliCareer. Request a secure password reset link via Firebase Authentication.',
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    key: const Key('settings_send_password_reset_button'),
                    onPressed: _sendingReset ? null : _sendPasswordReset,
                    icon: _sendingReset
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.white,
                            ),
                          )
                        : const Icon(Icons.lock_reset_rounded, size: 18),
                    label: Text(
                      _sendingReset
                          ? 'Sending Reset Email...'
                          : 'Send Password Reset Email',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: context.isDarkMode
                          ? AppColors.brightCyanBlue
                          : AppColors.darkNavyBlue,
                      foregroundColor: AppColors.white,
                      minimumSize: const Size(0, 44),
                    ),
                  ),
                  if (_resetMessage != null) ...[
                    const SizedBox(height: 12),
                    StatusBanner(
                      key: const Key('settings_password_reset_status'),
                      tone: _resetIsError
                          ? BannerTone.error
                          : BannerTone.success,
                      message: _resetMessage!,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 3. Notifications (Role-Scoped & Functional)
            PortalCard(
              key: const Key('settings_section_notifications'),
              child: ListenableBuilder(
                listenable: _prefsService,
                builder: (context, _) {
                  final prefs = _prefsService.preferencesFor(widget.user.uid);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const _SectionHeaderRow(
                        icon: Icons.notifications_none_rounded,
                        title: 'Notifications',
                        subtitle: 'Control which notifications and updates are shown inside IntelliCareer for your role.',
                      ),
                      const SizedBox(height: 10),
                      _NotificationSwitchRow(
                        switchKey: const Key('notif_toggle_master'),
                        title: 'Enable Application Notifications',
                        subtitle: 'Master switch for all in-app notifications and updates.',
                        value: prefs.enabled,
                        onChanged: (v) =>
                            _updateNotifPrefs(prefs.copyWith(enabled: v)),
                      ),
                      Divider(height: 18, color: context.appBorder),
                      ..._buildRoleNotificationSwitches(role, prefs),
                      if (_notifError != null) ...[
                        const SizedBox(height: 10),
                        StatusBanner(
                          tone: BannerTone.warning,
                          message: _notifError!,
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 16),

            // 4. About IntelliCareer
            PortalCard(
              key: const Key('settings_section_about'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _SectionHeaderRow(
                    icon: Icons.info_outline_rounded,
                    title: 'About IntelliCareer',
                    subtitle:
                        'Application information and official policy status.',
                  ),
                  const SizedBox(height: 14),
                  const _AboutInfoRow(
                    label: 'Application Name',
                    value: AppConstants.appName,
                  ),
                  const _AboutInfoRow(
                    label: 'Description',
                    value: AppConstants.projectSubtitle,
                  ),
                  const _AboutInfoRow(
                    label: 'Version',
                    value: AppConstants.appVersion,
                  ),
                  Divider(height: 22, color: context.appBorder),
                  _PolicyLinkRow(
                    rowKey: const Key('about_privacy_policy_tile'),
                    title: 'Privacy Policy',
                    status: 'Not yet published',
                    onTap: () => _showPolicyNotice('Privacy Policy'),
                  ),
                  const SizedBox(height: 8),
                  _PolicyLinkRow(
                    rowKey: const Key('about_terms_tile'),
                    title: 'Terms and Conditions',
                    status: 'Not yet published',
                    onTap: () => _showPolicyNotice('Terms and Conditions'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 5. Account / Session Management
            PortalCard(
              key: const Key('settings_section_session'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _SectionHeaderRow(
                    icon: Icons.logout_rounded,
                    iconColor: AppColors.errorRed,
                    iconBgIsError: true,
                    title: 'Account / Session Management',
                    subtitle: 'End your active session and return securely to the login screen.',
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    key: const Key('settings_sign_out_button'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.errorRed,
                      side: const BorderSide(color: AppColors.errorRed),
                    ),
                    onPressed: _confirmAndSignOut,
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: const Text('Sign Out'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildRoleNotificationSwitches(
    UserRole role,
    NotificationPreferences prefs,
  ) {
    final masterOn = prefs.enabled;

    switch (role) {
      case UserRole.student:
        return [
          _NotificationSwitchRow(
            switchKey: const Key('notif_toggle_placement'),
            title: 'Placement Announcements',
            subtitle: 'New job opportunities, drives, and deadlines.',
            value: masterOn && prefs.placementAnnouncements,
            enabled: masterOn,
            onChanged: (v) =>
                _updateNotifPrefs(prefs.copyWith(placementAnnouncements: v)),
          ),
          _NotificationSwitchRow(
            switchKey: const Key('notif_toggle_assessment'),
            title: 'Assessment Reminders',
            subtitle:
                'Upcoming quizzes, aptitude tests, and practice reminders.',
            value: masterOn && prefs.assessmentReminders,
            enabled: masterOn,
            onChanged: (v) =>
                _updateNotifPrefs(prefs.copyWith(assessmentReminders: v)),
          ),
          _NotificationSwitchRow(
            switchKey: const Key('notif_toggle_important'),
            title: 'Important Application Updates',
            subtitle: 'Account status changes and key platform notices.',
            value: masterOn && prefs.importantUpdates,
            enabled: masterOn,
            onChanged: (v) =>
                _updateNotifPrefs(prefs.copyWith(importantUpdates: v)),
          ),
        ];

      case UserRole.studentCoordinator:
        return [
          _NotificationSwitchRow(
            switchKey: const Key('notif_toggle_placement'),
            title: 'Placement Announcements',
            subtitle: 'Published drives, schedules, and instructions.',
            value: masterOn && prefs.placementAnnouncements,
            enabled: masterOn,
            onChanged: (v) =>
                _updateNotifPrefs(prefs.copyWith(placementAnnouncements: v)),
          ),
          _NotificationSwitchRow(
            switchKey: const Key('notif_toggle_role_updates'),
            title: 'Group & Coordinator Updates',
            subtitle: 'Updates relevant to your assigned student group.',
            value: masterOn && prefs.roleUpdates,
            enabled: masterOn,
            onChanged: (v) => _updateNotifPrefs(prefs.copyWith(roleUpdates: v)),
          ),
          _NotificationSwitchRow(
            switchKey: const Key('notif_toggle_important'),
            title: 'Important Application Updates',
            subtitle: 'Role appointment changes and key platform notices.',
            value: masterOn && prefs.importantUpdates,
            enabled: masterOn,
            onChanged: (v) =>
                _updateNotifPrefs(prefs.copyWith(importantUpdates: v)),
          ),
        ];

      case UserRole.staffAdvisor:
        return [
          _NotificationSwitchRow(
            switchKey: const Key('notif_toggle_placement'),
            title: 'Placement Announcements',
            subtitle: 'Campus drives, deadlines, and placement updates.',
            value: masterOn && prefs.placementAnnouncements,
            enabled: masterOn,
            onChanged: (v) =>
                _updateNotifPrefs(prefs.copyWith(placementAnnouncements: v)),
          ),
          _NotificationSwitchRow(
            switchKey: const Key('notif_toggle_role_updates'),
            title: 'Student & Class Updates',
            subtitle: 'Approval requests and assigned-class updates.',
            value: masterOn && prefs.roleUpdates,
            enabled: masterOn,
            onChanged: (v) => _updateNotifPrefs(prefs.copyWith(roleUpdates: v)),
          ),
          _NotificationSwitchRow(
            switchKey: const Key('notif_toggle_important'),
            title: 'Important Application Updates',
            subtitle: 'Account security and key platform notices.',
            value: masterOn && prefs.importantUpdates,
            enabled: masterOn,
            onChanged: (v) =>
                _updateNotifPrefs(prefs.copyWith(importantUpdates: v)),
          ),
        ];

      case UserRole.placementCoordinator:
      case UserRole.administrator:
        return [
          _NotificationSwitchRow(
            switchKey: const Key('notif_toggle_role_updates'),
            title: 'Recruitment & Drive Updates',
            subtitle: 'Recruitment drive status and deadline updates.',
            value: masterOn && prefs.roleUpdates,
            enabled: masterOn,
            onChanged: (v) => _updateNotifPrefs(prefs.copyWith(roleUpdates: v)),
          ),
          _NotificationSwitchRow(
            switchKey: const Key('notif_toggle_placement'),
            title: 'Placement Announcements',
            subtitle: 'Published placement notices and coordination updates.',
            value: masterOn && prefs.placementAnnouncements,
            enabled: masterOn,
            onChanged: (v) =>
                _updateNotifPrefs(prefs.copyWith(placementAnnouncements: v)),
          ),
          _NotificationSwitchRow(
            switchKey: const Key('notif_toggle_important'),
            title: 'Important Application Updates',
            subtitle: 'Approval requests and key platform notices.',
            value: masterOn && prefs.importantUpdates,
            enabled: masterOn,
            onChanged: (v) =>
                _updateNotifPrefs(prefs.copyWith(importantUpdates: v)),
          ),
        ];
    }
  }
}

class _SectionHeaderRow extends StatelessWidget {
  const _SectionHeaderRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.iconColor = AppColors.brightCyanBlue,
    this.iconBgIsError = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color iconColor;
  final bool iconBgIsError;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: iconBgIsError
                ? AppColors.errorRed.withValues(alpha: 0.12)
                : context.appAccentTint,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: iconColor, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: context.appTextPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  color: context.appTextSecondary,
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _NotificationSwitchRow extends StatelessWidget {
  const _NotificationSwitchRow({
    required this.switchKey,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final Key switchKey;
  final String title;
  final String subtitle;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: SwitchListTile(
        key: switchKey,
        contentPadding: EdgeInsets.zero,
        value: value,
        onChanged: enabled ? onChanged : null,
        activeThumbColor: AppColors.brightCyanBlue,
        title: Text(
          title,
          style: TextStyle(
            color: enabled ? context.appTextPrimary : context.appTextSecondary,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(color: context.appTextSecondary, fontSize: 12),
        ),
      ),
    );
  }
}

class _AboutInfoRow extends StatelessWidget {
  const _AboutInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 420) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: context.appTextSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    color: context.appTextPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 150,
                child: Text(
                  label,
                  style: TextStyle(
                    color: context.appTextSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  value,
                  style: TextStyle(
                    color: context.appTextPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _PolicyLinkRow extends StatelessWidget {
  const _PolicyLinkRow({
    required this.rowKey,
    required this.title,
    required this.status,
    required this.onTap,
  });

  final Key rowKey;
  final String title;
  final String status;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: rowKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: context.appMutedSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: context.appBorder),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: context.appTextPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                status,
                style: TextStyle(color: context.appTextSecondary, fontSize: 12),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: context.appTextSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeOptionTile extends StatelessWidget {
  const _ThemeOptionTile({
    required this.tileKey,
    required this.icon,
    required this.label,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  final Key tileKey;
  final IconData icon;
  final String label;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = selected ? AppColors.brightCyanBlue : context.appBorder;
    final bgColor = selected ? context.appAccentTint : context.appMutedSurface;

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: tileKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor, width: selected ? 1.8 : 1.0),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    icon,
                    size: 20,
                    color: selected
                        ? AppColors.brightCyanBlue
                        : context.appTextSecondary,
                  ),
                  const Spacer(),
                  Icon(
                    selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    size: 18,
                    color: selected
                        ? AppColors.brightCyanBlue
                        : context.appTextSecondary,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                label,
                style: TextStyle(
                  color: context.appTextPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: TextStyle(
                  color: context.appTextSecondary,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Live read-only Firestore announcements & placement activities feed shared by
/// Student Coordinator and Staff Advisor dashboards. Honors the user's saved
/// notification preferences.
class PortalAnnouncementsReadView extends StatelessWidget {
  const PortalAnnouncementsReadView({
    super.key,
    required this.isFirebaseReady,
    required this.publishedOnly,
    this.userUid,
    this.title = 'Placement Announcements & Activities',
    this.subtitle = 'Live updates published by the Placement Coordinator for students and faculty.',
    this.includeDrives = false,
  });

  final bool isFirebaseReady;
  final bool publishedOnly;
  final String? userUid;
  final String title;
  final String subtitle;
  final bool includeDrives;

  @override
  Widget build(BuildContext context) {
    final prefsService = UserPreferencesService.instance;
    return ListenableBuilder(
      listenable: prefsService,
      builder: (context, _) {
        final prefs = userUid != null
            ? prefsService.preferencesFor(userUid!)
            : const NotificationPreferences();
        final showAnnouncements = prefs.enabled && prefs.placementAnnouncements;

        if (!showAnnouncements) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PortalSectionHeader(title: title, subtitle: subtitle),
                const SizedBox(height: 16),
                const PortalCard(
                  child: PortalEmptyState(
                    icon: Icons.notifications_off_outlined,
                    title: 'Placement notifications are turned off',
                    message: 'Enable Application Notifications and Placement Announcements in Settings to view live updates here.',
                  ),
                ),
              ],
            ),
          );
        }

        return _buildFeed(context);
      },
    );
  }

  Widget _buildFeed(BuildContext context) {
    if (!isFirebaseReady) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PortalSectionHeader(title: title, subtitle: subtitle),
            const SizedBox(height: 16),
            const PortalCard(
              child: PortalEmptyState(
                icon: Icons.campaign_outlined,
                title: 'No announcements available yet',
                message: 'Published placement announcements and drive schedules will appear here when connected to Cloud Firestore.',
              ),
            ),
          ],
        ),
      );
    }

    final service = PlacementService();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PortalSectionHeader(title: title, subtitle: subtitle),
          const SizedBox(height: 16),
          StreamBuilder<List<PlacementAnnouncement>>(
            stream: service.watchAnnouncements(publishedOnly: publishedOnly),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(),
                  ),
                );
              }
              if (snapshot.hasError) {
                return const StatusBanner(
                  tone: BannerTone.error,
                  title: 'Unable to Load Announcements',
                  message: 'Could not load placement announcements at this time. Please check your connection and try again.',
                );
              }
              final items = snapshot.data ?? const [];
              if (items.isEmpty) {
                return const PortalCard(
                  child: PortalEmptyState(
                    icon: Icons.campaign_outlined,
                    title: 'No active announcements',
                    message: 'New placement drives, deadlines, and instructions published by the Placement Coordinator will appear here automatically.',
                  ),
                );
              }
              return Column(
                children: items
                    .map(
                      (a) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: PortalCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Text(
                                      a.title,
                                      style: TextStyle(
                                        color: context.appTextPrimary,
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  if (a.status.isNotEmpty)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color:
                                            (a.isPublished
                                                    ? AppColors.successGreen
                                                    : AppColors.warningAmber)
                                                .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        a.isPublished ? 'Published' : a.status,
                                        style: TextStyle(
                                          color: a.isPublished
                                              ? AppColors.successGreen
                                              : AppColors.warningAmber,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                a.description,
                                style: TextStyle(
                                  color: context.appTextSecondary,
                                  fontSize: 13.5,
                                  height: 1.4,
                                ),
                              ),
                              if (a.companyName.isNotEmpty ||
                                  a.deadline.isNotEmpty) ...[
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 4,
                                  children: [
                                    if (a.companyName.isNotEmpty)
                                      Text(
                                        'Company: ${a.companyName}',
                                        style: const TextStyle(
                                          color: AppColors.brightCyanBlue,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    if (a.deadline.isNotEmpty)
                                      Text(
                                        'Deadline: ${a.deadline}',
                                        style: TextStyle(
                                          color: context.appTextPrimary,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
          if (includeDrives) ...[
            const SizedBox(height: 20),
            const PortalSectionHeader(
              title: 'Recruitment Drives',
              subtitle: 'Scheduled and active placement drives.',
            ),
            const SizedBox(height: 12),
            StreamBuilder<List<RecruitmentDrive>>(
              stream: service.watchDrives(),
              builder: (context, snapshot) {
                final rawDrives = snapshot.data ?? const [];
                final drives = publishedOnly
                    ? rawDrives
                          .where((d) => d.status.toLowerCase() != 'draft')
                          .toList()
                    : rawDrives;
                if (drives.isEmpty) {
                  return PortalCard(
                    child: Text(
                      'No recruitment drives scheduled yet.',
                      style: TextStyle(
                        color: context.appTextSecondary,
                        fontSize: 13,
                      ),
                    ),
                  );
                }
                return Column(
                  children: drives
                      .map(
                        (d) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: PortalCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  d.jobTitle.isNotEmpty
                                      ? d.jobTitle
                                      : d.companyName,
                                  style: TextStyle(
                                    color: context.appTextPrimary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 4,
                                  children: [
                                    if (d.companyName.isNotEmpty)
                                      Text(
                                        'Company: ${d.companyName}',
                                        style: TextStyle(
                                          color: context.appTextSecondary,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    if (d.recruitmentDate.isNotEmpty)
                                      Text(
                                        'Date: ${d.recruitmentDate}',
                                        style: TextStyle(
                                          color: context.appTextSecondary,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    if (d.applicationDeadline.isNotEmpty)
                                      Text(
                                        'Deadline: ${d.applicationDeadline}',
                                        style: TextStyle(
                                          color: context.appTextSecondary,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    if (d.status.isNotEmpty)
                                      Text(
                                        'Status: ${d.status}',
                                        style: const TextStyle(
                                          color: AppColors.brightCyanBlue,
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                      .toList(),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// Honest status panel for modules whose Firestore collections/backend endpoints
/// have not yet been configured, ensuring zero fabricated data and zero
/// weakened security rules.
class PortalPendingModuleView extends StatelessWidget {
  const PortalPendingModuleView({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.emptyTitle,
    required this.emptyMessage,
    this.capabilities = const [],
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String emptyTitle;
  final String emptyMessage;
  final List<String> capabilities;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PortalSectionHeader(title: title, subtitle: subtitle),
          const SizedBox(height: 16),
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PortalEmptyState(
                  icon: icon,
                  title: emptyTitle,
                  message: emptyMessage,
                ),
                if (capabilities.isNotEmpty) ...[
                  Divider(height: 28, color: context.appBorder),
                  Text(
                    'Documented Scope',
                    style: TextStyle(
                      color: context.appTextPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: capabilities
                        .map(
                          (c) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: context.appAccentTint,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(
                              c,
                              style: TextStyle(
                                color: context.appTextPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
