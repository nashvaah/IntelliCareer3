import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../models/user_profile.dart';
import '../../models/user_role.dart';
import '../../routing/app_routes.dart';
import '../../services/auth_controller.dart';
import '../../services/user_preferences_service.dart';
import '../../widgets/pending_approvals_section.dart';
import '../../widgets/portal_shared_views.dart';
import '../../widgets/portal_shell.dart';
import '../../widgets/role_profile_page.dart';
import '../../widgets/status_banner.dart';
import '../advisor/staff_advisor_portal_screen.dart';
import '../coordinator/student_coordinator_portal_screen.dart';
import '../placement/placement_coordinator_portal_screen.dart';
import '../student/student_portal_screen.dart';
import '../student/widgets/student_portal_widgets.dart';

/// Role-verified router wrapper that directs authenticated users straight into
/// their dedicated IntelliCareer dashboard.
class RoleDashboardScreen extends StatelessWidget {
  const RoleDashboardScreen({
    super.key,
    required this.expectedRole,
    required this.authController,
  });

  final UserRole expectedRole;
  final AuthController authController;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: authController,
      builder: (context, _) {
        final user = authController.currentUser;
        final isAuthorized = authController.canAccessDashboard(expectedRole);

        if (!isAuthorized || user == null) {
          return Scaffold(
            backgroundColor: AppColors.lightBlue,
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Container(
                  margin: const EdgeInsets.all(24),
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    color: AppColors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.softBlue),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StatusBanner(
                        key: const Key('unauthorized_access_banner'),
                        tone: BannerTone.error,
                        title: 'Unauthorized Access Prevented',
                        message:
                            expectedRole == UserRole.studentCoordinator &&
                                user != null &&
                                user.isCoordinatorRevoked
                            ? 'Your Student Coordinator appointment has been revoked. Access to the Student Coordinator dashboard is disabled.'
                            : 'You do not have permission to view this dashboard. Please sign in with an authorized account.',
                      ),
                      const SizedBox(height: 18),
                      if (user != null &&
                          expectedRole == UserRole.studentCoordinator &&
                          authController.canAccessDashboard(
                            UserRole.student,
                          )) ...[
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            key: const Key(
                              'fallback_to_student_dashboard_button',
                            ),
                            onPressed: () {
                              authController.selectActiveRole(UserRole.student);
                              Navigator.of(context).pushNamedAndRemoveUntil(
                                AppRoutes.studentDashboard,
                                (route) => false,
                              );
                            },
                            child: const Text('Continue to Student Dashboard'),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.of(context).pushNamedAndRemoveUntil(
                              AppRoutes.login,
                              (route) => false,
                            );
                          },
                          child: const Text('Return to Login'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        // Restore this user's saved theme & notification preferences when entering.
        UserPreferencesService.instance.ensureLoadedForUser(
          user.uid,
          isFirebaseReady: authController.isFirebaseReady,
        );

        return switch (expectedRole) {
          UserRole.student => StudentPortalScreen(
            user: user,
            authController: authController,
          ),
          UserRole.studentCoordinator => StudentCoordinatorPortalScreen(
            user: user,
            authController: authController,
          ),
          UserRole.staffAdvisor => StaffAdvisorPortalScreen(
            user: user,
            authController: authController,
          ),
          UserRole.placementCoordinator => PlacementCoordinatorPortalScreen(
            user: user,
            authController: authController,
          ),
          UserRole.administrator => _AdministratorPortal(
            user: user,
            authController: authController,
          ),
        };
      },
    );
  }
}

enum _AdministratorPortalPage { overview, profile, settings }

class _AdministratorPortal extends StatefulWidget {
  const _AdministratorPortal({
    required this.user,
    required this.authController,
  });

  final UserProfile user;
  final AuthController authController;

  @override
  State<_AdministratorPortal> createState() => _AdministratorPortalState();
}

class _AdministratorPortalState extends State<_AdministratorPortal> {
  _AdministratorPortalPage _activePage = _AdministratorPortalPage.overview;

