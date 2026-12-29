import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intellicareer/core/theme/app_colors.dart';
import 'package:intellicareer/core/theme/app_theme.dart';
import 'package:intellicareer/models/account_status.dart';
import 'package:intellicareer/models/resume_models.dart';
import 'package:intellicareer/models/student_profile.dart';
import 'package:intellicareer/models/user_profile.dart';
import 'package:intellicareer/models/user_role.dart';
import 'package:intellicareer/screens/student/pages/resume_builder_page.dart';
import 'package:intellicareer/services/resume_pdf_service.dart';
import 'package:intellicareer/services/resume_service.dart';
import 'package:intellicareer/services/rule_based_resume_generator.dart';
import 'package:material_ui/material_ui.dart';

class _PartialSaveResumeService extends ResumeService {
  _PartialSaveResumeService() : super(isFirebaseReady: true);

  int saveCalls = 0;
  int retryCalls = 0;
  String? lastRetriedResumeId;

  @override
  Future<List<ResumeRecord>> loadUserResumes(String userId) async => const [];

  @override
  Future<({ResumeRecord record, String? storageWarning})> saveResume(
    ResumeRecord record, {
    Uint8List? pdfBytes,
  }) async {
    saveCalls++;
    return (
      record: record,
      storageWarning:
          'Resume content saved, but PDF cloud backup failed: Cloud Storage upload failed (storage/unknown).',
    );
  }

  @override
  Future<ResumeRecord> retryPdfBackup(
    ResumeRecord record,
    Uint8List pdfBytes,
  ) async {
    retryCalls++;
    lastRetriedResumeId = record.resumeId;
    return record.copyWith(
      resumeFileUrl: 'resumes/${record.userId}/${record.resumeId}.pdf',
    );
  }
}

class _FailingLoadResumeService extends ResumeService {
  _FailingLoadResumeService() : super(isFirebaseReady: true);

  @override
  Future<List<ResumeRecord>> loadUserResumes(String userId) async {
    throw const ResumeServiceException(
      'Access denied while accessing your saved resumes.',
    );
  }
}

