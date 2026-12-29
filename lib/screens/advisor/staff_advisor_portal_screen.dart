import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../models/account_status.dart';
import '../../models/coordinator_appointment.dart';
import '../../models/student_profile.dart';
import '../../models/user_profile.dart';
import '../../models/user_role.dart';
import '../../routing/app_routes.dart';
import '../../services/auth_controller.dart';
import '../../widgets/approved_students_section.dart';
import '../../widgets/pending_approvals_section.dart';
import '../../widgets/portal_shared_views.dart';
import '../../widgets/portal_shell.dart';
import '../../widgets/role_profile_page.dart';
import '../../widgets/status_banner.dart';
import 'staff_advisor_communication_page.dart';
import '../student/widgets/student_portal_widgets.dart';

/// Independent navigation destinations for the Staff Advisor Portal.
enum StaffAdvisorPortalPage {
  dashboard(
    title: 'Staff Advisor Dashboard',
    navLabel: 'Dashboard',
    icon: Icons.dashboard_rounded,
  ),
  profile(
    title: 'My Profile',
    navLabel: 'My Profile',
    icon: Icons.person_outline_rounded,
  ),
  studentCoordinators(
    title: 'Student Coordinators',
    navLabel: 'Student Coordinators',
    icon: Icons.verified_user_outlined,
  ),
  assignedStudents(
    title: 'Assigned Students',
    navLabel: 'Assigned Students',
    icon: Icons.groups_outlined,
  ),
  studentVerification(
    title: 'Student Verification',
    navLabel: 'Student Verification',
    icon: Icons.how_to_reg_outlined,
  ),
  studentProgress(
    title: 'Student Progress',
    navLabel: 'Student Progress',
    icon: Icons.trending_up_rounded,
  ),
  assessmentPerformance(
    title: 'Assessment Performance',
    navLabel: 'Assessment Performance',
    icon: Icons.quiz_outlined,
  ),
  skillGapAnalysis(
    title: 'Skill Gap Analysis',
    navLabel: 'Skill Gap Analysis',
    icon: Icons.analytics_outlined,
  ),
  placementReadiness(
    title: 'Placement Readiness',
    navLabel: 'Placement Readiness',
    icon: Icons.verified_outlined,
  ),
  groupMonitoring(
    title: 'Group Monitoring',
    navLabel: 'Group Monitoring',
    icon: Icons.monitor_heart_outlined,
  ),
  announcements(
    title: 'Announcements & Activities',
    navLabel: 'Announcements',
    icon: Icons.campaign_outlined,
  ),
  communication(
    title: 'Communication',
    navLabel: 'Communication',
    icon: Icons.forum_outlined,
  ),
  settings(
    title: 'Settings',
    navLabel: 'Settings',
    icon: Icons.settings_outlined,
  );

  const StaffAdvisorPortalPage({
    required this.title,
    required this.navLabel,
    required this.icon,
  });

  final String title;
  final String navLabel;
  final IconData icon;
}

const List<String> _advisorCoreAreas = [
  'DSA',
  'SQL',
  'Aptitude',
  'Communication',
  'System Design',
];

/// Dedicated responsive Staff Advisor Dashboard with its own role-specific
/// collapsible sidebar, back navigation, live Firestore metrics, and preserved
/// Student Verification + Student Coordinator Appointment workflows.
class StaffAdvisorPortalScreen extends StatefulWidget {
  const StaffAdvisorPortalScreen({
    super.key,
    required this.user,
    required this.authController,
  });

  final UserProfile user;
  final AuthController authController;

  @override
  State<StaffAdvisorPortalScreen> createState() =>
      _StaffAdvisorPortalScreenState();
}

class _StaffAdvisorPortalScreenState extends State<StaffAdvisorPortalScreen> {
  StaffAdvisorPortalPage _activePage = StaffAdvisorPortalPage.dashboard;
  final List<StaffAdvisorPortalPage> _history = [];
  UserProfile? _selectedStudent;
  bool _showingProfile = false;
  bool _previousWasProfile = false;

  StreamSubscription<List<UserProfile>>? _studentsSub;
  StreamSubscription<List<StudentCoordinatorAppointment>>? _appointmentsSub;
  final Map<String, StreamSubscription<StudentProfile>> _profileSubs = {};

  List<UserProfile> _students = const [];
  final Map<String, StudentProfile> _profilesByUid = {};
  List<StudentCoordinatorAppointment> _appointments = const [];
  bool _isLoadingStudents = true;
  bool _isLoadingAppointments = true;
  String? _studentsError;
  String? _appointmentsError;

