import 'package:flutter/foundation.dart';

import '../models/account_status.dart';
import '../models/coordinator_appointment.dart';
import '../models/student_profile.dart';
import '../models/user_profile.dart';
import '../models/user_role.dart';
import 'auth_service.dart';
import 'user_preferences_service.dart';

/// Centralized authentication state controller shared across screens and router guards.
class AuthController extends ChangeNotifier {
  AuthController({required this.repository});

  final AuthRepository repository;

  UserProfile? _currentUser;
  UserRole? _activeRole;
  bool _isInitializing = false;
  bool _isSubmitting = false;

  UserProfile? get currentUser => _currentUser;
  UserRole? get activeRole => _activeRole;
  bool get isAuthenticated =>
      _currentUser != null && _currentUser!.accountStatus.canAccessDashboard;
  bool get isInitializing => _isInitializing;
  bool get isSubmitting => _isSubmitting;
  bool get isFirebaseReady => repository.isFirebaseReady;

  Future<void> restoreSession() async {
    _isInitializing = true;
    notifyListeners();
    try {
      _currentUser = await repository.getCurrentUserProfile();
      if (_currentUser != null) {
        final saved = await repository.getSavedActiveRole(_currentUser!.uid);
        if (saved != null && _currentUser!.hasRole(saved)) {
          _activeRole = saved;
        } else if (_currentUser!.availableSessionRoles.length == 1) {
          _activeRole = _currentUser!.availableSessionRoles.first;
        } else {
          _activeRole = null;
        }
      } else {
        _activeRole = null;
      }
    } catch (_) {
      _currentUser = null;
      _activeRole = null;
    } finally {
      _isInitializing = false;
      notifyListeners();
    }
  }

  /// Refreshes the authenticated user's profile and appointment state from Firestore.
  Future<UserProfile?> refreshCurrentUserProfile() async {
    try {
      final latest = await repository.getCurrentUserProfile();
      _currentUser = latest;
      if (latest == null) {
        _activeRole = null;
      } else if (_activeRole != null && !latest.hasRole(_activeRole!)) {
        _activeRole = latest.availableSessionRoles.isNotEmpty
            ? latest.availableSessionRoles.first
            : null;
      }
      notifyListeners();
      return latest;
    } catch (_) {
      return _currentUser;
    }
  }

  /// Updates the cached authenticated profile immediately after a successful
  /// owner-permitted profile update so headers and menus reflect the new name.
  void updateLocalCurrentUser(UserProfile updated) {
    if (_currentUser?.uid == updated.uid) {
      _currentUser = updated;
      notifyListeners();
    }
  }

  /// Selects the active session role after verifying it is assigned and active on the user profile.
  bool selectActiveRole(UserRole role) {
    final user = _currentUser;
    if (user == null ||
        !user.accountStatus.canAccessDashboard ||
        !user.hasRole(role)) {
      return false;
    }
    _activeRole = role;
    repository.saveActiveRole(user.uid, role);
    notifyListeners();
    return true;
  }

  Future<bool> getRememberMePreference() =>
      repository.getRememberMePreference();

  Future<String?> getRememberedEmail() => repository.getRememberedEmail();

