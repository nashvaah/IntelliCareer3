import 'package:flutter/foundation.dart';

/// Ordered sections supported by the Rule-Based Resume Generation Algorithm.
enum ResumeSectionId {
  personalInfo('personal_info', 'Personal Information'),
  professionalSummary('professional_summary', 'Professional Summary'),
  education('education', 'Education'),
  technicalSkills('technical_skills', 'Technical Skills'),
  projects('projects', 'Projects'),
  experience('experience', 'Experience'),
  certifications('certifications', 'Certifications'),
  training('training', 'Training & Workshops');

  const ResumeSectionId(this.key, this.displayTitle);

  final String key;
  final String displayTitle;

  static ResumeSectionId? fromKey(String? raw) {
    if (raw == null) return null;
    for (final value in ResumeSectionId.values) {
      if (value.key == raw) return value;
    }
    return null;
  }
}

/// Supported resume visual templates shared by Preview and PDF export.
enum ResumeTemplate {
  classicProfessional('classic_professional', 'Classic Professional'),
  modernClean('modern_clean', 'Modern Clean');

  const ResumeTemplate(this.key, this.displayName);

  final String key;
  final String displayName;

  static ResumeTemplate fromKey(String? raw) {
    for (final value in ResumeTemplate.values) {
      if (value.key == raw) return value;
    }
    return ResumeTemplate.classicProfessional;
  }
}

enum SuggestionStatus {
  pending('pending'),
  accepted('accepted'),
  rejected('rejected');

  const SuggestionStatus(this.key);
  final String key;

  static SuggestionStatus fromKey(String? raw) {
    for (final value in SuggestionStatus.values) {
      if (value.key == raw) return value;
    }
    return SuggestionStatus.pending;
  }
}

enum SuggestionSource {
  gemini('gemini', 'Gemini AI'),
  ruleBased('rule_based', 'Rule-Based Check');

  const SuggestionSource(this.key, this.label);
  final String key;
  final String label;

  static SuggestionSource fromKey(String? raw) {
    for (final value in SuggestionSource.values) {
      if (value.key == raw) return value;
    }
    return SuggestionSource.ruleBased;
  }
}

/// Personal contact details inside a generated resume.
@immutable
class ResumePersonalInfo {
  const ResumePersonalInfo({
    this.fullName = '',
    this.email = '',
    this.phoneNumber = '',
    this.location = '',
    this.linkedinUrl = '',
    this.githubUrl = '',
    this.portfolioUrl = '',
  });

  final String fullName;
  final String email;
  final String phoneNumber;
  final String location;
  final String linkedinUrl;
  final String githubUrl;
  final String portfolioUrl;

  bool get isEmpty =>
      fullName.trim().isEmpty &&
      email.trim().isEmpty &&
      phoneNumber.trim().isEmpty &&
      location.trim().isEmpty &&
      linkedinUrl.trim().isEmpty &&
      githubUrl.trim().isEmpty &&
      portfolioUrl.trim().isEmpty;

  List<String> get formattedContactParts => [
        if (email.trim().isNotEmpty) email.trim(),
        if (phoneNumber.trim().isNotEmpty) phoneNumber.trim(),
        if (location.trim().isNotEmpty) location.trim(),
        if (linkedinUrl.trim().isNotEmpty) linkedinUrl.trim(),
        if (githubUrl.trim().isNotEmpty) githubUrl.trim(),
        if (portfolioUrl.trim().isNotEmpty) portfolioUrl.trim(),
      ];

  ResumePersonalInfo copyWith({
    String? fullName,
    String? email,
    String? phoneNumber,
    String? location,
    String? linkedinUrl,
    String? githubUrl,
    String? portfolioUrl,
  }) {
    return ResumePersonalInfo(
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      location: location ?? this.location,
      linkedinUrl: linkedinUrl ?? this.linkedinUrl,
      githubUrl: githubUrl ?? this.githubUrl,
      portfolioUrl: portfolioUrl ?? this.portfolioUrl,
    );
  }

  Map<String, dynamic> toMap() => {
        'full_name': fullName.trim(),
        'email': email.trim(),
        'phone_number': phoneNumber.trim(),
        'location': location.trim(),
        'linkedin_url': linkedinUrl.trim(),
        'github_url': githubUrl.trim(),
        'portfolio_url': portfolioUrl.trim(),
      };

