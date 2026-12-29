import '../models/resume_models.dart';
import '../models/student_profile.dart';

/// Raw collected input assembled in Step 1 of the Rule-Based Algorithm.
class ResumeRawInput {
  const ResumeRawInput({
    required this.fullName,
    required this.email,
    required this.phoneNumber,
    required this.location,
    required this.linkedinUrl,
    required this.githubUrl,
    required this.portfolioUrl,
    required this.degree,
    required this.department,
    required this.institution,
    required this.academicYear,
    required this.currentSemester,
    required this.cgpa,
    required this.educationHighlights,
    required this.additionalEducation,
    required this.skills,
    required this.programmingLanguages,
    required this.interests,
    required this.careerPreferences,
    required this.explicitSummary,
    required this.projects,
    required this.experiences,
    required this.certifications,
    required this.trainingWorkshops,
    required this.title,
  });

  final String fullName;
  final String email;
  final String phoneNumber;
  final String location;
  final String linkedinUrl;
  final String githubUrl;
  final String portfolioUrl;
  final String degree;
  final String department;
  final String institution;
  final String academicYear;
  final int? currentSemester;
  final double? cgpa;
  final String educationHighlights;
  final List<ResumeEducationEntry> additionalEducation;
  final List<String> skills;
  final List<String> programmingLanguages;
  final List<String> interests;
  final List<String> careerPreferences;
  final String explicitSummary;
  final List<StudentProject> projects;
  final List<StudentExperience> experiences;
  final List<ResumeCertificationEntry> certifications;
  final List<ResumeTrainingEntry> trainingWorkshops;
  final String title;
}

/// Cleaned and validated input produced by Step 2 of the Rule-Based Algorithm.
class ValidatedResumeInput {
  const ValidatedResumeInput({
    required this.title,
    required this.fullName,
    required this.email,
    required this.phoneNumber,
    required this.location,
    required this.linkedinUrl,
    required this.githubUrl,
    required this.portfolioUrl,
    required this.degree,
    required this.department,
    required this.institution,
    required this.academicYear,
    required this.currentSemester,
    required this.cgpa,
    required this.educationHighlights,
    required this.additionalEducation,
    required this.skills,
    required this.programmingLanguages,
    required this.interests,
    required this.careerPreferences,
    required this.explicitSummary,
    required this.projects,
    required this.experiences,
    required this.certifications,
    required this.trainingWorkshops,
    required this.warnings,
  });

  final String title;
  final String fullName;
  final String email;
  final String phoneNumber;
  final String location;
  final String linkedinUrl;
  final String githubUrl;
  final String portfolioUrl;
  final String degree;
  final String department;
  final String institution;
  final String academicYear;
  final int? currentSemester;
  final double? cgpa;
  final String educationHighlights;
  final List<ResumeEducationEntry> additionalEducation;
  final List<String> skills;
  final List<String> programmingLanguages;
  final List<String> interests;
  final List<String> careerPreferences;
  final String explicitSummary;
  final List<StudentProject> projects;
  final List<StudentExperience> experiences;
  final List<ResumeCertificationEntry> certifications;
  final List<ResumeTrainingEntry> trainingWorkshops;
  final List<String> warnings;
}

/// Mapped resume sections produced by Step 3 of the Rule-Based Algorithm.
class MappedResumeSections {
  const MappedResumeSections({
    required this.personalInfo,
    required this.professionalSummary,
    required this.education,
    required this.technicalSkills,
    required this.projects,
    required this.experience,
    required this.certifications,
    required this.training,
  });

  final ResumePersonalInfo personalInfo;
  final String professionalSummary;
  final List<ResumeEducationEntry> education;
  final ResumeSkillGroups technicalSkills;
  final List<ResumeProjectEntry> projects;
  final List<ResumeExperienceEntry> experience;
  final List<ResumeCertificationEntry> certifications;
  final List<ResumeTrainingEntry> training;
}

/// Primary Rule-Based Resume Generation Algorithm for IntelliCareer.
///
/// Strictly deterministic: the same input profile, extras, and section order
/// always produce the same validated section selection, order, and structure.
/// Never invents CGPA, qualifications, projects, certifications, experience,
/// skills, or achievements. Continues working completely offline and without
/// Google Gemini API connectivity.
class RuleBasedResumeGenerator {
  RuleBasedResumeGenerator({
    List<ResumeSectionId>? defaultOrder,
  }) : defaultOrder = List<ResumeSectionId>.unmodifiable(
          _normalizeOrder(defaultOrder ?? defaultSectionOrder),
        );

