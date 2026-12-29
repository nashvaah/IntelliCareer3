import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import '../core/constants/app_constants.dart';
import '../models/placement_models.dart';

/// Recruitment email analyzer client.
///
/// Always calls the backend endpoint (`POST /api/placement/analyze-email`) so
/// AI/LLM API keys are never exposed in frontend code. If the backend server
/// is unavailable, transparently falls back to a strict deterministic local
/// parser that extracts only explicitly present text (never inventing values).
class RecruitmentEmailAnalyzerService {
  RecruitmentEmailAnalyzerService({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  static const List<String> _knownSkills = [
    'Python',
    'Java',
    'Dart',
    'Flutter',
    'JavaScript',
    'TypeScript',
    'React',
    'Node.js',
    'SQL',
    'MySQL',
    'PostgreSQL',
    'MongoDB',
    'HTML',
    'CSS',
    'C++',
    'C#',
    'Machine Learning',
    'Artificial Intelligence',
    'Data Structures',
    'DSA',
    'Algorithms',
    'AWS',
    'Azure',
    'Docker',
    'Git',
    'REST API',
    'Spring Boot',
    'Django',
    'FastAPI',
  ];

  Future<ExtractedRecruitmentData> analyzeEmail(String emailText) async {
    final baseUrl = AppConstants.resolvedBackendBaseUrl;
    final uri = Uri.parse('$baseUrl/api/placement/analyze-email');

    try {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (token != null && token.isNotEmpty) {
        final response = await _httpClient
            .post(
              uri,
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
              body: jsonEncode({'emailText': emailText}),
            )
            .timeout(const Duration(seconds: 12));

        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body) as Map<String, dynamic>;
          return ExtractedRecruitmentData.fromMap(decoded);
        }
      }
    } catch (_) {
      // Backend LLM service unavailable — use transparent local deterministic extraction.
    }

    return deterministicParse(emailText);
  }