  factory ResumePersonalInfo.fromMap(Map<String, dynamic> map) {
    return ResumePersonalInfo(
      fullName: (map['full_name'] as String?) ?? '',
      email: (map['email'] as String?) ?? '',
      phoneNumber: (map['phone_number'] as String?) ?? '',
      location: (map['location'] as String?) ?? '',
      linkedinUrl: (map['linkedin_url'] as String?) ?? '',
      githubUrl: (map['github_url'] as String?) ?? '',
      portfolioUrl: (map['portfolio_url'] as String?) ?? '',
    );
  }
}

/// Education entry mapped from `student_profiles` or edited for the resume.
@immutable
class ResumeEducationEntry {
  const ResumeEducationEntry({
    required this.id,
    this.degree = '',
    this.department = '',
    this.institution = '',
    this.academicYear = '',
    this.currentSemester,
    this.cgpa,
    this.highlights = '',
  });

  final String id;
  final String degree;
  final String department;
  final String institution;
  final String academicYear;
  final int? currentSemester;
  final double? cgpa;
  final String highlights;

  bool get isEmpty =>
      degree.trim().isEmpty &&
      department.trim().isEmpty &&
      institution.trim().isEmpty &&
      academicYear.trim().isEmpty &&
      currentSemester == null &&
      cgpa == null &&
      highlights.trim().isEmpty;

  String get formattedTitle {
    final parts = [
      if (degree.trim().isNotEmpty) degree.trim(),
      if (department.trim().isNotEmpty) department.trim(),
    ];
    return parts.join(' — ');
  }

  String get formattedMeta {
    final parts = <String>[];
    if (academicYear.trim().isNotEmpty) {
      parts.add('Batch ${academicYear.trim()}');
    }
    if (currentSemester != null && currentSemester! > 0) {
      parts.add('Semester $currentSemester');
    }
    if (cgpa != null && cgpa! >= 0 && cgpa! <= 10) {
      parts.add('CGPA: ${cgpa!.toStringAsFixed(2)} / 10');
    }
    return parts.join(' • ');
  }

  ResumeEducationEntry copyWith({
    String? degree,
    String? department,
    String? institution,
    String? academicYear,
    int? currentSemester,
    bool clearSemester = false,
    double? cgpa,
    bool clearCgpa = false,
    String? highlights,
  }) {
    return ResumeEducationEntry(
      id: id,
      degree: degree ?? this.degree,
      department: department ?? this.department,
      institution: institution ?? this.institution,
      academicYear: academicYear ?? this.academicYear,
      currentSemester:
          clearSemester ? null : (currentSemester ?? this.currentSemester),
      cgpa: clearCgpa ? null : (cgpa ?? this.cgpa),
      highlights: highlights ?? this.highlights,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'degree': degree.trim(),
        'department': department.trim(),
        'institution': institution.trim(),
        'academic_year': academicYear.trim(),
        'current_semester': currentSemester,
        'cgpa': cgpa,
        'highlights': highlights.trim(),
      };

  factory ResumeEducationEntry.fromMap(Map<String, dynamic> map) {
    return ResumeEducationEntry(
      id: (map['id'] as String?) ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      degree: (map['degree'] as String?) ?? '',
      department: (map['department'] as String?) ?? '',
      institution: (map['institution'] as String?) ?? '',
      academicYear: (map['academic_year'] as String?) ?? '',
      currentSemester: (map['current_semester'] as num?)?.toInt(),
      cgpa: (map['cgpa'] as num?)?.toDouble(),
      highlights: (map['highlights'] as String?) ?? '',
    );
  }
}

/// Categorized technical skills rendered without inventing unprovided skills.
@immutable
class ResumeSkillGroups {
  const ResumeSkillGroups({
    this.programmingLanguages = const [],
    this.frameworksAndTools = const [],
    this.otherSkills = const [],
  });

  final List<String> programmingLanguages;
  final List<String> frameworksAndTools;
  final List<String> otherSkills;

  bool get isEmpty =>
      programmingLanguages.isEmpty &&
      frameworksAndTools.isEmpty &&
      otherSkills.isEmpty;

