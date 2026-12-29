import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../models/resume_models.dart';
import '../../../models/student_profile.dart';
import '../../../models/user_profile.dart';
import '../../../services/resume_pdf_service.dart';
import '../../../services/resume_service.dart';
import '../../../services/rule_based_resume_generator.dart';
import '../widgets/resume_preview_widget.dart';
import '../widgets/student_portal_widgets.dart';

/// Complete IntelliCareer AI Resume Builder page (FR-29 to FR-33, UC-07).
///
/// Primary construction mechanism: [RuleBasedResumeGenerator].
/// Optional AI writing & suggestion assistance: Google Gemini API via the
/// authenticated Python backend ([ResumeService]).
///
/// Never modifies the student's original `student_profiles/{uid}` record.
class ResumeBuilderPage extends StatefulWidget {
  const ResumeBuilderPage({
    super.key,
    required this.user,
    required this.profile,
    required this.isFirebaseReady,
    required this.onEditProfile,
    this.resumeService,
    this.pdfService,
    this.generator,
  });

  final UserProfile user;
  final StudentProfile profile;
  final bool isFirebaseReady;
  final VoidCallback onEditProfile;
  final ResumeService? resumeService;
  final ResumePdfService? pdfService;
  final RuleBasedResumeGenerator? generator;

  @override
  State<ResumeBuilderPage> createState() => _ResumeBuilderPageState();
}

class _ResumeBuilderPageState extends State<ResumeBuilderPage> {
  late final RuleBasedResumeGenerator _generator;
  late final ResumeService _resumeService;
  late final ResumePdfService _pdfService;

  late ResumeContent _content;
  ResumeTemplate _template = ResumeTemplate.classicProfessional;
  List<ResumeSuggestion> _suggestions = [];
  List<ResumeRecord> _savedResumes = [];

  String? _activeResumeId;
  DateTime? _activeCreatedAt;

  bool _isLoadingSaved = false;
  String? _savedResumesError;
  bool _isSaving = false;
  bool _isDownloadingPdf = false;
  bool _isRunningAi = false;
  bool _hasUnsavedChanges = false;
  bool _lastIsWide = true;

  String? _statusMessage;
  bool _statusIsError = false;
  String? _aiErrorMessage;

  // Tracks a failed cloud PDF backup so the student can retry WITHOUT
  // creating a duplicate Firestore resume record.
  String? _pdfBackupWarning;
  ResumeRecord? _pendingBackupRecord;
  Uint8List? _pendingBackupPdfBytes;
  bool _isRetryingPdfBackup = false;

  // Compact/tablet active tab: 0 = Edit, 1 = AI Assist, 2 = Preview
  int _compactTab = 0;
  // Wide desktop left-pane tab: 0 = Edit, 1 = AI Assist
  int _desktopLeftTab = 0;

  late final TextEditingController _resumeTitleCtrl;
  late final TextEditingController _fullNameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _locationCtrl;
  late final TextEditingController _linkedinCtrl;
  late final TextEditingController _githubCtrl;
  late final TextEditingController _portfolioCtrl;
  late final TextEditingController _summaryCtrl;
  late final TextEditingController _langInputCtrl;
  late final TextEditingController _frameworkInputCtrl;
  late final TextEditingController _otherSkillInputCtrl;

  @override
  void initState() {
    super.initState();
    _generator = widget.generator ?? RuleBasedResumeGenerator();
    _resumeService = widget.resumeService ??
        ResumeService(isFirebaseReady: widget.isFirebaseReady);
    _pdfService = widget.pdfService ?? const ResumePdfService();

    _content = _generator.generate(widget.profile);
    _initControllersFromContent(_content);
    _loadSavedResumes();
  }

