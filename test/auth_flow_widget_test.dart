import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intellicareer/core/constants/app_constants.dart';
import 'package:intellicareer/core/theme/app_theme.dart';
import 'package:intellicareer/main.dart';
import 'package:intellicareer/models/account_status.dart';
import 'package:intellicareer/models/coordinator_appointment.dart';
import 'package:intellicareer/models/student_profile.dart';
import 'package:intellicareer/models/user_profile.dart';
import 'package:intellicareer/models/user_role.dart';
import 'package:intellicareer/routing/app_routes.dart';
import 'package:intellicareer/screens/student/pages/student_profile_page.dart';
import 'package:intellicareer/services/auth_controller.dart';
import 'package:intellicareer/services/auth_service.dart';

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({List<UserProfile>? initialUsers}) {
    for (final user in initialUsers ?? const <UserProfile>[]) {
      usersByUid[user.uid] = user;
      usersByEmail[user.email.toLowerCase()] = user;
      passwordsByEmail[user.email.toLowerCase()] = 'Pass@1234';
    }
  }

  final Map<String, UserProfile> usersByUid = {};
  final Map<String, UserProfile> usersByEmail = {};
  final Map<String, String> passwordsByEmail = {};
  final Map<String, StudentCoordinatorAppointment> appointmentsByStudentUid =
      {};
  final Map<String, GroupMonitoringSummary> groupSummariesByClassKey = {};
  final Map<String, UserRole?> savedActiveRoleByUid = {};
  final List<RegistrationRequest> submittedRequests = [];
  final StreamController<int> _changeController =
      StreamController<int>.broadcast();
  UserProfile? activeUser;
  bool rememberMePref = false;
  String? rememberedEmailPref;
  String? lastPasswordResetEmail;
  bool simulateAppointmentsPermissionDenied = false;
  String? simulateApprovedStudentsError;

  void _emitChange() {
    if (!_changeController.isClosed) {
      _changeController.add(DateTime.now().microsecondsSinceEpoch);
    }
  }

  @override
  bool get isFirebaseReady => true;

  @override
  Future<List<StaffAdvisorOption>> fetchApprovedStaffAdvisors({
    String? department,
    int? currentSemester,
  }) async {
    final expectedClass = AppConstants.getAssignedClassFor(
      department,
      currentSemester,
    );
    return usersByUid.values
        .where((u) {
          if (u.role != UserRole.staffAdvisor ||
              u.accountStatus != AccountStatus.approved) {
            return false;
          }
          if (department != null && u.department != department) {
            return false;
          }
          if (expectedClass != null &&
              (u.assignedClass ?? '').trim() != expectedClass) {
            return false;
          }
          return true;
        })
        .map(StaffAdvisorOption.fromUserProfile)
        .toList();
  }

  @override
  Future<UserProfile?> getCurrentUserProfile() async => activeUser;

  @override
  Future<bool> getRememberMePreference() async => rememberMePref;

  @override
  Future<String?> getRememberedEmail() async => rememberedEmailPref;

  @override
  Future<AuthActionResult> registerUser(
    RegistrationRequest request, {
    UserProfile? actingAdmin,
  }) async {
    final isAdminSession =
        actingAdmin != null &&
        actingAdmin.role == UserRole.administrator &&
        actingAdmin.accountStatus == AccountStatus.approved;

    if (usersByEmail.containsKey(request.email.toLowerCase())) {
      return const AuthActionResult(
        success: false,
        message: 'An account already exists with this email address.',
      );
    }

    if (request.role == UserRole.studentCoordinator) {
      return const AuthActionResult(
        success: false,
        message: 'Student Coordinator self-registration is disabled. An approved Staff Advisor must appoint an approved student first, then the student activates the role using their existing account.',
      );
    }

    if (request.role == UserRole.student) {
      final advisor = usersByUid[request.assignedStaffAdvisorUid ?? ''];
      if (advisor == null ||
          advisor.role != UserRole.staffAdvisor ||
          advisor.accountStatus != AccountStatus.approved) {
        return const AuthActionResult(
          success: false,
          message: 'Selected Staff Advisor must be an approved Staff Advisor account.',
        );
      }
    }

    submittedRequests.add(request);
    final isAdminProvisioned =
        isAdminSession &&
        (request.role == UserRole.administrator ||
            request.role == UserRole.placementCoordinator);
    final status = isAdminProvisioned
        ? AccountStatus.approved
        : AccountStatus.pending;

    final uid = 'uid-${submittedRequests.length + 100}';
    final profile = UserProfile(
      uid: uid,
      name: request.name,
      email: request.email.toLowerCase(),
      role: request.role,
      accountStatus: status,
      approvalStatus: status.firestoreValue,
      approvedByUid: isAdminProvisioned ? actingAdmin.uid : null,
      phoneNumber: request.phoneNumber,
      dateOfBirth: request.dateOfBirth,
      department: request.department,
      batch: request.batch,
      currentSemester: request.currentSemester,
      cgpa: request.cgpa,
      skills: request.skills,
      interests: request.interests,
      assignedStaffAdvisorUid: request.assignedStaffAdvisorUid,
      assignedClass: request.assignedClass,
    );

    usersByUid[uid] = profile;
    usersByEmail[profile.email] = profile;
    passwordsByEmail[profile.email] = request.password;

    if (!isAdminSession) {
      activeUser = null;
    }

    final pendingMessage = switch (request.role) {
      UserRole.staffAdvisor => 'Awaiting Placement Coordinator approval.',
      UserRole.administrator =>
        'Your Administrator registration is awaiting approval.',
      UserRole.placementCoordinator =>
        'Your Placement Coordinator registration is awaiting approval.',
      _ => 'Your registration is awaiting Staff Advisor approval.',
    };

    return AuthActionResult(
      success: true,
      isPendingApproval: status == AccountStatus.pending,
      profile: profile,
      message: status == AccountStatus.pending
          ? pendingMessage
          : '${request.role.displayName} account created.',
    );
  }

  @override
  Future<List<UserProfile>> fetchPendingApprovalsForApprover(
    UserProfile approver, {
    UserRole? targetRole,
  }) async {
    if (approver.accountStatus != AccountStatus.approved) return const [];
    List<UserProfile> filterTargetRole(List<UserProfile> users) {
      return targetRole == null
          ? users
          : users.where((user) => user.role == targetRole).toList();
    }

    if (approver.role == UserRole.staffAdvisor) {
      return filterTargetRole(
        usersByUid.values
            .where(
              (u) =>
                  u.accountStatus == AccountStatus.pending &&
                  u.assignedStaffAdvisorUid == approver.uid &&
                  (u.role == UserRole.student ||
                      u.role == UserRole.studentCoordinator),
            )
            .toList(),
      );
    }
    if (approver.role == UserRole.placementCoordinator) {
      return filterTargetRole(
        usersByUid.values
            .where(
              (u) =>
                  u.accountStatus == AccountStatus.pending &&
                  u.role == UserRole.staffAdvisor,
            )
            .toList(),
      );
    }
    if (approver.role == UserRole.administrator) {
      return filterTargetRole(
        usersByUid.values
            .where(
              (u) =>
                  u.accountStatus == AccountStatus.pending &&
                  (u.role == UserRole.administrator ||
                      u.role == UserRole.placementCoordinator),
            )
            .toList(),
      );
    }
    return const [];
  }

  @override
  Future<AuthActionResult> reviewPendingRegistration({
    required UserProfile approver,
    required UserProfile targetUser,
    required bool approve,
    String? rejectionReason,
  }) async {
    final err = FirebaseAuthRepository.validateApprovalPermission(
      approver: approver,
      targetUser: targetUser,
    );
    if (err != null) {
      return AuthActionResult(success: false, message: err);
    }

    final newStatus = approve ? AccountStatus.approved : AccountStatus.rejected;
    final updated = targetUser.copyWith(
      accountStatus: newStatus,
      approvalStatus: newStatus.firestoreValue,
      approvedByUid: approver.uid,
      approvedAt: DateTime.now().toUtc(),
      rejectionReason: approve ? null : rejectionReason,
    );
    usersByUid[targetUser.uid] = updated;
    usersByEmail[updated.email] = updated;
    _emitChange();

    return AuthActionResult(
      success: true,
      profile: updated,
      message: approve
          ? '${updated.name} has been approved.'
          : '${updated.name} registration was rejected.',
    );
  }

  @override
  Future<AuthActionResult> sendPasswordResetEmail(String email) async {
    lastPasswordResetEmail = email.trim();
    return const AuthActionResult(
      success: true,
      message: 'Password reset instructions sent.',
    );
  }

  @override
  Future<AuthActionResult> signIn({
    required String email,
    required String password,
    required bool rememberMe,
  }) async {
    final normalized = email.trim().toLowerCase();
    final profile = usersByEmail[normalized];
    if (profile == null || passwordsByEmail[normalized] != password) {
      return const AuthActionResult(
        success: false,
        message: 'Invalid email or password.',
      );
    }
    if (profile.accountStatus == AccountStatus.pending) {
      final msg = switch (profile.role) {
        UserRole.staffAdvisor => 'Awaiting Placement Coordinator approval.',
        UserRole.administrator =>
          'Your Administrator registration is awaiting approval.',
        UserRole.placementCoordinator =>
          'Your Placement Coordinator registration is awaiting approval.',
        _ => 'Your registration is awaiting Staff Advisor approval.',
      };
      return AuthActionResult(
        success: false,
        isPendingApproval: true,
        message: msg,
      );
    }
    if (profile.accountStatus == AccountStatus.rejected) {
      final reason =
          profile.rejectionReason != null &&
              profile.rejectionReason!.trim().isNotEmpty
          ? ' Reason: ${profile.rejectionReason}'
          : '';
      final msg = switch (profile.role) {
        UserRole.staffAdvisor =>
          'Your registration has been rejected. Please contact your Placement Coordinator.$reason',
        UserRole.administrator || UserRole.placementCoordinator =>
          'Your registration has been rejected.$reason',
        _ =>
          'Your registration has been rejected. Please contact your Staff Advisor.$reason',
      };
      return AuthActionResult(success: false, message: msg);
    }
    rememberMePref = rememberMe;
    rememberedEmailPref = rememberMe ? normalized : null;
    activeUser = profile;
    return AuthActionResult(
      success: true,
      message: 'Signed in.',
      profile: profile,
    );
  }

  List<UserProfile> _approvedStudentsFor(UserProfile advisor) {
    final list = usersByUid.values
        .where(
          (u) =>
              u.role == UserRole.student &&
              u.accountStatus == AccountStatus.approved &&
              u.assignedStaffAdvisorUid == advisor.uid,
        )
        .toList();
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  List<StudentCoordinatorAppointment> _appointmentsFor(UserProfile advisor) {
    return appointmentsByStudentUid.values
        .where((a) => a.assignedStaffAdvisorUid == advisor.uid)
        .toList();
  }

  @override
  Stream<List<UserProfile>> watchApprovedStudentsForAdvisor(
    UserProfile advisor,
  ) {
    if (simulateApprovedStudentsError != null) {
      return Stream.error(AuthServiceException(simulateApprovedStudentsError!));
    }
    return Stream<List<UserProfile>>.multi((controller) {
      controller.add(_approvedStudentsFor(advisor));
      final sub = _changeController.stream.listen((_) {
        controller.add(_approvedStudentsFor(advisor));
      });
      controller.onCancel = sub.cancel;
    });
  }

  @override
  Stream<List<StudentCoordinatorAppointment>> watchAppointmentsForAdvisor(
    UserProfile advisor,
  ) {
    if (simulateAppointmentsPermissionDenied) {
      return Stream.error(
        const AuthServiceException(
          'Student Coordinator appointment records are not readable yet (permission-denied).',
        ),
      );
    }
    return Stream<List<StudentCoordinatorAppointment>>.multi((controller) {
      controller.add(_appointmentsFor(advisor));
      final sub = _changeController.stream.listen((_) {
        controller.add(_appointmentsFor(advisor));
      });
      controller.onCancel = sub.cancel;
    });
  }

  @override
  Stream<List<UserProfile>> watchGroupApprovedStudents(
    UserProfile coordinator,
  ) {
    final advisorUid = coordinator.assignedStaffAdvisorUid ?? '';
    return Stream<List<UserProfile>>.multi((controller) {
      List<UserProfile> buildList() =>
          usersByUid.values
              .where(
                (u) =>
                    u.role == UserRole.student &&
                    u.accountStatus == AccountStatus.approved &&
                    u.assignedStaffAdvisorUid == advisorUid,
              )
              .toList()
            ..sort(
              (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
            );
      controller.add(buildList());
      final sub = _changeController.stream.listen((_) {
        controller.add(buildList());
      });
      controller.onCancel = sub.cancel;
    });
  }

  @override
  Stream<List<StudentCoordinatorAppointment>> watchGroupCoordinatorAppointments(
    UserProfile coordinator,
  ) {
    final advisorUid = coordinator.assignedStaffAdvisorUid ?? '';
    return Stream<List<StudentCoordinatorAppointment>>.multi((controller) {
      List<StudentCoordinatorAppointment> buildList() =>
          appointmentsByStudentUid.values
              .where((a) => a.assignedStaffAdvisorUid == advisorUid)
              .toList();
      controller.add(buildList());
      final sub = _changeController.stream.listen((_) {
        controller.add(buildList());
      });
      controller.onCancel = sub.cancel;
    });
  }

  @override
  Stream<StudentProfile> watchGroupStudentProfile(UserProfile student) {
    return Stream.value(StudentProfile.fromUserProfile(student));
  }

  @override
  Future<AuthActionResult> appointStudentCoordinators({
    required UserProfile advisor,
    required List<UserProfile> students,
  }) async {
    if (advisor.accountStatus != AccountStatus.approved ||
        advisor.role != UserRole.staffAdvisor) {
      return const AuthActionResult(
        success: false,
        message:
            'Only approved Staff Advisors can appoint Student Coordinators.',
      );
    }
    final unique = <String, UserProfile>{for (final s in students) s.uid: s}
        .values
        .toList();
    if (unique.isEmpty) {
      return const AuthActionResult(
        success: false,
        message: 'Please select one or two approved students to appoint.',
      );
    }
    final existingActive = _appointmentsFor(advisor)
        .where((a) => a.status.isSlotActive)
        .map((a) => a.studentUid)
        .toSet();
    for (final s in unique) {
      final latest = usersByUid[s.uid];
      if (latest == null ||
          latest.accountStatus != AccountStatus.approved ||
          latest.role != UserRole.student) {
        return AuthActionResult(
          success: false,
          message: '${s.name} is not an approved student.',
        );
      }
      if (latest.assignedStaffAdvisorUid != advisor.uid) {
        return AuthActionResult(
          success: false,
          message:
              'You can only appoint approved students assigned to you (${latest.name} is assigned elsewhere).',
        );
      }
    }
    final merged = {...existingActive, ...unique.map((s) => s.uid)};
    if (merged.length > AppConstants.maxActiveCoordinatorsPerClass) {
      return AuthActionResult(
        success: false,
        message:
            'Maximum of ${AppConstants.maxActiveCoordinatorsPerClass} active Student Coordinator appointments reached.',
      );
    }
    final now = DateTime.now().toUtc();
    final assignedClass = advisor.assignedClass ?? 'Assigned Class';
    for (final s in unique) {
      final latest = usersByUid[s.uid]!;
      appointmentsByStudentUid[latest.uid] = StudentCoordinatorAppointment(
        studentUid: latest.uid,
        studentName: latest.name,
        studentEmail: latest.email,
        assignedStaffAdvisorUid: advisor.uid,
        department: latest.department ?? advisor.department ?? '',
        assignedClass: assignedClass,
        batch: latest.batch,
        currentSemester: latest.currentSemester,
        status: CoordinatorAppointmentStatus.appointed,
        appointedByUid: advisor.uid,
        appointedAt: now,
        updatedAt: now,
      );
      usersByUid[latest.uid] = latest.copyWith(
        coordinatorAppointmentStatus:
            CoordinatorAppointmentStatus.appointed.firestoreValue,
        coordinatorAppointedByUid: advisor.uid,
        coordinatorAppointedAt: now,
        coordinatorAssignedClass: assignedClass,
        roles: [UserRole.student.firestoreValue],
        additionalRoles: const [],
      );
      usersByEmail[latest.email] = usersByUid[latest.uid]!;
    }
    _emitChange();
    return AuthActionResult(
      success: true,
      message:
          '${unique.map((s) => s.name).join(' and ')} appointed as Student Coordinator.',
    );
  }

  @override
  Future<AuthActionResult> revokeStudentCoordinatorAppointment({
    required UserProfile advisor,
    required String studentUid,
    String? reason,
  }) async {
    final appt = appointmentsByStudentUid[studentUid];
    if (appt == null) {
      return const AuthActionResult(
        success: false,
        message: 'Appointment record not found.',
      );
    }
    if (advisor.role != UserRole.staffAdvisor ||
        advisor.accountStatus != AccountStatus.approved ||
        appt.assignedStaffAdvisorUid != advisor.uid) {
      return const AuthActionResult(
        success: false,
        message: 'Only the assigned Staff Advisor can revoke this appointment.',
      );
    }
    final now = DateTime.now().toUtc();
    appointmentsByStudentUid[studentUid] = appt.copyWith(
      status: CoordinatorAppointmentStatus.revoked,
      revokedAt: now,
      revokedByUid: advisor.uid,
      revocationReason: reason,
      updatedAt: now,
    );
    final student = usersByUid[studentUid];
    if (student != null) {
      final updated = student.copyWith(
        coordinatorAppointmentStatus:
            CoordinatorAppointmentStatus.revoked.firestoreValue,
        coordinatorRevokedAt: now,
        roles: [UserRole.student.firestoreValue],
        additionalRoles: const [],
      );
      usersByUid[studentUid] = updated;
      usersByEmail[updated.email] = updated;
      if (activeUser?.uid == studentUid) {
        activeUser = updated;
      }
    }
    _emitChange();
    return AuthActionResult(
      success: true,
      message:
          '${appt.studentName}\'s Student Coordinator appointment has been revoked.',
    );
  }

  @override
  Future<StudentCoordinatorAppointment?> fetchMyCoordinatorAppointment(
    String studentUid,
  ) async => appointmentsByStudentUid[studentUid];

  @override
  Future<AuthActionResult> activateStudentCoordinatorRole({
    required UserProfile student,
  }) async {
    final latest = usersByUid[student.uid];
    if (latest == null || latest.accountStatus != AccountStatus.approved) {
      return const AuthActionResult(
        success: false,
        message: 'Your student account must be approved before activating the Student Coordinator role.',
      );
    }
    final appt = appointmentsByStudentUid[student.uid];
    if (appt == null) {
      return const AuthActionResult(
        success: false,
        message: 'Staff Advisor appointment is required before activating the Student Coordinator role.',
      );
    }
    if (appt.status == CoordinatorAppointmentStatus.revoked) {
      return const AuthActionResult(
        success: false,
        message: 'Your Student Coordinator appointment has been revoked.',
      );
    }
    if (appt.assignedStaffAdvisorUid != latest.assignedStaffAdvisorUid) {
      return const AuthActionResult(
        success: false,
        message: 'Appointment does not match your assigned Staff Advisor.',
      );
    }
    final now = DateTime.now().toUtc();
    appointmentsByStudentUid[student.uid] = appt.copyWith(
      status: CoordinatorAppointmentStatus.activated,
      activatedAt: now,
      updatedAt: now,
    );
    final updated = latest.copyWith(
      roles: [
        UserRole.student.firestoreValue,
        UserRole.studentCoordinator.firestoreValue,
      ],
      additionalRoles: [UserRole.studentCoordinator.firestoreValue],
      coordinatorAppointmentStatus:
          CoordinatorAppointmentStatus.activated.firestoreValue,
      coordinatorActivatedAt: now,
      coordinatorAssignedClass: appt.assignedClass,
    );
    usersByUid[student.uid] = updated;
    usersByEmail[updated.email] = updated;
    activeUser = updated;
    _emitChange();
    return AuthActionResult(
      success: true,
      profile: updated,
      message: 'Student Coordinator role activated successfully.',
    );
  }

  @override
  Future<GroupMonitoringSummary?> fetchGroupMonitoringSummary(
    UserProfile user,
  ) async {
    final advisorUid = user.role == UserRole.staffAdvisor
        ? user.uid
        : user.assignedStaffAdvisorUid;
    final assignedClass = user.role == UserRole.staffAdvisor
        ? user.assignedClass
        : user.coordinatorAssignedClass;
    if (advisorUid == null || assignedClass == null) return null;
    final key = StudentCoordinatorAppointment.buildClassKey(
      advisorUid,
      assignedClass,
    );
    return groupSummariesByClassKey[key];
  }

  @override
  Future<void> syncGroupMonitoringSummary({
    required UserProfile advisor,
    required List<UserProfile> approvedStudents,
    required List<StudentCoordinatorAppointment> appointments,
  }) async {
    final assignedClass = (advisor.assignedClass ?? '').trim();
    if (assignedClass.isEmpty) return;
    final key = StudentCoordinatorAppointment.buildClassKey(
      advisor.uid,
      assignedClass,
    );
    final cgpas = approvedStudents
        .map((s) => s.cgpa)
        .whereType<double>()
        .toList();
    groupSummariesByClassKey[key] = GroupMonitoringSummary(
      assignedStaffAdvisorUid: advisor.uid,
      assignedClass: assignedClass,
      department: advisor.department ?? '',
      approvedStudentCount: approvedStudents.length,
      activeCoordinatorCount: appointments
          .where((a) => a.status == CoordinatorAppointmentStatus.activated)
          .length,
      averageCgpa: cgpas.isEmpty
          ? null
          : cgpas.reduce((a, b) => a + b) / cgpas.length,
      commonWeakAreas: const ['DSA', 'System Design'],
      skillDistribution: const {'Flutter': 1},
    );
  }

  @override
  Future<UserRole?> getSavedActiveRole(String uid) async =>
      savedActiveRoleByUid[uid];

  @override
  Future<void> saveActiveRole(String uid, UserRole? role) async {
    savedActiveRoleByUid[uid] = role;
  }

  @override
  Future<void> signOut() async {
    activeUser = null;
  }
}

void main() {
  Widget buildTestApp(FakeAuthRepository repo) {
    final controller = AuthController(repository: repo);
    return IntelliCareerApp(authController: controller, useGoogleFonts: false);
  }

  const approvedAdvisor = UserProfile(
    uid: 'advisor-uid-42',
    name: 'Dr. Meera Menon',
    email: 'meera@college.edu',
    role: UserRole.staffAdvisor,
    accountStatus: AccountStatus.approved,
    department: 'Robotics & Artificial Intelligence',
    assignedClass: 'RAI – Semester 6',
  );

  const placementCoordinator = UserProfile(
    uid: 'placement-uid-1',
    name: 'Prof. Arjun Rao',
    email: 'arjun.placement@college.edu',
    role: UserRole.placementCoordinator,
    accountStatus: AccountStatus.approved,
    department: 'Computer Science',
  );

  const approvedAdmin = UserProfile(
    uid: 'admin-uid-1',
    name: 'System Admin',
    email: 'admin@college.edu',
    role: UserRole.administrator,
    accountStatus: AccountStatus.approved,
  );

  testWidgets('Administrator approval sections fit mobile and tablet widths', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    for (final width in [390.0, 800.0]) {
      tester.view.physicalSize = Size(width, 900);
      final repo = FakeAuthRepository(initialUsers: const [approvedAdmin]);
      await tester.pumpWidget(buildTestApp(repo));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        approvedAdmin.email,
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Pass@1234',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.text('Pending Admin Approval'), findsOneWidget);
      expect(
        find.text('Pending Placement Coordinator Approval'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  });

  testWidgets(
    'Placement Coordinator sidebar is filtered on mobile and tablet',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final width in [390.0, 800.0]) {
        tester.view.physicalSize = Size(width, 900);
        final repo = FakeAuthRepository(
          initialUsers: const [placementCoordinator],
        );
        await tester.pumpWidget(buildTestApp(repo));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('login_email_field')),
          placementCoordinator.email,
        );
        await tester.enterText(
          find.byKey(const Key('login_password_field')),
          'Pass@1234',
        );
        await tester.pump();
        await tester.tap(find.byKey(const Key('login_submit_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('portal_mobile_menu_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('placement_nav_companies')), findsNothing);
        expect(
          find.byKey(const Key('placement_nav_readiness')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('placement_nav_jobsAndDrives')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('placement_nav_placementQa')),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets(
    'Login screen shows official logo, updated subtitle, forgot password, and routes approved user',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = FakeAuthRepository(
        initialUsers: const [
          UserProfile(
            uid: 'stu-1',
            name: 'Ananya',
            email: 'student@gmail.com',
            role: UserRole.student,
            accountStatus: AccountStatus.approved,
            department: 'Robotics & Artificial Intelligence',
            assignedStaffAdvisorUid: 'advisor-uid-42',
          ),
        ],
      );

      await tester.pumpWidget(buildTestApp(repo));
      await tester.pumpAndSettle();

      expect(find.text('Welcome to IntelliCareer'), findsOneWidget);
      expect(find.text(AppConstants.projectSubtitle), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);

      await tester.tap(find.byKey(const Key('login_forgot_password_link')));
      await tester.pumpAndSettle();
      // Forgot Password uses role-header branding (no login tagline).
      expect(find.text(AppConstants.projectSubtitle), findsNothing);
      expect(find.byKey(const Key('role_branding_subtitle')), findsOneWidget);
      expect(find.text('Password Recovery'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('forgot_password_email_field')),
        'student@gmail.com',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('forgot_password_submit_button')));
      await tester.pumpAndSettle();
      expect(repo.lastPasswordResetEmail, equals('student@gmail.com'));
      await tester.tap(find.byKey(const Key('forgot_password_back_to_login')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        'student@gmail.com',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Pass@1234',
      );
      await tester.tap(find.byKey(const Key('login_remember_me_checkbox')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('dashboard_title_student')), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
    },
  );

  testWidgets(
    'Student registration creates pending account, blocks pre-approval login, and Staff Advisor approves Student',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = FakeAuthRepository(initialUsers: const [approvedAdvisor]);

      await tester.pumpWidget(buildTestApp(repo));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('login_create_account_link')),
      );
      await tester.tap(find.byKey(const Key('login_create_account_link')));
      await tester.pumpAndSettle();
      // Role selection uses role-header branding (no login tagline).
      expect(find.text(AppConstants.projectSubtitle), findsNothing);
      expect(find.text('Account Registration'), findsOneWidget);
      expect(find.text('Role-Based Approval Policy'), findsOneWidget);
      expect(
        find.textContaining('Student registrations require approval'),
        findsNothing,
      );

      await tester.ensureVisible(find.byKey(const Key('role_card_student')));
      await tester.tap(find.byKey(const Key('role_card_student')));
      await tester.pumpAndSettle();
      // Student registration displays logo + role-specific subtitle without login tagline.
      expect(find.text(AppConstants.projectSubtitle), findsNothing);
      expect(find.byKey(const Key('role_branding_subtitle')), findsOneWidget);
      expect(find.text('Student Registration'), findsWidgets);
      expect(find.text('Fields marked * are mandatory'), findsOneWidget);
      expect(find.text('Staff Advisor Approval Required'), findsOneWidget);
      expect(
        find.textContaining(
          'After registration, your student profile will remain pending',
        ),
        findsNothing,
      );

      await tester.enterText(
        find.byKey(const Key('student_full_name_field')),
        'Karthik S',
      );
      await tester.enterText(
        find.byKey(const Key('student_email_field')),
        'karthik@gmail.com',
      );
      await tester.enterText(
        find.byKey(const Key('registration_password_field')),
        'Pass@1234',
      );
      await tester.enterText(
        find.byKey(const Key('registration_confirm_password_field')),
        'Pass@1234',
      );

      await tester.tap(find.byKey(const Key('dob_picker_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('indian_phone_field')),
        '9876543210',
      );

      // Select Robotics & Artificial Intelligence department
      await tester.ensureVisible(
        find.byKey(const Key('student_department_dropdown')),
      );
      await tester.tap(find.byKey(const Key('student_department_dropdown')));
      await tester.pumpAndSettle();
      expect(find.text('Robotics & Artificial Intelligence'), findsWidgets);
      await tester.tap(find.text('Robotics & Artificial Intelligence').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('student_batch_dropdown')),
      );
      await tester.tap(find.byKey(const Key('student_batch_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2023–2027').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('student_semester_dropdown')),
      );
      await tester.tap(find.byKey(const Key('student_semester_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Semester 6').last);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('student_cgpa_field')),
        '8.9',
      );

      // Select approved Staff Advisor dynamically
      await tester.ensureVisible(
        find.byKey(const Key('student_staff_advisor_dropdown')),
      );
      await tester.tap(find.byKey(const Key('student_staff_advisor_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .text(
              'Dr. Meera Menon (Robotics & Artificial Intelligence • RAI – Semester 6)',
            )
            .last,
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('student_submit_button')),
      );
      await tester.tap(find.byKey(const Key('student_submit_button')));
      await tester.pumpAndSettle();

      // Verify pending status & UID stored
      final createdStudent = repo.usersByEmail['karthik@gmail.com']!;
      expect(createdStudent.accountStatus, equals(AccountStatus.pending));
      expect(createdStudent.assignedStaffAdvisorUid, equals('advisor-uid-42'));
      expect(
        find.text('Your registration is awaiting Staff Advisor approval.'),
        findsOneWidget,
      );

      // Return to login and verify pending student cannot sign in
      await tester.tap(
        find.byKey(const Key('registration_return_login_button')),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        'karthik@gmail.com',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Pass@1234',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();
      expect(
        find.text('Your registration is awaiting Staff Advisor approval.'),
        findsOneWidget,
      );

      // Staff Advisor signs in, sees pending student, and approves
      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        approvedAdvisor.email,
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Pass@1234',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('dashboard_title_staff_advisor')),
        findsOneWidget,
      );
      expect(
        find.byKey(Key('pending_request_card_${createdStudent.uid}')),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(Key('approve_request_${createdStudent.uid}')),
      );
      await tester.tap(
        find.byKey(Key('approve_request_${createdStudent.uid}')),
      );
      await tester.pumpAndSettle();

      expect(
        repo.usersByUid[createdStudent.uid]!.accountStatus,
        equals(AccountStatus.approved),
      );
      expect(
        repo.usersByUid[createdStudent.uid]!.approvedByUid,
        equals('advisor-uid-42'),
      );

      // Sign out Staff Advisor and verify approved Student can log in
      await tester.tap(find.byKey(const Key('dashboard_sign_out_button')));
      await tester.pumpAndSettle();
      if (find
          .byKey(const Key('confirm_sign_out_button'))
          .evaluate()
          .isNotEmpty) {
        await tester.tap(find.byKey(const Key('confirm_sign_out_button')));
      }
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        'karthik@gmail.com',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Pass@1234',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('dashboard_title_student')), findsOneWidget);
    },
  );

  testWidgets(
    'Staff Advisor views Approved Students, appoints 1 student, student activates role, multi-role login switches dashboards, and revocation blocks access',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1500);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      const student1 = UserProfile(
        uid: 'stu-app-1',
        name: 'Rahul Varma',
        email: 'rahul.stu@gmail.com',
        role: UserRole.student,
        accountStatus: AccountStatus.approved,
        department: 'Robotics & Artificial Intelligence',
        batch: '2022–2026',
        currentSemester: 6,
        cgpa: 8.6,
        assignedStaffAdvisorUid: 'advisor-uid-42',
      );
      const pendingStudent = UserProfile(
        uid: 'stu-pending-1',
        name: 'Pending Student',
        email: 'pending.stu@gmail.com',
        role: UserRole.student,
        accountStatus: AccountStatus.pending,
        department: 'Robotics & Artificial Intelligence',
        batch: '2022–2026',
        currentSemester: 6,
        cgpa: 7.9,
        assignedStaffAdvisorUid: 'advisor-uid-42',
      );
      const otherAdvisorStudent = UserProfile(
        uid: 'stu-other-1',
        name: 'Other Advisor Student',
        email: 'other.stu@gmail.com',
        role: UserRole.student,
        accountStatus: AccountStatus.approved,
        department: 'Computer Science',
        batch: '2022–2026',
        currentSemester: 4,
        cgpa: 9.0,
        assignedStaffAdvisorUid: 'other-advisor-uid',
      );
      const unappointedStudent = UserProfile(
        uid: 'stu-unappointed-1',
        name: 'Unappointed Student',
        email: 'unappointed@gmail.com',
        role: UserRole.student,
        accountStatus: AccountStatus.approved,
        department: 'Robotics & Artificial Intelligence',
        batch: '2022–2026',
        currentSemester: 6,
        cgpa: 8.1,
        assignedStaffAdvisorUid: 'advisor-uid-42',
      );
      const revokedCoordinatorStudent = UserProfile(
        uid: 'stu-revoked-1',
        name: 'Revoked Coordinator',
        email: 'revoked.coord@gmail.com',
        role: UserRole.student,
        accountStatus: AccountStatus.approved,
        department: 'Robotics & Artificial Intelligence',
        assignedStaffAdvisorUid: 'advisor-uid-42',
        coordinatorAppointmentStatus: 'revoked',
      );

      final repo = FakeAuthRepository(
        initialUsers: const [
          approvedAdvisor,
          student1,
          pendingStudent,
          otherAdvisorStudent,
          unappointedStudent,
          revokedCoordinatorStudent,
        ],
      );
      repo.appointmentsByStudentUid[revokedCoordinatorStudent.uid] =
          StudentCoordinatorAppointment(
            studentUid: revokedCoordinatorStudent.uid,
            studentName: revokedCoordinatorStudent.name,
            studentEmail: revokedCoordinatorStudent.email,
            assignedStaffAdvisorUid: approvedAdvisor.uid,
            department: revokedCoordinatorStudent.department!,
            assignedClass: approvedAdvisor.assignedClass!,
            status: CoordinatorAppointmentStatus.revoked,
            appointedByUid: approvedAdvisor.uid,
          );

      // TC8: Public self-registration as Student Coordinator is blocked.
      final selfRegResult = await repo.registerUser(
        const RegistrationRequest(
          role: UserRole.studentCoordinator,
          name: 'Fake Coord',
          email: 'fake.coord@gmail.com',
          password: 'Pass@1234',
          assignedStaffAdvisorUid: 'advisor-uid-42',
        ),
      );
      expect(selfRegResult.success, isFalse);

      // TC9: Staff Advisor cannot appoint student assigned to another Staff Advisor.
      final crossAdvisorResult = await repo.appointStudentCoordinators(
        advisor: approvedAdvisor,
        students: const [otherAdvisorStudent],
      );
      expect(crossAdvisorResult.success, isFalse);

      await tester.pumpWidget(buildTestApp(repo));
      await tester.pumpAndSettle();

      // Staff Advisor signs in and opens Approved Students section.
      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        approvedAdvisor.email,
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Pass@1234',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('approved_students_section_card')),
        findsNothing,
      );
      expect(find.text('Avg. Profile Readiness'), findsNothing);
      expect(
        find.byKey(const Key('advisor_nav_assignedStudents')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('advisor_nav_skillGapAnalysis')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('advisor_nav_studentVerification')),
        findsNothing,
      );
      expect(find.byKey(const Key('advisor_nav_communication')), findsNothing);
      expect(
        find.byKey(const Key('advisor_nav_studentProgress')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('advisor_nav_profile')), findsOneWidget);
      expect(find.byKey(const Key('advisor_nav_settings')), findsOneWidget);
      await tester.tap(find.byKey(const Key('portal_account_dropdown_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('account_menu_sign_out')), findsOneWidget);
      expect(find.byKey(const Key('account_menu_my_profile')), findsNothing);
      expect(find.byKey(const Key('account_menu_settings')), findsNothing);
      await tester.tapAt(const Offset(600, 500));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('advisor_nav_profile')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('portal_back_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('advisor_nav_settings')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('settings_section_appearance')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('advisor_nav_dashboard')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('advisor_nav_groupMonitoring')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('advisor_nav_groupMonitoring')));
      await tester.pumpAndSettle();
      expect(find.text('Total Approved Students: 3'), findsOneWidget);
      expect(find.text('Group Monitoring'), findsWidgets);
      await tester.tap(find.byKey(const Key('advisor_nav_dashboard')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Student Coordinators').first);
      await tester.tap(find.text('Student Coordinators').first);
      await tester.pumpAndSettle();
      expect(find.text('Student Coordinators (0)'), findsOneWidget);
      expect(find.text('No appointed Student Coordinators'), findsOneWidget);
      await tester.tap(find.byKey(const Key('portal_back_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Approved Students').first);
      await tester.tap(find.text('Approved Students').first);
      await tester.pumpAndSettle();
      expect(find.text('Assigned Students'), findsOneWidget);
      await tester.tap(find.byKey(const Key('approved_students_section_card')));
      await tester.pumpAndSettle();

      // Pending & other advisor students must NOT appear.
      expect(
        find.byKey(const Key('approved_student_card_stu-app-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('approved_student_card_stu-pending-1')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('approved_student_card_stu-other-1')),
        findsNothing,
      );

      // TC2: Appoint Rahul Varma with confirmation dialog.
      await tester.tap(find.byKey(const Key('select_student_stu-app-1')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('appoint_student_coordinator_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('confirm_appoint_coordinator_button')),
      );
      await tester.pumpAndSettle();

      expect(
        repo.appointmentsByStudentUid['stu-app-1']?.status,
        equals(CoordinatorAppointmentStatus.appointed),
      );
      // Role is NOT active yet until student activates it.
      expect(
        repo.usersByUid['stu-app-1']!.hasRole(UserRole.studentCoordinator),
        isFalse,
      );

      await tester.tap(find.byKey(const Key('portal_back_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Student Coordinators').first);
      await tester.tap(find.text('Student Coordinators').first);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('advisor_student_coordinator_stu-app-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('advisor_student_coordinator_stu-unappointed-1')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('advisor_student_coordinator_stu-revoked-1')),
        findsNothing,
      );
      expect(
        find.textContaining('Appointed (Awaiting Activation)'),
        findsOneWidget,
      );
      expect(find.text('Unappointed Student'), findsNothing);

      // Sign out Staff Advisor.
      await tester.tap(find.byKey(const Key('dashboard_sign_out_button')));
      await tester.pumpAndSettle();
      if (find
          .byKey(const Key('confirm_sign_out_button'))
          .evaluate()
          .isNotEmpty) {
        await tester.tap(find.byKey(const Key('confirm_sign_out_button')));
      }
      await tester.pumpAndSettle();

      // TC7: Unappointed student cannot activate Student Coordinator role.
      await tester.tap(find.byKey(const Key('login_create_account_link')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('role_card_student_coordinator')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('coordinator_verify_email_field')),
        unappointedStudent.email,
      );
      await tester.enterText(
        find.byKey(const Key('coordinator_verify_password_field')),
        'Pass@1234',
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const Key('coordinator_verify_account_button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('coordinator_appointment_required_banner')),
        findsOneWidget,
      );
      await tester.tap(find.text('Use Different Account'));
      await tester.pumpAndSettle();

      // TC3: Appointed student activates role on existing account (same UID).
      await tester.enterText(
        find.byKey(const Key('coordinator_verify_email_field')),
        student1.email,
      );
      await tester.enterText(
        find.byKey(const Key('coordinator_verify_password_field')),
        'Pass@1234',
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const Key('coordinator_verify_account_button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('coordinator_appointment_verified_banner')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('activate_coordinator_role_button')),
      );
      await tester.pumpAndSettle();

      final activated = repo.usersByUid['stu-app-1']!;
      expect(activated.uid, equals('stu-app-1'));
      expect(activated.role, equals(UserRole.student));
      expect(activated.roles, containsAll(['student', 'student_coordinator']));
      expect(activated.hasRole(UserRole.student), isTrue);
      expect(activated.hasRole(UserRole.studentCoordinator), isTrue);

      // Return to login and test TC4, TC5, TC6: Multi-role login screen.
      await tester.tap(
        find.byKey(const Key('registration_continue_dashboard_button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('session_role_selection_title')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('session_role_student')), findsOneWidget);
      expect(
        find.byKey(const Key('session_role_student_coordinator')),
        findsOneWidget,
      );
      expect(find.text('Continue as Student'), findsOneWidget);
      expect(find.text('Continue as Student Coordinator'), findsOneWidget);
      expect(find.textContaining('Open your Student dashboard'), findsNothing);
      expect(
        find.textContaining(
          'Open the Student Coordinator dashboard to monitor your assigned class group.',
        ),
        findsNothing,
      );
      expect(
        find.byKey(const Key('session_role_sign_out_button')),
        findsOneWidget,
      );

      // TC6: Continue as Student Coordinator opens dedicated Coordinator dashboard.
      await tester.tap(
        find.byKey(const Key('session_role_student_coordinator')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('dashboard_title_student_coordinator')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('coordinator_nav_profile')), findsOneWidget);
      expect(find.byKey(const Key('coordinator_nav_settings')), findsOneWidget);
      await tester.tap(find.byKey(const Key('portal_account_dropdown_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('account_menu_sign_out')), findsOneWidget);
      expect(find.byKey(const Key('account_menu_my_profile')), findsNothing);
      expect(find.byKey(const Key('account_menu_settings')), findsNothing);
      await tester.tapAt(const Offset(600, 500));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('coordinator_nav_profile')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('profile_switch_to_student_view')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('coordinator_nav_settings')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('settings_section_appearance')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('coordinator_nav_dashboard')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('coordinator_permission_boundary_banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('coordinator_approved_students_card')),
        findsOneWidget,
      );
      expect(find.text('Training & Development'), findsOneWidget);
      expect(find.text('Company Preparation'), findsOneWidget);
      expect(find.text('Quiz & Assessment'), findsOneWidget);
      expect(find.text('Mock Interview'), findsOneWidget);
      expect(
        find.byKey(const Key('coordinator_nav_trainingAndDevelopment')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('coordinator_nav_companyPrep')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('coordinator_nav_quizAndAssessment')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('coordinator_nav_mockInterview')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('coordinator_nav_placementQa')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('coordinator_nav_assignedStudents')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('coordinator_nav_groupMonitoring')),
        findsNothing,
      );
      expect(find.byKey(const Key('coordinator_nav_skillGaps')), findsNothing);
      expect(
        find.byKey(const Key('coordinator_nav_placementReadiness')),
        findsNothing,
      );
      await tester.tap(
        find.byKey(const Key('coordinator_nav_trainingAndDevelopment')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Aptitude & Reasoning'), findsWidgets);
      await tester.tap(find.byKey(const Key('coordinator_nav_companyPrep')));
      await tester.pumpAndSettle();
      expect(find.text('No TCS question bank published yet'), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('coordinator_nav_quizAndAssessment')),
      );
      await tester.pumpAndSettle();
      expect(find.text('AI Question Practice Setup'), findsOneWidget);
      await tester.tap(find.byKey(const Key('coordinator_nav_mockInterview')));
      await tester.pumpAndSettle();
      expect(find.text('Select Section'), findsOneWidget);
      await tester.tap(find.byKey(const Key('coordinator_nav_dashboard')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('dashboard_title_student_coordinator')),
        findsOneWidget,
      );
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('portal_mobile_menu_button')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('portal_mobile_menu_button')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('coordinator_nav_trainingAndDevelopment')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Aptitude & Reasoning'), findsWidgets);
      await tester.tap(find.byKey(const Key('portal_mobile_menu_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('coordinator_nav_dashboard')));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(1280, 1500);
      await tester.pumpAndSettle();
      // Click Approved Students card -> opens student list scoped to assigned group.
      await tester.ensureVisible(
        find.byKey(const Key('coordinator_approved_students_card')),
      );
      await tester.tap(
        find.byKey(const Key('coordinator_approved_students_card')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('coordinator_approved_students_list_title')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('coordinator_student_card_stu-app-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('coordinator_student_card_stu-pending-1')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('coordinator_student_card_stu-other-1')),
        findsNothing,
      );
      // Click individual student card -> opens detailed progress view.
      await tester.ensureVisible(
        find.byKey(const Key('coordinator_student_card_stu-app-1')),
      );
      await tester.tap(
        find.byKey(const Key('coordinator_student_card_stu-app-1')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('coordinator_student_detail_stu-app-1')),
        findsOneWidget,
      );
      expect(find.text('A. Academic Information'), findsOneWidget);
      expect(find.text('B. Learning and Development'), findsOneWidget);
      expect(find.text('C. Assessment Performance'), findsOneWidget);
      expect(find.text('D. Career Preparation'), findsOneWidget);
      expect(find.text('E. Overall Progress'), findsOneWidget);
      // The portal back button returns from detail to list and then to overview.
      await tester.tap(find.byKey(const Key('portal_back_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('coordinator_student_detail_stu-app-1')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('coordinator_approved_students_list_title')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('portal_back_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('coordinator_approved_students_card')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('portal_back_button')), findsNothing);
      expect(tester.takeException(), isNull);

      // Switch to Student View without re-entering password (TC5).
      await tester.tap(
        find.byKey(const Key('switch_to_student_dashboard_button')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('dashboard_title_student')), findsOneWidget);
      expect(find.text('Quick Actions'), findsNothing);
      expect(find.text('Training & Development'), findsOneWidget);
      expect(find.text('Company Preparation'), findsOneWidget);
      expect(find.text('Quiz & Assessment'), findsOneWidget);
      expect(find.text('Mock Interview'), findsOneWidget);
      expect(
        find.byKey(const Key('student_nav_trainingAndDevelopment')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('student_nav_companyPrep')), findsOneWidget);
      expect(
        find.byKey(const Key('student_nav_quizAndAssessment')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('student_nav_mockInterview')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('student_nav_trainingAndDevelopment')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Aptitude & Reasoning'), findsWidgets);
      await tester.tap(find.byKey(const Key('student_nav_dashboard')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('student_nav_companyPrep')));
      await tester.pumpAndSettle();
      expect(find.text('No TCS question bank published yet'), findsOneWidget);
      await tester.tap(find.byKey(const Key('student_nav_dashboard')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('student_nav_quizAndAssessment')));
      await tester.pumpAndSettle();
      expect(find.text('AI Question Practice Setup'), findsOneWidget);
      await tester.tap(find.byKey(const Key('student_nav_dashboard')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('student_nav_mockInterview')));
      await tester.pumpAndSettle();
      expect(find.text('Select Section'), findsOneWidget);
      await tester.tap(find.byKey(const Key('student_nav_dashboard')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('student_nav_profile')), findsOneWidget);
      expect(find.byKey(const Key('student_nav_settings')), findsOneWidget);

      await tester.tap(find.byKey(const Key('portal_account_dropdown_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('account_menu_sign_out')), findsOneWidget);
      expect(find.byKey(const Key('account_menu_my_profile')), findsNothing);
      expect(find.byKey(const Key('account_menu_settings')), findsNothing);
      await tester.tap(find.byKey(const Key('account_menu_sign_out')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('sign_out_confirmation_dialog')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('cancel_sign_out_button')));
      await tester.pumpAndSettle();

      // Sign out.
      await tester.tap(find.byKey(const Key('dashboard_sign_out_button')));
      await tester.pumpAndSettle();
      if (find
          .byKey(const Key('confirm_sign_out_button'))
          .evaluate()
          .isNotEmpty) {
        await tester.tap(find.byKey(const Key('confirm_sign_out_button')));
      }
      await tester.pumpAndSettle();

      // TC11: Revoke appointment and confirm Coordinator role is immediately blocked.
      final revokeResult = await repo.revokeStudentCoordinatorAppointment(
        advisor: approvedAdvisor,
        studentUid: 'stu-app-1',
        reason: 'Semester completed',
      );
      expect(revokeResult.success, isTrue);
      final revokedUser = repo.usersByUid['stu-app-1']!;
      expect(revokedUser.hasRole(UserRole.student), isTrue);
      expect(revokedUser.hasRole(UserRole.studentCoordinator), isFalse);

      // Logging in again skips role selection and opens Student dashboard directly.
      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        student1.email,
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Pass@1234',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('session_role_selection_title')),
        findsNothing,
      );
      expect(find.byKey(const Key('dashboard_title_student')), findsOneWidget);
    },
  );

  test(
    'Max 2 active Student Coordinator appointments enforced per class',
    () async {
      const s1 = UserProfile(
        uid: 's1',
        name: 'One',
        email: 'one@college.edu',
        role: UserRole.student,
        accountStatus: AccountStatus.approved,
        department: 'Robotics & Artificial Intelligence',
        assignedStaffAdvisorUid: 'advisor-uid-42',
      );
      const s2 = UserProfile(
        uid: 's2',
        name: 'Two',
        email: 'two@college.edu',
        role: UserRole.student,
        accountStatus: AccountStatus.approved,
        department: 'Robotics & Artificial Intelligence',
        assignedStaffAdvisorUid: 'advisor-uid-42',
      );
      const s3 = UserProfile(
        uid: 's3',
        name: 'Three',
        email: 'three@college.edu',
        role: UserRole.student,
        accountStatus: AccountStatus.approved,
        department: 'Robotics & Artificial Intelligence',
        assignedStaffAdvisorUid: 'advisor-uid-42',
      );
      final repo = FakeAuthRepository(
        initialUsers: const [approvedAdvisor, s1, s2, s3],
      );
      final firstTwo = await repo.appointStudentCoordinators(
        advisor: approvedAdvisor,
        students: const [s1, s2],
      );
      expect(firstTwo.success, isTrue);

      final third = await repo.appointStudentCoordinators(
        advisor: approvedAdvisor,
        students: const [s3],
      );
      expect(third.success, isFalse);
      expect(third.message, contains('Maximum of 2'));
    },
  );

  testWidgets(
    'Staff Advisor registers as pending and Placement Coordinator approves Staff Advisor',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1500);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = FakeAuthRepository(
        initialUsers: const [placementCoordinator],
      );
      await tester.pumpWidget(buildTestApp(repo));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('login_create_account_link')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('role_card_staff_advisor')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('advisor_full_name_field')),
        'Prof. Kavya Menon',
      );
      await tester.enterText(
        find.byKey(const Key('advisor_email_field')),
        'kavya@college.edu',
      );
      await tester.enterText(
        find.byKey(const Key('registration_password_field')),
        'Advisor@123',
      );
      await tester.enterText(
        find.byKey(const Key('registration_confirm_password_field')),
        'Advisor@123',
      );
      await tester.tap(find.byKey(const Key('dob_picker_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('indian_phone_field')),
        '9876543210',
      );

      await tester.ensureVisible(
        find.byKey(const Key('advisor_department_dropdown')),
      );
      await tester.tap(find.byKey(const Key('advisor_department_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Robotics & Artificial Intelligence').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('advisor_assigned_class_dropdown')),
      );
      await tester.tap(
        find.byKey(const Key('advisor_assigned_class_dropdown')),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('RAI – Semester 6'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('RAI – Semester 6').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('advisor_submit_button')),
      );
      await tester.tap(find.byKey(const Key('advisor_submit_button')));
      await tester.pumpAndSettle();

      final pendingAdvisor = repo.usersByEmail['kavya@college.edu']!;
      expect(pendingAdvisor.accountStatus, equals(AccountStatus.pending));
      expect(
        find.text('Awaiting Placement Coordinator approval.'),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const Key('registration_return_login_button')),
      );
      await tester.pumpAndSettle();

      // Placement Coordinator logs in and approves Staff Advisor
      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        placementCoordinator.email,
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Pass@1234',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('dashboard_title_placement_coordinator')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('placement_nav_profile')), findsOneWidget);
      expect(find.byKey(const Key('placement_nav_settings')), findsOneWidget);
      expect(find.byKey(const Key('placement_nav_companies')), findsNothing);
      expect(find.byKey(const Key('placement_nav_readiness')), findsOneWidget);
      expect(
        find.byKey(const Key('placement_nav_jobsAndDrives')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('placement_nav_placementQa')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('placement_nav_eligibility')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('placement_nav_emailAnalyzer')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('placement_nav_announcements')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('placement_nav_readiness')));
      await tester.pumpAndSettle();
      expect(
        find.text('Placement Readiness & Student Progress Monitoring'),
        findsOneWidget,
      );
      expect(find.text('Skill Gap Analysis'), findsNothing);
      expect(find.text('Department-wise Preparation Progress'), findsOneWidget);
      expect(find.text('Batch-wise Preparation Progress'), findsOneWidget);
      await tester.tap(find.byKey(const Key('placement_nav_jobsAndDrives')));
      await tester.pumpAndSettle();
      expect(find.text('Jobs & Recruitment Drives'), findsWidgets);
      await tester.tap(find.byKey(const Key('placement_nav_placementQa')));
      await tester.pumpAndSettle();
      expect(find.text('Placement Q&A'), findsWidgets);
      await tester.tap(find.byKey(const Key('placement_nav_overview')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('portal_account_dropdown_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('account_menu_sign_out')), findsOneWidget);
      expect(find.byKey(const Key('account_menu_my_profile')), findsNothing);
      expect(find.byKey(const Key('account_menu_settings')), findsNothing);
      await tester.tapAt(const Offset(600, 500));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('placement_nav_profile')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('role_profile_name_field')), findsNothing);
      expect(find.byKey(const Key('portal_back_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('placement_nav_settings')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('settings_section_appearance')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('placement_nav_overview')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(Key('pending_request_card_${pendingAdvisor.uid}')),
        findsOneWidget,
      );
      await tester.ensureVisible(
        find.byKey(Key('approve_request_${pendingAdvisor.uid}')),
      );
      await tester.tap(
        find.byKey(Key('approve_request_${pendingAdvisor.uid}')),
      );
      await tester.pumpAndSettle();

      expect(
        repo.usersByUid[pendingAdvisor.uid]!.accountStatus,
        equals(AccountStatus.approved),
      );

      // Approved Staff Advisor can now log in
      await tester.tap(find.byKey(const Key('dashboard_sign_out_button')));
      await tester.pumpAndSettle();
      if (find
          .byKey(const Key('confirm_sign_out_button'))
          .evaluate()
          .isNotEmpty) {
        await tester.tap(find.byKey(const Key('confirm_sign_out_button')));
      }
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        'kavya@college.edu',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Advisor@123',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('dashboard_title_staff_advisor')),
        findsOneWidget,
      );
    },
  );

  test('Unauthorized approval attempts are rejected by role permissions', () {
    const pendingStudent = UserProfile(
      uid: 'stu-p1',
      name: 'Pending Student',
      email: 'pstu@college.edu',
      role: UserRole.student,
      accountStatus: AccountStatus.pending,
      assignedStaffAdvisorUid: 'advisor-uid-42',
    );
    const otherAdvisor = UserProfile(
      uid: 'advisor-uid-99',
      name: 'Other Advisor',
      email: 'other@college.edu',
      role: UserRole.staffAdvisor,
      accountStatus: AccountStatus.approved,
    );
    const pendingAdvisor = UserProfile(
      uid: 'advisor-p1',
      name: 'Pending Advisor',
      email: 'padv@college.edu',
      role: UserRole.staffAdvisor,
      accountStatus: AccountStatus.pending,
    );

    // Administrator cannot approve Students or Staff Advisors
    expect(
      FirebaseAuthRepository.validateApprovalPermission(
        approver: approvedAdmin,
        targetUser: pendingStudent,
      ),
      isNotNull,
    );
    expect(
      FirebaseAuthRepository.validateApprovalPermission(
        approver: approvedAdmin,
        targetUser: pendingAdvisor,
      ),
      isNotNull,
    );
    // Unassigned Staff Advisor cannot approve another advisor's student
    expect(
      FirebaseAuthRepository.validateApprovalPermission(
        approver: otherAdvisor,
        targetUser: pendingStudent,
      ),
      isNotNull,
    );
    // Self-approval blocked
    expect(
      FirebaseAuthRepository.validateApprovalPermission(
        approver: pendingStudent.copyWith(
          accountStatus: AccountStatus.approved,
        ),
        targetUser: pendingStudent,
      ),
      isNotNull,
    );
    // Assigned Staff Advisor CAN approve Student
    expect(
      FirebaseAuthRepository.validateApprovalPermission(
        approver: approvedAdvisor,
        targetUser: pendingStudent,
      ),
      isNull,
    );
    // Placement Coordinator CAN approve Staff Advisor
    expect(
      FirebaseAuthRepository.validateApprovalPermission(
        approver: placementCoordinator,
        targetUser: pendingAdvisor,
      ),
      isNull,
    );
    // Administrator approval rules
    const pendingAdmin = UserProfile(
      uid: 'admin-p1',
      name: 'Pending Admin',
      email: 'padmin@college.edu',
      role: UserRole.administrator,
      accountStatus: AccountStatus.pending,
    );
    // Non-admin cannot approve pending admin
    expect(
      FirebaseAuthRepository.validateApprovalPermission(
        approver: placementCoordinator,
        targetUser: pendingAdmin,
      ),
      isNotNull,
    );
    expect(
      FirebaseAuthRepository.validateApprovalPermission(
        approver: approvedAdvisor,
        targetUser: pendingAdmin,
      ),
      isNotNull,
    );
    // Pending admin cannot approve another pending admin
    expect(
      FirebaseAuthRepository.validateApprovalPermission(
        approver: pendingAdmin,
        targetUser: pendingAdmin.copyWith(),
      ),
      isNotNull,
    );
    // Admin cannot self-approve
    expect(
      FirebaseAuthRepository.validateApprovalPermission(
        approver: pendingAdmin.copyWith(accountStatus: AccountStatus.approved),
        targetUser: pendingAdmin,
      ),
      isNotNull,
    );
    // Existing approved admin cannot be altered via approval workflow
    expect(
      FirebaseAuthRepository.validateApprovalPermission(
        approver: approvedAdmin,
        targetUser: approvedAdmin,
      ),
      isNotNull,
    );
    // Approved admin CAN approve pending admin
    expect(
      FirebaseAuthRepository.validateApprovalPermission(
        approver: approvedAdmin,
        targetUser: pendingAdmin,
      ),
      isNull,
    );
  });

  testWidgets(
    'Placement Coordinator contains Robotics & AI and Administrator public registration requires approval on mobile',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = FakeAuthRepository();
      await tester.pumpWidget(buildTestApp(repo));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('login_create_account_link')),
      );
      await tester.tap(find.byKey(const Key('login_create_account_link')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('role_card_administrator')),
      );
      await tester.tap(find.byKey(const Key('role_card_administrator')));
      await tester.pumpAndSettle();
      expect(find.text('Administrator Approval Required'), findsOneWidget);
      expect(
        find.textContaining(
          'Submitted Administrator registrations remain pending',
        ),
        findsNothing,
      );
      expect(
        find.text('Public Administrator Registration Disabled'),
        findsNothing,
      );
      expect(find.byKey(const Key('admin_name_field')), findsOneWidget);
      expect(find.byKey(const Key('admin_email_field')), findsOneWidget);
      expect(
        find.byKey(const Key('registration_password_field')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('registration_confirm_password_field')),
        findsOneWidget,
      );
      expect(
        find.textContaining('Full Name', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('Email Address', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('Password', findRichText: true), findsWidgets);
      expect(
        find.textContaining('Confirm Password', findRichText: true),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(const Key('registration_change_role_button')),
      );
      await tester.tap(
        find.byKey(const Key('registration_change_role_button')),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('role_card_placement_coordinator')),
      );
      await tester.tap(
        find.byKey(const Key('role_card_placement_coordinator')),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('placement_department_dropdown')),
      );
      await tester.tap(find.byKey(const Key('placement_department_dropdown')));
      await tester.pumpAndSettle();
      expect(find.text('Robotics & Artificial Intelligence'), findsWidgets);
    },
  );

  testWidgets(
    'Administrator registration creates pending account, blocks pre-approval login, supports approve and reject',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final repo = FakeAuthRepository(initialUsers: const [approvedAdmin]);
      await tester.pumpWidget(buildTestApp(repo));
      await tester.pumpAndSettle();

      // Applicant 1 registers as Administrator (public)
      await tester.tap(find.byKey(const Key('login_create_account_link')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('role_card_administrator')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('admin_name_field')),
        'Alice Admin',
      );
      await tester.enterText(
        find.byKey(const Key('admin_email_field')),
        'alice.admin@college.edu',
      );
      await tester.enterText(
        find.byKey(const Key('registration_password_field')),
        'Admin@1234',
      );
      await tester.enterText(
        find.byKey(const Key('registration_confirm_password_field')),
        'Admin@1234',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('admin_submit_button')));
      await tester.pumpAndSettle();

      final alice = repo.usersByEmail['alice.admin@college.edu']!;
      expect(alice.role, equals(UserRole.administrator));
      expect(alice.accountStatus, equals(AccountStatus.pending));
      expect(repo.activeUser, isNull);
      expect(
        find.text('Your Administrator registration is awaiting approval.'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('registration_return_login_button')),
        findsOneWidget,
      );

      // Return to login and confirm pending admin cannot sign in
      await tester.tap(
        find.byKey(const Key('registration_return_login_button')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        'alice.admin@college.edu',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Admin@1234',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();
      expect(
        find.text('Your Administrator registration is awaiting approval.'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('dashboard_title_administrator')),
        findsNothing,
      );

      // Duplicate registration attempt with same email is rejected
      final dup = await repo.registerUser(
        const RegistrationRequest(
          role: UserRole.administrator,
          name: 'Alice Duplicate',
          email: 'alice.admin@college.edu',
          password: 'Admin@1234',
        ),
      );
      expect(dup.success, isFalse);

      // Seed second pending admin for rejection test
      final bobRes = await repo.registerUser(
        const RegistrationRequest(
          role: UserRole.administrator,
          name: 'Bob Admin',
          email: 'bob.admin@college.edu',
          password: 'Admin@1234',
        ),
      );
      expect(bobRes.success, isTrue);
      final bob = bobRes.profile!;
      expect(bob.accountStatus, equals(AccountStatus.pending));

      final pendingPlacementRes = await repo.registerUser(
        const RegistrationRequest(
          role: UserRole.placementCoordinator,
          name: 'Pending Placement Coordinator',
          email: 'pending.placement@college.edu',
          password: 'Placement@1234',
        ),
      );
      expect(pendingPlacementRes.success, isTrue);
      final pendingPlacementCoordinator = pendingPlacementRes.profile!;
      expect(
        pendingPlacementCoordinator.accountStatus,
        equals(AccountStatus.pending),
      );

      // Existing approved Administrator logs in and reviews pending requests
      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        approvedAdmin.email,
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Pass@1234',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('dashboard_title_administrator')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('administrator_nav_profile')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('administrator_nav_settings')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('portal_account_dropdown_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('account_menu_sign_out')), findsOneWidget);
      expect(find.byKey(const Key('account_menu_my_profile')), findsNothing);
      expect(find.byKey(const Key('account_menu_settings')), findsNothing);
      await tester.tapAt(const Offset(600, 500));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('administrator_nav_profile')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('portal_back_button')), findsOneWidget);
      expect(find.text('System Admin'), findsWidgets);
      expect(find.text('admin@college.edu'), findsWidgets);
      expect(find.text('Administrator'), findsWidgets);
      expect(find.text('Approved'), findsWidgets);
      expect(find.text(approvedAdmin.uid), findsNothing);
      expect(find.byKey(const Key('role_profile_edit_button')), findsNothing);
      await tester.tap(find.byKey(const Key('administrator_nav_settings')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('settings_section_appearance')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('settings_section_notifications')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('settings_section_about')), findsOneWidget);
      expect(find.byKey(const Key('settings_section_session')), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const Key('settings_send_password_reset_button')),
      );
      await tester.tap(
        find.byKey(const Key('settings_send_password_reset_button')),
      );
      await tester.pumpAndSettle();
      expect(repo.lastPasswordResetEmail, approvedAdmin.email);
      expect(
        find.byKey(const Key('settings_password_reset_status')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('portal_back_button')));
      await tester.pumpAndSettle();
      expect(find.text('Pending Admin Approval'), findsOneWidget);
      expect(
        find.text('Pending Placement Coordinator Approval'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('pending_admin_approval_section')),
          matching: find.byKey(
            Key('pending_request_card_${pendingPlacementCoordinator.uid}'),
          ),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(
            const Key('pending_placement_coordinator_approval_section'),
          ),
          matching: find.byKey(Key('pending_request_card_${alice.uid}')),
        ),
        findsNothing,
      );
      expect(find.text('Alice Admin'), findsOneWidget);
      expect(find.text('alice.admin@college.edu'), findsOneWidget);
      expect(find.text('Bob Admin'), findsOneWidget);
      expect(find.text('bob.admin@college.edu'), findsOneWidget);
      expect(find.text('Pending Placement Coordinator'), findsOneWidget);

      // Approve Alice
      await tester.ensureVisible(
        find.byKey(Key('approve_request_${alice.uid}')),
      );
      await tester.tap(find.byKey(Key('approve_request_${alice.uid}')));
      await tester.pumpAndSettle();
      expect(
        repo.usersByUid[alice.uid]!.accountStatus,
        equals(AccountStatus.approved),
      );
      expect(
        repo.usersByUid[alice.uid]!.approvedByUid,
        equals(approvedAdmin.uid),
      );

      // Reject Bob with reason
      await tester.ensureVisible(find.byKey(Key('reject_request_${bob.uid}')));
      await tester.tap(find.byKey(Key('reject_request_${bob.uid}')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('rejection_reason_input')),
        'Unverified applicant',
      );
      await tester.tap(find.byKey(const Key('confirm_reject_button')));
      await tester.pumpAndSettle();
      expect(
        repo.usersByUid[bob.uid]!.accountStatus,
        equals(AccountStatus.rejected),
      );
      expect(
        repo.usersByUid[bob.uid]!.rejectionReason,
        equals('Unverified applicant'),
      );

      await tester.ensureVisible(
        find.byKey(Key('approve_request_${pendingPlacementCoordinator.uid}')),
      );
      await tester.tap(
        find.byKey(Key('approve_request_${pendingPlacementCoordinator.uid}')),
      );
      await tester.pumpAndSettle();
      expect(
        repo.usersByUid[pendingPlacementCoordinator.uid]!.accountStatus,
        equals(AccountStatus.approved),
      );

      // Sign out existing admin
      await tester.tap(find.byKey(const Key('dashboard_sign_out_button')));
      await tester.pumpAndSettle();
      if (find
          .byKey(const Key('confirm_sign_out_button'))
          .evaluate()
          .isNotEmpty) {
        await tester.tap(find.byKey(const Key('confirm_sign_out_button')));
      }
      await tester.pumpAndSettle();

      // Rejected admin Bob cannot log in
      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        'bob.admin@college.edu',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Admin@1234',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Your registration has been rejected. Reason: Unverified applicant',
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('dashboard_title_administrator')),
        findsNothing,
      );

      // Newly approved admin Alice CAN log in and access Administrator Dashboard
      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        'alice.admin@college.edu',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Admin@1234',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('dashboard_title_administrator')),
        findsOneWidget,
      );
    },
  );

  testWidgets('Route guard blocks unauthorized role dashboard access', (
    tester,
  ) async {
    final repo = FakeAuthRepository(
      initialUsers: const [
        UserProfile(
          uid: 'stu-99',
          name: 'Stu',
          email: 'stu@gmail.com',
          role: UserRole.student,
          accountStatus: AccountStatus.approved,
        ),
      ],
    );
    final controller = AuthController(repository: repo);
    await controller.signIn(
      email: 'stu@gmail.com',
      password: 'Pass@1234',
      rememberMe: false,
    );

    await tester.pumpWidget(
      IntelliCareerApp(authController: controller, useGoogleFonts: false),
    );
    await tester.pumpAndSettle();

    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.pushNamed(AppRoutes.administratorDashboard);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('unauthorized_access_banner')), findsOneWidget);
  });

  testWidgets(
    'Staff Advisor Registration filters Assigned Class by department and clears on change',
    (tester) async {
      final repo = FakeAuthRepository();
      final controller = AuthController(repository: repo);

      await tester.pumpWidget(
        IntelliCareerApp(authController: controller, useGoogleFonts: false),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('login_create_account_link')),
      );
      await tester.tap(find.byKey(const Key('login_create_account_link')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('role_card_staff_advisor')),
      );
      await tester.tap(find.byKey(const Key('role_card_staff_advisor')));
      await tester.pumpAndSettle();

      // Select Information Technology
      await tester.ensureVisible(
        find.byKey(const Key('advisor_department_dropdown')),
      );
      await tester.tap(find.byKey(const Key('advisor_department_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Information Technology').last);
      await tester.pumpAndSettle();

      // Open Assigned Class dropdown: IT semesters present, CSE/ME absent
      await tester.ensureVisible(
        find.byKey(const Key('advisor_assigned_class_dropdown')),
      );
      await tester.tap(
        find.byKey(const Key('advisor_assigned_class_dropdown')),
      );
      await tester.pumpAndSettle();
      expect(find.text('IT – Semester 1'), findsWidgets);
      expect(find.text('IT – Semester 8'), findsWidgets);
      expect(find.text('CSE – Semester 1'), findsNothing);
      expect(find.text('ME – Semester 1'), findsNothing);

      await tester.tap(find.text('IT – Semester 3').last);
      await tester.pumpAndSettle();
      expect(find.text('IT – Semester 3'), findsOneWidget);

      // Change department to Mechanical -> clears IT – Semester 3 and shows ME 1..8
      await tester.ensureVisible(
        find.byKey(const Key('advisor_department_dropdown')),
      );
      await tester.tap(find.byKey(const Key('advisor_department_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mechanical').last);
      await tester.pumpAndSettle();

      expect(find.text('IT – Semester 3'), findsNothing);

      await tester.ensureVisible(
        find.byKey(const Key('advisor_assigned_class_dropdown')),
      );
      await tester.tap(
        find.byKey(const Key('advisor_assigned_class_dropdown')),
      );
      await tester.pumpAndSettle();
      expect(find.text('ME – Semester 1'), findsWidgets);
      expect(find.text('ME – Semester 8'), findsWidgets);
      expect(find.text('IT – Semester 1'), findsNothing);
    },
  );

  testWidgets(
    'Student and Student Coordinator forms show updated Staff Advisor heading, helper text, and empty state',
    (tester) async {
      final repo = FakeAuthRepository();
      final controller = AuthController(repository: repo);

      await tester.pumpWidget(
        IntelliCareerApp(authController: controller, useGoogleFonts: false),
      );
      await tester.pumpAndSettle();

      // Student Registration
      await tester.ensureVisible(
        find.byKey(const Key('login_create_account_link')),
      );
      await tester.tap(find.byKey(const Key('login_create_account_link')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('role_card_student')));
      await tester.tap(find.byKey(const Key('role_card_student')));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Select Your Staff Advisor', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.text(
          'Choose the Staff Advisor responsible for your academic class.',
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(
        find.byKey(const Key('student_department_dropdown')),
      );
      await tester.tap(find.byKey(const Key('student_department_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Computer Science').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('student_semester_dropdown')),
      );
      await tester.tap(find.byKey(const Key('student_semester_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Semester 2').last);
      await tester.pumpAndSettle();

      expect(
        find.text(
          'No approved Staff Advisors are available for your selected department and semester. Please contact your college administrator.',
        ),
        findsOneWidget,
      );

      // Go back and check Student Coordinator Activation policy banner (no duplicate self-registration).
      await tester.ensureVisible(
        find.byKey(const Key('registration_change_role_button')),
      );
      await tester.tap(
        find.byKey(const Key('registration_change_role_button')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('role_card_student_coordinator')),
      );
      await tester.tap(find.byKey(const Key('role_card_student_coordinator')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('coordinator_activation_policy_banner')),
        findsOneWidget,
      );
      expect(
        find.text('Existing Approved Student Account Required'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Student Coordinators cannot create a separate account',
        ),
        findsNothing,
      );
      expect(
        find.byKey(const Key('coordinator_verify_email_field')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('coordinator_verify_password_field')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const Key('registration_change_role_button')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('role_card_staff_advisor')),
      );
      await tester.tap(find.byKey(const Key('role_card_staff_advisor')));
      await tester.pumpAndSettle();
      expect(
        find.text('Placement Coordinator Approval Required'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Staff Advisor registrations remain pending'),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const Key('registration_change_role_button')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('role_card_placement_coordinator')),
      );
      await tester.tap(
        find.byKey(const Key('role_card_placement_coordinator')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Administrator Approval Required'), findsOneWidget);
      expect(
        find.textContaining('Placement Coordinator is a privileged role'),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const Key('registration_change_role_button')),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('role_card_administrator')),
      );
      await tester.tap(find.byKey(const Key('role_card_administrator')));
      await tester.pumpAndSettle();
      expect(find.text('Administrator Approval Required'), findsOneWidget);
    },
  );

  testWidgets(
    'Approved Student Coordinator can switch between Coordinator and Student views without re-login',
    (tester) async {
      final repo = FakeAuthRepository(
        initialUsers: const [
          UserProfile(
            uid: 'coord-dual-1',
            name: 'Dual Coord',
            email: 'dual@gmail.com',
            role: UserRole.studentCoordinator,
            accountStatus: AccountStatus.approved,
            additionalRoles: ['student'],
            department: 'Computer Science',
            currentSemester: 4,
            cgpa: 8.8,
          ),
        ],
      );
      final controller = AuthController(repository: repo);
      await controller.signIn(
        email: 'dual@gmail.com',
        password: 'Pass@1234',
        rememberMe: false,
      );

      await tester.pumpWidget(
        IntelliCareerApp(authController: controller, useGoogleFonts: false),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('dashboard_title_student_coordinator')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('switch_to_student_dashboard_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('dashboard_title_student')), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('switch_to_coordinator_dashboard_button')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('dashboard_title_student_coordinator')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Approved Students stays visible when appointments stream fails with permission-denied, handles empty and error states, and excludes non-student roles',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      // 1. Legacy/optional fields parse cleanly without crashing.
      final legacyProfile = UserProfile.fromMap(const {
        'uid': 'legacy-stu-1',
        'name': 'Legacy Student',
        'email': 'legacy@college.edu',
        'role': 'student',
        'approvalStatus': 'approved', // accountStatus missing
        'assignedStaffAdvisorUid': 'advisor-uid-42',
        'cgpa': '8.4', // string instead of num
        'currentSemester': '6', // string instead of int
        'skills': 'invalid-non-list',
      });
      expect(legacyProfile.accountStatus, equals(AccountStatus.approved));
      expect(legacyProfile.cgpa, equals(8.4));
      expect(legacyProfile.currentSemester, equals(6));
      expect(legacyProfile.skills, isEmpty);

      // 2. Empty state shows "No approved students found" (NOT error banner).
      final emptyRepo = FakeAuthRepository(
        initialUsers: const [approvedAdvisor],
      );
      await tester.pumpWidget(buildTestApp(emptyRepo));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        approvedAdvisor.email,
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Pass@1234',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Approved Students').first);
      await tester.tap(find.text('Approved Students').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('approved_students_section_card')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('no_approved_students_banner')),
        findsOneWidget,
      );
      expect(find.text('No approved students found'), findsOneWidget);
      expect(
        find.byKey(const Key('approved_students_error_banner')),
        findsNothing,
      );

      // Empty state verified cleanly.
    },
  );

  testWidgets(
    'Approved Students stays visible when appointments stream fails with permission-denied, excludes non-student roles, and displays genuine errors',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final legacyProfile = UserProfile.fromMap(const {
        'uid': 'legacy-stu-1',
        'name': 'Legacy Student',
        'email': 'legacy@college.edu',
        'role': 'student',
        'approvalStatus': 'approved',
        'assignedStaffAdvisorUid': 'advisor-uid-42',
        'cgpa': '8.4',
        'currentSemester': '6',
        'skills': 'invalid-non-list',
      });

      const coordPrimary = UserProfile(
        uid: 'coord-primary-1',
        name: 'Primary Coordinator',
        email: 'primary.coord@college.edu',
        role: UserRole.studentCoordinator,
        accountStatus: AccountStatus.approved,
        assignedStaffAdvisorUid: 'advisor-uid-42',
      );
      const rejectedStudent = UserProfile(
        uid: 'stu-rejected-1',
        name: 'Rejected Student',
        email: 'rejected@college.edu',
        role: UserRole.student,
        accountStatus: AccountStatus.rejected,
        assignedStaffAdvisorUid: 'advisor-uid-42',
      );
      final repo = FakeAuthRepository(
        initialUsers: [
          approvedAdvisor,
          legacyProfile,
          coordPrimary,
          rejectedStudent,
        ],
      )..simulateAppointmentsPermissionDenied = true;

      await tester.pumpWidget(buildTestApp(repo));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('login_email_field')),
        approvedAdvisor.email,
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Pass@1234',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('login_submit_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Student Coordinators').first);
      await tester.pumpAndSettle();
      expect(find.text('Unable to Load Student Coordinators'), findsOneWidget);
      await tester.tap(find.byKey(const Key('portal_back_button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Approved Students').first);
      await tester.tap(find.text('Approved Students').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('approved_students_section_card')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('approved_student_card_legacy-stu-1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('approved_student_card_coord-primary-1')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('approved_student_card_stu-rejected-1')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('coordinator_appointments_warning_banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('approved_students_error_banner')),
        findsNothing,
      );

      // 4. Genuine students stream failure displays the actual error message.
      repo.simulateApprovedStudentsError = 'Missing Firestore composite index.';
      await tester.tap(
        find.byKey(const Key('refresh_approved_students_button')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('approved_students_error_banner')),
        findsOneWidget,
      );
      expect(find.text('Missing Firestore composite index.'), findsOneWidget);
    },
  );

  testWidgets(
    'StudentProfilePage Edit Profile populates fields, supports editing skills/interests/career prefs, Cancel discards, Save persists, and errors preserve input',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      const user = UserProfile(
        uid: 'stu-edit-1',
        name: 'Asha Nair',
        email: 'asha@college.edu',
        role: UserRole.student,
        accountStatus: AccountStatus.approved,
        department: 'Computer Science',
        batch: '2022–2026',
        currentSemester: 6,
        cgpa: 8.5,
        phoneNumber: '+919876543210',
        dateOfBirth: '2004-05-12',
        assignedStaffAdvisorUid: 'advisor-uid-42',
      );
      var savedProfile = StudentProfile.fromUserProfile(user);
      var shouldFailSave = false;

      Widget buildProfileWidget() => MaterialApp(
        theme: AppTheme.buildTheme(useGoogleFonts: false),
        home: Scaffold(
          body: StudentProfilePage(
            user: user,
            profile: savedProfile,
            staffAdvisorName: 'Dr. Meera Menon',
            onSave: (updated) async {
              if (shouldFailSave) {
                throw Exception('Network timeout saving profile.');
              }
              savedProfile = updated;
            },
          ),
        ),
      );

      await tester.pumpWidget(buildProfileWidget());
      await tester.pumpAndSettle();

      final initialCompletion = savedProfile.completionPercentage;
      expect(find.text('Asha Nair'), findsWidgets);

      // Click Edit Profile (verifies zero infinite-width RenderBox errors).
      await tester.tap(find.byKey(const Key('edit_profile_button')));
      await tester.pumpAndSettle();

      // Existing values are pre-populated.
      final nameField = tester.widget<TextField>(
        find.byKey(const Key('profile_name_field')),
      );
      expect(nameField.controller?.text, equals('Asha Nair'));

      // Test Cancel discards unsaved edits.
      await tester.enterText(
        find.byKey(const Key('profile_name_field')),
        'Unsaved Name',
      );
      await tester.tap(find.byKey(const Key('cancel_edit_profile_button')));
      await tester.pumpAndSettle();
      expect(savedProfile.fullName, equals('Asha Nair'));

      // Re-enter edit mode and update fields, skill, interest, and career pref.
      await tester.tap(find.byKey(const Key('edit_profile_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('profile_name_field')),
        'Asha K Nair',
      );
      await tester.enterText(
        find.byKey(const Key('profile_cgpa_field')),
        '8.9',
      );
      await tester.ensureVisible(find.byKey(const Key('profile_skill_input')));
      await tester.enterText(
        find.byKey(const Key('profile_skill_input')),
        'Flutter',
      );
      await tester.tap(find.byKey(const Key('profile_add_skill_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('profile_interest_input')),
      );
      await tester.enterText(
        find.byKey(const Key('profile_interest_input')),
        'Artificial Intelligence',
      );
      await tester.tap(find.byKey(const Key('profile_add_interest_button')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const Key('profile_career_pref_input')),
      );
      await tester.enterText(
        find.byKey(const Key('profile_career_pref_input')),
        'ML Engineer',
      );
      await tester.tap(find.byKey(const Key('profile_add_career_pref_button')));
      await tester.pumpAndSettle();

      // First verify save failure surfaces actual error and keeps entered text.
      shouldFailSave = true;
      await tester.ensureVisible(find.byKey(const Key('save_profile_button')));
      await tester.tap(find.byKey(const Key('save_profile_button')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Network timeout saving profile.'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('profile_name_field')))
            .controller
            ?.text,
        equals('Asha K Nair'),
      );

      // Now save succeeds and updates profile + completion percentage.
      shouldFailSave = false;
      await tester.tap(find.byKey(const Key('save_profile_button')));
      await tester.pumpAndSettle();

      expect(savedProfile.fullName, equals('Asha K Nair'));
      expect(savedProfile.cgpa, equals(8.9));
      expect(savedProfile.skills, contains('Flutter'));
      expect(savedProfile.interests, contains('Artificial Intelligence'));
      expect(savedProfile.careerPreferences, contains('ML Engineer'));
      expect(savedProfile.completionPercentage, greaterThan(initialCompletion));
      expect(find.text('Profile changes saved successfully.'), findsOneWidget);
    },
  );
}
