import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/placement_models.dart';
import '../../../services/placement_service.dart';
import '../../../widgets/status_banner.dart';
import '../../student/widgets/student_portal_widgets.dart';

class PlacementAnnouncementsPage extends StatefulWidget {
  const PlacementAnnouncementsPage({
    super.key,
    required this.placementService,
    required this.coordinatorUid,
    required this.announcements,
    required this.companies,
  });

  final PlacementService placementService;
  final String coordinatorUid;
  final List<PlacementAnnouncement> announcements;
  final List<CompanyRecord> companies;

  @override
  State<PlacementAnnouncementsPage> createState() =>
      _PlacementAnnouncementsPageState();
}

class _PlacementAnnouncementsPageState
    extends State<PlacementAnnouncementsPage> {
  Future<void> _openDialog({PlacementAnnouncement? existing}) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final companyCtrl =
        TextEditingController(text: existing?.companyName ?? '');
    final deadlineCtrl = TextEditingController(text: existing?.deadline ?? '');
    bool publish = existing?.isPublished ?? true;

    final saved = await showDialog<PlacementAnnouncement>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            existing == null ? 'New Announcement' : 'Edit Announcement',
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    key: const Key('announcement_title_input'),
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Title *',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('announcement_desc_input'),
                    controller: descCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Description *',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: companyCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Associated Company (optional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: deadlineCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Deadline (YYYY-MM-DD, optional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: publish,
                    onChanged: (v) => setDialogState(() => publish = v),
                    title: const Text('Publish to Students'),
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
              key: const Key('announcement_save_button'),
              style: ElevatedButton.styleFrom(minimumSize: const Size(0, 42)),
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty ||
                    descCtrl.text.trim().isEmpty) {
                  return;
                }
                Navigator.of(context).pop(
                  PlacementAnnouncement(
                    id: existing?.id ?? '',
                    title: titleCtrl.text.trim(),
                    description: descCtrl.text.trim(),
                    companyName: companyCtrl.text.trim(),
                    deadline: deadlineCtrl.text.trim(),
                    status: publish ? 'published' : 'draft',
                    createdByUid:
                        existing?.createdByUid ?? widget.coordinatorUid,
                  ),
                );
              },
              child: const Text('Save Announcement'),
            ),
          ],
        ),
      ),
    );
    if (saved != null) {
      await widget.placementService.saveAnnouncement(saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PortalCard(
            child: PortalSectionHeader(
              title: 'Placement Announcements',
              subtitle:
                  'Published announcements appear directly inside Students’ Notifications feed.',
              trailing: ElevatedButton.icon(
                key: const Key('add_announcement_button'),
                style: ElevatedButton.styleFrom(minimumSize: const Size(0, 42)),
                onPressed: () => _openDialog(),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New Announcement'),
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (widget.announcements.isEmpty)
            const StatusBanner(
              tone: BannerTone.info,
              title: 'No announcements posted yet',
              message:
                  'Create an announcement to notify students about upcoming drives, deadlines, or schedules.',
            )
          else
            ...widget.announcements.map(
              (a) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: PortalCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              a.title,
                              style: const TextStyle(
                                color: AppColors.darkNavyBlue,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Chip(
                            backgroundColor: a.isPublished
                                ? AppColors.successGreen.withValues(alpha: 0.14)
                                : AppColors.warningAmber.withValues(alpha: 0.14),
                            side: BorderSide.none,
                            label: Text(
                              a.status.toUpperCase(),
                              style: TextStyle(
                                color: a.isPublished
                                    ? AppColors.successGreen
                                    : AppColors.warningAmber,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        a.description,
                        style: const TextStyle(
                          color: AppColors.darkNavyBlue,
                          fontSize: 13,
                        ),
                      ),
                      if (a.companyName.isNotEmpty || a.deadline.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          [
                            if (a.companyName.isNotEmpty)
                              'Company: ${a.companyName}',
                            if (a.deadline.isNotEmpty)
                              'Deadline: ${a.deadline}',
                          ].join(' • '),
                          style: const TextStyle(
                            color: AppColors.greyBlue,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 36),
                            ),
                            onPressed: () => _openDialog(existing: a),
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            label: const Text('Edit'),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.errorRed,
                              side: const BorderSide(color: AppColors.errorRed),
                              minimumSize: const Size(0, 36),
                            ),
                            onPressed: () => widget.placementService
                                .deleteAnnouncement(a.id),
                            icon: const Icon(Icons.delete_outline, size: 16),
                            label: const Text('Delete'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
