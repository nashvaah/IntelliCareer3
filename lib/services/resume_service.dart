import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../core/constants/app_constants.dart';
import '../models/resume_models.dart';
import 'storage_service.dart';

class ResumeServiceException implements Exception {
  const ResumeServiceException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ResumeAiSummaryResult {
  const ResumeAiSummaryResult({
    required this.suggestedSummary,
    required this.notes,
    required this.model,
  });

  final String suggestedSummary;
  final String notes;
  final String model;
}

class ResumeAiImproveResult {
  const ResumeAiImproveResult({
    required this.section,
    this.targetId,
    required this.originalText,
    required this.improvedText,
    required this.rationale,
    required this.model,
  });

  final String section;
  final String? targetId;
  final String originalText;
  final String improvedText;
  final String rationale;
  final String model;
}

class ResumeAiBuildAndImproveResult {
  const ResumeAiBuildAndImproveResult({
    required this.suggestions,
    required this.notes,
    required this.model,
  });

  final List<ResumeSuggestion> suggestions;
  final String notes;
  final String model;
}

class ResumeAiSuggestionsResult {
  const ResumeAiSuggestionsResult({
    required this.suggestions,
    required this.model,
  });

  final List<ResumeSuggestion> suggestions;
  final String model;
}

/// Service managing:
/// - Cloud Firestore persistence for `resumes/{resume_id}` (owner-scoped).
/// - Private Firebase Storage upload/download for generated PDFs.
/// - Authenticated requests to the Python backend Gemini AI endpoints.
class ResumeService {
  ResumeService({
    required this.isFirebaseReady,
    this._firestore,
    this._auth,
    this._storageService,
    http.Client? httpClient,
    this._tokenProvider,
    this._backendBaseUrl,
  }) : _httpClient = httpClient ?? http.Client();

  static const String collectionName = 'resumes';

  final bool isFirebaseReady;
  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _auth;
  final StorageService? _storageService;
  final http.Client _httpClient;
  final Future<String?> Function()? _tokenProvider;
  final String? _backendBaseUrl;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;
  FirebaseAuth get _resolvedAuth => _auth ?? FirebaseAuth.instance;
  StorageService get _storage =>
      _storageService ??
      StorageService(isFirebaseReady: isFirebaseReady, auth: _auth);

  String get _baseUrl {
    final override = _backendBaseUrl?.trim();
    if (override != null && override.isNotEmpty) {
      return override.endsWith('/')
          ? override.substring(0, override.length - 1)
          : override;
    }
    return AppConstants.resolvedBackendBaseUrl;
  }

  String generateResumeId(String userId) {
    final micros = DateTime.now().toUtc().microsecondsSinceEpoch;
    final prefix = userId.length >= 6 ? userId.substring(0, 6) : userId;
    final safePrefix = prefix.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    return 'res_${safePrefix}_$micros';
  }

  /// Resolves and verifies the active Firebase authenticated user UID.
  /// Never trusts a mismatched or missing UID when Firebase is ready.
  String _requireVerifiedUid(String expectedUid) {
    if (!isFirebaseReady) return expectedUid;
    final authUser = _resolvedAuth.currentUser;
    if (authUser == null || authUser.uid.trim().isEmpty) {
      throw const ResumeServiceException(
        'Your sign-in session is not active. Please sign in again to save or view your resumes.',
        statusCode: 401,
      );
    }
    if (expectedUid.trim().isNotEmpty && authUser.uid != expectedUid) {
      throw const ResumeServiceException(
        'Access denied. You can only view and manage your own resumes.',
        statusCode: 403,
      );
    }
    return authUser.uid;
  }

  /// Loads only resumes owned by the authenticated [userId], sorted by `updated_at` descending.
  Future<List<ResumeRecord>> loadUserResumes(String userId) async {
    if (!isFirebaseReady) return const [];
    final verifiedUid = _requireVerifiedUid(userId);
    try {
      final snapshot = await _db
          .collection(collectionName)
          .where('user_id', isEqualTo: verifiedUid)
          .get()
          .timeout(const Duration(seconds: 10));
      final records = snapshot.docs
          .map(
            (doc) => ResumeRecord.fromFirestore(
              doc.data(),
              documentId: doc.id,
            ),
          )
          .where((record) => record.userId == verifiedUid)
          .toList();
      records.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return records;
    } on FirebaseException catch (e) {
      throw ResumeServiceException(_mapFirestoreError(e));
    } on TimeoutException {
      throw const ResumeServiceException(
        'Loading saved resumes timed out. Please check your connection and try again.',
      );
    }
  }