  Future<AuthActionResult> signIn({
    required String email,
    required String password,
    required bool rememberMe,
  }) async {
    if (_isSubmitting) {
      return const AuthActionResult(
        success: false,
        message: 'A request is already in progress.',
      );
    }
    _isSubmitting = true;
    notifyListeners();
    try {
      final result = await repository.signIn(
        email: email,
        password: password,
        rememberMe: rememberMe,
      );
      if (result.success && result.profile != null) {
        _currentUser = result.profile;
        final roles = result.profile!.availableSessionRoles;
        _activeRole = roles.length == 1 ? roles.first : null;
      } else {
        _currentUser = null;
        _activeRole = null;
      }
      return result;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  Future<AuthActionResult> register(RegistrationRequest request) async {
    if (_isSubmitting) {
      return const AuthActionResult(
        success: false,
        message: 'A submission is already in progress.',
      );
    }
    _isSubmitting = true;
    notifyListeners();
    try {
      final result = await repository.registerUser(
        request,
        actingAdmin: _currentUser,
      );
      if (result.success &&
          !result.isPendingApproval &&
          result.profile != null &&
          _currentUser == null &&
          result.profile!.accountStatus == AccountStatus.approved) {
        _currentUser = result.profile;
      }
      return result;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  Future<AuthActionResult> sendPasswordReset(String email) async {
    if (_isSubmitting) {
      return const AuthActionResult(
        success: false,
        message: 'Please wait for the current request to finish.',
      );
    }
    _isSubmitting = true;
    notifyListeners();
    try {
      return await repository.sendPasswordResetEmail(email);
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  Future<List<StaffAdvisorOption>> fetchApprovedStaffAdvisors({
    String? department,
    int? currentSemester,
  }) {
    return repository.fetchApprovedStaffAdvisors(
      department: department,
      currentSemester: currentSemester,
    );
  }

  Future<List<UserProfile>> fetchPendingApprovals({UserRole? targetRole}) {
    final user = _currentUser;
    if (user == null || !user.accountStatus.canAccessDashboard) {
      return Future.value(const []);
    }
    return repository.fetchPendingApprovalsForApprover(
      user,
      targetRole: targetRole,
    );
  }

  Future<AuthActionResult> reviewPendingRegistration({
    required UserProfile targetUser,
    required bool approve,
    String? rejectionReason,
  }) async {
    final approver = _currentUser;
    if (approver == null) {
      return const AuthActionResult(
        success: false,
        message: 'Authentication required to review registration requests.',
      );
    }
    return repository.reviewPendingRegistration(
      approver: approver,
      targetUser: targetUser,
      approve: approve,
      rejectionReason: rejectionReason,
    );
  }

  Stream<List<UserProfile>> watchApprovedStudents() {
    final user = _currentUser;
    if (user == null ||
        user.role != UserRole.staffAdvisor ||
        !user.accountStatus.canAccessDashboard) {
      return Stream.value(const []);
    }
    return repository.watchApprovedStudentsForAdvisor(user);
  }

  Stream<List<StudentCoordinatorAppointment>> watchCoordinatorAppointments() {
    final user = _currentUser;
    if (user == null ||
        user.role != UserRole.staffAdvisor ||
        !user.accountStatus.canAccessDashboard) {
      return Stream.value(const []);
    }
    return repository.watchAppointmentsForAdvisor(user);
  }

  Future<AuthActionResult> appointStudentCoordinators(
    List<UserProfile> students,
  ) async {
    final advisor = _currentUser;
    if (advisor == null) {
      return const AuthActionResult(
        success: false,
        message: 'Authentication required to appoint Student Coordinators.',
      );
    }
    return repository.appointStudentCoordinators(
      advisor: advisor,
      students: students,
    );
  }

  Future<AuthActionResult> revokeStudentCoordinatorAppointment({
    required String studentUid,
    String? reason,
  }) async {
    final advisor = _currentUser;
    if (advisor == null) {
      return const AuthActionResult(
        success: false,
        message: 'Authentication required to revoke Student Coordinator appointments.',
      );
    }
    return repository.revokeStudentCoordinatorAppointment(
      advisor: advisor,
      studentUid: studentUid,
      reason: reason,
    );
  }

  Future<StudentCoordinatorAppointment?> fetchMyCoordinatorAppointment() {
    final user = _currentUser;
    if (user == null) return Future.value(null);
    return repository.fetchMyCoordinatorAppointment(user.uid);
  }

  Future<AuthActionResult> activateStudentCoordinatorRole() async {
    final user = _currentUser;
    if (user == null) {
      return const AuthActionResult(
        success: false,
        message:
            'Please sign in with your existing approved Student account first.',
      );
    }
    if (_isSubmitting) {
      return const AuthActionResult(
        success: false,
        message: 'A request is already in progress.',
      );
    }
    _isSubmitting = true;
    notifyListeners();
    try {
      final result = await repository.activateStudentCoordinatorRole(
        student: user,
      );
      if (result.success && result.profile != null) {
        _currentUser = result.profile;
      }
      return result;
    } finally {
      _isSubmitting = false;
      notifyListeners();
    }
  }

  Stream<List<UserProfile>> watchGroupApprovedStudents() {
    final user = _currentUser;
    if (user == null ||
        !user.hasRole(UserRole.studentCoordinator) ||
        user.isCoordinatorRevoked ||
        !user.accountStatus.canAccessDashboard) {
      return Stream.value(const []);
    }
    return repository.watchGroupApprovedStudents(user);
  }

  Stream<List<StudentCoordinatorAppointment>>
  watchGroupCoordinatorAppointments() {
    final user = _currentUser;
    if (user == null ||
        !user.hasRole(UserRole.studentCoordinator) ||
        user.isCoordinatorRevoked ||
        !user.accountStatus.canAccessDashboard) {
      return Stream.value(const []);
    }
    return repository.watchGroupCoordinatorAppointments(user);
  }

  Stream<StudentProfile> watchGroupStudentProfile(UserProfile student) {
    final user = _currentUser;
    if (user == null ||
        !user.hasRole(UserRole.studentCoordinator) ||
        user.isCoordinatorRevoked ||
        !user.accountStatus.canAccessDashboard ||
        student.assignedStaffAdvisorUid != user.assignedStaffAdvisorUid) {
      return Stream.value(StudentProfile.fromUserProfile(student));
    }
    return repository.watchGroupStudentProfile(student);
  }

  Future<GroupMonitoringSummary?> fetchGroupMonitoringSummary() {
    final user = _currentUser;
    if (user == null) return Future.value(null);
    return repository.fetchGroupMonitoringSummary(user);
  }

  Future<void> syncGroupMonitoringSummary({
    required List<UserProfile> approvedStudents,
    required List<StudentCoordinatorAppointment> appointments,
  }) {
    final advisor = _currentUser;
    if (advisor == null || advisor.role != UserRole.staffAdvisor) {
      return Future.value();
    }
    return repository.syncGroupMonitoringSummary(
      advisor: advisor,
      approvedStudents: approvedStudents,
      appointments: appointments,
    );
  }

  bool canAccessDashboard(UserRole requiredRole) {
    final user = _currentUser;
    if (user == null) return false;
    return user.accountStatus.canAccessDashboard && user.hasRole(requiredRole);
  }

  Future<void> signOut() async {
    UserPreferencesService.instance.clearSessionCache();
    final uid = _currentUser?.uid;
    await repository.signOut();
    if (uid != null) {
      await repository.saveActiveRole(uid, null);
    }
    _currentUser = null;
    _activeRole = null;
    notifyListeners();
  }
}
