import 'student_profile.dart';
import 'user_profile.dart';

DateTime? _parsePlacementDate(dynamic raw) {
  if (raw is DateTime) return raw;
  if (raw is String) return DateTime.tryParse(raw);
  if (raw != null && raw.toString().contains('Timestamp')) {
    try {
      return (raw as dynamic).toDate() as DateTime?;
    } catch (_) {
      return null;
    }
  }
  return null;
}

String _str(dynamic raw, [String fallback = '']) {
  if (raw == null) return fallback;
  return raw.toString().trim();
}

List<String> _strList(dynamic raw) {
  if (raw is List) {
    return raw
        .where((e) => e != null)
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }
  return const [];
}

double? _dbl(dynamic raw) {
  if (raw is num) return raw.toDouble();
  if (raw is String) return double.tryParse(raw.trim());
  return null;
}

int? _int(dynamic raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  if (raw is String) return int.tryParse(raw.trim());
  return null;
}

String normalizeCompanyKey(String name) =>
    name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Company record stored at `companies/{companyId}`.
class CompanyRecord {
  const CompanyRecord({
    required this.id,
    required this.name,
    this.industry = '',
    this.website = '',
    this.location = '',
    this.logoUrl = '',
    this.contactName = '',
    this.contactDesignation = '',
    this.contactEmail = '',
    this.contactPhone = '',
    this.description = '',
    this.createdByUid = '',
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String industry;
  final String website;
  final String location;
  final String logoUrl;
  final String contactName;
  final String contactDesignation;
  final String contactEmail;
  final String contactPhone;
  final String description;
  final String createdByUid;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  String get nameNormalized => normalizeCompanyKey(name);

  factory CompanyRecord.fromMap(
    Map<String, dynamic> map, {
    required String id,
  }) {
    return CompanyRecord(
      id: id,
      name: _str(map['name']),
      industry: _str(map['industry']),
      website: _str(map['website']),
      location: _str(map['location']),
      logoUrl: _str(map['logoUrl']),
      contactName: _str(map['contactName']),
      contactDesignation: _str(map['contactDesignation']),
      contactEmail: _str(map['contactEmail']),
      contactPhone: _str(map['contactPhone']),
      description: _str(map['description']),
      createdByUid: _str(map['createdByUid']),
      createdAt: _parsePlacementDate(map['createdAt']),
      updatedAt: _parsePlacementDate(map['updatedAt']),
    );
  }

  Map<String, dynamic> toFirestoreMap({Object? serverTimestamp}) {
    return {
      'name': name.trim(),
      'nameNormalized': nameNormalized,
      'industry': industry.trim(),
      'website': website.trim(),
      'location': location.trim(),
      'logoUrl': logoUrl.trim(),
      'contactName': contactName.trim(),
      'contactDesignation': contactDesignation.trim(),
      'contactEmail': contactEmail.trim(),
      'contactPhone': contactPhone.trim(),
      'description': description.trim(),
      'createdByUid': createdByUid,
      'createdAt':
          serverTimestamp ??
          (createdAt ?? DateTime.now().toUtc()).toIso8601String(),
      'updatedAt':
          serverTimestamp ??
          (updatedAt ?? DateTime.now().toUtc()).toIso8601String(),
    };
  }
}

/// Communication/follow-up log stored at `companies/{companyId}/communications/{id}`.
class CompanyCommunication {
  const CompanyCommunication({
    required this.id,
    required this.companyId,
    required this.subject,
    required this.representative,
    required this.notes,
    required this.status,
    this.communicationDate,
    this.followUpDate,
    this.recordedByUid = '',
  });

  final String id;
  final String companyId;
  final String subject;
  final String representative;
  final String notes;
  final String status; // 'Logged' | 'Follow-up Pending' | 'Completed'
  final DateTime? communicationDate;
  final DateTime? followUpDate;
  final String recordedByUid;

  factory CompanyCommunication.fromMap(
    Map<String, dynamic> map, {
    required String id,
    required String companyId,
  }) {
    return CompanyCommunication(
      id: id,
      companyId: companyId,
      subject: _str(map['subject']),
      representative: _str(map['representative']),
      notes: _str(map['notes']),
      status: _str(map['status'], 'Logged'),
      communicationDate: _parsePlacementDate(map['communicationDate']),
      followUpDate: _parsePlacementDate(map['followUpDate']),
      recordedByUid: _str(map['recordedByUid']),
    );
  }

  Map<String, dynamic> toFirestoreMap() {
    return {
      'companyId': companyId,
      'subject': subject.trim(),
      'representative': representative.trim(),
      'notes': notes.trim(),
      'status': status,
      'communicationDate': (communicationDate ?? DateTime.now().toUtc())
          .toIso8601String(),
      'followUpDate': followUpDate?.toUtc().toIso8601String(),
      'recordedByUid': recordedByUid,
    };
  }
}

/// Job opportunity stored at `jobs/{jobId}`.
class JobOpportunity {
  const JobOpportunity({
    required this.id,
    required this.companyId,
    required this.companyName,
    required this.title,
    this.description = '',
    this.location = '',
    this.employmentType = 'Full-Time',
    this.vacancies,
    this.salary = '',
    this.requiredQualifications = '',
    this.requiredSkills = const [],
    this.requiredExperience = '',
    this.eligibleDepartments = const [],
    this.requiredDegree = '',
    this.minCgpa,
    this.eligibleBatches = const [],
    this.backlogRestrictions = '',
    this.otherEligibility = '',
    this.applicationDeadline = '',
    this.recruitmentDate = '',
    this.selectionProcess = '',
    this.status = 'draft', // 'draft' | 'published' | 'unpublished' | 'closed'
    this.sourceEmailId,
    this.createdByUid = '',
    this.createdAt,
    this.updatedAt,
    this.publishedAt,
  });

  final String id;
  final String companyId;
  final String companyName;
  final String title;
  final String description;
  final String location;
  final String employmentType;
  final int? vacancies;
  final String salary;
  final String requiredQualifications;
  final List<String> requiredSkills;
  final String requiredExperience;
  final List<String> eligibleDepartments;
  final String requiredDegree;
  final double? minCgpa;
  final List<String> eligibleBatches;
  final String backlogRestrictions;
  final String otherEligibility;
  final String applicationDeadline;
  final String recruitmentDate;
  final String selectionProcess;
  final String status;
  final String? sourceEmailId;
  final String createdByUid;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? publishedAt;

  bool get isPublished => status == 'published';

  factory JobOpportunity.fromMap(
    Map<String, dynamic> map, {
    required String id,
  }) {
    return JobOpportunity(
      id: id,
      companyId: _str(map['companyId']),
      companyName: _str(map['companyName']),
      title: _str(map['title']),
      description: _str(map['description']),
      location: _str(map['location']),
      employmentType: _str(map['employmentType'], 'Full-Time'),
      vacancies: _int(map['vacancies']),
      salary: _str(map['salary']),
      requiredQualifications: _str(map['requiredQualifications']),
      requiredSkills: _strList(map['requiredSkills']),
      requiredExperience: _str(map['requiredExperience']),
      eligibleDepartments: _strList(map['eligibleDepartments']),
      requiredDegree: _str(map['requiredDegree']),
      minCgpa: _dbl(map['minCgpa']),
      eligibleBatches: _strList(map['eligibleBatches']),
      backlogRestrictions: _str(map['backlogRestrictions']),
      otherEligibility: _str(map['otherEligibility']),
      applicationDeadline: _str(map['applicationDeadline']),
      recruitmentDate: _str(map['recruitmentDate']),
      selectionProcess: _str(map['selectionProcess']),
      status: _str(map['status'], 'draft'),
      sourceEmailId: _str(map['sourceEmailId']).isEmpty
          ? null
          : _str(map['sourceEmailId']),
      createdByUid: _str(map['createdByUid']),
      createdAt: _parsePlacementDate(map['createdAt']),
      updatedAt: _parsePlacementDate(map['updatedAt']),
      publishedAt: _parsePlacementDate(map['publishedAt']),
    );
  }

  Map<String, dynamic> toFirestoreMap({Object? serverTimestamp}) {
    return {
      'companyId': companyId,
      'companyName': companyName.trim(),
      'title': title.trim(),
      'description': description.trim(),
      'location': location.trim(),
      'employmentType': employmentType.trim(),
      'vacancies': vacancies,
      'salary': salary.trim(),
      'requiredQualifications': requiredQualifications.trim(),
      'requiredSkills': requiredSkills,
      'requiredExperience': requiredExperience.trim(),
      'eligibleDepartments': eligibleDepartments,
      'requiredDegree': requiredDegree.trim(),
      'minCgpa': minCgpa,
      'eligibleBatches': eligibleBatches,
      'backlogRestrictions': backlogRestrictions.trim(),
      'otherEligibility': otherEligibility.trim(),
      'applicationDeadline': applicationDeadline.trim(),
      'recruitmentDate': recruitmentDate.trim(),
      'selectionProcess': selectionProcess.trim(),
      'status': status,
      'sourceEmailId': sourceEmailId,
      'createdByUid': createdByUid,
      'createdAt':
          serverTimestamp ??
          (createdAt ?? DateTime.now().toUtc()).toIso8601String(),
      'updatedAt':
          serverTimestamp ??
          (updatedAt ?? DateTime.now().toUtc()).toIso8601String(),
      'publishedAt': publishedAt?.toUtc().toIso8601String(),
    };
  }
}

/// Allowed recruitment drive statuses matching SRS.
const List<String> recruitmentDriveStatuses = [
  'Draft',
  'Upcoming',
  'Open for Applications',
  'Applications Closed',
  'In Progress',
  'Completed',
  'Cancelled',
];

/// Default selection process stages matching SRS.
const List<String> defaultSelectionStages = [
  'Application',
  'Online Aptitude Assessment',
  'Technical Assessment',
  'Technical Interview',
  'HR Interview',
  'Final Selection',
];

/// Recruitment drive record stored at `recruitment_drives/{driveId}`.
class RecruitmentDrive {
  const RecruitmentDrive({
    required this.id,
    required this.companyId,
    required this.companyName,
    required this.jobId,
    required this.jobTitle,
    this.recruitmentDate = '',
    this.applicationDeadline = '',
    this.selectionStages = defaultSelectionStages,
    this.currentStage = 'Application',
    this.status = 'Draft',
    this.eligibleStudentCount = 0,
    this.notes = '',
    this.createdByUid = '',
    this.updatedAt,
  });

  final String id;
  final String companyId;
  final String companyName;
  final String jobId;
  final String jobTitle;
  final String recruitmentDate;
  final String applicationDeadline;
  final List<String> selectionStages;
  final String currentStage;
  final String status;
  final int eligibleStudentCount;
  final String notes;
  final String createdByUid;
  final DateTime? updatedAt;

  bool get isActive {
    final s = status.toLowerCase();
    return s == 'upcoming' ||
        s == 'open for applications' ||
        s == 'in progress';
  }

  factory RecruitmentDrive.fromMap(
    Map<String, dynamic> map, {
    required String id,
  }) {
    final stages = _strList(map['selectionStages']);
    return RecruitmentDrive(
      id: id,
      companyId: _str(map['companyId']),
      companyName: _str(map['companyName']),
      jobId: _str(map['jobId']),
      jobTitle: _str(map['jobTitle']),
      recruitmentDate: _str(map['recruitmentDate']),
      applicationDeadline: _str(map['applicationDeadline']),
      selectionStages: stages.isEmpty ? defaultSelectionStages : stages,
      currentStage: _str(map['currentStage'], 'Application'),
      status: _str(map['status'], 'Draft'),
      eligibleStudentCount: _int(map['eligibleStudentCount']) ?? 0,
      notes: _str(map['notes']),
      createdByUid: _str(map['createdByUid']),
      updatedAt: _parsePlacementDate(map['updatedAt']),
    );
  }

  Map<String, dynamic> toFirestoreMap({Object? serverTimestamp}) {
    return {
      'companyId': companyId,
      'companyName': companyName.trim(),
      'jobId': jobId,
      'jobTitle': jobTitle.trim(),
      'recruitmentDate': recruitmentDate.trim(),
      'applicationDeadline': applicationDeadline.trim(),
      'selectionStages': selectionStages,
      'currentStage': currentStage,
      'status': status,
      'eligibleStudentCount': eligibleStudentCount,
      'notes': notes.trim(),
      'createdByUid': createdByUid,
      'updatedAt':
          serverTimestamp ??
          (updatedAt ?? DateTime.now().toUtc()).toIso8601String(),
    };
  }
}

/// Announcement stored at `placement_announcements/{id}` (read by students when published).
class PlacementAnnouncement {
  const PlacementAnnouncement({
    required this.id,
    required this.title,
    required this.description,
    this.companyId = '',
    this.companyName = '',
    this.jobId = '',
    this.jobTitle = '',
    this.deadline = '',
    this.status = 'published', // 'draft' | 'published'
    this.createdByUid = '',
    this.publishedAt,
  });

  final String id;
  final String title;
  final String description;
  final String companyId;
  final String companyName;
  final String jobId;
  final String jobTitle;
  final String deadline;
  final String status;
  final String createdByUid;
  final DateTime? publishedAt;

  bool get isPublished => status == 'published';

  factory PlacementAnnouncement.fromMap(
    Map<String, dynamic> map, {
    required String id,
  }) {
    return PlacementAnnouncement(
      id: id,
      title: _str(map['title']),
      description: _str(map['description']),
      companyId: _str(map['companyId']),
      companyName: _str(map['companyName']),
      jobId: _str(map['jobId']),
      jobTitle: _str(map['jobTitle']),
      deadline: _str(map['deadline']),
      status: _str(map['status'], 'published'),
      createdByUid: _str(map['createdByUid']),
      publishedAt: _parsePlacementDate(map['publishedAt']),
    );
  }

  Map<String, dynamic> toFirestoreMap({Object? serverTimestamp}) {
    return {
      'title': title.trim(),
      'description': description.trim(),
      'companyId': companyId,
      'companyName': companyName.trim(),
      'jobId': jobId,
      'jobTitle': jobTitle.trim(),
      'deadline': deadline.trim(),
      'status': status,
      'createdByUid': createdByUid,
      'publishedAt':
          serverTimestamp ??
          (publishedAt ?? DateTime.now().toUtc()).toIso8601String(),
    };
  }
}

const List<String> placementQuestionDifficulties = ['Easy', 'Medium', 'Hard'];

/// Placement practice question stored in `placement_questions/{id}`.
/// The answer key is kept in a separate, coordinator-only collection.
class PlacementPracticeQuestion {
  const PlacementPracticeQuestion({
    required this.id,
    required this.questionText,
    required this.category,
    required this.options,
    required this.difficulty,
    required this.status,
    required this.createdByUid,
    this.companyId = '',
    this.companyName = '',
    this.createdAt,
    this.updatedAt,
    this.publishedAt,
  });

  final String id;
  final String questionText;
  final String category;
  final List<String> options;
  final String difficulty;
  final String status;
  final String createdByUid;
  final String companyId;
  final String companyName;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? publishedAt;

  bool get isPublished => status == 'published';

  factory PlacementPracticeQuestion.fromMap(
    Map<String, dynamic> map, {
    required String id,
  }) {
    return PlacementPracticeQuestion(
      id: id,
      questionText: _str(map['questionText']),
      category: _str(map['category']),
      options: _strList(map['options']),
      difficulty: _str(map['difficulty'], 'Medium'),
      status: _str(map['status'], 'draft'),
      createdByUid: _str(map['createdByUid']),
      companyId: _str(map['companyId']),
      companyName: _str(map['companyName']),
      createdAt: _parsePlacementDate(map['createdAt']),
      updatedAt: _parsePlacementDate(map['updatedAt']),
      publishedAt: _parsePlacementDate(map['publishedAt']),
    );
  }

  Map<String, dynamic> toFirestoreMap({
    required Object createdAtValue,
    required Object updatedAtValue,
    required Object? publishedAtValue,
  }) {
    return {
      'questionType': 'multiple_choice',
      'questionText': questionText.trim(),
      'category': category.trim(),
      'options': options.map((option) => option.trim()).toList(),
      'difficulty': difficulty,
      'status': status,
      'createdByUid': createdByUid,
      'companyId': companyId,
      'companyName': companyName.trim(),
      'createdAt': createdAtValue,
      'updatedAt': updatedAtValue,
      'publishedAt': publishedAtValue,
    };
  }

  PlacementPracticeQuestion copyWith({
    String? questionText,
    String? category,
    List<String>? options,
    String? difficulty,
    String? status,
    String? companyId,
    String? companyName,
    DateTime? updatedAt,
    DateTime? publishedAt,
  }) {
    return PlacementPracticeQuestion(
      id: id,
      questionText: questionText ?? this.questionText,
      category: category ?? this.category,
      options: options ?? this.options,
      difficulty: difficulty ?? this.difficulty,
      status: status ?? this.status,
      createdByUid: createdByUid,
      companyId: companyId ?? this.companyId,
      companyName: companyName ?? this.companyName,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      publishedAt: publishedAt ?? this.publishedAt,
    );
  }
}

/// Private answer key stored separately at `placement_question_answer_keys/{id}`.
class PlacementQuestionAnswerKey {
  const PlacementQuestionAnswerKey({
    required this.questionId,
    required this.correctOptionIndex,
    required this.createdByUid,
    this.explanation = '',
    this.updatedAt,
  });

  final String questionId;
  final int correctOptionIndex;
  final String createdByUid;
  final String explanation;
  final DateTime? updatedAt;

  factory PlacementQuestionAnswerKey.fromMap(
    Map<String, dynamic> map, {
    required String questionId,
  }) {
    return PlacementQuestionAnswerKey(
      questionId: questionId,
      correctOptionIndex: _int(map['correctOptionIndex']) ?? -1,
      createdByUid: _str(map['createdByUid']),
      explanation: _str(map['explanation']),
      updatedAt: _parsePlacementDate(map['updatedAt']),
    );
  }

  Map<String, dynamic> toFirestoreMap({required Object updatedAtValue}) {
    return {
      'questionId': questionId,
      'correctOptionIndex': correctOptionIndex,
      'createdByUid': createdByUid,
      'explanation': explanation.trim(),
      'updatedAt': updatedAtValue,
    };
  }
}

/// Latest student response to a placement question.
class PlacementQuestionAttempt {
  const PlacementQuestionAttempt({
    required this.questionId,
    required this.studentUid,
    required this.selectedOptionIndex,
    required this.attemptCount,
    this.attemptedAt,
  });

  final String questionId;
  final String studentUid;
  final int selectedOptionIndex;
  final int attemptCount;
  final DateTime? attemptedAt;

  factory PlacementQuestionAttempt.fromMap(
    Map<String, dynamic> map, {
    required String questionId,
    required String studentUid,
  }) {
    return PlacementQuestionAttempt(
      questionId: questionId,
      studentUid: studentUid,
      selectedOptionIndex: _int(map['selectedOptionIndex']) ?? -1,
      attemptCount: _int(map['attemptCount']) ?? 0,
      attemptedAt: _parsePlacementDate(map['attemptedAt']),
    );
  }
}

/// Structured result returned by Recruitment Email Analyzer (LLM or deterministic parser).
class ExtractedRecruitmentData {
  const ExtractedRecruitmentData({
    required this.analysisMode,
    required this.analysisNotice,
    this.companyName = 'Not specified',
    this.companyWebsite = 'Not specified',
    this.contactEmail = 'Not specified',
    this.contactPhone = 'Not specified',
    this.jobTitle = 'Not specified',
    this.jobDescription = 'Not specified',
    this.jobLocation = 'Not specified',
    this.employmentType = 'Not specified',
    this.vacancies = 'Not specified',
    this.salary = 'Not specified',
    this.requiredQualifications = 'Not specified',
    this.requiredSkills = const [],
    this.requiredExperience = 'Not specified',
    this.eligibleDepartments = const [],
    this.requiredDegree = 'Not specified',
    this.minCgpa = 'Not specified',
    this.eligibleGraduationYears = const [],
    this.backlogRestrictions = 'Not specified',
    this.otherEligibility = 'Not specified',
    this.applicationDeadline = 'Not specified',
    this.recruitmentDate = 'Not specified',
    this.selectionProcess = 'Not specified',
    this.onlineAssessmentDetails = 'Not specified',
    this.technicalInterviewDetails = 'Not specified',
    this.hrInterviewDetails = 'Not specified',
    this.otherImportantDates = 'Not specified',
    this.recruitmentSummary = 'Not specified',
  });

  final String analysisMode;
  final String analysisNotice;
  final String companyName;
  final String companyWebsite;
  final String contactEmail;
  final String contactPhone;
  final String jobTitle;
  final String jobDescription;
  final String jobLocation;
  final String employmentType;
  final String vacancies;
  final String salary;
  final String requiredQualifications;
  final List<String> requiredSkills;
  final String requiredExperience;
  final List<String> eligibleDepartments;
  final String requiredDegree;
  final String minCgpa;
  final List<String> eligibleGraduationYears;
  final String backlogRestrictions;
  final String otherEligibility;
  final String applicationDeadline;
  final String recruitmentDate;
  final String selectionProcess;
  final String onlineAssessmentDetails;
  final String technicalInterviewDetails;
  final String hrInterviewDetails;
  final String otherImportantDates;
  final String recruitmentSummary;

  factory ExtractedRecruitmentData.fromMap(Map<String, dynamic> map) {
    String s(String key) {
      final v = _str(map[key]);
      return v.isEmpty ? 'Not specified' : v;
    }

    return ExtractedRecruitmentData(
      analysisMode: _str(map['analysisMode'], 'deterministic_parser'),
      analysisNotice: _str(
        map['analysisNotice'],
        'Extracted deterministically from explicit text. Review all fields before saving.',
      ),
      companyName: s('companyName'),
      companyWebsite: s('companyWebsite'),
      contactEmail: s('contactEmail'),
      contactPhone: s('contactPhone'),
      jobTitle: s('jobTitle'),
      jobDescription: s('jobDescription'),
      jobLocation: s('jobLocation'),
      employmentType: s('employmentType'),
      vacancies: s('vacancies'),
      salary: s('salary'),
      requiredQualifications: s('requiredQualifications'),
      requiredSkills: _strList(map['requiredSkills']),
      requiredExperience: s('requiredExperience'),
      eligibleDepartments: _strList(map['eligibleDepartments']),
      requiredDegree: s('requiredDegree'),
      minCgpa: s('minCgpa'),
      eligibleGraduationYears: _strList(map['eligibleGraduationYears']),
      backlogRestrictions: s('backlogRestrictions'),
      otherEligibility: s('otherEligibility'),
      applicationDeadline: s('applicationDeadline'),
      recruitmentDate: s('recruitmentDate'),
      selectionProcess: s('selectionProcess'),
      onlineAssessmentDetails: s('onlineAssessmentDetails'),
      technicalInterviewDetails: s('technicalInterviewDetails'),
      hrInterviewDetails: s('hrInterviewDetails'),
      otherImportantDates: s('otherImportantDates'),
      recruitmentSummary: s('recruitmentSummary'),
    );
  }
}

/// Three eligibility categories required by the SRS.
enum EligibilityCategory {
  eligible('Eligible'),
  potentiallyEligible('Potentially Eligible — Needs Verification'),
  notEligible('Not Eligible');

  const EligibilityCategory(this.label);
  final String label;
}

class EligibilityEvaluation {
  const EligibilityEvaluation({
    required this.student,
    required this.profile,
    required this.category,
    this.matchedReasons = const [],
    this.missingInfo = const [],
    this.unmetCriteria = const [],
  });

  final UserProfile student;
  final StudentProfile profile;
  final EligibilityCategory category;
  final List<String> matchedReasons;
  final List<String> missingInfo;
  final List<String> unmetCriteria;
}

/// Evaluates a student against a job's eligibility criteria without
/// auto-rejecting students due to missing profile information.
EligibilityEvaluation evaluateStudentEligibility({
  required JobOpportunity job,
  required UserProfile student,
  required StudentProfile profile,
}) {
  final matched = <String>[];
  final missing = <String>[];
  final unmet = <String>[];

  // Department check.
  final dept = profile.department.isNotEmpty
      ? profile.department
      : (student.department ?? '');
  if (job.eligibleDepartments.isNotEmpty) {
    if (dept.isEmpty) {
      missing.add('Department not provided');
    } else if (job.eligibleDepartments.any(
      (d) => d.toLowerCase() == dept.toLowerCase(),
    )) {
      matched.add('Department matches ($dept)');
    } else {
      unmet.add(
        'Department $dept not in ${job.eligibleDepartments.join(", ")}',
      );
    }
  }

  // Batch / Graduation year check.
  final batch = profile.academicYear.isNotEmpty
      ? profile.academicYear
      : (student.batch ?? '');
  if (job.eligibleBatches.isNotEmpty) {
    if (batch.isEmpty) {
      missing.add('Batch / graduation year not provided');
    } else {
      final batchMatched = job.eligibleBatches.any((b) {
        final normB = b.replaceAll('–', '-').replaceAll(' ', '');
        final normS = batch.replaceAll('–', '-').replaceAll(' ', '');
        return normS.contains(normB) || normB.contains(normS);
      });
      if (batchMatched) {
        matched.add('Batch matches ($batch)');
      } else {
        unmet.add('Batch $batch not in ${job.eligibleBatches.join(", ")}');
      }
    }
  }

  // Minimum CGPA check.
  final cgpa = profile.cgpa ?? student.cgpa;
  if (job.minCgpa != null && job.minCgpa! > 0) {
    if (cgpa == null || cgpa <= 0) {
      missing.add('CGPA not provided');
    } else if (cgpa >= job.minCgpa!) {
      matched.add(
        'CGPA ${cgpa.toStringAsFixed(2)} >= ${job.minCgpa!.toStringAsFixed(2)}',
      );
    } else {
      unmet.add(
        'CGPA ${cgpa.toStringAsFixed(2)} below required ${job.minCgpa!.toStringAsFixed(2)}',
      );
    }
  }

  // Backlog restriction cannot be verified from current schema yet.
  if (job.backlogRestrictions.isNotEmpty &&
      job.backlogRestrictions.toLowerCase() != 'not specified') {
    missing.add(
      'Backlog status requires verification (${job.backlogRestrictions})',
    );
  }

  // Technical skills check (informational / matching).
  if (job.requiredSkills.isNotEmpty) {
    final lowerSkills = profile.skills.map((s) => s.toLowerCase()).toList();
    if (lowerSkills.isEmpty) {
      missing.add('Technical skills not added yet');
    } else {
      final matchingSkills = job.requiredSkills
          .where((req) => lowerSkills.any((s) => s.contains(req.toLowerCase())))
          .toList();
      final missingSkills = job.requiredSkills
          .where(
            (req) => !lowerSkills.any((s) => s.contains(req.toLowerCase())),
          )
          .toList();
      if (matchingSkills.isNotEmpty) {
        matched.add('Skills matched: ${matchingSkills.join(", ")}');
      }
      if (missingSkills.isNotEmpty) {
        missing.add('Missing skills to verify: ${missingSkills.join(", ")}');
      }
    }
  }

  final category = unmet.isNotEmpty
      ? EligibilityCategory.notEligible
      : (missing.isNotEmpty
            ? EligibilityCategory.potentiallyEligible
            : EligibilityCategory.eligible);

  return EligibilityEvaluation(
    student: student,
    profile: profile,
    category: category,
    matchedReasons: matched,
    missingInfo: missing,
    unmetCriteria: unmet,
  );
}