  @override
  void didUpdateWidget(covariant ResumeBuilderPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_hasUnsavedChanges &&
        _activeResumeId == null &&
        oldWidget.profile != widget.profile) {
      final regenerated = _generator.generate(widget.profile);
      _content = regenerated;
      _syncControllersFromContent(regenerated);
    }
  }

  void _initControllersFromContent(ResumeContent c) {
    _resumeTitleCtrl = TextEditingController(text: c.title);
    _fullNameCtrl = TextEditingController(text: c.personalInfo.fullName);
    _emailCtrl = TextEditingController(text: c.personalInfo.email);
    _phoneCtrl = TextEditingController(text: c.personalInfo.phoneNumber);
    _locationCtrl = TextEditingController(text: c.personalInfo.location);
    _linkedinCtrl = TextEditingController(text: c.personalInfo.linkedinUrl);
    _githubCtrl = TextEditingController(text: c.personalInfo.githubUrl);
    _portfolioCtrl = TextEditingController(text: c.personalInfo.portfolioUrl);
    _summaryCtrl = TextEditingController(text: c.professionalSummary);
    _langInputCtrl = TextEditingController();
    _frameworkInputCtrl = TextEditingController();
    _otherSkillInputCtrl = TextEditingController();
  }

  void _syncControllersFromContent(ResumeContent c) {
    _resumeTitleCtrl.text = c.title;
    _fullNameCtrl.text = c.personalInfo.fullName;
    _emailCtrl.text = c.personalInfo.email;
    _phoneCtrl.text = c.personalInfo.phoneNumber;
    _locationCtrl.text = c.personalInfo.location;
    _linkedinCtrl.text = c.personalInfo.linkedinUrl;
    _githubCtrl.text = c.personalInfo.githubUrl;
    _portfolioCtrl.text = c.personalInfo.portfolioUrl;
    _summaryCtrl.text = c.professionalSummary;
  }

  @override
  void dispose() {
    _resumeTitleCtrl.dispose();
    _fullNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _locationCtrl.dispose();
    _linkedinCtrl.dispose();
    _githubCtrl.dispose();
    _portfolioCtrl.dispose();
    _summaryCtrl.dispose();
    _langInputCtrl.dispose();
    _frameworkInputCtrl.dispose();
    _otherSkillInputCtrl.dispose();
    super.dispose();
  }

  void _setBanner(String message, {bool isError = false}) {
    setState(() {
      _statusMessage = message;
      _statusIsError = isError;
    });
  }

  void _updateContent(ResumeContent next, {bool markDirty = true}) {
    final rebuilt = _generator.rebuildFromEditedContent(next);
    setState(() {
      _content = rebuilt;
      if (markDirty) _hasUnsavedChanges = true;
    });
  }

  void _applyPersonalFieldsFromControllers() {
    final updated = _content.copyWith(
      title: _resumeTitleCtrl.text,
      personalInfo: _content.personalInfo.copyWith(
        fullName: _fullNameCtrl.text,
        email: _emailCtrl.text,
        phoneNumber: _phoneCtrl.text,
        location: _locationCtrl.text,
        linkedinUrl: _linkedinCtrl.text,
        githubUrl: _githubCtrl.text,
        portfolioUrl: _portfolioCtrl.text,
      ),
      professionalSummary: _summaryCtrl.text,
    );
    _updateContent(updated);
  }

  Future<void> _loadSavedResumes() async {
    if (!widget.isFirebaseReady) return;
    setState(() {
      _isLoadingSaved = true;
      _savedResumesError = null;
    });
    try {
      final records = await _resumeService.loadUserResumes(widget.user.uid);
      if (!mounted) return;
      setState(() {
        _savedResumes = records;
        _isLoadingSaved = false;
        _savedResumesError = null;
      });
    } on ResumeServiceException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingSaved = false;
        _savedResumesError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingSaved = false;
        _savedResumesError =
            'Could not load saved resumes right now. Please tap Retry.';
      });
    }
  }

  void _createNewResumeFromProfile() {
    final generated = _generator.generate(widget.profile);
    setState(() {
      _activeResumeId = null;
      _activeCreatedAt = null;
      _content = generated;
      _template = ResumeTemplate.classicProfessional;
      _suggestions = [];
      _aiErrorMessage = null;
      _hasUnsavedChanges = true;
      _syncControllersFromContent(generated);
      // On narrow/mobile layouts, immediately show the formatted resume document.
      if (!_lastIsWide) {
        _compactTab = 2;
      }
      _statusMessage =
          'Created a new resume draft using the Rule-Based Resume Generation Algorithm from your student profile.';
      _statusIsError = false;
    });
  }

  void _syncLatestProfileData() {
    // Re-runs the rule-based algorithm from the authenticated student's profile
    // while keeping resume-only extras (links, location, certifications, training).
    final primaryEdu =
        _content.education.isNotEmpty ? _content.education.first : null;
    final extraEdu = _content.education.length > 1
        ? _content.education.sublist(1)
        : const <ResumeEducationEntry>[];

    final regenerated = _generator.generate(
      widget.profile,
      extras: ResumeExtras(
        title: _resumeTitleCtrl.text.trim(),
        location: _locationCtrl.text.trim(),
        linkedinUrl: _linkedinCtrl.text.trim(),
        githubUrl: _githubCtrl.text.trim(),
        portfolioUrl: _portfolioCtrl.text.trim(),
        degree: primaryEdu?.degree ?? '',
        institution: primaryEdu?.institution ?? '',
        educationHighlights: primaryEdu?.highlights ?? '',
        professionalSummary: _summaryCtrl.text.trim(),
        programmingLanguages: _content.technicalSkills.programmingLanguages,
        certifications: _content.certifications,
        trainingWorkshops: _content.training,
        additionalEducation: extraEdu,
      ),
      sectionOrder: _content.sectionOrder,
    );

    setState(() {
      _content = regenerated;
      _syncControllersFromContent(regenerated);
      _hasUnsavedChanges = true;
      _statusMessage =
          'Synced latest profile data through the rule-based algorithm without changing your original profile.';
      _statusIsError = false;
    });
  }

  void _loadResumeRecord(ResumeRecord record, {bool openPreview = false}) {
    final rebuilt = _generator.rebuildFromEditedContent(record.resumeContent);
    setState(() {
      _activeResumeId = record.resumeId;
      _activeCreatedAt = record.createdAt;
      _template = record.template;
      _content = rebuilt;
      _suggestions = List<ResumeSuggestion>.from(record.improvementSuggestions);
      _syncControllersFromContent(rebuilt);
      _hasUnsavedChanges = false;
      _aiErrorMessage = null;
      if (!_lastIsWide) {
        _compactTab = openPreview ? 2 : 0;
      } else if (!openPreview) {
        _desktopLeftTab = 0;
      }
      _statusMessage = 'Loaded "${rebuilt.title}".';
      _statusIsError = false;
    });
  }

  Future<void> _downloadSavedResumePdf(ResumeRecord record) async {
    if (_isDownloadingPdf) return;
    setState(() => _isDownloadingPdf = true);
    try {
      final storedBytes = await _resumeService.downloadSavedPdfBytes(record);
      await _pdfService.downloadPdf(
        record.resumeContent,
        template: record.template,
        prebuiltBytes: storedBytes,
      );
      if (!mounted) return;
      setState(() => _isDownloadingPdf = false);
      _setBanner(
        'PDF generated (${ResumePdfService.buildFileName(record.resumeContent)}).',
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isDownloadingPdf = false);
      _setBanner(
        'Could not download PDF for "${record.resumeContent.title}". Please retry.',
        isError: true,
      );
    }
  }

  Future<void> _saveResume() async {
    if (_isSaving) return;
    final prepared = _generator.rebuildFromEditedContent(
      _content.copyWith(
        title: _resumeTitleCtrl.text,
        personalInfo: _content.personalInfo.copyWith(
          fullName: _fullNameCtrl.text,
          email: _emailCtrl.text,
          phoneNumber: _phoneCtrl.text,
          location: _locationCtrl.text,
          linkedinUrl: _linkedinCtrl.text,
          githubUrl: _githubCtrl.text,
          portfolioUrl: _portfolioCtrl.text,
        ),
        professionalSummary: _summaryCtrl.text,
      ),
    );

    final validationError = RuleBasedResumeGenerator.validateForSave(prepared);
    if (validationError != null) {
      _setBanner(validationError, isError: true);
      return;
    }

    setState(() {
      _isSaving = true;
      _content = prepared;
      _statusMessage = null;
    });

    try {
      final now = DateTime.now().toUtc();
      final resumeId =
          _activeResumeId ?? _resumeService.generateResumeId(widget.user.uid);
      final existingIndex =
          _savedResumes.indexWhere((r) => r.resumeId == resumeId);
      final existingFileUrl =
          existingIndex >= 0 ? _savedResumes[existingIndex].resumeFileUrl : null;

      // Build PDF bytes matching the preview so private Storage stays synced.
      final pdfBytes = await _pdfService.generatePdfBytes(
        prepared,
        template: _template,
      );

      final record = ResumeRecord(
        resumeId: resumeId,
        userId: widget.user.uid,
        resumeContent: prepared,
        resumeFileUrl: existingFileUrl,
        templateName: _template.key,
        improvementSuggestions: List<ResumeSuggestion>.from(_suggestions),
        createdAt: _activeCreatedAt ?? now,
        updatedAt: now,
      );

      final result = await _resumeService.saveResume(record, pdfBytes: pdfBytes);
      if (!mounted) return;

      final updatedList = [..._savedResumes];
      final idx =
          updatedList.indexWhere((r) => r.resumeId == result.record.resumeId);
      if (idx >= 0) {
        updatedList[idx] = result.record;
      } else {
        updatedList.insert(0, result.record);
      }
      updatedList.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

      setState(() {
        _activeResumeId = result.record.resumeId;
        _activeCreatedAt = result.record.createdAt;
        _savedResumes = updatedList;
        _savedResumesError = null;
        _hasUnsavedChanges = false;
        _isSaving = false;
        if (result.storageWarning != null) {
          _pdfBackupWarning = result.storageWarning;
          _pendingBackupRecord = result.record;
          _pendingBackupPdfBytes = pdfBytes;
          _statusMessage =
              'Resume content saved safely to Firestore. Cloud PDF backup needs attention below.';
        } else {
          _pdfBackupWarning = null;
          _pendingBackupRecord = null;
          _pendingBackupPdfBytes = null;
          _statusMessage =
              'Resume content and private PDF backup saved securely to your account.';
        }
        _statusIsError = false;
      });

      // Re-fetch from Firestore so the list strictly mirrors persisted records.
      await _loadSavedResumes();
    } on ResumeServiceException catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _setBanner(e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _setBanner(
        'Could not save your resume right now. Your edits are preserved—please try again.',
        isError: true,
      );
    }
  }

  Future<void> _retryPdfBackup() async {
    final pendingRecord = _pendingBackupRecord;
    final pendingBytes = _pendingBackupPdfBytes;
    if (_isRetryingPdfBackup || pendingRecord == null || pendingBytes == null) {
      return;
    }

    setState(() => _isRetryingPdfBackup = true);
    try {
      final updated =
          await _resumeService.retryPdfBackup(pendingRecord, pendingBytes);
      if (!mounted) return;

      final updatedList = [..._savedResumes];
      final idx = updatedList.indexWhere((r) => r.resumeId == updated.resumeId);
      if (idx >= 0) {
        updatedList[idx] = updated;
      }

      setState(() {
        _savedResumes = updatedList;
        _isRetryingPdfBackup = false;
        _pdfBackupWarning = null;
        _pendingBackupRecord = null;
        _pendingBackupPdfBytes = null;
        _statusMessage = 'PDF cloud backup completed and linked to your saved resume.';
        _statusIsError = false;
      });
    } on ResumeServiceException catch (e) {
      if (!mounted) return;
      setState(() {
        _isRetryingPdfBackup = false;
        _pdfBackupWarning = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isRetryingPdfBackup = false;
        _pdfBackupWarning =
            'PDF cloud backup retry failed. Your resume content remains safely saved in Firestore.';
      });
    }
  }

  Future<void> _deleteResume(ResumeRecord record) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Resume?'),
        content: Text(
          'Permanently delete "${record.resumeContent.title}" from your saved resumes?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(0, 42),
              backgroundColor: AppColors.errorRed,
              foregroundColor: AppColors.white,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await _resumeService.deleteResume(record);
      if (!mounted) return;
      setState(() {
        _savedResumes.removeWhere((r) => r.resumeId == record.resumeId);
        if (_activeResumeId == record.resumeId) {
          _activeResumeId = null;
          _activeCreatedAt = null;
          _hasUnsavedChanges = true;
        }
      });
      _setBanner('Deleted "${record.resumeContent.title}".');
    } on ResumeServiceException catch (e) {
      if (!mounted) return;
      _setBanner(e.message, isError: true);
    } catch (_) {
      if (!mounted) return;
      _setBanner('Could not delete the resume right now.', isError: true);
    }
  }

  Future<void> _downloadPdf() async {
    if (_isDownloadingPdf) return;
    final prepared = _generator.rebuildFromEditedContent(
      _content.copyWith(
        title: _resumeTitleCtrl.text,
        personalInfo: _content.personalInfo.copyWith(
          fullName: _fullNameCtrl.text,
          email: _emailCtrl.text,
          phoneNumber: _phoneCtrl.text,
          location: _locationCtrl.text,
          linkedinUrl: _linkedinCtrl.text,
          githubUrl: _githubCtrl.text,
          portfolioUrl: _portfolioCtrl.text,
        ),
        professionalSummary: _summaryCtrl.text,
      ),
    );

    if (prepared.orderedActiveSections.isEmpty) {
      _setBanner(
        'Add at least one section of information before generating a PDF.',
        isError: true,
      );
      return;
    }

    setState(() {
      _isDownloadingPdf = true;
      _content = prepared;
    });

    try {
      await _pdfService.downloadPdf(prepared, template: _template);
      if (!mounted) return;
      setState(() => _isDownloadingPdf = false);
      _setBanner(
        'PDF generated (${ResumePdfService.buildFileName(prepared)}).',
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isDownloadingPdf = false);
      _setBanner(
        'PDF generation or download failed. Your resume content is safe—please retry.',
        isError: true,
      );
    }
  }

  /// Unified single-button workflow:
  /// 1. Collects current resume draft + authenticated student profile.
  /// 2. Re-runs the Rule-Based Resume Generation Algorithm.
  /// 3. Runs deterministic completeness checks (works even offline).
  /// 4. Calls the secure Python backend (`POST /api/resume/build-and-improve`)
  ///    for Gemini-assisted summary, description polish, and suggestions.
  /// 5. Never overwrites student edits without explicit approval.
  Future<void> _buildAndImproveWithAi() async {
    if (_isRunningAi) return;

    final primaryEdu =
        _content.education.isNotEmpty ? _content.education.first : null;
    final extraEdu = _content.education.length > 1
        ? _content.education.sublist(1)
        : const <ResumeEducationEntry>[];

    final ruleBuilt = _generator.generate(
      widget.profile,
      extras: ResumeExtras(
        title: _resumeTitleCtrl.text.trim(),
        location: _locationCtrl.text.trim(),
        linkedinUrl: _linkedinCtrl.text.trim(),
        githubUrl: _githubCtrl.text.trim(),
        portfolioUrl: _portfolioCtrl.text.trim(),
        degree: primaryEdu?.degree ?? '',
        institution: primaryEdu?.institution ?? '',
        educationHighlights: primaryEdu?.highlights ?? '',
        professionalSummary: _summaryCtrl.text.trim(),
        programmingLanguages: _content.technicalSkills.programmingLanguages,
        certifications: _content.certifications,
        trainingWorkshops: _content.training,
        additionalEducation: extraEdu,
      ),
      sectionOrder: _content.sectionOrder,
    );

    // Keep any resume-specific projects/experiences the student added in editor.
    final mergedDraft = _generator.rebuildFromEditedContent(
      ruleBuilt.copyWith(
        education: _content.education.isNotEmpty
            ? _content.education
            : ruleBuilt.education,
        technicalSkills: _content.technicalSkills.isEmpty
            ? ruleBuilt.technicalSkills
            : _content.technicalSkills,
        projects: _content.projects.isNotEmpty
            ? _content.projects
            : ruleBuilt.projects,
        experience: _content.experience.isNotEmpty
            ? _content.experience
            : ruleBuilt.experience,
        certifications: _content.certifications,
        training: _content.training,
      ),
      sectionOrder: _content.sectionOrder,
    );

    final ruleChecks = _generator.runRuleBasedCheck(mergedDraft);

    setState(() {
      _content = mergedDraft;
      _syncControllersFromContent(mergedDraft);
      _hasUnsavedChanges = true;
      _isRunningAi = true;
      _aiErrorMessage = null;
      _suggestions = ruleChecks;
      _desktopLeftTab = 1;
      _compactTab = 1;
    });

    try {
      final result = await _resumeService.buildAndImproveResume(
        userId: widget.user.uid,
        content: mergedDraft,
        targetRole: widget.profile.careerPreferences.isNotEmpty
            ? widget.profile.careerPreferences.first
            : null,
      );
      if (!mounted) return;
      setState(() {
        _suggestions = [...result.suggestions, ...ruleChecks];
        _isRunningAi = false;
        _statusMessage = result.notes.isNotEmpty
            ? result.notes
            : 'Resume built using the rule-based algorithm and reviewed by Gemini AI (${result.model}). Review and accept or reject suggestions below.';
        _statusIsError = false;
      });
    } on ResumeServiceException catch (e) {
      if (!mounted) return;
      setState(() {
        _isRunningAi = false;
        _aiErrorMessage =
            '${e.message} Your rule-based resume and completeness checks are ready below.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isRunningAi = false;
        _aiErrorMessage =
            'Gemini AI assistance is currently unavailable. Your rule-based resume and completeness checks are ready below.';
      });
    }
  }

  Future<void> _editAndApplySuggestion(ResumeSuggestion suggestion) async {
    final editCtrl = TextEditingController(
      text: suggestion.suggestedText.isNotEmpty
          ? suggestion.suggestedText
          : suggestion.originalText,
    );
    final updatedText = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Edit "${suggestion.title}"'),
        content: SizedBox(
          width: 460,
          child: TextField(
            controller: editCtrl,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Edit suggestion before applying',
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
            onPressed: () => Navigator.of(context).pop(editCtrl.text.trim()),
            child: const Text('Apply Edited Text'),
          ),
        ],
      ),
    );
    editCtrl.dispose();
    if (updatedText == null || updatedText.isEmpty) return;

    final customized = ResumeSuggestion(
      id: suggestion.id,
      section: suggestion.section,
      targetId: suggestion.targetId,
      category: suggestion.category,
      title: suggestion.title,
      description: suggestion.description,
      originalText: suggestion.originalText,
      suggestedText: updatedText,
      status: suggestion.status,
      source: suggestion.source,
      createdAt: suggestion.createdAt,
    );
    _acceptSuggestion(customized);
  }

  void _acceptSuggestion(ResumeSuggestion suggestion) {
    var next = _content;
    if (suggestion.canApplyText) {
      if (suggestion.section == ResumeSectionId.professionalSummary.key) {
        next = next.copyWith(professionalSummary: suggestion.suggestedText);
        _summaryCtrl.text = suggestion.suggestedText;
      } else if (suggestion.section == ResumeSectionId.projects.key &&
          suggestion.targetId != null) {
        final updatedProjects = next.projects.map((p) {
          if (p.id == suggestion.targetId) {
            return p.copyWith(description: suggestion.suggestedText);
          }
          return p;
        }).toList();
        next = next.copyWith(projects: updatedProjects);
      } else if (suggestion.section == ResumeSectionId.experience.key &&
          suggestion.targetId != null) {
        final updatedExp = next.experience.map((e) {
          if (e.id == suggestion.targetId) {
            return e.copyWith(description: suggestion.suggestedText);
          }
          return e;
        }).toList();
        next = next.copyWith(experience: updatedExp);
      }
    }

    final rebuilt = _generator.rebuildFromEditedContent(next);
    setState(() {
      _content = rebuilt;
      _hasUnsavedChanges = true;
      _suggestions = _suggestions
          .map(
            (s) => s.id == suggestion.id
                ? s.copyWith(status: SuggestionStatus.accepted)
                : s,
          )
          .toList();
      _statusMessage = suggestion.canApplyText
          ? 'Applied "${suggestion.title}" to your resume and updated the preview.'
          : 'Marked "${suggestion.title}" as accepted.';
      _statusIsError = false;
    });
  }

  void _rejectSuggestion(ResumeSuggestion suggestion) {
    setState(() {
      _suggestions = _suggestions
          .map(
            (s) => s.id == suggestion.id
                ? s.copyWith(status: SuggestionStatus.rejected)
                : s,
          )
          .toList();
    });
  }

  // ---------- Dialogs for repeatable structured sections ----------

  Future<void> _showEducationDialog({
    ResumeEducationEntry? existing,
    int? index,
  }) async {
    final degreeCtrl = TextEditingController(text: existing?.degree ?? '');
    final deptCtrl = TextEditingController(text: existing?.department ?? '');
    final instCtrl = TextEditingController(text: existing?.institution ?? '');
    final yearCtrl = TextEditingController(text: existing?.academicYear ?? '');
    final semCtrl =
        TextEditingController(text: existing?.currentSemester?.toString() ?? '');
    final cgpaCtrl =
        TextEditingController(text: existing?.cgpa?.toString() ?? '');
    final highlightsCtrl =
        TextEditingController(text: existing?.highlights ?? '');

    final result = await showDialog<ResumeEducationEntry>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? 'Add Education' : 'Edit Education'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: degreeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Degree / Qualification (e.g., B.Tech)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: deptCtrl,
                  decoration: const InputDecoration(labelText: 'Department'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: instCtrl,
                  decoration: const InputDecoration(
                    labelText: 'College / Institution',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: yearCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Batch / Academic Year (e.g., 2023–2027)',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: semCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Semester (1–8)'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: cgpaCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration:
                            const InputDecoration(labelText: 'CGPA (0–10)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: highlightsCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Academic Highlights (optional)',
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
            onPressed: () {
              final sem = int.tryParse(semCtrl.text.trim());
              final cgpa = double.tryParse(cgpaCtrl.text.trim());
              Navigator.of(context).pop(
                ResumeEducationEntry(
                  id: existing?.id ??
                      'edu_${DateTime.now().microsecondsSinceEpoch}',
                  degree: degreeCtrl.text.trim(),
                  department: deptCtrl.text.trim(),
                  institution: instCtrl.text.trim(),
                  academicYear: yearCtrl.text.trim(),
                  currentSemester:
                      (sem != null && sem >= 1 && sem <= 8) ? sem : null,
                  cgpa:
                      (cgpa != null && cgpa >= 0 && cgpa <= 10) ? cgpa : null,
                  highlights: highlightsCtrl.text.trim(),
                ),
              );
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    degreeCtrl.dispose();
    deptCtrl.dispose();
    instCtrl.dispose();
    yearCtrl.dispose();
    semCtrl.dispose();
    cgpaCtrl.dispose();
    highlightsCtrl.dispose();

    if (result == null || result.isEmpty) return;
    final list = [..._content.education];
    if (index != null) {
      list[index] = result;
    } else {
      list.add(result);
    }
    _updateContent(_content.copyWith(education: list));
  }

  Future<void> _showProjectDialog({
    ResumeProjectEntry? existing,
    int? index,
  }) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final techCtrl =
        TextEditingController(text: existing?.technologies.join(', ') ?? '');
    final linkCtrl = TextEditingController(text: existing?.link ?? '');
    String projectType = existing?.projectType ?? 'Academic';

    final result = await showDialog<ResumeProjectEntry>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Project' : 'Edit Project'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Project Title *'),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: projectType,
                    decoration:
                        const InputDecoration(labelText: 'Project Type'),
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
                      if (v != null) setDialogState(() => projectType = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: techCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Technologies (comma-separated)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Project Description',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: linkCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Repository / Live Link (optional)',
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
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty) return;
                final techs = techCtrl.text
                    .split(',')
                    .map((e) => e.trim())
                    .where((e) => e.isNotEmpty)
                    .toList();
                Navigator.of(context).pop(
                  ResumeProjectEntry(
                    id: existing?.id ??
                        'proj_${DateTime.now().microsecondsSinceEpoch}',
                    title: titleCtrl.text.trim(),
                    projectType: projectType,
                    technologies: techs,
                    description: descCtrl.text.trim(),
                    link: linkCtrl.text.trim(),
                  ),
                );
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    titleCtrl.dispose();
    descCtrl.dispose();
    techCtrl.dispose();
    linkCtrl.dispose();

    if (result == null) return;
    final list = [..._content.projects];
    if (index != null) {
      list[index] = result;
    } else {
      list.add(result);
    }
    _updateContent(_content.copyWith(projects: list));
  }

  Future<void> _showExperienceDialog({
    ResumeExperienceEntry? existing,
    int? index,
  }) async {
    final roleCtrl = TextEditingController(text: existing?.role ?? '');
    final orgCtrl = TextEditingController(text: existing?.organization ?? '');
    final durCtrl = TextEditingController(text: existing?.duration ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    String expType = existing?.experienceType ?? 'Internship';

    final result = await showDialog<ResumeExperienceEntry>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title:
              Text(existing == null ? 'Add Experience' : 'Edit Experience'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: expType,
                    decoration: const InputDecoration(labelText: 'Type'),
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
                  const SizedBox(height: 10),
                  TextField(
                    controller: roleCtrl,
                    decoration: const InputDecoration(labelText: 'Role / Title *'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: orgCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Organization *'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: durCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Duration (e.g., May 2025 – Jul 2025)',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Responsibilities / Work Description',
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
              onPressed: () {
                if (roleCtrl.text.trim().isEmpty &&
                    orgCtrl.text.trim().isEmpty) {
                  return;
                }
                Navigator.of(context).pop(
                  ResumeExperienceEntry(
                    id: existing?.id ??
                        'exp_${DateTime.now().microsecondsSinceEpoch}',
                    experienceType: expType,
                    role: roleCtrl.text.trim(),
                    organization: orgCtrl.text.trim(),
                    duration: durCtrl.text.trim(),
                    description: descCtrl.text.trim(),
                  ),
                );
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    roleCtrl.dispose();
    orgCtrl.dispose();
    durCtrl.dispose();
    descCtrl.dispose();

    if (result == null) return;
    final list = [..._content.experience];
    if (index != null) {
      list[index] = result;
    } else {
      list.add(result);
    }
    _updateContent(_content.copyWith(experience: list));
  }

  Future<void> _showCertificationDialog({
    ResumeCertificationEntry? existing,
    int? index,
  }) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final issuerCtrl = TextEditingController(text: existing?.issuer ?? '');
    final dateCtrl = TextEditingController(text: existing?.date ?? '');
    final credCtrl = TextEditingController(text: existing?.credentialId ?? '');
    final linkCtrl = TextEditingController(text: existing?.link ?? '');

    final result = await showDialog<ResumeCertificationEntry>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          existing == null ? 'Add Certification' : 'Edit Certification',
        ),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Certification Name *',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: issuerCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Issuing Organization'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: dateCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Date / Year (optional)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: credCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Credential ID (optional)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: linkCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Verification URL (optional)'),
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
              if (titleCtrl.text.trim().isEmpty) return;
              Navigator.of(context).pop(
                ResumeCertificationEntry(
                  id: existing?.id ??
                      'cert_${DateTime.now().microsecondsSinceEpoch}',
                  title: titleCtrl.text.trim(),
                  issuer: issuerCtrl.text.trim(),
                  date: dateCtrl.text.trim(),
                  credentialId: credCtrl.text.trim(),
                  link: linkCtrl.text.trim(),
                ),
              );
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    titleCtrl.dispose();
    issuerCtrl.dispose();
    dateCtrl.dispose();
    credCtrl.dispose();
    linkCtrl.dispose();

    if (result == null) return;
    final list = [..._content.certifications];
    if (index != null) {
      list[index] = result;
    } else {
      list.add(result);
    }
    _updateContent(_content.copyWith(certifications: list));
  }

  Future<void> _showTrainingDialog({
    ResumeTrainingEntry? existing,
    int? index,
  }) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final providerCtrl = TextEditingController(text: existing?.provider ?? '');
    final durCtrl = TextEditingController(text: existing?.duration ?? '');
    final detailsCtrl = TextEditingController(text: existing?.details ?? '');

    final result = await showDialog<ResumeTrainingEntry>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          existing == null ? 'Add Training / Workshop' : 'Edit Training',
        ),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Workshop / Training Title *',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: providerCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Provider / Institution'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: durCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Date / Duration'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: detailsCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Details (optional)',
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
            onPressed: () {
              if (titleCtrl.text.trim().isEmpty) return;
              Navigator.of(context).pop(
                ResumeTrainingEntry(
                  id: existing?.id ??
                      'trn_${DateTime.now().microsecondsSinceEpoch}',
                  title: titleCtrl.text.trim(),
                  provider: providerCtrl.text.trim(),
                  duration: durCtrl.text.trim(),
                  details: detailsCtrl.text.trim(),
                ),
              );
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    titleCtrl.dispose();
    providerCtrl.dispose();
    durCtrl.dispose();
    detailsCtrl.dispose();

    if (result == null) return;
    final list = [..._content.training];
    if (index != null) {
      list[index] = result;
    } else {
      list.add(result);
    }
    _updateContent(_content.copyWith(training: list));
  }

  // ---------- Build ----------

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        _lastIsWide = isWide;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildTopHeader(),
            const SizedBox(height: 14),
            if (_statusMessage != null) ...[
              _buildFeedbackBanner(
                _statusMessage!,
                isError: _statusIsError,
                onDismiss: () => setState(() => _statusMessage = null),
              ),
              const SizedBox(height: 14),
            ],
            if (_pdfBackupWarning != null) ...[
              _buildPdfBackupWarningBanner(),
              const SizedBox(height: 14),
            ],
            _buildSavedResumesSection(),
            const SizedBox(height: 16),
            _buildWorkspaceControls(),
            const SizedBox(height: 16),
            if (isWide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 11,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildTabBar(
                          labels: const [
                            'Edit Resume',
                            'AI Assist & Suggestions',
                          ],
                          selectedIndex: _desktopLeftTab,
                          onChanged: (i) =>
                              setState(() => _desktopLeftTab = i),
                        ),
                        const SizedBox(height: 14),
                        if (_desktopLeftTab == 0)
                          _buildEditorColumn()
                        else
                          _buildAiAssistanceColumn(),
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    flex: 10,
                    child: _buildPreviewPane(),
                  ),
                ],
              )
            else ...[
              _buildTabBar(
                labels: const ['Edit', 'AI Assist', 'Preview'],
                selectedIndex: _compactTab,
                onChanged: (i) => setState(() => _compactTab = i),
              ),
              const SizedBox(height: 14),
              if (_compactTab == 0)
                _buildEditorColumn()
              else if (_compactTab == 1)
                _buildAiAssistanceColumn()
              else
                _buildPreviewPane(),
            ],
          ],
        );
      },
    );
  }

  Widget _buildTopHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PortalSectionHeader(
          title: 'Resume Builder',
          subtitle:
              'Constructed from your student profile using the Rule-Based Resume Generation Algorithm, with optional Gemini AI wording assistance.',
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            OutlinedButton.icon(
              key: const Key('resume_create_new_button'),
              onPressed: _createNewResumeFromProfile,
              icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
              label: const Text('Create New Resume'),
            ),
            OutlinedButton.icon(
              key: const Key('resume_sync_profile_button'),
              onPressed: _syncLatestProfileData,
              icon: const Icon(Icons.sync_rounded, size: 18),
              label: const Text('Sync from Profile'),
            ),
            OutlinedButton.icon(
              onPressed: widget.onEditProfile,
              icon: const Icon(Icons.person_outline_rounded, size: 18),
              label: const Text('Open My Profile'),
            ),
            ElevatedButton.icon(
              key: const Key('resume_save_button'),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(0, 44),
                backgroundColor: AppColors.darkNavyBlue,
                foregroundColor: AppColors.white,
              ),
              onPressed: _isSaving ? null : _saveResume,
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
              label: Text(_isSaving ? 'Saving...' : 'Save Resume'),
            ),
            ElevatedButton.icon(
              key: const Key('resume_download_pdf_button'),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(0, 44),
                backgroundColor: AppColors.brightCyanBlue,
                foregroundColor: AppColors.white,
              ),
              onPressed: _isDownloadingPdf ? null : _downloadPdf,
              icon: _isDownloadingPdf
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.white,
                      ),
                    )
                  : const Icon(Icons.download_rounded, size: 18),
              label:
                  Text(_isDownloadingPdf ? 'Generating...' : 'Download PDF'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSavedResumesSection() {
    return PortalCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.folder_outlined, color: context.appTextPrimary, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Saved Resumes',
                      style: TextStyle(
                        color: context.appTextPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (_hasUnsavedChanges)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.warningAmber.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'Unsaved changes',
                          style: TextStyle(
                            color: AppColors.warningAmber,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.isFirebaseReady)
                IconButton(
                  tooltip: 'Refresh saved resumes',
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  onPressed: _isLoadingSaved ? null : _loadSavedResumes,
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (!widget.isFirebaseReady)
            Text(
              'Connect Firebase to save and reopen your resumes across sessions. You can still build, preview, and download PDFs right now.',
              style: TextStyle(color: context.appTextSecondary, fontSize: 12.5),
            )
          else if (_isLoadingSaved)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_savedResumesError != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildFeedbackBanner(
                  _savedResumesError!,
                  isError: true,
                  onDismiss: () => setState(() => _savedResumesError = null),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _loadSavedResumes,
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  label: const Text('Retry'),
                ),
              ],
            )
          else if (_savedResumes.isEmpty)
            Text(
              'No saved resumes yet. Create and save your first resume to see it here.',
              style: TextStyle(color: context.appTextSecondary, fontSize: 12.5),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: _savedResumes.map((record) {
                final isSelected = record.resumeId == _activeResumeId;
                final updatedText = DateFormat('MMM d, y • h:mm a')
                    .format(record.updatedAt.toLocal());
                return Container(
                  width: 280,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? context.appAccentTint
                        : context.appMutedSurface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isSelected
                          ? AppColors.brightCyanBlue
                          : context.appBorder,
                      width: isSelected ? 1.5 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        record.resumeContent.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: context.appTextPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${record.template.displayName} • ${record.resumeContent.orderedActiveSections.length} sections',
                        style: TextStyle(
                          color: context.appTextSecondary,
                          fontSize: 11.5,
                        ),
                      ),
                      Text(
                        'Updated $updatedText',
                        style: TextStyle(
                          color: context.appTextSecondary,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () =>
                                _loadResumeRecord(record, openPreview: false),
                            icon: const Icon(Icons.edit_outlined, size: 15),
                            label: Text(isSelected ? 'Editing' : 'Edit'),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            onPressed: () =>
                                _loadResumeRecord(record, openPreview: true),
                            icon: const Icon(Icons.preview_outlined, size: 15),
                            label: const Text('Preview'),
                          ),
                          IconButton(
                            tooltip: 'Download PDF',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.download_rounded,
                              size: 18,
                              color: AppColors.brightCyanBlue,
                            ),
                            onPressed: _isDownloadingPdf
                                ? null
                                : () => _downloadSavedResumePdf(record),
                          ),
                          IconButton(
                            tooltip: 'Delete saved resume',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: AppColors.errorRed,
                            ),
                            onPressed: () => _deleteResume(record),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildWorkspaceControls() {
    return PortalCard(
      padding: const EdgeInsets.all(14),
      child: Wrap(
        spacing: 14,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 280,
            child: TextField(
              key: const Key('resume_title_field'),
              controller: _resumeTitleCtrl,
              decoration: const InputDecoration(
                labelText: 'Resume Title',
                isDense: true,
              ),
              onChanged: (_) => _applyPersonalFieldsFromControllers(),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Template:',
                style: TextStyle(
                  color: context.appTextSecondary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              ...ResumeTemplate.values.map((tpl) {
                final selected = _template == tpl;
                return ChoiceChip(
                  label: Text(tpl.displayName),
                  selected: selected,
                  selectedColor: AppColors.brightCyanBlue,
                  labelStyle: TextStyle(
                    color: selected ? AppColors.white : context.appTextPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: (_) => setState(() {
                    _template = tpl;
                    _hasUnsavedChanges = true;
                  }),
                );
              }),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar({
    required List<String> labels,
    required int selectedIndex,
    required ValueChanged<int> onChanged,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: List.generate(labels.length, (idx) {
        final selected = selectedIndex == idx;
        return ChoiceChip(
          label: Text(labels[idx]),
          selected: selected,
          selectedColor: AppColors.darkNavyBlue,
          labelStyle: TextStyle(
            color: selected ? AppColors.white : context.appTextPrimary,
            fontWeight: FontWeight.w600,
          ),
          onSelected: (_) => onChanged(idx),
        );
      }),
    );
  }

  Widget _buildEditorColumn() {
    final active = _content.orderedActiveSections;
    final omitted = _content.sectionOrder
        .where((s) => !active.contains(s))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Rule-Based Generation Status Card
        PortalCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.rule_rounded,
                    size: 18,
                    color: AppColors.brightCyanBlue,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Rule-Based Section Selection & Order',
                      style: TextStyle(
                        color: context.appTextPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (int i = 0; i < active.length; i++)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.successGreen.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        '${i + 1}. ${active[i].displayTitle}',
                        style: TextStyle(
                          color: context.isDarkMode
                              ? const Color(0xFF86EFAC)
                              : const Color(0xFF166534),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ...omitted.map(
                    (s) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: context.appMutedSurface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: context.appBorder),
                      ),
                      child: Text(
                        'Omitted: ${s.displayTitle}',
                        style: TextStyle(
                          color: context.appTextSecondary,
                          fontSize: 11.2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 1. Personal Information
        _buildEditorCard(
          title: '1. Personal Information',
          icon: Icons.person_outline_rounded,
          child: Column(
            children: [
              _twoColRow(
                TextField(
                  controller: _fullNameCtrl,
                  decoration: const InputDecoration(labelText: 'Full Name *'),
                  onChanged: (_) => _applyPersonalFieldsFromControllers(),
                ),
                TextField(
                  controller: _emailCtrl,
                  decoration: const InputDecoration(labelText: 'Email Address'),
                  onChanged: (_) => _applyPersonalFieldsFromControllers(),
                ),
              ),
              const SizedBox(height: 10),
              _twoColRow(
                TextField(
                  controller: _phoneCtrl,
                  decoration: const InputDecoration(labelText: 'Phone Number'),
                  onChanged: (_) => _applyPersonalFieldsFromControllers(),
                ),
                TextField(
                  controller: _locationCtrl,
                  decoration: const InputDecoration(
                    labelText: 'City / Location (optional)',
                  ),
                  onChanged: (_) => _applyPersonalFieldsFromControllers(),
                ),
              ),
              const SizedBox(height: 10),
              _twoColRow(
                TextField(
                  controller: _linkedinCtrl,
                  decoration: const InputDecoration(
                    labelText: 'LinkedIn URL (optional)',
                  ),
                  onChanged: (_) => _applyPersonalFieldsFromControllers(),
                ),
                TextField(
                  controller: _githubCtrl,
                  decoration: const InputDecoration(
                    labelText: 'GitHub URL (optional)',
                  ),
                  onChanged: (_) => _applyPersonalFieldsFromControllers(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _portfolioCtrl,
                decoration: const InputDecoration(
                  labelText: 'Portfolio / Website (optional)',
                ),
                onChanged: (_) => _applyPersonalFieldsFromControllers(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Professional Summary
        _buildEditorCard(
          title: '2. Professional Summary',
          icon: Icons.subject_rounded,
          child: TextField(
            key: const Key('resume_summary_field'),
            controller: _summaryCtrl,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Professional Summary / Career Objective',
              hintText:
                  'Summarize your actual education, skills, projects, and target roles...',
            ),
            onChanged: (_) => _applyPersonalFieldsFromControllers(),
          ),
        ),
        const SizedBox(height: 12),

        // 3. Education
        _buildEditorCard(
          title: '3. Education',
          icon: Icons.school_outlined,
          trailing: TextButton.icon(
            onPressed: () => _showEducationDialog(),
            icon: const Icon(Icons.add_rounded, size: 17),
            label: const Text('Add'),
          ),
          child: _content.education.isEmpty
              ? Text(
                  'No education entries yet. Add your degree, department, or college.',
                  style: TextStyle(color: context.appTextSecondary, fontSize: 12.5),
                )
              : Column(
                  children: List.generate(_content.education.length, (i) {
                    final edu = _content.education[i];
                    return _buildEntryTile(
                      title: edu.formattedTitle.isNotEmpty
                          ? edu.formattedTitle
                          : 'Education Entry',
                      subtitle: [
                        if (edu.institution.isNotEmpty) edu.institution,
                        if (edu.formattedMeta.isNotEmpty) edu.formattedMeta,
                      ].join('\n'),
                      onEdit: () => _showEducationDialog(existing: edu, index: i),
                      onDelete: () {
                        final list = [..._content.education]..removeAt(i);
                        _updateContent(_content.copyWith(education: list));
                      },
                    );
                  }),
                ),
        ),
        const SizedBox(height: 12),

        // 4. Technical Skills
        _buildEditorCard(
          title: '4. Technical Skills',
          icon: Icons.code_rounded,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSkillGroupEditor(
                label: 'Programming Languages',
                controller: _langInputCtrl,
                items: _content.technicalSkills.programmingLanguages,
                onChanged: (next) => _updateContent(
                  _content.copyWith(
                    technicalSkills: _content.technicalSkills.copyWith(
                      programmingLanguages: next,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _buildSkillGroupEditor(
                label: 'Frameworks & Tools',
                controller: _frameworkInputCtrl,
                items: _content.technicalSkills.frameworksAndTools,
                onChanged: (next) => _updateContent(
                  _content.copyWith(
                    technicalSkills: _content.technicalSkills.copyWith(
                      frameworksAndTools: next,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _buildSkillGroupEditor(
                label: 'Core Technical Skills',
                controller: _otherSkillInputCtrl,
                items: _content.technicalSkills.otherSkills,
                onChanged: (next) => _updateContent(
                  _content.copyWith(
                    technicalSkills: _content.technicalSkills.copyWith(
                      otherSkills: next,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 5. Projects
        _buildEditorCard(
          title: '5. Projects',
          icon: Icons.rocket_launch_outlined,
          trailing: TextButton.icon(
            onPressed: () => _showProjectDialog(),
            icon: const Icon(Icons.add_rounded, size: 17),
            label: const Text('Add'),
          ),
          child: _content.projects.isEmpty
              ? Text(
                  'No projects included yet. Add academic or personal projects to strengthen your resume.',
                  style: TextStyle(color: context.appTextSecondary, fontSize: 12.5),
                )
              : Column(
                  children: List.generate(_content.projects.length, (i) {
                    final proj = _content.projects[i];
                    return _buildEntryTile(
                      title: '${proj.title} (${proj.projectType})',
                      subtitle: [
                        if (proj.technologies.isNotEmpty)
                          'Tech: ${proj.technologies.join(', ')}',
                        if (proj.description.isNotEmpty) proj.description,
                      ].join('\n'),
                      onEdit: () => _showProjectDialog(existing: proj, index: i),
                      onDelete: () {
                        final list = [..._content.projects]..removeAt(i);
                        _updateContent(_content.copyWith(projects: list));
                      },
                    );
                  }),
                ),
        ),
        const SizedBox(height: 12),

        // 6. Experience
        _buildEditorCard(
          title: '6. Experience',
          icon: Icons.work_outline_rounded,
          trailing: TextButton.icon(
            onPressed: () => _showExperienceDialog(),
            icon: const Icon(Icons.add_rounded, size: 17),
            label: const Text('Add'),
          ),
          child: _content.experience.isEmpty
              ? Text(
                  'No internships or work experience added (this section will be omitted automatically).',
                  style: TextStyle(color: context.appTextSecondary, fontSize: 12.5),
                )
              : Column(
                  children: List.generate(_content.experience.length, (i) {
                    final exp = _content.experience[i];
                    return _buildEntryTile(
                      title: '${exp.role} — ${exp.organization}',
                      subtitle: [
                        '${exp.experienceType}${exp.duration.isNotEmpty ? ' • ${exp.duration}' : ''}',
                        if (exp.description.isNotEmpty) exp.description,
                      ].join('\n'),
                      onEdit: () =>
                          _showExperienceDialog(existing: exp, index: i),
                      onDelete: () {
                        final list = [..._content.experience]..removeAt(i);
                        _updateContent(_content.copyWith(experience: list));
                      },
                    );
                  }),
                ),
        ),
        const SizedBox(height: 12),

        // 7. Certifications
        _buildEditorCard(
          title: '7. Certifications',
          icon: Icons.verified_outlined,
          trailing: TextButton.icon(
            onPressed: () => _showCertificationDialog(),
            icon: const Icon(Icons.add_rounded, size: 17),
            label: const Text('Add'),
          ),
          child: _content.certifications.isEmpty
              ? Text(
                  'No certifications added (this section will be omitted automatically).',
                  style: TextStyle(color: context.appTextSecondary, fontSize: 12.5),
                )
              : Column(
                  children: List.generate(_content.certifications.length, (i) {
                    final cert = _content.certifications[i];
                    return _buildEntryTile(
                      title: cert.title,
                      subtitle: [
                        if (cert.issuer.isNotEmpty) cert.issuer,
                        if (cert.date.isNotEmpty) cert.date,
                        if (cert.credentialId.isNotEmpty)
                          'ID: ${cert.credentialId}',
                      ].join(' • '),
                      onEdit: () =>
                          _showCertificationDialog(existing: cert, index: i),
                      onDelete: () {
                        final list = [..._content.certifications]..removeAt(i);
                        _updateContent(_content.copyWith(certifications: list));
                      },
                    );
                  }),
                ),
        ),
        const SizedBox(height: 12),

        // 8. Training & Workshops
        _buildEditorCard(
          title: '8. Training & Workshops',
          icon: Icons.menu_book_outlined,
          trailing: TextButton.icon(
            onPressed: () => _showTrainingDialog(),
            icon: const Icon(Icons.add_rounded, size: 17),
            label: const Text('Add'),
          ),
          child: _content.training.isEmpty
              ? Text(
                  'No training or workshops added (this section will be omitted automatically).',
                  style: TextStyle(color: context.appTextSecondary, fontSize: 12.5),
                )
              : Column(
                  children: List.generate(_content.training.length, (i) {
                    final trn = _content.training[i];
                    return _buildEntryTile(
                      title: trn.title,
                      subtitle: [
                        if (trn.provider.isNotEmpty) trn.provider,
                        if (trn.duration.isNotEmpty) trn.duration,
                        if (trn.details.isNotEmpty) trn.details,
                      ].join(' • '),
                      onEdit: () => _showTrainingDialog(existing: trn, index: i),
                      onDelete: () {
                        final list = [..._content.training]..removeAt(i);
                        _updateContent(_content.copyWith(training: list));
                      },
                    );
                  }),
                ),
        ),
      ],
    );
  }

  Widget _buildAiAssistanceColumn() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PortalCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.auto_awesome_rounded,
                    color: AppColors.brightCyanBlue,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'AI Assistance & Improvement Suggestions',
                      style: TextStyle(
                        color: context.appTextPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Build and improve your resume using your existing profile information, rule-based resume generation and Google Gemini AI assistance.',
                style: TextStyle(
                  color: context.appTextSecondary,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  key: const Key('resume_build_improve_ai_button'),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 48),
                    backgroundColor: AppColors.brightCyanBlue,
                    foregroundColor: AppColors.white,
                  ),
                  onPressed: _isRunningAi ? null : _buildAndImproveWithAi,
                  icon: _isRunningAi
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: AppColors.white,
                          ),
                        )
                      : const Icon(Icons.auto_awesome_rounded, size: 19),
                  label: Text(
                    _isRunningAi
                        ? 'Building and improving your resume...'
                        : 'Build & Improve My Resume with AI',
                  ),
                ),
              ),
              if (_isRunningAi) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(color: AppColors.brightCyanBlue),
              ],
              if (_aiErrorMessage != null) ...[
                const SizedBox(height: 14),
                _buildFeedbackBanner(
                  _aiErrorMessage!,
                  isError: true,
                  onDismiss: () => setState(() => _aiErrorMessage = null),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_suggestions.isEmpty)
          const PortalCard(
            child: PortalEmptyState(
              icon: Icons.tips_and_updates_outlined,
              title: 'No improvement suggestions yet',
              message:
                  'Click "Build & Improve My Resume with AI" to construct your resume with the rule-based algorithm and receive improvement suggestions. You can review, edit, accept, or reject every suggestion before applying it.',
            ),
          )
        else
          ..._suggestions.map(_buildSuggestionCard),
      ],
    );
  }

  Widget _buildSuggestionCard(ResumeSuggestion suggestion) {
    final isGemini = suggestion.source == SuggestionSource.gemini;
    final statusColor = switch (suggestion.status) {
      SuggestionStatus.accepted => AppColors.successGreen,
      SuggestionStatus.rejected => context.appTextSecondary,
      SuggestionStatus.pending => AppColors.brightCyanBlue,
    };
    final sectionLabel =
        ResumeSectionId.fromKey(suggestion.section)?.displayTitle ??
            suggestion.section;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PortalCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isGemini
                        ? AppColors.brightCyanBlue.withValues(alpha: 0.14)
                        : context.appMutedSurface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isGemini
                          ? AppColors.brightCyanBlue.withValues(alpha: 0.4)
                          : context.appBorder,
                    ),
                  ),
                  child: Text(
                    suggestion.source.label,
                    style: TextStyle(
                      color: isGemini
                          ? AppColors.brightCyanBlue
                          : context.appTextSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${suggestion.category} • $sectionLabel',
                  style: TextStyle(
                    color: context.appTextSecondary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (suggestion.status != SuggestionStatus.pending)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      suggestion.status == SuggestionStatus.accepted
                          ? 'Accepted'
                          : 'Rejected',
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              suggestion.title,
              style: TextStyle(
                color: context.appTextPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              suggestion.description,
              style: TextStyle(
                color: context.appTextSecondary,
                fontSize: 12.5,
                height: 1.4,
              ),
            ),
            if (suggestion.suggestedText.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              if (suggestion.originalText.trim().isNotEmpty) ...[
                Text(
                  'Current:',
                  style: TextStyle(
                    color: context.appTextSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: context.appMutedSurface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: context.appBorder),
                  ),
                  child: Text(
                    suggestion.originalText,
                    style: TextStyle(
                      color: context.appTextSecondary,
                      fontSize: 12.2,
                      height: 1.35,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Text(
                'Suggested (editable after accepting):',
                style: TextStyle(
                  color: context.appTextPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.successGreen.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.successGreen.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  suggestion.suggestedText,
                  style: TextStyle(
                    color: context.appTextPrimary,
                    fontSize: 12.4,
                    height: 1.4,
                  ),
                ),
              ),
            ],
            if (suggestion.status == SuggestionStatus.pending) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      backgroundColor: AppColors.successGreen,
                      foregroundColor: AppColors.white,
                    ),
                    onPressed: () => _acceptSuggestion(suggestion),
                    icon: const Icon(Icons.check_rounded, size: 16),
                    label: Text(
                      suggestion.canApplyText ? 'Accept & Apply' : 'Got it',
                    ),
                  ),
                  if (suggestion.canApplyText)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                      onPressed: () => _editAndApplySuggestion(suggestion),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Edit'),
                    ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    onPressed: () => _rejectSuggestion(suggestion),
                    icon: const Icon(Icons.close_rounded, size: 16),
                    label: const Text('Reject'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewPane() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.preview_outlined,
                  size: 18,
                  color: context.appTextPrimary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Live Resume Preview',
                  style: TextStyle(
                    color: context.appTextPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            Text(
              _template.displayName,
              style: TextStyle(
                color: context.appTextSecondary,
                fontSize: 12,
              ),
            ),
            if (!_lastIsWide)
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => setState(() => _compactTab = 0),
                icon: const Icon(Icons.edit_outlined, size: 15),
                label: const Text('Edit Resume'),
              ),
          ],
        ),
        const SizedBox(height: 10),
        ResumePreviewWidget(
          content: _content,
          template: _template,
        ),
      ],
    );
  }

  Widget _buildEditorCard({
    required String title,
    required IconData icon,
    required Widget child,
    Widget? trailing,
  }) {
    return PortalCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.brightCyanBlue),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: context.appTextPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _buildSkillGroupEditor({
    required String label,
    required TextEditingController controller,
    required List<String> items,
    required ValueChanged<List<String>> onChanged,
  }) {
    void addItem() {
      final raw = controller.text.trim();
      if (raw.isEmpty) return;
      final additions = raw
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty);
      final next = [...items];
      for (final a in additions) {
        if (!next.any((e) => e.toLowerCase() == a.toLowerCase())) {
          next.add(a);
        }
      }
      controller.clear();
      onChanged(next);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: context.appTextSecondary,
            fontSize: 12.2,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        if (items.isNotEmpty) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: items.map((skill) {
              return InputChip(
                label: Text(skill),
                labelStyle: TextStyle(
                  color: context.appTextPrimary,
                  fontSize: 12,
                ),
                onDeleted: () {
                  final next = [...items]..remove(skill);
                  onChanged(next);
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 6),
        ],
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                decoration: InputDecoration(
                  hintText: 'Add $label (comma-separated)',
                  isDense: true,
                ),
                onSubmitted: (_) => addItem(),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: addItem,
              child: const Text('Add'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEntryTile({
    required String title,
    required String subtitle,
    required VoidCallback onEdit,
    required VoidCallback onDelete,
    VoidCallback? onAiImprove,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.appMutedSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.appBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: context.appTextPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Edit',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.edit_outlined, size: 17),
                onPressed: onEdit,
              ),
              IconButton(
                tooltip: 'Remove',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 17,
                  color: AppColors.errorRed,
                ),
                onPressed: onDelete,
              ),
            ],
          ),
          if (subtitle.trim().isNotEmpty)
            Text(
              subtitle,
              style: TextStyle(
                color: context.appTextSecondary,
                fontSize: 12.2,
                height: 1.35,
              ),
            ),
          if (onAiImprove != null) ...[
            const SizedBox(height: 6),
            TextButton.icon(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: _isRunningAi ? null : onAiImprove,
              icon: const Icon(Icons.auto_awesome_outlined, size: 14),
              label: const Text('Improve Description with AI'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _twoColRow(Widget first, Widget second) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 460) {
          return Column(
            children: [first, const SizedBox(height: 10), second],
          );
        }
        return Row(
          children: [
            Expanded(child: first),
            const SizedBox(width: 10),
            Expanded(child: second),
          ],
        );
      },
    );
  }

  Widget _buildPdfBackupWarningBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.warningAmber.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AppColors.warningAmber.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                color: AppColors.warningAmber,
                size: 19,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _pdfBackupWarning!,
                  style: TextStyle(
                    color: context.appTextPrimary,
                    fontSize: 12.6,
                    height: 1.38,
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: const Icon(
                  Icons.close_rounded,
                  size: 17,
                  color: AppColors.warningAmber,
                ),
                onPressed: () => setState(() => _pdfBackupWarning = null),
              ),
            ],
          ),
          if (_pendingBackupRecord != null &&
              _pendingBackupPdfBytes != null) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('resume_retry_pdf_backup_button'),
                  onPressed: _isRetryingPdfBackup ? null : _retryPdfBackup,
                  icon: _isRetryingPdfBackup
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.cloud_upload_outlined, size: 17),
                  label: Text(
                    _isRetryingPdfBackup
                        ? 'Retrying Upload...'
                        : 'Retry PDF Upload',
                  ),
                ),
                TextButton.icon(
                  onPressed: _isDownloadingPdf ? null : _downloadPdf,
                  icon: const Icon(Icons.download_rounded, size: 17),
                  label: const Text('Download PDF Locally'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFeedbackBanner(
    String message, {
    required bool isError,
    required VoidCallback onDismiss,
  }) {
    final accent = isError
        ? (context.isDarkMode ? AppColors.darkErrorRed : AppColors.errorRed)
        : AppColors.successGreen;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_outline,
            color: accent,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: context.appTextPrimary,
                fontSize: 12.6,
                height: 1.35,
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            icon: Icon(Icons.close_rounded, size: 17, color: accent),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}