  List<String> get allSkills => [
        ...programmingLanguages,
        ...frameworksAndTools,
        ...otherSkills,
      ];

  /// Only non-empty groups are emitted into the preview and PDF.
  List<MapEntry<String, List<String>>> get nonEmptyGroups => [
        if (programmingLanguages.isNotEmpty)
          MapEntry('Programming Languages', programmingLanguages),
        if (frameworksAndTools.isNotEmpty)
          MapEntry('Frameworks & Tools', frameworksAndTools),
        if (otherSkills.isNotEmpty)
          MapEntry('Core Technical Skills', otherSkills),
      ];

  ResumeSkillGroups copyWith({
    List<String>? programmingLanguages,
    List<String>? frameworksAndTools,
    List<String>? otherSkills,
  }) {
    return ResumeSkillGroups(
      programmingLanguages: programmingLanguages ?? this.programmingLanguages,
      frameworksAndTools: frameworksAndTools ?? this.frameworksAndTools,
      otherSkills: otherSkills ?? this.otherSkills,
    );
  }

  Map<String, dynamic> toMap() => {
        'programming_languages': programmingLanguages,
        'frameworks_and_tools': frameworksAndTools,
        'other_skills': otherSkills,
      };

  factory ResumeSkillGroups.fromMap(Map<String, dynamic> map) {
    List<String> readList(String key) => (map[key] as List<dynamic>?)
            ?.map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const [];
    return ResumeSkillGroups(
      programmingLanguages: readList('programming_languages'),
      frameworksAndTools: readList('frameworks_and_tools'),
      otherSkills: readList('other_skills'),
    );
  }
}

@immutable
class ResumeProjectEntry {
  const ResumeProjectEntry({
    required this.id,
    this.title = '',
    this.projectType = 'Academic',
    this.description = '',
    this.technologies = const [],
    this.link = '',
  });

  final String id;
  final String title;
  final String projectType;
  final String description;
  final List<String> technologies;
  final String link;

  bool get isEmpty => title.trim().isEmpty && description.trim().isEmpty;

  ResumeProjectEntry copyWith({
    String? title,
    String? projectType,
    String? description,
    List<String>? technologies,
    String? link,
  }) {
    return ResumeProjectEntry(
      id: id,
      title: title ?? this.title,
      projectType: projectType ?? this.projectType,
      description: description ?? this.description,
      technologies: technologies ?? this.technologies,
      link: link ?? this.link,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title.trim(),
        'project_type': projectType.trim(),
        'description': description.trim(),
        'technologies': technologies,
        'link': link.trim(),
      };

  factory ResumeProjectEntry.fromMap(Map<String, dynamic> map) {
    return ResumeProjectEntry(
      id: (map['id'] as String?) ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      title: (map['title'] as String?) ?? '',
      projectType: (map['project_type'] as String?) ?? 'Academic',
      description: (map['description'] as String?) ?? '',
      technologies: (map['technologies'] as List<dynamic>?)
              ?.map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const [],
      link: (map['link'] as String?) ?? '',
    );
  }
}

@immutable
class ResumeExperienceEntry {
  const ResumeExperienceEntry({
    required this.id,
    this.experienceType = 'Internship',
    this.organization = '',
    this.role = '',
    this.duration = '',
    this.description = '',
  });

  final String id;
  final String experienceType;
  final String organization;
  final String role;
  final String duration;
  final String description;

  bool get isEmpty => role.trim().isEmpty && organization.trim().isEmpty;

  ResumeExperienceEntry copyWith({
    String? experienceType,
    String? organization,
    String? role,
    String? duration,
    String? description,
  }) {
    return ResumeExperienceEntry(
      id: id,
      experienceType: experienceType ?? this.experienceType,
      organization: organization ?? this.organization,
      role: role ?? this.role,
      duration: duration ?? this.duration,
      description: description ?? this.description,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'experience_type': experienceType.trim(),
        'organization': organization.trim(),
        'role': role.trim(),
        'duration': duration.trim(),
        'description': description.trim(),
      };

  factory ResumeExperienceEntry.fromMap(Map<String, dynamic> map) {
    return ResumeExperienceEntry(
      id: (map['id'] as String?) ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      experienceType: (map['experience_type'] as String?) ?? 'Internship',
      organization: (map['organization'] as String?) ?? '',
      role: (map['role'] as String?) ?? '',
      duration: (map['duration'] as String?) ?? '',
      description: (map['description'] as String?) ?? '',
    );
  }
}

@immutable
class ResumeCertificationEntry {
  const ResumeCertificationEntry({
    required this.id,
    this.title = '',
    this.issuer = '',
    this.date = '',
    this.credentialId = '',
    this.link = '',
  });

