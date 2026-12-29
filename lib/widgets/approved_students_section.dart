import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';
import '../models/account_status.dart';
import '../models/coordinator_appointment.dart';
import '../models/user_profile.dart';
import '../models/user_role.dart';
import '../services/auth_controller.dart';
import '../services/auth_service.dart';
import 'status_banner.dart';

/// Staff Advisor dashboard section displaying live approved students assigned to
/// the advisor, with selection and confirmation workflow to appoint up to two
/// Student Coordinators per assigned class/group and revoke active appointments.
class ApprovedStudentsSection extends StatefulWidget {
  const ApprovedStudentsSection({
    super.key,
    required this.authController,
    required this.advisor,
  });

  final AuthController authController;
  final UserProfile advisor;

  @override
  State<ApprovedStudentsSection> createState() =>
      _ApprovedStudentsSectionState();
}

class _ApprovedStudentsSectionState extends State<ApprovedStudentsSection> {
  StreamSubscription<List<UserProfile>>? _studentsSub;
  StreamSubscription<List<StudentCoordinatorAppointment>>? _appointmentsSub;

  bool _isExpanded = false;
  bool _isLoadingStudents = true;
  bool _isLoadingAppointments = true;
  bool _isProcessing = false;

  String? _studentsError;
  String? _appointmentsError;
  String? _feedbackMessage;
  bool _feedbackSuccess = true;

  List<UserProfile> _approvedStudents = const [];
  Map<String, StudentCoordinatorAppointment> _appointmentsByStudentUid =
      const {};
  final Set<String> _selectedStudentUids = <String>{};

  String? _lastSyncedSignature;

  @override
  void initState() {
    super.initState();
    _subscribeStreams();
  }

  @override
  void dispose() {
    _studentsSub?.cancel();
    _appointmentsSub?.cancel();
    super.dispose();
  }

  void _subscribeStreams() {
    _studentsSub?.cancel();
    _appointmentsSub?.cancel();

    setState(() {
      _isLoadingStudents = true;
      _isLoadingAppointments = true;
      _studentsError = null;
      _appointmentsError = null;
    });

    _studentsSub = widget.authController.watchApprovedStudents().listen(
      (students) {
        if (!mounted) return;
        final filtered = students
            .where(
              (s) =>
                  s.role == UserRole.student &&
                  s.accountStatus == AccountStatus.approved &&
                  s.assignedStaffAdvisorUid == widget.advisor.uid,
            )
            .toList();
        debugPrint(
          '[ApprovedStudentsSection] Received ${filtered.length} approved student(s) for advisorUid=${widget.advisor.uid}',
        );
        setState(() {
          _approvedStudents = filtered;
          _isLoadingStudents = false;
          _studentsError = null;
          _selectedStudentUids.removeWhere(
            (uid) => !filtered.any((s) => s.uid == uid),
          );
        });
        _maybeSyncGroupSummary();
      },
      onError: (Object error) {
        if (!mounted) return;
        debugPrint(
          '[ApprovedStudentsSection] Students stream error: ${error is FirebaseException ? error.code : error.runtimeType}',
        );
        setState(() {
          _isLoadingStudents = false;
          _studentsError = _friendlyError(
            error,
            'Unable to load approved students assigned to you.',
            isAppointments: false,
          );
        });
      },
    );

    _appointmentsSub =
        widget.authController.watchCoordinatorAppointments().listen(
      (appointments) {
        if (!mounted) return;
        final map = <String, StudentCoordinatorAppointment>{};
        for (final appt in appointments) {
          if (appt.assignedStaffAdvisorUid == widget.advisor.uid) {
            map[appt.studentUid] = appt;
          }
        }
        debugPrint(
          '[ApprovedStudentsSection] Received ${map.length} appointment(s) for advisorUid=${widget.advisor.uid}',
        );
        setState(() {
          _appointmentsByStudentUid = map;
          _isLoadingAppointments = false;
          _appointmentsError = null;
          _selectedStudentUids.removeWhere((uid) {
            final appt = map[uid];
            return appt != null && appt.status.isSlotActive;
          });
        });
        _maybeSyncGroupSummary();
      },
      onError: (Object error) {
        if (!mounted) return;
        debugPrint(
          '[ApprovedStudentsSection] Appointments stream error: ${error is FirebaseException ? error.code : error.runtimeType}',
        );
        setState(() {
          _isLoadingAppointments = false;
          _appointmentsError = _friendlyError(
            error,
            'Unable to load Student Coordinator appointments.',
            isAppointments: true,
          );
        });
      },
    );
  }

