import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../models/student_profile.dart';
import '../../models/user_profile.dart';
import '../../models/user_role.dart';
import '../../routing/app_routes.dart';
import '../../services/auth_controller.dart';
import '../../widgets/portal_shared_views.dart';
import '../../widgets/portal_shell.dart';
import '../../widgets/role_profile_page.dart';
import '../dashboards/student_coordinator_dashboard_view.dart';
import '../student/student_portal_nav.dart';
import '../student/pages/student_module_pages.dart';
import '../student/widgets/student_portal_widgets.dart';

/// Independent navigation destinations for the Student Coordinator Portal.
enum StudentCoordinatorPortalPage {
  dashboard(
    title: 'Student Coordinator Dashboard',
    navLabel: 'Dashboard',
    icon: Icons.dashboard_rounded,
  ),
  profile(
    title: 'My Profile',
    navLabel: 'My Profile',
    icon: Icons.person_outline_rounded,
  ),
  assignedStudents(
    title: 'Assigned Students',
    navLabel: 'Assigned Students',
    icon: Icons.groups_outlined,
  ),
  groupMonitoring(
    title: 'Group Monitoring',
    navLabel: 'Group Monitoring',
    icon: Icons.monitor_heart_outlined,
  ),
  studentProgress(
    title: 'Student Progress',
    navLabel: 'Student Progress',
    icon: Icons.trending_up_rounded,
  ),
  assessmentMonitoring(
    title: 'Assessment Monitoring',
    navLabel: 'Assessment Monitoring',
    icon: Icons.quiz_outlined,
  ),
  skillGaps(
    title: 'Skill Gaps',
    navLabel: 'Skill Gaps',
    icon: Icons.analytics_outlined,
  ),
  placementReadiness(
    title: 'Placement Readiness',
    navLabel: 'Placement Readiness',
    icon: Icons.verified_outlined,
  ),
  trainingAndDevelopment(
    title: 'Training & Development',
    navLabel: 'Training & Development',
    icon: Icons.school_outlined,
  ),
  companyPrep(
    title: 'Company Preparation',
    navLabel: 'Company Preparation',
    icon: Icons.business_center_outlined,
  ),
  quizAndAssessment(
    title: 'Quiz & Assessment',
    navLabel: 'Quiz & Assessment',
    icon: Icons.quiz_outlined,
  ),
  mockInterview(
    title: 'Mock Interview',
    navLabel: 'Mock Interview',
    icon: Icons.mic_none_rounded,
  ),
  announcements(
    title: 'Placement Announcements',
    navLabel: 'Announcements',
    icon: Icons.campaign_outlined,
  ),
  placementQa(
    title: 'Placement Q&A',
    navLabel: 'Placement Q&A',
    icon: Icons.question_answer_outlined,
  ),
  settings(
    title: 'Settings',
    navLabel: 'Settings',
    icon: Icons.settings_outlined,
  );

  const StudentCoordinatorPortalPage({
    required this.title,
    required this.navLabel,
    required this.icon,
  });

  final String title;
  final String navLabel;
  final IconData icon;
}

/// Dedicated responsive Student Coordinator Dashboard with its own role-specific
/// collapsible sidebar, back navigation, and live Firestore group monitoring.
class StudentCoordinatorPortalScreen extends StatefulWidget {
  const StudentCoordinatorPortalScreen({
    super.key,
    required this.user,
    required this.authController,
  });

  final UserProfile user;
  final AuthController authController;

  @override
  State<StudentCoordinatorPortalScreen> createState() =>
      _StudentCoordinatorPortalScreenState();
}

