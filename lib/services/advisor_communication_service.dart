import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/advisor_message.dart';

abstract interface class AdvisorCommunicationService {
  Stream<List<AdvisorMessage>> watchMessages({
    required String advisorUid,
    required String studentUid,
  });

  Future<void> sendMessage({
    required String advisorUid,
    required String studentUid,
    required String senderUid,
    required String body,
  });
}

class FirestoreAdvisorCommunicationService
    implements AdvisorCommunicationService {
  FirestoreAdvisorCommunicationService({this.firestore, this.firebaseAuth});

  final FirebaseFirestore? firestore;
  final FirebaseAuth? firebaseAuth;

  FirebaseFirestore get _db => firestore ?? FirebaseFirestore.instance;
  FirebaseAuth get _auth => firebaseAuth ?? FirebaseAuth.instance;

  CollectionReference<Map<String, dynamic>> _messagesFor(
    String advisorUid,
    String studentUid,
  ) {
    return _db
        .collection('advisor_conversations')
        .doc(advisorUid)
        .collection('students')
        .doc(studentUid)
        .collection('messages');
  }

  @override
  Stream<List<AdvisorMessage>> watchMessages({
    required String advisorUid,
    required String studentUid,
  }) {
    return _messagesFor(advisorUid, studentUid)
        .orderBy('createdAt')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(AdvisorMessage.fromFirestore)
              .toList(growable: false),
        );
  }

  @override
  Future<void> sendMessage({
    required String advisorUid,
    required String studentUid,
    required String senderUid,
    required String body,
  }) async {
    final normalizedBody = body.trim();
    if (normalizedBody.isEmpty || normalizedBody.length > 4000) {
      throw ArgumentError.value(
        body,
        'body',
        'Must contain 1-4000 characters.',
      );
    }
    if (_auth.currentUser?.uid != senderUid) {
      throw StateError(
        'The signed-in user cannot send as another participant.',
      );
    }

    await _messagesFor(advisorUid, studentUid).add({
      'senderUid': senderUid,
      'body': normalizedBody,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}
