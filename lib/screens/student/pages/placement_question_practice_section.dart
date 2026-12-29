import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/placement_models.dart';
import '../../../services/placement_service.dart';
import '../widgets/student_portal_widgets.dart';

class PlacementQuestionPracticeSection extends StatefulWidget {
  const PlacementQuestionPracticeSection({
    super.key,
    required this.studentUid,
    required this.isFirebaseReady,
    this.placementService,
  });

  final String studentUid;
  final bool isFirebaseReady;
  final PlacementService? placementService;

  @override
  State<PlacementQuestionPracticeSection> createState() =>
      _PlacementQuestionPracticeSectionState();
}

class _PlacementQuestionPracticeSectionState
    extends State<PlacementQuestionPracticeSection> {
  late final PlacementService _placementService;
  Stream<List<PlacementPracticeQuestion>>? _questionsStream;
  String? _streamInitializationError;
  final Map<String, Future<PlacementQuestionAttempt?>> _attemptFutures = {};
  final Map<String, Future<PlacementQuestionAnswerKey?>> _answerKeyFutures = {};
  String _categoryFilter = '';
  String _companyFilter = '';
  String? _selectedQuestionId;
  String? _selectionQuestionId;
  int? _selectedOptionIndex;
  String? _retryingQuestionId;
  String? _submissionError;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _placementService = widget.placementService ?? PlacementService();
    if (widget.isFirebaseReady) {
      try {
        _questionsStream = _placementService.watchPublishedPlacementQuestions();
      } on FirebaseException {
        _streamInitializationError = 'Firebase is unavailable. Reconnect and reload placement questions.';
      }
    }
  }

  Future<PlacementQuestionAttempt?> _attemptFor(String questionId) {
    return _attemptFutures.putIfAbsent(
      questionId,
      () => _placementService.fetchPlacementQuestionAttempt(
        studentUid: widget.studentUid,
        questionId: questionId,
      ),
    );
  }

  Future<PlacementQuestionAnswerKey?> _answerKeyFor(String questionId) {
    return _answerKeyFutures.putIfAbsent(
      questionId,
      () => _placementService.fetchPlacementQuestionAnswerKey(questionId),
    );
  }

  void _selectQuestion(String? questionId) {
    if (questionId == null) return;
    setState(() {
      _selectedQuestionId = questionId;
      _selectionQuestionId = questionId;
      _selectedOptionIndex = null;
      _retryingQuestionId = null;
      _submissionError = null;
    });
  }

  void _clearAnswerForFilterChange() {
    _selectedQuestionId = null;
    _selectionQuestionId = null;
    _selectedOptionIndex = null;
    _retryingQuestionId = null;
    _submissionError = null;
  }

  Future<void> _submitAnswer(PlacementPracticeQuestion question) async {
    final selectedIndex = _selectedOptionIndex;
    if (selectedIndex == null || _isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _submissionError = null;
    });
    try {
      await _placementService.submitPlacementQuestionAttempt(
        studentUid: widget.studentUid,
        questionId: question.id,
        selectedOptionIndex: selectedIndex,
      );
      if (!mounted) return;
      _attemptFutures.remove(question.id);
      _answerKeyFutures.remove(question.id);
      setState(() {
        _retryingQuestionId = null;
      });
    } on FirebaseException {
      if (mounted) {
        setState(() {
          _submissionError =
              'Your answer could not be saved. Please try again.';
        });
      }
    } on ArgumentError catch (error) {
      if (mounted) {
        setState(() {
          _submissionError =
              error.message?.toString() ?? 'Select a valid answer.';
        });
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PortalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PortalSectionHeader(
            title: 'Placement Q&A Practice',
            subtitle: 'Practise published placement questions and review explanations after submitting an answer.',
          ),
          const SizedBox(height: 14),
          if (!widget.isFirebaseReady)
            const Text(
              'Connect to Firebase to load published placement questions.',
              key: Key('placement_practice_firebase_unavailable'),
            )
          else if (_streamInitializationError != null)
            Text(
              _streamInitializationError!,
              key: const Key('placement_practice_load_error'),
            )
          else
            StreamBuilder<List<PlacementPracticeQuestion>>(
              stream: _questionsStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Text(
                    'Placement questions could not be loaded. Check your connection and try again.',
                    key: Key('placement_practice_load_error'),
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final questions =
                    snapshot.data ?? const <PlacementPracticeQuestion>[];
                if (questions.isEmpty) {
                  return const Text(
                    'No placement practice questions have been published yet.',
                    key: Key('placement_practice_empty'),
                  );
                }
                return _buildQuestionBrowser(questions);
              },
            ),
        ],
      ),
    );
  }

  Widget _buildQuestionBrowser(List<PlacementPracticeQuestion> questions) {
    final categories =
        questions
            .map((question) => question.category)
            .where((category) => category.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    final companies = <String, String>{
      for (final question in questions)
        if (question.companyId.isNotEmpty && question.companyName.isNotEmpty)
          question.companyId: question.companyName,
    };
    final category = categories.contains(_categoryFilter)
        ? _categoryFilter
        : '';
    final company = companies.containsKey(_companyFilter) ? _companyFilter : '';
    final filteredQuestions = questions.where((question) {
      return (category.isEmpty || question.category == category) &&
          (company.isEmpty || question.companyId == company);
    }).toList();
    if (filteredQuestions.isEmpty) {
      return const Text(
        'No published questions match these filters.',
        key: Key('placement_practice_no_filter_results'),
      );
    }
    final selectedQuestion =
        filteredQuestions.cast<PlacementPracticeQuestion?>().firstWhere(
          (question) => question?.id == _selectedQuestionId,
          orElse: () => null,
        ) ??
        filteredQuestions.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final filterWidth = constraints.maxWidth >= 700
                ? (constraints.maxWidth - 12) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: filterWidth,
                  child: DropdownButtonFormField<String>(
                    key: const Key('placement_practice_category_filter'),
                    initialValue: category,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('All categories'),
                      ),
                      for (final item in categories)
                        DropdownMenuItem(value: item, child: Text(item)),
                    ],
                    onChanged: (value) => setState(() {
                      _categoryFilter = value ?? '';
                      _clearAnswerForFilterChange();
                    }),
                  ),
                ),
                SizedBox(
                  width: filterWidth,
                  child: DropdownButtonFormField<String>(
                    key: const Key('placement_practice_company_filter'),
                    initialValue: company,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Company'),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('All companies'),
                      ),
                      for (final entry in companies.entries)
                        DropdownMenuItem(
                          value: entry.key,
                          child: Text(
                            entry.value,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() {
                      _companyFilter = value ?? '';
                      _clearAnswerForFilterChange();
                    }),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: const Key('placement_practice_question_select'),
          initialValue: selectedQuestion.id,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Question'),
          items: [
            for (var index = 0; index < filteredQuestions.length; index++)
              DropdownMenuItem(
                value: filteredQuestions[index].id,
                child: Text(
                  'Question ${index + 1} • ${filteredQuestions[index].category}'
                  '${filteredQuestions[index].companyName.isEmpty ? '' : ' • ${filteredQuestions[index].companyName}'}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: _selectQuestion,
        ),
        const SizedBox(height: 14),
        _buildQuestion(selectedQuestion),
      ],
    );
  }

  Widget _buildQuestion(PlacementPracticeQuestion question) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Chip(label: Text(question.category)),
            Chip(label: Text(question.difficulty)),
            if (question.companyName.isNotEmpty)
              Chip(label: Text(question.companyName)),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          question.questionText,
          key: Key('placement_practice_question_${question.id}'),
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        FutureBuilder<PlacementQuestionAttempt?>(
          future: _attemptFor(question.id),
          builder: (context, attemptSnapshot) {
            if (attemptSnapshot.hasError) {
              return const Text(
                'Your previous attempt could not be loaded.',
                key: Key('placement_practice_attempt_load_error'),
              );
            }
            if (attemptSnapshot.connectionState == ConnectionState.waiting &&
                !attemptSnapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final attempt = attemptSnapshot.data;
            final isRetrying = _retryingQuestionId == question.id;
            final savedAnswer = isRetrying
                ? null
                : attempt?.selectedOptionIndex;
            final selection = _selectionQuestionId == question.id
                ? _selectedOptionIndex
                : savedAnswer;
            final answers = attempt != null && !isRetrying
                ? Column(
                    children: [
                      for (var i = 0; i < question.options.length; i++)
                        Material(
                          color: Colors.transparent,
                          child: ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              selection == i
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_unchecked,
                            ),
                            title: Text(question.options[i]),
                          ),
                        ),
                    ],
                  )
                : RadioGroup<int>(
                    groupValue: selection,
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() {
                        _selectionQuestionId = question.id;
                        _selectedOptionIndex = value;
                        _submissionError = null;
                      });
                    },
                    child: Column(
                      children: [
                        for (var i = 0; i < question.options.length; i++)
                          Material(
                            color: Colors.transparent,
                            child: RadioListTile<int>(
                              key: Key(
                                'placement_practice_option_${question.id}_$i',
                              ),
                              value: i,
                              contentPadding: EdgeInsets.zero,
                              title: Text(question.options[i]),
                            ),
                          ),
                      ],
                    ),
                  );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                answers,
                if (_submissionError != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      _submissionError!,
                      key: const Key('placement_practice_submit_error'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                if (attempt == null || isRetrying)
                  FilledButton(
                    key: Key('placement_practice_submit_${question.id}'),
                    onPressed: selection == null || _isSubmitting
                        ? null
                        : () => _submitAnswer(question),
                    child: Text(
                      _isSubmitting ? 'Submitting...' : 'Submit Answer',
                    ),
                  )
                else
                  _buildAttemptResult(question, attempt),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildAttemptResult(
    PlacementPracticeQuestion question,
    PlacementQuestionAttempt attempt,
  ) {
    return FutureBuilder<PlacementQuestionAnswerKey?>(
      future: _answerKeyFor(question.id),
      builder: (context, keySnapshot) {
        if (keySnapshot.hasError) {
          return const Text(
            'The answer result could not be loaded.',
            key: Key('placement_practice_result_error'),
          );
        }
        if (keySnapshot.connectionState == ConnectionState.waiting &&
            !keySnapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final answerKey = keySnapshot.data;
        if (answerKey == null ||
            answerKey.correctOptionIndex < 0 ||
            answerKey.correctOptionIndex >= question.options.length) {
          return const Text(
            'The answer key is unavailable for this question.',
            key: Key('placement_practice_answer_key_missing'),
          );
        }
        final isCorrect =
            attempt.selectedOptionIndex == answerKey.correctOptionIndex;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isCorrect ? 'Correct answer' : 'Not quite — try again',
              key: const Key('placement_practice_result'),
              style: TextStyle(
                color: isCorrect
                    ? AppColors.successGreen
                    : Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Correct answer: ${question.options[answerKey.correctOptionIndex]}',
              key: const Key('placement_practice_correct_answer'),
            ),
            if (answerKey.explanation.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Explanation: ${answerKey.explanation}',
                key: const Key('placement_practice_explanation'),
              ),
            ],
            const SizedBox(height: 8),
            Text('Attempt ${attempt.attemptCount}'),
            OutlinedButton(
              key: Key('placement_practice_retry_${question.id}'),
              onPressed: () => setState(() {
                _retryingQuestionId = question.id;
                _selectionQuestionId = question.id;
                _selectedOptionIndex = null;
                _submissionError = null;
              }),
              child: const Text('Try Again'),
            ),
          ],
        );
      },
    );
  }
}
