import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../models/student_profile.dart';
import '../../models/user_profile.dart';
import '../../models/user_role.dart';
import '../../routing/app_routes.dart';
import '../../services/auth_controller.dart';
import '../../services/student_profile_service.dart';
import '../../widgets/portal_shared_views.dart';
import '../../widgets/portal_shell.dart';
import 'pages/student_dashboard_home_page.dart';
import 'pages/student_module_pages.dart';
import 'pages/student_profile_page.dart';
import 'student_portal_nav.dart';

/// Complete IntelliCareer Student Portal with responsive collapsible sidebar
/// navigation, back navigation history, top bar, home dashboard,
/// Firestore-backed My Profile (preserved without duplication), and modules.
class StudentPortalScreen extends StatefulWidget {
  const StudentPortalScreen({
    super.key,
    required this.user,
    required this.authController,
    this.profileService,
  });

  final UserProfile user;
  final AuthController authController;
  final StudentProfileService? profileService;

  @override
  State<StudentPortalScreen> createState() => _StudentPortalScreenState();
}

class _StudentPortalScreenState extends State<StudentPortalScreen> {
  late final StudentProfileService _profileService;
  late StudentProfile _profile;
  String? _staffAdvisorName;
  bool _isLoadingProfile = true;

  StudentPortalPage _activePage = StudentPortalPage.dashboard;
  final List<StudentPortalPage> _history = [];
  bool _openProfileInEditMode = false;

  static final List<PortalNavItem> _navItems = StudentPortalPage.values
      .map(
        (item) => PortalNavItem(
          id: item.name,
          navLabel: item.navLabel,
          title: item.title,
          icon: item.icon,
          itemKey: Key('student_nav_${item.name}'),
        ),
      )
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    _profileService = widget.profileService ?? StudentProfileService();
    _profile = StudentProfile.fromUserProfile(widget.user);
    _loadProfileData();
  }

  Future<void> _loadProfileData() async {
    final loaded = await _profileService.loadProfile(widget.user);
    final advisorName = await _profileService.fetchStaffAdvisorName(
      widget.user.assignedStaffAdvisorUid,
    );
    if (!mounted) return;
    setState(() {
      _profile = loaded;
      _staffAdvisorName = advisorName;
      _isLoadingProfile = false;
    });
  }

  Future<void> _handleSaveProfile(StudentProfile updated) async {
    await _profileService.saveProfile(updated);
    await widget.authController.refreshCurrentUserProfile();
    if (!mounted) return;
    setState(() {
      _profile = updated;
    });
  }

  Future<void> _handleLogout() async {
    await widget.authController.signOut();
    if (!mounted) return;
    Navigator.of(context)
        .pushNamedAndRemoveUntil(AppRoutes.login, (route) => false);
  }

  void _selectPage(StudentPortalPage page, {bool editProfile = false}) {
    setState(() {
      if (_activePage != page) {
        _history.add(_activePage);
      }
      _activePage = page;
      _openProfileInEditMode = page == StudentPortalPage.profile && editProfile;
    });
  }

  void _handleBack() {
    setState(() {
      _openProfileInEditMode = false;
      if (_history.isNotEmpty) {
        _activePage = _history.removeLast();
      } else {
        _activePage = StudentPortalPage.dashboard;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isCompact = MediaQuery.sizeOf(context).width < 640;

    return PortalShell(
      user: widget.user,
      displayName: _profile.fullName,
      roleLabel: 'Student',
      navItems: _navItems,
      activeId: _activePage.name,
      pageTitle: _activePage.title,
      titleKey: _activePage == StudentPortalPage.dashboard
          ? const Key('dashboard_title_student')
          : null,
      showBackButton: _activePage != StudentPortalPage.dashboard,
      onBack: _handleBack,
      onSelectItem: (id) {
        final target = StudentPortalPage.values.firstWhere(
          (item) => item.name == id,
        );
        _selectPage(target);
      },
      onOpenNotifications: () => _selectPage(StudentPortalPage.notifications),
      onOpenProfile: () => _selectPage(StudentPortalPage.profile),
      onOpenSettings: () => _selectPage(StudentPortalPage.settings),
      onLogout: _handleLogout,
      logoutLabel: 'Logout',
      accountMenuSignOutOnly: true,
      headerActions: [
        if (widget.user.hasRole(UserRole.studentCoordinator))
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: isCompact
                ? IconButton(
                    key: const Key('switch_to_coordinator_dashboard_button'),
                    tooltip: 'Switch to Coordinator View',
                    onPressed: () {
                      Navigator.of(context).pushReplacementNamed(
                        AppRoutes.studentCoordinatorDashboard,
                      );
                    },
                    icon: const Icon(
                      Icons.swap_horiz_rounded,
                      color: AppColors.brightCyanBlue,
                    ),
                  )
                : TextButton.icon(
                    key: const Key('switch_to_coordinator_dashboard_button'),
                    onPressed: () {
                      Navigator.of(context).pushReplacementNamed(
                        AppRoutes.studentCoordinatorDashboard,
                      );
                    },
                    icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                    label: const Text('Switch to Coordinator View'),
                  ),
          ),
      ],
      body: _isLoadingProfile
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.brightCyanBlue),
            )
          : _buildActivePage(),
    );
  }

  Widget _buildActivePage() {
    switch (_activePage) {
      case StudentPortalPage.dashboard:
        return StudentDashboardHomePage(
          profile: _profile,
          onNavigate: _selectPage,
          onCompleteProfile: () =>
              _selectPage(StudentPortalPage.profile, editProfile: false),
        );
      case StudentPortalPage.profile:
        return StudentProfilePage(
          user: widget.user,
          profile: _profile,
          staffAdvisorName: _staffAdvisorName,
          initialEditMode: _openProfileInEditMode,
          onSave: _handleSaveProfile,
        );
      case StudentPortalPage.settings:
        return PortalSettingsView(
          user: widget.user,
          authController: widget.authController,
          activeRole: UserRole.student,
          onLogout: _handleLogout,
        );
      default:
        return StudentModulePage(
          page: _activePage,
          user: widget.user,
          profile: _profile,
          authController: widget.authController,
          onNavigate: _selectPage,
          onLogout: _handleLogout,
        );
    }
  }
}
