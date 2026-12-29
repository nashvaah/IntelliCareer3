import 'account_status.dart';
import 'user_role.dart';

/// Firestore user record stored under `users/{uid}`.
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.name,
    required this.email,
    required this.role,
    required this.accountStatus,
    this.phoneNumber,
    this.createdAt,
    this.updatedAt,
    this.emailVerified = false,
    this.dateOfBirth,
    this.department,
    this.batch,
    this.currentSemester,
    this.cgpa,
    this.skills = const [],
    this.interests = const [],
    this.assignedStaffAdvisorUid,
    this.assignedClass,
    this.roles = const [],
    this.additionalRoles = const [],
    this.coordinatorAppointmentStatus,
    this.coordinatorAppointedByUid,
    this.coordinatorAppointedAt,
    this.coordinatorActivatedAt,
    this.coordinatorRevokedAt,
    this.coordinatorAssignedClass,
    this.approvalStatus,
    this.approvedByUid,
    this.approvedAt,
    this.rejectionReason,
  });

  final String uid;
  final String name;
  final String email;
  final UserRole role;
  final AccountStatus accountStatus;
  final String? phoneNumber;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final bool emailVerified;

  // Role-specific fields
  final String? dateOfBirth;
  final String? department;
  final String? batch;
  final int? currentSemester;
  final double? cgpa;
  final List<String> skills;
  final List<String> interests;
  final String? assignedStaffAdvisorUid;
  final String? assignedClass;
  final List<String> roles;
  final List<String> additionalRoles;
  final String? coordinatorAppointmentStatus;
  final String? coordinatorAppointedByUid;
  final DateTime? coordinatorAppointedAt;
  final DateTime? coordinatorActivatedAt;
  final DateTime? coordinatorRevokedAt;
  final String? coordinatorAssignedClass;

  /// True when the Student Coordinator role has been explicitly revoked.
  bool get isCoordinatorRevoked => coordinatorAppointmentStatus == 'revoked';

  bool hasRole(UserRole target) {
    if (target == UserRole.studentCoordinator && isCoordinatorRevoked) {
      return false;
    }
    if (role == target) return true;
    if (accountStatus != AccountStatus.approved) return false;
    if (roles.contains(target.firestoreValue)) return true;
    if (additionalRoles.contains(target.firestoreValue)) return true;
    if (role == UserRole.studentCoordinator && target == UserRole.student) {
      return true;
    }
    return false;
  }

  /// Effective session roles available to this approved user, preserving
  /// backward compatibility with single-role, `additionalRoles`, and `roles` schemas.
  List<UserRole> get availableSessionRoles {
    if (accountStatus != AccountStatus.approved) return const [];
    final result = <UserRole>[];
    void addIfAllowed(UserRole candidate) {
      if (candidate == UserRole.studentCoordinator && isCoordinatorRevoked) {
        return;
      }
      if (!result.contains(candidate)) {
        result.add(candidate);
      }
    }

    if (hasRole(UserRole.student)) addIfAllowed(UserRole.student);
    if (hasRole(UserRole.studentCoordinator)) {
      addIfAllowed(UserRole.studentCoordinator);
    }
    addIfAllowed(role);
    for (final raw in roles) {
      final parsed = UserRole.fromString(raw);
      if (parsed != null) addIfAllowed(parsed);
    }
    for (final raw in additionalRoles) {
      final parsed = UserRole.fromString(raw);
      if (parsed != null) addIfAllowed(parsed);
    }
    return List<UserRole>.unmodifiable(result);
  }

  bool get hasDualStudentCoordinatorRoles =>
      availableSessionRoles.contains(UserRole.student) &&
      availableSessionRoles.contains(UserRole.studentCoordinator);

  // Approval tracking fields
  final String? approvalStatus;
  final String? approvedByUid;
  final DateTime? approvedAt;
  final String? rejectionReason;

  static DateTime? _parseDateTime(dynamic raw) {
    if (raw is DateTime) return raw;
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

  static double? _parseDouble(dynamic raw) {
    if (raw is num) return raw.toDouble();
    if (raw is String) return double.tryParse(raw.trim());
    return null;
  }

  static bool _parseBool(dynamic raw) {
    if (raw is bool) return raw;
    if (raw is String) return raw.toLowerCase() == 'true';
    return false;
  }

  static List<String> _parseStringList(dynamic raw) {
    if (raw is List) {
      return raw
          .where((e) => e != null)
          .map((e) => e.toString())
          .where((e) => e.trim().isNotEmpty)
          .toList();
    }
    return const [];
  }

  factory UserProfile.fromMap(Map<String, dynamic> map, {String? documentId}) {
    final rawAccountStatus =
        _parseNullableString(map['accountStatus']) ??
        _parseNullableString(map['approvalStatus']);
    final accountStatus = AccountStatus.fromString(rawAccountStatus);
    final rawRole = _parseNullableString(map['role']);
    final parsedRoles = _parseStringList(map['roles']);
    final resolvedRole =
        UserRole.fromString(rawRole) ??
        (parsedRoles.isNotEmpty
            ? UserRole.fromString(parsedRoles.first)
            : null) ??
        UserRole.student;

    return UserProfile(
      uid: _parseNullableString(map['uid']) ?? documentId ?? '',
      name: _parseNullableString(map['name']) ?? '',
      email: _parseNullableString(map['email']) ?? '',
      role: resolvedRole,
      accountStatus: accountStatus,
      phoneNumber: _parseNullableString(map['phoneNumber']),
      createdAt: _parseDateTime(map['createdAt']),
      updatedAt: _parseDateTime(map['updatedAt']),
      emailVerified: _parseBool(map['emailVerified']),
      dateOfBirth: _parseNullableString(map['dateOfBirth']),
      department: _parseNullableString(map['department']),
      batch: _parseNullableString(map['batch']),
      currentSemester: _parseInt(map['currentSemester']),
      cgpa: _parseDouble(map['cgpa']),
      skills: _parseStringList(map['skills']),
      interests: _parseStringList(map['interests']),
      assignedStaffAdvisorUid:
          _parseNullableString(map['assignedStaffAdvisorUid']),
      assignedClass: _parseNullableString(map['assignedClass']),
      roles: parsedRoles,
      additionalRoles: _parseStringList(map['additionalRoles']),
      coordinatorAppointmentStatus:
          _parseNullableString(map['coordinatorAppointmentStatus']),
      coordinatorAppointedByUid:
          _parseNullableString(map['coordinatorAppointedByUid']),
      coordinatorAppointedAt: _parseDateTime(map['coordinatorAppointedAt']),
      coordinatorActivatedAt: _parseDateTime(map['coordinatorActivatedAt']),
      coordinatorRevokedAt: _parseDateTime(map['coordinatorRevokedAt']),
      coordinatorAssignedClass:
          _parseNullableString(map['coordinatorAssignedClass']),
      approvalStatus:
          _parseNullableString(map['approvalStatus']) ??
          accountStatus.firestoreValue,
      approvedByUid: _parseNullableString(map['approvedByUid']),
      approvedAt: _parseDateTime(map['approvedAt']),
      rejectionReason: _parseNullableString(map['rejectionReason']),
    );
  }

  /// Serializes to Cloud Firestore `users/{uid}` format. Never includes passwords.
  Map<String, dynamic> toFirestoreMap({Object? serverTimestamp}) {
    final resolvedApprovalStatus =
        approvalStatus ?? accountStatus.firestoreValue;
    final base = <String, dynamic>{
      'uid': uid,
      'name': name.trim(),
      'email': email.trim().toLowerCase(),
      'role': role.firestoreValue,
      'roles': roles.isEmpty
          ? (role == UserRole.studentCoordinator
              ? [
                  UserRole.student.firestoreValue,
                  UserRole.studentCoordinator.firestoreValue,
                ]
              : [role.firestoreValue])
          : roles,
      'accountStatus': accountStatus.firestoreValue,
      'approvalStatus': resolvedApprovalStatus,
      'approvedByUid': approvedByUid,
      'approvedAt': approvedAt?.toUtc().toIso8601String(),
      'rejectionReason': rejectionReason,
      'emailVerified': emailVerified,
      'createdAt': serverTimestamp ??
          (createdAt ?? DateTime.now().toUtc()).toIso8601String(),
      'updatedAt': serverTimestamp ??
          (updatedAt ?? DateTime.now().toUtc()).toIso8601String(),
    };

    if (role == UserRole.administrator) {
      return base;
    }

    base['phoneNumber'] = phoneNumber;
    base['dateOfBirth'] = dateOfBirth;
    base['department'] = department;

    switch (role) {
      case UserRole.student:
        base['batch'] = batch;
        base['currentSemester'] = currentSemester;
        base['cgpa'] = cgpa;
        base['skills'] = skills;
        base['interests'] = interests;
        base['assignedStaffAdvisorUid'] = assignedStaffAdvisorUid;
        if (additionalRoles.isNotEmpty) {
          base['additionalRoles'] = additionalRoles;
        }
        if (coordinatorAppointmentStatus != null) {
          base['coordinatorAppointmentStatus'] = coordinatorAppointmentStatus;
          base['coordinatorAppointedByUid'] = coordinatorAppointedByUid;
          base['coordinatorAppointedAt'] =
              coordinatorAppointedAt?.toUtc().toIso8601String();
          base['coordinatorActivatedAt'] =
              coordinatorActivatedAt?.toUtc().toIso8601String();
          base['coordinatorRevokedAt'] =
              coordinatorRevokedAt?.toUtc().toIso8601String();
          base['coordinatorAssignedClass'] = coordinatorAssignedClass;
        }
      case UserRole.studentCoordinator:
        base['batch'] = batch;
        base['currentSemester'] = currentSemester;
        base['cgpa'] = cgpa;
        base['skills'] = skills;
        base['interests'] = interests;
        base['assignedStaffAdvisorUid'] = assignedStaffAdvisorUid;
        base['additionalRoles'] = additionalRoles.isEmpty
            ? [UserRole.student.firestoreValue]
            : additionalRoles;
      case UserRole.staffAdvisor:
        base['assignedClass'] = assignedClass;
      case UserRole.placementCoordinator:
      case UserRole.administrator:
        break;
    }

    return base;
  }

  UserProfile copyWith({
    String? name,
    String? phoneNumber,
    String? dateOfBirth,
    String? department,
    AccountStatus? accountStatus,
    String? approvalStatus,
    String? approvedByUid,
    DateTime? approvedAt,
    String? rejectionReason,
    DateTime? updatedAt,
    bool? emailVerified,
    List<String>? roles,
    List<String>? additionalRoles,
    String? coordinatorAppointmentStatus,
    String? coordinatorAppointedByUid,
    DateTime? coordinatorAppointedAt,
    DateTime? coordinatorActivatedAt,
    DateTime? coordinatorRevokedAt,
    String? coordinatorAssignedClass,
  }) {
    return UserProfile(
      uid: uid,
      name: name ?? this.name,
      email: email,
      role: role,
      accountStatus: accountStatus ?? this.accountStatus,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      emailVerified: emailVerified ?? this.emailVerified,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      department: department ?? this.department,
      batch: batch,
      currentSemester: currentSemester,
      cgpa: cgpa,
      skills: skills,
      interests: interests,
      assignedStaffAdvisorUid: assignedStaffAdvisorUid,
      assignedClass: assignedClass,
      roles: roles ?? this.roles,
      additionalRoles: additionalRoles ?? this.additionalRoles,
      coordinatorAppointmentStatus:
          coordinatorAppointmentStatus ?? this.coordinatorAppointmentStatus,
      coordinatorAppointedByUid:
          coordinatorAppointedByUid ?? this.coordinatorAppointedByUid,
      coordinatorAppointedAt:
          coordinatorAppointedAt ?? this.coordinatorAppointedAt,
      coordinatorActivatedAt:
          coordinatorActivatedAt ?? this.coordinatorActivatedAt,
      coordinatorRevokedAt: coordinatorRevokedAt ?? this.coordinatorRevokedAt,
      coordinatorAssignedClass:
          coordinatorAssignedClass ?? this.coordinatorAssignedClass,
      approvalStatus: approvalStatus ?? this.approvalStatus,
      approvedByUid: approvedByUid ?? this.approvedByUid,
      approvedAt: approvedAt ?? this.approvedAt,
      rejectionReason: rejectionReason ?? this.rejectionReason,
    );
  }
}

