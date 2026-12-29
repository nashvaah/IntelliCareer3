import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/constants/app_constants.dart';
import '../models/account_status.dart';
import '../models/placement_models.dart';
import '../models/student_profile.dart';
import '../models/user_profile.dart';
import '../models/user_role.dart';

/// Firestore repository for all Placement Coordinator operations.
class PlacementService {
  PlacementService({this._firestore});

  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  static const String companiesCol = 'companies';
  static const String communicationsSubCol = 'communications';
  static const String jobsCol = 'jobs';
  static const String drivesCol = 'recruitment_drives';
  static const String emailsCol = 'recruitment_emails';
  static const String announcementsCol = 'placement_announcements';
  static const String questionsCol = 'placement_questions';
  static const String questionAnswerKeysCol = 'placement_question_answer_keys';
  static const String questionAttemptsCol = 'placement_question_attempts';

  // ---------------- Streams ----------------

  Stream<List<CompanyRecord>> watchCompanies() {
    return _db.collection(companiesCol).snapshots().map((snap) {
      final list = snap.docs
          .map((d) => CompanyRecord.fromMap(d.data(), id: d.id))
          .toList();
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return list;
    });
  }

  Stream<List<CompanyCommunication>> watchCompanyCommunications(
    String companyId,
  ) {
    return _db
        .collection(companiesCol)
        .doc(companyId)
        .collection(communicationsSubCol)
        .snapshots()
        .map((snap) {
          final list = snap.docs
              .map(
                (d) => CompanyCommunication.fromMap(
                  d.data(),
                  id: d.id,
                  companyId: companyId,
                ),
              )
              .toList();
          list.sort(
            (a, b) => (b.communicationDate ?? DateTime(1970)).compareTo(
              a.communicationDate ?? DateTime(1970),
            ),
          );
          return list;
        });
  }

  Stream<List<JobOpportunity>> watchJobs({bool publishedOnly = false}) {
    final Query<Map<String, dynamic>> query = publishedOnly
        ? _db.collection(jobsCol).where('status', isEqualTo: 'published')
        : _db.collection(jobsCol);
    return query.snapshots().map((snap) {
      final list = snap.docs
          .map((d) => JobOpportunity.fromMap(d.data(), id: d.id))
          .toList();
      list.sort(
        (a, b) => (b.updatedAt ?? b.createdAt ?? DateTime(1970)).compareTo(
          a.updatedAt ?? a.createdAt ?? DateTime(1970),
        ),
      );
      return list;
    });
  }

  Stream<List<RecruitmentDrive>> watchDrives() {
    return _db.collection(drivesCol).snapshots().map((snap) {
      final list = snap.docs
          .map((d) => RecruitmentDrive.fromMap(d.data(), id: d.id))
          .toList();
      list.sort(
        (a, b) => (b.updatedAt ?? DateTime(1970)).compareTo(
          a.updatedAt ?? DateTime(1970),
        ),
      );
      return list;
    });
  }

  Stream<List<PlacementAnnouncement>> watchAnnouncements({
    bool publishedOnly = false,
  }) {
    final Query<Map<String, dynamic>> query = publishedOnly
        ? _db
              .collection(announcementsCol)
              .where('status', isEqualTo: 'published')
        : _db.collection(announcementsCol);
    return query.snapshots().map((snap) {
      final list = snap.docs
          .map((d) => PlacementAnnouncement.fromMap(d.data(), id: d.id))
          .toList();
      list.sort(
        (a, b) => (b.publishedAt ?? DateTime(1970)).compareTo(
          a.publishedAt ?? DateTime(1970),
        ),
      );
      return list;
    });
  }

  Stream<List<PlacementPracticeQuestion>> watchCoordinatorQuestions(
    String coordinatorUid,
  ) {
    return _db
        .collection(questionsCol)
        .where('createdByUid', isEqualTo: coordinatorUid)
        .snapshots()
        .map((snap) {
          final list = snap.docs
              .map(
                (doc) =>
                    PlacementPracticeQuestion.fromMap(doc.data(), id: doc.id),
              )
              .toList();
          list.sort(
            (a, b) => (b.updatedAt ?? b.createdAt ?? DateTime(1970)).compareTo(
              a.updatedAt ?? a.createdAt ?? DateTime(1970),
            ),
          );
          return list;
        });
  }

