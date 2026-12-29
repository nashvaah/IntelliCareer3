import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../models/student_profile.dart';
import '../../../models/user_profile.dart';
import '../../../widgets/status_banner.dart';
import '../../student/widgets/student_portal_widgets.dart';

class PlacementStudentsPage extends StatefulWidget {
  const PlacementStudentsPage({
    super.key,
    required this.students,
    required this.profilesByUid,
    this.onlyReadyInitial = false,
    this.onDetailStateChanged,
    this.backRequestToken = 0,
  });

  final List<UserProfile> students;
  final Map<String, StudentProfile> profilesByUid;
  final bool onlyReadyInitial;
  final ValueChanged<bool>? onDetailStateChanged;
  final int backRequestToken;

  @override
  State<PlacementStudentsPage> createState() => _PlacementStudentsPageState();
}

class _PlacementStudentsPageState extends State<PlacementStudentsPage> {
  String _search = '';
  String _departmentFilter = 'All';
  String _minCgpaFilter = '';
  late bool _readyOnly;
  UserProfile? _selectedStudent;

  @override
  void initState() {
    super.initState();
    _readyOnly = widget.onlyReadyInitial;
  }

  @override
  void didUpdateWidget(covariant PlacementStudentsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onlyReadyInitial != oldWidget.onlyReadyInitial) {
      _readyOnly = widget.onlyReadyInitial;
    }
    if (widget.backRequestToken != oldWidget.backRequestToken &&
        _selectedStudent != null) {
      _selectedStudent = null;
      widget.onDetailStateChanged?.call(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_selectedStudent != null) {
      return _buildStudentDetail(_selectedStudent!);
    }

    final minCgpa = double.tryParse(_minCgpaFilter.trim());
    final filtered = widget.students.where((s) {
      final p =
          widget.profilesByUid[s.uid] ?? StudentProfile.fromUserProfile(s);
      if (_departmentFilter != 'All') {
        final dept = p.department.isNotEmpty ? p.department : (s.department ?? '');
        if (dept != _departmentFilter) return false;
      }
      if (minCgpa != null) {
        final cgpa = p.cgpa ?? s.cgpa;
        if (cgpa == null || cgpa < minCgpa) return false;
      }
      if (_readyOnly && (p.completionPercentage < 70 || p.skills.isEmpty)) {
        return false;
      }
      if (_search.isNotEmpty) {
        final q = _search.toLowerCase();
        final matches = s.name.toLowerCase().contains(q) ||
            s.email.toLowerCase().contains(q) ||
            p.skills.any((sk) => sk.toLowerCase().contains(q)) ||
            p.interests.any((it) => it.toLowerCase().contains(q));
        if (!matches) return false;
      }
      return true;
    }).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PortalSectionHeader(
                  title: 'Student Overview (${filtered.length})',
                  subtitle:
                      'Authorized read-only view of approved student profiles and readiness.',
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 260,
                      child: TextField(
                        onChanged: (v) => setState(() => _search = v.trim()),
                        decoration: const InputDecoration(
                          hintText: 'Search name, email, skill, interest...',
                          prefixIcon: Icon(Icons.search_rounded, size: 18),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    DropdownButton<String>(
                      value: _departmentFilter,
                      items: [
                        const DropdownMenuItem(
                          value: 'All',
                          child: Text('All Departments'),
                        ),
                        ...AppConstants.departments.map(
                          (d) => DropdownMenuItem(value: d, child: Text(d)),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _departmentFilter = v);
                      },
                    ),
                    SizedBox(
                      width: 120,
                      child: TextField(
                        onChanged: (v) => setState(() => _minCgpaFilter = v),
                        decoration: const InputDecoration(
                          hintText: 'Min CGPA',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    FilterChip(
                      label: const Text('Placement-Ready Only'),
                      selected: _readyOnly,
                      onSelected: (v) => setState(() => _readyOnly = v),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (filtered.isEmpty)
            const StatusBanner(
              tone: BannerTone.info,
              title: 'No matching students found',
              message: 'Adjust the search or filter criteria.',
            )
          else
            ...filtered.map((s) {
              final p = widget.profilesByUid[s.uid] ??
                  StudentProfile.fromUserProfile(s);
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PortalCard(
                  onTap: () {
                    setState(() => _selectedStudent = s);
                    widget.onDetailStateChanged?.call(true);
                  },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: AppColors.darkNavyBlue,
                            backgroundImage:
                                p.photoUrl != null && p.photoUrl!.isNotEmpty
                                    ? NetworkImage(p.photoUrl!)
                                    : null,
                            child: p.photoUrl == null || p.photoUrl!.isEmpty
                                ? Text(
                                    s.name.isNotEmpty
                                        ? s.name[0].toUpperCase()
                                        : 'S',
                                    style: const TextStyle(
                                      color: AppColors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  )
                                : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  s.name,
                                  style: const TextStyle(
                                    color: AppColors.darkNavyBlue,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                Text(
                                  '${s.email} • ${p.department.isNotEmpty ? p.department : "Dept N/A"} • ${p.academicYear.isNotEmpty ? p.academicYear : "Batch N/A"} • Sem ${p.currentSemester ?? s.currentSemester ?? "N/A"} • CGPA ${(p.cgpa ?? s.cgpa)?.toStringAsFixed(2) ?? "N/A"}',
                                  style: const TextStyle(
                                    color: AppColors.greyBlue,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '${p.completionPercentage}%',
                            style: const TextStyle(
                              color: AppColors.brightCyanBlue,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      if (p.skills.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: p.skills
                              .take(6)
                              .map(
                                (sk) => Chip(
                                  label: Text(sk),
                                  backgroundColor: AppColors.lightBlue,
                                  side: BorderSide.none,
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildStudentDetail(UserProfile s) {
    final p = widget.profilesByUid[s.uid] ?? StudentProfile.fromUserProfile(s);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextButton.icon(
            onPressed: () {
              setState(() => _selectedStudent = null);
              widget.onDetailStateChanged?.call(false);
            },
            icon: const Icon(Icons.arrow_back_rounded, size: 18),
            label: const Text('Back to Student Overview'),
          ),
          const SizedBox(height: 10),
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.name,
                  style: const TextStyle(
                    color: AppColors.darkNavyBlue,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(s.email, style: const TextStyle(color: AppColors.greyBlue)),
                const SizedBox(height: 12),
                PortalProgressRow(
                  label: 'Profile Completion',
                  value: p.completionPercentage / 100.0,
                  statusText: '${p.completionPercentage}%',
                ),
                const SizedBox(height: 10),
                Text('Department: ${p.department.isNotEmpty ? p.department : "Not provided"}'),
                Text('Batch: ${p.academicYear.isNotEmpty ? p.academicYear : "Not provided"}'),
                Text('Semester: ${p.currentSemester ?? s.currentSemester ?? "Not provided"}'),
                Text('CGPA: ${(p.cgpa ?? s.cgpa)?.toStringAsFixed(2) ?? "Not provided"}'),
                Text('Skills: ${p.skills.isNotEmpty ? p.skills.join(", ") : "Not yet available"}'),
                Text('Interests: ${p.interests.isNotEmpty ? p.interests.join(", ") : "Not yet available"}'),
                Text('Career Preferences: ${p.careerPreferences.isNotEmpty ? p.careerPreferences.join(", ") : "Not yet available"}'),
                Text('Projects: ${p.projects.isNotEmpty ? p.projects.map((e) => e.title).join(", ") : "Not yet available"}'),
                Text('Experience: ${p.experiences.isNotEmpty ? p.experiences.map((e) => "${e.role} at ${e.organization}").join(", ") : "Not yet available"}'),
                const Divider(height: 24),
                const Text(
                  'Assessment History / Learning / Mock Interviews / English Progress: Not yet available (backend modules pending integration).',
                  style: TextStyle(color: AppColors.greyBlue, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