  static const String algorithmVersion = 'rule_based_v1';

  /// Configurable default professional ordering (Step 5).
  static const List<ResumeSectionId> defaultSectionOrder = [
    ResumeSectionId.personalInfo,
    ResumeSectionId.professionalSummary,
    ResumeSectionId.education,
    ResumeSectionId.technicalSkills,
    ResumeSectionId.projects,
    ResumeSectionId.experience,
    ResumeSectionId.certifications,
    ResumeSectionId.training,
  ];

  final List<ResumeSectionId> defaultOrder;

  static const Set<String> _knownProgrammingLanguages = {
    'python',
    'java',
    'c',
    'c++',
    'c#',
    'dart',
    'javascript',
    'typescript',
    'kotlin',
    'swift',
    'go',
    'rust',
    'ruby',
    'php',
    'scala',
    'r',
    'sql',
    'matlab',
    'bash',
    'shell',
    'html',
    'css',
  };

  static const Set<String> _knownFrameworksAndTools = {
    'flutter',
    'react',
    'react native',
    'angular',
    'vue',
    'vue.js',
    'node.js',
    'nodejs',
    'express',
    'express.js',
    'next.js',
    'nextjs',
    'django',
    'flask',
    'fastapi',
    'spring',
    'spring boot',
    'firebase',
    'cloud firestore',
    'firestore',
    'mysql',
    'postgresql',
    'mongodb',
    'sqlite',
    'redis',
    'docker',
    'kubernetes',
    'git',
    'github',
    'gitlab',
    'aws',
    'azure',
    'gcp',
    'google cloud',
    'linux',
    'tensorflow',
    'pytorch',
    'scikit-learn',
    'keras',
    'pandas',
    'numpy',
    'opencv',
    'ros',
    'ros2',
    'arduino',
    'raspberry pi',
    'power bi',
    'tableau',
    'figma',
    'postman',
    'jira',
    'vs code',
    'android studio',
    'rest api',
    'graphql',
  };

  /// Executes the full 7-step Rule-Based Resume Generation pipeline:
  /// 1. collectInput
  /// 2. validateData
  /// 3. mapSections
  /// 4. selectApplicableSections
  /// 5. orderSections
  /// 6. formatContent
  /// 7. construct final structured [ResumeContent]
  ResumeContent generate(
    StudentProfile profile, {
    ResumeExtras? extras,
    List<ResumeSectionId>? sectionOrder,
    bool generateRuleBasedSummary = true,
    DateTime? timestamp,
  }) {
    final effectiveOrder = _normalizeOrder(sectionOrder ?? defaultOrder);

    // Step 1: Input Collection
    final rawInput = collectInput(profile, extras: extras);

    // Step 2: Data Validation
    final validated = validateData(rawInput);

    // Step 3: Section Mapping
    final mapped = mapSections(
      validated,
      generateRuleBasedSummary: generateRuleBasedSummary,
    );

    // Step 4: Section Selection (conditional inclusion / omission)
    final selected = selectApplicableSections(mapped);

    // Step 5: Section Ordering
    final ordered = orderSections(selected, customOrder: effectiveOrder);

    final omitted = effectiveOrder
        .where((section) => !ordered.contains(section))
        .map((s) => s.key)
        .toList(growable: false);

    // Step 6: Content Formatting & Step 7: Final Construction
    final draft = ResumeContent(
      title: validated.title,
      personalInfo: mapped.personalInfo,
      professionalSummary: mapped.professionalSummary,
      education: mapped.education,
      technicalSkills: mapped.technicalSkills,
      projects: mapped.projects,
      experience: mapped.experience,
      certifications: mapped.certifications,
      training: mapped.training,
      activeSections: ordered,
      sectionOrder: effectiveOrder,
      generationMetadata: ResumeGenerationMetadata(
        algorithm: algorithmVersion,
        includedSections: ordered.map((s) => s.key).toList(growable: false),
        omittedSections: omitted,
        validationWarnings: validated.warnings,
        generatedAt: (timestamp ?? DateTime.now().toUtc()).toIso8601String(),
      ),
    );

    return formatContent(draft);
  }