  final String id;
  final String title;
  final String issuer;
  final String date;
  final String credentialId;
  final String link;

  bool get isEmpty => title.trim().isEmpty;

  ResumeCertificationEntry copyWith({
    String? title,
    String? issuer,
    String? date,
    String? credentialId,
    String? link,
  }) {
    return ResumeCertificationEntry(
      id: id,
      title: title ?? this.title,
      issuer: issuer ?? this.issuer,
      date: date ?? this.date,
      credentialId: credentialId ?? this.credentialId,
      link: link ?? this.link,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title.trim(),
        'issuer': issuer.trim(),
        'date': date.trim(),
        'credential_id': credentialId.trim(),
        'link': link.trim(),
      };

  factory ResumeCertificationEntry.fromMap(Map<String, dynamic> map) {
    return ResumeCertificationEntry(
      id: (map['id'] as String?) ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      title: (map['title'] as String?) ?? '',
      issuer: (map['issuer'] as String?) ?? '',
      date: (map['date'] as String?) ?? '',
      credentialId: (map['credential_id'] as String?) ?? '',
      link: (map['link'] as String?) ?? '',
    );
  }
}

@immutable
class ResumeTrainingEntry {
  const ResumeTrainingEntry({
    required this.id,
    this.title = '',
    this.provider = '',
    this.duration = '',
    this.details = '',
  });

  final String id;
  final String title;
  final String provider;
  final String duration;
  final String details;

  bool get isEmpty => title.trim().isEmpty;

  ResumeTrainingEntry copyWith({
    String? title,
    String? provider,
    String? duration,
    String? details,
  }) {
    return ResumeTrainingEntry(
      id: id,
      title: title ?? this.title,
      provider: provider ?? this.provider,
      duration: duration ?? this.duration,
      details: details ?? this.details,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title.trim(),
        'provider': provider.trim(),
        'duration': duration.trim(),
        'details': details.trim(),
      };

  factory ResumeTrainingEntry.fromMap(Map<String, dynamic> map) {
    return ResumeTrainingEntry(
      id: (map['id'] as String?) ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      title: (map['title'] as String?) ?? '',
      provider: (map['provider'] as String?) ?? '',
      duration: (map['duration'] as String?) ?? '',
      details: (map['details'] as String?) ?? '',
    );
  }
}

/// Additional resume-specific fields not stored in `student_profiles`.
@immutable
class ResumeExtras {
  const ResumeExtras({
    this.title,
    this.location = '',
    this.linkedinUrl = '',
    this.githubUrl = '',
    this.portfolioUrl = '',
    this.degree = '',
    this.institution = '',
    this.educationHighlights = '',
    this.professionalSummary = '',
    this.programmingLanguages = const [],
    this.certifications = const [],
    this.trainingWorkshops = const [],
    this.additionalEducation = const [],
  });

  final String? title;
  final String location;
  final String linkedinUrl;
  final String githubUrl;
  final String portfolioUrl;
  final String degree;
  final String institution;
  final String educationHighlights;
  final String professionalSummary;
  final List<String> programmingLanguages;
  final List<ResumeCertificationEntry> certifications;
  final List<ResumeTrainingEntry> trainingWorkshops;
  final List<ResumeEducationEntry> additionalEducation;
}

/// Audit metadata describing how the Rule-Based Resume Generation Algorithm ran.
@immutable
class ResumeGenerationMetadata {
  const ResumeGenerationMetadata({
    this.algorithm = 'rule_based_v1',
    this.includedSections = const [],
    this.omittedSections = const [],
    this.validationWarnings = const [],
    this.generatedAt = '',
  });

  final String algorithm;
  final List<String> includedSections;
  final List<String> omittedSections;
  final List<String> validationWarnings;
  final String generatedAt;

