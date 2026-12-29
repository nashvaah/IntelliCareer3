import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/student_profile.dart';
import '../../../models/user_profile.dart';
import '../../../models/user_role.dart';
import '../../../services/auth_controller.dart';
import '../../../widgets/pending_approvals_section.dart';
import '../../student/widgets/student_portal_widgets.dart';
import '../placement_portal_nav.dart';

class PlacementOverviewPage extends StatelessWidget {
  const PlacementOverviewPage({
    super.key,
    required this.user,
    required this.authController,
    required this.students,
    required this.profilesByUid,
    required this.onNavigate,
    required this.onOpenPlacementReadyStudents,
  });

  final UserProfile user;
  final AuthController authController;
  final List<UserProfile> students;
  final Map<String, StudentProfile> profilesByUid;
  final ValueChanged<PlacementPortalPage> onNavigate;
  final VoidCallback onOpenPlacementReadyStudents;

  @override
  Widget build(BuildContext context) {
    final placementReadyCount = students.where((s) {
      final p = profilesByUid[s.uid] ?? StudentProfile.fromUserProfile(s);
      return p.completionPercentage >= 70 && p.skills.isNotEmpty;
    }).length;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PortalCard(
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.lightBlue,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.work_outline_rounded,
                    color: AppColors.brightCyanBlue,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Placement Coordinator Dashboard',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              color: AppColors.darkNavyBlue,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Welcome back, ${user.name}${user.department != null ? " • ${user.department}" : ""}',
                        style: const TextStyle(
                          color: AppColors.greyBlue,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 560 ? 2 : 1;
              const spacing = 14.0;
              final cardWidth =
                  (constraints.maxWidth - (cols - 1) * spacing) / cols;

              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  SizedBox(
                    width: cardWidth,
                    child: SummaryMetricCard(
                      title: 'Total Registered Students',
                      value: '${students.length}',
                      subtitle: 'Approved student accounts in Firestore',
                      icon: Icons.groups_outlined,
                      onTap: () => onNavigate(PlacementPortalPage.students),
                    ),
                  ),
                  SizedBox(
                    width: cardWidth,
                    child: SummaryMetricCard(
                      title: 'Placement-Ready Students',
                      value: '$placementReadyCount',
                      subtitle: 'Profile >= 70% with technical skills',
                      icon: Icons.verified_outlined,
                      accentColor: AppColors.successGreen,
                      onTap: onOpenPlacementReadyStudents,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          // Preserve existing Staff Advisor approval workflow directly on Overview.
          PortalCard(
            child: PendingApprovalsSection(
              authController: authController,
              approverRole: UserRole.placementCoordinator,
            ),
          ),
        ],
      ),
    );
  }
}