  /// Strict zero-hallucination local text parser used only when the backend
  /// AI/LLM endpoint is unreachable. Missing values are explicitly "Not specified".
  static ExtractedRecruitmentData deterministicParse(String emailText) {
    final text = emailText.trim();
    final lower = text.toLowerCase();

    String findMatch(String pattern) {
      final match = RegExp(
        pattern,
        caseSensitive: false,
        multiLine: true,
      ).firstMatch(text);
      if (match != null && match.groupCount >= 1) {
        final val = (match.group(1) ?? '')
            .replaceAll(RegExp(r'^[\s:;\-–|]+|[\s:;\-–|]+$'), '');
        if (val.isNotEmpty) return val;
      }
      return 'Not specified';
    }

    final companyName = findMatch(
      r'(?:company(?:\s+name)?|organization|employer)\s*[:\-]\s*([^\n\r]+)',
    );
    final website = findMatch(r'(https?://[^\s,;)\]>]+)');
    final contactEmail =
        findMatch(r'([A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,})');
    final contactPhone = findMatch(r'((?:\+91[\s\-]?)?[6-9][0-9]{9})');
    final jobTitle = findMatch(
      r'(?:job\s*title|role|position|designation)\s*[:\-]\s*([^\n\r]+)',
    );
    final location =
        findMatch(r'(?:location|work\s*location|place)\s*[:\-]\s*([^\n\r]+)');

    var employmentType = findMatch(
      r'(?:employment\s*type|job\s*type|type)\s*[:\-]\s*([^\n\r]+)',
    );
    if (employmentType == 'Not specified') {
      for (final label in const [
        'Full-Time',
        'Internship',
        'Contract',
        'Part-Time',
      ]) {
        if (lower.contains(label.toLowerCase())) {
          employmentType = label;
          break;
        }
      }
    }

    final vacancies = findMatch(
      r'(?:vacancies|openings|no\.?\s*of\s*positions)\s*[:\-]\s*([0-9]+)',
    );
    final salary = findMatch(
      r'(?:ctc|package|salary|stipend|compensation)\s*[:\-]\s*([^\n\r]+)',
    );
    final minCgpa = findMatch(
      r'(?:min(?:imum)?\s*cgpa|cgpa(?:\s*cutoff)?)\s*[:\-]?\s*([0-9]+(?:\.[0-9]+)?)',
    );
    var backlogs = findMatch(
      r'(?:backlog(?:s)?(?:\s+restrictions?)?|active\s+backlogs?)\s*[:\-]\s*([^\n\r]+)',
    );
    if (backlogs == 'Not specified' && lower.contains('no active backlog')) {
      backlogs = 'No active backlogs';
    } else if (backlogs == 'Not specified' && lower.contains('no backlog')) {
      backlogs = 'No backlogs allowed';
    }
    final degree =
        findMatch(r'(?:degree|qualification(?:s)?)\s*[:\-]\s*([^\n\r]+)');
    final experience = findMatch(r'(?:experience)\s*[:\-]\s*([^\n\r]+)');
    final deadline = findMatch(
      r'(?:application\s*deadline|last\s*date(?:\s*to\s*apply)?|apply\s*by|deadline)\s*[:\-]\s*([^\n\r]+)',
    );
    final recruitmentDate = findMatch(
      r'(?:recruitment\s*date|drive\s*date|interview\s*date|event\s*date)\s*[:\-]\s*([^\n\r]+)',
    );
    final selectionProcess =
        findMatch(r'(?:selection\s*process|rounds|stages)\s*[:\-]\s*([^\n\r]+)');

    final skills = _knownSkills
        .where(
          (skill) => RegExp(
            '\\b${RegExp.escape(skill)}\\b',
            caseSensitive: false,
          ).hasMatch(text),
        )
        .toList();

    final deptAliases = <String, List<String>>{
      'Information Technology': ['information technology', r'\bit\b'],
      'Computer Science': ['computer science', r'\bcse\b', r'\bcs\b'],
      'Electrical and Electronics': ['electrical and electronics', r'\beee\b'],
      'Electrical and Communication': [
        'electrical and communication',
        'electronics and communication',
        r'\bece\b',
      ],
      'Mechanical': ['mechanical', r'\bme\b'],
      'Robotics & Artificial Intelligence': [
        'robotics',
        'artificial intelligence',
        r'\brai\b',
      ],
    };
    final depts = <String>[];
    deptAliases.forEach((dept, aliases) {
      if (aliases.any((a) => RegExp(a, caseSensitive: false).hasMatch(lower))) {
        depts.add(dept);
      }
    });

    final batches = RegExp(r'\b(20[2-3][0-9](?:\s*[\-–]\s*20[2-3][0-9])?)\b')
        .allMatches(text)
        .map((m) => m.group(1)!)
        .toSet()
        .toList()
      ..sort();

    final summaryParts = <String>[
      if (companyName != 'Not specified') 'Company: $companyName',
      if (jobTitle != 'Not specified') 'Role: $jobTitle',
      if (salary != 'Not specified') 'CTC/Salary: $salary',
      if (deadline != 'Not specified') 'Deadline: $deadline',
    ];

    return ExtractedRecruitmentData(
      analysisMode: 'local_deterministic_parser',
      analysisNotice:
          'Backend AI/LLM service is not running at ${AppConstants.resolvedBackendBaseUrl}. Extracted fields were parsed locally from explicit text only (missing fields show "Not specified"). Review and edit carefully before saving.',
      companyName: companyName,
      companyWebsite: website,
      contactEmail: contactEmail,
      contactPhone: contactPhone,
      jobTitle: jobTitle,
      jobDescription: text.isEmpty
          ? 'Not specified'
          : (text.length > 1500 ? text.substring(0, 1500) : text),
      jobLocation: location,
      employmentType: employmentType,
      vacancies: vacancies,
      salary: salary,
      requiredQualifications: degree,
      requiredSkills: skills,
      requiredExperience: experience,
      eligibleDepartments: depts,
      requiredDegree: degree,
      minCgpa: minCgpa,
      eligibleGraduationYears: batches,
      backlogRestrictions: backlogs,
      applicationDeadline: deadline,
      recruitmentDate: recruitmentDate,
      selectionProcess: selectionProcess,
      onlineAssessmentDetails: findMatch(
        r'(?:online\s*(?:assessment|test)|aptitude\s*test)\s*[:\-]\s*([^\n\r]+)',
      ),
      technicalInterviewDetails:
          findMatch(r'(?:technical\s*interview)\s*[:\-]\s*([^\n\r]+)'),
      hrInterviewDetails: findMatch(r'(?:hr\s*interview)\s*[:\-]\s*([^\n\r]+)'),
      recruitmentSummary: summaryParts.isEmpty
          ? 'Parsed available explicit fields from the email. Please verify and complete missing details.'
          : summaryParts.join(' | '),
    );
  }
}
