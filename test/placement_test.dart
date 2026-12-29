import 'package:flutter_test/flutter_test.dart';
import 'package:intellicareer/models/account_status.dart';
import 'package:intellicareer/models/placement_models.dart';
import 'package:intellicareer/models/student_profile.dart';
import 'package:intellicareer/models/user_profile.dart';
import 'package:intellicareer/models/user_role.dart';
import 'package:intellicareer/services/placement_service.dart';
import 'package:intellicareer/services/recruitment_email_analyzer_service.dart';

void main() {
  test('Deterministic email parser extracts explicit fields without inventing missing data', () {
    const email = '''
Company Name: Acme Systems
Website: https://acme.example.com
Job Title: Software Engineer Trainee
Location: Kochi
CTC: 6.5 LPA
Minimum CGPA: 7.5
Required Skills: Python, SQL, Flutter
Eligible Departments: Computer Science, Information Technology
Application Deadline: 2027-01-15
Backlogs: No active backlogs
Contact: hr@acme.example.com
''';

    final result = RecruitmentEmailAnalyzerService.deterministicParse(email);
    expect(result.companyName, equals('Acme Systems'));
    expect(result.companyWebsite, equals('https://acme.example.com'));
    expect(result.jobTitle, equals('Software Engineer Trainee'));
    expect(result.salary, equals('6.5 LPA'));
    expect(result.minCgpa, equals('7.5'));
    expect(result.requiredSkills, containsAll(['Python', 'SQL', 'Flutter']));
    expect(
      result.eligibleDepartments,
      containsAll(['Computer Science', 'Information Technology']),
    );
    expect(result.applicationDeadline, equals('2027-01-15'));
    expect(result.vacancies, equals('Not specified'));
    expect(result.recruitmentDate, equals('Not specified'));
  });

  test('Eligibility matching categorizes Eligible, Potentially Eligible, and Not Eligible accurately', () {
    const job = JobOpportunity(
      id: 'j1',
      companyId: 'c1',
      companyName: 'Acme',
      title: 'Developer',
      eligibleDepartments: ['Computer Science'],
      minCgpa: 7.5,
      requiredSkills: ['Python'],
    );

    const eligibleStu = UserProfile(
      uid: 'u1',
      name: 'Alice',
      email: 'alice@college.edu',
      role: UserRole.student,
      accountStatus: AccountStatus.approved,
      department: 'Computer Science',
      cgpa: 8.6,
      skills: ['Python', 'SQL'],
    );
    const missingSkillsStu = UserProfile(
      uid: 'u2',
      name: 'Bob',
      email: 'bob@college.edu',
      role: UserRole.student,
      accountStatus: AccountStatus.approved,
      department: 'Computer Science',
      cgpa: 8.0,
    );
    const lowCgpaStu = UserProfile(
      uid: 'u3',
      name: 'Cara',
      email: 'cara@college.edu',
      role: UserRole.student,
      accountStatus: AccountStatus.approved,
      department: 'Computer Science',
      cgpa: 6.5,
      skills: ['Python'],
    );

    final e1 = evaluateStudentEligibility(
      job: job,
      student: eligibleStu,
      profile: StudentProfile.fromUserProfile(eligibleStu),
    );
    final e2 = evaluateStudentEligibility(
      job: job,
      student: missingSkillsStu,
      profile: StudentProfile.fromUserProfile(missingSkillsStu),
    );
    final e3 = evaluateStudentEligibility(
      job: job,
      student: lowCgpaStu,
      profile: StudentProfile.fromUserProfile(lowCgpaStu),
    );

    expect(e1.category, equals(EligibilityCategory.eligible));
    expect(e2.category, equals(EligibilityCategory.potentiallyEligible));
    expect(e3.category, equals(EligibilityCategory.notEligible));
    expect(e3.unmetCriteria.first, contains('CGPA 6.50 below required 7.50'));
  });

  test('CSV export formats real student records cleanly', () {
    const stu = UserProfile(
      uid: 'u1',
      name: 'Asha, K',
      email: 'asha@college.edu',
      role: UserRole.student,
      accountStatus: AccountStatus.approved,
      department: 'Computer Science',
      batch: '2022–2026',
      currentSemester: 6,
      cgpa: 8.9,
      skills: ['Python', 'Flutter'],
    );
    final csv = PlacementService.buildStudentsCsv(
      const [stu],
      {'u1': StudentProfile.fromUserProfile(stu)},
    );
    expect(csv, contains('Name,Email,Department,Batch,Semester,CGPA'));
    expect(csv, contains('"Asha, K",asha@college.edu'));
    expect(csv, contains('Python; Flutter'));
  });
}
