import 'package:flutter_test/flutter_test.dart';
import 'package:intellicareer/models/account_status.dart';
import 'package:intellicareer/models/user_profile.dart';
import 'package:intellicareer/models/user_role.dart';
import 'package:intellicareer/widgets/portal_shell.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const sampleUser = UserProfile(
    uid: 'internal-secret-uid-123',
    name: 'Test User',
    email: 'test@college.edu',
    role: UserRole.staffAdvisor,
    accountStatus: AccountStatus.approved,
    department: 'Computer Science',
    assignedClass: 'CSE – Semester 6',
  );

  final sampleNavItems = const [
    PortalNavItem(
      id: 'home',
      navLabel: 'Dashboard',
      title: 'Dashboard Home',
      icon: Icons.dashboard_rounded,
      itemKey: Key('nav_home'),
    ),
    PortalNavItem(
      id: 'students',
      navLabel: 'Assigned Students',
      title: 'Assigned Students',
      icon: Icons.groups_outlined,
      itemKey: Key('nav_students'),
    ),
    PortalNavItem(
      id: 'settings',
      navLabel: 'Settings',
      title: 'Settings',
      icon: Icons.settings_outlined,
      itemKey: Key('nav_settings'),
    ),
  ];

  Widget buildHarness({
    required double width,
    required double height,
    String initialId = 'home',
  }) {
    String activeId = initialId;
    final history = <String>[];

    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: Size(width, height)),
        child: SizedBox(
          width: width,
          height: height,
          child: StatefulBuilder(
            builder: (context, setState) {
              final active = sampleNavItems.firstWhere((e) => e.id == activeId);
              return PortalShell(
                user: sampleUser,
                roleLabel: 'Staff Advisor',
                navItems: sampleNavItems,
                activeId: activeId,
                pageTitle: active.title,
                showBackButton: activeId != 'home',
                onBack: () {
                  setState(() {
                    activeId =
                        history.isNotEmpty ? history.removeLast() : 'home';
                  });
                },
                onSelectItem: (id) {
                  setState(() {
                    if (activeId != id) {
                      history.add(activeId);
                    }
                    activeId = id;
                  });
                },
                onLogout: () {},
                body: Center(
                  child: Text('Body: ${active.id}', key: const Key('body_label')),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  testWidgets('Desktop sidebar collapses, expands, preserves page, and navigates back without overflow', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildHarness(width: 1280, height: 800));
    await tester.pumpAndSettle();

    // Expanded state shows labels and collapse arrow.
    expect(find.text('Assigned Students'), findsOneWidget);
    expect(find.byKey(const Key('portal_sidebar_collapse_button')), findsOneWidget);
    expect(find.byKey(const Key('portal_back_button')), findsNothing);
    expect(find.text('internal-secret-uid-123'), findsNothing);

    // Navigate to inner page.
    await tester.tap(find.byKey(const Key('nav_students')));
    await tester.pumpAndSettle();
    expect(find.text('Body: students'), findsOneWidget);
    expect(find.byKey(const Key('portal_back_button')), findsOneWidget);

    // Collapse sidebar and pump through transition frames to verify no overflow.
    await tester.tap(find.byKey(const Key('portal_sidebar_collapse_button')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Active page preserved, expand arrow visible, labels hidden.
    expect(find.text('Body: students'), findsOneWidget);
    expect(find.byKey(const Key('portal_sidebar_expand_button')), findsOneWidget);

    // Navigate while collapsed.
    await tester.tap(find.byKey(const Key('nav_settings')));
    await tester.pumpAndSettle();
    expect(find.text('Body: settings'), findsOneWidget);

    // Expand sidebar again and pump through transition frames.
    await tester.tap(find.byKey(const Key('portal_sidebar_expand_button')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('portal_sidebar_collapse_button')), findsOneWidget);
    expect(find.text('Body: settings'), findsOneWidget);

    // Back arrow returns to previous page (students), then dashboard (home).
    await tester.tap(find.byKey(const Key('portal_back_button')));
    await tester.pumpAndSettle();
    expect(find.text('Body: students'), findsOneWidget);

    await tester.tap(find.byKey(const Key('portal_back_button')));
    await tester.pumpAndSettle();
    expect(find.text('Body: home'), findsOneWidget);
    expect(find.byKey(const Key('portal_back_button')), findsNothing);
  });

  testWidgets('Mobile viewport uses drawer menu instead of permanent sidebar', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(buildHarness(width: 390, height: 844));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('portal_mobile_menu_button')), findsOneWidget);
    expect(find.byKey(const Key('portal_sidebar_collapse_button')), findsNothing);

    await tester.tap(find.byKey(const Key('portal_mobile_menu_button')));
    await tester.pumpAndSettle();
    expect(find.text('Assigned Students'), findsOneWidget);

    await tester.tap(find.byKey(const Key('nav_students')));
    await tester.pumpAndSettle();
    expect(find.text('Body: students'), findsOneWidget);
    expect(find.byKey(const Key('portal_back_button')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