  Map<String, dynamic> toMap() => {
        'algorithm': algorithm,
        'included_sections': includedSections,
        'omitted_sections': omittedSections,
        'validation_warnings': validationWarnings,
        'generated_at': generatedAt,
      };

  factory ResumeGenerationMetadata.fromMap(Map<String, dynamic> map) {
    List<String> readList(String key) => (map[key] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const [];
    return ResumeGenerationMetadata(
      algorithm: (map['algorithm'] as String?) ?? 'rule_based_v1',
      includedSections: readList('included_sections'),
      omittedSections: readList('omitted_sections'),
      validationWarnings: readList('validation_warnings'),
      generatedAt: (map['generated_at'] as String?) ?? '',
    );
  }
}

/// Unified structured resume content consumed consistently by:
/// - Rule-Based Resume Generator
/// - Resume Editor
/// - Resume Preview
/// - PDF Export
/// - Cloud Firestore `resumes` collection
/// - Gemini AI Assistance endpoints
@immutable
class ResumeContent {
  const ResumeContent({
    this.title = 'My Resume',
    this.personalInfo = const ResumePersonalInfo(),
    this.professionalSummary = '',
    this.education = const [],
    this.technicalSkills = const ResumeSkillGroups(),
    this.projects = const [],
    this.experience = const [],
    this.certifications = const [],
    this.training = const [],
    this.activeSections = const [],
    this.sectionOrder = ResumeSectionId.values,
    this.generationMetadata = const ResumeGenerationMetadata(),
  });

  final String title;
  final ResumePersonalInfo personalInfo;
  final String professionalSummary;
  final List<ResumeEducationEntry> education;
  final ResumeSkillGroups technicalSkills;
  final List<ResumeProjectEntry> projects;
  final List<ResumeExperienceEntry> experience;
  final List<ResumeCertificationEntry> certifications;
  final List<ResumeTrainingEntry> training;
  final List<ResumeSectionId> activeSections;
  final List<ResumeSectionId> sectionOrder;
  final ResumeGenerationMetadata generationMetadata;

  bool hasSectionData(ResumeSectionId section) {
    return switch (section) {
      ResumeSectionId.personalInfo => !personalInfo.isEmpty,
      ResumeSectionId.professionalSummary =>
        professionalSummary.trim().isNotEmpty,
      ResumeSectionId.education => education.any((e) => !e.isEmpty),
      ResumeSectionId.technicalSkills => !technicalSkills.isEmpty,
      ResumeSectionId.projects => projects.any((e) => !e.isEmpty),
      ResumeSectionId.experience => experience.any((e) => !e.isEmpty),
      ResumeSectionId.certifications => certifications.any((e) => !e.isEmpty),
      ResumeSectionId.training => training.any((e) => !e.isEmpty),
    };
  }

  /// Returns non-empty sections strictly ordered by [sectionOrder].
  List<ResumeSectionId> get orderedActiveSections {
    final result = <ResumeSectionId>[];
    for (final section in sectionOrder) {
      if (hasSectionData(section) && !result.contains(section)) {
        result.add(section);
      }
    }
    return result;
  }

  ResumeContent copyWith({
    String? title,
    ResumePersonalInfo? personalInfo,
    String? professionalSummary,
    List<ResumeEducationEntry>? education,
    ResumeSkillGroups? technicalSkills,
    List<ResumeProjectEntry>? projects,
    List<ResumeExperienceEntry>? experience,
    List<ResumeCertificationEntry>? certifications,
    List<ResumeTrainingEntry>? training,
    List<ResumeSectionId>? activeSections,
    List<ResumeSectionId>? sectionOrder,
    ResumeGenerationMetadata? generationMetadata,
  }) {
    return ResumeContent(
      title: title ?? this.title,
      personalInfo: personalInfo ?? this.personalInfo,
      professionalSummary: professionalSummary ?? this.professionalSummary,
      education: education ?? this.education,
      technicalSkills: technicalSkills ?? this.technicalSkills,
      projects: projects ?? this.projects,
      experience: experience ?? this.experience,
      certifications: certifications ?? this.certifications,
      training: training ?? this.training,
      activeSections: activeSections ?? this.activeSections,
      sectionOrder: sectionOrder ?? this.sectionOrder,
      generationMetadata: generationMetadata ?? this.generationMetadata,
    );
  }