  /// Re-applies section selection, ordering, and formatting rules after manual
  /// student edits or accepted AI suggestions without modifying the student profile.
  ResumeContent rebuildFromEditedContent(
    ResumeContent edited, {
    List<ResumeSectionId>? sectionOrder,
    DateTime? timestamp,
  }) {
    final effectiveOrder = _normalizeOrder(sectionOrder ?? edited.sectionOrder);
    final mapped = MappedResumeSections(
      personalInfo: edited.personalInfo,
      professionalSummary: edited.professionalSummary.trim(),
      education: edited.education.where((e) => !e.isEmpty).toList(),
      technicalSkills: _dedupeSkillGroups(edited.technicalSkills),
      projects: edited.projects.where((p) => !p.isEmpty).toList(),
      experience: edited.experience.where((e) => !e.isEmpty).toList(),
      certifications: edited.certifications.where((c) => !c.isEmpty).toList(),
      training: edited.training.where((t) => !t.isEmpty).toList(),
    );
    final selected = selectApplicableSections(mapped);
    final ordered = orderSections(selected, customOrder: effectiveOrder);
    final omitted = effectiveOrder
        .where((section) => !ordered.contains(section))
        .map((s) => s.key)
        .toList(growable: false);

    final warnings = _collectContentWarnings(edited);

    return formatContent(
      edited.copyWith(
        professionalSummary: mapped.professionalSummary,
        education: mapped.education,
        technicalSkills: mapped.technicalSkills,
        projects: mapped.projects,
        experience: mapped.experience,
        certifications: mapped.certifications,
        training: mapped.training,
        activeSections: ordered,
        sectionOrder: effectiveOrder,
        generationMetadata: ResumeGenerationMetadata(
          algorithm: algorithmVersion,
          includedSections: ordered.map((s) => s.key).toList(growable: false),
          omittedSections: omitted,
          validationWarnings: warnings,
          generatedAt: (timestamp ?? DateTime.now().toUtc()).toIso8601String(),
        ),
      ),
    );
  }

  /// Step 1: Collect available student profile fields and optional resume extras.
  ResumeRawInput collectInput(
    StudentProfile profile, {
    ResumeExtras? extras,
  }) {
    final eduDetails = profile.educationDetails;
    String readEduDetail(List<String> keys) {
      for (final key in keys) {
        final raw = eduDetails[key];
        if (raw is String && raw.trim().isNotEmpty) return raw.trim();
      }
      return '';
    }

    final resolvedDegree = (extras?.degree.trim().isNotEmpty ?? false)
        ? extras!.degree.trim()
        : readEduDetail(const ['degree', 'program', 'course', 'qualification']);

    final resolvedInstitution =
        (extras?.institution.trim().isNotEmpty ?? false)
            ? extras!.institution.trim()
            : readEduDetail(const [
                'institution',
                'college',
                'college_name',
                'university',
              ]);

    final resolvedHighlights =
        (extras?.educationHighlights.trim().isNotEmpty ?? false)
            ? extras!.educationHighlights.trim()
            : readEduDetail(const ['highlights', 'achievements']);

    final titleCandidate = extras?.title?.trim().isNotEmpty == true
        ? extras!.title!.trim()
        : (profile.careerPreferences.isNotEmpty
            ? '${profile.careerPreferences.first} Resume'
            : (profile.department.trim().isNotEmpty
                ? '${profile.department.trim()} Resume'
                : 'My Resume'));

    return ResumeRawInput(
      title: titleCandidate,
      fullName: profile.fullName,
      email: profile.email,
      phoneNumber: profile.phoneNumber,
      location: extras?.location ?? '',
      linkedinUrl: extras?.linkedinUrl ?? '',
      githubUrl: extras?.githubUrl ?? '',
      portfolioUrl: extras?.portfolioUrl ?? '',
      degree: resolvedDegree,
      department: profile.department,
      institution: resolvedInstitution,
      academicYear: profile.academicYear,
      currentSemester: profile.currentSemester,
      cgpa: profile.cgpa,
      educationHighlights: resolvedHighlights,
      additionalEducation: extras?.additionalEducation ?? const [],
      skills: profile.skills,
      programmingLanguages: extras?.programmingLanguages ?? const [],
      interests: profile.interests,
      careerPreferences: profile.careerPreferences,
      explicitSummary: extras?.professionalSummary ?? '',
      projects: profile.projects,
      experiences: profile.experiences,
      certifications: extras?.certifications ?? const [],
      trainingWorkshops: extras?.trainingWorkshops ?? const [],
    );
  }