/// Approved Staff Advisor option fetched dynamically from Firestore.
class StaffAdvisorOption {
  const StaffAdvisorOption({
    required this.uid,
    required this.name,
    this.email = '',
    required this.department,
    this.assignedClass,
  });

  final String uid;
  final String name;
  final String email;
  final String department;
  final String? assignedClass;

  String get displayLabel {
    final details = [
      if (department.isNotEmpty) department,
      if (assignedClass != null && assignedClass!.isNotEmpty) assignedClass!,
    ].join(' • ');
    return details.isEmpty ? name : '$name ($details)';
  }

  factory StaffAdvisorOption.fromMap(
    Map<String, dynamic> map, {
    String? documentId,
  }) {
    return StaffAdvisorOption(
      uid: (map['uid'] as String?) ?? documentId ?? '',
      name: (map['name'] as String?) ?? '',
      email: (map['email'] as String?) ?? '',
      department: (map['department'] as String?) ?? '',
      assignedClass: map['assignedClass'] as String?,
    );
  }

  factory StaffAdvisorOption.fromUserProfile(UserProfile profile) {
    return StaffAdvisorOption(
      uid: profile.uid,
      name: profile.name,
      email: profile.email,
      department: profile.department ?? '',
      assignedClass: profile.assignedClass,
    );
  }
}
