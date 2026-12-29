import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../models/placement_models.dart';
import '../../models/student_profile.dart';
import '../../models/user_profile.dart';
import '../../models/user_role.dart';
import '../../routing/app_routes.dart';
import '../../services/auth_controller.dart';
import '../../services/placement_service.dart';
import '../../services/recruitment_email_analyzer_service.dart';
import '../../widgets/pending_approvals_section.dart';
import '../../widgets/portal_shared_views.dart';
import '../../widgets/portal_shell.dart';
import '../../widgets/role_profile_page.dart';
import '../student/widgets/student_portal_widgets.dart';
import 'pages/company_management_page.dart';
import 'pages/eligibility_matching_page.dart';
import 'pages/jobs_and_drives_page.dart';
import 'pages/placement_announcements_page.dart';
import 'pages/placement_overview_page.dart';
import 'pages/placement_question_management_page.dart';
import 'pages/placement_readiness_page.dart';
import 'pages/placement_reports_page.dart';
import 'pages/placement_students_page.dart';
import 'pages/recruitment_email_analyzer_page.dart';
import 'placement_portal_nav.dart';

/// Responsive Placement Coordinator Management Portal using the shared
/// collapsible [PortalShell], with independent role-specific sidebar navigation
/// and back-arrow history support.
class PlacementCoordinatorPortalScreen extends StatefulWidget {
  const PlacementCoordinatorPortalScreen({
    super.key,
    required this.user,
    required this.authController,
    this.placementService,
    this.analyzerService,
  });

  final UserProfile user;
  final AuthController authController;
  final PlacementService? placementService;
  final RecruitmentEmailAnalyzerService? analyzerService;

  @override
  State<PlacementCoordinatorPortalScreen> createState() =>
      _PlacementCoordinatorPortalScreenState();
}