  /// Creates or updates a resume record in Cloud Firestore strictly under the
  /// verified authenticated Firebase UID.
  /// Optionally uploads [pdfBytes] to private Firebase Cloud Storage
  /// (`resumes/{uid}/{resume_id}.pdf`) and stores ONLY the private path in
  /// `resume_file_url` (never a public URL).
  Future<({ResumeRecord record, String? storageWarning})> saveResume(
    ResumeRecord record, {
    Uint8List? pdfBytes,
  }) async {
    if (!isFirebaseReady) {
      throw const ResumeServiceException(
        'Firebase is not connected. You can still preview and download your PDF locally.',
      );
    }

    final verifiedUid = _requireVerifiedUid(record.userId);
    String? privateStoragePath = record.resumeFileUrl;
    String? storageWarning;

    if (pdfBytes != null && pdfBytes.isNotEmpty) {
      try {
        privateStoragePath = await _storage.uploadPrivateBytes(
          category: StorageCategory.resumes,
          fileName: '${record.resumeId}.pdf',
          bytes: pdfBytes,
          ownerUid: verifiedUid,
          customMetadata: {
            'resumeId': record.resumeId,
            'templateName': record.templateName,
          },
        );
      } on StorageServiceException catch (e) {
        storageWarning =
            'Resume content saved, but PDF cloud backup failed: ${e.message}';
      } catch (_) {
        storageWarning =
            'Resume content saved, but private cloud PDF backup could not be completed right now.';
      }
    }

    final updatedRecord = ResumeRecord(
      resumeId: record.resumeId,
      userId: verifiedUid,
      resumeContent: record.resumeContent,
      resumeFileUrl: privateStoragePath,
      templateName: record.templateName,
      improvementSuggestions: record.improvementSuggestions,
      createdAt: record.createdAt,
      updatedAt: DateTime.now().toUtc(),
    );

    try {
      await _db
          .collection(collectionName)
          .doc(updatedRecord.resumeId)
          .set(updatedRecord.toFirestoreMap())
          .timeout(const Duration(seconds: 12));
      return (record: updatedRecord, storageWarning: storageWarning);
    } on FirebaseException catch (e) {
      throw ResumeServiceException(_mapFirestoreError(e));
    } on TimeoutException {
      throw const ResumeServiceException(
        'Saving your resume timed out. Your edits are still on screen—please retry.',
      );
    }
  }

  /// Uploads generated PDF bytes to private Firebase Cloud Storage and updates
  /// only `resume_file_url` and `updated_at` on the EXISTING Firestore record
  /// (never creates a duplicate resume document).
  Future<ResumeRecord> retryPdfBackup(
    ResumeRecord record,
    Uint8List pdfBytes,
  ) async {
    if (!isFirebaseReady) {
      throw const ResumeServiceException(
        'Firebase is not connected. You can still download the PDF locally.',
      );
    }
    if (pdfBytes.isEmpty) {
      throw const ResumeServiceException(
        'Generated PDF is empty and cannot be uploaded.',
      );
    }

    final verifiedUid = _requireVerifiedUid(record.userId);
    String privateStoragePath;
    try {
      privateStoragePath = await _storage.uploadPrivateBytes(
        category: StorageCategory.resumes,
        fileName: '${record.resumeId}.pdf',
        bytes: pdfBytes,
        ownerUid: verifiedUid,
        customMetadata: {
          'resumeId': record.resumeId,
          'templateName': record.templateName,
        },
      );
    } on StorageServiceException catch (e) {
      throw ResumeServiceException(
        'PDF cloud backup failed: ${e.message}',
      );
    } catch (_) {
      throw const ResumeServiceException(
        'PDF cloud backup failed due to an unexpected error. Your resume content remains safely saved in Firestore.',
      );
    }

    final now = DateTime.now().toUtc();
    final updatedRecord = ResumeRecord(
      resumeId: record.resumeId,
      userId: verifiedUid,
      resumeContent: record.resumeContent,
      resumeFileUrl: privateStoragePath,
      templateName: record.templateName,
      improvementSuggestions: record.improvementSuggestions,
      createdAt: record.createdAt,
      updatedAt: now,
    );

    try {
      await _db
          .collection(collectionName)
          .doc(record.resumeId)
          .update({
            'resume_file_url': privateStoragePath,
            'updated_at': now.toIso8601String(),
          })
          .timeout(const Duration(seconds: 10));
      return updatedRecord;
    } on FirebaseException catch (e) {
      throw ResumeServiceException(_mapFirestoreError(e));
    } on TimeoutException {
      throw const ResumeServiceException(
        'PDF uploaded to Storage, but updating the Firestore reference timed out. Please retry.',
      );
    }
  }

