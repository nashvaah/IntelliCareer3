import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';
import '../core/validators/form_validators.dart';
import '../models/user_profile.dart';
import '../models/user_role.dart';
import '../screens/student/widgets/student_portal_widgets.dart';
import '../services/auth_controller.dart';
import 'status_banner.dart';

/// Role-specific My Profile page for Student Coordinator, Staff Advisor, and
/// Placement Coordinator matching the visual style of Student My Profile.
///
/// - Never displays internal technical identifiers (Firebase UID, advisor UID,
///   document IDs).
/// - Student Coordinator: read-only Personal, Account, and Academic sections
///   (preserving dual-role view switching).
/// - Staff Advisor: editable Personal fields (`name`, `phoneNumber`,
///   `dateOfBirth`); protected fields (`email`, `role`, `department`,
///   `assignedClass`, `accountStatus`) remain strictly read-only.
/// - Placement Coordinator: editable Personal & Department fields (`name`,
///   `phoneNumber`, `dateOfBirth`, `department`); protected fields (`email`,
///   `role`, `accountStatus`) remain strictly read-only.
/// - Administrator: read-only Personal and Professional & Account details.
class RoleMyProfilePage extends StatefulWidget {
  const RoleMyProfilePage({
    super.key,
    required this.user,
    required this.profileRole,
    required this.authController,
    this.onSaveProfile,
    this.onSwitchToStudentView,
  });

  final UserProfile user;
  final UserRole profileRole;
  final AuthController authController;
  final Future<void> Function(
    Map<String, dynamic> updates,
    UserProfile updated,
  )?
  onSaveProfile;
  final VoidCallback? onSwitchToStudentView;

  @override
  State<RoleMyProfilePage> createState() => _RoleMyProfilePageState();
}

class _RoleMyProfilePageState extends State<RoleMyProfilePage> {
  final _formKey = GlobalKey<FormState>();

  bool _isEditing = false;
  bool _isSaving = false;
  String? _statusMessage;
  bool _statusIsError = false;

  late TextEditingController _nameCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _dobCtrl;
  String? _selectedDepartment;

  bool get _canEdit =>
      widget.profileRole == UserRole.staffAdvisor ||
      widget.profileRole == UserRole.placementCoordinator;