  /// Step 2: Validate raw fields without fabricating missing data.
  ValidatedResumeInput validateData(ResumeRawInput input) {
    final warnings = <String>[];

    final fullName = _cleanSingleLine(input.fullName);
    if (fullName.isEmpty) {
      warnings.add('Student name is missing in your profile.');
    }

    var email = _cleanSingleLine(input.email);
    if (email.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      warnings.add('Email address format appears invalid; please verify it.');
    }

    final phone = _cleanSingleLine(input.phoneNumber);
    if (phone.isEmpty) {
      warnings.add('Phone number is not provided.');
    }

    final location = _cleanSingleLine(input.location);
    final linkedin = _cleanUrl(input.linkedinUrl, warnings, 'LinkedIn URL');
    final github = _cleanUrl(input.githubUrl, warnings, 'GitHub URL');
    final portfolio = _cleanUrl(input.portfolioUrl, warnings, 'Portfolio URL');

    double? validCgpa;
    if (input.cgpa != null) {
      if (input.cgpa! >= 0 && input.cgpa! <= 10) {
        validCgpa = input.cgpa;
      } else {
        warnings.add('CGPA outside 0–10 range was omitted for accuracy.');
      }
    }

    int? validSemester;
    if (input.currentSemester != null) {
      if (input.currentSemester! >= 1 && input.currentSemester! <= 8) {
        validSemester = input.currentSemester;
      } else {
        warnings.add('Invalid semester value was omitted.');
      }
    }

    final validProjects = input.projects.where((p) {
      final hasContent =
          p.title.trim().isNotEmpty || p.description.trim().isNotEmpty;
      if (!hasContent) {
        warnings.add('Skipped an empty project entry.');
      }
      return hasContent;
    }).toList(growable: false);

    final validExperiences = input.experiences.where((e) {
      final hasContent =
          e.role.trim().isNotEmpty || e.organization.trim().isNotEmpty;
      if (!hasContent) {
        warnings.add('Skipped an incomplete experience entry.');
      }
      return hasContent;
    }).toList(growable: false);

    final validCertifications = input.certifications
        .where((c) => c.title.trim().isNotEmpty)
        .toList(growable: false);

    final validTraining = input.trainingWorkshops
        .where((t) => t.title.trim().isNotEmpty)
        .toList(growable: false);

    final validAdditionalEdu = input.additionalEducation
        .where((e) => !e.isEmpty)
        .toList(growable: false);

    return ValidatedResumeInput(
      title: _cleanSingleLine(input.title).isEmpty
          ? 'My Resume'
          : _cleanSingleLine(input.title),
      fullName: fullName,
      email: email,
      phoneNumber: phone,
      location: location,
      linkedinUrl: linkedin,
      githubUrl: github,
      portfolioUrl: portfolio,
      degree: _cleanSingleLine(input.degree),
      department: _cleanSingleLine(input.department),
      institution: _cleanSingleLine(input.institution),
      academicYear: _cleanSingleLine(input.academicYear),
      currentSemester: validSemester,
      cgpa: validCgpa,
      educationHighlights: _cleanParagraph(input.educationHighlights),
      additionalEducation: validAdditionalEdu,
      skills: _dedupeList(input.skills),
      programmingLanguages: _dedupeList(input.programmingLanguages),
      interests: _dedupeList(input.interests),
      careerPreferences: _dedupeList(input.careerPreferences),
      explicitSummary: _cleanParagraph(input.explicitSummary),
      projects: validProjects,
      experiences: validExperiences,
      certifications: validCertifications,
      trainingWorkshops: validTraining,
      warnings: warnings,
    );
  }

