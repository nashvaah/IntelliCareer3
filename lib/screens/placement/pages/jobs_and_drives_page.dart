import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/placement_models.dart';
import '../../../services/placement_service.dart';
import '../../../widgets/status_banner.dart';
import '../../student/widgets/student_portal_widgets.dart';

class JobsAndDrivesPage extends StatefulWidget {
  const JobsAndDrivesPage({
    super.key,
    required this.placementService,
    required this.coordinatorUid,
    required this.companies,
    required this.jobs,
    required this.drives,
    required this.onCheckEligibility,
  });

  final PlacementService placementService;
  final String coordinatorUid;
  final List<CompanyRecord> companies;
  final List<JobOpportunity> jobs;
  final List<RecruitmentDrive> drives;
  final ValueChanged<JobOpportunity> onCheckEligibility;

  @override
  State<JobsAndDrivesPage> createState() => _JobsAndDrivesPageState();
}

class _JobsAndDrivesPageState extends State<JobsAndDrivesPage> {
  int _tab = 0; // 0 = Jobs, 1 = Drives
  String _search = '';
  String _statusFilter = 'all';
  String? _feedback;

  Future<void> _openJobDialog({JobOpportunity? existing}) async {
    if (widget.companies.isEmpty && existing == null) {
      setState(
        () => _feedback =
            'Please add at least one company before creating a job opportunity.',
      );
      return;
    }

    String companyId = existing?.companyId ?? widget.companies.first.id;
    String companyName = existing?.companyName ?? widget.companies.first.name;
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final locationCtrl = TextEditingController(text: existing?.location ?? '');
    final salaryCtrl = TextEditingController(text: existing?.salary ?? '');
    final skillsCtrl = TextEditingController(
      text: existing?.requiredSkills.join(', ') ?? '',
    );
    final deptsCtrl = TextEditingController(
      text: existing?.eligibleDepartments.join(', ') ?? '',
    );
    final batchesCtrl = TextEditingController(
      text: existing?.eligibleBatches.join(', ') ?? '',
    );
    final minCgpaCtrl = TextEditingController(
      text: existing?.minCgpa?.toString() ?? '',
    );
    final deadlineCtrl = TextEditingController(
      text: existing?.applicationDeadline ?? '',
    );
    final descCtrl = TextEditingController(text: existing?.description ?? '');

    final saved = await showDialog<JobOpportunity>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Job Opportunity' : 'Edit Job'),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: widget.companies.any((c) => c.id == companyId)
                        ? companyId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Company *',
                      border: OutlineInputBorder(),
                    ),
                    items: widget.companies
                        .map(
                          (c) => DropdownMenuItem(
                            value: c.id,
                            child: Text(c.name),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v == null) return;
                      final found =
                          widget.companies.firstWhere((c) => c.id == v);
                      setDialogState(() {
                        companyId = found.id;
                        companyName = found.name;
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('job_title_input'),
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Job Title *',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: locationCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Job Location',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: salaryCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Salary / CTC',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: skillsCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Required Skills (comma-separated)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: deptsCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Eligible Departments (comma-separated)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: batchesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Eligible Batches (comma-separated)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: minCgpaCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Minimum CGPA',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: deadlineCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Application Deadline (YYYY-MM-DD)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Job Description',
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
              key: const Key('job_save_button'),
              style: ElevatedButton.styleFrom(minimumSize: const Size(0, 42)),
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty) return;
                List<String> split(String raw) => raw
                    .split(',')
                    .map((e) => e.trim())
                    .where((e) => e.isNotEmpty)
                    .toList();
                Navigator.of(context).pop(
                  JobOpportunity(
                    id: existing?.id ?? '',
                    companyId: companyId,
                    companyName: companyName,
                    title: titleCtrl.text.trim(),
                    location: locationCtrl.text.trim(),
                    salary: salaryCtrl.text.trim(),
                    requiredSkills: split(skillsCtrl.text),
                    eligibleDepartments: split(deptsCtrl.text),
                    eligibleBatches: split(batchesCtrl.text),
                    minCgpa: double.tryParse(minCgpaCtrl.text.trim()),
                    applicationDeadline: deadlineCtrl.text.trim(),
                    description: descCtrl.text.trim(),
                    status: existing?.status ?? 'draft',
                    createdByUid:
                        existing?.createdByUid ?? widget.coordinatorUid,
                  ),
                );
              },
              child: const Text('Save Job'),
            ),
          ],
        ),
      ),
    );

    if (saved == null) return;
    final created = await widget.placementService.saveJob(saved);
    if (existing == null) {
      await widget.placementService.saveDrive(
        RecruitmentDrive(
          id: '',
          companyId: created.companyId,
          companyName: created.companyName,
          jobId: created.id,
          jobTitle: created.title,
          applicationDeadline: created.applicationDeadline,
          status: 'Draft',
          createdByUid: widget.coordinatorUid,
        ),
      );
    }
    if (!mounted) return;
    setState(() => _feedback = 'Saved job opportunity: ${created.title}');
  }

  Future<void> _updateDriveDialog(RecruitmentDrive drive) async {
    String status = recruitmentDriveStatuses.contains(drive.status)
        ? drive.status
        : 'Draft';
    String stage = drive.selectionStages.contains(drive.currentStage)
        ? drive.currentStage
        : drive.selectionStages.first;
    final dateCtrl = TextEditingController(text: drive.recruitmentDate);
    final deadlineCtrl = TextEditingController(text: drive.applicationDeadline);

    final updated = await showDialog<RecruitmentDrive>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Update Drive — ${drive.companyName}'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: status,
                    decoration: const InputDecoration(
                      labelText: 'Recruitment Status',
                      border: OutlineInputBorder(),
                    ),
                    items: recruitmentDriveStatuses
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => status = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: stage,
                    decoration: const InputDecoration(
                      labelText: 'Current Selection Stage',
                      border: OutlineInputBorder(),
                    ),
                    items: drive.selectionStages
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => stage = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: dateCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Recruitment Date (YYYY-MM-DD)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: deadlineCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Application Deadline (YYYY-MM-DD)',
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
              style: ElevatedButton.styleFrom(minimumSize: const Size(0, 42)),
              onPressed: () => Navigator.of(context).pop(
                RecruitmentDrive(
                  id: drive.id,
                  companyId: drive.companyId,
                  companyName: drive.companyName,
                  jobId: drive.jobId,
                  jobTitle: drive.jobTitle,
                  recruitmentDate: dateCtrl.text.trim(),
                  applicationDeadline: deadlineCtrl.text.trim(),
                  selectionStages: drive.selectionStages,
                  currentStage: stage,
                  status: status,
                  eligibleStudentCount: drive.eligibleStudentCount,
                  notes: drive.notes,
                  createdByUid: drive.createdByUid,
                ),
              ),
              child: const Text('Save Drive'),
            ),
          ],
        ),
      ),
    );
    if (updated != null) {
      await widget.placementService.saveDrive(updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    final filteredJobs = widget.jobs.where((j) {
      if (_statusFilter != 'all' && j.status != _statusFilter) return false;
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return j.title.toLowerCase().contains(q) ||
          j.companyName.toLowerCase().contains(q) ||
          j.location.toLowerCase().contains(q);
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
                  title: 'Jobs & Recruitment Drives',
                  subtitle:
                      'Create, review, publish opportunities and manage multi-stage recruitment drives.',
                  trailing: ElevatedButton.icon(
                    key: const Key('add_job_button'),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                    ),
                    onPressed: () => _openJobDialog(),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add Job'),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text('Job Opportunities (${widget.jobs.length})'),
                      selected: _tab == 0,
                      onSelected: (_) => setState(() => _tab = 0),
                    ),
                    ChoiceChip(
                      label: Text('Recruitment Drives (${widget.drives.length})'),
                      selected: _tab == 1,
                      onSelected: (_) => setState(() => _tab = 1),
                    ),
                  ],
                ),
                if (_tab == 0) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      SizedBox(
                        width: 280,
                        child: TextField(
                          onChanged: (v) => setState(() => _search = v.trim()),
                          decoration: const InputDecoration(
                            hintText: 'Search jobs or companies...',
                            prefixIcon: Icon(Icons.search_rounded, size: 18),
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                        ),
                      ),
                      DropdownButton<String>(
                        value: _statusFilter,
                        items: const [
                          DropdownMenuItem(value: 'all', child: Text('All')),
                          DropdownMenuItem(
                            value: 'draft',
                            child: Text('Draft'),
                          ),
                          DropdownMenuItem(
                            value: 'published',
                            child: Text('Published'),
                          ),
                          DropdownMenuItem(
                            value: 'unpublished',
                            child: Text('Unpublished'),
                          ),
                          DropdownMenuItem(
                            value: 'closed',
                            child: Text('Closed'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _statusFilter = v);
                        },
                      ),
                    ],
                  ),
                ],
                if (_feedback != null) ...[
                  const SizedBox(height: 12),
                  StatusBanner(tone: BannerTone.info, message: _feedback!),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_tab == 0) ...[
            if (filteredJobs.isEmpty)
              const StatusBanner(
                tone: BannerTone.info,
                title: 'No job opportunities found',
                message:
                    'Add a job opportunity or save one from the Recruitment Email Analyzer.',
              )
            else
              ...filteredJobs.map((job) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: PortalCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 6,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  job.title,
                                  style: const TextStyle(
                                    color: AppColors.darkNavyBlue,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  job.companyName,
                                  style: const TextStyle(
                                    color: AppColors.brightCyanBlue,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            Chip(
                              backgroundColor: job.isPublished
                                  ? AppColors.successGreen
                                      .withValues(alpha: 0.14)
                                  : AppColors.warningAmber
                                      .withValues(alpha: 0.14),
                              side: BorderSide.none,
                              label: Text(
                                job.status.toUpperCase(),
                                style: TextStyle(
                                  color: job.isPublished
                                      ? AppColors.successGreen
                                      : AppColors.warningAmber,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 16,
                          runSpacing: 6,
                          children: [
                            if (job.location.isNotEmpty)
                              Text('Location: ${job.location}'),
                            if (job.salary.isNotEmpty)
                              Text('CTC: ${job.salary}'),
                            if (job.minCgpa != null)
                              Text('Min CGPA: ${job.minCgpa}'),
                            if (job.applicationDeadline.isNotEmpty)
                              Text('Deadline: ${job.applicationDeadline}'),
                          ],
                        ),
                        if (job.requiredSkills.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: job.requiredSkills
                                .map(
                                  (s) => Chip(
                                    label: Text(s),
                                    backgroundColor: AppColors.lightBlue,
                                    side: BorderSide.none,
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 38),
                              ),
                              onPressed: () => _openJobDialog(existing: job),
                              icon: const Icon(Icons.edit_outlined, size: 16),
                              label: const Text('Edit'),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 38),
                              ),
                              onPressed: () => widget.onCheckEligibility(job),
                              icon: const Icon(
                                Icons.fact_check_outlined,
                                size: 16,
                              ),
                              label: const Text('Eligibility'),
                            ),
                            ElevatedButton.icon(
                              key: Key('toggle_publish_job_${job.id}'),
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(0, 38),
                                backgroundColor: job.isPublished
                                    ? AppColors.warningAmber
                                    : AppColors.successGreen,
                              ),
                              onPressed: () async {
                                await widget.placementService.setJobStatus(
                                  job.id,
                                  job.isPublished ? 'unpublished' : 'published',
                                );
                              },
                              icon: Icon(
                                job.isPublished
                                    ? Icons.visibility_off_outlined
                                    : Icons.publish_rounded,
                                size: 16,
                              ),
                              label: Text(
                                job.isPublished ? 'Unpublish' : 'Publish',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ] else ...[
            if (widget.drives.isEmpty)
              const StatusBanner(
                tone: BannerTone.info,
                title: 'No recruitment drives yet',
                message:
                    'Drives are created automatically when jobs are added or saved from analyzed recruitment emails.',
              )
            else
              ...widget.drives.map(
                (drive) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: PortalCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${drive.companyName} — ${drive.jobTitle}',
                                style: const TextStyle(
                                  color: AppColors.darkNavyBlue,
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 36),
                              ),
                              onPressed: () => _updateDriveDialog(drive),
                              child: const Text('Update Stage'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Status: ${drive.status} • Current Stage: ${drive.currentStage}',
                          style: const TextStyle(
                            color: AppColors.brightCyanBlue,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        if (drive.applicationDeadline.isNotEmpty ||
                            drive.recruitmentDate.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Deadline: ${drive.applicationDeadline.isNotEmpty ? drive.applicationDeadline : "Not specified"} • Drive Date: ${drive.recruitmentDate.isNotEmpty ? drive.recruitmentDate : "Not specified"}',
                            style: const TextStyle(
                              color: AppColors.greyBlue,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: drive.selectionStages.map((stage) {
                            final isCurrent = stage == drive.currentStage;
                            return Chip(
                              backgroundColor: isCurrent
                                  ? AppColors.darkNavyBlue
                                  : AppColors.lightBlue,
                              side: BorderSide.none,
                              label: Text(
                                stage,
                                style: TextStyle(
                                  color: isCurrent
                                      ? AppColors.white
                                      : AppColors.darkNavyBlue,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
