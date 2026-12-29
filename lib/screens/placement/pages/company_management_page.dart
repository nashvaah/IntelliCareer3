import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/placement_models.dart';
import '../../../services/placement_service.dart';
import '../../../widgets/status_banner.dart';
import '../../student/widgets/student_portal_widgets.dart';

class CompanyManagementPage extends StatefulWidget {
  const CompanyManagementPage({
    super.key,
    required this.placementService,
    required this.coordinatorUid,
    required this.companies,
    required this.jobs,
    required this.drives,
  });

  final PlacementService placementService;
  final String coordinatorUid;
  final List<CompanyRecord> companies;
  final List<JobOpportunity> jobs;
  final List<RecruitmentDrive> drives;

  @override
  State<CompanyManagementPage> createState() => _CompanyManagementPageState();
}

class _CompanyManagementPageState extends State<CompanyManagementPage> {
  String _search = '';
  CompanyRecord? _selectedCompany;
  String? _feedback;

  Future<void> _openCompanyDialog({CompanyRecord? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final industryCtrl = TextEditingController(text: existing?.industry ?? '');
    final websiteCtrl = TextEditingController(text: existing?.website ?? '');
    final locationCtrl = TextEditingController(text: existing?.location ?? '');
    final logoCtrl = TextEditingController(text: existing?.logoUrl ?? '');
    final contactNameCtrl =
        TextEditingController(text: existing?.contactName ?? '');
    final contactDesigCtrl =
        TextEditingController(text: existing?.contactDesignation ?? '');
    final contactEmailCtrl =
        TextEditingController(text: existing?.contactEmail ?? '');
    final contactPhoneCtrl =
        TextEditingController(text: existing?.contactPhone ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');

    final saved = await showDialog<CompanyRecord>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? 'Add Company' : 'Edit Company'),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  key: const Key('company_name_input'),
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Company Name *',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: industryCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Industry',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: websiteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Website',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: locationCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Address / Location',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: logoCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Logo URL (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: contactNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Contact Person Name',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: contactDesigCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Contact Person Designation',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: contactEmailCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Official Email',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: contactPhoneCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Phone Number',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Company Description',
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
            key: const Key('company_save_button'),
            style: ElevatedButton.styleFrom(minimumSize: const Size(0, 42)),
            onPressed: () {
              if (nameCtrl.text.trim().isEmpty) return;
              Navigator.of(context).pop(
                CompanyRecord(
                  id: existing?.id ?? '',
                  name: nameCtrl.text.trim(),
                  industry: industryCtrl.text.trim(),
                  website: websiteCtrl.text.trim(),
                  location: locationCtrl.text.trim(),
                  logoUrl: logoCtrl.text.trim(),
                  contactName: contactNameCtrl.text.trim(),
                  contactDesignation: contactDesigCtrl.text.trim(),
                  contactEmail: contactEmailCtrl.text.trim(),
                  contactPhone: contactPhoneCtrl.text.trim(),
                  description: descCtrl.text.trim(),
                  createdByUid: existing?.createdByUid ?? widget.coordinatorUid,
                ),
              );
            },
            child: const Text('Save Company'),
          ),
        ],
      ),
    );

    if (saved == null) return;
    try {
      final result = await widget.placementService.upsertCompanyByName(saved);
      if (!mounted) return;
      setState(() {
        _feedback = 'Saved company: ${result.name}';
        if (_selectedCompany?.id == result.id) _selectedCompany = result;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _feedback = 'Error saving company: $e');
    }
  }

  Future<void> _logCommunication(CompanyRecord company) async {
    final subjectCtrl = TextEditingController();
    final repCtrl = TextEditingController(text: company.contactName);
    final notesCtrl = TextEditingController();
    final followUpCtrl = TextEditingController();
    String status = 'Logged';

    final comm = await showDialog<CompanyCommunication>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Record Company Interaction'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: subjectCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Subject *',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: repCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Company Representative',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Meeting / Discussion Notes',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: followUpCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Follow-up Date (YYYY-MM-DD, optional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: status,
                    decoration: const InputDecoration(
                      labelText: 'Status',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'Logged', child: Text('Logged')),
                      DropdownMenuItem(
                        value: 'Follow-up Pending',
                        child: Text('Follow-up Pending'),
                      ),
                      DropdownMenuItem(
                        value: 'Completed',
                        child: Text('Completed'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) setDialogState(() => status = v);
                    },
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
              onPressed: () {
                if (subjectCtrl.text.trim().isEmpty) return;
                Navigator.of(context).pop(
                  CompanyCommunication(
                    id: '',
                    companyId: company.id,
                    subject: subjectCtrl.text.trim(),
                    representative: repCtrl.text.trim(),
                    notes: notesCtrl.text.trim(),
                    status: status,
                    communicationDate: DateTime.now().toUtc(),
                    followUpDate: DateTime.tryParse(followUpCtrl.text.trim()),
                    recordedByUid: widget.coordinatorUid,
                  ),
                );
              },
              child: const Text('Save Log'),
            ),
          ],
        ),
      ),
    );
    if (comm != null) {
      await widget.placementService.addCommunication(comm);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_selectedCompany != null) {
      return _buildCompanyDetail(_selectedCompany!);
    }

    final filtered = widget.companies.where((c) {
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return c.name.toLowerCase().contains(q) ||
          c.industry.toLowerCase().contains(q) ||
          c.location.toLowerCase().contains(q);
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
                  title: 'Company Management',
                  subtitle:
                      'Manage registered recruiting companies, contacts, jobs, and follow-up logs.',
                  trailing: ElevatedButton.icon(
                    key: const Key('add_company_button'),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                    ),
                    onPressed: () => _openCompanyDialog(),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add Company'),
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  onChanged: (v) => setState(() => _search = v.trim()),
                  decoration: const InputDecoration(
                    hintText: 'Search by company name, industry, or location...',
                    prefixIcon: Icon(Icons.search_rounded, size: 20),
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                if (_feedback != null) ...[
                  const SizedBox(height: 12),
                  StatusBanner(tone: BannerTone.success, message: _feedback!),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (filtered.isEmpty)
            const StatusBanner(
              tone: BannerTone.info,
              title: 'No companies found',
              message:
                  'Add a company manually or save one via the Recruitment Email Analyzer.',
            )
          else
            ...filtered.map((company) {
              final jobCount =
                  widget.jobs.where((j) => j.companyId == company.id).length;
              final driveCount =
                  widget.drives.where((d) => d.companyId == company.id).length;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: PortalCard(
                  onTap: () => setState(() => _selectedCompany = company),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: AppColors.lightBlue,
                        backgroundImage: company.logoUrl.isNotEmpty
                            ? NetworkImage(company.logoUrl)
                            : null,
                        child: company.logoUrl.isEmpty
                            ? Text(
                                company.name.isNotEmpty
                                    ? company.name[0].toUpperCase()
                                    : 'C',
                                style: const TextStyle(
                                  color: AppColors.darkNavyBlue,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            : null,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              company.name,
                              style: const TextStyle(
                                color: AppColors.darkNavyBlue,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              [
                                if (company.industry.isNotEmpty)
                                  company.industry,
                                if (company.location.isNotEmpty)
                                  company.location,
                                if (company.contactEmail.isNotEmpty)
                                  company.contactEmail,
                              ].join(' • '),
                              style: const TextStyle(
                                color: AppColors.greyBlue,
                                fontSize: 12.5,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '$jobCount job(s) • $driveCount recruitment drive(s)',
                              style: const TextStyle(
                                color: AppColors.brightCyanBlue,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.greyBlue,
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildCompanyDetail(CompanyRecord company) {
    final companyJobs =
        widget.jobs.where((j) => j.companyId == company.id).toList();
    final companyDrives =
        widget.drives.where((d) => d.companyId == company.id).toList();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 10,
            runSpacing: 8,
            children: [
              TextButton.icon(
                onPressed: () => setState(() => _selectedCompany = null),
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: const Text('Back to Companies'),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                onPressed: () => _openCompanyDialog(existing: company),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Edit Company'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  company.name,
                  style: const TextStyle(
                    color: AppColors.darkNavyBlue,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  company.description.isNotEmpty
                      ? company.description
                      : 'No company overview added yet.',
                  style: const TextStyle(color: AppColors.greyBlue, fontSize: 13),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    if (company.industry.isNotEmpty)
                      Text('Industry: ${company.industry}'),
                    if (company.website.isNotEmpty)
                      Text('Website: ${company.website}'),
                    if (company.location.isNotEmpty)
                      Text('Location: ${company.location}'),
                    if (company.contactName.isNotEmpty)
                      Text(
                        'Contact: ${company.contactName}${company.contactDesignation.isNotEmpty ? " (${company.contactDesignation})" : ""}',
                      ),
                    if (company.contactEmail.isNotEmpty)
                      Text('Email: ${company.contactEmail}'),
                    if (company.contactPhone.isNotEmpty)
                      Text('Phone: ${company.contactPhone}'),
                  ],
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
                  title: 'Associated Job Roles & Recruitment History',
                ),
                const SizedBox(height: 10),
                if (companyJobs.isEmpty)
                  const Text(
                    'No job opportunities linked to this company yet.',
                    style: TextStyle(color: AppColors.greyBlue, fontSize: 13),
                  )
                else
                  ...companyJobs.map(
                    (j) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        '• ${j.title} (${j.status}) — ${j.salary.isNotEmpty ? j.salary : "CTC not specified"}',
                        style: const TextStyle(
                          color: AppColors.darkNavyBlue,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                if (companyDrives.isNotEmpty) ...[
                  const Divider(height: 20),
                  ...companyDrives.map(
                    (d) => Text(
                      'Drive: ${d.jobTitle} • Status: ${d.status} • Stage: ${d.currentStage}',
                      style: const TextStyle(
                        color: AppColors.greyBlue,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          PortalCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PortalSectionHeader(
                  title: 'Communication & Follow-up Log',
                  subtitle:
                      'Records manual notes of interactions (does not send external emails).',
                  trailing: OutlinedButton.icon(
                    style:
                        OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                    onPressed: () => _logCommunication(company),
                    icon: const Icon(Icons.note_add_outlined, size: 18),
                    label: const Text('Record Note'),
                  ),
                ),
                const SizedBox(height: 10),
                StreamBuilder<List<CompanyCommunication>>(
                  stream: widget.placementService
                      .watchCompanyCommunications(company.id),
                  builder: (context, snapshot) {
                    final items = snapshot.data ?? const [];
                    if (items.isEmpty) {
                      return const Text(
                        'No communication logs recorded yet.',
                        style: TextStyle(
                          color: AppColors.greyBlue,
                          fontSize: 13,
                        ),
                      );
                    }
                    return Column(
                      children: items
                          .map(
                            (c) => Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppColors.offWhite,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.softBlue),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${c.subject} (${c.status})',
                                    style: const TextStyle(
                                      color: AppColors.darkNavyBlue,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  if (c.representative.isNotEmpty)
                                    Text(
                                      'Rep: ${c.representative}',
                                      style: const TextStyle(
                                        color: AppColors.greyBlue,
                                        fontSize: 12,
                                      ),
                                    ),
                                  if (c.notes.isNotEmpty)
                                    Text(
                                      c.notes,
                                      style: const TextStyle(
                                        color: AppColors.darkNavyBlue,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
