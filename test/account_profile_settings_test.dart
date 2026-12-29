import 'package:flutter_test/flutter_test.dart';
import 'package:intellicareer/core/theme/app_theme.dart';
import 'package:intellicareer/core/theme/theme_controller.dart';
import 'package:intellicareer/models/account_status.dart';
import 'package:intellicareer/models/user_profile.dart';
import 'package:intellicareer/models/user_role.dart';
import 'package:intellicareer/services/auth_controller.dart';
import 'package:intellicareer/services/auth_service.dart';
import 'package:intellicareer/services/user_preferences_service.dart';
import 'package:intellicareer/widgets/portal_shared_views.dart';
import 'package:intellicareer/widgets/portal_shell.dart';
import 'package:intellicareer/widgets/role_profile_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MinimalFakeAuthRepo implements AuthRepository {
  String? lastPasswordResetEmail;

  @override
  bool get isFirebaseReady => false;

  @override
  Future<AuthActionResult> sendPasswordResetEmail(String email) async {
    lastPasswordResetEmail = email;
    return AuthActionResult(
      success: true,
      message: 'Password reset email sent to $email.',
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('ThemeController updates mode and persists across instances', () async {
    final controller = ThemeController(initialMode: ThemeMode.system);
    await controller.setThemeMode(ThemeMode.dark);
    expect(controller.themeMode, equals(ThemeMode.dark));

    final restored = ThemeController(initialMode: ThemeMode.light);
    await restored.loadSavedTheme();
    expect(restored.themeMode, equals(ThemeMode.dark));

    await restored.setThemeMode(ThemeMode.light);
    final restoredLight = ThemeController(initialMode: ThemeMode.system);
    await restoredLight.loadSavedTheme();
    expect(restoredLight.themeMode, equals(ThemeMode.light));
  });

  testWidgets(
    'Role account dropdown contains only Sign Out with confirmation',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const user = UserProfile(
        uid: 'secret-uid-999',
        name: 'Priya Menon',
        email: 'priya@college.edu',
        role: UserRole.staffAdvisor,
        accountStatus: AccountStatus.approved,
        department: 'Computer Science',
      );

      bool openedProfile = false;
      bool openedSettings = false;
      bool loggedOut = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.buildLightTheme(useGoogleFonts: false),
          home: PortalShell(
            user: user,
            roleLabel: 'Staff Advisor',
            navItems: const [
              PortalNavItem(
                id: 'home',
                navLabel: 'Dashboard',
                title: 'Dashboard',
                icon: Icons.dashboard_rounded,
              ),
            ],
            activeId: 'home',
            pageTitle: 'Dashboard',
            onSelectItem: (_) {},
            onOpenProfile: () => openedProfile = true,
            onOpenSettings: () => openedSettings = true,
            onLogout: () => loggedOut = true,
            accountMenuSignOutOnly: true,
            body: const SizedBox.shrink(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Profile and Settings are accessible through the role sidebar only.
      await tester.tap(find.byKey(const Key('portal_account_dropdown_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('account_menu_my_profile')), findsNothing);
      expect(find.byKey(const Key('account_menu_settings')), findsNothing);
      expect(find.byKey(const Key('account_menu_sign_out')), findsOneWidget);

      // Select Sign Out -> Cancel keeps session.
      await tester.tap(find.byKey(const Key('account_menu_sign_out')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('sign_out_confirmation_dialog')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('cancel_sign_out_button')));
      await tester.pumpAndSettle();
      expect(loggedOut, isFalse);

      // Select Sign Out -> Confirm signs out.
      await tester.tap(find.byKey(const Key('portal_account_dropdown_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('account_menu_sign_out')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_sign_out_button')));
      await tester.pumpAndSettle();
      expect(loggedOut, isTrue);
      expect(openedProfile, isFalse);
      expect(openedSettings, isFalse);
    },
  );

  testWidgets('Student account dropdown contains only Sign Out', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const user = UserProfile(
      uid: 'student-menu-test',
      name: 'Student User',
      email: 'student@college.edu',
      role: UserRole.student,
      accountStatus: AccountStatus.approved,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildLightTheme(useGoogleFonts: false),
        home: PortalShell(
          user: user,
          roleLabel: 'Student',
          navItems: const [
            PortalNavItem(
              id: 'profile',
              navLabel: 'My Profile',
              title: 'My Profile',
              icon: Icons.person_outline_rounded,
              itemKey: Key('student_sidebar_profile'),
            ),
            PortalNavItem(
              id: 'settings',
              navLabel: 'Settings',
              title: 'Settings',
              icon: Icons.settings_outlined,
              itemKey: Key('student_sidebar_settings'),
            ),
          ],
          activeId: 'profile',
          pageTitle: 'Dashboard',
          onSelectItem: (_) {},
          onLogout: () {},
          accountMenuSignOutOnly: true,
          body: const SizedBox.shrink(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('portal_account_dropdown_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('account_menu_sign_out')), findsOneWidget);
    expect(find.byKey(const Key('account_menu_my_profile')), findsNothing);
    expect(find.byKey(const Key('account_menu_settings')), findsNothing);
    expect(find.byKey(const Key('student_sidebar_profile')), findsOneWidget);
    expect(find.byKey(const Key('student_sidebar_settings')), findsOneWidget);
  });

  testWidgets(
    'Settings has exact 5 sections, role-scoped notifications, About version, and excludes Language/Accessibility',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final repo = _MinimalFakeAuthRepo();
      final auth = AuthController(repository: repo);
      final themeController = ThemeController(initialMode: ThemeMode.light);
      final prefsService = UserPreferencesService();
      bool loggedOut = false;

      const user = UserProfile(
        uid: 'uid-do-not-show',
        name: 'Arjun Nair',
        email: 'arjun.nair@college.edu',
        role: UserRole.student,
        accountStatus: AccountStatus.approved,
        department: 'Information Technology',
        assignedClass: 'IT – Semester 6',
      );

      await tester.pumpWidget(
        ListenableBuilder(
          listenable: themeController,
          builder: (context, _) => MaterialApp(
            theme: AppTheme.buildLightTheme(useGoogleFonts: false),
            darkTheme: AppTheme.buildDarkTheme(useGoogleFonts: false),
            themeMode: themeController.themeMode,
            home: Scaffold(
              body: PortalSettingsView(
                user: user,
                authController: auth,
                activeRole: UserRole.student,
                themeController: themeController,
                preferencesService: prefsService,
                onLogout: () => loggedOut = true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Exact 5 sections present.
      expect(
        find.byKey(const Key('settings_section_appearance')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('settings_section_security')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('settings_section_notifications')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('settings_section_about')), findsOneWidget);
      expect(find.byKey(const Key('settings_section_session')), findsOneWidget);

      // Strictly excluded sections & personal info.
      expect(find.text('Language'), findsNothing);
      expect(find.text('Malayalam'), findsNothing);
      expect(find.text('Accessibility'), findsNothing);
      expect(find.text('Text Size'), findsNothing);
      expect(find.text('Arjun Nair'), findsNothing);
      expect(find.text('arjun.nair@college.edu'), findsNothing);
      expect(find.text('Information Technology'), findsNothing);
      expect(find.text('IT – Semester 6'), findsNothing);
      expect(find.text('uid-do-not-show'), findsNothing);

      // Student sees Assessment Reminders & Placement Announcements.
      expect(find.byKey(const Key('notif_toggle_assessment')), findsOneWidget);
      expect(find.byKey(const Key('notif_toggle_placement')), findsOneWidget);
      expect(find.byKey(const Key('notif_toggle_important')), findsOneWidget);

      // Toggle Placement Announcements off and confirm persistence.
      await tester.tap(find.byKey(const Key('notif_toggle_placement')));
      await tester.pumpAndSettle();
      expect(
        prefsService.preferencesFor('uid-do-not-show').placementAnnouncements,
        isFalse,
      );

      // About IntelliCareer shows real version from pubspec.yaml.
      expect(find.text('IntelliCareer'), findsOneWidget);
      expect(find.text('1.0.0+1'), findsOneWidget);
      expect(find.text('Privacy Policy'), findsOneWidget);
      expect(find.text('Terms and Conditions'), findsOneWidget);

      // Switch to Dark Theme -> updates active theme mode.
      await tester.tap(find.byKey(const Key('theme_option_dark')));
      await tester.pumpAndSettle();
      expect(themeController.themeMode, equals(ThemeMode.dark));

      // Switch to System Default.
      await tester.tap(find.byKey(const Key('theme_option_system')));
      await tester.pumpAndSettle();
      expect(themeController.themeMode, equals(ThemeMode.system));

      // Trigger Password Reset Email.
      await tester.tap(
        find.byKey(const Key('settings_send_password_reset_button')),
      );
      await tester.pumpAndSettle();
      expect(repo.lastPasswordResetEmail, equals('arjun.nair@college.edu'));
      expect(
        find.byKey(const Key('settings_password_reset_status')),
        findsOneWidget,
      );

      // Sign Out confirmation from Account / Session Management.
      await tester.ensureVisible(
        find.byKey(const Key('settings_sign_out_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_sign_out_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm_sign_out_button')));
      await tester.pumpAndSettle();
      expect(loggedOut, isTrue);
    },
  );

  testWidgets(
    'Notification preferences mute live announcements feed when disabled',
    (tester) async {
      final prefsService = UserPreferencesService.instance;
      await prefsService.saveNotificationPreferences(
        uid: 'mute-test-user',
        updated: const NotificationPreferences(
          enabled: true,
          placementAnnouncements: false,
        ),
        isFirebaseReady: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.buildLightTheme(useGoogleFonts: false),
          home: const Scaffold(
            body: PortalAnnouncementsReadView(
              userUid: 'mute-test-user',
              isFirebaseReady: false,
              publishedOnly: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Placement notifications are turned off'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Student Coordinator My Profile is read-only, hides UIDs, and shows dual-role info',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final auth = AuthController(repository: _MinimalFakeAuthRepo());
      const user = UserProfile(
        uid: 'coord-secret-uid',
        assignedStaffAdvisorUid: 'advisor-secret-uid',
        name: 'Meera S',
        email: 'meera@college.edu',
        phoneNumber: '+919876543210',
        role: UserRole.student,
        additionalRoles: ['student_coordinator'],
        coordinatorAppointmentStatus: 'activated',
        accountStatus: AccountStatus.approved,
        department: 'Computer Science',
        batch: '2022–2026',
        currentSemester: 6,
        coordinatorAssignedClass: 'CSE – Semester 6',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.buildLightTheme(useGoogleFonts: false),
          home: Scaffold(
            body: RoleMyProfilePage(
              user: user,
              profileRole: UserRole.studentCoordinator,
              authController: auth,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Meera S'), findsWidgets);
      expect(find.text('Student Coordinator'), findsWidgets);
      expect(find.text('CSE – Semester 6'), findsOneWidget);
      expect(find.text('Student, Student Coordinator'), findsOneWidget);
      expect(find.byKey(const Key('role_profile_edit_button')), findsNothing);
      expect(find.text('coord-secret-uid'), findsNothing);
      expect(find.text('advisor-secret-uid'), findsNothing);
    },
  );

  testWidgets(
    'Staff Advisor My Profile edits permitted fields only and locks protected assignments',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final auth = AuthController(repository: _MinimalFakeAuthRepo());
      Map<String, dynamic>? savedUpdates;
      UserProfile user = const UserProfile(
        uid: 'adv-uid-1',
        name: 'Dr. Kavya Rao',
        email: 'kavya@college.edu',
        phoneNumber: '+919123456789',
        role: UserRole.staffAdvisor,
        accountStatus: AccountStatus.approved,
        department: 'Computer Science',
        assignedClass: 'CSE – Semester 6',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.buildLightTheme(useGoogleFonts: false),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => RoleMyProfilePage(
                user: user,
                profileRole: UserRole.staffAdvisor,
                authController: auth,
                onSaveProfile: (updates, updatedUser) async {
                  savedUpdates = updates;
                  setState(() => user = updatedUser);
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('role_profile_edit_button')));
      await tester.pumpAndSettle();

      // Staff Advisor cannot change Department dropdown or Assigned Class.
      expect(
        find.byKey(const Key('role_profile_department_dropdown')),
        findsNothing,
      );

      await tester.enterText(
        find.byKey(const Key('role_profile_name_field')),
        'Dr. Kavya R. Menon',
      );
      await tester.enterText(
        find.byKey(const Key('role_profile_phone_field')),
        '9988776655',
      );

      await tester.tap(find.byKey(const Key('role_profile_save_button')));
      await tester.pumpAndSettle();

      expect(savedUpdates, isNotNull);
      expect(savedUpdates!['name'], equals('Dr. Kavya R. Menon'));
      expect(savedUpdates!['phoneNumber'], equals('+919988776655'));
      expect(savedUpdates!.containsKey('role'), isFalse);
      expect(savedUpdates!.containsKey('accountStatus'), isFalse);
      expect(savedUpdates!.containsKey('assignedClass'), isFalse);
      expect(savedUpdates!.containsKey('department'), isFalse);
      expect(find.text('Dr. Kavya R. Menon'), findsWidgets);
      expect(
        find.byKey(const Key('role_profile_status_banner')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Placement Coordinator My Profile supports editing Department while locking role/status',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final auth = AuthController(repository: _MinimalFakeAuthRepo());
      Map<String, dynamic>? savedUpdates;
      UserProfile user = const UserProfile(
        uid: 'pc-uid-1',
        name: 'Rohan Das',
        email: 'rohan@college.edu',
        phoneNumber: '+919000011111',
        role: UserRole.placementCoordinator,
        accountStatus: AccountStatus.approved,
        department: 'Mechanical',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.buildLightTheme(useGoogleFonts: false),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => RoleMyProfilePage(
                user: user,
                profileRole: UserRole.placementCoordinator,
                authController: auth,
                onSaveProfile: (updates, updatedUser) async {
                  savedUpdates = updates;
                  setState(() => user = updatedUser);
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('role_profile_edit_button')));
      await tester.pumpAndSettle();

      // Placement Coordinator CAN edit Department via dropdown.
      expect(
        find.byKey(const Key('role_profile_department_dropdown')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const Key('role_profile_department_dropdown')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Computer Science').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('role_profile_save_button')));
      await tester.pumpAndSettle();

      expect(savedUpdates!['department'], equals('Computer Science'));
      expect(savedUpdates!.containsKey('role'), isFalse);
      expect(savedUpdates!.containsKey('accountStatus'), isFalse);
      expect(find.text('Computer Science'), findsOneWidget);
    },
  );
}