  void _maybeSyncGroupSummary() {
    if (_isLoadingStudents ||
        _isLoadingAppointments ||
        _studentsError != null ||
        _appointmentsError != null) {
      return;
    }
    final appointments = _appointmentsByStudentUid.values.toList();
    final sig = [
      _approvedStudents.map((s) => '${s.uid}:${s.cgpa}:${s.skills.join(",")}').join('|'),
      appointments.map((a) => '${a.studentUid}:${a.status.firestoreValue}').join('|'),
    ].join('##');
    if (sig == _lastSyncedSignature) return;
    _lastSyncedSignature = sig;
    widget.authController.syncGroupMonitoringSummary(
      approvedStudents: _approvedStudents,
      appointments: appointments,
    );
  }

  String _friendlyError(
    Object error,
    String fallback, {
    required bool isAppointments,
  }) {
    if (error is AuthServiceException) {
      return error.message;
    }
    if (error is FirebaseException) {
      return switch (error.code) {
        'permission-denied' => isAppointments
            ? 'Student Coordinator appointment records are not readable yet (permission-denied). Approved students are shown below. Deploy the updated firestore.rules to project intellicareer-8fc5f to enable appointment tracking and updates.'
            : '$fallback (permission-denied). Verify your Staff Advisor account is approved and updated firestore.rules are deployed.',
        'failed-precondition' =>
          '$fallback (failed-precondition: missing Firestore composite index). Deploy firestore.indexes.json to project intellicareer-8fc5f.',
        'unauthenticated' =>
          'Your authentication session expired. Please sign out and sign in again.',
        'unavailable' =>
          'Cloud Firestore is temporarily unavailable. Check your internet connection and tap Refresh.',
        _ => '$fallback (${error.code}): ${error.message ?? "unknown error"}',
      };
    }
    final text = error.toString();
    if (text.contains('permission-denied')) {
      return isAppointments
          ? 'Student Coordinator appointment records are not readable yet (permission-denied). Approved students are shown below. Deploy the updated firestore.rules to project intellicareer-8fc5f to enable appointment tracking and updates.'
          : '$fallback (permission-denied). Verify your Staff Advisor account is approved and updated firestore.rules are deployed.';
    }
    return fallback;
  }

  /// Resolves the student's appointment status from the dedicated appointments
  /// stream when available, falling back to non-sensitive metadata on the
  /// student's `users/{uid}` document if appointments rules aren't deployed yet.
  CoordinatorAppointmentStatus? _statusForStudent(UserProfile student) {
    final appt = _appointmentsByStudentUid[student.uid];
    if (appt != null) return appt.status;
    final raw = student.coordinatorAppointmentStatus;
    if (raw == null || raw.isEmpty) return null;
    return CoordinatorAppointmentStatus.fromString(raw);
  }

  int get _activeSlotCount {
    if (_appointmentsError == null) {
      return _appointmentsByStudentUid.values
          .where((a) => a.status.isSlotActive)
          .length;
    }
    return _approvedStudents
        .where((s) => _statusForStudent(s)?.isSlotActive ?? false)
        .length;
  }

  int get _remainingSlots =>
      (AppConstants.maxActiveCoordinatorsPerClass - _activeSlotCount)
          .clamp(0, AppConstants.maxActiveCoordinatorsPerClass);

