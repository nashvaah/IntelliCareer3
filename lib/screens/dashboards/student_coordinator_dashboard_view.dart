import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_colors.dart';
import '../../models/account_status.dart';
import '../../models/coordinator_appointment.dart';
import '../../models/student_profile.dart';
import '../../models/user_profile.dart';
import '../../models/user_role.dart';
import '../../services/auth_controller.dart';
import '../../services/auth_service.dart';
import '../../widgets/status_banner.dart';

/// Section inside the Student Coordinator Dashboard driven by the sidebar.
enum CoordinatorDashboardSection {
  overview,
  assignedStudents,
  groupMonitoring,
  studentProgress,
  skillGaps,
  placementReadiness,
}

enum _CoordinatorViewMode { overview, studentList, studentDetail }

/// Standard core placement preparation areas evaluated dynamically against
/// each student's actual saved skills.
const List<String> _corePrepAreas = [
  'DSA',
  'SQL',
  'Aptitude',
  'Communication',
  'System Design',
];

/// SRS-aligned dynamic, real-time Group Monitoring Overview inside the Student
/// Coordinator dashboard. Strictly scoped to approved students assigned to the
/// same Staff Advisor/group as the authenticated Student Coordinator.
///
/// Displays real Firestore data from `users`, `student_profiles`, and
/// `student_coordinator_appointments`, and honestly shows "Not yet available"
/// for modules (assessments, learning activities, mock interviews) whose
/// backend collections are not yet implemented.
class StudentCoordinatorDashboardView extends StatefulWidget {
  const StudentCoordinatorDashboardView({
    super.key,
    required this.user,
    required this.authController,
    this.activeSection = CoordinatorDashboardSection.overview,
    this.onSectionChanged,
    this.onDetailStateChanged,
    this.backRequestToken = 0,
  });

  final UserProfile user;
  final AuthController authController;
  final CoordinatorDashboardSection activeSection;
  final ValueChanged<CoordinatorDashboardSection>? onSectionChanged;
  final ValueChanged<bool>? onDetailStateChanged;
  final int backRequestToken;

  @override
  State<StudentCoordinatorDashboardView> createState() =>
      _StudentCoordinatorDashboardViewState();
}

