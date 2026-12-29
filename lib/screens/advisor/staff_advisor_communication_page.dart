import 'package:firebase_core/firebase_core.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/advisor_message.dart';
import '../../models/user_profile.dart';
import '../../models/user_role.dart';
import '../../services/advisor_communication_service.dart';

class StaffAdvisorCommunicationPage extends StatefulWidget {
  const StaffAdvisorCommunicationPage({
    super.key,
    required this.advisor,
    required this.students,
    required this.isLoadingParticipants,
    required this.participantsError,
    this.communicationService,
  });

  final UserProfile advisor;
  final List<UserProfile> students;
  final bool isLoadingParticipants;
  final String? participantsError;
  final AdvisorCommunicationService? communicationService;

  @override
  State<StaffAdvisorCommunicationPage> createState() =>
      _StaffAdvisorCommunicationPageState();
}

class _StaffAdvisorCommunicationPageState
    extends State<StaffAdvisorCommunicationPage> {
  final TextEditingController _messageController = TextEditingController();
  late final AdvisorCommunicationService _communicationService;
  String? _selectedStudentUid;
  String? _messageStreamStudentUid;
  Stream<List<AdvisorMessage>>? _messageStream;
  String? _sendError;
  bool _isSending = false;

  UserProfile? get _selectedStudent {
    for (final student in widget.students) {
      if (student.uid == _selectedStudentUid) return student;
    }
    return widget.students.isEmpty ? null : widget.students.first;
  }

  @override
  void initState() {
    super.initState();
    _communicationService =
        widget.communicationService ?? FirestoreAdvisorCommunicationService();
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant StaffAdvisorCommunicationPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final selectedUid = _selectedStudentUid;
    if (selectedUid != null &&
        !widget.students.any((student) => student.uid == selectedUid)) {
      _selectedStudentUid = null;
      _messageController.clear();
      _sendError = null;
    }
  }

  void _selectStudent(String? uid) {
    if (uid == null || uid == _selectedStudent?.uid) return;
    setState(() {
      _selectedStudentUid = uid;
      _messageController.clear();
      _sendError = null;
    });
  }

  Future<void> _sendMessage() async {
    final student = _selectedStudent;
    final body = _messageController.text.trim();
    if (student == null || body.isEmpty || _isSending) return;

    setState(() {
      _isSending = true;
      _sendError = null;
    });
    try {
      await _communicationService.sendMessage(
        advisorUid: widget.advisor.uid,
        studentUid: student.uid,
        senderUid: widget.advisor.uid,
        body: body,
      );
      if (!mounted) return;
      _messageController.clear();
    } on FirebaseException {
      _showSendError();
    } on StateError {
      _showSendError();
    } on ArgumentError {
      _showSendError();
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  void _showSendError() {
    if (!mounted) return;
    setState(() {
      _sendError = 'Message could not be sent. Please try again.';
    });
  }

  Stream<List<AdvisorMessage>> _messagesFor(UserProfile student) {
    final existingStream = _messageStream;
    if (_messageStreamStudentUid == student.uid && existingStream != null) {
      return existingStream;
    }
    final stream = _communicationService.watchMessages(
      advisorUid: widget.advisor.uid,
      studentUid: student.uid,
    );
    _messageStreamStudentUid = student.uid;
    _messageStream = stream;
    return stream;
  }

  @override
  Widget build(BuildContext context) {
    final selectedStudent = _selectedStudent;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Student Messages',
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Send private messages to approved students assigned to your group.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (widget.participantsError != null) ...[
            const SizedBox(height: 12),
            Text(
              widget.participantsError!,
              key: const Key('advisor_communication_participants_error'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 16),
          Expanded(
            child: widget.isLoadingParticipants && widget.students.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : widget.students.isEmpty
                ? _buildNoStudentsState()
                : LayoutBuilder(
                    builder: (context, constraints) {
                      if (constraints.maxWidth < 720) {
                        return Column(
                          children: [
                            _buildStudentDropdown(selectedStudent),
                            const SizedBox(height: 12),
                            Expanded(
                              child: _buildConversation(selectedStudent),
                            ),
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: 280,
                            child: _buildStudentList(selectedStudent),
                          ),
                          const SizedBox(width: 16),
                          Expanded(child: _buildConversation(selectedStudent)),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoStudentsState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.people_outline_rounded, size: 44),
          const SizedBox(height: 12),
          Text(
            widget.participantsError == null
                ? 'No approved students are assigned to your group yet.'
                : 'Assigned students could not be loaded.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildStudentList(UserProfile? selectedStudent) {
    return Card(
      child: ListView(
        padding: const EdgeInsets.all(8),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(10, 8, 10, 12),
            child: Text(
              'Assigned Students',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          for (final student in widget.students)
            ListTile(
              key: Key('advisor_message_student_${student.uid}'),
              selected: student.uid == selectedStudent?.uid,
              selectedTileColor: Theme.of(context).colorScheme.primaryContainer
                  .withValues(alpha: 0.45),
              leading: CircleAvatar(child: Text(_initials(student.name))),
              title: Text(
                student.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                student.hasRole(UserRole.studentCoordinator)
                    ? 'Student Coordinator'
                    : student.department ?? 'Student',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => _selectStudent(student.uid),
            ),
        ],
      ),
    );
  }

  Widget _buildStudentDropdown(UserProfile? selectedStudent) {
    return DropdownButtonFormField<String>(
      key: const Key('advisor_message_student_dropdown'),
      initialValue: selectedStudent?.uid,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Assigned Student',
        prefixIcon: Icon(Icons.person_outline_rounded),
        border: OutlineInputBorder(),
      ),
      items: widget.students
          .map(
            (student) => DropdownMenuItem<String>(
              value: student.uid,
              child: Text(
                student.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
          .toList(growable: false),
      onChanged: _selectStudent,
    );
  }

  Widget _buildConversation(UserProfile? student) {
    if (student == null) return const SizedBox.shrink();
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            leading: CircleAvatar(child: Text(_initials(student.name))),
            title: Text(student.name),
            subtitle: Text(student.email),
          ),
          const Divider(height: 1),
          Expanded(
            child: StreamBuilder<List<AdvisorMessage>>(
              key: Key('advisor_message_stream_${student.uid}'),
              stream: _messagesFor(student),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text(
                      'Messages could not be loaded. Check your connection and try again.',
                      key: Key('advisor_message_load_error'),
                      textAlign: TextAlign.center,
                    ),
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final messages = snapshot.data ?? const <AdvisorMessage>[];
                if (messages.isEmpty) {
                  return const Center(
                    child: Text(
                      'No messages yet. Send a message to start the conversation.',
                      key: Key('advisor_message_empty'),
                      textAlign: TextAlign.center,
                    ),
                  );
                }
                return ListView.builder(
                  key: const Key('advisor_message_list'),
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) =>
                      _buildMessageBubble(messages[index], student),
                );
              },
            ),
          ),
          const Divider(height: 1),
          if (_sendError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _sendError!,
                  key: const Key('advisor_message_send_error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('advisor_message_input'),
                    controller: _messageController,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 4000,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _sendMessage(),
                    decoration: const InputDecoration(
                      hintText: 'Write a message',
                      border: OutlineInputBorder(),
                      counterText: '',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  key: const Key('advisor_message_send_button'),
                  tooltip: 'Send message',
                  onPressed: _isSending ? null : _sendMessage,
                  icon: _isSending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(AdvisorMessage message, UserProfile student) {
    final isAdvisorMessage = message.senderUid == widget.advisor.uid;
    return Align(
      alignment: isAdvisorMessage
          ? Alignment.centerRight
          : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 520),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isAdvisorMessage
              ? Theme.of(context).colorScheme.primaryContainer
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isAdvisorMessage ? 'You' : student.name,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(message.body),
            if (message.createdAt != null) ...[
              const SizedBox(height: 5),
              Text(
                DateFormat('MMM d, h:mm a')
                    .format(message.createdAt!.toLocal()),
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    return parts
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();
  }
}
