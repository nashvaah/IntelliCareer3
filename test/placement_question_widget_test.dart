import 'package:flutter_test/flutter_test.dart';
import 'package:intellicareer/models/placement_models.dart';
import 'package:intellicareer/screens/placement/pages/placement_question_management_page.dart';
import 'package:intellicareer/screens/student/pages/placement_question_practice_section.dart';
import 'package:intellicareer/services/placement_service.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Placement Coordinator can publish a manual practice question', (
    tester,
  ) async {
    final service = _FakePlacementService();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlacementQuestionManagementPage(
            placementService: service,
            coordinatorUid: 'coordinator-1',
            companies: const [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('placement_question_create_button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('placement_question_form_text')),
      'Which language is used by Flutter?',
    );
    await tester.enterText(
      find.byKey(const Key('placement_question_form_category')),
      'Mobile Development',
    );
    for (var index = 0; index < 4; index++) {
      await tester.enterText(
        find.byKey(Key('placement_question_option_$index')),
        ['Dart', 'Java', 'Ruby', 'Go'][index],
      );
    }

    await tester.tap(find.byKey(const Key('placement_question_publish_form')));
    await tester.pumpAndSettle();

    expect(service.savedQuestion, isNotNull);
    expect(service.savedQuestion!.questionText, contains('Flutter'));
    expect(service.savedQuestion!.createdByUid, 'coordinator-1');
    expect(service.savedAnswerKey!.correctOptionIndex, 0);
    expect(service.savedAsPublished, isTrue);
  });

  testWidgets(
    'Student practice reveals the answer only after saving an attempt',
    (tester) async {
      final service = _FakePlacementService(
        publishedQuestions: const [
          PlacementPracticeQuestion(
            id: 'question-1',
            questionText: 'Which language is used by Flutter?',
            category: 'Mobile Development',
            options: ['Dart', 'Java', 'Ruby', 'Go'],
            difficulty: 'Easy',
            status: 'published',
            createdByUid: 'coordinator-1',
          ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PlacementQuestionPracticeSection(
                studentUid: 'student-1',
                isFirebaseReady: true,
                placementService: service,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Correct answer: Dart'), findsNothing);
      expect(service.answerKeyReads, 0);

      await tester.tap(
        find.byKey(const Key('placement_practice_option_question-1_0')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('placement_practice_submit_question-1')),
      );
      await tester.pumpAndSettle();

      expect(service.attemptSubmissions, 1);
      expect(find.text('Correct answer: Dart'), findsOneWidget);
      expect(
        find.text('Explanation: Dart is the language used by Flutter.'),
        findsOneWidget,
      );
      expect(service.answerKeyReads, 1);
    },
  );
}

class _FakePlacementService extends PlacementService {
  _FakePlacementService({this.publishedQuestions = const []});

  final List<PlacementPracticeQuestion> publishedQuestions;
  PlacementPracticeQuestion? savedQuestion;
  PlacementQuestionAnswerKey? savedAnswerKey;
  bool savedAsPublished = false;
  int answerKeyReads = 0;
  int attemptSubmissions = 0;
  PlacementQuestionAttempt? _attempt;

  @override
  Stream<List<PlacementPracticeQuestion>> watchCoordinatorQuestions(
    String coordinatorUid,
  ) {
    return Stream.value(const []);
  }

  @override
  Stream<List<PlacementPracticeQuestion>> watchPublishedPlacementQuestions() {
    return Stream.value(publishedQuestions);
  }

  @override
  Future<String> savePlacementQuestion({
    required String coordinatorUid,
    required PlacementPracticeQuestion question,
    required PlacementQuestionAnswerKey answerKey,
    required bool publish,
  }) async {
    savedQuestion = question;
    savedAnswerKey = answerKey;
    savedAsPublished = publish;
    return 'question-1';
  }

  @override
  Future<PlacementQuestionAnswerKey?> fetchPlacementQuestionAnswerKey(
    String questionId,
  ) async {
    answerKeyReads++;
    return const PlacementQuestionAnswerKey(
      questionId: 'question-1',
      correctOptionIndex: 0,
      createdByUid: 'coordinator-1',
      explanation: 'Dart is the language used by Flutter.',
    );
  }

  @override
  Future<PlacementQuestionAttempt?> fetchPlacementQuestionAttempt({
    required String studentUid,
    required String questionId,
  }) async {
    return _attempt;
  }

  @override
  Future<void> submitPlacementQuestionAttempt({
    required String studentUid,
    required String questionId,
    required int selectedOptionIndex,
  }) async {
    attemptSubmissions++;
    _attempt = PlacementQuestionAttempt(
      questionId: questionId,
      studentUid: studentUid,
      selectedOptionIndex: selectedOptionIndex,
      attemptCount: attemptSubmissions,
    );
  }
}