class _StudentCoordinatorDashboardViewState
    extends State<StudentCoordinatorDashboardView> {
  StreamSubscription<List<UserProfile>>? _studentsSub;
  StreamSubscription<List<StudentCoordinatorAppointment>>? _appointmentsSub;
  final Map<String, StreamSubscription<StudentProfile>> _profileSubs = {};

  bool _isLoading = true;
  bool _isLoadingAppointments = true;
  String? _loadError;
  String? _appointmentsError;
  int _lastHandledBackRequestToken = 0;

  _CoordinatorViewMode _viewMode = _CoordinatorViewMode.overview;
  String? _selectedStudentUid;

  StudentCoordinatorAppointment? _myAppointment;
  List<UserProfile> _groupStudents = const [];
  final Map<String, StudentProfile> _profilesByUid = {};
  List<StudentCoordinatorAppointment> _groupAppointments = const [];

  @override
  void initState() {
    super.initState();
    _syncViewModeFromSection(widget.activeSection);
    _initializeStreams();
  }

  @override
  void didUpdateWidget(covariant StudentCoordinatorDashboardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activeSection != oldWidget.activeSection) {
      _syncViewModeFromSection(widget.activeSection);
    }
    if (widget.backRequestToken != oldWidget.backRequestToken) {
      final requestToken = widget.backRequestToken;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            requestToken != widget.backRequestToken ||
            requestToken <= _lastHandledBackRequestToken) {
          return;
        }
        _lastHandledBackRequestToken = requestToken;
        _handleExternalBack();
      });
    }
  }

  void _syncViewModeFromSection(CoordinatorDashboardSection section) {
    if (section == CoordinatorDashboardSection.assignedStudents ||
        section == CoordinatorDashboardSection.studentProgress) {
      _viewMode = _CoordinatorViewMode.studentList;
      _selectedStudentUid = null;
    } else {
      _viewMode = _CoordinatorViewMode.overview;
      _selectedStudentUid = null;
    }
  }

  void _handleExternalBack() {
    if (_viewMode == _CoordinatorViewMode.studentDetail) {
      setState(() {
        _viewMode = _CoordinatorViewMode.studentList;
        _selectedStudentUid = null;
      });
    } else if (_viewMode == _CoordinatorViewMode.studentList &&
        widget.activeSection == CoordinatorDashboardSection.overview) {
      setState(() {
        _viewMode = _CoordinatorViewMode.overview;
      });
    }
    widget.onDetailStateChanged?.call(
      _viewMode == _CoordinatorViewMode.studentDetail ||
          (_viewMode == _CoordinatorViewMode.studentList &&
              widget.activeSection == CoordinatorDashboardSection.overview),
    );
  }

  @override
  void dispose() {
    _cancelAllSubscriptions();
    super.dispose();
  }

  void _cancelAllSubscriptions() {
    _studentsSub?.cancel();
    _studentsSub = null;
    _appointmentsSub?.cancel();
    _appointmentsSub = null;
    for (final sub in _profileSubs.values) {
      sub.cancel();
    }
    _profileSubs.clear();
  }

  Future<void> _initializeStreams() async {
    _cancelAllSubscriptions();
    setState(() {
      _isLoading = true;
      _isLoadingAppointments = true;
      _loadError = null;
      _appointmentsError = null;
    });

    try {
      await widget.authController.refreshCurrentUserProfile();
      final currentUser = widget.authController.currentUser ?? widget.user;
      if (currentUser.isCoordinatorRevoked ||
          !currentUser.hasRole(UserRole.studentCoordinator)) {
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _isLoadingAppointments = false;
          _loadError = 'Your Student Coordinator appointment has been revoked. Access to group monitoring data is disabled.';
        });
        return;
      }

      try {
        final appt = await widget.authController
            .fetchMyCoordinatorAppointment();
        if (mounted) {
          setState(() => _myAppointment = appt);
        }
      } catch (_) {
        // Non-blocking: appointment badge still resolved from group stream/user metadata.
      }

      if (!mounted) return;

      _studentsSub = widget.authController.watchGroupApprovedStudents().listen(
        (students) {
          if (!mounted) return;
          final advisorUid =
              (widget.authController.currentUser?.assignedStaffAdvisorUid ??
                      widget.user.assignedStaffAdvisorUid)
                  ?.trim();
          final filtered = students
              .where(
                (s) =>
                    s.role == UserRole.student &&
                    s.accountStatus == AccountStatus.approved &&
                    (advisorUid == null ||
                        advisorUid.isEmpty ||
                        s.assignedStaffAdvisorUid == advisorUid),
              )
              .toList();
          filtered.sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
          _syncStudentProfileSubscriptions(filtered);
          setState(() {
            _groupStudents = filtered;
            _isLoading = false;
            _loadError = null;
            if (_selectedStudentUid != null &&
                !filtered.any((s) => s.uid == _selectedStudentUid)) {
              _selectedStudentUid = null;
              if (_viewMode == _CoordinatorViewMode.studentDetail) {
                _viewMode = _CoordinatorViewMode.studentList;
              }
            }
          });
        },
        onError: (Object error) {
          if (!mounted) return;
          setState(() {
            _isLoading = false;
            _loadError = _friendlyError(
              error,
              'Unable to load approved students for your assigned group.',
            );
          });
        },
      );

      _appointmentsSub = widget.authController
          .watchGroupCoordinatorAppointments()
          .listen(
            (appointments) {
              if (!mounted) return;
              setState(() {
                _groupAppointments = appointments;
                _isLoadingAppointments = false;
                _appointmentsError = null;
              });
            },
            onError: (Object error) {
              if (!mounted) return;
              setState(() {
                _isLoadingAppointments = false;
                _appointmentsError = _friendlyError(
                  error,
                  'Unable to load active coordinator counts.',
                );
              });
            },
          );
    } on AuthServiceException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.message;
        _isLoading = false;
        _isLoadingAppointments = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Unable to load group monitoring data: $e';
        _isLoading = false;
        _isLoadingAppointments = false;
      });
    }
  }

  void _syncStudentProfileSubscriptions(List<UserProfile> students) {
    final activeUids = students.map((s) => s.uid).toSet();

    // Cancel removed students.
    final toRemove = _profileSubs.keys
        .where((uid) => !activeUids.contains(uid))
        .toList();
    for (final uid in toRemove) {
      _profileSubs.remove(uid)?.cancel();
      _profilesByUid.remove(uid);
    }

    // Subscribe new students and seed immediately from their UserProfile.
    for (final student in students) {
      _profilesByUid.putIfAbsent(
        student.uid,
        () => StudentProfile.fromUserProfile(student),
      );
      if (_profileSubs.containsKey(student.uid)) continue;
      _profileSubs[student.uid] = widget.authController
          .watchGroupStudentProfile(student)
          .listen(
            (profile) {
              if (!mounted) return;
              setState(() {
                _profilesByUid[student.uid] = profile;
              });
            },
            onError: (_) {
              // Fall back gracefully to UserProfile seed when student_profiles read is unavailable.
              if (!mounted) return;
              setState(() {
                _profilesByUid.putIfAbsent(
                  student.uid,
                  () => StudentProfile.fromUserProfile(student),
                );
              });
            },
          );
    }
  }

  String _friendlyError(Object error, String fallback) {
    if (error is AuthServiceException) return error.message;
    if (error is FirebaseException) {
      return switch (error.code) {
        'permission-denied' =>
          '$fallback (permission-denied). Ensure your Student Coordinator role is active and updated firestore.rules are deployed.',
        'failed-precondition' =>
          '$fallback (missing Firestore index). Deploy firestore.indexes.json.',
        'unauthenticated' =>
          'Your authentication session expired. Please sign in again.',
        'unavailable' => 'Cloud Firestore is temporarily unavailable. Check your connection and tap Refresh.',
        _ => '$fallback (${error.code})',
      };
    }
    return fallback;
  }

  StudentProfile _profileFor(UserProfile student) {
    return _profilesByUid[student.uid] ??
        StudentProfile.fromUserProfile(student);
  }

  String get _assignedClassLabel {
    final fromAppt = _myAppointment?.assignedClass.trim();
    if (fromAppt != null && fromAppt.isNotEmpty) return fromAppt;
    final fromUser = widget.user.coordinatorAssignedClass?.trim();
    if (fromUser != null && fromUser.isNotEmpty) return fromUser;
    return AppConstants.getAssignedClassFor(
          widget.user.department,
          widget.user.currentSemester,
        ) ??
        'Assigned Group';
  }

  String get _assignedGroupDetails {
    final dept = _myAppointment?.department.isNotEmpty == true
        ? _myAppointment!.department
        : (widget.user.department ?? '');
    final batch = _myAppointment?.batch ?? widget.user.batch ?? '';
    final sem = _myAppointment?.currentSemester ?? widget.user.currentSemester;
    final parts = <String>[
      if (dept.isNotEmpty) dept,
      if (batch.isNotEmpty) 'Batch $batch',
      if (sem != null) 'Sem $sem',
    ];
    return parts.isEmpty ? _assignedClassLabel : parts.join(' • ');
  }

  int get _activeCoordinatorCount {
    if (!_isLoadingAppointments && _appointmentsError == null) {
      return _groupAppointments
          .where((a) => a.status == CoordinatorAppointmentStatus.activated)
          .length;
    }
    return _groupStudents
        .where((s) => s.coordinatorAppointmentStatus == 'activated')
        .length;
  }

  double? get _averageGroupCgpa {
    final values = _groupStudents
        .map((s) => _profileFor(s).cgpa ?? s.cgpa)
        .where((v) => v != null && v > 0)
        .cast<double>()
        .toList();
    if (values.isEmpty) return null;
    return values.reduce((a, b) => a + b) / values.length;
  }

  int? get _averageCompletionPercent {
    if (_groupStudents.isEmpty) return null;
    final total = _groupStudents
        .map((s) => _profileFor(s).completionPercentage)
        .reduce((a, b) => a + b);
    return (total / _groupStudents.length).round();
  }

  Map<String, int> get _skillDistribution {
    final counts = <String, int>{};
    for (final student in _groupStudents) {
      final seenForStudent = <String>{};
      for (final raw in _profileFor(student).skills) {
        final skill = raw.trim();
        if (skill.isEmpty) continue;
        final key = skill.toLowerCase();
        if (seenForStudent.add(key)) {
          counts[skill] = (counts[skill] ?? 0) + 1;
        }
      }
    }
    return counts;
  }

  List<_WeakAreaStat> get _commonWeakAreas {
    if (_groupStudents.isEmpty) return const [];
    final stats = <_WeakAreaStat>[];
    for (final area in _corePrepAreas) {
      int missingCount = 0;
      for (final student in _groupStudents) {
        if (!_studentCoversArea(_profileFor(student), area)) {
          missingCount++;
        }
      }
      if (missingCount > (_groupStudents.length / 2)) {
        stats.add(
          _WeakAreaStat(
            area: area,
            missingCount: missingCount,
            totalStudents: _groupStudents.length,
          ),
        );
      }
    }
    stats.sort((a, b) => b.missingCount.compareTo(a.missingCount));
    return stats;
  }

  bool _studentCoversArea(StudentProfile profile, String area) {
    final needle = area.toLowerCase();
    for (final skill in profile.skills) {
      final s = skill.toLowerCase();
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

  List<String> _studentMissingAreas(StudentProfile profile) {
    return _corePrepAreas
        .where((area) => !_studentCoversArea(profile, area))
        .toList();
  }

  bool _isStudentActiveCoordinator(UserProfile student) {
    final apptMatch = _groupAppointments.any(
      (a) =>
          a.studentUid == student.uid &&
          a.status == CoordinatorAppointmentStatus.activated,
    );
    return apptMatch || student.coordinatorAppointmentStatus == 'activated';
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_loadError != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StatusBanner(
            key: const Key('coordinator_monitoring_error_banner'),
            tone: BannerTone.error,
            title: 'Group Monitoring Unavailable',
            message: _loadError!,
          ),
          const SizedBox(height: 10),
          TextButton.icon(
            key: const Key('refresh_coordinator_dashboard_button'),
            onPressed: _initializeStreams,
            icon: const Icon(Icons.refresh_rounded, size: 17),
            label: const Text('Retry'),
          ),
        ],
      );
    }

    if (_viewMode == _CoordinatorViewMode.studentDetail) {
      return _buildStudentDetailView(context);
    }

    if (widget.activeSection == CoordinatorDashboardSection.skillGaps) {
      return _buildSkillGapsSection(context);
    }
    if (widget.activeSection ==
        CoordinatorDashboardSection.placementReadiness) {
      return _buildPlacementReadinessSection(context);
    }
    if (widget.activeSection == CoordinatorDashboardSection.groupMonitoring) {
      return _buildOverview(context, showOnlyGroupMonitoring: true);
    }

    return switch (_viewMode) {
      _CoordinatorViewMode.overview => _buildOverview(context),
      _CoordinatorViewMode.studentList => _buildStudentListView(context),
      _CoordinatorViewMode.studentDetail => _buildStudentDetailView(context),
    };
  }

  Widget _buildSkillGapsSection(BuildContext context) {
    final weakAreas = _commonWeakAreas;
    final skillEntries = _skillDistribution.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Skill Gap Analysis',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppColors.darkNavyBlue,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: _initializeStreams,
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const SizedBox(height: 14),
        _SectionCard(
          title: 'Core Placement Area Coverage',
          icon: Icons.trending_down_rounded,
          child: _groupStudents.isEmpty
              ? const Text(
                  'No approved students are in your assigned group yet.',
                  style: TextStyle(color: AppColors.greyBlue, fontSize: 13),
                )
              : Column(
                  children: _corePrepAreas.map((area) {
                    final covered = _groupStudents
                        .where((s) => _studentCoversArea(_profileFor(s), area))
                        .length;
                    final missing = _groupStudents.length - covered;
                    final pct = ((covered / _groupStudents.length) * 100)
                        .round();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _ProgressBarRow(label: area, percent: pct),
                          const SizedBox(height: 2),
                          Text(
                            '$covered covered • $missing need focus',
                            style: const TextStyle(
                              color: AppColors.greyBlue,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
        ),
        const SizedBox(height: 14),
        _SectionCard(
          title: 'Priority Weak Areas (>50% of group missing)',
          icon: Icons.warning_amber_rounded,
          child: weakAreas.isEmpty
              ? const Text(
                  'No priority weak areas flagged across currently reported group skills.',
                  style: TextStyle(color: AppColors.greyBlue, fontSize: 13),
                )
              : Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: weakAreas
                      .map(
                        (item) => Chip(
                          backgroundColor: AppColors.warningAmber.withValues(
                            alpha: 0.14,
                          ),
                          side: BorderSide.none,
                          label: Text(
                            '${item.area} (${item.missingCount}/${item.totalStudents} need focus)',
                            style: const TextStyle(
                              color: AppColors.darkNavyBlue,
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
        const SizedBox(height: 14),
        _SectionCard(
          title: 'Reported Skill Distribution',
          icon: Icons.bar_chart_rounded,
          child: skillEntries.isEmpty
              ? const Text(
                  'No skills reported yet by students in your group.',
                  style: TextStyle(color: AppColors.greyBlue, fontSize: 13),
                )
              : Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: skillEntries
                      .map(
                        (e) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.lightBlue,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            '${e.key}: ${e.value}',
                            style: const TextStyle(
                              color: AppColors.darkNavyBlue,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
        ),
      ],
    );
  }

  Widget _buildPlacementReadinessSection(BuildContext context) {
    final avgCompletion = _averageCompletionPercent;
    final readyStudents = _groupStudents.where((s) {
      final p = _profileFor(s);
      return p.completionPercentage >= 70 && p.skills.isNotEmpty;
    }).toList();
    final needSupportStudents = _groupStudents.where((s) {
      final p = _profileFor(s);
      return p.completionPercentage < 70 || p.skills.isEmpty;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Placement Readiness',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppColors.darkNavyBlue,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton.icon(
              onPressed: _initializeStreams,
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 700 ? 3 : 1;
            const spacing = 12.0;
            final w = (constraints.maxWidth - (cols - 1) * spacing) / cols;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                SizedBox(
                  width: w,
                  child: _MetricTile(
                    icon: Icons.verified_outlined,
                    label: 'Ready Profiles (>=70% + skills)',
                    value: '${readyStudents.length} / ${_groupStudents.length}',
                    fullWidth: true,
                  ),
                ),
                SizedBox(
                  width: w,
                  child: _MetricTile(
                    icon: Icons.support_agent_outlined,
                    label: 'Need Additional Preparation',
                    value: '${needSupportStudents.length}',
                    fullWidth: true,
                  ),
                ),
                SizedBox(
                  width: w,
                  child: _MetricTile(
                    icon: Icons.insights_outlined,
                    label: 'Average Group Readiness',
                    value: avgCompletion != null
                        ? '$avgCompletion%'
                        : 'Not yet available',
                    fullWidth: true,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        _SectionCard(
          title: 'Students Requiring Additional Preparation',
          icon: Icons.flag_outlined,
          child: needSupportStudents.isEmpty
              ? Text(
                  _groupStudents.isEmpty
                      ? 'No approved students are in your assigned group yet.'
                      : 'All approved students meet the current profile readiness threshold (>=70% with reported skills).',
                  style: const TextStyle(
                    color: AppColors.greyBlue,
                    fontSize: 13,
                  ),
                )
              : Column(
                  children: needSupportStudents.map((s) {
                    final p = _profileFor(s);
                    final missing = _studentMissingAreas(p);
                    return Material(
                      type: MaterialType.transparency,
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: _StudentAvatar(
                          name: s.name,
                          photoUrl: p.photoUrl,
                        ),
                        title: Text(
                          s.name,
                          style: const TextStyle(
                            color: AppColors.darkNavyBlue,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                        subtitle: Text(
                          'Profile ${p.completionPercentage}% • ${missing.isEmpty ? "Add skills & project details" : "Focus: ${missing.take(3).join(", ")}"}',
                          style: const TextStyle(
                            color: AppColors.greyBlue,
                            fontSize: 12,
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () {
                          setState(() {
                            _selectedStudentUid = s.uid;
                            _viewMode = _CoordinatorViewMode.studentDetail;
                          });
                          widget.onDetailStateChanged?.call(true);
                        },
                      ),
                    );
                  }).toList(),
                ),
        ),
      ],
    );
  }

  Widget _buildOverview(
    BuildContext context, {
    bool showOnlyGroupMonitoring = false,
  }) {
    final avgCgpa = _averageGroupCgpa;
    final avgCompletion = _averageCompletionPercent;
    final weakAreas = _commonWeakAreas;
    final skillEntries = _skillDistribution.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Group Monitoring Overview',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppColors.darkNavyBlue,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton.icon(
              key: const Key('refresh_coordinator_dashboard_button'),
              onPressed: _initializeStreams,
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 900
                ? 4
                : (constraints.maxWidth >= 520 ? 2 : 1);
            const spacing = 12.0;
            final w = (constraints.maxWidth - (cols - 1) * spacing) / cols;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                SizedBox(
                  width: w,
                  child: _MetricTile(
                    tileKey: const Key('coordinator_approved_students_card'),
                    icon: Icons.groups_outlined,
                    label: 'Approved Students',
                    value: '${_groupStudents.length}',
                    actionHint: 'View students',
                    fullWidth: true,
                    onTap: () => setState(() {
                      _viewMode = _CoordinatorViewMode.studentList;
                      widget.onDetailStateChanged?.call(true);
                    }),
                  ),
                ),
                SizedBox(
                  width: w,
                  child: _MetricTile(
                    icon: Icons.verified_outlined,
                    label: 'Active Coordinators',
                    value: '$_activeCoordinatorCount',
                    fullWidth: true,
                  ),
                ),
                SizedBox(
                  width: w,
                  child: _MetricTile(
                    icon: Icons.analytics_outlined,
                    label: 'Average Group CGPA',
                    value: avgCgpa != null
                        ? avgCgpa.toStringAsFixed(2)
                        : 'Not yet available',
                    fullWidth: true,
                  ),
                ),
                SizedBox(
                  width: w,
                  child: _MetricTile(
                    icon: Icons.class_outlined,
                    label: 'Assigned Group',
                    value: _assignedClassLabel,
                    subtitle: _assignedGroupDetails,
                    fullWidth: true,
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        _SectionCard(
          title: 'Common Weak Preparation Areas',
          icon: Icons.trending_down_rounded,
          child: _groupStudents.isEmpty
              ? const Text(
                  'Not yet available — no approved students are in your assigned group yet.',
                  style: TextStyle(color: AppColors.greyBlue, fontSize: 13),
                )
              : weakAreas.isEmpty
              ? const Text(
                  'No common weak preparation areas flagged based on currently reported group skills.',
                  style: TextStyle(color: AppColors.greyBlue, fontSize: 13),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Calculated dynamically from skills currently saved by approved students in your assigned group:',
                      style: TextStyle(color: AppColors.greyBlue, fontSize: 12),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: weakAreas
                          .map(
                            (item) => Chip(
                              backgroundColor: AppColors.warningAmber
                                  .withValues(alpha: 0.14),
                              side: BorderSide.none,
                              label: Text(
                                '${item.area} (${item.missingCount}/${item.totalStudents} need focus)',
                                style: const TextStyle(
                                  color: AppColors.darkNavyBlue,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 14),
        _SectionCard(
          title: 'Aggregate Preparation Progress & Participation',
          icon: Icons.insights_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ProgressBarRow(
                label: 'Overall Group Profile & Readiness',
                percent: avgCompletion,
              ),
              const SizedBox(height: 10),
              const _KeyValueRow(
                label: 'Assessment Participation',
                value: 'Not yet available',
              ),
              const SizedBox(height: 8),
              const _KeyValueRow(
                label: 'Learning Activity Participation',
                value: 'Not yet available',
              ),
              const SizedBox(height: 12),
              const Text(
                'Top Reported Group Skills:',
                style: TextStyle(
                  color: AppColors.darkNavyBlue,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              if (skillEntries.isEmpty)
                const Text(
                  'Not yet available',
                  style: TextStyle(color: AppColors.greyBlue, fontSize: 12.5),
                )
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: skillEntries
                      .take(8)
                      .map(
                        (e) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.lightBlue,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            '${e.key}: ${e.value}',
                            style: const TextStyle(
                              color: AppColors.darkNavyBlue,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (!showOnlyGroupMonitoring)
          const _SectionCard(
            title: 'Announcements & Placement Activities',
            icon: Icons.campaign_outlined,
            child: Text(
              'Open Announcements in the sidebar to view live placement announcements published for your assigned group.',
              style: TextStyle(color: AppColors.greyBlue, fontSize: 13),
            ),
          ),
        if (!showOnlyGroupMonitoring) const SizedBox(height: 14),
        const StatusBanner(
          key: Key('coordinator_permission_boundary_banner'),
          tone: BannerTone.info,
          title: 'Authorized Coordinator Scope',
          message: 'You can view permitted progress data for approved students in your assigned group only. Protected assessment results, Staff Advisor approvals, and Administrator functions are restricted.',
        ),
      ],
    );
  }

  Widget _buildStudentListView(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            TextButton.icon(
              key: const Key('coordinator_back_to_overview_button'),
              onPressed: () {
                setState(() {
                  _viewMode = _CoordinatorViewMode.overview;
                });
                widget.onDetailStateChanged?.call(false);
                if (widget.activeSection !=
                    CoordinatorDashboardSection.overview) {
                  widget.onSectionChanged?.call(
                    CoordinatorDashboardSection.overview,
                  );
                }
              },
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('Back to Overview'),
            ),
            TextButton.icon(
              key: const Key('coordinator_refresh_students_button'),
              onPressed: _initializeStreams,
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('Refresh'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Approved Students (${_groupStudents.length})',
          key: const Key('coordinator_approved_students_list_title'),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: AppColors.darkNavyBlue,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Group: $_assignedGroupDetails • Tap a student card to inspect detailed progress.',
          style: const TextStyle(color: AppColors.greyBlue, fontSize: 12.5),
        ),
        const SizedBox(height: 14),
        if (_groupStudents.isEmpty)
          const StatusBanner(
            key: Key('coordinator_no_students_banner'),
            tone: BannerTone.info,
            title: 'No approved students found',
            message: 'Approved students assigned to your group will appear here automatically.',
          )
        else
          Column(
            children: _groupStudents.map((student) {
              final profile = _profileFor(student);
              final completion = profile.completionPercentage;
              final isCoord = _isStudentActiveCoordinator(student);
              final cgpaText = (profile.cgpa ?? student.cgpa) != null
                  ? (profile.cgpa ?? student.cgpa)!.toStringAsFixed(2)
                  : 'Not yet available';
              final semester =
                  profile.currentSemester ?? student.currentSemester;
              final batch = profile.academicYear.isNotEmpty
                  ? profile.academicYear
                  : (student.batch ?? 'Not yet available');
              final dept = profile.department.isNotEmpty
                  ? profile.department
                  : (student.department ?? 'Not yet available');

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: InkWell(
                  key: Key('coordinator_student_card_${student.uid}'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    setState(() {
                      _selectedStudentUid = student.uid;
                      _viewMode = _CoordinatorViewMode.studentDetail;
                    });
                    widget.onDetailStateChanged?.call(true);
                  },
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.offWhite,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.softBlue),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _StudentAvatar(
                              name: student.name,
                              photoUrl: profile.photoUrl,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        student.name,
                                        style: const TextStyle(
                                          color: AppColors.darkNavyBlue,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (isCoord)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.brightCyanBlue
                                                .withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                          child: const Text(
                                            'Coordinator',
                                            style: TextStyle(
                                              color: AppColors.brightCyanBlue,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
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
                        Wrap(
                          spacing: 14,
                          runSpacing: 4,
                          children: [
                            _MetaLabel('Department: $dept'),
                            _MetaLabel('Batch: $batch'),
                            _MetaLabel(
                              'Semester: ${semester != null ? "Sem $semester" : "Not yet available"}',
                            ),
                            _MetaLabel('CGPA: $cgpaText'),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _ChipSummaryLine(
                          label: 'Skills',
                          values: profile.skills,
                        ),
                        const SizedBox(height: 6),
                        _ChipSummaryLine(
                          label: 'Interests',
                          values: profile.interests,
                        ),
                        const SizedBox(height: 12),
                        _ProgressBarRow(
                          label: 'Profile Completion',
                          percent: completion,
                        ),
                        const SizedBox(height: 6),
                        const _KeyValueRow(
                          label: 'Learning & Development Progress',
                          value: 'Not yet available',
                        ),
                        const SizedBox(height: 4),
                        const _KeyValueRow(
                          label: 'Assessment Participation',
                          value: 'Not yet available',
                        ),
                        const SizedBox(height: 6),
                        _ProgressBarRow(
                          label: 'Overall Preparation Progress',
                          percent: completion,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
      ],
    );
  }

  Widget _buildStudentDetailView(BuildContext context) {
    final student = _groupStudents
        .where((s) => s.uid == _selectedStudentUid)
        .firstOrNull;
    if (student == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextButton.icon(
            onPressed: () => setState(() {
              _viewMode = _CoordinatorViewMode.studentList;
            }),
            icon: const Icon(Icons.arrow_back_rounded, size: 18),
            label: const Text('Back to Approved Students'),
          ),
          const StatusBanner(
            tone: BannerTone.warning,
            message: 'The selected student record is no longer available.',
          ),
        ],
      );
    }

    final profile = _profileFor(student);
    final completion = profile.completionPercentage;
    final missingAreas = _studentMissingAreas(profile);
    final cgpa = profile.cgpa ?? student.cgpa;
    final semester = profile.currentSemester ?? student.currentSemester;
    final dept = profile.department.isNotEmpty
        ? profile.department
        : (student.department ?? 'Not yet available');
    final batch = profile.academicYear.isNotEmpty
        ? profile.academicYear
        : (student.batch ?? 'Not yet available');
    final assignedClass =
        student.assignedClass ??
        AppConstants.getAssignedClassFor(
          profile.department.isNotEmpty
              ? profile.department
              : student.department,
          semester,
        ) ??
        _assignedClassLabel;
    final resumeStatus = completion >= 80 && profile.projects.isNotEmpty
        ? 'Ready for Resume Builder ($completion% profile data)'
        : 'In progress ($completion% profile data saved)';

    return Column(
      key: Key('coordinator_student_detail_${student.uid}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          key: const Key('coordinator_back_to_students_button'),
          onPressed: () => setState(() {
            _viewMode = _CoordinatorViewMode.studentList;
          }),
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
          label: const Text('Back to Approved Students'),
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.lightBlue,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.softBlue),
          ),
          child: Row(
            children: [
              _StudentAvatar(
                name: student.name,
                photoUrl: profile.photoUrl,
                radius: 26,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      student.name,
                      style: const TextStyle(
                        color: AppColors.darkNavyBlue,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      student.email,
                      style: const TextStyle(
                        color: AppColors.greyBlue,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      assignedClass,
                      style: const TextStyle(
                        color: AppColors.brightCyanBlue,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // A. Academic Information
        _SectionCard(
          title: 'A. Academic Information',
          icon: Icons.school_outlined,
          child: Column(
            children: [
              _KeyValueRow(label: 'Name', value: student.name),
              const SizedBox(height: 6),
              _KeyValueRow(label: 'Department', value: dept),
              const SizedBox(height: 6),
              _KeyValueRow(label: 'Batch', value: batch),
              const SizedBox(height: 6),
              _KeyValueRow(
                label: 'Semester',
                value: semester != null
                    ? 'Semester $semester'
                    : 'Not yet available',
              ),
              const SizedBox(height: 6),
              _KeyValueRow(
                label: 'CGPA',
                value: cgpa != null
                    ? cgpa.toStringAsFixed(2)
                    : 'Not yet available',
              ),
              const SizedBox(height: 6),
              _KeyValueRow(label: 'Assigned Class', value: assignedClass),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // B. Learning and Development
        _SectionCard(
          title: 'B. Learning and Development',
          icon: Icons.menu_book_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _KeyValueRow(
                label: 'Completed Learning Activities',
                value: 'Not yet available',
              ),
              const SizedBox(height: 6),
              const _KeyValueRow(
                label: 'Learning Module Completion',
                value: 'Not yet available',
              ),
              const SizedBox(height: 6),
              _KeyValueRow(
                label: 'Recorded Projects',
                value: profile.projects.isEmpty
                    ? 'Not yet available'
                    : '${profile.projects.length} project(s)',
              ),
              const SizedBox(height: 10),
              _ChipSummaryLine(
                label: 'Technical Skills',
                values: profile.skills,
              ),
              const SizedBox(height: 8),
              _ChipSummaryLine(
                label: 'Areas Needing Improvement',
                values: missingAreas,
                chipColor: AppColors.warningAmber.withValues(alpha: 0.14),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // C. Assessment Performance
        const _SectionCard(
          title: 'C. Assessment Performance',
          icon: Icons.quiz_outlined,
          child: Column(
            children: [
              _KeyValueRow(
                label: 'Total Assessments Attempted',
                value: 'Not yet available',
              ),
              SizedBox(height: 6),
              _KeyValueRow(
                label: 'Completed Assessments',
                value: 'Not yet available',
              ),
              SizedBox(height: 6),
              _KeyValueRow(
                label: 'Average Assessment Score',
                value: 'Not yet available',
              ),
              SizedBox(height: 6),
              _KeyValueRow(
                label: 'Subject-wise Performance',
                value: 'Not yet available',
              ),
              SizedBox(height: 6),
              _KeyValueRow(
                label: 'Assessment Participation',
                value: 'Not yet available',
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // D. Career Preparation
        _SectionCard(
          title: 'D. Career Preparation',
          icon: Icons.work_outline_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _KeyValueRow(
                label: 'Resume Completion Status',
                value: resumeStatus,
              ),
              const SizedBox(height: 6),
              const _KeyValueRow(
                label: 'Mock Interview Participation',
                value: 'Not yet available',
              ),
              const SizedBox(height: 6),
              const _KeyValueRow(
                label: 'Interview Performance',
                value: 'Not yet available',
              ),
              const SizedBox(height: 6),
              _KeyValueRow(
                label: 'Experience Entries',
                value: profile.experiences.isEmpty
                    ? 'Not yet available'
                    : '${profile.experiences.length} entry(s)',
              ),
              const SizedBox(height: 10),
              _ChipSummaryLine(
                label: 'Career Preferences',
                values: profile.careerPreferences,
              ),
              const SizedBox(height: 8),
              _ChipSummaryLine(
                label: 'Identified Skill Gaps',
                values: missingAreas,
                chipColor: AppColors.warningAmber.withValues(alpha: 0.14),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // E. Overall Progress
        _SectionCard(
          title: 'E. Overall Progress',
          icon: Icons.insights_outlined,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ProgressBarRow(
                label: 'Profile & Career Readiness',
                percent: completion,
              ),
              const SizedBox(height: 8),
              const Text(
                'Calculated from actual saved profile, academic, skill, project, and career preference data. Assessment, learning activity, and mock interview scores will be included once those backend modules are active.',
                style: TextStyle(color: AppColors.greyBlue, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _WeakAreaStat {
  const _WeakAreaStat({
    required this.area,
    required this.missingCount,
    required this.totalStudents,
  });

  final String area;
  final int missingCount;
  final int totalStudents;
}

class _StudentAvatar extends StatelessWidget {
  const _StudentAvatar({required this.name, this.photoUrl, this.radius = 20});

  final String name;
  final String? photoUrl;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final initials = trimmed.isEmpty
        ? 'S'
        : trimmed
              .split(RegExp(r'\s+'))
              .where((p) => p.isNotEmpty)
              .take(2)
              .map((p) => p[0])
              .join()
              .toUpperCase();
    final hasPhoto = photoUrl != null && photoUrl!.trim().isNotEmpty;

    return CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.darkNavyBlue,
      backgroundImage: hasPhoto ? NetworkImage(photoUrl!.trim()) : null,
      child: hasPhoto
          ? null
          : Text(
              initials,
              style: TextStyle(
                color: AppColors.white,
                fontSize: radius * 0.6,
                fontWeight: FontWeight.w700,
              ),
            ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    this.tileKey,
    required this.icon,
    required this.label,
    required this.value,
    this.subtitle,
    this.actionHint,
    this.onTap,
    this.fullWidth = false,
  });

  final Key? tileKey;
  final IconData icon;
  final String label;
  final String value;
  final String? subtitle;
  final String? actionHint;
  final VoidCallback? onTap;
  final bool fullWidth;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      width: fullWidth ? double.infinity : 155,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.offWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: onTap != null ? AppColors.brightCyanBlue : AppColors.softBlue,
          width: onTap != null ? 1.2 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.brightCyanBlue, size: 20),
              const Spacer(),
              if (onTap != null)
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 13,
                  color: AppColors.brightCyanBlue,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.darkNavyBlue,
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(color: AppColors.greyBlue, fontSize: 11.5),
          ),
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              subtitle!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.greyBlue, fontSize: 10.5),
            ),
          ],
          if (actionHint != null) ...[
            const SizedBox(height: 6),
            Text(
              actionHint!,
              style: const TextStyle(
                color: AppColors.brightCyanBlue,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );

    if (onTap == null) return content;
    return InkWell(
      key: tileKey,
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: content,
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.offWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.softBlue),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppColors.brightCyanBlue, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.darkNavyBlue,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _KeyValueRow extends StatelessWidget {
  const _KeyValueRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.darkNavyBlue,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.greyBlue,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _ProgressBarRow extends StatelessWidget {
  const _ProgressBarRow({required this.label, required this.percent});

  final String label;
  final int? percent;

  @override
  Widget build(BuildContext context) {
    final pct = percent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.darkNavyBlue,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              pct != null ? '$pct%' : 'Not yet available',
              style: const TextStyle(
                color: AppColors.brightCyanBlue,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        if (pct != null) ...[
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: (pct / 100).clamp(0.0, 1.0),
              minHeight: 7,
              backgroundColor: AppColors.softBlue,
              valueColor: const AlwaysStoppedAnimation<Color>(
                AppColors.brightCyanBlue,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _ChipSummaryLine extends StatelessWidget {
  const _ChipSummaryLine({
    required this.label,
    required this.values,
    this.chipColor,
  });

  final String label;
  final List<String> values;
  final Color? chipColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.greyBlue,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        if (values.isEmpty)
          const Text(
            'Not yet available',
            style: TextStyle(color: AppColors.greyBlue, fontSize: 12),
          )
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: values
                .map(
                  (v) => Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: chipColor ?? AppColors.lightBlue,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      v,
                      style: const TextStyle(
                        color: AppColors.darkNavyBlue,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
      ],
    );
  }
}

class _MetaLabel extends StatelessWidget {
  const _MetaLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.darkNavyBlue,
        fontSize: 12,
        fontWeight: FontWeight.w500,
      ),
    );
  }
}