  /// Step 3: Map validated profile fields to structured resume sections.
  MappedResumeSections mapSections(
    ValidatedResumeInput input, {
    bool generateRuleBasedSummary = true,
  }) {
    // Personal Information
    final personalInfo = ResumePersonalInfo(
      fullName: input.fullName,
      email: input.email,
      phoneNumber: input.phoneNumber,
      location: input.location,
      linkedinUrl: input.linkedinUrl,
      githubUrl: input.githubUrl,
      portfolioUrl: input.portfolioUrl,
    );

    // Education
    final education = <ResumeEducationEntry>[];
    final primaryEducation = ResumeEducationEntry(
      id: 'edu_primary',
      degree: input.degree,
      department: input.department,
      institution: input.institution,
      academicYear: input.academicYear,
      currentSemester: input.currentSemester,
      cgpa: input.cgpa,
      highlights: input.educationHighlights,
    );
    if (!primaryEducation.isEmpty) {
      education.add(primaryEducation);
    }
    education.addAll(input.additionalEducation);

    // Technical Skills (grouped deterministically without inventing skills)
    final technicalSkills = _categorizeSkills(
      skills: input.skills,
      explicitLanguages: input.programmingLanguages,
    );

    // Projects
    final projects = input.projects
        .map(
          (p) => ResumeProjectEntry(
            id: p.id,
            title: _cleanSingleLine(p.title),
            projectType: _cleanSingleLine(p.projectType).isEmpty
                ? 'Academic'
                : _cleanSingleLine(p.projectType),
            description: _cleanParagraph(p.description),
            technologies: _dedupeList(p.technologies),
            link: _cleanSingleLine(p.link),
          ),
        )
        .toList(growable: false);

    // Experience
    final experience = input.experiences
        .map(
          (e) => ResumeExperienceEntry(
            id: e.id,
            experienceType: _cleanSingleLine(e.experienceType).isEmpty
                ? 'Internship'
                : _cleanSingleLine(e.experienceType),
            organization: _cleanSingleLine(e.organization),
            role: _cleanSingleLine(e.role),
            duration: _cleanSingleLine(e.duration),
            description: _cleanParagraph(e.description),
          ),
        )
        .toList(growable: false);

    // Certifications
    final certifications = input.certifications
        .map(
          (c) => ResumeCertificationEntry(
            id: c.id,
            title: _cleanSingleLine(c.title),
            issuer: _cleanSingleLine(c.issuer),
            date: _cleanSingleLine(c.date),
            credentialId: _cleanSingleLine(c.credentialId),
            link: _cleanSingleLine(c.link),
          ),
        )
        .toList(growable: false);

    // Training & Workshops
    final training = input.trainingWorkshops
        .map(
          (t) => ResumeTrainingEntry(
            id: t.id,
            title: _cleanSingleLine(t.title),
            provider: _cleanSingleLine(t.provider),
            duration: _cleanSingleLine(t.duration),
            details: _cleanParagraph(t.details),
          ),
        )
        .toList(growable: false);

    // Professional Summary / Career Objective (strictly factual, never invented)
    final summary = input.explicitSummary.isNotEmpty
        ? input.explicitSummary
        : (generateRuleBasedSummary ? _buildFactualSummary(input) : '');

    return MappedResumeSections(
      personalInfo: personalInfo,
      professionalSummary: summary,
      education: education,
      technicalSkills: technicalSkills,
      projects: projects,
      experience: experience,
      certifications: certifications,
      training: training,
    );
  }

  /// Step 4: Conditional section selection — omit any empty section.
  List<ResumeSectionId> selectApplicableSections(MappedResumeSections mapped) {
    final selected = <ResumeSectionId>[];
    if (!mapped.personalInfo.isEmpty) {
      selected.add(ResumeSectionId.personalInfo);
    }
    if (mapped.professionalSummary.trim().isNotEmpty) {
      selected.add(ResumeSectionId.professionalSummary);
    }
    if (mapped.education.any((e) => !e.isEmpty)) {
      selected.add(ResumeSectionId.education);
    }
    if (!mapped.technicalSkills.isEmpty) {
      selected.add(ResumeSectionId.technicalSkills);
    }
    if (mapped.projects.any((p) => !p.isEmpty)) {
      selected.add(ResumeSectionId.projects);
    }
    if (mapped.experience.any((e) => !e.isEmpty)) {
      selected.add(ResumeSectionId.experience);
    }
    if (mapped.certifications.any((c) => !c.isEmpty)) {
      selected.add(ResumeSectionId.certifications);
    }
    if (mapped.training.any((t) => !t.isEmpty)) {
      selected.add(ResumeSectionId.training);
    }
    return selected;
  }

  /// Step 5: Arrange selected sections strictly in the configured professional order.
  List<ResumeSectionId> orderSections(
    List<ResumeSectionId> selected, {
    List<ResumeSectionId>? customOrder,
  }) {
    final order = _normalizeOrder(customOrder ?? defaultOrder);
    final selectedSet = selected.toSet();
    return order.where(selectedSet.contains).toList(growable: false);
  }