void main() {
  const testUser = UserProfile(
    uid: 'student-uid-001',
    name: 'Ananya Menon',
    email: 'ANANYA.MENON@college.edu',
    role: UserRole.student,
    accountStatus: AccountStatus.approved,
    phoneNumber: '+919876543210',
    department: 'Computer Science',
    batch: '2023–2027',
    currentSemester: 6,
    cgpa: 8.75,
  );

  StudentProfile buildFullProfile() => const StudentProfile(
        profileId: 'student-uid-001',
        userId: 'student-uid-001',
        fullName: 'Ananya Menon',
        email: 'ANANYA.MENON@college.edu',
        phoneNumber: '+919876543210',
        department: 'Computer Science',
        academicYear: '2023–2027',
        currentSemester: 6,
        cgpa: 8.75,
        skills: ['Python', 'Flutter', 'python', 'Firebase', 'Data Structures'],
        interests: ['Mobile Application Development', 'Cloud Computing'],
        careerPreferences: ['Software Developer'],
        educationDetails: {
          'degree': 'B.Tech',
          'college': 'National Institute of Engineering',
        },
        projects: [
          StudentProject(
            id: 'p1',
            title: 'Campus Placement Tracker',
            description:
                'Built a Flutter and Firestore app for tracking placement drives.',
            technologies: ['Flutter', 'Firebase', 'Dart'],
            projectType: 'Academic',
            link: 'https://github.com/example/tracker',
          ),
        ],
        experiences: [
          StudentExperience(
            id: 'e1',
            experienceType: 'Internship',
            organization: 'TechLabs',
            role: 'Software Intern',
            duration: 'May 2025 – Jul 2025',
            description: 'Developed REST API endpoints using FastAPI.',
          ),
        ],
      );

  group('RuleBasedResumeGenerator', () {
    final generator = RuleBasedResumeGenerator();

    test('maps actual profile fields into ordered professional sections', () {
      final profile = buildFullProfile();
      final content = generator.generate(
        profile,
        timestamp: DateTime.utc(2026, 12, 29),
      );

      expect(content.personalInfo.fullName, 'Ananya Menon');
      expect(content.personalInfo.email, 'ananya.menon@college.edu');
      expect(content.personalInfo.phoneNumber, '+919876543210');

      expect(content.education, hasLength(1));
      expect(content.education.first.degree, 'B.Tech');
      expect(content.education.first.institution, 'National Institute of Engineering');
      expect(content.education.first.formattedMeta, contains('CGPA: 8.75 / 10'));

      // Deduplicated & categorized without inventing skills
      expect(content.technicalSkills.programmingLanguages, ['Python']);
      expect(
        content.technicalSkills.frameworksAndTools,
        ['Flutter', 'Firebase'],
      );
      expect(content.technicalSkills.otherSkills, ['Data Structures']);
      expect(content.technicalSkills.allSkills, hasLength(4));

      expect(content.projects, hasLength(1));
      expect(content.experience, hasLength(1));

      // Certifications & training omitted because not present in profile
      expect(content.activeSections, [
        ResumeSectionId.personalInfo,
        ResumeSectionId.professionalSummary,
        ResumeSectionId.education,
        ResumeSectionId.technicalSkills,
        ResumeSectionId.projects,
        ResumeSectionId.experience,
      ]);
      expect(
        content.generationMetadata.omittedSections,
        ['certifications', 'training'],
      );
    });

    test('omits empty sections and never invents missing profile data', () {
      const minimalProfile = StudentProfile(
        profileId: 'min-1',
        userId: 'min-1',
        fullName: 'Kiran Nair',
        email: 'kiran@college.edu',
      );
      final content = generator.generate(minimalProfile);

      expect(content.personalInfo.fullName, 'Kiran Nair');
      expect(content.professionalSummary, isEmpty);
      expect(content.education, isEmpty);
      expect(content.technicalSkills.isEmpty, isTrue);
      expect(content.projects, isEmpty);
      expect(content.experience, isEmpty);
      expect(content.certifications, isEmpty);
      expect(content.training, isEmpty);
      expect(content.activeSections, [ResumeSectionId.personalInfo]);
    });

    test('is strictly deterministic for identical input', () {
      final profile = buildFullProfile();
      final ts = DateTime.utc(2026, 12, 29, 10, 0, 0);
      final run1 = generator.generate(profile, timestamp: ts);
      final run2 = generator.generate(profile, timestamp: ts);

      expect(run1.toMap(), equals(run2.toMap()));
    });

    test('respects configurable section ordering', () {
      final profile = buildFullProfile();
      final customOrder = [
        ResumeSectionId.personalInfo,
        ResumeSectionId.projects,
        ResumeSectionId.technicalSkills,
        ResumeSectionId.education,
        ResumeSectionId.experience,
        ResumeSectionId.professionalSummary,
        ResumeSectionId.certifications,
        ResumeSectionId.training,
      ];
      final content = generator.generate(profile, sectionOrder: customOrder);

      expect(content.activeSections, [
        ResumeSectionId.personalInfo,
        ResumeSectionId.projects,
        ResumeSectionId.technicalSkills,
        ResumeSectionId.education,
        ResumeSectionId.experience,
        ResumeSectionId.professionalSummary,
      ]);
    });

    test('validates CGPA bounds and does not mutate original StudentProfile', () {
      const badCgpaProfile = StudentProfile(
        profileId: 'bad-1',
        userId: 'bad-1',
        fullName: 'Test User',
        email: 'test@college.edu',
        cgpa: 12.5,
      );
      final content = generator.generate(badCgpaProfile);
      expect(content.education, isEmpty);
      expect(
        content.generationMetadata.validationWarnings,
        anyElement(contains('CGPA')),
      );

      final full = buildFullProfile();
      final generated = generator.generate(full);
      final edited = generator.rebuildFromEditedContent(
        generated.copyWith(
          personalInfo: generated.personalInfo.copyWith(fullName: 'Edited Name'),
        ),
      );
      expect(edited.personalInfo.fullName, 'Edited Name');
      expect(full.fullName, 'Ananya Menon');
    });

    test('validateForSave catches missing name and invalid email', () {
      final invalidName = generator.generate(
        const StudentProfile(profileId: '1', userId: '1', fullName: 'A'),
      );
      expect(RuleBasedResumeGenerator.validateForSave(invalidName), isNotNull);

      final invalidEmail = generator.generate(
        const StudentProfile(
          profileId: '1',
          userId: '1',
          fullName: 'Valid Name',
          email: 'not-an-email',
        ),
      );
      expect(RuleBasedResumeGenerator.validateForSave(invalidEmail), isNotNull);
    });
  });

  group('ResumeRecord SDD schema', () {
    test('serializes and deserializes exact SDD logical field names', () {
      final generator = RuleBasedResumeGenerator();
      final content = generator.generate(buildFullProfile());
      final now = DateTime.utc(2026, 12, 29, 12, 0);
      final record = ResumeRecord(
        resumeId: 'res_001',
        userId: 'student-uid-001',
        resumeContent: content,
        resumeFileUrl: 'resumes/student-uid-001/res_001.pdf',
        templateName: ResumeTemplate.modernClean.key,
        improvementSuggestions: const [
          ResumeSuggestion(
            id: 's1',
            section: 'professional_summary',
            category: 'Summary',
            title: 'Polish summary',
            description: 'Tighten wording.',
            originalText: 'Old',
            suggestedText: 'New',
            status: SuggestionStatus.pending,
            source: SuggestionSource.gemini,
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );

      final map = record.toFirestoreMap();
      expect(map.keys, containsAll([
        'resume_id',
        'user_id',
        'resume_content',
        'resume_file_url',
        'template_name',
        'improvement_suggestions',
        'created_at',
        'updated_at',
      ]));
      expect(map['resume_file_url'], 'resumes/student-uid-001/res_001.pdf');

      final roundtrip = ResumeRecord.fromFirestore(map);
      expect(roundtrip.resumeId, 'res_001');
      expect(roundtrip.userId, 'student-uid-001');
      expect(roundtrip.template, ResumeTemplate.modernClean);
      expect(roundtrip.improvementSuggestions, hasLength(1));
      expect(roundtrip.resumeContent.personalInfo.fullName, 'Ananya Menon');
    });
  });

  group('ResumePdfService', () {
    test('generates valid multi-page PDF bytes for both templates', () async {
      final generator = RuleBasedResumeGenerator();
      final baseContent = generator.generate(buildFullProfile());
      final manyProjects = List<ResumeProjectEntry>.generate(
        18,
        (i) => ResumeProjectEntry(
          id: 'proj_$i',
          title: 'Project Number ${i + 1}',
          projectType: 'Academic',
          technologies: const ['Dart', 'Flutter', 'Python', 'Firestore'],
          description:
              'Implemented a structured module for placement preparation covering validation, reporting, and clean responsive design across devices.',
        ),
      );
      final longContent = generator.rebuildFromEditedContent(
        baseContent.copyWith(projects: manyProjects),
      );

      const pdfService = ResumePdfService();
      for (final template in ResumeTemplate.values) {
        final bytes = await pdfService.generatePdfBytes(
          longContent,
          template: template,
        );
        expect(bytes, isNotEmpty);
        final header = ascii.decode(bytes.sublist(0, 5));
        expect(header, '%PDF-');
      }

      expect(
        ResumePdfService.buildFileName(baseContent),
        'Ananya_Menon_Resume.pdf',
      );
    });
  });

  group('ResumeService AI client', () {
    test('sends Bearer token and parses Gemini summary response', () async {
      String? capturedAuth;
      String? capturedPath;
      final client = MockClient((request) async {
        capturedAuth = request.headers['Authorization'];
        capturedPath = request.url.path;
        return http.Response(
          jsonEncode({
            'model': 'gemini-2.5-flash',
            'source': 'gemini',
            'suggestedSummary': 'Computer Science student skilled in Python and Flutter.',
            'notes': 'Emphasized verified skills.',
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = ResumeService(
        isFirebaseReady: false,
        httpClient: client,
        tokenProvider: () async => 'firebase-id-token-xyz',
        backendBaseUrl: 'http://localhost:8000',
      );
      final content = RuleBasedResumeGenerator().generate(buildFullProfile());
      final res = await service.requestAiSummary(
        userId: 'student-uid-001',
        content: content,
      );

      expect(capturedAuth, 'Bearer firebase-id-token-xyz');
      expect(capturedPath, '/api/resume/assist-summary');
      expect(res.suggestedSummary, contains('Python and Flutter'));
    });

    test('surfaces user-friendly error when backend returns 503', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'detail': 'Gemini AI assistance is not configured on the backend yet.',
          }),
          503,
          headers: {'content-type': 'application/json'},
        );
      });
      final service = ResumeService(
        isFirebaseReady: false,
        httpClient: client,
        tokenProvider: () async => 'tok',
        backendBaseUrl: 'http://localhost:8000',
      );
      final content = RuleBasedResumeGenerator().generate(buildFullProfile());
      expect(
        () => service.requestImprovementSuggestions(
          userId: 'student-uid-001',
          content: content,
        ),
        throwsA(isA<ResumeServiceException>()),
      );
    });
  });

  group('ResumeBuilderPage widget', () {
    testWidgets(
      'desktop renders editor and preview side-by-side and supports AI accept/reject without losing edits',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final profile = buildFullProfile();
        final mockClient = MockClient((request) async {
          if (request.url.path == '/api/resume/build-and-improve') {
            return http.Response(
              jsonEncode({
                'model': 'gemini-2.5-flash',
                'source': 'gemini',
                'notes': 'Reviewed verified profile and project entries.',
                'suggestions': [
                  {
                    'id': 'gem_uni_1',
                    'section': 'professional_summary',
                    'category': 'Summary',
                    'title': 'AI-Suggested Professional Summary',
                    'description': 'Based strictly on your profile.',
                    'original_text': '',
                    'suggested_text':
                        'Verified B.Tech Computer Science student skilled in Python and Flutter.',
                    'status': 'pending',
                    'source': 'gemini',
                  },
                ],
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(jsonEncode({'detail': 'Rate limited'}), 429);
        });

        final resumeService = ResumeService(
          isFirebaseReady: false,
          httpClient: mockClient,
          tokenProvider: () async => 'test-token',
          backendBaseUrl: 'http://localhost:8000',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.buildLightTheme(useGoogleFonts: false),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ResumeBuilderPage(
                  user: testUser,
                  profile: profile,
                  isFirebaseReady: false,
                  resumeService: resumeService,
                  onEditProfile: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Resume Builder'), findsOneWidget);
        expect(find.text('Live Resume Preview'), findsOneWidget);
        // Appears in both the editor field and the live preview pane side-by-side.
        expect(find.text('Ananya Menon'), findsWidgets);

        // Switch to AI Assist & Suggestions tab on desktop
        await tester.ensureVisible(find.text('AI Assist & Suggestions'));
        await tester.tap(find.text('AI Assist & Suggestions'));
        await tester.pumpAndSettle();

        // Confirm the three old separate buttons are completely removed.
        expect(find.text('Generate AI Summary'), findsNothing);
        expect(find.text('Analyze with Gemini'), findsNothing);
        expect(find.text('Run Rule-Based Check'), findsNothing);
        expect(
          find.byKey(const Key('resume_build_improve_ai_button')),
          findsOneWidget,
        );

        // Execute unified workflow and accept suggestion
        await tester.ensureVisible(
          find.byKey(const Key('resume_build_improve_ai_button')),
        );
        await tester.tap(
          find.byKey(const Key('resume_build_improve_ai_button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('AI-Suggested Professional Summary'), findsOneWidget);

        await tester.ensureVisible(find.text('Accept & Apply'));
        await tester.tap(find.text('Accept & Apply'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Verified B.Tech Computer Science student skilled in Python and Flutter.',
          ),
          findsWidgets,
        );

        // Original StudentProfile must never be mutated
        expect(profile.fullName, 'Ananya Menon');
      },
    );

    testWidgets(
      'mobile tabbed layout works in Dark Theme without overflow and shows offline rule-based fallback on AI failure',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 844));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final failingClient = MockClient(
          (request) async =>
              http.Response(jsonEncode({'detail': 'Rate limited'}), 429),
        );
        final resumeService = ResumeService(
          isFirebaseReady: false,
          httpClient: failingClient,
          tokenProvider: () async => 'test-token',
          backendBaseUrl: 'http://localhost:8000',
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.buildLightTheme(useGoogleFonts: false),
            darkTheme: AppTheme.buildDarkTheme(useGoogleFonts: false),
            themeMode: ThemeMode.dark,
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: ResumeBuilderPage(
                  user: testUser,
                  profile: buildFullProfile(),
                  isFirebaseReady: false,
                  resumeService: resumeService,
                  onEditProfile: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Verify dark-theme text field contrast
        final titleEditable = tester.widget<EditableText>(
          find.descendant(
            of: find.byKey(const Key('resume_title_field')),
            matching: find.byType(EditableText),
          ),
        );
        expect(titleEditable.style.color, AppColors.darkTextPrimary);

        // Switch to AI Assist tab, confirm single unified button, trigger failure
        await tester.ensureVisible(find.text('AI Assist'));
        await tester.tap(find.text('AI Assist'));
        await tester.pumpAndSettle();
        expect(find.text('Generate AI Summary'), findsNothing);
        expect(find.text('Analyze with Gemini'), findsNothing);
        expect(find.text('Run Rule-Based Check'), findsNothing);

        await tester.ensureVisible(
          find.byKey(const Key('resume_build_improve_ai_button')),
        );
        await tester.tap(
          find.byKey(const Key('resume_build_improve_ai_button')),
        );
        await tester.pumpAndSettle();
        // Shows error message AND still provides rule-based checks offline.
        expect(find.textContaining('Rate limited'), findsOneWidget);
        expect(find.text('Rule-Based Check'), findsWidgets);
        expect(tester.takeException(), isNull);

        // Clicking Create New Resume on mobile immediately shows formatted Preview
        await tester.ensureVisible(
          find.byKey(const Key('resume_create_new_button')),
        );
        await tester.tap(find.byKey(const Key('resume_create_new_button')));
        await tester.pumpAndSettle();
        expect(find.text('Live Resume Preview'), findsOneWidget);
        expect(find.text('Ananya Menon'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'shows error state with Retry instead of empty state when Saved Resumes query fails',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.buildLightTheme(useGoogleFonts: false),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ResumeBuilderPage(
                  user: testUser,
                  profile: buildFullProfile(),
                  isFirebaseReady: true,
                  resumeService: _FailingLoadResumeService(),
                  onEditProfile: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Access denied while accessing your saved resumes.'),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(
          find.text(
            'No saved resumes yet. Create and save your first resume to see it here.',
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'keeps saved Firestore resume and allows retrying failed PDF cloud backup without duplicates',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final service = _PartialSaveResumeService();
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.buildLightTheme(useGoogleFonts: false),
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ResumeBuilderPage(
                  user: testUser,
                  profile: buildFullProfile(),
                  isFirebaseReady: true,
                  resumeService: service,
                  onEditProfile: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('resume_save_button')));
        await tester.pumpAndSettle();

        expect(service.saveCalls, 1);
        expect(
          find.byKey(const Key('resume_retry_pdf_backup_button')),
          findsOneWidget,
        );
        expect(find.text('Download PDF Locally'), findsOneWidget);

        await tester.tap(
          find.byKey(const Key('resume_retry_pdf_backup_button')),
        );
        await tester.pumpAndSettle();

        expect(service.saveCalls, 1);
        expect(service.retryCalls, 1);
        expect(service.lastRetriedResumeId, isNotNull);
        expect(
          find.byKey(const Key('resume_retry_pdf_backup_button')),
          findsNothing,
        );
        expect(
          find.text(
            'PDF cloud backup completed and linked to your saved resume.',
          ),
          findsOneWidget,
        );
      },
    );
  });
}
