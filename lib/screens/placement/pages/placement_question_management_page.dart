import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/placement_models.dart';
import '../../../services/placement_service.dart';
import '../../student/widgets/student_portal_widgets.dart';

class PlacementQuestionManagementPage extends StatefulWidget {
  const PlacementQuestionManagementPage({
    super.key,
    required this.placementService,
    required this.coordinatorUid,
    required this.companies,
  });

  final PlacementService placementService;
  final String coordinatorUid;
  final List<CompanyRecord> companies;

  @override
  State<PlacementQuestionManagementPage> createState() =>
      _PlacementQuestionManagementPageState();
}

class _PlacementQuestionManagementPageState
    extends State<PlacementQuestionManagementPage> {
  Stream<List<PlacementPracticeQuestion>>? _questionsStream;
  String? _streamInitializationError;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    try {
      _questionsStream = widget.placementService.watchCoordinatorQuestions(
        widget.coordinatorUid,
      );
    } on FirebaseException {
      _streamInitializationError =
          'Firebase is unavailable. Reconnect to load placement questions.';
    }
  }

  Future<void> _createQuestion() => _openEditor();

  Future<void> _editQuestion(PlacementPracticeQuestion question) async {
    try {
      final answerKey = await widget.placementService
          .fetchPlacementQuestionAnswerKey(question.id);
      if (answerKey == null) {
        _showError('The answer key for this question is missing.');
        return;
      }
      await _openEditor(question: question, answerKey: answerKey);
    } on FirebaseException {
      _showError('Unable to load this question for editing.');
    }
  }

  Future<void> _openEditor({
    PlacementPracticeQuestion? question,
    PlacementQuestionAnswerKey? answerKey,
  }) async {
    final draft = await showDialog<_PlacementQuestionDraft>(
      context: context,
      builder: (context) => _PlacementQuestionEditorDialog(
        companies: widget.companies,
        question: question,
        answerKey: answerKey,
      ),
    );
    if (draft == null || !mounted) return;

    setState(() => _isSaving = true);
    try {
      await widget.placementService.savePlacementQuestion(
        coordinatorUid: widget.coordinatorUid,
        question: PlacementPracticeQuestion(
          id: question?.id ?? '',
          questionText: draft.questionText,
          category: draft.category,
          options: draft.options,
          difficulty: draft.difficulty,
          status: draft.publish ? 'published' : 'draft',
          createdByUid: widget.coordinatorUid,
          companyId: draft.companyId,
          companyName: draft.companyName,
          createdAt: question?.createdAt,
          publishedAt: question?.publishedAt,
        ),
        answerKey: PlacementQuestionAnswerKey(
          questionId: question?.id ?? '',
          correctOptionIndex: draft.correctOptionIndex,
          createdByUid: widget.coordinatorUid,
          explanation: draft.explanation,
        ),
        publish: draft.publish,
      );
      if (!mounted) return;
      _showMessage(
        draft.publish
            ? 'Question published for student practice.'
            : 'Question saved as a draft.',
      );
    } on FirebaseException {
      _showError('Unable to save the question. Please try again.');
    } on ArgumentError catch (error) {
      _showError(error.message?.toString() ?? 'Question details are invalid.');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _setPublished(
    PlacementPracticeQuestion question, {
    required bool publish,
  }) async {
    try {
      await widget.placementService.setPlacementQuestionPublished(
        questionId: question.id,
        published: publish,
      );
      if (!mounted) return;
      _showMessage(publish ? 'Question published.' : 'Question unpublished.');
    } on FirebaseException {
      _showError('Unable to update the question publication status.');
    }
  }

  Future<void> _deleteQuestion(PlacementPracticeQuestion question) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete question?'),
        content: const Text(
          'This removes the question and its answer key. Previously saved student attempts are retained.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: Key('placement_question_confirm_delete_${question.id}'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.placementService.deletePlacementQuestion(
        questionId: question.id,
      );
      if (mounted) _showMessage('Question deleted.');
    } on FirebaseException {
      _showError('Unable to delete the question.');
    }
  }

  Future<void> _previewQuestion(PlacementPracticeQuestion question) async {
    try {
      final key = await widget.placementService.fetchPlacementQuestionAnswerKey(
        question.id,
      );
      if (key == null) {
        _showError('The answer key for this question is missing.');
        return;
      }
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Question Preview'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(question.questionText),
                const SizedBox(height: 12),
                for (var i = 0; i < question.options.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '${String.fromCharCode(65 + i)}. ${question.options[i]}'
                      '${i == key.correctOptionIndex ? ' (Correct answer)' : ''}',
                    ),
                  ),
                if (key.explanation.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text('Explanation: ${key.explanation}'),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } on FirebaseException {
      _showError('Unable to load the question preview.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: PortalSectionHeader(
                  title: 'Placement Q&A',
                  subtitle: 'Create, review, and publish multiple-choice placement practice questions.',
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                key: const Key('placement_question_create_button'),
                onPressed: _isSaving ? null : _createQuestion,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Create Question'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (_streamInitializationError != null)
            _messageCard(
              _streamInitializationError!,
              key: const Key('placement_questions_load_error'),
            )
          else
            StreamBuilder<List<PlacementPracticeQuestion>>(
              stream: _questionsStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return _messageCard(
                    'Questions could not be loaded. Check access and connection.',
                    key: const Key('placement_questions_load_error'),
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final questions =
                    snapshot.data ?? const <PlacementPracticeQuestion>[];
                if (questions.isEmpty) {
                  return const PortalCard(
                    child: PortalEmptyState(
                      icon: Icons.quiz_outlined,
                      title: 'No questions yet',
                      message: 'Create a question as a draft or publish it immediately for students to practise.',
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final question in questions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _questionCard(question),
                      ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _questionCard(PlacementPracticeQuestion question) {
    return PortalCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Chip(
                label: Text(question.isPublished ? 'Published' : 'Draft'),
                avatar: Icon(
                  question.isPublished ? Icons.public : Icons.edit_note,
                  size: 18,
                ),
              ),
              Chip(label: Text(question.category)),
              Chip(label: Text(question.difficulty)),
              if (question.companyName.isNotEmpty)
                Chip(label: Text(question.companyName)),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            question.questionText,
            key: Key('placement_question_text_${question.id}'),
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text('${question.options.length} answer options'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: Key('placement_question_preview_${question.id}'),
                onPressed: () => _previewQuestion(question),
                icon: const Icon(Icons.visibility_outlined),
                label: const Text('Preview'),
              ),
              OutlinedButton.icon(
                key: Key('placement_question_edit_${question.id}'),
                onPressed: _isSaving ? null : () => _editQuestion(question),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit'),
              ),
              if (!question.isPublished)
                FilledButton.tonalIcon(
                  key: Key('placement_question_publish_${question.id}'),
                  onPressed: () => _setPublished(question, publish: true),
                  icon: const Icon(Icons.publish_outlined),
                  label: const Text('Publish'),
                )
              else
                OutlinedButton.icon(
                  key: Key('placement_question_unpublish_${question.id}'),
                  onPressed: () => _setPublished(question, publish: false),
                  icon: const Icon(Icons.unpublished_outlined),
                  label: const Text('Unpublish'),
                ),
              IconButton(
                key: Key('placement_question_delete_${question.id}'),
                tooltip: 'Delete question',
                onPressed: _isSaving ? null : () => _deleteQuestion(question),
                icon: const Icon(Icons.delete_outline),
                color: AppColors.errorRed,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _messageCard(String message, {Key? key}) {
    return PortalCard(
      child: Text(
        message,
        key: key,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    );
  }
}

class _PlacementQuestionDraft {
  const _PlacementQuestionDraft({
    required this.questionText,
    required this.category,
    required this.difficulty,
    required this.options,
    required this.correctOptionIndex,
    required this.explanation,
    required this.companyId,
    required this.companyName,
    required this.publish,
  });

  final String questionText;
  final String category;
  final String difficulty;
  final List<String> options;
  final int correctOptionIndex;
  final String explanation;
  final String companyId;
  final String companyName;
  final bool publish;
}

class _PlacementQuestionEditorDialog extends StatefulWidget {
  const _PlacementQuestionEditorDialog({
    required this.companies,
    this.question,
    this.answerKey,
  });

  final List<CompanyRecord> companies;
  final PlacementPracticeQuestion? question;
  final PlacementQuestionAnswerKey? answerKey;

  @override
  State<_PlacementQuestionEditorDialog> createState() =>
      _PlacementQuestionEditorDialogState();
}

class _PlacementQuestionEditorDialogState
    extends State<_PlacementQuestionEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _questionController;
  late final TextEditingController _categoryController;
  late final TextEditingController _explanationController;
  late final List<TextEditingController> _optionControllers;
  late String _difficulty;
  late String _companyId;
  late int _correctOptionIndex;

  @override
  void initState() {
    super.initState();
    final question = widget.question;
    _questionController = TextEditingController(
      text: question?.questionText ?? '',
    );
    _categoryController = TextEditingController(text: question?.category ?? '');
    _explanationController = TextEditingController(
      text: widget.answerKey?.explanation ?? '',
    );
    _optionControllers = List.generate(
      4,
      (index) => TextEditingController(
        text: question != null && index < question.options.length
            ? question.options[index]
            : '',
      ),
    );
    _difficulty = question?.difficulty ?? 'Medium';
    _companyId = question?.companyId ?? '';
    _correctOptionIndex = widget.answerKey?.correctOptionIndex ?? 0;
  }

  @override
  void dispose() {
    _questionController.dispose();
    _categoryController.dispose();
    _explanationController.dispose();
    for (final controller in _optionControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _preview() async {
    if (!_formKey.currentState!.validate()) return;
    final options = _optionControllers
        .map((controller) => controller.text.trim())
        .toList();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Question Preview'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_questionController.text.trim()),
              const SizedBox(height: 12),
              for (var i = 0; i < options.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    '${String.fromCharCode(65 + i)}. ${options[i]}'
                    '${i == _correctOptionIndex ? ' (Correct answer)' : ''}',
                  ),
                ),
              Text(
                '${_categoryController.text.trim()} • $_difficulty'
                '${_selectedCompanyName().isEmpty ? '' : ' • ${_selectedCompanyName()}'}',
              ),
              if (_explanationController.text.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Text('Explanation: ${_explanationController.text.trim()}'),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close Preview'),
          ),
        ],
      ),
    );
  }

  String _selectedCompanyName() {
    for (final company in widget.companies) {
      if (company.id == _companyId) return company.name;
    }
    return '';
  }

  void _submit({required bool publish}) {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      _PlacementQuestionDraft(
        questionText: _questionController.text.trim(),
        category: _categoryController.text.trim(),
        difficulty: _difficulty,
        options: _optionControllers
            .map((controller) => controller.text.trim())
            .toList(growable: false),
        correctOptionIndex: _correctOptionIndex,
        explanation: _explanationController.text.trim(),
        companyId: _companyId,
        companyName: _selectedCompanyName(),
        publish: publish,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final companyIds = widget.companies.map((company) => company.id).toSet();
    final selectedCompanyId = companyIds.contains(_companyId) ? _companyId : '';
    return AlertDialog(
      title: Text(
        widget.question == null ? 'Create Placement Question' : 'Edit Question',
      ),
      content: SizedBox(
        width: 720,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  key: const Key('placement_question_form_text'),
                  controller: _questionController,
                  maxLength: 4000,
                  minLines: 3,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'Question *',
                    alignLabelWithHint: true,
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Enter the question text.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('placement_question_form_category'),
                  controller: _categoryController,
                  maxLength: 100,
                  decoration: const InputDecoration(
                    labelText: 'Category or topic *',
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Enter a category or topic.'
                      : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const Key('placement_question_form_company'),
                  initialValue: selectedCompanyId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Company (optional)',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('General placement practice'),
                    ),
                    for (final company in widget.companies)
                      DropdownMenuItem(
                        value: company.id,
                        child: Text(
                          company.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) =>
                      setState(() => _companyId = value ?? ''),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const Key('placement_question_form_difficulty'),
                  initialValue:
                      placementQuestionDifficulties.contains(_difficulty)
                      ? _difficulty
                      : 'Medium',
                  decoration: const InputDecoration(labelText: 'Difficulty'),
                  items: placementQuestionDifficulties
                      .map(
                        (difficulty) => DropdownMenuItem(
                          value: difficulty,
                          child: Text(difficulty),
                        ),
                      )
                      .toList(growable: false),
                  onChanged: (value) {
                    if (value != null) setState(() => _difficulty = value);
                  },
                ),
                const SizedBox(height: 16),
                Text(
                  'Multiple-choice options',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(
                  'Enter four options and mark the correct answer.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                RadioGroup<int>(
                  groupValue: _correctOptionIndex,
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _correctOptionIndex = value);
                    }
                  },
                  child: Column(
                    children: [
                      for (var i = 0; i < _optionControllers.length; i++)
                        Row(
                          children: [
                            Radio<int>(
                              key: Key('placement_question_correct_option_$i'),
                              value: i,
                            ),
                            Expanded(
                              child: TextFormField(
                                key: Key('placement_question_option_$i'),
                                controller: _optionControllers[i],
                                maxLength: 500,
                                decoration: InputDecoration(
                                  labelText:
                                      'Option ${String.fromCharCode(65 + i)} *',
                                  counterText: '',
                                ),
                                validator: (value) =>
                                    value == null || value.trim().isEmpty
                                    ? 'Enter this option.'
                                    : null,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('placement_question_form_explanation'),
                  controller: _explanationController,
                  maxLength: 3000,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Explanation or solution (optional)',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('placement_question_preview_form'),
          onPressed: _preview,
          child: const Text('Preview'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        OutlinedButton(
          key: const Key('placement_question_save_draft'),
          onPressed: () => _submit(publish: false),
          child: const Text('Save Draft'),
        ),
        FilledButton(
          key: const Key('placement_question_publish_form'),
          onPressed: () => _submit(publish: true),
          child: Text(
            widget.question?.isPublished == true ? 'Save & Publish' : 'Publish',
          ),
        ),
      ],
    );
  }
}