  Map<String, dynamic> toMap() => {
        'title': title.trim().isEmpty ? 'My Resume' : title.trim(),
        'personal_info': personalInfo.toMap(),
        'professional_summary': professionalSummary.trim(),
        'education': education.map((e) => e.toMap()).toList(),
        'technical_skills': technicalSkills.toMap(),
        'projects': projects.map((e) => e.toMap()).toList(),
        'experience': experience.map((e) => e.toMap()).toList(),
        'certifications': certifications.map((e) => e.toMap()).toList(),
        'training': training.map((e) => e.toMap()).toList(),
        'active_sections': activeSections.map((e) => e.key).toList(),
        'section_order': sectionOrder.map((e) => e.key).toList(),
        'generation_metadata': generationMetadata.toMap(),
      };

  factory ResumeContent.fromMap(Map<String, dynamic> map) {
    List<T> readObjects<T>(
      String key,
      T Function(Map<String, dynamic>) parser,
    ) {
      final raw = map[key];
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((e) => parser(Map<String, dynamic>.from(e)))
          .toList();
    }

    List<ResumeSectionId> readSections(
      String key, {
      required List<ResumeSectionId> fallback,
    }) {
      final raw = map[key];
      if (raw is! List) return fallback;
      final parsed = raw
          .map((e) => ResumeSectionId.fromKey(e.toString()))
          .whereType<ResumeSectionId>()
          .toList();
      return parsed.isEmpty ? fallback : parsed;
    }

    final personalRaw = map['personal_info'];
    final skillsRaw = map['technical_skills'];
    final metaRaw = map['generation_metadata'];

    final content = ResumeContent(
      title: (map['title'] as String?) ?? 'My Resume',
      personalInfo: personalRaw is Map
          ? ResumePersonalInfo.fromMap(Map<String, dynamic>.from(personalRaw))
          : const ResumePersonalInfo(),
      professionalSummary: (map['professional_summary'] as String?) ?? '',
      education: readObjects('education', ResumeEducationEntry.fromMap),
      technicalSkills: skillsRaw is Map
          ? ResumeSkillGroups.fromMap(Map<String, dynamic>.from(skillsRaw))
          : const ResumeSkillGroups(),
      projects: readObjects('projects', ResumeProjectEntry.fromMap),
      experience: readObjects('experience', ResumeExperienceEntry.fromMap),
      certifications:
          readObjects('certifications', ResumeCertificationEntry.fromMap),
      training: readObjects('training', ResumeTrainingEntry.fromMap),
      sectionOrder: readSections(
        'section_order',
        fallback: ResumeSectionId.values,
      ),
      activeSections: readSections(
        'active_sections',
        fallback: const [],
      ),
      generationMetadata: metaRaw is Map
          ? ResumeGenerationMetadata.fromMap(Map<String, dynamic>.from(metaRaw))
          : const ResumeGenerationMetadata(),
    );

    return content.activeSections.isEmpty
        ? content.copyWith(activeSections: content.orderedActiveSections)
        : content;
  }
}

/// Improvement suggestion stored in `resumes/{resume_id}.improvement_suggestions`.
@immutable
class ResumeSuggestion {
  const ResumeSuggestion({
    required this.id,
    required this.section,
    this.targetId,
    required this.category,
    required this.title,
    required this.description,
    this.originalText = '',
    this.suggestedText = '',
    this.status = SuggestionStatus.pending,
    this.source = SuggestionSource.gemini,
    this.createdAt = '',
  });

  final String id;
  final String section;
  final String? targetId;
  final String category;
  final String title;
  final String description;
  final String originalText;
  final String suggestedText;
  final SuggestionStatus status;
  final SuggestionSource source;
  final String createdAt;

  bool get canApplyText => suggestedText.trim().isNotEmpty;