  /// Step 6: Apply consistent formatting rules without changing factual content.
  ResumeContent formatContent(ResumeContent content) {
    final formattedPersonal = content.personalInfo.copyWith(
      fullName: _cleanSingleLine(content.personalInfo.fullName),
      email: _cleanSingleLine(content.personalInfo.email).toLowerCase(),
      phoneNumber: _cleanSingleLine(content.personalInfo.phoneNumber),
      location: _cleanSingleLine(content.personalInfo.location),
      linkedinUrl: _cleanSingleLine(content.personalInfo.linkedinUrl),
      githubUrl: _cleanSingleLine(content.personalInfo.githubUrl),
      portfolioUrl: _cleanSingleLine(content.personalInfo.portfolioUrl),
    );

    final formattedSummary = _formatSentence(_cleanParagraph(content.professionalSummary));

    final formattedEdu = content.education
        .where((e) => !e.isEmpty)
        .map(
          (e) => e.copyWith(
            degree: _cleanSingleLine(e.degree),
            department: _cleanSingleLine(e.department),
            institution: _cleanSingleLine(e.institution),
            academicYear: _cleanSingleLine(e.academicYear),
            highlights: _formatSentence(_cleanParagraph(e.highlights)),
          ),
        )
        .toList(growable: false);

    final formattedProjects = content.projects
        .where((p) => !p.isEmpty)
        .map(
          (p) => p.copyWith(
            title: _cleanSingleLine(p.title),
            projectType: _cleanSingleLine(p.projectType).isEmpty
                ? 'Academic'
                : _cleanSingleLine(p.projectType),
            description: _formatSentence(_cleanParagraph(p.description)),
            technologies: _dedupeList(p.technologies),
            link: _cleanSingleLine(p.link),
          ),
        )
        .toList(growable: false);

    final formattedExperience = content.experience
        .where((e) => !e.isEmpty)
        .map(
          (e) => e.copyWith(
            experienceType: _cleanSingleLine(e.experienceType).isEmpty
                ? 'Internship'
                : _cleanSingleLine(e.experienceType),
            organization: _cleanSingleLine(e.organization),
            role: _cleanSingleLine(e.role),
            duration: _cleanSingleLine(e.duration),
            description: _formatSentence(_cleanParagraph(e.description)),
          ),
        )
        .toList(growable: false);

    final formattedCerts = content.certifications
        .where((c) => !c.isEmpty)
        .map(
          (c) => c.copyWith(
            title: _cleanSingleLine(c.title),
            issuer: _cleanSingleLine(c.issuer),
            date: _cleanSingleLine(c.date),
            credentialId: _cleanSingleLine(c.credentialId),
            link: _cleanSingleLine(c.link),
          ),
        )
        .toList(growable: false);

    final formattedTraining = content.training
        .where((t) => !t.isEmpty)
        .map(
          (t) => t.copyWith(
            title: _cleanSingleLine(t.title),
            provider: _cleanSingleLine(t.provider),
            duration: _cleanSingleLine(t.duration),
            details: _formatSentence(_cleanParagraph(t.details)),
          ),
        )
        .toList(growable: false);

    return content.copyWith(
      title: _cleanSingleLine(content.title).isEmpty
          ? 'My Resume'
          : _cleanSingleLine(content.title),
      personalInfo: formattedPersonal,
      professionalSummary: formattedSummary,
      education: formattedEdu,
      technicalSkills: _dedupeSkillGroups(content.technicalSkills),
      projects: formattedProjects,
      experience: formattedExperience,
      certifications: formattedCerts,
      training: formattedTraining,
    );
  }

  /// Validates the resume content before saving to Firestore.
  /// Returns an error message when invalid, or null when valid.
  static String? validateForSave(ResumeContent content) {
    if (content.personalInfo.fullName.trim().length < 2) {
      return 'Please enter your full name (at least 2 characters) before saving.';
    }
    final email = content.personalInfo.email.trim();
    if (email.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Please enter a valid email address before saving.';
    }
    for (final edu in content.education) {
      if (edu.cgpa != null && (edu.cgpa! < 0 || edu.cgpa! > 10)) {
        return 'CGPA must be between 0.0 and 10.0.';
      }
      if (edu.currentSemester != null &&
          (edu.currentSemester! < 1 || edu.currentSemester! > 8)) {
        return 'Semester must be between 1 and 8.';
      }
    }
    return null;
  }