  bool _isStudentAlreadyActive(UserProfile student) {
    return _statusForStudent(student)?.isSlotActive ?? false;
  }

  void _toggleSelection(UserProfile student, bool? checked) {
    if (_isProcessing) return;
    setState(() {
      _feedbackMessage = null;
      if (checked == true) {
        if (_isStudentAlreadyActive(student)) return;
        if (_selectedStudentUids.length >= _remainingSlots) {
          _feedbackSuccess = false;
          _feedbackMessage = _remainingSlots == 0
              ? 'Maximum of ${AppConstants.maxActiveCoordinatorsPerClass} active Student Coordinators reached for your class. Revoke an existing appointment first.'
              : 'You can select up to $_remainingSlots more student(s) (maximum ${AppConstants.maxActiveCoordinatorsPerClass} active per class).';
          return;
        }
        _selectedStudentUids.add(student.uid);
      } else {
        _selectedStudentUids.remove(student.uid);
      }
    });
  }

  Future<void> _handleAppointSelected() async {
    if (_isProcessing || _selectedStudentUids.isEmpty) return;

    final selected = _approvedStudents
        .where((s) => _selectedStudentUids.contains(s.uid))
        .toList();
    if (selected.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => _ConfirmAppointmentDialog(
        students: selected,
        assignedClass: widget.advisor.assignedClass ?? 'Assigned Class',
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _isProcessing = true;
      _feedbackMessage = null;
    });

    try {
      final result =
          await widget.authController.appointStudentCoordinators(selected);
      if (!mounted) return;
      setState(() {
        _feedbackSuccess = result.success;
        _feedbackMessage = result.message;
        if (result.success) {
          _selectedStudentUids.clear();
        }
      });
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  Future<void> _handleRevoke(
    UserProfile student,
    StudentCoordinatorAppointment appt,
  ) async {
    if (_isProcessing) return;
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _ConfirmRevokeDialog(student: student),
    );
    if (reason == null || !mounted) return;

    setState(() {
      _isProcessing = true;
      _feedbackMessage = null;
    });

    try {
      final result =
          await widget.authController.revokeStudentCoordinatorAppointment(
        studentUid: appt.studentUid,
        reason: reason,
      );
      if (!mounted) return;
      setState(() {
        _feedbackSuccess = result.success;
        _feedbackMessage = result.message;
      });
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = _isLoadingStudents;
    final loadError = _studentsError;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Clickable card/header allowing Staff Advisor to open the complete list.
        InkWell(
          key: const Key('approved_students_section_card'),
          borderRadius: BorderRadius.circular(14),
          onTap: () => setState(() => _isExpanded = !_isExpanded),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: _isExpanded
                  ? context.appAccentTint
                  : context.appMutedSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: _isExpanded
                    ? AppColors.brightCyanBlue
                    : context.appBorder,
                width: _isExpanded ? 1.4 : 1.0,
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.brightCyanBlue.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.verified_user_outlined,
                    color: AppColors.brightCyanBlue,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Approved Students',
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: context.appTextPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isLoading
                            ? 'Loading assigned approved students...'
                            : loadError != null
                                ? 'Unable to load approved students — tap to view details'
                                : '${_approvedStudents.length} approved student(s) • $_activeSlotCount/${AppConstants.maxActiveCoordinatorsPerClass} Student Coordinator slots used',
                        style: TextStyle(
                          color: context.appTextSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  _isExpanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  color: context.appTextPrimary,
                ),
              ],
            ),
          ),
        ),
        if (_isExpanded) ...[
          const SizedBox(height: 14),
          if (_feedbackMessage != null) ...[
            StatusBanner(
              key: const Key('approved_students_feedback_banner'),
              tone: _feedbackSuccess ? BannerTone.success : BannerTone.error,
              message: _feedbackMessage!,
            ),
            const SizedBox(height: 12),
          ],
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                'Select 1 or 2 approved students to appoint as Student Coordinators (max ${AppConstants.maxActiveCoordinatorsPerClass} active per class).',
                style: const TextStyle(
                  color: AppColors.greyBlue,
                  fontSize: 12.5,
                ),
              ),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  TextButton.icon(
                    key: const Key('refresh_approved_students_button'),
                    onPressed: _isProcessing ? null : _subscribeStreams,
                    icon: const Icon(Icons.refresh_rounded, size: 17),
                    label: const Text('Refresh'),
                  ),
                  ElevatedButton.icon(
                    key: const Key('appoint_student_coordinator_button'),
                    onPressed: _isProcessing ||
                            _selectedStudentUids.isEmpty ||
                            _remainingSlots == 0
                        ? null
                        : _handleAppointSelected,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brightCyanBlue,
                      foregroundColor: AppColors.white,
                      minimumSize: const Size(0, 42),
                    ),
                    icon: const Icon(Icons.group_add_outlined, size: 18),
                    label: Text(
                      _selectedStudentUids.isEmpty
                          ? 'Appoint as Student Coordinator'
                          : 'Appoint as Student Coordinator (${_selectedStudentUids.length})',
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_appointmentsError != null && loadError == null) ...[
            StatusBanner(
              key: const Key('coordinator_appointments_warning_banner'),
              tone: BannerTone.warning,
              title: 'Coordinator Appointment Status Unavailable',
              message: _appointmentsError!,
            ),
            const SizedBox(height: 12),
          ],
          if (isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 10),
                    Text(
                      'Loading approved students...',
                      style: TextStyle(color: AppColors.greyBlue, fontSize: 13),
                    ),
                  ],
                ),
              ),
            )
          else if (loadError != null)
            StatusBanner(
              key: const Key('approved_students_error_banner'),
              tone: BannerTone.error,
              title: 'Unable to Load Approved Students',
              message: loadError,
            )
          else if (_approvedStudents.isEmpty)
            const StatusBanner(
              key: Key('no_approved_students_banner'),
              tone: BannerTone.info,
              title: 'No approved students found',
              message:
                  'Approved students assigned to you will appear here automatically.',
            )
          else
            Column(
              children: _approvedStudents.map((student) {
                final appt = _appointmentsByStudentUid[student.uid];
                final apptStatus = _statusForStudent(student);
                final isSlotActive = apptStatus?.isSlotActive ?? false;
                final isSelected = _selectedStudentUids.contains(student.uid);
                final assignedClass = student.assignedClass ??
                    widget.advisor.assignedClass ??
                    AppConstants.getAssignedClassFor(
                      student.department,
                      student.currentSemester,
                    ) ??
                    'Not Assigned';

                return Container(
                  key: Key('approved_student_card_${student.uid}'),
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? context.appAccentTint
                        : context.appMutedSurface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isSelected
                          ? AppColors.brightCyanBlue
                          : context.appBorder,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Checkbox(
                            key: Key('select_student_${student.uid}'),
                            value: isSelected,
                            onChanged: _isProcessing || isSlotActive
                                ? null
                                : (val) => _toggleSelection(student, val),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    Text(
                                      student.name,
                                      style: TextStyle(
                                        color: context.appTextPrimary,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 15,
                                      ),
                                    ),
                                    if (apptStatus != null)
                                      _AppointmentBadge(status: apptStatus),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  student.email,
                                  style: const TextStyle(
                                    color: AppColors.greyBlue,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 16,
                                  runSpacing: 6,
                                  children: [
                                    if (student.department != null)
                                      _DetailText(
                                        'Department: ${student.department}',
                                      ),
                                    if (student.batch != null)
                                      _DetailText('Batch: ${student.batch}'),
                                    if (student.currentSemester != null)
                                      _DetailText(
                                        'Semester: ${student.currentSemester}',
                                      ),
                                    if (student.cgpa != null)
                                      _DetailText('CGPA: ${student.cgpa}'),
                                    _DetailText('Class: $assignedClass'),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (isSlotActive && appt != null)
                            OutlinedButton.icon(
                              key: Key('revoke_coordinator_${student.uid}'),
                              onPressed: _isProcessing
                                  ? null
                                  : () => _handleRevoke(student, appt),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.errorRed,
                                side: const BorderSide(
                                  color: AppColors.errorRed,
                                ),
                                minimumSize: const Size(0, 38),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                              ),
                              icon: const Icon(
                                Icons.person_remove_outlined,
                                size: 16,
                              ),
                              label: const Text('Revoke'),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ],
    );
  }
}

class _DetailText extends StatelessWidget {
  const _DetailText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        color: context.appTextPrimary,
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
      ),
    );
  }
}