class _PlacementCoordinatorPortalScreenState
    extends State<PlacementCoordinatorPortalScreen> {
  late final PlacementService _placementService;
  late final RecruitmentEmailAnalyzerService _analyzerService;

  PlacementPortalPage _activePage = PlacementPortalPage.overview;
  final List<PlacementPortalPage> _history = [];
  bool _onlyReadyStudents = false;
  bool _inStudentDetail = false;
  bool _showingProfile = false;
  bool _previousWasProfile = false;
  int _studentDetailBackToken = 0;
  JobOpportunity? _eligibilityJob;

  final List<StreamSubscription<dynamic>> _subs = [];
  StreamSubscription<Map<String, StudentProfile>>? _profilesSub;

  List<UserProfile> _students = const [];
  Map<String, StudentProfile> _profilesByUid = const {};
  List<CompanyRecord> _companies = const [];
  List<JobOpportunity> _jobs = const [];
  List<RecruitmentDrive> _drives = const [];
  List<PlacementAnnouncement> _announcements = const [];

  static final List<PortalNavItem> _navItems = PlacementPortalPage.values
      .where(
        (page) =>
            page != PlacementPortalPage.reports &&
            page != PlacementPortalPage.approvals &&
            page != PlacementPortalPage.companies,
      )
      .map(
        (item) => PortalNavItem(
          id: item.name,
          navLabel: item.navLabel,
          title: item.title,
          icon: item.icon,
          itemKey: Key('placement_nav_${item.name}'),
        ),
      )
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    _placementService = widget.placementService ?? PlacementService();
    _analyzerService =
        widget.analyzerService ?? RecruitmentEmailAnalyzerService();
    if (widget.authController.isFirebaseReady) {
      _subscribeStreams();
    }
  }

  void _subscribeStreams() {
    try {
      _subs.add(
        _placementService.watchAllApprovedStudents().listen((students) {
          if (!mounted) return;
          setState(() => _students = students);
          _profilesSub?.cancel();
          _profilesSub = _placementService
              .watchAllStudentProfilesMap(students)
              .listen((profiles) {
                if (!mounted) return;
                setState(() => _profilesByUid = profiles);
              }, onError: (_) {});
        }, onError: (_) {}),
      );
      _subs.add(
        _placementService.watchCompanies().listen((items) {
          if (!mounted) return;
          setState(() => _companies = items);
        }, onError: (_) {}),
      );
      _subs.add(
        _placementService.watchJobs().listen((items) {
          if (!mounted) return;
          setState(() => _jobs = items);
        }, onError: (_) {}),
      );
      _subs.add(
        _placementService.watchDrives().listen((items) {
          if (!mounted) return;
          setState(() => _drives = items);
        }, onError: (_) {}),
      );
      _subs.add(
        _placementService.watchAnnouncements().listen((items) {
          if (!mounted) return;
          setState(() => _announcements = items);
        }, onError: (_) {}),
      );
    } catch (_) {
      // Safe fallback when running in widget tests without live Firebase.
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _profilesSub?.cancel();
    super.dispose();
  }

  void _navigate(PlacementPortalPage page) {
    setState(() {
      _previousWasProfile = _showingProfile;
      if (!_showingProfile && _activePage != page) {
        _history.add(_activePage);
      }
      _showingProfile = false;
      _activePage = page;
      _inStudentDetail = false;
      if (page != PlacementPortalPage.students) {
        _onlyReadyStudents = false;
      }
    });
  }

  void _openProfile() {
    if (_showingProfile) return;
    setState(() {
      _previousWasProfile = false;
      _showingProfile = true;
      _inStudentDetail = false;
    });
  }

  void _handleBack() {
    if (_showingProfile) {
      setState(() => _showingProfile = false);
      return;
    }
    if (_activePage == PlacementPortalPage.students && _inStudentDetail) {
      setState(() {
        _studentDetailBackToken++;
        _inStudentDetail = false;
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
      _inStudentDetail = false;
      if (_history.isNotEmpty) {
        _activePage = _history.removeLast();
      } else {
        _activePage = PlacementPortalPage.overview;
      }
      if (_activePage != PlacementPortalPage.students) {
        _onlyReadyStudents = false;
      }
    });
  }

  Future<void> _handleLogout() async {
    await widget.authController.signOut();
    if (!mounted) return;
    Navigator.of(context)
        .pushNamedAndRemoveUntil(AppRoutes.login, (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    final showBack =
        _showingProfile ||
        _inStudentDetail ||
        _activePage != PlacementPortalPage.overview;
    final pageTitle = _showingProfile
        ? 'My Profile'
        : (_activePage == PlacementPortalPage.students && _inStudentDetail
              ? 'Student Details'
              : _activePage.title);

    return PortalShell(
      user: widget.user,
      roleLabel: 'Placement Coordinator',
      navItems: _navItems,
      activeId: _showingProfile
          ? PlacementPortalPage.profile.name
          : _activePage.name,
      pageTitle: pageTitle,
      titleKey: !_showingProfile && _activePage == PlacementPortalPage.overview
          ? const Key('dashboard_title_placement_coordinator')
          : null,
      showBackButton: showBack,
      onBack: _handleBack,
      onSelectItem: (id) {
        final target = PlacementPortalPage.values.firstWhere(
          (e) => e.name == id,
        );
        if (target == PlacementPortalPage.profile) {
          _openProfile();
        } else {
          _navigate(target);
        }
      },
      onOpenNotifications: () => _navigate(PlacementPortalPage.announcements),
      onOpenProfile: _openProfile,
      onOpenSettings: () => _navigate(PlacementPortalPage.settings),
      onLogout: _handleLogout,
      accountMenuSignOutOnly: true,
      body: _showingProfile
          ? RoleMyProfilePage(
              user: widget.user,
              profileRole: UserRole.placementCoordinator,
              authController: widget.authController,
            )
          : _buildActivePage(),
    );
  }

  Widget _buildActivePage() {
    return switch (_activePage) {
      PlacementPortalPage.overview => PlacementOverviewPage(
        user: widget.user,
        authController: widget.authController,
        students: _students,
        profilesByUid: _profilesByUid,
        onNavigate: _navigate,
        onOpenPlacementReadyStudents: () {
          setState(() {
            _history.add(_activePage);
            _onlyReadyStudents = true;
            _activePage = PlacementPortalPage.students;
          });
        },
      ),
      PlacementPortalPage.profile => RoleMyProfilePage(
        user: widget.user,
        profileRole: UserRole.placementCoordinator,
        authController: widget.authController,
      ),
      PlacementPortalPage.emailAnalyzer => RecruitmentEmailAnalyzerPage(
        placementService: _placementService,
        analyzerService: _analyzerService,
        coordinatorUid: widget.user.uid,
        onSaved: () {},
      ),
      PlacementPortalPage.companies => CompanyManagementPage(
        placementService: _placementService,
        coordinatorUid: widget.user.uid,
        companies: _companies,
        jobs: _jobs,
        drives: _drives,
      ),
      PlacementPortalPage.jobsAndDrives => JobsAndDrivesPage(
        placementService: _placementService,
        coordinatorUid: widget.user.uid,
        companies: _companies,
        jobs: _jobs,
        drives: _drives,
        onCheckEligibility: (job) {
          setState(() {
            _history.add(_activePage);
            _eligibilityJob = job;
            _activePage = PlacementPortalPage.eligibility;
          });
        },
      ),
      PlacementPortalPage.students => PlacementStudentsPage(
        students: _students,
        profilesByUid: _profilesByUid,
        onlyReadyInitial: _onlyReadyStudents,
        backRequestToken: _studentDetailBackToken,
        onDetailStateChanged: (inDetail) {
          if (mounted && _inStudentDetail != inDetail) {
            setState(() => _inStudentDetail = inDetail);
          }
        },
      ),
      PlacementPortalPage.readiness => PlacementReadinessPage(
        students: _students,
        profilesByUid: _profilesByUid,
      ),
      PlacementPortalPage.eligibility => EligibilityMatchingPage(
        jobs: _jobs,
        students: _students,
        profilesByUid: _profilesByUid,
        initialJob: _eligibilityJob,
      ),
      PlacementPortalPage.reports => PlacementReportsPage(
        students: _students,
        profilesByUid: _profilesByUid,
        companies: _companies,
        jobs: _jobs,
        drives: _drives,
      ),
      PlacementPortalPage.announcements => PlacementAnnouncementsPage(
        placementService: _placementService,
        coordinatorUid: widget.user.uid,
        announcements: _announcements,
        companies: _companies,
      ),
      PlacementPortalPage.placementQa => PlacementQuestionManagementPage(
        placementService: _placementService,
        coordinatorUid: widget.user.uid,
        companies: _companies,
      ),
      PlacementPortalPage.approvals => SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: PortalCard(
          child: PendingApprovalsSection(
            authController: widget.authController,
            approverRole: UserRole.placementCoordinator,
          ),
        ),
      ),
      PlacementPortalPage.settings => PortalSettingsView(
        user: widget.user,
        authController: widget.authController,
        activeRole: UserRole.placementCoordinator,
        activeRoleLabel: 'Placement Coordinator',
        onLogout: _handleLogout,
      ),
    };
  }
}
