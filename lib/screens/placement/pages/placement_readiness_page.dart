import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/student_profile.dart';
import '../../../models/user_profile.dart';
import '../../student/widgets/student_portal_widgets.dart';

class PlacementReadinessPage extends StatelessWidget {
  const PlacementReadinessPage({
    super.key,
    required this.students,
    required this.profilesByUid,
  });

  final List<UserProfile> students;
  final Map<String, StudentProfile> profilesByUid;

  @override
  Widget build(BuildContext context) {
    final profiles = students
        .map((s) => profilesByUid[s.uid] ?? StudentProfile.fromUserProfile(s))
        .toList();
    final total = profiles.length;

    final deptAvg = <String, List<int>>{};
    final batchAvg = <String, List<int>>{};

    for (final p in profiles) {
      final dept = p.department.isNotEmpty ? p.department : 'Unspecified';
      deptAvg.putIfAbsent(dept, () => []).add(p.completionPercentage);

      final batch = p.academicYear.isNotEmpty ? p.academicYear : 'Unspecified';
      batchAvg.putIfAbsent(batch, () => []).add(p.completionPercentage);
    }

    final avgCompletion = total == 0
        ? 0.0
        : profiles.map((p) => p.completionPercentage).reduce((a, b) => a + b) /
              total;
    final resumeReady = profiles
        .where((p) => p.completionPercentage >= 80)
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
                const PortalSectionHeader(
                  title: 'Placement Readiness & Student Progress Monitoring',
                  subtitle: 'Derived strictly from real student profiles and saved skills. Predictions do not guarantee employment.',
                ),
                const SizedBox(height: 14),
                PortalProgressRow(
                  label: 'Average Profile & Career Readiness',
                  value: avgCompletion / 100.0,
                  statusText: '${avgCompletion.toStringAsFixed(0)}%',
                ),
                const SizedBox(height: 8),
                PortalProgressRow(
                  label: 'Resume-Ready Profiles (>= 80% complete)',
                  value: total == 0 ? 0.0 : resumeReady / total,
                  statusText: '$resumeReady / $total students',
                  color: AppColors.successGreen,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Aptitude, Reasoning, Coding, Technical Tests, English Communication & Mock Interviews: Not yet available (backend assessment modules pending integration).',
                  style: TextStyle(color: AppColors.greyBlue, fontSize: 12.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PortalSectionHeader(
                  title: 'Department-wise Preparation Progress',
                ),
                const SizedBox(height: 12),
                if (deptAvg.isEmpty)
                  const Text(
                    'Not yet available',
                    style: TextStyle(color: AppColors.greyBlue),
                  )
                else
                  ...deptAvg.entries.map((e) {
                    final avg =
                        e.value.reduce((a, b) => a + b) / e.value.length;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: PortalProgressRow(
                        label: '${e.key} (${e.value.length} students)',
                        value: avg / 100.0,
                        statusText: '${avg.toStringAsFixed(0)}%',
                      ),
                    );
                  }),
              ],
            ),
          ),
          const SizedBox(height: 16),
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PortalSectionHeader(
                  title: 'Batch-wise Preparation Progress',
                ),
                const SizedBox(height: 12),
                if (batchAvg.isEmpty)
                  const Text(
                    'Not yet available',
                    style: TextStyle(color: AppColors.greyBlue),
                  )
                else
                  ...batchAvg.entries.map((e) {
                    final avg =
                        e.value.reduce((a, b) => a + b) / e.value.length;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: PortalProgressRow(
                        label: 'Batch ${e.key} (${e.value.length} students)',
                        value: avg / 100.0,
                        statusText: '${avg.toStringAsFixed(0)}%',
                        color: AppColors.darkNavyBlue,
                      ),
                    );
                  }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
