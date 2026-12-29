/// Lifecycle status for a Student Coordinator appointment record.
enum CoordinatorAppointmentStatus {
  appointed('appointed', 'Appointed (Awaiting Activation)'),
  activated('activated', 'Active'),
  revoked('revoked', 'Revoked');

  const CoordinatorAppointmentStatus(this.firestoreValue, this.displayLabel);

  final String firestoreValue;
  final String displayLabel;

  bool get isSlotActive => this == appointed || this == activated;
  bool get isRoleActive => this == activated;

  static CoordinatorAppointmentStatus fromString(String? value) {
    for (final status in CoordinatorAppointmentStatus.values) {
      if (status.firestoreValue == value) {
        return status;
      }
    }
    return CoordinatorAppointmentStatus.revoked;
  }
}

/// Firestore document stored at `student_coordinator_appointments/{studentUid}`.
class StudentCoordinatorAppointment {
  const StudentCoordinatorAppointment({
    required this.studentUid,
    required this.studentName,
    required this.studentEmail,
    required this.assignedStaffAdvisorUid,
    required this.department,
    required this.assignedClass,
    required this.status,
    required this.appointedByUid,
    this.batch,
    this.currentSemester,
    this.appointedAt,
    this.activatedAt,
    this.revokedAt,
    this.revokedByUid,
    this.revocationReason,
    this.updatedAt,
  });

  final String studentUid;
  final String studentName;
  final String studentEmail;
  final String assignedStaffAdvisorUid;
  final String department;
  final String assignedClass;
  final String? batch;
  final int? currentSemester;
  final CoordinatorAppointmentStatus status;
  final String appointedByUid;
  final DateTime? appointedAt;
  final DateTime? activatedAt;
  final DateTime? revokedAt;
  final String? revokedByUid;
  final String? revocationReason;
  final DateTime? updatedAt;

