import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/placement_models.dart';
import '../../../services/placement_service.dart';
import '../../../services/recruitment_email_analyzer_service.dart';
import '../../../widgets/status_banner.dart';
import '../../student/widgets/student_portal_widgets.dart';

class RecruitmentEmailAnalyzerPage extends StatefulWidget {
  const RecruitmentEmailAnalyzerPage({
    super.key,
    required this.placementService,
    required this.analyzerService,
    required this.coordinatorUid,
    required this.onSaved,
  });

  final PlacementService placementService;
  final RecruitmentEmailAnalyzerService analyzerService;
  final String coordinatorUid;
  final VoidCallback onSaved;

  @override
  State<RecruitmentEmailAnalyzerPage> createState() =>
      _RecruitmentEmailAnalyzerPageState();
}

class _RecruitmentEmailAnalyzerPageState
    extends State<RecruitmentEmailAnalyzerPage> {
  final _emailCtrl = TextEditingController();
  bool _isAnalyzing = false;
  bool _isSaving = false;
  bool _publishImmediately = false;
  String? _statusMessage;
  bool _statusIsError = false;
  ExtractedRecruitmentData? _extracted;

  // Editable review controllers.
  final _companyCtrl = TextEditingController();
  final _websiteCtrl = TextEditingController();
  final _contactEmailCtrl = TextEditingController();
  final _contactPhoneCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _typeCtrl = TextEditingController();
  final _vacanciesCtrl = TextEditingController();
  final _salaryCtrl = TextEditingController();
  final _skillsCtrl = TextEditingController();
  final _experienceCtrl = TextEditingController();
  final _departmentsCtrl = TextEditingController();
  final _degreeCtrl = TextEditingController();
  final _minCgpaCtrl = TextEditingController();
  final _batchesCtrl = TextEditingController();
  final _backlogsCtrl = TextEditingController();
  final _otherEligCtrl = TextEditingController();
  final _deadlineCtrl = TextEditingController();
  final _driveDateCtrl = TextEditingController();
  final _selectionCtrl = TextEditingController();
  final _onlineTestCtrl = TextEditingController();
  final _techInterviewCtrl = TextEditingController();
  final _hrInterviewCtrl = TextEditingController();
  final _summaryCtrl = TextEditingController();

  @override
  void dispose() {
    for (final c in [
      _emailCtrl,
      _companyCtrl,
      _websiteCtrl,
      _contactEmailCtrl,
      _contactPhoneCtrl,
      _titleCtrl,
      _descCtrl,
      _locationCtrl,
      _typeCtrl,
      _vacanciesCtrl,
      _salaryCtrl,
      _skillsCtrl,
      _experienceCtrl,
      _departmentsCtrl,
      _degreeCtrl,
      _minCgpaCtrl,
      _batchesCtrl,
      _backlogsCtrl,
      _otherEligCtrl,
      _deadlineCtrl,
      _driveDateCtrl,
      _selectionCtrl,
      _onlineTestCtrl,
      _techInterviewCtrl,
      _hrInterviewCtrl,
      _summaryCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _populateReviewFields(ExtractedRecruitmentData data) {
    _companyCtrl.text = data.companyName;
    _websiteCtrl.text = data.companyWebsite;
    _contactEmailCtrl.text = data.contactEmail;
    _contactPhoneCtrl.text = data.contactPhone;
    _titleCtrl.text = data.jobTitle;
    _descCtrl.text = data.jobDescription;
    _locationCtrl.text = data.jobLocation;
    _typeCtrl.text = data.employmentType;
    _vacanciesCtrl.text = data.vacancies;
    _salaryCtrl.text = data.salary;
    _skillsCtrl.text = data.requiredSkills.join(', ');
    _experienceCtrl.text = data.requiredExperience;
    _departmentsCtrl.text = data.eligibleDepartments.join(', ');
    _degreeCtrl.text = data.requiredDegree;
    _minCgpaCtrl.text = data.minCgpa;
    _batchesCtrl.text = data.eligibleGraduationYears.join(', ');
    _backlogsCtrl.text = data.backlogRestrictions;
    _otherEligCtrl.text = data.otherEligibility;
    _deadlineCtrl.text = data.applicationDeadline;
    _driveDateCtrl.text = data.recruitmentDate;
    _selectionCtrl.text = data.selectionProcess;
    _onlineTestCtrl.text = data.onlineAssessmentDetails;
    _techInterviewCtrl.text = data.technicalInterviewDetails;
    _hrInterviewCtrl.text = data.hrInterviewDetails;
    _summaryCtrl.text = data.recruitmentSummary;
  }

  Future<void> _analyze() async {
    final text = _emailCtrl.text.trim();
    if (text.length < 10) {
      setState(() {
        _statusMessage = 'Please paste a recruitment email (at least 10 characters).';
        _statusIsError = true;
      });
      return;
    }
    setState(() {
      _isAnalyzing = true;
      _statusMessage = null;
    });
    try {
      final result = await widget.analyzerService.analyzeEmail(text);
      if (!mounted) return;
      _populateReviewFields(result);
      setState(() {
        _extracted = result;
        _isAnalyzing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isAnalyzing = false;
        _statusMessage = 'Email analysis failed: $e';
        _statusIsError = true;
      });
    }
  }

  void _clear() {
    setState(() {
      _emailCtrl.clear();
      _extracted = null;
      _statusMessage = null;
    });
  }

  List<String> get _missingFields {
    final checks = <String, TextEditingController>{
      'Company Name': _companyCtrl,
      'Job Title': _titleCtrl,
      'Salary / CTC': _salaryCtrl,
      'Location': _locationCtrl,
      'Employment Type': _typeCtrl,
      'Vacancies': _vacanciesCtrl,
      'Required Skills': _skillsCtrl,
      'Eligible Departments': _departmentsCtrl,
      'Required Degree': _degreeCtrl,
      'Minimum CGPA': _minCgpaCtrl,
      'Eligible Batches': _batchesCtrl,
      'Backlog Restrictions': _backlogsCtrl,
      'Application Deadline': _deadlineCtrl,
      'Recruitment / Test Date': _driveDateCtrl,
      'Selection Process': _selectionCtrl,
      'Contact Email': _contactEmailCtrl,
    };
    return checks.entries
        .where((e) => _clean(e.value).isEmpty)
        .map((e) => e.key)
        .toList();
  }

  String _clean(TextEditingController c) {
    final v = c.text.trim();
    return (v.isEmpty || v.toLowerCase() == 'not specified') ? '' : v;
  }

  List<String> _split(TextEditingController c) {
    return c.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty && e.toLowerCase() != 'not specified')
        .toList();
  }

  Future<void> _saveRecruitment() async {
    final companyName = _clean(_companyCtrl);
    final jobTitle = _clean(_titleCtrl);
    if (companyName.isEmpty || jobTitle.isEmpty) {
      setState(() {
        _statusMessage =
            'Company Name and Job Title are required before saving.';
        _statusIsError = true;
      });
      return;
    }
    setState(() {
      _isSaving = true;
      _statusMessage = null;
    });
    try {
      final result = await widget.placementService.saveAnalyzedRecruitment(
        rawEmailText: _emailCtrl.text.trim(),
        extracted: ExtractedRecruitmentData(
          analysisMode: _extracted?.analysisMode ?? 'manual',
          analysisNotice: _extracted?.analysisNotice ?? '',
          companyName: companyName,
          jobTitle: jobTitle,
          recruitmentSummary: _clean(_summaryCtrl).isEmpty
              ? 'Not specified'
              : _clean(_summaryCtrl),
        ),
        companyInput: CompanyRecord(
          id: '',
          name: companyName,
          website: _clean(_websiteCtrl),
          location: _clean(_locationCtrl),
          contactEmail: _clean(_contactEmailCtrl),
          contactPhone: _clean(_contactPhoneCtrl),
          createdByUid: widget.coordinatorUid,
        ),
        jobInput: JobOpportunity(
          id: '',
          companyId: '',
          companyName: companyName,
          title: jobTitle,
          description: _clean(_descCtrl),
          location: _clean(_locationCtrl),
          employmentType:
              _clean(_typeCtrl).isEmpty ? 'Full-Time' : _clean(_typeCtrl),
          vacancies: int.tryParse(_clean(_vacanciesCtrl)),
          salary: _clean(_salaryCtrl),
          requiredQualifications: _clean(_degreeCtrl),
          requiredSkills: _split(_skillsCtrl),
          requiredExperience: _clean(_experienceCtrl),
          eligibleDepartments: _split(_departmentsCtrl),
          requiredDegree: _clean(_degreeCtrl),
          minCgpa: double.tryParse(_clean(_minCgpaCtrl)),
          eligibleBatches: _split(_batchesCtrl),
          backlogRestrictions: _clean(_backlogsCtrl),
          otherEligibility: _clean(_otherEligCtrl),
          applicationDeadline: _clean(_deadlineCtrl),
          recruitmentDate: _clean(_driveDateCtrl),
          selectionProcess: [
            if (_clean(_selectionCtrl).isNotEmpty) _clean(_selectionCtrl),
            if (_clean(_onlineTestCtrl).isNotEmpty)
              'Online Assessment: ${_clean(_onlineTestCtrl)}',
            if (_clean(_techInterviewCtrl).isNotEmpty)
              'Technical Interview: ${_clean(_techInterviewCtrl)}',
            if (_clean(_hrInterviewCtrl).isNotEmpty)
              'HR Interview: ${_clean(_hrInterviewCtrl)}',
          ].join(' | '),
          createdByUid: widget.coordinatorUid,
        ),
        createdByUid: widget.coordinatorUid,
        publishImmediately: _publishImmediately,
      );
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _statusIsError = false;
        _statusMessage = _publishImmediately
            ? 'Saved and published ${result.company.name} — ${result.job.title} (linked email, drive, and announcement).'
            : 'Saved draft for ${result.company.name} — ${result.job.title}. Review eligibility before publishing.';
      });
      widget.onSaved();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _statusIsError = true;
        _statusMessage = 'Could not save recruitment information: $e';
      });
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PortalSectionHeader(
                  title: 'Recruitment Email Analyzer',
                  subtitle:
                      'Paste a company recruitment email below to extract structured company, job, eligibility, and schedule fields. AI API keys are kept strictly on the backend.',
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const Key('email_analyzer_input'),
                  controller: _emailCtrl,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    hintText:
                        'Paste the complete recruitment email text here (Company, Job Title, CTC, Skills, Eligibility, CGPA, Deadline, Selection Process)...',
                    border: OutlineInputBorder(),
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      key: const Key('email_analyzer_analyze_button'),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: _isAnalyzing ? null : _analyze,
                      icon: _isAnalyzing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.white,
                              ),
                            )
                          : const Icon(Icons.auto_awesome_outlined, size: 18),
                      label: Text(_isAnalyzing ? 'Analyzing...' : 'Analyze Email'),
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: _isAnalyzing ? null : _clear,
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      label: const Text('Clear'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: 16),
            StatusBanner(
              key: const Key('email_analyzer_status_banner'),
              tone: _statusIsError ? BannerTone.error : BannerTone.success,
              message: _statusMessage!,
            ),
          ],
          if (_extracted != null) ...[
            const SizedBox(height: 16),
            StatusBanner(
              tone: _extracted!.analysisMode == 'llm_gemini'
                  ? BannerTone.success
                  : BannerTone.warning,
              title: _extracted!.analysisMode == 'llm_gemini'
                  ? 'AI Analysis Complete — Please Review'
                  : 'Deterministic Extraction Mode (No LLM API Active)',
              message: _extracted!.analysisNotice,
            ),
            const SizedBox(height: 16),
            PortalCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PortalSectionHeader(
                    title: 'Review & Confirm Extracted Information',
                    subtitle:
                        'Edit any incorrect or missing details. Missing fields stay "Not specified" until provided.',
                  ),
                  if (_missingFields.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.warningAmber.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppColors.warningAmber.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Missing / Not Specified Information (${_missingFields.length})',
                            style: const TextStyle(
                              color: AppColors.darkNavyBlue,
                              fontWeight: FontWeight.w700,
                              fontSize: 12.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: _missingFields
                                .map(
                                  (field) => Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.white,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: AppColors.warningAmber
                                            .withValues(alpha: 0.5),
                                      ),
                                    ),
                                    child: Text(
                                      field,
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
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  _groupTitle('Company Information'),
                  _fieldRow([
                    _tf('Company Name *', _companyCtrl,
                        key: const Key('analyzer_company_name')),
                    _tf('Website', _websiteCtrl),
                    _tf('Contact Email', _contactEmailCtrl),
                    _tf('Contact Phone', _contactPhoneCtrl),
                  ]),
                  const SizedBox(height: 14),
                  _groupTitle('Job Information'),
                  _fieldRow([
                    _tf('Job Title *', _titleCtrl,
                        key: const Key('analyzer_job_title')),
                    _tf('Location', _locationCtrl),
                    _tf('Employment Type', _typeCtrl),
                    _tf('Vacancies', _vacanciesCtrl),
                    _tf('Salary / CTC', _salaryCtrl),
                    _tf('Experience', _experienceCtrl),
                  ]),
                  const SizedBox(height: 10),
                  _tf('Required Technical Skills (comma-separated)', _skillsCtrl),
                  const SizedBox(height: 10),
                  _tf('Job Description', _descCtrl, maxLines: 3),
                  const SizedBox(height: 14),
                  _groupTitle('Eligibility Criteria'),
                  _fieldRow([
                    _tf('Eligible Departments (comma-separated)', _departmentsCtrl),
                    _tf('Required Degree', _degreeCtrl),
                    _tf('Minimum CGPA', _minCgpaCtrl),
                    _tf('Eligible Batches (comma-separated)', _batchesCtrl),
                    _tf('Backlog Restrictions', _backlogsCtrl),
                    _tf('Other Eligibility', _otherEligCtrl),
                  ]),
                  const SizedBox(height: 14),
                  _groupTitle('Recruitment Schedule & Process'),
                  _fieldRow([
                    _tf('Application Deadline', _deadlineCtrl),
                    _tf('Recruitment Date', _driveDateCtrl),
                    _tf('Selection Process', _selectionCtrl),
                    _tf('Online Assessment Details', _onlineTestCtrl),
                    _tf('Technical Interview Details', _techInterviewCtrl),
                    _tf('HR Interview Details', _hrInterviewCtrl),
                  ]),
                  const SizedBox(height: 10),
                  _tf('Recruitment Summary', _summaryCtrl, maxLines: 2),
                  const SizedBox(height: 14),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _publishImmediately,
                    onChanged: (v) => setState(() => _publishImmediately = v),
                    title: const Text(
                      'Publish immediately to Students',
                      style: TextStyle(
                        color: AppColors.darkNavyBlue,
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                    subtitle: const Text(
                      'When off, saves as Draft so you can review eligibility matching first.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    key: const Key('email_analyzer_save_button'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.successGreen,
                      foregroundColor: AppColors.white,
                      minimumSize: const Size(0, 46),
                    ),
                    onPressed: _isSaving ? null : _saveRecruitment,
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: Text(_isSaving ? 'Saving...' : 'Save Recruitment'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _groupTitle(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(
          text,
          style: const TextStyle(
            color: AppColors.darkNavyBlue,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  Widget _tf(
    String label,
    TextEditingController ctrl, {
    int maxLines = 1,
    Key? key,
  }) {
    return TextField(
      key: key,
      controller: ctrl,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
    );
  }

  Widget _fieldRow(List<Widget> children) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 700 ? 2 : 1;
        final w = (constraints.maxWidth - (cols - 1) * 12) / cols;
        return Wrap(
          spacing: 12,
          runSpacing: 10,
          children: children.map((c) => SizedBox(width: w, child: c)).toList(),
        );
      },
    );
  }
}