  Stream<List<PlacementPracticeQuestion>> watchPublishedPlacementQuestions() {
    return _db
        .collection(questionsCol)
        .where('status', isEqualTo: 'published')
        .snapshots()
        .map((snap) {
          final list = snap.docs
              .map(
                (doc) =>
                    PlacementPracticeQuestion.fromMap(doc.data(), id: doc.id),
              )
              .toList();
          list.sort(
            (a, b) => (b.publishedAt ?? b.createdAt ?? DateTime(1970))
                .compareTo(a.publishedAt ?? a.createdAt ?? DateTime(1970)),
          );
          return list;
        });
  }

  Stream<List<UserProfile>> watchAllApprovedStudents() {
    return _db
        .collection(AppConstants.usersCollection)
        .where('role', isEqualTo: UserRole.student.firestoreValue)
        .where(
          'accountStatus',
          isEqualTo: AccountStatus.approved.firestoreValue,
        )
        .snapshots()
        .map((snap) {
          final list = snap.docs
              .map((d) => UserProfile.fromMap(d.data(), documentId: d.id))
              .toList();
          list.sort(
            (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
          );
          return list;
        });
  }

  Stream<Map<String, StudentProfile>> watchAllStudentProfilesMap(
    List<UserProfile> students,
  ) {
    final byUid = {for (final s in students) s.uid: s};
    return _db.collection('student_profiles').snapshots().map((snap) {
      final result = <String, StudentProfile>{
        for (final s in students) s.uid: StudentProfile.fromUserProfile(s),
      };
      for (final doc in snap.docs) {
        final fallback = byUid[doc.id];
        if (fallback == null) continue;
        try {
          result[doc.id] = StudentProfile.fromFirestore(
            doc.data(),
            fallbackUser: fallback,
          );
        } catch (_) {
          // Keep fallback profile.
        }
      }
      return result;
    });
  }

  // ---------------- Company CRUD (deduplicated) ----------------

  Future<CompanyRecord> upsertCompanyByName(CompanyRecord company) async {
    final normalized = normalizeCompanyKey(company.name);
    if (normalized.isEmpty) {
      throw ArgumentError('Company name is required.');
    }

    if (company.id.isNotEmpty) {
      await _db
          .collection(companiesCol)
          .doc(company.id)
          .set(
            company.toFirestoreMap(
              serverTimestamp: FieldValue.serverTimestamp(),
            ),
            SetOptions(merge: true),
          );
      return company;
    }

    // Prevent duplicate companies by normalized name lookup.
    final existing = await _db
        .collection(companiesCol)
        .where('nameNormalized', isEqualTo: normalized)
        .limit(1)
        .get();

    if (existing.docs.isNotEmpty) {
      final existingDoc = existing.docs.first;
      final existingData = existingDoc.data();
      final merged = CompanyRecord(
        id: existingDoc.id,
        name: existingData['name']?.toString().trim().isNotEmpty == true
            ? existingData['name'].toString()
            : company.name,
        industry: company.industry.isNotEmpty
            ? company.industry
            : (existingData['industry']?.toString() ?? ''),
        website: company.website.isNotEmpty
            ? company.website
            : (existingData['website']?.toString() ?? ''),
        location: company.location.isNotEmpty
            ? company.location
            : (existingData['location']?.toString() ?? ''),
        logoUrl: company.logoUrl.isNotEmpty
            ? company.logoUrl
            : (existingData['logoUrl']?.toString() ?? ''),
        contactName: company.contactName.isNotEmpty
            ? company.contactName
            : (existingData['contactName']?.toString() ?? ''),
        contactDesignation: company.contactDesignation.isNotEmpty
            ? company.contactDesignation
            : (existingData['contactDesignation']?.toString() ?? ''),
        contactEmail: company.contactEmail.isNotEmpty
            ? company.contactEmail
            : (existingData['contactEmail']?.toString() ?? ''),
        contactPhone: company.contactPhone.isNotEmpty
            ? company.contactPhone
            : (existingData['contactPhone']?.toString() ?? ''),
        description: company.description.isNotEmpty
            ? company.description
            : (existingData['description']?.toString() ?? ''),
        createdByUid:
            existingData['createdByUid']?.toString() ?? company.createdByUid,
      );
      await _db
          .collection(companiesCol)
          .doc(existingDoc.id)
          .set(
            merged.toFirestoreMap(
              serverTimestamp: FieldValue.serverTimestamp(),
            ),
            SetOptions(merge: true),
          );
      return merged;
    }

    final ref = _db.collection(companiesCol).doc();
    final created = CompanyRecord(
      id: ref.id,
      name: company.name,
      industry: company.industry,
      website: company.website,
      location: company.location,
      logoUrl: company.logoUrl,
      contactName: company.contactName,
      contactDesignation: company.contactDesignation,
      contactEmail: company.contactEmail,
      contactPhone: company.contactPhone,
      description: company.description,
      createdByUid: company.createdByUid,
    );
    await ref.set(
      created.toFirestoreMap(serverTimestamp: FieldValue.serverTimestamp()),
    );
    return created;
  }

  Future<void> addCommunication(CompanyCommunication comm) async {
    await _db
        .collection(companiesCol)
        .doc(comm.companyId)
        .collection(communicationsSubCol)
        .add(comm.toFirestoreMap());
  }

  // ---------------- Job & Drive CRUD ----------------

  Future<JobOpportunity> saveJob(JobOpportunity job) async {
    final ref = job.id.isEmpty
        ? _db.collection(jobsCol).doc()
        : _db.collection(jobsCol).doc(job.id);
    final saved = JobOpportunity(
      id: ref.id,
      companyId: job.companyId,
      companyName: job.companyName,
      title: job.title,
      description: job.description,
      location: job.location,
      employmentType: job.employmentType,
      vacancies: job.vacancies,
      salary: job.salary,
      requiredQualifications: job.requiredQualifications,
      requiredSkills: job.requiredSkills,
      requiredExperience: job.requiredExperience,
      eligibleDepartments: job.eligibleDepartments,
      requiredDegree: job.requiredDegree,
      minCgpa: job.minCgpa,
      eligibleBatches: job.eligibleBatches,
      backlogRestrictions: job.backlogRestrictions,
      otherEligibility: job.otherEligibility,
      applicationDeadline: job.applicationDeadline,
      recruitmentDate: job.recruitmentDate,
      selectionProcess: job.selectionProcess,
      status: job.status,
      sourceEmailId: job.sourceEmailId,
      createdByUid: job.createdByUid,
      publishedAt: job.status == 'published'
          ? (job.publishedAt ?? DateTime.now().toUtc())
          : job.publishedAt,
    );
    await ref.set(
      saved.toFirestoreMap(serverTimestamp: FieldValue.serverTimestamp()),
      SetOptions(merge: true),
    );
    return saved;
  }

  Future<void> setJobStatus(String jobId, String status) async {
    await _db.collection(jobsCol).doc(jobId).update({
      'status': status,
      'updatedAt': FieldValue.serverTimestamp(),
      if (status == 'published') 'publishedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> saveDrive(RecruitmentDrive drive) async {
    final ref = drive.id.isEmpty
        ? _db.collection(drivesCol).doc()
        : _db.collection(drivesCol).doc(drive.id);
    await ref.set(
      drive.toFirestoreMap(serverTimestamp: FieldValue.serverTimestamp()),
      SetOptions(merge: true),
    );
  }

  /// Stores the raw analyzed email, upserts company without duplicates, saves
  /// job opportunity, and creates a linked recruitment drive record.
  Future<({CompanyRecord company, JobOpportunity job, String emailId})>
  saveAnalyzedRecruitment({
    required String rawEmailText,
    required ExtractedRecruitmentData extracted,
    required CompanyRecord companyInput,
    required JobOpportunity jobInput,
    required String createdByUid,
    required bool publishImmediately,
  }) async {
    final company = await upsertCompanyByName(companyInput);
    final emailRef = _db.collection(emailsCol).doc();

    final job = await saveJob(
      JobOpportunity(
        id: '',
        companyId: company.id,
        companyName: company.name,
        title: jobInput.title,
        description: jobInput.description,
        location: jobInput.location,
        employmentType: jobInput.employmentType,
        vacancies: jobInput.vacancies,
        salary: jobInput.salary,
        requiredQualifications: jobInput.requiredQualifications,
        requiredSkills: jobInput.requiredSkills,
        requiredExperience: jobInput.requiredExperience,
        eligibleDepartments: jobInput.eligibleDepartments,
        requiredDegree: jobInput.requiredDegree,
        minCgpa: jobInput.minCgpa,
        eligibleBatches: jobInput.eligibleBatches,
        backlogRestrictions: jobInput.backlogRestrictions,
        otherEligibility: jobInput.otherEligibility,
        applicationDeadline: jobInput.applicationDeadline,
        recruitmentDate: jobInput.recruitmentDate,
        selectionProcess: jobInput.selectionProcess,
        status: publishImmediately ? 'published' : 'draft',
        sourceEmailId: emailRef.id,
        createdByUid: createdByUid,
      ),
    );

    await emailRef.set({
      'rawEmailText': rawEmailText,
      'summary': extracted.recruitmentSummary,
      'analysisMode': extracted.analysisMode,
      'companyId': company.id,
      'companyName': company.name,
      'jobId': job.id,
      'jobTitle': job.title,
      'createdByUid': createdByUid,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await saveDrive(
      RecruitmentDrive(
        id: '',
        companyId: company.id,
        companyName: company.name,
        jobId: job.id,
        jobTitle: job.title,
        recruitmentDate: job.recruitmentDate,
        applicationDeadline: job.applicationDeadline,
        status: publishImmediately ? 'Open for Applications' : 'Draft',
        notes: extracted.recruitmentSummary,
        createdByUid: createdByUid,
      ),
    );

    if (publishImmediately) {
      await saveAnnouncement(
        PlacementAnnouncement(
          id: '',
          title: '${company.name} — ${job.title}',
          description:
              extracted.recruitmentSummary.isNotEmpty &&
                  extracted.recruitmentSummary != 'Not specified'
              ? extracted.recruitmentSummary
              : 'New placement opportunity published for review.',
          companyId: company.id,
          companyName: company.name,
          jobId: job.id,
          jobTitle: job.title,
          deadline: job.applicationDeadline,
          status: 'published',
          createdByUid: createdByUid,
        ),
      );
    }

    return (company: company, job: job, emailId: emailRef.id);
  }

  // ---------------- Announcements CRUD ----------------

  Future<void> saveAnnouncement(PlacementAnnouncement announcement) async {
    final ref = announcement.id.isEmpty
        ? _db.collection(announcementsCol).doc()
        : _db.collection(announcementsCol).doc(announcement.id);
    await ref.set(
      announcement.toFirestoreMap(
        serverTimestamp: FieldValue.serverTimestamp(),
      ),
      SetOptions(merge: true),
    );
  }

  // ---------------- Placement Q&A ----------------

  Future<String> savePlacementQuestion({
    required String coordinatorUid,
    required PlacementPracticeQuestion question,
    required PlacementQuestionAnswerKey answerKey,
    required bool publish,
  }) async {
    _validateQuestion(question, answerKey, coordinatorUid);
    final ref = question.id.isEmpty
        ? _db.collection(questionsCol).doc()
        : _db.collection(questionsCol).doc(question.id);
    final savedQuestion = PlacementPracticeQuestion(
      id: ref.id,
      questionText: question.questionText,
      category: question.category,
      options: question.options,
      difficulty: question.difficulty,
      status: publish ? 'published' : 'draft',
      createdByUid: coordinatorUid,
      companyId: question.companyId,
      companyName: question.companyName,
      createdAt: question.createdAt,
      updatedAt: question.updatedAt,
      publishedAt: question.publishedAt,
    );
    final key = PlacementQuestionAnswerKey(
      questionId: ref.id,
      correctOptionIndex: answerKey.correctOptionIndex,
      createdByUid: coordinatorUid,
      explanation: answerKey.explanation,
      updatedAt: answerKey.updatedAt,
    );
    final batch = _db.batch();
    batch.set(
      ref,
      savedQuestion.toFirestoreMap(
        createdAtValue: question.createdAt == null
            ? FieldValue.serverTimestamp()
            : Timestamp.fromDate(question.createdAt!),
        updatedAtValue: FieldValue.serverTimestamp(),
        publishedAtValue: publish
            ? FieldValue.serverTimestamp()
            : question.publishedAt == null
            ? null
            : Timestamp.fromDate(question.publishedAt!),
      ),
    );
    batch.set(
      _db.collection(questionAnswerKeysCol).doc(ref.id),
      key.toFirestoreMap(updatedAtValue: FieldValue.serverTimestamp()),
    );
    await batch.commit();
    return ref.id;
  }

  Future<void> setPlacementQuestionPublished({
    required String questionId,
    required bool published,
  }) async {
    final now = FieldValue.serverTimestamp();
    await _db.collection(questionsCol).doc(questionId).update({
      'status': published ? 'published' : 'draft',
      'updatedAt': now,
      if (published) 'publishedAt': now,
    });
  }

  Future<void> deletePlacementQuestion({required String questionId}) async {
    final batch = _db.batch();
    batch.delete(_db.collection(questionsCol).doc(questionId));
    batch.delete(_db.collection(questionAnswerKeysCol).doc(questionId));
    await batch.commit();
  }

  Future<PlacementQuestionAnswerKey?> fetchPlacementQuestionAnswerKey(
    String questionId,
  ) async {
    final snapshot = await _db
        .collection(questionAnswerKeysCol)
        .doc(questionId)
        .get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) return null;
    return PlacementQuestionAnswerKey.fromMap(data, questionId: questionId);
  }

  Future<PlacementQuestionAttempt?> fetchPlacementQuestionAttempt({
    required String studentUid,
    required String questionId,
  }) async {
    final snapshot = await _db
        .collection(questionAttemptsCol)
        .doc(studentUid)
        .collection('questions')
        .doc(questionId)
        .get();
    final data = snapshot.data();
    if (!snapshot.exists || data == null) return null;
    return PlacementQuestionAttempt.fromMap(
      data,
      questionId: questionId,
      studentUid: studentUid,
    );
  }

  Future<void> submitPlacementQuestionAttempt({
    required String studentUid,
    required String questionId,
    required int selectedOptionIndex,
  }) async {
    final attemptRef = _db
        .collection(questionAttemptsCol)
        .doc(studentUid)
        .collection('questions')
        .doc(questionId);
    await _db.runTransaction((transaction) async {
      final existing = await transaction.get(attemptRef);
      final data = existing.data();
      final attemptCount = (data?['attemptCount'] as num?)?.toInt() ?? 0;
      transaction.set(attemptRef, {
        'studentUid': studentUid,
        'questionId': questionId,
        'selectedOptionIndex': selectedOptionIndex,
        'attemptCount': attemptCount + 1,
        'attemptedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  void _validateQuestion(
    PlacementPracticeQuestion question,
    PlacementQuestionAnswerKey answerKey,
    String coordinatorUid,
  ) {
    final options = question.options.map((option) => option.trim()).toList();
    if (coordinatorUid.trim().isEmpty ||
        question.questionText.trim().isEmpty ||
        question.questionText.trim().length > 4000 ||
        question.category.trim().isEmpty ||
        question.category.trim().length > 100 ||
        !placementQuestionDifficulties.contains(question.difficulty) ||
        options.length < 2 ||
        options.length > 6 ||
        options.any((option) => option.isEmpty) ||
        options.toSet().length != options.length ||
        answerKey.correctOptionIndex < 0 ||
        answerKey.correctOptionIndex >= options.length ||
        (question.createdByUid.isNotEmpty &&
            question.createdByUid != coordinatorUid)) {
      throw ArgumentError('Placement question fields are invalid.');
    }
  }

  Future<void> deleteAnnouncement(String id) async {
    await _db.collection(announcementsCol).doc(id).delete();
  }

  // ---------------- CSV Export Helper ----------------

  static String escapeCsv(String value) {
    final cleaned = value.replaceAll('"', '""');
    if (cleaned.contains(',') ||
        cleaned.contains('\n') ||
        cleaned.contains('"')) {
      return '"$cleaned"';
    }
    return cleaned;
  }

  static String buildStudentsCsv(
    List<UserProfile> students,
    Map<String, StudentProfile> profilesByUid,
  ) {
    final buffer = StringBuffer();
    buffer.writeln(
      'Name,Email,Department,Batch,Semester,CGPA,ProfileCompletionPct,Skills,Interests',
    );
    for (final s in students) {
      final p = profilesByUid[s.uid] ?? StudentProfile.fromUserProfile(s);
      buffer.writeln(
        [
          escapeCsv(s.name),
          escapeCsv(s.email),
          escapeCsv(
            p.department.isNotEmpty ? p.department : (s.department ?? ''),
          ),
          escapeCsv(
            p.academicYear.isNotEmpty ? p.academicYear : (s.batch ?? ''),
          ),
          '${p.currentSemester ?? s.currentSemester ?? ""}',
          '${p.cgpa ?? s.cgpa ?? ""}',
          '${p.completionPercentage}',
          escapeCsv(p.skills.join('; ')),
          escapeCsv(p.interests.join('; ')),
        ].join(','),
      );
    }
    return buffer.toString();
  }
}
