import 'package:cloud_firestore/cloud_firestore.dart';

class AdvisorMessage {
  const AdvisorMessage({
    required this.id,
    required this.senderUid,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String senderUid;
  final String body;
  final DateTime? createdAt;

  factory AdvisorMessage.fromFirestore(
    QueryDocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data();
    final rawCreatedAt = data['createdAt'];
    return AdvisorMessage(
      id: document.id,
      senderUid: data['senderUid'] as String,
      body: data['body'] as String,
      createdAt: rawCreatedAt is Timestamp ? rawCreatedAt.toDate() : null,
    );
  }
}