  bool get _canEditDepartment =>
      widget.profileRole == UserRole.placementCoordinator;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController();
    _phoneCtrl = TextEditingController();
    _dobCtrl = TextEditingController();
    _syncFromUser(widget.user);
  }

  @override
  void didUpdateWidget(covariant RoleMyProfilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isEditing && oldWidget.user != widget.user) {
      _syncFromUser(widget.user);
    }
  }

  void _syncFromUser(UserProfile user) {
    _nameCtrl.text = user.name;
    _phoneCtrl.text = _stripCountryCode(user.phoneNumber ?? '');
    _dobCtrl.text = user.dateOfBirth ?? '';
    _selectedDepartment = user.department;
  }

  String _stripCountryCode(String raw) {
    final trimmed = raw.trim();
    if (trimmed.startsWith('+91')) {
      return trimmed.substring(3).replaceAll(RegExp(r'\D'), '');
    }
    return trimmed;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _dobCtrl.dispose();
    super.dispose();
  }

  void _startEditing() {
    setState(() {
      _syncFromUser(widget.user);
      _isEditing = true;
      _statusMessage = null;
    });
  }

  void _cancelEditing() {
    setState(() {
      _syncFromUser(widget.user);
      _isEditing = false;
      _statusMessage = null;
    });
  }

  Future<void> _pickDob() async {
    final existing = DateTime.tryParse(_dobCtrl.text.trim());
    final picked = await showDatePicker(
      context: context,
      initialDate: existing ?? DateTime(1990, 1, 1),
      firstDate: DateTime(1940, 1, 1),
      lastDate: DateTime.now(),
    );
    if (picked != null && mounted) {
      setState(() {
        _dobCtrl.text = DateFormat('yyyy-MM-dd').format(picked);
      });
    }
  }

  Future<void> _saveChanges() async {
    if (_isSaving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final name = _nameCtrl.text.trim();
    final rawPhone = _phoneCtrl.text.trim();
    final formattedPhone = rawPhone.isEmpty
        ? null
        : (rawPhone.startsWith('+91')
              ? rawPhone.replaceAll(RegExp(r'[\s\-]'), '')
              : FormValidators.formatIndianPhone(rawPhone));
    final dob = _dobCtrl.text.trim();

    final updates = <String, dynamic>{
      'name': name,
      'phoneNumber': ?formattedPhone,
      if (dob.isNotEmpty) 'dateOfBirth': dob,
      if (_canEditDepartment &&
          _selectedDepartment != null &&
          _selectedDepartment!.trim().isNotEmpty)
        'department': _selectedDepartment!.trim(),
    };

    final updatedUser = widget.user.copyWith(
      name: name,
      phoneNumber: formattedPhone ?? widget.user.phoneNumber,
      dateOfBirth: dob.isNotEmpty ? dob : widget.user.dateOfBirth,
      department: _canEditDepartment
          ? (_selectedDepartment ?? widget.user.department)
          : widget.user.department,
    );

    setState(() {
      _isSaving = true;
      _statusMessage = null;
    });

    try {
      if (widget.onSaveProfile != null) {
        await widget.onSaveProfile!(updates, updatedUser);
      } else {
        await FirebaseFirestore.instance
            .collection(AppConstants.usersCollection)
            .doc(widget.user.uid)
            .update({...updates, 'updatedAt': FieldValue.serverTimestamp()});
      }
      widget.authController.updateLocalCurrentUser(updatedUser);
      if (widget.onSaveProfile == null &&
          widget.authController.isFirebaseReady) {
        await widget.authController.refreshCurrentUserProfile();
      }
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _isEditing = false;
        _statusMessage = 'Profile changes saved successfully.';
        _statusIsError = false;
      });
    } on FirebaseException catch (e) {
      if (!mounted) return;
      final message = switch (e.code) {
        'permission-denied' => 'Permission denied while updating your profile. Protected fields such as role, status, and assigned class cannot be changed.',
        'unavailable' => 'Cloud Firestore is temporarily unavailable. Your changes are still here—please try again.',
        _ => e.message ?? 'Could not save profile changes (${e.code}).',
      };
      setState(() {
        _isSaving = false;
        _statusMessage = message;
        _statusIsError = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _statusMessage = 'Could not save profile changes: $e';
        _statusIsError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final initials = user.name.trim().isNotEmpty
        ? user.name
              .trim()
              .split(RegExp(r'\s+'))
              .where((p) => p.isNotEmpty)
              .take(2)
              .map((p) => p[0])
              .join()
              .toUpperCase()
        : 'U';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Profile Header Card matching Student My Profile style
              PortalCard(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth >= 600;
                    final avatarAndInfo = Row(
                      children: [
                        CircleAvatar(
                          radius: 32,
                          backgroundColor: context.isDarkMode
                              ? AppColors.brightCyanBlue
                              : AppColors.darkNavyBlue,
                          child: Text(
                            initials,
                            style: const TextStyle(
                              color: AppColors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user.name,
                                style: TextStyle(
                                  color: context.appTextPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                user.email,
                                style: TextStyle(
                                  color: context.appTextSecondary,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  _BadgePill(
                                    label: widget.profileRole.displayName,
                                    color: AppColors.brightCyanBlue,
                                  ),
                                  _BadgePill(
                                    label: user.accountStatus.displayLabel,
                                    color: AppColors.successGreen,
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    );

                    final actions = _buildHeaderActions();

                    if (isWide) {
                      return Row(
                        children: [
                          Expanded(child: avatarAndInfo),
                          if (actions != null) ...[
                            const SizedBox(width: 16),
                            actions,
                          ],
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        avatarAndInfo,
                        if (actions != null) ...[
                          const SizedBox(height: 16),
                          actions,
                        ],
                      ],
                    );
                  },
                ),
              ),

              if (_statusMessage != null) ...[
                const SizedBox(height: 14),
                StatusBanner(
                  key: const Key('role_profile_status_banner'),
                  tone: _statusIsError ? BannerTone.error : BannerTone.success,
                  message: _statusMessage!,
                ),
              ],
              const SizedBox(height: 18),

              // Section A: Personal Information
              PortalCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const PortalSectionHeader(
                      title: 'Personal Information',
                      subtitle: 'Your core contact and identity details.',
                    ),
                    const SizedBox(height: 16),
                    _ResponsiveFieldGrid(
                      children: [
                        if (_isEditing && _canEdit)
                          TextFormField(
                            key: const Key('role_profile_name_field'),
                            controller: _nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Full Name *',
                              prefixIcon: Icon(Icons.person_outline_rounded),
                            ),
                            validator: (v) {
                              if (v == null || v.trim().length < 2) {
                                return 'Full name must be at least 2 characters.';
                              }
                              return null;
                            },
                          )
                        else
                          _ProfileInfoTile(
                            label: 'Full Name',
                            value: user.name,
                          ),
                        _ProfileInfoTile(
                          label: 'Email Address',
                          value: user.email,
                          locked: _isEditing,
                        ),
                        if (_isEditing && _canEdit)
                          TextFormField(
                            key: const Key('role_profile_phone_field'),
                            controller: _phoneCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: const InputDecoration(
                              labelText: 'Phone Number (10 digits)',
                              prefixText: '+91 ',
                              prefixIcon: Icon(Icons.phone_outlined),
                            ),
                            validator: (v) {
                              final raw = (v ?? '').trim();
                              if (raw.isEmpty) return null;
                              final digits = raw.replaceAll(RegExp(r'\D'), '');
                              if (digits.length != 10) {
                                return 'Enter a valid 10-digit Indian phone number.';
                              }
                              return null;
                            },
                          )
                        else
                          _ProfileInfoTile(
                            label: 'Phone Number',
                            value:
                                (user.phoneNumber != null &&
                                    user.phoneNumber!.trim().isNotEmpty)
                                ? user.phoneNumber!
                                : 'Not provided',
                          ),
                        if (_isEditing && _canEdit)
                          TextFormField(
                            key: const Key('role_profile_dob_field'),
                            controller: _dobCtrl,
                            readOnly: true,
                            onTap: _pickDob,
                            decoration: const InputDecoration(
                              labelText: 'Date of Birth',
                              hintText: 'YYYY-MM-DD',
                              prefixIcon: Icon(Icons.cake_outlined),
                              suffixIcon: Icon(Icons.calendar_today_outlined),
                            ),
                          )
                        else if (user.dateOfBirth != null &&
                            user.dateOfBirth!.trim().isNotEmpty)
                          _ProfileInfoTile(
                            label: 'Date of Birth',
                            value: user.dateOfBirth!,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Section B: Role-Specific Account / Professional / Academic Info
              if (widget.profileRole == UserRole.studentCoordinator) ...[
                _buildAccountSection(user),
                const SizedBox(height: 18),
                _buildAcademicSection(user),
              ] else
                _buildProfessionalSection(user),

              if (_isEditing && _canEdit) ...[
                const SizedBox(height: 20),
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  alignment: WrapAlignment.end,
                  children: [
                    OutlinedButton(
                      key: const Key('role_profile_cancel_button'),
                      onPressed: _isSaving ? null : _cancelEditing,
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton.icon(
                      key: const Key('role_profile_save_button'),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(160, 46),
                      ),
                      onPressed: _isSaving ? null : _saveChanges,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.white,
                              ),
                            )
                          : const Icon(Icons.save_outlined, size: 18),
                      label: Text(_isSaving ? 'Saving...' : 'Save Changes'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget? _buildHeaderActions() {
    if (_canEdit) {
      if (_isEditing) return null;
      return ElevatedButton.icon(
        key: const Key('role_profile_edit_button'),
        style: ElevatedButton.styleFrom(minimumSize: const Size(0, 44)),
        onPressed: _startEditing,
        icon: const Icon(Icons.edit_outlined, size: 18),
        label: const Text('Edit Profile'),
      );
    }

    if (widget.profileRole == UserRole.studentCoordinator &&
        widget.onSwitchToStudentView != null &&
        widget.user.hasRole(UserRole.student) &&
        widget.user.hasRole(UserRole.studentCoordinator)) {
      return OutlinedButton.icon(
        key: const Key('profile_switch_to_student_view'),
        onPressed: widget.onSwitchToStudentView,
        icon: const Icon(Icons.swap_horiz_rounded, size: 18),
        label: const Text('Switch to Student View'),
      );
    }
    return null;
  }

  Widget _buildAccountSection(UserProfile user) {
    final activeRoles = user.availableSessionRoles
        .map((r) => r.displayName)
        .join(', ');
    return PortalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PortalSectionHeader(
            title: 'Account Information',
            subtitle: 'Your assigned role and account authorization status.',
          ),
          const SizedBox(height: 16),
          _ResponsiveFieldGrid(
            children: [
              const _ProfileInfoTile(
                label: 'Role',
                value: 'Student Coordinator',
              ),
              _ProfileInfoTile(
                label: 'Account Status',
                value: user.accountStatus.displayLabel,
              ),
              if (user.availableSessionRoles.length > 1)
                _ProfileInfoTile(label: 'Active Roles', value: activeRoles),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAcademicSection(UserProfile user) {
    final assignedGroup = user.coordinatorAssignedClass?.isNotEmpty == true
        ? user.coordinatorAssignedClass!
        : (user.assignedClass?.isNotEmpty == true
              ? user.assignedClass!
              : (AppConstants.getAssignedClassFor(
                      user.department,
                      user.currentSemester,
                    ) ??
                    'Not assigned'));

    return PortalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PortalSectionHeader(
            title: 'Academic Information',
            subtitle: 'Your academic details and assigned class group.',
          ),
          const SizedBox(height: 16),
          _ResponsiveFieldGrid(
            children: [
              _ProfileInfoTile(
                label: 'Department',
                value: user.department ?? 'Not specified',
              ),
              _ProfileInfoTile(
                label: 'Batch',
                value: user.batch ?? 'Not specified',
              ),
              _ProfileInfoTile(
                label: 'Semester',
                value: user.currentSemester != null
                    ? 'Semester ${user.currentSemester}'
                    : 'Not specified',
              ),
              _ProfileInfoTile(
                label: 'Assigned Group / Class',
                value: assignedGroup,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProfessionalSection(UserProfile user) {
    final isAdvisor = widget.profileRole == UserRole.staffAdvisor;
    return PortalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PortalSectionHeader(
            title: 'Professional & Account Information',
            subtitle: 'Protected role, status, and administrative assignments cannot be modified.',
          ),
          const SizedBox(height: 16),
          _ResponsiveFieldGrid(
            children: [
              _ProfileInfoTile(
                label: 'Role',
                value: widget.profileRole.displayName,
                locked: _isEditing,
              ),
              if (_isEditing && _canEditDepartment)
                DropdownButtonFormField<String>(
                  key: const Key('role_profile_department_dropdown'),
                  isExpanded: true,
                  initialValue:
                      AppConstants.departments.contains(_selectedDepartment)
                      ? _selectedDepartment
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Department',
                    prefixIcon: Icon(Icons.apartment_outlined),
                  ),
                  items: AppConstants.departments
                      .map(
                        (dept) => DropdownMenuItem<String>(
                          value: dept,
                          child: Text(dept, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    setState(() => _selectedDepartment = value);
                  },
                )
              else
                _ProfileInfoTile(
                  label: 'Department',
                  value: user.department ?? 'Not specified',
                  locked: _isEditing && isAdvisor,
                ),
              if (isAdvisor)
                _ProfileInfoTile(
                  label: 'Assigned Class',
                  value: user.assignedClass ?? 'Not assigned',
                  locked: _isEditing,
                ),
              _ProfileInfoTile(
                label: 'Account Status',
                value: user.accountStatus.displayLabel,
                locked: _isEditing,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ResponsiveFieldGrid extends StatelessWidget {
  const _ResponsiveFieldGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 560 ? 2 : 1;
        const spacing = 14.0;
        final itemWidth = (constraints.maxWidth - (cols - 1) * spacing) / cols;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: children
              .map((child) => SizedBox(width: itemWidth, child: child))
              .toList(),
        );
      },
    );
  }
}

class _ProfileInfoTile extends StatelessWidget {
  const _ProfileInfoTile({
    required this.label,
    required this.value,
    this.locked = false,
  });

  final String label;
  final String value;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: context.appMutedSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.appBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: context.appTextSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (locked)
                Icon(
                  Icons.lock_outline_rounded,
                  size: 13,
                  color: context.appTextSecondary,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: context.appTextPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