  static final List<PortalNavItem> _navItems = StaffAdvisorPortalPage.values
      .where(
        (page) =>
            page != StaffAdvisorPortalPage.assignedStudents &&
            page != StaffAdvisorPortalPage.studentVerification &&
            page != StaffAdvisorPortalPage.skillGapAnalysis &&
            page != StaffAdvisorPortalPage.studentCoordinators &&
            page != StaffAdvisorPortalPage.communication,
      )
      .map(
        (p) => PortalNavItem(
          id: p.name,
          navLabel: p.navLabel,
          title: p.title,
          icon: p.icon,
          itemKey: Key('advisor_nav_${p.name}'),
        ),
      )
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    _subscribeStreams();
  }

  @override
  void dispose() {
    _studentsSub?.cancel();
    _appointmentsSub?.cancel();
    for (final sub in _profileSubs.values) {
      sub.cancel();
    }
    _profileSubs.clear();
    super.dispose();
  }

  void _subscribeStreams() {
    _studentsSub?.cancel();
    _appointmentsSub?.cancel();
    try {
      _studentsSub = widget.authController.watchApprovedStudents().listen(
        (items) {
          if (!mounted) return;
          final filtered =
              items
                  .where(
                    (s) =>
                        s.role == UserRole.student &&
                        s.accountStatus == AccountStatus.approved &&
                        s.assignedStaffAdvisorUid == widget.user.uid,
                  )
                  .toList()
                ..sort(
                  (a, b) =>
                      a.name.toLowerCase().compareTo(b.name.toLowerCase()),
                );
          _syncProfiles(filtered);
          setState(() {
            _students = filtered;
            _isLoadingStudents = false;
            _studentsError = null;
          });
        },
        onError: (Object _) {
          if (!mounted) return;
          setState(() {
            _isLoadingStudents = false;
            _studentsError = 'Unable to load approved students for your group.';
          });
        },
      );

      _appointmentsSub = widget.authController
          .watchCoordinatorAppointments()
          .listen(
            (items) {
              if (!mounted) return;
              setState(() {
                _appointments = items
                    .where((a) => a.assignedStaffAdvisorUid == widget.user.uid)
                    .toList();
                _isLoadingAppointments = false;
                _appointmentsError = null;
              });
            },
            onError: (Object _) {
              if (!mounted) return;
              setState(() {
                _isLoadingAppointments = false;
                _appointmentsError =
                    'Unable to load Student Coordinator appointments.';
              });
            },
          );
    } catch (_) {
      // Safe fallback in isolated widget tests without live Firebase.
    }
  }

  void _syncProfiles(List<UserProfile> students) {
    final activeUids = students.map((s) => s.uid).toSet();
    final stale = _profileSubs.keys
        .where((uid) => !activeUids.contains(uid))
        .toList();
    for (final uid in stale) {
      _profileSubs.remove(uid)?.cancel();
      _profilesByUid.remove(uid);
    }
    for (final student in students) {
      _profilesByUid.putIfAbsent(
        student.uid,
        () => StudentProfile.fromUserProfile(student),
      );
      if (_profileSubs.containsKey(student.uid)) continue;
      if (!widget.authController.isFirebaseReady) continue;
      _profileSubs[student.uid] = widget.authController
          .watchGroupStudentProfile(student)
          .listen((profile) {
            if (!mounted) return;
            setState(() => _profilesByUid[student.uid] = profile);
          }, onError: (_) {});
    }
  }

  StudentProfile _profileFor(UserProfile student) =>
      _profilesByUid[student.uid] ?? StudentProfile.fromUserProfile(student);

  bool _coversArea(StudentProfile profile, String area) {
    final needle = area.toLowerCase();
    for (final raw in profile.skills) {
      final s = raw.toLowerCase();
      if (s.contains(needle)) return true;
      if (needle == 'dsa' &&
          (s.contains('data structure') || s.contains('algorithm'))) {
        return true;
      }
      if (needle == 'sql' &&
          (s.contains('mysql') ||
              s.contains('postgres') ||
              s.contains('database'))) {
        return true;
      }
    }
    return false;
  }

  List<String> _missingAreasFor(StudentProfile profile) =>
      _advisorCoreAreas.where((a) => !_coversArea(profile, a)).toList();

  void _navigateTo(StaffAdvisorPortalPage page) {
    if (!_showingProfile && page == _activePage && _selectedStudent == null) {
      return;
    }
    setState(() {
      _previousWasProfile = _showingProfile;
      if (!_showingProfile && _activePage != page) {
        _history.add(_activePage);
      }
      _showingProfile = false;
      _activePage = page;
      _selectedStudent = null;
    });
  }

  void _openProfile() {
    if (_showingProfile) return;
    setState(() {
      _previousWasProfile = false;
      _showingProfile = true;
      _selectedStudent = null;
    });
  }

  void _handleBack() {
    if (_showingProfile) {
      setState(() => _showingProfile = false);
      return;
    }
    if (_selectedStudent != null) {
      setState(() => _selectedStudent = null);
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
        _activePage = StaffAdvisorPortalPage.dashboard;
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
        _selectedStudent != null ||
        _activePage != StaffAdvisorPortalPage.dashboard;
    final pageTitle = _showingProfile
        ? 'My Profile'
        : (_selectedStudent != null ? 'Student Details' : _activePage.title);

    return PortalShell(
      user: widget.user,
      roleLabel: 'Staff Advisor',
      navItems: _navItems,
      activeId: _showingProfile
          ? StaffAdvisorPortalPage.profile.name
          : _activePage.name,
      pageTitle: pageTitle,
      titleKey:
          !_showingProfile &&
              _activePage == StaffAdvisorPortalPage.dashboard &&
              _selectedStudent == null
          ? const Key('dashboard_title_staff_advisor')
          : null,
      showBackButton: showBack,
      onBack: _handleBack,
      onSelectItem: (id) {
        final target = StaffAdvisorPortalPage.values.firstWhere(
          (e) => e.name == id,
        );
        if (target == StaffAdvisorPortalPage.profile) {
          _openProfile();
        } else {
          _navigateTo(target);
        }
      },
      onOpenNotifications: () =>
          _navigateTo(StaffAdvisorPortalPage.announcements),
      onOpenProfile: _openProfile,
      onOpenSettings: () => _navigateTo(StaffAdvisorPortalPage.settings),
      onLogout: _handleLogout,
      accountMenuSignOutOnly: true,
      body: _showingProfile
          ? RoleMyProfilePage(
              user: widget.user,
              profileRole: UserRole.staffAdvisor,
              authController: widget.authController,
            )
          : (_selectedStudent != null
                ? _buildStudentDetail(_selectedStudent!)
                : _buildActivePage()),
    );
  }

  Widget _buildActivePage() {
    return switch (_activePage) {
      StaffAdvisorPortalPage.dashboard => _buildOverview(),
      StaffAdvisorPortalPage.profile => RoleMyProfilePage(
        user: widget.user,
        profileRole: UserRole.staffAdvisor,
        authController: widget.authController,
      ),
      StaffAdvisorPortalPage.studentCoordinators =>
        _buildStudentCoordinatorsPage(),
      StaffAdvisorPortalPage.assignedStudents => SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: PortalCard(
          child: ApprovedStudentsSection(
            authController: widget.authController,
            advisor: widget.user,
          ),
        ),
      ),
      StaffAdvisorPortalPage.studentVerification => SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: PortalCard(
          child: PendingApprovalsSection(
            authController: widget.authController,
            approverRole: UserRole.staffAdvisor,
          ),
        ),
      ),
      StaffAdvisorPortalPage.studentProgress => _buildStudentProgressPage(),
      StaffAdvisorPortalPage.assessmentPerformance =>
        const PortalPendingModuleView(
          title: 'Assessment Performance',
          subtitle: 'Review authorized assessment performance for your assigned students.',
          icon: Icons.quiz_outlined,
          emptyTitle: 'Assessment performance data is not yet available',
          emptyMessage: 'Scores and subject-wise performance will populate automatically once the assessment backend collection is integrated.',
          capabilities: [
            'Aptitude & Reasoning Scores',
            'Coding & Technical Assessments',
            'Participation Overview',
          ],
        ),
      StaffAdvisorPortalPage.skillGapAnalysis => _buildSkillGapPage(),
      StaffAdvisorPortalPage.placementReadiness => _buildReadinessPage(),
      StaffAdvisorPortalPage.groupMonitoring => _buildGroupMonitoringPage(),
      StaffAdvisorPortalPage.announcements => PortalAnnouncementsReadView(
        userUid: widget.user.uid,
        isFirebaseReady: widget.authController.isFirebaseReady,
        publishedOnly: false,
        includeDrives: true,
        title: 'Placement Announcements & Activities',
        subtitle: 'View placement announcements, deadlines, and scheduled recruitment drives.',
      ),
      StaffAdvisorPortalPage.communication => StaffAdvisorCommunicationPage(
        advisor: widget.user,
        students: _students,
        isLoadingParticipants: _isLoadingStudents,
        participantsError: _studentsError,
      ),
      StaffAdvisorPortalPage.settings => PortalSettingsView(
        user: widget.user,
        authController: widget.authController,
        activeRole: UserRole.staffAdvisor,
        activeRoleLabel: 'Staff Advisor',
        onLogout: _handleLogout,
      ),
    };
  }

  Widget _buildOverview() {
    final activeCoordinators = _appointments
        .where((a) => a.status.isSlotActive)
        .length;
    final avgCgpaValues = _students
        .map((s) => _profileFor(s).cgpa ?? s.cgpa)
        .whereType<double>()
        .where((v) => v > 0)
        .toList();
    final avgCgpa = avgCgpaValues.isEmpty
        ? null
        : avgCgpaValues.reduce((a, b) => a + b) / avgCgpaValues.length;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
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
                  [
                    if (widget.user.department != null) widget.user.department!,
                    if (widget.user.assignedClass != null)
                      widget.user.assignedClass!,
                  ].join(' • '),
                  style: const TextStyle(
                    color: AppColors.greyBlue,
                    fontSize: 13.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 900
                  ? 3
                  : (constraints.maxWidth >= 560 ? 2 : 1);
              const spacing = 12.0;
              final w = (constraints.maxWidth - (cols - 1) * spacing) / cols;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  SizedBox(
                    width: w,
                    child: SummaryMetricCard(
                      title: 'Approved Students',
                      value: '${_students.length}',
                      subtitle: 'Assigned to your class',
                      icon: Icons.groups_outlined,
                      onTap: () =>
                          _navigateTo(StaffAdvisorPortalPage.assignedStudents),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: SummaryMetricCard(
                      title: 'Student Coordinators',
                      value: '$activeCoordinators / 2',
                      subtitle: 'Active coordinator slots',
                      icon: Icons.verified_user_outlined,
                      accentColor: AppColors.darkNavyBlue,
                      onTap: () => _navigateTo(
                        StaffAdvisorPortalPage.studentCoordinators,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: w,
                    child: SummaryMetricCard(
                      title: 'Average Class CGPA',
                      value: avgCgpa != null
                          ? avgCgpa.toStringAsFixed(2)
                          : 'N/A',
                      subtitle: 'Calculated from assigned profiles',
                      icon: Icons.analytics_outlined,
                      accentColor: AppColors.successGreen,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          // Preserve existing Pending Approvals & Student Coordinator Appointment
          // workflow directly on the Staff Advisor Dashboard Overview.
          PortalCard(
            child: PendingApprovalsSection(
              authController: widget.authController,
              approverRole: UserRole.staffAdvisor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStudentCoordinatorsPage() {
    final approvedStudentsByUid = {
      for (final student in _students)
        if (student.role == UserRole.student &&
            student.accountStatus == AccountStatus.approved &&
            student.assignedStaffAdvisorUid == widget.user.uid &&
            !student.isCoordinatorRevoked)
          student.uid: student,
    };
    final coordinators =
        _appointments
            .where(
              (appointment) =>
                  appointment.studentUid.isNotEmpty &&
                  appointment.assignedStaffAdvisorUid == widget.user.uid &&
                  appointment.appointedByUid == widget.user.uid &&
                  appointment.status.isSlotActive &&
                  approvedStudentsByUid.containsKey(appointment.studentUid),
            )
            .toList()
          ..sort(
            (a, b) => a.studentName.toLowerCase().compareTo(
              b.studentName.toLowerCase(),
            ),
          );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PortalSectionHeader(
            title: 'Student Coordinators (${coordinators.length})',
          ),
          const SizedBox(height: 14),
          if (_studentsError != null || _appointmentsError != null)
            PortalCard(
              child: StatusBanner(
                tone: BannerTone.error,
                title: 'Unable to Load Student Coordinators',
                message:
                    _appointmentsError ??
                    _studentsError ??
                    'Please try again later.',
              ),
            )
          else if (_isLoadingStudents || _isLoadingAppointments)
            const PortalCard(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: CircularProgressIndicator(),
                ),
              ),
            )
          else if (coordinators.isEmpty)
            const PortalCard(
              child: PortalEmptyState(
                icon: Icons.verified_user_outlined,
                title: 'No appointed Student Coordinators',
                message: 'Currently appointed students in your assigned group will appear here.',
              ),
            )
          else
            ...coordinators.map((appointment) {
              final student = approvedStudentsByUid[appointment.studentUid]!;
              final assignedClass = appointment.assignedClass.trim();
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PortalCard(
                  key: Key('advisor_student_coordinator_${student.uid}'),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: AppColors.darkNavyBlue,
                        child: Text(
                          student.name.isNotEmpty
                              ? student.name[0].toUpperCase()
                              : 'S',
                          style: const TextStyle(
                            color: AppColors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              student.name,
                              style: const TextStyle(
                                color: AppColors.darkNavyBlue,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              student.email,
                              style: const TextStyle(
                                color: AppColors.greyBlue,
                                fontSize: 12.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              [
                                appointment.status.displayLabel,
                                if (assignedClass.isNotEmpty) assignedClass,
                              ].join(' • '),
                              style: const TextStyle(
                                color: AppColors.greyBlue,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildStudentProgressPage() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PortalSectionHeader(title: 'Student Progress (${_students.length})'),
          const SizedBox(height: 14),
          if (_students.isEmpty)
            const PortalCard(
              child: PortalEmptyState(
                icon: Icons.groups_outlined,
                title: 'No approved students assigned yet',
                message: 'Approved students assigned to you will appear here automatically.',
              ),
            )
          else
            ..._students.map((student) {
              final profile = _profileFor(student);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PortalCard(
                  onTap: () => setState(() => _selectedStudent = student),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 19,
                            backgroundColor: AppColors.darkNavyBlue,
                            child: Text(
                              student.name.isNotEmpty
                                  ? student.name[0].toUpperCase()
                                  : 'S',
                              style: const TextStyle(
                                color: AppColors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  student.name,
                                  style: const TextStyle(
                                    color: AppColors.darkNavyBlue,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                Text(
                                  student.email,
                                  style: const TextStyle(
                                    color: AppColors.greyBlue,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: AppColors.brightCyanBlue,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      PortalProgressRow(
                        label: 'Profile & Career Readiness',
                        value: profile.completionPercentage / 100.0,
                        statusText: '${profile.completionPercentage}%',
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildStudentDetail(UserProfile student) {
    final profile = _profileFor(student);
    final missing = _missingAreasFor(profile);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  student.name,
                  style: const TextStyle(
                    color: AppColors.darkNavyBlue,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  student.email,
                  style: const TextStyle(color: AppColors.greyBlue),
                ),
                const SizedBox(height: 14),
                PortalProgressRow(
                  label: 'Profile Completion',
                  value: profile.completionPercentage / 100.0,
                  statusText: '${profile.completionPercentage}%',
                ),
                const Divider(height: 24, color: AppColors.softBlue),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    Text(
                      'Department: ${profile.department.isNotEmpty ? profile.department : (student.department ?? "Not set")}',
                    ),
                    Text(
                      'Batch: ${profile.academicYear.isNotEmpty ? profile.academicYear : (student.batch ?? "Not set")}',
                    ),
                    Text(
                      'Semester: ${profile.currentSemester ?? student.currentSemester ?? "Not set"}',
                    ),
                    Text(
                      'CGPA: ${(profile.cgpa ?? student.cgpa)?.toStringAsFixed(2) ?? "Not set"}',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Skills: ${profile.skills.isNotEmpty ? profile.skills.join(", ") : "None added yet"}',
                  style: const TextStyle(color: AppColors.darkNavyBlue),
                ),
                const SizedBox(height: 6),
                Text(
                  'Projects: ${profile.projects.isNotEmpty ? profile.projects.map((p) => p.title).join(", ") : "None added yet"}',
                  style: const TextStyle(color: AppColors.greyBlue),
                ),
                const SizedBox(height: 6),
                Text(
                  'Experience: ${profile.experiences.isNotEmpty ? profile.experiences.map((e) => "${e.role} at ${e.organization}").join(", ") : "None added yet"}',
                  style: const TextStyle(color: AppColors.greyBlue),
                ),
                if (missing.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Text(
                    'Skill Gaps / Areas Needing Additional Preparation',
                    style: TextStyle(
                      color: AppColors.darkNavyBlue,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: missing
                        .map(
                          (area) => Chip(
                            backgroundColor: AppColors.warningAmber.withValues(
                              alpha: 0.14,
                            ),
                            side: BorderSide.none,
                            label: Text(area),
                          ),
                        )
                        .toList(),
                  ),
                ],
                const Divider(height: 24, color: AppColors.softBlue),
                const Text(
                  'Assessment History & Mock Interviews: Not yet available.',
                  style: TextStyle(color: AppColors.greyBlue, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSkillGapPage() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: PortalCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const PortalSectionHeader(title: 'Skill Gap Analysis'),
            const SizedBox(height: 14),
            if (_students.isEmpty)
              const Text(
                'No approved students assigned yet.',
                style: TextStyle(color: AppColors.greyBlue),
              )
            else
              ..._advisorCoreAreas.map((area) {
                final covered = _students
                    .where((s) => _coversArea(_profileFor(s), area))
                    .length;
                final missing = _students.length - covered;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: PortalProgressRow(
                    label: '$area ($missing/${_students.length} need focus)',
                    value: covered / _students.length,
                    statusText: '$covered covered',
                    color: missing > _students.length / 2
                        ? AppColors.warningAmber
                        : AppColors.successGreen,
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  Widget _buildReadinessPage() {
    final ready = _students.where((s) {
      final p = _profileFor(s);
      return p.completionPercentage >= 70 && p.skills.isNotEmpty;
    }).toList();
    final needSupport = _students.where((s) {
      final p = _profileFor(s);
      return p.completionPercentage < 70 || p.skills.isEmpty;
    }).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PortalSectionHeader(
                  title: 'Placement Readiness Overview',
                ),
                const SizedBox(height: 14),
                PortalProgressRow(
                  label: 'Placement-Ready Profiles (>= 70% + skills)',
                  value: _students.isEmpty
                      ? 0
                      : ready.length / _students.length,
                  statusText: '${ready.length} / ${_students.length}',
                  color: AppColors.successGreen,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PortalSectionHeader(
                  title:
                      'Students Requiring Additional Preparation (${needSupport.length})',
                ),
                const SizedBox(height: 12),
                if (needSupport.isEmpty)
                  Text(
                    _students.isEmpty ? 'No approved students assigned yet.' : 'All assigned students meet the current readiness threshold.',
                    style: const TextStyle(color: AppColors.greyBlue),
                  )
                else
                  ...needSupport.map((s) {
                    final p = _profileFor(s);
                    final missing = _missingAreasFor(p);
                    return Material(
                      type: MaterialType.transparency,
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          s.name,
                          style: const TextStyle(
                            color: AppColors.darkNavyBlue,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          'Profile ${p.completionPercentage}% • ${missing.isEmpty ? "Add skills & projects" : "Focus: ${missing.take(3).join(", ")}"}',
                          style: const TextStyle(
                            color: AppColors.greyBlue,
                            fontSize: 12.5,
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => setState(() => _selectedStudent = s),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupMonitoringPage() {
    final skillCounts = <String, int>{};
    for (final s in _students) {
      final seen = <String>{};
      for (final raw in _profileFor(s).skills) {
        final sk = raw.trim();
        if (sk.isNotEmpty && seen.add(sk.toLowerCase())) {
          skillCounts[sk] = (skillCounts[sk] ?? 0) + 1;
        }
      }
    }
    final topSkills = skillCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PortalSectionHeader(
                  title: 'Group Monitoring',
                  subtitle:
                      widget.user.assignedClass ??
                      widget.user.department ??
                      'Assigned Group',
                ),
                const SizedBox(height: 12),
                Text('Total Approved Students: ${_students.length}'),
                const SizedBox(height: 4),
                Text(
                  'Active Student Coordinators: ${_appointments.where((a) => a.status.isSlotActive).length} / 2',
                ),
                const SizedBox(height: 12),
                const Text(
                  'Reported Group Skills:',
                  style: TextStyle(
                    color: AppColors.darkNavyBlue,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 8),
                if (topSkills.isEmpty)
                  const Text(
                    'No skills reported yet.',
                    style: TextStyle(color: AppColors.greyBlue),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: topSkills
                        .take(12)
                        .map(
                          (e) => Chip(
                            backgroundColor: AppColors.lightBlue,
                            side: BorderSide.none,
                            label: Text('${e.key}: ${e.value}'),
                          ),
                        )
                        .toList(),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