  static DateTime? _parseDateTime(dynamic raw) {
    if (raw is String) {
      return DateTime.tryParse(raw);
    }
    if (raw != null && raw.toString().contains('Timestamp')) {
      try {
        return (raw as dynamic).toDate() as DateTime?;
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  static String? _parseNullableString(dynamic raw) {
    if (raw == null) return null;
    final value = raw.toString().trim();
    return value.isEmpty ? null : value;
  }

  static int? _parseInt(dynamic raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  factory StudentCoordinatorAppointment.fromMap(
    Map<String, dynamic> map, {
    String? documentId,
  }) {
    return StudentCoordinatorAppointment(
      studentUid: _parseNullableString(map['studentUid']) ?? documentId ?? '',
      studentName: _parseNullableString(map['studentName']) ?? '',
      studentEmail: _parseNullableString(map['studentEmail']) ?? '',
      assignedStaffAdvisorUid:
          _parseNullableString(map['assignedStaffAdvisorUid']) ?? '',
      department: _parseNullableString(map['department']) ?? '',
      assignedClass: _parseNullableString(map['assignedClass']) ?? '',
      batch: _parseNullableString(map['batch']),
      currentSemester: _parseInt(map['currentSemester']),
      status: CoordinatorAppointmentStatus.fromString(
        _parseNullableString(map['status']),
      ),
      appointedByUid: _parseNullableString(map['appointedByUid']) ?? '',
      appointedAt: _parseDateTime(map['appointedAt']),
      activatedAt: _parseDateTime(map['activatedAt']),
      revokedAt: _parseDateTime(map['revokedAt']),
      revokedByUid: _parseNullableString(map['revokedByUid']),
      revocationReason: _parseNullableString(map['revocationReason']),
      updatedAt: _parseDateTime(map['updatedAt']),
    );
  }

  Map<String, dynamic> toFirestoreMap({Object? serverTimestamp}) {
    return {
      'studentUid': studentUid,
      'studentName': studentName,
      'studentEmail': studentEmail,
      'assignedStaffAdvisorUid': assignedStaffAdvisorUid,
      'department': department,
      'assignedClass': assignedClass,
      'batch': batch,
      'currentSemester': currentSemester,
      'status': status.firestoreValue,
      'appointedByUid': appointedByUid,
      'appointedAt': serverTimestamp ??
          (appointedAt ?? DateTime.now().toUtc()).toIso8601String(),
      'activatedAt': activatedAt?.toUtc().toIso8601String(),
      'revokedAt': revokedAt?.toUtc().toIso8601String(),
      'revokedByUid': revokedByUid,
      'revocationReason': revocationReason,
      'updatedAt': serverTimestamp ??
          (updatedAt ?? DateTime.now().toUtc()).toIso8601String(),
    };
  }

  StudentCoordinatorAppointment copyWith({
    CoordinatorAppointmentStatus? status,
    DateTime? activatedAt,
    DateTime? revokedAt,
    String? revokedByUid,
    String? revocationReason,
    DateTime? updatedAt,
  }) {
    return StudentCoordinatorAppointment(
      studentUid: studentUid,
      studentName: studentName,
      studentEmail: studentEmail,
      assignedStaffAdvisorUid: assignedStaffAdvisorUid,
      department: department,
      assignedClass: assignedClass,
      batch: batch,
      currentSemester: currentSemester,
      status: status ?? this.status,
      appointedByUid: appointedByUid,
      appointedAt: appointedAt,
      activatedAt: activatedAt ?? this.activatedAt,
      revokedAt: revokedAt ?? this.revokedAt,
      revokedByUid: revokedByUid ?? this.revokedByUid,
      revocationReason: revocationReason ?? this.revocationReason,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  /// Deterministic document key matching backend `_build_class_key`.
  static String buildClassKey(String advisorUid, String assignedClass) {
    final normalized = assignedClass
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return '${advisorUid.trim()}__$normalized';
  }
}

/// Non-PII aggregate group monitoring summary stored at
/// `group_monitoring_summaries/{classKey}` for Student Coordinator dashboards.
class GroupMonitoringSummary {
  const GroupMonitoringSummary({
    required this.assignedStaffAdvisorUid,
    required this.assignedClass,
    required this.department,
    this.approvedStudentCount = 0,
    this.activeCoordinatorCount = 0,
    this.averageCgpa,
    this.skillDistribution = const {},
    this.commonWeakAreas = const [],
    this.assessmentParticipationRate,
    this.learningActivityParticipationRate,
    this.updatedAt,
  });

  final String assignedStaffAdvisorUid;
  final String assignedClass;
  final String department;
  final int approvedStudentCount;
  final int activeCoordinatorCount;
  final double? averageCgpa;
  final Map<String, int> skillDistribution;
  final List<String> commonWeakAreas;
  final double? assessmentParticipationRate;
  final double? learningActivityParticipationRate;
  final DateTime? updatedAt;

  factory GroupMonitoringSummary.fromMap(Map<String, dynamic> map) {
    final rawSkills = map['skillDistribution'];
    final skillMap = <String, int>{};
    if (rawSkills is Map) {
      rawSkills.forEach((key, value) {
        if (value is num) {
          skillMap[key.toString()] = value.toInt();
        }
      });
    }
    return GroupMonitoringSummary(
      assignedStaffAdvisorUid:
          (map['assignedStaffAdvisorUid'] as String?) ?? '',
      assignedClass: (map['assignedClass'] as String?) ?? '',
      department: (map['department'] as String?) ?? '',
      approvedStudentCount: (map['approvedStudentCount'] as num?)?.toInt() ?? 0,
      activeCoordinatorCount:
          (map['activeCoordinatorCount'] as num?)?.toInt() ?? 0,
      averageCgpa: (map['averageCgpa'] as num?)?.toDouble(),
      skillDistribution: skillMap,
      commonWeakAreas: (map['commonWeakAreas'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      assessmentParticipationRate:
          (map['assessmentParticipationRate'] as num?)?.toDouble(),
      learningActivityParticipationRate:
          (map['learningActivityParticipationRate'] as num?)?.toDouble(),
      updatedAt: StudentCoordinatorAppointment._parseDateTime(map['updatedAt']),
    );
  }

  Map<String, dynamic> toFirestoreMap({Object? serverTimestamp}) {
    return {
      'assignedStaffAdvisorUid': assignedStaffAdvisorUid,
      'assignedClass': assignedClass,
      'department': department,
      'approvedStudentCount': approvedStudentCount,
      'activeCoordinatorCount': activeCoordinatorCount,
      'averageCgpa': averageCgpa,
      'skillDistribution': skillDistribution,
      'commonWeakAreas': commonWeakAreas,
      'assessmentParticipationRate': assessmentParticipationRate,
      'learningActivityParticipationRate': learningActivityParticipationRate,
      'updatedAt': serverTimestamp ??
          (updatedAt ?? DateTime.now().toUtc()).toIso8601String(),
    };
  }
}