  ResumeSuggestion copyWith({
    SuggestionStatus? status,
  }) {
    return ResumeSuggestion(
      id: id,
      section: section,
      targetId: targetId,
      category: category,
      title: title,
      description: description,
      originalText: originalText,
      suggestedText: suggestedText,
      status: status ?? this.status,
      source: source,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'section': section,
        'target_id': targetId,
        'category': category,
        'title': title,
        'description': description,
        'original_text': originalText,
        'suggested_text': suggestedText,
        'status': status.key,
        'source': source.key,
        'created_at': createdAt,
      };

  factory ResumeSuggestion.fromMap(Map<String, dynamic> map) {
    return ResumeSuggestion(
      id: (map['id'] as String?) ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      section: (map['section'] as String?) ?? 'general',
      targetId: map['target_id'] as String?,
      category: (map['category'] as String?) ?? 'Improvement',
      title: (map['title'] as String?) ?? '',
      description: (map['description'] as String?) ?? '',
      originalText: (map['original_text'] as String?) ?? '',
      suggestedText: (map['suggested_text'] as String?) ?? '',
      status: SuggestionStatus.fromKey(map['status'] as String?),
      source: SuggestionSource.fromKey(map['source'] as String?),
      createdAt: (map['created_at'] as String?) ?? '',
    );
  }
}

/// SDD-aligned Resume document stored in Cloud Firestore under `resumes/{resume_id}`.
@immutable
class ResumeRecord {
  const ResumeRecord({
    required this.resumeId,
    required this.userId,
    required this.resumeContent,
    this.resumeFileUrl,
    this.templateName = 'classic_professional',
    this.improvementSuggestions = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  final String resumeId;
  final String userId;
  final ResumeContent resumeContent;

  /// Private Firebase Storage path (`resumes/{uid}/{resume_id}.pdf`).
  /// Never stores a public download URL with an access token.
  final String? resumeFileUrl;
  final String templateName;
  final List<ResumeSuggestion> improvementSuggestions;
  final DateTime createdAt;
  final DateTime updatedAt;

  ResumeTemplate get template => ResumeTemplate.fromKey(templateName);

  ResumeRecord copyWith({
    ResumeContent? resumeContent,
    String? resumeFileUrl,
    bool clearResumeFileUrl = false,
    String? templateName,
    List<ResumeSuggestion>? improvementSuggestions,
    DateTime? updatedAt,
  }) {
    return ResumeRecord(
      resumeId: resumeId,
      userId: userId,
      resumeContent: resumeContent ?? this.resumeContent,
      resumeFileUrl:
          clearResumeFileUrl ? null : (resumeFileUrl ?? this.resumeFileUrl),
      templateName: templateName ?? this.templateName,
      improvementSuggestions:
          improvementSuggestions ?? this.improvementSuggestions,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toFirestoreMap() => {
        'resume_id': resumeId,
        'user_id': userId,
        'resume_content': resumeContent.toMap(),
        'resume_file_url': resumeFileUrl,
        'template_name': templateName,
        'improvement_suggestions':
            improvementSuggestions.map((e) => e.toMap()).toList(),
        'created_at': createdAt.toUtc().toIso8601String(),
        'updated_at': updatedAt.toUtc().toIso8601String(),
      };

  factory ResumeRecord.fromFirestore(
    Map<String, dynamic> map, {
    String? documentId,
  }) {
    final contentRaw = map['resume_content'];
    final suggestionsRaw = map['improvement_suggestions'];

    DateTime parseDate(dynamic raw) {
      if (raw is DateTime) return raw;
      if (raw is String) {
        return DateTime.tryParse(raw) ?? DateTime.now().toUtc();
      }
      if (raw != null && raw.toString().contains('Timestamp')) {
        try {
          return (raw as dynamic).toDate() as DateTime;
        } catch (_) {}
      }
      return DateTime.now().toUtc();
    }

    return ResumeRecord(
      resumeId: (map['resume_id'] as String?) ?? documentId ?? '',
      userId: (map['user_id'] as String?) ?? '',
      resumeContent: contentRaw is Map
          ? ResumeContent.fromMap(Map<String, dynamic>.from(contentRaw))
          : const ResumeContent(),
      resumeFileUrl: map['resume_file_url'] as String?,
      templateName:
          (map['template_name'] as String?) ?? 'classic_professional',
      improvementSuggestions: suggestionsRaw is List
          ? suggestionsRaw
              .whereType<Map>()
              .map(
                (e) => ResumeSuggestion.fromMap(Map<String, dynamic>.from(e)),
              )
              .toList()
          : const [],
      createdAt: parseDate(map['created_at']),
      updatedAt: parseDate(map['updated_at']),
    );
  }
}