class _StudentCoordinatorPortalScreenState
    extends State<StudentCoordinatorPortalScreen> {
  StudentCoordinatorPortalPage _activePage =
      StudentCoordinatorPortalPage.dashboard;
  final List<StudentCoordinatorPortalPage> _history = [];
  bool _inNestedDetail = false;
  bool _showingProfile = false;
  bool _previousWasProfile = false;
  int _backRequestToken = 0;

  static final List<PortalNavItem> _navItems = StudentCoordinatorPortalPage
      .values
      .where(
        (page) =>
            page != StudentCoordinatorPortalPage.groupMonitoring &&
            page != StudentCoordinatorPortalPage.assignedStudents &&
            page != StudentCoordinatorPortalPage.skillGaps &&
            page != StudentCoordinatorPortalPage.placementReadiness &&
            page != StudentCoordinatorPortalPage.placementQa,
      )
      .map(
        (p) => PortalNavItem(
          id: p.name,
          navLabel: p.navLabel,
          title: p.title,
          icon: p.icon,
          itemKey: Key('coordinator_nav_${p.name}'),
        ),
      )
      .toList(growable: false);

  void _navigateTo(StudentCoordinatorPortalPage page) {
    if (!_showingProfile && page == _activePage && !_inNestedDetail) return;
    setState(() {
      _previousWasProfile = _showingProfile;
      if (!_showingProfile && _activePage != page) {
        _history.add(_activePage);
      }
      _showingProfile = false;
      _activePage = page;
      _inNestedDetail = false;
    });
  }

  void _openProfile() {
    if (_showingProfile) return;
    setState(() {
      _previousWasProfile = false;
      _showingProfile = true;
      _inNestedDetail = false;
    });
  }

  void _handleBack() {
    if (_showingProfile) {
      setState(() => _showingProfile = false);
      return;
    }
    if (_inNestedDetail) {
      setState(() {
        _backRequestToken++;
      });
      return;
    }
    if (_previousWasProfile) {
      setState(() {
        _previousWasProfile = false;
        _showingProfile = true;
      });
      return;
    }
    setState(() {
      if (_history.isNotEmpty) {
        _activePage = _history.removeLast();
      } else {
        _activePage = StudentCoordinatorPortalPage.dashboard;
      }
    });
  }

  Future<void> _handleLogout() async {
    await widget.authController.signOut();
    if (!mounted) return;
    Navigator.of(context)
        .pushNamedAndRemoveUntil(AppRoutes.login, (route) => false);
  }

  CoordinatorDashboardSection _sectionForPage(
    StudentCoordinatorPortalPage page,
  ) {
    return switch (page) {
      StudentCoordinatorPortalPage.assignedStudents =>
        CoordinatorDashboardSection.assignedStudents,
      StudentCoordinatorPortalPage.groupMonitoring =>
        CoordinatorDashboardSection.groupMonitoring,
      StudentCoordinatorPortalPage.studentProgress =>
        CoordinatorDashboardSection.studentProgress,
      StudentCoordinatorPortalPage.skillGaps =>
        CoordinatorDashboardSection.skillGaps,
      StudentCoordinatorPortalPage.placementReadiness =>
        CoordinatorDashboardSection.placementReadiness,
      _ => CoordinatorDashboardSection.overview,
    };
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final canSwitchToStudent =
        user.hasRole(UserRole.student) &&
        user.hasRole(UserRole.studentCoordinator);
    final isCompact = MediaQuery.sizeOf(context).width < 640;

    return PortalShell(
      user: user,
      roleLabel: 'Student Coordinator',
      navItems: _navItems,
      activeId: _showingProfile
          ? StudentCoordinatorPortalPage.profile.name
          : _activePage.name,
      pageTitle: _showingProfile ? 'My Profile' : _activePage.title,
      titleKey:
          !_showingProfile &&
              _activePage == StudentCoordinatorPortalPage.dashboard
          ? const Key('dashboard_title_student_coordinator')
          : null,
      showBackButton:
          _showingProfile ||
          _inNestedDetail ||
          _activePage != StudentCoordinatorPortalPage.dashboard,
      onBack: _handleBack,
      onSelectItem: (id) {
        final target = StudentCoordinatorPortalPage.values.firstWhere(
          (e) => e.name == id,
        );
        if (target == StudentCoordinatorPortalPage.profile) {
          _openProfile();
        } else {
          _navigateTo(target);
        }
      },
      onOpenNotifications: () =>
          _navigateTo(StudentCoordinatorPortalPage.announcements),
      onOpenProfile: _openProfile,
      onOpenSettings: () => _navigateTo(StudentCoordinatorPortalPage.settings),
      onLogout: _handleLogout,
      accountMenuSignOutOnly: true,
      headerActions: [
        if (canSwitchToStudent)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: isCompact
                ? IconButton(
                    key: const Key('switch_to_student_dashboard_button'),
                    tooltip: 'Switch to Student View',
                    onPressed: () {
                      Navigator.of(context)
                          .pushReplacementNamed(AppRoutes.studentDashboard);
                    },
                    icon: const Icon(
                      Icons.swap_horiz_rounded,
                      color: AppColors.brightCyanBlue,
                    ),
                  )
                : TextButton.icon(
                    key: const Key('switch_to_student_dashboard_button'),
                    onPressed: () {
                      Navigator.of(context)
                          .pushReplacementNamed(AppRoutes.studentDashboard);
                    },
                    icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                    label: const Text('Switch to Student View'),
                  ),
          ),
      ],
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_showingProfile) {
      return RoleMyProfilePage(
        user: widget.user,
        profileRole: UserRole.studentCoordinator,
        authController: widget.authController,
        onSwitchToStudentView: widget.user.hasRole(UserRole.student)
            ? () {
                Navigator.of(context)
                    .pushReplacementNamed(AppRoutes.studentDashboard);
              }
            : null,
      );
    }
    switch (_activePage) {
      case StudentCoordinatorPortalPage.profile:
        return RoleMyProfilePage(
          user: widget.user,
          profileRole: UserRole.studentCoordinator,
          authController: widget.authController,
          onSwitchToStudentView: widget.user.hasRole(UserRole.student)
              ? () {
                  Navigator.of(context)
                      .pushReplacementNamed(AppRoutes.studentDashboard);
                }
              : null,
        );
      case StudentCoordinatorPortalPage.dashboard:
      case StudentCoordinatorPortalPage.assignedStudents:
      case StudentCoordinatorPortalPage.groupMonitoring:
      case StudentCoordinatorPortalPage.studentProgress:
      case StudentCoordinatorPortalPage.skillGaps:
      case StudentCoordinatorPortalPage.placementReadiness:
        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: PortalCard(
            child: StudentCoordinatorDashboardView(
              user: widget.user,
              authController: widget.authController,
              activeSection: _sectionForPage(_activePage),
              backRequestToken: _backRequestToken,
              onDetailStateChanged: (inDetail) {
                if (mounted && _inNestedDetail != inDetail) {
                  setState(() => _inNestedDetail = inDetail);
                }
              },
              onSectionChanged: (section) {
                final mapped = switch (section) {
                  CoordinatorDashboardSection.overview =>
                    StudentCoordinatorPortalPage.dashboard,
                  CoordinatorDashboardSection.assignedStudents =>
                    StudentCoordinatorPortalPage.assignedStudents,
                  CoordinatorDashboardSection.groupMonitoring =>
                    StudentCoordinatorPortalPage.groupMonitoring,
                  CoordinatorDashboardSection.studentProgress =>
                    StudentCoordinatorPortalPage.studentProgress,
                  CoordinatorDashboardSection.skillGaps =>
                    StudentCoordinatorPortalPage.skillGaps,
                  CoordinatorDashboardSection.placementReadiness =>
                    StudentCoordinatorPortalPage.placementReadiness,
                };
                _navigateTo(mapped);
              },
            ),
          ),
        );

      case StudentCoordinatorPortalPage.trainingAndDevelopment:
      case StudentCoordinatorPortalPage.companyPrep:
      case StudentCoordinatorPortalPage.quizAndAssessment:
      case StudentCoordinatorPortalPage.mockInterview:
        final studentPage = switch (_activePage) {
          StudentCoordinatorPortalPage.trainingAndDevelopment =>
            StudentPortalPage.trainingAndDevelopment,
          StudentCoordinatorPortalPage.companyPrep =>
            StudentPortalPage.companyPrep,
          StudentCoordinatorPortalPage.quizAndAssessment =>
            StudentPortalPage.quizAndAssessment,
          StudentCoordinatorPortalPage.mockInterview =>
            StudentPortalPage.mockInterview,
          _ => throw StateError(
            'Unsupported Student Coordinator feature page.',
          ),
        };
        return StudentModulePage(
          page: studentPage,
          user: widget.user,
          profile: StudentProfile.fromUserProfile(widget.user),
          authController: widget.authController,
          onNavigate: (page) {
            if (page == StudentPortalPage.profile) _openProfile();
          },
          onLogout: _handleLogout,
        );

      case StudentCoordinatorPortalPage.assessmentMonitoring:
        return const PortalPendingModuleView(
          title: 'Assessment Monitoring',
          subtitle: 'Group-level assessment participation metrics for your assigned class.',
          icon: Icons.quiz_outlined,
          emptyTitle: 'Assessment participation data is not yet available',
          emptyMessage: 'Once the assessment backend collection is connected, permitted group participation rates and completion summaries will appear here automatically. Protected individual assessment results remain restricted.',
          capabilities: [
            'Participation Rate Summary',
            'Group Completion Status',
            'Topic-level Weak Area Trends',
          ],
        );

      case StudentCoordinatorPortalPage.announcements:
        return PortalAnnouncementsReadView(
          userUid: widget.user.uid,
          isFirebaseReady: widget.authController.isFirebaseReady,
          publishedOnly: true,
          includeDrives: true,
          title: 'Placement Announcements & Activities',
          subtitle: 'Live published placement drives, deadlines, and instructions for your assigned group.',
        );

      case StudentCoordinatorPortalPage.placementQa:
        return const PortalPendingModuleView(
          title: 'Placement-Related Questions & Answers',
          subtitle: 'Facilitate communication between students in your assigned group and placement authorities.',
          icon: Icons.question_answer_outlined,
          emptyTitle: 'Placement Q&A service is not yet connected',
          emptyMessage: 'No Q&A records are stored yet because the placement Q&A Firestore collection and security rules have not been deployed.',
          capabilities: [
            'Student Questions Feed',
            'Coordinator Clarifications',
            'Escalation to Placement Authorities',
          ],
        );

      case StudentCoordinatorPortalPage.settings:
        return PortalSettingsView(
          user: widget.user,
          authController: widget.authController,
          activeRole: UserRole.studentCoordinator,
          activeRoleLabel: 'Student Coordinator',
          onLogout: _handleLogout,
        );
    }
  }
}
