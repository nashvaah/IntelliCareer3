import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/student_profile.dart';
import '../../../models/user_profile.dart';
import '../widgets/student_portal_widgets.dart';

/// Complete My Profile page supporting view & edit modes with Cloud Firestore persistence.
class StudentProfilePage extends StatefulWidget {
  const StudentProfilePage({
    super.key,
    required this.user,
    required this.profile,
    required this.staffAdvisorName,
    required this.onSave,
    this.initialEditMode = false,
  });

  final UserProfile user;
  final StudentProfile profile;
  final String? staffAdvisorName;
  final Future<void> Function(StudentProfile updated) onSave;
  final bool initialEditMode;

  @override
  State<StudentProfilePage> createState() => _StudentProfilePageState();
}

class _StudentProfilePageState extends State<StudentProfilePage> {
  static const List<String> _suggestedSkills = [
    'Java',
    'Python',
    'Dart',
    'Flutter',
    'HTML',
    'CSS',
    'JavaScript',
    'SQL',
    'Machine Learning',
    'Artificial Intelligence',
    'Data Structures',
  ];

  static const List<String> _suggestedInterests = [
    'Artificial Intelligence',
    'Web Development',
    'Mobile Application Development',
    'Cloud Computing',
    'Cybersecurity',
    'Data Science',
    'Software Engineering',
  ];

  static const List<String> _careerRoleOptions = [
    'Software Developer',
    'Data Analyst',
    'AI/ML Engineer',
    'Web Developer',
    'Cloud Engineer',
    'Cybersecurity Analyst',
    'Mobile Application Developer',
  ];

  bool _isEditing = false;
  bool _isSaving = false;
  String? _statusMessage;
  bool _statusIsError = false;

  late TextEditingController _nameCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _dobCtrl;
  late TextEditingController _photoUrlCtrl;
  late TextEditingController _batchCtrl;
  late TextEditingController _semCtrl;
  late TextEditingController _cgpaCtrl;
  late TextEditingController _skillInputCtrl;
  late TextEditingController _interestInputCtrl;
  late TextEditingController _careerPrefInputCtrl;

  late List<String> _skills;
  late List<String> _interests;
  late List<String> _careerPrefs;
  late List<StudentProject> _projects;
  late List<StudentExperience> _experiences;

  @override
  void initState() {
    super.initState();
    _isEditing = widget.initialEditMode;
    _initFromProfile(widget.profile);
  }