  /// Fetches private PDF bytes for a saved resume from Firebase Storage if present.
  Future<Uint8List?> downloadSavedPdfBytes(ResumeRecord record) async {
    if (!isFirebaseReady) return null;
    final verifiedUid = _requireVerifiedUid(record.userId);
    final storagePath = record.resumeFileUrl;
    if (storagePath == null ||
        !storagePath.startsWith('resumes/$verifiedUid/')) {
      return null;
    }
    try {
      return await _storage.downloadPrivateBytes(storagePath);
    } catch (_) {
      return null;
    }
  }

  /// Deletes a saved resume document (and its private PDF backup if present).
  Future<void> deleteResume(ResumeRecord record) async {
    if (!isFirebaseReady) {
      throw const ResumeServiceException('Firebase is not connected.');
    }
    final verifiedUid = _requireVerifiedUid(record.userId);
    try {
      await _db
          .collection(collectionName)
          .doc(record.resumeId)
          .delete()
          .timeout(const Duration(seconds: 10));
    } on FirebaseException catch (e) {
      throw ResumeServiceException(_mapFirestoreError(e));
    } on TimeoutException {
      throw const ResumeServiceException(
        'Deleting the resume timed out. Please try again.',
      );
    }

    final storagePath = record.resumeFileUrl;
    if (storagePath != null &&
        storagePath.startsWith('resumes/$verifiedUid/')) {
      try {
        await _storage.deleteFile(storagePath);
      } catch (_) {
        // Cloud file may already be absent; Firestore deletion succeeded.
      }
    }
  }

  /// Unified single-call AI assistance: summary polish, project/experience
  /// wording improvements, and structured resume improvement suggestions.
  Future<ResumeAiBuildAndImproveResult> buildAndImproveResume({
    required String userId,
    required ResumeContent content,
    String? targetRole,
  }) async {
    final json = await _postAi(
      '/api/resume/build-and-improve',
      body: {
        'resumeUserId': userId,
        'resumeContent': content.toMap(),
        'targetRole': targetRole,
      },
    );
    final rawList = json['suggestions'];
    final items = rawList is List
        ? rawList
            .whereType<Map>()
            .map(
              (item) => ResumeSuggestion.fromMap(
                Map<String, dynamic>.from(item),
              ),
            )
            .toList()
        : const <ResumeSuggestion>[];
    return ResumeAiBuildAndImproveResult(
      suggestions: items,
      notes: (json['notes'] as String?)?.trim() ?? '',
      model: (json['model'] as String?) ?? 'gemini',
    );
  }

  /// Requests a Gemini-assisted professional summary strictly from verified data.
  Future<ResumeAiSummaryResult> requestAiSummary({
    required String userId,
    required ResumeContent content,
    String? currentSummary,
    String? targetRole,
  }) async {
    final json = await _postAi(
      '/api/resume/assist-summary',
      body: {
        'resumeUserId': userId,
        'resumeContent': content.toMap(),
        'currentSummary': currentSummary,
        'targetRole': targetRole,
      },
    );
    return ResumeAiSummaryResult(
      suggestedSummary: (json['suggestedSummary'] as String?)?.trim() ?? '',
      notes: (json['notes'] as String?)?.trim() ?? '',
      model: (json['model'] as String?) ?? 'gemini',
    );
  }

