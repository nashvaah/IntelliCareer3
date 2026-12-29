import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/placement_models.dart';
import '../../../models/student_profile.dart';
import '../../../models/user_profile.dart';
import '../../../widgets/status_banner.dart';
import '../../student/widgets/student_portal_widgets.dart';

class EligibilityMatchingPage extends StatefulWidget {
  const EligibilityMatchingPage({
    super.key,
    required this.jobs,
    required this.students,
    required this.profilesByUid,
    this.initialJob,
  });

  final List<JobOpportunity> jobs;
  final List<UserProfile> students;
  final Map<String, StudentProfile> profilesByUid;
  final JobOpportunity? initialJob;

  @override
  State<EligibilityMatchingPage> createState() =>
      _EligibilityMatchingPageState();
}

class _EligibilityMatchingPageState extends State<EligibilityMatchingPage> {
  String? _selectedJobId;
  EligibilityCategory _selectedCategory = EligibilityCategory.eligible;

  @override
  void initState() {
    super.initState();
    _selectedJobId = widget.initialJob?.id ??
        (widget.jobs.isNotEmpty ? widget.jobs.first.id : null);
  }

  @override
  void didUpdateWidget(covariant EligibilityMatchingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialJob != null &&
        widget.initialJob!.id != oldWidget.initialJob?.id) {
      _selectedJobId = widget.initialJob!.id;
    } else if (_selectedJobId == null && widget.jobs.isNotEmpty) {
      _selectedJobId = widget.jobs.first.id;
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedJob = widget.jobs
        .where((j) => j.id == _selectedJobId)
        .firstOrNull;

    final evaluations = selectedJob == null
        ? <EligibilityEvaluation>[]
        : widget.students.map((s) {
            final p =
                widget.profilesByUid[s.uid] ?? StudentProfile.fromUserProfile(s);
            return evaluateStudentEligibility(
              job: selectedJob,
              student: s,
              profile: p,
            );
          }).toList();

    final eligible = evaluations
        .where((e) => e.category == EligibilityCategory.eligible)
        .toList();
    final potential = evaluations
        .where((e) => e.category == EligibilityCategory.potentiallyEligible)
        .toList();
    final notEligible = evaluations
        .where((e) => e.category == EligibilityCategory.notEligible)
        .toList();

    final displayed = switch (_selectedCategory) {
      EligibilityCategory.eligible => eligible,
      EligibilityCategory.potentiallyEligible => potential,
      EligibilityCategory.notEligible => notEligible,
    };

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
                  title: 'Company-Specific Student Eligibility Matching',
                  subtitle:
                      'Automatically groups students into Eligible, Potentially Eligible (needs verification), and Not Eligible without auto-rejecting missing profiles or changing placement status.',
                ),
                const SizedBox(height: 14),
                if (widget.jobs.isEmpty)
                  const StatusBanner(
                    tone: BannerTone.info,
                    message:
                        'Add a job opportunity first to evaluate student eligibility.',
                  )
                else ...[
                  DropdownButtonFormField<String>(
                    initialValue: selectedJob?.id,
                    decoration: const InputDecoration(
                      labelText: 'Select Job Opportunity',
                      border: OutlineInputBorder(),
                    ),
                    items: widget.jobs
                        .map(
                          (j) => DropdownMenuItem(
                            value: j.id,
                            child: Text('${j.companyName} — ${j.title}'),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => _selectedJobId = v),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text('Eligible (${eligible.length})'),
                        selected:
                            _selectedCategory == EligibilityCategory.eligible,
                        onSelected: (_) => setState(
                          () => _selectedCategory = EligibilityCategory.eligible,
                        ),
                      ),
                      ChoiceChip(
                        label: Text('Potentially Eligible (${potential.length})'),
                        selected: _selectedCategory ==
                            EligibilityCategory.potentiallyEligible,
                        onSelected: (_) => setState(
                          () => _selectedCategory =
                              EligibilityCategory.potentiallyEligible,
                        ),
                      ),
                      ChoiceChip(
                        label: Text('Not Eligible (${notEligible.length})'),
                        selected: _selectedCategory ==
                            EligibilityCategory.notEligible,
                        onSelected: (_) => setState(
                          () => _selectedCategory =
                              EligibilityCategory.notEligible,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (selectedJob != null) ...[
            const SizedBox(height: 16),
            if (displayed.isEmpty)
              StatusBanner(
                tone: BannerTone.info,
                message:
                    'No students fall under "${_selectedCategory.label}" for this job.',
              )
            else
              ...displayed.map(
                (eval) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: PortalCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                eval.student.name,
                                style: const TextStyle(
                                  color: AppColors.darkNavyBlue,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                            Text(
                              eval.category.label,
                              style: TextStyle(
                                color: switch (eval.category) {
                                  EligibilityCategory.eligible =>
                                    AppColors.successGreen,
                                  EligibilityCategory.potentiallyEligible =>
                                    AppColors.warningAmber,
                                  EligibilityCategory.notEligible =>
                                    AppColors.errorRed,
                                },
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '${eval.student.email} • ${eval.profile.department.isNotEmpty ? eval.profile.department : "Dept missing"} • CGPA: ${(eval.profile.cgpa ?? eval.student.cgpa)?.toStringAsFixed(2) ?? "N/A"}',
                          style: const TextStyle(
                            color: AppColors.greyBlue,
                            fontSize: 12.5,
                          ),
                        ),
                        if (eval.matchedReasons.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Matched: ${eval.matchedReasons.join("; ")}',
                            style: const TextStyle(
                              color: AppColors.successGreen,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                        if (eval.missingInfo.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Needs verification: ${eval.missingInfo.join("; ")}',
                            style: const TextStyle(
                              color: AppColors.warningAmber,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                        if (eval.unmetCriteria.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Unmet criteria: ${eval.unmetCriteria.join("; ")}',
                            style: const TextStyle(
                              color: AppColors.errorRed,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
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
