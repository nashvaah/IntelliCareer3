import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/validators/form_validators.dart';
import '../../../models/account_status.dart';
import '../../../models/coordinator_appointment.dart';
import '../../../models/user_profile.dart';
import '../../../models/user_role.dart';
import '../../../routing/app_routes.dart';
import '../../../services/auth_controller.dart';
import '../../../services/auth_service.dart';
import '../../../widgets/app_text_field.dart';
import '../../../widgets/field_label.dart';
import '../../../widgets/primary_button.dart';
import '../../../widgets/status_banner.dart';

/// Student Coordinator Role Activation form.
///
/// Replaces standalone self-registration: only an existing, approved Student
/// who has been appointed by their assigned Staff Advisor may activate the
/// Student Coordinator role using their existing Firebase Auth account and UID.
/// Never creates a second Firebase Auth account or duplicate student profile.
class StudentCoordinatorRegistrationForm extends StatefulWidget {
  const StudentCoordinatorRegistrationForm({
    super.key,
    required this.authController,
    required this.onSuccess,
  });

  final AuthController authController;
  final ValueChanged<AuthActionResult> onSuccess;

  @override
  State<StudentCoordinatorRegistrationForm> createState() =>
      _StudentCoordinatorRegistrationFormState();
}

class _StudentCoordinatorRegistrationFormState
    extends State<StudentCoordinatorRegistrationForm> {
  final _verifyFormKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _isCheckingAppointment = false;
  bool _isActivating = false;
  String? _errorMessage;
  StudentCoordinatorAppointment? _appointment;

  @override
  void initState() {
    super.initState();
    if (widget.authController.currentUser != null) {
      _verifyAppointmentStatus();
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _verifyExistingAccountSignIn() async {
    setState(() => _errorMessage = null);
    if (!(_verifyFormKey.currentState?.validate() ?? false)) {
      return;
    }

    final result = await widget.authController.signIn(
      email: _emailController.text.trim(),
      password: _passwordController.text,
      rememberMe: false,
    );
    if (!mounted) return;
    if (!result.success || result.profile == null) {
      setState(() {
        _errorMessage = result.message;
        _appointment = null;
      });
      return;
    }
    await _verifyAppointmentStatus();
  }

  Future<void> _verifyAppointmentStatus() async {
    final user = widget.authController.currentUser;
    if (user == null) return;
    setState(() {
      _isCheckingAppointment = true;
      _errorMessage = null;
    });
    try {
      await widget.authController.refreshCurrentUserProfile();
      final appt = await widget.authController.fetchMyCoordinatorAppointment();
      if (!mounted) return;
      setState(() {
        _appointment = appt;
        _isCheckingAppointment = false;
      });
    } on AuthServiceException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _appointment = null;
        _isCheckingAppointment = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage =
            'Unable to verify your Student Coordinator appointment: $e';
        _appointment = null;
        _isCheckingAppointment = false;
      });
    }
  }

  Future<void> _activateRole() async {
    if (_isActivating || widget.authController.isSubmitting) return;
    setState(() {
      _isActivating = true;
      _errorMessage = null;
    });
    try {
      final result = await widget.authController
          .activateStudentCoordinatorRole();
      if (!mounted) return;
      if (result.success) {
        widget.onSuccess(result);
      } else {
        setState(() => _errorMessage = result.message);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Unable to activate Student Coordinator role: $e';
      });
    } finally {
      if (mounted) {
        setState(() => _isActivating = false);
      }
    }
  }

  Widget _buildSignInVerificationStep() {
    final isSubmitting = widget.authController.isSubmitting;
    return Form(
      key: _verifyFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const StatusBanner(
            key: Key('coordinator_activation_policy_banner'),
            tone: BannerTone.info,
            title: 'Existing Approved Student Account Required',
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 16),
            StatusBanner(
              key: const Key('coordinator_activation_error_banner'),
              tone: BannerTone.error,
              title: 'Verification Failed',
              message: _errorMessage!,
            ),
          ],
          const SizedBox(height: 18),
          AppTextField(
            key: const Key('coordinator_verify_email_field'),
            label: 'Existing Student Email',
            controller: _emailController,
            hintText: 'student@gmail.com',
            keyboardType: TextInputType.emailAddress,
            enabled: !isSubmitting,
            prefixIcon: const Icon(
              Icons.mail_outline_rounded,
              color: AppColors.greyBlue,
              size: 20,
            ),
            validator: FormValidators.validateLoginIdentifier,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          const FieldLabel(label: 'Existing Password', isRequired: true),
          TextFormField(
            key: const Key('coordinator_verify_password_field'),
            controller: _passwordController,
            enabled: !isSubmitting,
            obscureText: _obscurePassword,
            validator: FormValidators.validateLoginPassword,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Enter your existing student password',
              prefixIcon: const Icon(
                Icons.lock_outline_rounded,
                color: AppColors.greyBlue,
                size: 20,
              ),
              suffixIcon: IconButton(
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: AppColors.greyBlue,
                  size: 20,
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          PrimaryButton(
            key: const Key('coordinator_verify_account_button'),
            label: 'Verify Appointment',
            isLoading: isSubmitting,
            onPressed:
                FormValidators.validateLoginIdentifier(_emailController.text) ==
                        null &&
                    FormValidators.validateLoginPassword(
                          _passwordController.text,
                        ) ==
                        null
                ? _verifyExistingAccountSignIn
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildVerifiedStatusStep(UserProfile user) {
    final appt = _appointment;
    final isStudentRole = user.hasRole(UserRole.student);
    final isApproved = user.accountStatus == AccountStatus.approved;
    final hasValidAdvisorMatch =
        appt != null &&
        appt.assignedStaffAdvisorUid.isNotEmpty &&
        appt.assignedStaffAdvisorUid == user.assignedStaffAdvisorUid;
    final isRevoked =
        appt != null && appt.status == CoordinatorAppointmentStatus.revoked;
    final isAlreadyActivated =
        appt != null && appt.status == CoordinatorAppointmentStatus.activated;
    final canActivate =
        isStudentRole &&
        isApproved &&
        appt != null &&
        appt.status == CoordinatorAppointmentStatus.appointed &&
        hasValidAdvisorMatch;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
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
              const Text(
                'Verified Student Account',
                style: TextStyle(
                  color: AppColors.darkNavyBlue,
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                ),
              ),
              const SizedBox(height: 10),
              _InfoRow('Name', user.name),
              _InfoRow('Email', user.email),
              _InfoRow('Account Status', user.accountStatus.displayLabel),
              if (user.department != null)
                _InfoRow('Department', user.department!),
              if (user.batch != null) _InfoRow('Batch', user.batch!),
              if (user.currentSemester != null)
                _InfoRow('Semester', 'Semester ${user.currentSemester}'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (_errorMessage != null) ...[
          StatusBanner(
            key: const Key('coordinator_activation_error_banner'),
            tone: BannerTone.error,
            title: 'Activation Error',
            message: _errorMessage!,
          ),
          const SizedBox(height: 16),
        ],
        if (_isCheckingAppointment)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (!isApproved || !isStudentRole)
          const StatusBanner(
            key: Key('coordinator_not_eligible_banner'),
            tone: BannerTone.error,
            title: 'Not Eligible for Activation',
            message: 'Only approved Student accounts can activate the Student Coordinator role.',
          )
        else if (appt == null)
          const StatusBanner(
            key: Key('coordinator_appointment_required_banner'),
            tone: BannerTone.warning,
            title: 'Staff Advisor Appointment Required',
            message: 'You have not been appointed as a Student Coordinator yet. Please contact your assigned Staff Advisor. Only appointed approved students can activate this role.',
          )
        else if (isRevoked)
          StatusBanner(
            key: const Key('coordinator_appointment_revoked_banner'),
            tone: BannerTone.error,
            title: 'Appointment Revoked',
            message:
                appt.revocationReason != null &&
                    appt.revocationReason!.trim().isNotEmpty
                ? 'Your Student Coordinator appointment has been revoked (Reason: ${appt.revocationReason}). Activation and access are blocked, but your Student account remains active.'
                : 'Your Student Coordinator appointment has been revoked. Activation and access are blocked, but your Student account remains active.',
          )
        else if (!hasValidAdvisorMatch)
          const StatusBanner(
            key: Key('coordinator_advisor_mismatch_banner'),
            tone: BannerTone.error,
            title: 'Staff Advisor Mismatch',
            message: 'This appointment does not belong to your currently assigned Staff Advisor. Please contact your Staff Advisor to update your appointment.',
          )
        else if (isAlreadyActivated) ...[
          const StatusBanner(
            key: Key('coordinator_already_active_banner'),
            tone: BannerTone.success,
            title: 'Student Coordinator Role Already Active',
            message: 'Both Student and Student Coordinator roles are active on your existing account. You can open either dashboard without re-entering your password.',
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            key: const Key('coordinator_open_dashboard_button'),
            label: 'Open Student Coordinator Dashboard',
            onPressed: () {
              widget.authController.selectActiveRole(
                UserRole.studentCoordinator,
              );
              Navigator.of(context).pushNamedAndRemoveUntil(
                AppRoutes.studentCoordinatorDashboard,
                (r) => false,
              );
            },
          ),
        ] else if (canActivate) ...[
          const StatusBanner(
            key: Key('coordinator_appointment_verified_banner'),
            tone: BannerTone.success,
            title: 'Appointment Verified',
            message: 'Your assigned Staff Advisor has appointed you as a Student Coordinator. Activate below to add the role to your existing Student account without creating a duplicate login.',
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.lightBlue,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.softBlue),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _InfoRow('Department', appt.department),
                _InfoRow('Assigned Class', appt.assignedClass),
                _InfoRow('Appointed By UID', appt.appointedByUid),
                _InfoRow('Appointment Status', appt.status.displayLabel),
              ],
            ),
          ),
          const SizedBox(height: 20),
          PrimaryButton(
            key: const Key('activate_coordinator_role_button'),
            label: 'Activate Student Coordinator Role',
            isLoading: _isActivating || widget.authController.isSubmitting,
            onPressed: _activateRole,
          ),
        ],
        const SizedBox(height: 12),
        Center(
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              TextButton.icon(
                key: const Key('coordinator_refresh_appointment_button'),
                onPressed: _isCheckingAppointment || _isActivating
                    ? null
                    : _verifyAppointmentStatus,
                icon: const Icon(Icons.refresh_rounded, size: 17),
                label: const Text('Refresh Status'),
              ),
              TextButton.icon(
                onPressed: _isActivating
                    ? null
                    : () async {
                        await widget.authController.signOut();
                        if (!mounted) return;
                        setState(() {
                          _appointment = null;
                          _errorMessage = null;
                        });
                      },
                icon: const Icon(Icons.logout_rounded, size: 17),
                label: const Text('Use Different Account'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.authController.currentUser;
    if (user == null) {
      return _buildSignInVerificationStep();
    }
    return _buildVerifiedStatusStep(user);
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 155,
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.greyBlue,
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: AppColors.darkNavyBlue,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