  /// Requests Gemini wording polish for a specific section text field.
  Future<ResumeAiImproveResult> improveContent({
    required String userId,
    required String section,
    String? targetId,
    required String fieldLabel,
    required String originalText,
    Map<String, dynamic>? context,
  }) async {
    final json = await _postAi(
      '/api/resume/improve-content',
      body: {
        'resumeUserId': userId,
        'section': section,
        'targetId': targetId,
        'fieldLabel': fieldLabel,
        'originalText': originalText,
        'context': context,
      },
    );
    return ResumeAiImproveResult(
      section: (json['section'] as String?) ?? section,
      targetId: json['targetId'] as String? ?? targetId,
      originalText: (json['originalText'] as String?) ?? originalText,
      improvedText: (json['improvedText'] as String?)?.trim() ?? originalText,
      rationale: (json['rationale'] as String?)?.trim() ?? '',
      model: (json['model'] as String?) ?? 'gemini',
    );
  }

  /// Requests structured Gemini improvement suggestions across the entire resume.
  Future<ResumeAiSuggestionsResult> requestImprovementSuggestions({
    required String userId,
    required ResumeContent content,
  }) async {
    final json = await _postAi(
      '/api/resume/suggestions',
      body: {
        'resumeUserId': userId,
        'resumeContent': content.toMap(),
      },
    );
    final rawList = json['suggestions'];
    final items = rawList is List
        ? rawList
            .whereType<Map>()
            .map(
              (item) => ResumeSuggestion.fromMap(
                Map<String, dynamic>.from(item),
              ),
            )
            .toList()
        : const <ResumeSuggestion>[];
    return ResumeAiSuggestionsResult(
      suggestions: items,
      model: (json['model'] as String?) ?? 'gemini',
    );
  }

  Future<Map<String, dynamic>> _postAi(
    String path, {
    required Map<String, dynamic> body,
  }) async {
    String? token;
    try {
      token = _tokenProvider != null
          ? await _tokenProvider()
          : (isFirebaseReady
              ? await _resolvedAuth.currentUser?.getIdToken()
              : null);
    } catch (_) {
      token = null;
    }

    if (token == null || token.trim().isEmpty) {
      throw const ResumeServiceException(
        'Please sign in with an approved Firebase account to use Gemini AI assistance. Your rule-based resume remains available.',
        statusCode: 401,
      );
    }

    final uri = Uri.parse('$_baseUrl$path');
    http.Response response;
    try {
      response = await _httpClient
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw const ResumeServiceException(
        'The AI request timed out. Your unsaved edits are safe—please try again.',
        statusCode: 504,
      );
    } catch (_) {
      throw const ResumeServiceException(
        'Could not connect to the IntelliCareer backend AI service. Ensure the backend is running. You can continue building and downloading your rule-based resume.',
      );
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
      } catch (_) {}
      throw const ResumeServiceException(
        'Received an unexpected response from the AI service. Please retry.',
        statusCode: 502,
      );
    }

    String detail = '';
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['detail'] is String) {
        detail = decoded['detail'] as String;
      }
    } catch (_) {}

    final friendlyMessage = switch (response.statusCode) {
      401 => detail.isNotEmpty
          ? detail
          : 'Your session expired. Please sign in again to use AI assistance.',
      403 => detail.isNotEmpty
          ? detail
          : 'You are not authorized to access this AI resume feature.',
      429 => detail.isNotEmpty
          ? detail
          : 'AI rate limit or quota reached. Please wait a moment and try again.',
      503 => detail.isNotEmpty
          ? detail
          : 'Gemini AI assistance is not configured on the backend yet. Your rule-based resume builder still works fully.',
      504 => detail.isNotEmpty
          ? detail
          : 'The AI service timed out. Your edits are safe—please try again.',
      _ => detail.isNotEmpty
          ? detail
          : 'AI assistance is temporarily unavailable (HTTP ${response.statusCode}). Your rule-based resume remains intact.',
    };

    throw ResumeServiceException(
      friendlyMessage,
      statusCode: response.statusCode,
    );
  }

  String _mapFirestoreError(FirebaseException e) {
    return switch (e.code) {
      'permission-denied' =>
        'Access denied while accessing your saved resumes. Ensure your account is approved and the latest Firestore security rules for the "resumes" collection are deployed.',
      'unauthenticated' =>
        'Your authentication session expired. Please sign in again.',
      'unavailable' =>
        'Cloud Firestore is temporarily unavailable. Your edits are preserved on screen—please try again.',
      'not-found' => 'The requested resume was not found.',
      _ => e.message ?? 'Could not sync resume with Firestore (${e.code}).',
    };
  }
}