  static const List<PortalNavItem> _navItems = [
    PortalNavItem(
      id: 'overview',
      navLabel: 'Dashboard',
      title: 'Administrator Dashboard',
      icon: Icons.admin_panel_settings_outlined,
    ),
    PortalNavItem(
      id: 'profile',
      navLabel: 'My Profile',
      title: 'My Profile',
      icon: Icons.person_outline_rounded,
      itemKey: Key('administrator_nav_profile'),
    ),
    PortalNavItem(
      id: 'settings',
      navLabel: 'Settings',
      title: 'Settings',
      icon: Icons.settings_outlined,
      itemKey: Key('administrator_nav_settings'),
    ),
  ];

  Future<void> _handleLogout() async {
    await widget.authController.signOut();
    if (!mounted) return;
    Navigator.of(context)
        .pushNamedAndRemoveUntil(AppRoutes.login, (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    final isCompactMobile = MediaQuery.sizeOf(context).width < 560;
    final title = switch (_activePage) {
      _AdministratorPortalPage.overview => 'Administrator Dashboard',
      _AdministratorPortalPage.profile => 'My Profile',
      _AdministratorPortalPage.settings => 'Settings',
    };

    return PortalShell(
      user: widget.user,
      roleLabel: 'Administrator',
      navItems: _navItems,
      activeId: _activePage.name,
      pageTitle: title,
      titleKey: _activePage == _AdministratorPortalPage.overview
          ? const Key('dashboard_title_administrator')
          : null,
      showBackButton: _activePage != _AdministratorPortalPage.overview,
      onBack: () =>
          setState(() => _activePage = _AdministratorPortalPage.overview),
      onSelectItem: (id) => setState(
        () => _activePage = _AdministratorPortalPage.values.firstWhere(
          (page) => page.name == id,
        ),
      ),
      onLogout: _handleLogout,
      accountMenuSignOutOnly: true,
      headerActions: [
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: isCompactMobile
              ? IconButton(
                  key: const Key('admin_provision_user_nav'),
                  tooltip: 'Provision Account',
                  onPressed: () =>
                      Navigator.of(context).pushNamed(AppRoutes.roleSelection),
                  icon: const Icon(Icons.person_add_alt_1_outlined),
                )
              : TextButton.icon(
                  key: const Key('admin_provision_user_nav'),
                  onPressed: () =>
                      Navigator.of(context).pushNamed(AppRoutes.roleSelection),
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                  label: const Text('Provision Account'),
                ),
        ),
      ],
      body: switch (_activePage) {
        _AdministratorPortalPage.overview => _buildOverview(),
        _AdministratorPortalPage.profile => RoleMyProfilePage(
          user: widget.user,
          profileRole: UserRole.administrator,
          authController: widget.authController,
        ),
        _AdministratorPortalPage.settings => PortalSettingsView(
          user: widget.user,
          authController: widget.authController,
          activeRole: UserRole.administrator,
          activeRoleLabel: 'Administrator',
          onLogout: _handleLogout,
        ),
      },
    );
  }

  Widget _buildOverview() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome, ${widget.user.name}',
                  style: const TextStyle(
                    color: AppColors.darkNavyBlue,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${widget.user.email} • ${widget.user.accountStatus.displayLabel}',
                  style: const TextStyle(
                    color: AppColors.greyBlue,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, constraints) {
              final adminApprovals = PortalCard(
                key: const Key('pending_admin_approval_section'),
                child: PendingApprovalsSection(
                  authController: widget.authController,
                  approverRole: UserRole.administrator,
                  pendingRoleFilter: UserRole.administrator,
                ),
              );
              final placementApprovals = PortalCard(
                key: const Key(
                  'pending_placement_coordinator_approval_section',
                ),
                child: PendingApprovalsSection(
                  authController: widget.authController,
                  approverRole: UserRole.administrator,
                  pendingRoleFilter: UserRole.placementCoordinator,
                ),
              );

              if (constraints.maxWidth >= 960) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: adminApprovals),
                    const SizedBox(width: 16),
                    Expanded(child: placementApprovals),
                  ],
                );
              }

              return Column(
                children: [
                  adminApprovals,
                  const SizedBox(height: 16),
                  placementApprovals,
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