  /// Deterministic rule-based completeness check.
  /// Clearly labelled as `SuggestionSource.ruleBased` (never disguised as AI).
  List<ResumeSuggestion> runRuleBasedCheck(ResumeContent content) {
    final now = DateTime.now().toUtc().toIso8601String();
    final suggestions = <ResumeSuggestion>[];

    void addHint({
      required String id,
      required String section,
      String? targetId,
      required String category,
      required String title,
      required String description,
    }) {
      suggestions.add(
        ResumeSuggestion(
          id: id,
          section: section,
          targetId: targetId,
          category: category,
          title: title,
          description: description,
          status: SuggestionStatus.pending,
          source: SuggestionSource.ruleBased,
          createdAt: now,
        ),
      );
    }

    if (content.personalInfo.phoneNumber.trim().isEmpty) {
      addHint(
        id: 'rule_missing_phone',
        section: ResumeSectionId.personalInfo.key,
        category: 'Missing Info',
        title: 'Add a phone number',
        description:
            'Recruiters need a direct phone number to coordinate interviews.',
      );
    }
    if (content.personalInfo.linkedinUrl.trim().isEmpty &&
        content.personalInfo.githubUrl.trim().isEmpty) {
      addHint(
        id: 'rule_missing_links',
        section: ResumeSectionId.personalInfo.key,
        category: 'Missing Info',
        title: 'Add professional links',
        description:
            'Consider adding your LinkedIn, GitHub, or portfolio URL if you have one.',
      );
    }
    if (content.professionalSummary.trim().isEmpty) {
      addHint(
        id: 'rule_missing_summary',
        section: ResumeSectionId.professionalSummary.key,
        category: 'Missing Section',
        title: 'Add a professional summary',
        description:
            'A short factual summary helps recruiters quickly understand your background and target roles.',
      );
    }
    if (content.education.any((e) => e.institution.trim().isEmpty)) {
      addHint(
        id: 'rule_missing_college',
        section: ResumeSectionId.education.key,
        category: 'Incomplete Section',
        title: 'Add college / institution name',
        description:
            'Your academic entry does not list an institution name yet. Add your college or university in the Education editor.',
      );
    }
    if (content.education.any((e) => e.degree.trim().isEmpty)) {
      addHint(
        id: 'rule_missing_degree',
        section: ResumeSectionId.education.key,
        category: 'Incomplete Section',
        title: 'Specify degree name',
        description:
            'Adding your degree (e.g., B.Tech) clarifies your academic qualification.',
      );
    }
    if (content.technicalSkills.isEmpty) {
      addHint(
        id: 'rule_missing_skills',
        section: ResumeSectionId.technicalSkills.key,
        category: 'Missing Section',
        title: 'Add technical skills',
        description:
            'List the programming languages, frameworks, and tools you have actually used.',
      );
    }
    if (content.projects.isEmpty) {
      addHint(
        id: 'rule_missing_projects',
        section: ResumeSectionId.projects.key,
        category: 'Missing Section',
        title: 'Include academic or personal projects',
        description:
            'Projects strengthen placement resumes, especially when you have limited work experience.',
      );
    } else {
      for (final project in content.projects) {
        if (project.description.trim().length < 50) {
          addHint(
            id: 'rule_short_proj_${project.id}',
            section: ResumeSectionId.projects.key,
            targetId: project.id,
            category: 'Clarity',
            title: 'Expand "${project.title.isEmpty ? 'Project' : project.title}" description',
            description:
                'This project description is brief. Explain what you built, your role, and the technologies used.',
          );
        }
        if (project.technologies.isEmpty) {
          addHint(
            id: 'rule_proj_tech_${project.id}',
            section: ResumeSectionId.projects.key,
            targetId: project.id,
            category: 'Technical Details',
            title: 'List technologies for "${project.title.isEmpty ? 'Project' : project.title}"',
            description:
                'Adding the languages, frameworks, or tools used makes projects easier to scan.',
          );
        }
      }
    }
    if (content.certifications.isEmpty) {
      addHint(
        id: 'rule_no_certs',
        section: ResumeSectionId.certifications.key,
        category: 'Optional Section',
        title: 'Certifications section is empty',
        description:
            'This section is currently omitted. Add verified certifications if you have completed any.',
      );
    }
    return suggestions;
  }

  /// Constructs a strictly factual summary from real profile fields only.
  /// Returns empty string when insufficient factual data is available.
  String _buildFactualSummary(ValidatedResumeInput input) {
    final hasDept = input.department.isNotEmpty;
    final hasSkills =
        input.skills.isNotEmpty || input.programmingLanguages.isNotEmpty;
    final hasPrefs = input.careerPreferences.isNotEmpty;
    final hasProjects = input.projects.isNotEmpty;

    if (!hasDept && !hasSkills && !hasPrefs && !hasProjects) {
      return '';
    }

    final parts = <String>[];
    if (hasDept) {
      final degreePrefix = input.degree.isNotEmpty ? '${input.degree} ' : '';
      final batchSuffix =
          input.academicYear.isNotEmpty ? ' (Batch ${input.academicYear})' : '';
      parts.add('$degreePrefix${input.department} student$batchSuffix');
    } else {
      parts.add('Student');
    }

    if (hasPrefs) {
      final roles = input.careerPreferences.take(2).join(' and ');
      parts.add('interested in $roles roles');
    } else if (input.interests.isNotEmpty) {
      final topInterests = input.interests.take(2).join(' and ');
      parts.add('with interests in $topInterests');
    }

    var sentence = parts.join(' ');
    final combinedSkills =
        _dedupeList([...input.programmingLanguages, ...input.skills]);
    if (combinedSkills.isNotEmpty) {
      final shown = combinedSkills.take(5).join(', ');
      sentence = '$sentence. Skilled in $shown';
    }
    if (hasProjects) {
      final count = input.projects.length;
      final label = count == 1 ? 'project' : 'projects';
      sentence = '$sentence, with hands-on work across $count academic/personal $label';
    }
    return '${sentence.trim()}.';
  }

