import 'package:flutter_test/flutter_test.dart';
import 'package:intellicareer/core/theme/app_theme.dart';
import 'package:intellicareer/models/account_status.dart';
import 'package:intellicareer/models/advisor_message.dart';
import 'package:intellicareer/models/user_profile.dart';
import 'package:intellicareer/models/user_role.dart';
import 'package:intellicareer/screens/advisor/staff_advisor_communication_page.dart';
import 'package:intellicareer/services/advisor_communication_service.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAdvisorCommunicationService implements AdvisorCommunicationService {
  final List<
    ({String advisorUid, String studentUid, String senderUid, String body})
  >
  sentMessages = [];
  final Map<String, Stream<List<AdvisorMessage>>> messageStreams = {};
  bool failSend = false;

  @override
  Stream<List<AdvisorMessage>> watchMessages({
    required String advisorUid,
    required String studentUid,
  }) {
    return messageStreams[studentUid] ?? Stream.value(const []);
  }

  @override
  Future<void> sendMessage({
    required String advisorUid,
    required String studentUid,
    required String senderUid,
    required String body,
  }) async {
    if (failSend) throw StateError('send failed');
    sentMessages.add((
      advisorUid: advisorUid,
      studentUid: studentUid,
      senderUid: senderUid,
      body: body,
    ));
  }
}

void main() {
  const advisor = UserProfile(
    uid: 'advisor-1',
    name: 'Advisor Name',
    email: 'advisor@example.edu',
    role: UserRole.staffAdvisor,
    accountStatus: AccountStatus.approved,
  );
  const students = [
    UserProfile(
      uid: 'student-1',
      name: 'Student One',
      email: 'student1@example.edu',
      role: UserRole.student,
      accountStatus: AccountStatus.approved,
      assignedStaffAdvisorUid: 'advisor-1',
    ),
    UserProfile(
      uid: 'student-coordinator-1',
      name: 'Student Coordinator',
      email: 'coordinator@example.edu',
      role: UserRole.student,
      accountStatus: AccountStatus.approved,
      assignedStaffAdvisorUid: 'advisor-1',
      roles: ['student', 'student_coordinator'],
    ),
  ];

  testWidgets(
    'Staff Advisor can select an assigned Student and send a message',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1100, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final service = _FakeAdvisorCommunicationService();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.buildLightTheme(useGoogleFonts: false),
          home: Scaffold(
            body: StaffAdvisorCommunicationPage(
              advisor: advisor,
              students: students,
              isLoadingParticipants: false,
              participantsError: null,
              communicationService: service,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Student One'), findsAtLeastNWidgets(1));
      expect(find.text('Student Coordinator'), findsAtLeastNWidgets(1));
      expect(find.byKey(const Key('advisor_message_empty')), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('advisor_message_student_student-coordinator-1')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('advisor_message_input')),
        '  Please review your placement plan.  ',
      );
      await tester.tap(find.byKey(const Key('advisor_message_send_button')));
      await tester.pumpAndSettle();

      expect(service.sentMessages, hasLength(1));
      expect(service.sentMessages.single.advisorUid, 'advisor-1');
      expect(service.sentMessages.single.studentUid, 'student-coordinator-1');
      expect(service.sentMessages.single.senderUid, 'advisor-1');
      expect(
        service.sentMessages.single.body,
        'Please review your placement plan.',
      );
      expect(
        find.text('Message could not be sent. Please try again.'),
        findsNothing,
      );
    },
  );

  testWidgets('Message send failures are shown and preserve the draft', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final service = _FakeAdvisorCommunicationService()..failSend = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildLightTheme(useGoogleFonts: false),
        home: Scaffold(
          body: StaffAdvisorCommunicationPage(
            advisor: advisor,
            students: students,
            isLoadingParticipants: false,
            participantsError: null,
            communicationService: service,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('advisor_message_input')),
      'Keep this draft',
    );
    await tester.tap(find.byKey(const Key('advisor_message_send_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('advisor_message_send_error')), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('advisor_message_input')))
          .controller!
          .text,
      'Keep this draft',
    );
  });

  testWidgets('Message stream failures are shown to the Staff Advisor', (
    tester,
  ) async {
    final service = _FakeAdvisorCommunicationService()
      ..messageStreams['student-1'] = Stream.error(
        StateError('message stream failed'),
      );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.buildLightTheme(useGoogleFonts: false),
        home: Scaffold(
          body: StaffAdvisorCommunicationPage(
            advisor: advisor,
            students: students,
            isLoadingParticipants: false,
            participantsError: null,
            communicationService: service,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('advisor_message_load_error')), findsOneWidget);
  });
}
