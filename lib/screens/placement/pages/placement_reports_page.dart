import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/placement_models.dart';
import '../../../models/student_profile.dart';
import '../../../models/user_profile.dart';
import '../../../services/placement_service.dart';
import '../../../widgets/status_banner.dart';
import '../../student/widgets/student_portal_widgets.dart';

class PlacementReportsPage extends StatefulWidget {
  const PlacementReportsPage({
    super.key,
    required this.students,
    required this.profilesByUid,
    required this.companies,
    required this.jobs,
    required this.drives,
  });

  final List<UserProfile> students;
  final Map<String, StudentProfile> profilesByUid;
  final List<CompanyRecord> companies;
  final List<JobOpportunity> jobs;
  final List<RecruitmentDrive> drives;

  @override
  State<PlacementReportsPage> createState() => _PlacementReportsPageState();
}

class _PlacementReportsPageState extends State<PlacementReportsPage> {
  String? _status;

  Future<void> _copyCsv() async {
    final csv = PlacementService.buildStudentsCsv(
      widget.students,
      widget.profilesByUid,
    );
    await Clipboard.setData(ClipboardData(text: csv));
    if (!mounted) return;
    setState(
      () => _status =
          'Student preparation CSV (${widget.students.length} rows) copied to clipboard.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final publishedJobs = widget.jobs.where((j) => j.isPublished).length;
    final activeDrives = widget.drives.where((d) => d.isActive).length;
    final completedDrives = widget.drives
        .where((d) => d.status.toLowerCase() == 'completed')
        .length;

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
                  title: 'Reports & Analytics',
                  subtitle:
                      'Generated live from Firestore student, company, job, and recruitment drive records.',
                  trailing: ElevatedButton.icon(
                    key: const Key('export_students_csv_button'),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                    ),
                    onPressed: widget.students.isEmpty ? null : _copyCsv,
                    icon: const Icon(Icons.download_outlined, size: 18),
                    label: const Text('Copy Student CSV'),
                  ),
                ),
                if (_status != null) ...[
                  const SizedBox(height: 12),
                  StatusBanner(tone: BannerTone.success, message: _status!),
                ],
                const SizedBox(height: 12),
                const StatusBanner(
                  tone: BannerTone.info,
                  message:
                      'CSV export copies real Firestore data directly to your clipboard. PDF generation requires adding a PDF export package when approved.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PortalSectionHeader(title: 'Placement Summary Report'),
                const SizedBox(height: 12),
                _reportRow('Approved Students', '${widget.students.length}'),
                _reportRow('Registered Companies', '${widget.companies.length}'),
                _reportRow('Total Job Opportunities', '${widget.jobs.length}'),
                _reportRow('Published Job Opportunities', '$publishedJobs'),
                _reportRow('Active Recruitment Drives', '$activeDrives'),
                _reportRow('Completed Recruitment Drives', '$completedDrives'),
                _reportRow(
                  'Assessment Performance Report',
                  'Not yet available',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _reportRow(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: AppColors.darkNavyBlue,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Text(
              value,
              style: const TextStyle(
                color: AppColors.brightCyanBlue,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
}