  ResumeSkillGroups _categorizeSkills({
    required List<String> skills,
    required List<String> explicitLanguages,
  }) {
    final languages = _dedupeList(explicitLanguages);
    final frameworks = <String>[];
    final others = <String>[];
    final seenLower = languages.map((e) => e.toLowerCase()).toSet();

    for (final raw in skills) {
      final cleaned = _cleanSingleLine(raw);
      if (cleaned.isEmpty) continue;
      final lower = cleaned.toLowerCase();
      if (seenLower.contains(lower)) continue;
      seenLower.add(lower);

      if (_knownProgrammingLanguages.contains(lower)) {
        languages.add(cleaned);
      } else if (_knownFrameworksAndTools.contains(lower)) {
        frameworks.add(cleaned);
      } else {
        others.add(cleaned);
      }
    }

    return ResumeSkillGroups(
      programmingLanguages: languages,
      frameworksAndTools: frameworks,
      otherSkills: others,
    );
  }

  static ResumeSkillGroups _dedupeSkillGroups(ResumeSkillGroups groups) {
    final langs = _dedupeList(groups.programmingLanguages);
    final seen = langs.map((e) => e.toLowerCase()).toSet();

    final frameworks = <String>[];
    for (final s in _dedupeList(groups.frameworksAndTools)) {
      if (seen.add(s.toLowerCase())) frameworks.add(s);
    }

    final others = <String>[];
    for (final s in _dedupeList(groups.otherSkills)) {
      if (seen.add(s.toLowerCase())) others.add(s);
    }

    return ResumeSkillGroups(
      programmingLanguages: langs,
      frameworksAndTools: frameworks,
      otherSkills: others,
    );
  }

  static List<ResumeSectionId> _normalizeOrder(List<ResumeSectionId> rawOrder) {
    final result = <ResumeSectionId>[];
    for (final item in rawOrder) {
      if (!result.contains(item)) result.add(item);
    }
    for (final fallback in defaultSectionOrder) {
      if (!result.contains(fallback)) result.add(fallback);
    }
    return result;
  }

  static List<String> _collectContentWarnings(ResumeContent content) {
    final warnings = <String>[];
    if (content.personalInfo.fullName.trim().isEmpty) {
      warnings.add('Full name is missing.');
    }
    if (content.personalInfo.email.trim().isEmpty) {
      warnings.add('Email address is missing.');
    }
    if (content.education.isEmpty) {
      warnings.add('Education section is omitted because no entries exist.');
    }
    return warnings;
  }

  static List<String> _dedupeList(List<String> values) {
    final seen = <String>{};
    final out = <String>[];
    for (final v in values) {
      final cleaned = _cleanSingleLine(v);
      if (cleaned.isEmpty) continue;
      if (seen.add(cleaned.toLowerCase())) {
        out.add(cleaned);
      }
    }
    return out;
  }

  static String _cleanSingleLine(String raw) =>
      raw.replaceAll(RegExp(r'\s+'), ' ').trim();

  static String _cleanParagraph(String raw) {
    final lines = raw
        .split(RegExp(r'\r?\n'))
        .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trim())
        .where((line) => line.isNotEmpty)
        .toList();
    return lines.join('\n');
  }

  static String _cleanUrl(
    String raw,
    List<String> warnings,
    String label,
  ) {
    final cleaned = _cleanSingleLine(raw);
    if (cleaned.isEmpty) return '';
    final normalized = cleaned.startsWith('http://') ||
            cleaned.startsWith('https://')
        ? cleaned
        : 'https://$cleaned';
    final parsed = Uri.tryParse(normalized);
    if (parsed == null || parsed.host.isEmpty || !parsed.host.contains('.')) {
      warnings.add('$label format appears invalid; please verify it.');
      return cleaned;
    }
    return cleaned;
  }

  static String _formatSentence(String raw) {
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return '';
    final first = cleaned[0].toUpperCase();
    return '$first${cleaned.substring(1)}';
  }
}