class _AppointmentBadge extends StatelessWidget {
  const _AppointmentBadge({required this.status});

  final CoordinatorAppointmentStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      CoordinatorAppointmentStatus.appointed => (
          'Coordinator • Appointed',
          AppColors.warningAmber,
        ),
      CoordinatorAppointmentStatus.activated => (
          'Student Coordinator • Active',
          AppColors.successGreen,
        ),
      CoordinatorAppointmentStatus.revoked => (
          'Appointment Revoked',
          AppColors.errorRed,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ConfirmAppointmentDialog extends StatelessWidget {
  const _ConfirmAppointmentDialog({
    required this.students,
    required this.assignedClass,
  });

  final List<UserProfile> students;
  final String assignedClass;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.white,
      title: const Text(
        'Confirm Student Coordinator Appointment',
        style: TextStyle(
          color: AppColors.darkNavyBlue,
          fontWeight: FontWeight.w700,
          fontSize: 17,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Appoint the following student(s) as Student Coordinators for $assignedClass?',
            style: const TextStyle(color: AppColors.greyBlue, fontSize: 13.5),
          ),
          const SizedBox(height: 12),
          ...students.map(
            (s) => Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    size: 16,
                    color: AppColors.brightCyanBlue,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${s.name} (${s.email})',
                      style: const TextStyle(
                        color: AppColors.darkNavyBlue,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Each appointed student will keep their existing Student account and must activate the Student Coordinator role from their existing account.',
            style: TextStyle(color: AppColors.greyBlue, fontSize: 12),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          key: const Key('confirm_appoint_coordinator_button'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.brightCyanBlue,
            foregroundColor: AppColors.white,
            minimumSize: const Size(140, 42),
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Confirm Appointment'),
        ),
      ],
    );
  }
}

class _ConfirmRevokeDialog extends StatefulWidget {
  const _ConfirmRevokeDialog({required this.student});

  final UserProfile student;

  @override
  State<_ConfirmRevokeDialog> createState() => _ConfirmRevokeDialogState();
}

class _ConfirmRevokeDialogState extends State<_ConfirmRevokeDialog> {
  final TextEditingController _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.white,
      title: const Text(
        'Revoke Student Coordinator Appointment',
        style: TextStyle(
          color: AppColors.darkNavyBlue,
          fontWeight: FontWeight.w700,
          fontSize: 17,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Revoke Student Coordinator access for ${widget.student.name}? Their approved Student account and progress will remain intact.',
            style: const TextStyle(color: AppColors.greyBlue, fontSize: 13.5),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('revoke_reason_input'),
            controller: _reasonController,
            maxLines: 2,
            decoration: const InputDecoration(
              hintText: 'Optional reason for revocation',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          key: const Key('confirm_revoke_coordinator_button'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.errorRed,
            foregroundColor: AppColors.white,
            minimumSize: const Size(120, 42),
          ),
          onPressed: () =>
              Navigator.of(context).pop(_reasonController.text.trim()),
          child: const Text('Confirm Revoke'),
        ),
      ],
    );
  }
}