  @override
  void didUpdateWidget(covariant StudentProfilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialEditMode && !oldWidget.initialEditMode) {
      _isEditing = true;
    }
    if (!_isEditing && oldWidget.profile != widget.profile) {
      _syncControllers(widget.profile);
    }
  }

  void _syncControllers(StudentProfile p) {
    _nameCtrl.text = p.fullName;
    _phoneCtrl.text = p.phoneNumber;
    _dobCtrl.text = p.dateOfBirth;
    _photoUrlCtrl.text = p.photoUrl ?? '';
    _batchCtrl.text = p.academicYear;
    _semCtrl.text = p.currentSemester?.toString() ?? '';
    _cgpaCtrl.text = p.cgpa?.toString() ?? '';
    _skillInputCtrl.clear();
    _interestInputCtrl.clear();
    _careerPrefInputCtrl.clear();
    _skills = List<String>.from(p.skills);
    _interests = List<String>.from(p.interests);
    _careerPrefs = List<String>.from(p.careerPreferences);
    _projects = List<StudentProject>.from(p.projects);
    _experiences = List<StudentExperience>.from(p.experiences);
  }

  void _initFromProfile(StudentProfile p) {
    _nameCtrl = TextEditingController(text: p.fullName);
    _phoneCtrl = TextEditingController(text: p.phoneNumber);
    _dobCtrl = TextEditingController(text: p.dateOfBirth);
    _photoUrlCtrl = TextEditingController(text: p.photoUrl ?? '');
    _batchCtrl = TextEditingController(text: p.academicYear);
    _semCtrl =
        TextEditingController(text: p.currentSemester?.toString() ?? '');
    _cgpaCtrl = TextEditingController(text: p.cgpa?.toString() ?? '');
    _skillInputCtrl = TextEditingController();
    _interestInputCtrl = TextEditingController();
    _careerPrefInputCtrl = TextEditingController();
    _skills = List<String>.from(p.skills);
    _interests = List<String>.from(p.interests);
    _careerPrefs = List<String>.from(p.careerPreferences);
    _projects = List<StudentProject>.from(p.projects);
    _experiences = List<StudentExperience>.from(p.experiences);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _dobCtrl.dispose();
    _photoUrlCtrl.dispose();
    _batchCtrl.dispose();
    _semCtrl.dispose();
    _cgpaCtrl.dispose();
    _skillInputCtrl.dispose();
    _interestInputCtrl.dispose();
    _careerPrefInputCtrl.dispose();
    super.dispose();
  }

  void _cancelEditing() {
    setState(() {
      _isEditing = false;
      _statusMessage = null;
      _syncControllers(widget.profile);
    });
  }

  Future<void> _saveChanges() async {
    final name = _nameCtrl.text.trim();
    if (name.length < 2) {
      setState(() {
        _statusMessage = 'Full name must be at least 2 characters.';
        _statusIsError = true;
      });
      return;
    }

    final semText = _semCtrl.text.trim();
    int? semester;
    if (semText.isNotEmpty) {
      semester = int.tryParse(semText);
      if (semester == null || semester < 1 || semester > 8) {
        setState(() {
          _statusMessage = 'Current semester must be between 1 and 8.';
          _statusIsError = true;
        });
        return;
      }
    }

    final cgpaText = _cgpaCtrl.text.trim();
    double? cgpa;
    if (cgpaText.isNotEmpty) {
      cgpa = double.tryParse(cgpaText);
      if (cgpa == null || cgpa < 0 || cgpa > 10) {
        setState(() {
          _statusMessage = 'CGPA must be a number between 0 and 10.';
          _statusIsError = true;
        });
        return;
      }
    }

    final phoneText = _phoneCtrl.text.trim();
    if (phoneText.isNotEmpty &&
        !RegExp(r'^\+?[0-9\s\-]{7,15}$').hasMatch(phoneText)) {
      setState(() {
        _statusMessage = 'Please enter a valid phone number.';
        _statusIsError = true;
      });
      return;
    }

    final photoUrl = _photoUrlCtrl.text.trim();
    if (photoUrl.isNotEmpty) {
      final parsed = Uri.tryParse(photoUrl);
      if (parsed == null ||
          (parsed.scheme != 'http' && parsed.scheme != 'https') ||
          parsed.host.isEmpty) {
        setState(() {
          _statusMessage =
              'Profile picture URL must start with http:// or https://.';
          _statusIsError = true;
        });
        return;
      }
    }

    final dobText = _dobCtrl.text.trim();
    if (dobText.isNotEmpty && DateTime.tryParse(dobText) == null) {
      setState(() {
        _statusMessage = 'Date of Birth must use YYYY-MM-DD format.';
        _statusIsError = true;
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _statusMessage = null;
    });

    final updated = widget.profile.copyWith(
      fullName: name,
      phoneNumber: _phoneCtrl.text.trim(),
      dateOfBirth: dobText,
      photoUrl: photoUrl.isEmpty ? null : photoUrl,
      academicYear: _batchCtrl.text.trim(),
      currentSemester: semester,
      cgpa: cgpa,
      skills: List<String>.from(_skills),
      interests: List<String>.from(_interests),
      careerPreferences: List<String>.from(_careerPrefs),
      projects: List<StudentProject>.from(_projects),
      experiences: List<StudentExperience>.from(_experiences),
      updatedAt: DateTime.now().toUtc(),
    );

    try {
      await widget.onSave(updated);
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _isEditing = false;
        _statusMessage = 'Profile changes saved successfully.';
        _statusIsError = false;
      });
    } on FirebaseException catch (e) {
      if (!mounted) return;
      final detail = switch (e.code) {
        'permission-denied' =>
          'Permission denied while saving your profile. Ensure you are signed in as the profile owner.',
        'unavailable' =>
          'Cloud Firestore is temporarily unavailable. Your changes are still here—please try again.',
        _ => e.message ?? 'Firestore error (${e.code}) while saving profile.',
      };
      setState(() {
        _isSaving = false;
        _statusMessage = detail;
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

  Future<void> _pickDateOfBirth() async {
    final existing = DateTime.tryParse(_dobCtrl.text.trim());
    final picked = await showDatePicker(
      context: context,
      initialDate: existing ?? DateTime(2004, 1, 1),
      firstDate: DateTime(1970, 1, 1),
      lastDate: DateTime.now(),
    );
    if (picked != null && mounted) {
      setState(() {
        _dobCtrl.text = DateFormat('yyyy-MM-dd').format(picked);
      });
    }
  }

  Future<void> _editChipValue({
    required String title,
    required List<String> list,
    required int index,
  }) async {
    final controller = TextEditingController(text: list[index]);
    final updated = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(0, 42)),
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Update'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (updated == null || updated.isEmpty) return;
    setState(() {
      final duplicate = list.asMap().entries.any(
            (e) =>
                e.key != index &&
                e.value.toLowerCase() == updated.toLowerCase(),
          );
      if (!duplicate) {
        list[index] = updated;
      }
    });
  }

  void _addCareerPreference() {
    final value = _careerPrefInputCtrl.text.trim();
    if (value.isEmpty) return;
    if (!_careerPrefs.any((s) => s.toLowerCase() == value.toLowerCase())) {
      setState(() {
        _careerPrefs.add(value);
        _careerPrefInputCtrl.clear();
      });
    }
  }

  void _addSkill([String? preset]) {
    final value = (preset ?? _skillInputCtrl.text).trim();
    if (value.isEmpty) return;
    if (!_skills.any((s) => s.toLowerCase() == value.toLowerCase())) {
      setState(() {
        _skills.add(value);
        if (preset == null) _skillInputCtrl.clear();
      });
    }
  }

  void _addInterest([String? preset]) {
    final value = (preset ?? _interestInputCtrl.text).trim();
    if (value.isEmpty) return;
    if (!_interests.any((s) => s.toLowerCase() == value.toLowerCase())) {
      setState(() {
        _interests.add(value);
        if (preset == null) _interestInputCtrl.clear();
      });
    }
  }

  Future<void> _showProjectDialog({StudentProject? existing, int? index}) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final techCtrl = TextEditingController(
      text: existing?.technologies.join(', ') ?? '',
    );
    final linkCtrl = TextEditingController(text: existing?.link ?? '');
    String projectType = existing?.projectType ?? 'Academic';

    final saved = await showDialog<StudentProject>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(existing == null ? 'Add Project' : 'Edit Project'),
              content: SizedBox(
                width: 460,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: titleCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Project Title *',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: descCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Project Description *',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: techCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Technologies Used (comma-separated)',
                          hintText: 'Flutter, Firebase, Python',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: projectType,
                        decoration: const InputDecoration(
                          labelText: 'Project Type',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'Academic',
                            child: Text('Academic'),
                          ),
                          DropdownMenuItem(
                            value: 'Personal',
                            child: Text('Personal'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setDialogState(() => projectType = v);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: linkCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Project Link (optional)',
                          hintText: 'https://github.com/...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 42),
                  ),
                  onPressed: () {
                    final title = titleCtrl.text.trim();
                    final desc = descCtrl.text.trim();
                    if (title.isEmpty || desc.isEmpty) return;
                    final techs = techCtrl.text
                        .split(',')
                        .map((e) => e.trim())
                        .where((e) => e.isNotEmpty)
                        .toList();
                    Navigator.of(context).pop(
                      StudentProject(
                        id: existing?.id ??
                            DateTime.now().microsecondsSinceEpoch.toString(),
                        title: title,
                        description: desc,
                        technologies: techs,
                        projectType: projectType,
                        link: linkCtrl.text.trim(),
                      ),
                    );
                  },
                  child: const Text('Save Project'),
                ),
              ],
            );
          },
        );
      },
    );

    if (saved != null) {
      setState(() {
        if (index != null) {
          _projects[index] = saved;
        } else {
          _projects.add(saved);
        }
      });
    }
  }

  Future<void> _showExperienceDialog({
    StudentExperience? existing,
    int? index,
  }) async {
    final orgCtrl = TextEditingController(text: existing?.organization ?? '');
    final roleCtrl = TextEditingController(text: existing?.role ?? '');
    final durationCtrl = TextEditingController(text: existing?.duration ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    String expType = existing?.experienceType ?? 'Internship';

    final saved = await showDialog<StudentExperience>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                existing == null ? 'Add Experience' : 'Edit Experience',
              ),
              content: SizedBox(
                width: 460,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: expType,
                        decoration: const InputDecoration(
                          labelText: 'Experience Type',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'Internship',
                            child: Text('Internship'),
                          ),
                          DropdownMenuItem(
                            value: 'Work Experience',
                            child: Text('Work Experience'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setDialogState(() => expType = v);
                        },
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: orgCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Organization Name *',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: roleCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Role / Designation *',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: durationCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Duration *',
                          hintText: 'e.g. Jun 2025 - Aug 2025',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: descCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Description',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 42),
                  ),
                  onPressed: () {
                    if (orgCtrl.text.trim().isEmpty ||
                        roleCtrl.text.trim().isEmpty) {
                      return;
                    }
                    Navigator.of(context).pop(
                      StudentExperience(
                        id: existing?.id ??
                            DateTime.now().microsecondsSinceEpoch.toString(),
                        experienceType: expType,
                        organization: orgCtrl.text.trim(),
                        role: roleCtrl.text.trim(),
                        duration: durationCtrl.text.trim(),
                        description: descCtrl.text.trim(),
                      ),
                    );
                  },
                  child: const Text('Save Experience'),
                ),
              ],
            );
          },
        );
      },
    );

    if (saved != null) {
      setState(() {
        if (index != null) {
          _experiences[index] = saved;
        } else {
          _experiences.add(saved);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final draftProfile = _isEditing
        ? profile.copyWith(
            fullName: _nameCtrl.text.trim(),
            phoneNumber: _phoneCtrl.text.trim(),
            dateOfBirth: _dobCtrl.text.trim(),
            photoUrl: _photoUrlCtrl.text.trim().isEmpty
                ? null
                : _photoUrlCtrl.text.trim(),
            academicYear: _batchCtrl.text.trim(),
            currentSemester: int.tryParse(_semCtrl.text.trim()),
            cgpa: double.tryParse(_cgpaCtrl.text.trim()),
            skills: _skills,
            interests: _interests,
            careerPreferences: _careerPrefs,
            projects: _projects,
            experiences: _experiences,
          )
        : profile;
    final completion = draftProfile.completionPercentage;
    final missing = draftProfile.incompleteSections;
    final assignedClass = widget.user.assignedClass ??
        AppConstants.getAssignedClassFor(
          profile.department,
          profile.currentSemester,
        ) ??
        'Not assigned';
    final initials = (profile.fullName.trim().isNotEmpty
            ? profile.fullName
                .trim()
                .split(RegExp(r'\s+'))
                .where((e) => e.isNotEmpty)
                .map((e) => e[0])
                .take(2)
                .join()
            : 'S')
        .toUpperCase();
    final hasPhoto =
        profile.photoUrl != null && profile.photoUrl!.trim().isNotEmpty;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Card
          PortalCard(
            child: Wrap(
              spacing: 18,
              runSpacing: 16,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 32,
                      backgroundColor: AppColors.darkNavyBlue,
                      backgroundImage:
                          hasPhoto ? NetworkImage(profile.photoUrl!.trim()) : null,
                      child: hasPhoto
                          ? null
                          : Text(
                              initials,
                              style: const TextStyle(
                                color: AppColors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                    const SizedBox(width: 16),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          profile.fullName.isNotEmpty
                              ? profile.fullName
                              : 'Student Profile',
                          style: const TextStyle(
                            color: AppColors.darkNavyBlue,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          profile.email,
                          style: const TextStyle(
                            color: AppColors.greyBlue,
                            fontSize: 13.5,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${profile.department.isNotEmpty ? profile.department : "Department not set"} • ${widget.user.role.displayName}',
                          style: const TextStyle(
                            color: AppColors.brightCyanBlue,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                if (!_isEditing)
                  ElevatedButton.icon(
                    key: const Key('edit_profile_button'),
                    onPressed: () {
                      setState(() {
                        _syncControllers(widget.profile);
                        _isEditing = true;
                        _statusMessage = null;
                      });
                    },
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Edit Profile'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.darkNavyBlue,
                      foregroundColor: AppColors.white,
                      minimumSize: const Size(0, 44),
                    ),
                  )
                else
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton(
                        key: const Key('cancel_edit_profile_button'),
                        onPressed: _isSaving ? null : _cancelEditing,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        child: const Text('Cancel'),
                      ),
                      ElevatedButton.icon(
                        key: const Key('save_profile_button'),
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
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.brightCyanBlue,
                          foregroundColor: AppColors.white,
                          minimumSize: const Size(0, 44),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),

          if (_statusMessage != null) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: (_statusIsError
                        ? AppColors.errorRed
                        : AppColors.successGreen)
                    .withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: _statusIsError
                      ? AppColors.errorRed
                      : AppColors.successGreen,
                ),
              ),
              child: Text(
                _statusMessage!,
                style: TextStyle(
                  color: _statusIsError
                      ? AppColors.errorRed
                      : AppColors.successGreen,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          ],

          const SizedBox(height: 18),

          // H. Profile Completion
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PortalProgressRow(
                  label: 'Profile Completion',
                  value: completion / 100.0,
                  statusText: '$completion% Complete',
                  color: completion >= 80
                      ? AppColors.successGreen
                      : AppColors.brightCyanBlue,
                ),
                if (missing.isNotEmpty)
                  Text(
                    'Incomplete sections: ${missing.join(', ')}',
                    style: const TextStyle(
                      color: AppColors.greyBlue,
                      fontSize: 12.5,
                    ),
                  )
                else
                  const Text(
                    'All required profile sections are complete!',
                    style: TextStyle(
                      color: AppColors.successGreen,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // A. Personal Information
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PortalSectionHeader(title: 'Personal Information'),
                const SizedBox(height: 16),
                _buildFieldsGrid([
                  _EditableField(
                    fieldKey: const Key('profile_name_field'),
                    label: 'Full Name',
                    value: profile.fullName,
                    controller: _nameCtrl,
                    isEditing: _isEditing,
                    onChanged: (_) => setState(() {}),
                  ),
                  _ReadOnlyField(
                    label: 'Email Address (Verified Auth)',
                    value: profile.email,
                  ),
                  _EditableField(
                    fieldKey: const Key('profile_phone_field'),
                    label: 'Phone Number',
                    value: profile.phoneNumber,
                    controller: _phoneCtrl,
                    isEditing: _isEditing,
                    onChanged: (_) => setState(() {}),
                  ),
                  _EditableField(
                    fieldKey: const Key('profile_dob_field'),
                    label: 'Date of Birth',
                    value: profile.dateOfBirth,
                    controller: _dobCtrl,
                    isEditing: _isEditing,
                    hint: 'YYYY-MM-DD',
                    suffixIcon: _isEditing
                        ? IconButton(
                            tooltip: 'Pick Date of Birth',
                            onPressed: _pickDateOfBirth,
                            icon: const Icon(
                              Icons.calendar_today_outlined,
                              size: 18,
                            ),
                          )
                        : null,
                    onChanged: (_) => setState(() {}),
                  ),
                  if (_isEditing)
                    _EditableField(
                      fieldKey: const Key('profile_photo_url_field'),
                      label: 'Profile Picture URL (optional)',
                      value: profile.photoUrl ?? '',
                      controller: _photoUrlCtrl,
                      isEditing: true,
                      hint: 'https://...',
                    ),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // B. Academic Information
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PortalSectionHeader(
                  title: 'Academic Information',
                  subtitle:
                      'Role, account status, and assigned Staff Advisor are managed by the authorized approval workflow.',
                ),
                const SizedBox(height: 16),
                _buildFieldsGrid([
                  _ReadOnlyField(
                    label: 'Department',
                    value: profile.department.isNotEmpty
                        ? profile.department
                        : 'Not set',
                  ),
                  _EditableField(
                    fieldKey: const Key('profile_batch_field'),
                    label: 'Batch / Academic Year',
                    value: profile.academicYear,
                    controller: _batchCtrl,
                    isEditing: _isEditing,
                    hint: 'e.g. 2022–2026',
                    onChanged: (_) => setState(() {}),
                  ),
                  _EditableField(
                    fieldKey: const Key('profile_semester_field'),
                    label: 'Current Semester',
                    value: profile.currentSemester?.toString() ?? '',
                    controller: _semCtrl,
                    isEditing: _isEditing,
                    hint: '1 - 8',
                    onChanged: (_) => setState(() {}),
                  ),
                  _EditableField(
                    fieldKey: const Key('profile_cgpa_field'),
                    label: 'CGPA',
                    value: profile.cgpa?.toString() ?? '',
                    controller: _cgpaCtrl,
                    isEditing: _isEditing,
                    hint: '0.0 - 10.0',
                    onChanged: (_) => setState(() {}),
                  ),
                  _ReadOnlyField(
                    label: 'Assigned Class',
                    value: assignedClass,
                  ),
                  _ReadOnlyField(
                    label: 'Assigned Staff Advisor',
                    value: widget.staffAdvisorName ??
                        (widget.user.assignedStaffAdvisorUid != null
                            ? 'Assigned (pending directory lookup)'
                            : 'Not assigned'),
                  ),
                  _ReadOnlyField(
                    label: 'Approval Status',
                    value: widget.user.accountStatus.displayLabel,
                  ),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // C. Technical Skills
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PortalSectionHeader(
                  title: 'Technical Skills',
                  subtitle: 'Add programming languages, frameworks, and tools.',
                ),
                const SizedBox(height: 14),
                if (_skills.isEmpty)
                  const Text(
                    'No technical skills added yet.',
                    style: TextStyle(color: AppColors.greyBlue, fontSize: 13),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(_skills.length, (i) {
                      final skill = _skills[i];
                      return InputChip(
                        label: Text(skill),
                        backgroundColor: AppColors.lightBlue,
                        labelStyle: const TextStyle(
                          color: AppColors.darkNavyBlue,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                        onPressed: _isEditing
                            ? () => _editChipValue(
                                  title: 'Edit Technical Skill',
                                  list: _skills,
                                  index: i,
                                )
                            : null,
                        onDeleted: _isEditing
                            ? () => setState(() => _skills.removeAt(i))
                            : null,
                      );
                    }),
                  ),
                if (_isEditing) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('profile_skill_input'),
                          controller: _skillInputCtrl,
                          onSubmitted: (_) => _addSkill(),
                          decoration: const InputDecoration(
                            hintText: 'Add a skill (e.g. Flutter, Python)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        key: const Key('profile_add_skill_button'),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: _addSkill,
                        child: const Text('Add'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _suggestedSkills
                        .where((s) => !_skills.contains(s))
                        .map(
                          (s) => ActionChip(
                            label: Text('+ $s'),
                            onPressed: () => _addSkill(s),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),

          // D. Interests
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PortalSectionHeader(
                  title: 'Interests',
                  subtitle: 'Domains and areas you are passionate about.',
                ),
                const SizedBox(height: 14),
                if (_interests.isEmpty)
                  const Text(
                    'No interests added yet.',
                    style: TextStyle(color: AppColors.greyBlue, fontSize: 13),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(_interests.length, (i) {
                      final item = _interests[i];
                      return InputChip(
                        label: Text(item),
                        backgroundColor: AppColors.offWhite,
                        side: const BorderSide(color: AppColors.softBlue),
                        onPressed: _isEditing
                            ? () => _editChipValue(
                                  title: 'Edit Interest',
                                  list: _interests,
                                  index: i,
                                )
                            : null,
                        onDeleted: _isEditing
                            ? () => setState(() => _interests.removeAt(i))
                            : null,
                      );
                    }),
                  ),
                if (_isEditing) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('profile_interest_input'),
                          controller: _interestInputCtrl,
                          onSubmitted: (_) => _addInterest(),
                          decoration: const InputDecoration(
                            hintText: 'Add an interest',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        key: const Key('profile_add_interest_button'),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: _addInterest,
                        child: const Text('Add'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: _suggestedInterests
                        .where((s) => !_interests.contains(s))
                        .map(
                          (s) => ActionChip(
                            label: Text('+ $s'),
                            onPressed: () => _addInterest(s),
                          ),
                        )
                        .toList(),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 18),

          // E. Projects
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PortalSectionHeader(
                  title: 'Projects',
                  subtitle: 'Showcase your academic and personal projects.',
                  trailing: _isEditing
                      ? OutlinedButton.icon(
                          onPressed: () => _showProjectDialog(),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Add Project'),
                        )
                      : null,
                ),
                const SizedBox(height: 14),
                if (_projects.isEmpty)
                  const Text(
                    'No projects added yet.',
                    style: TextStyle(color: AppColors.greyBlue, fontSize: 13),
                  )
                else
                  Column(
                    children: List.generate(_projects.length, (i) {
                      final proj = _projects[i];
                      return Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.offWhite,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.softBlue),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${proj.title} (${proj.projectType})',
                                    style: const TextStyle(
                                      color: AppColors.darkNavyBlue,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (_isEditing) ...[
                                  IconButton(
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                    ),
                                    onPressed: () => _showProjectDialog(
                                      existing: proj,
                                      index: i,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                      color: AppColors.errorRed,
                                    ),
                                    onPressed: () => setState(
                                      () => _projects.removeAt(i),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              proj.description,
                              style: const TextStyle(
                                color: AppColors.greyBlue,
                                fontSize: 13,
                              ),
                            ),
                            if (proj.technologies.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: proj.technologies
                                    .map(
                                      (t) => Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.lightBlue,
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          t,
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
                          ],
                        ),
                      );
                    }),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // F. Experience / Internships
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PortalSectionHeader(
                  title: 'Experience & Internships',
                  subtitle: 'Add internships or relevant work experience.',
                  trailing: _isEditing
                      ? OutlinedButton.icon(
                          key: const Key('profile_add_experience_button'),
                          onPressed: () => _showExperienceDialog(),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Add Experience'),
                        )
                      : null,
                ),
                const SizedBox(height: 14),
                if (_experiences.isEmpty)
                  const Text(
                    'No experience entries added yet.',
                    style: TextStyle(color: AppColors.greyBlue, fontSize: 13),
                  )
                else
                  Column(
                    children: List.generate(_experiences.length, (i) {
                      final exp = _experiences[i];
                      return Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.offWhite,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.softBlue),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${exp.role} • ${exp.organization}',
                                    style: const TextStyle(
                                      color: AppColors.darkNavyBlue,
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (_isEditing) ...[
                                  IconButton(
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                    ),
                                    onPressed: () => _showExperienceDialog(
                                      existing: exp,
                                      index: i,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                      color: AppColors.errorRed,
                                    ),
                                    onPressed: () => setState(
                                      () => _experiences.removeAt(i),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            Text(
                              '${exp.experienceType}${exp.duration.isNotEmpty ? " • ${exp.duration}" : ""}',
                              style: const TextStyle(
                                color: AppColors.brightCyanBlue,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (exp.description.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                exp.description,
                                style: const TextStyle(
                                  color: AppColors.greyBlue,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // G. Career Preferences
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PortalSectionHeader(
                  title: 'Career Preferences',
                  subtitle: 'Select one or more target career roles.',
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: {
                    ..._careerRoleOptions,
                    ..._careerPrefs,
                  }.map((role) {
                    final selected = _careerPrefs.contains(role);
                    return FilterChip(
                      label: Text(role),
                      selected: selected,
                      selectedColor:
                          AppColors.brightCyanBlue.withValues(alpha: 0.18),
                      checkmarkColor: AppColors.darkNavyBlue,
                      onSelected: _isEditing
                          ? (val) {
                              setState(() {
                                if (val) {
                                  if (!_careerPrefs.contains(role)) {
                                    _careerPrefs.add(role);
                                  }
                                } else {
                                  _careerPrefs.remove(role);
                                }
                              });
                            }
                          : null,
                    );
                  }).toList(),
                ),
                if (_isEditing) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const Key('profile_career_pref_input'),
                          controller: _careerPrefInputCtrl,
                          onSubmitted: (_) => _addCareerPreference(),
                          decoration: const InputDecoration(
                            hintText: 'Add a custom career preference',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        key: const Key('profile_add_career_pref_button'),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: _addCareerPreference,
                        child: const Text('Add'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFieldsGrid(List<Widget> children) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 640 ? 2 : 1;
        final itemWidth = (constraints.maxWidth - (cols - 1) * 16) / cols;
        return Wrap(
          spacing: 16,
          runSpacing: 14,
          children: children
              .map((w) => SizedBox(width: itemWidth, child: w))
              .toList(),
        );
      },
    );
  }
}

class _EditableField extends StatelessWidget {
  const _EditableField({
    this.fieldKey,
    required this.label,
    required this.value,
    required this.controller,
    required this.isEditing,
    this.hint,
    this.suffixIcon,
    this.onChanged,
  });

  final Key? fieldKey;
  final String label;
  final String value;
  final TextEditingController controller;
  final bool isEditing;
  final String? hint;
  final Widget? suffixIcon;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    if (!isEditing) {
      return _ReadOnlyField(
        label: label,
        value: value.trim().isNotEmpty ? value : 'Not provided',
      );
    }
    return TextField(
      key: fieldKey,
      controller: controller,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        suffixIcon: suffixIcon,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    );
  }
}

class _ReadOnlyField extends StatelessWidget {
  const _ReadOnlyField({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: context.appTextSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: context.appMutedSurface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: context.appBorder),
          ),
          child: Text(
            value,
            style: TextStyle(
              color: context.appTextPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
