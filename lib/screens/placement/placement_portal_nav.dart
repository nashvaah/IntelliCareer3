import 'package:material_ui/material_ui.dart';

/// All navigation destinations inside the IntelliCareer Placement Coordinator Portal.
enum PlacementPortalPage {
  overview(
    title: 'Placement Coordinator Dashboard',
    navLabel: 'Dashboard',
    icon: Icons.dashboard_rounded,
  ),
  profile(
    title: 'My Profile',
    navLabel: 'My Profile',
    icon: Icons.person_outline_rounded,
  ),
  students(
    title: 'Student Overview',
    navLabel: 'Student Overview',
    icon: Icons.groups_outlined,
  ),
  readiness(
    title: 'Placement Readiness',
    navLabel: 'Placement Readiness',
    icon: Icons.insights_rounded,
  ),
  companies(
    title: 'Company Management',
    navLabel: 'Companies',
    icon: Icons.business_outlined,
  ),
  jobsAndDrives(
    title: 'Jobs & Recruitment Drives',
    navLabel: 'Jobs & Drives',
    icon: Icons.work_outline_rounded,
  ),
  eligibility(
    title: 'Eligibility Matching',
    navLabel: 'Eligibility Matching',
    icon: Icons.fact_check_outlined,
  ),
  emailAnalyzer(
    title: 'Recruitment Email Analyzer',
    navLabel: 'Email Analyzer',
    icon: Icons.auto_awesome_outlined,
  ),
  announcements(
    title: 'Placement Announcements',
    navLabel: 'Announcements',
    icon: Icons.campaign_outlined,
  ),
  placementQa(
    title: 'Placement Q&A',
    navLabel: 'Placement Q&A',
    icon: Icons.question_answer_outlined,
  ),
  reports(
    title: 'Placement Reports',
    navLabel: 'Placement Reports',
    icon: Icons.bar_chart_rounded,
  ),
  approvals(
    title: 'Staff Advisor Approvals',
    navLabel: 'Advisor Approvals',
    icon: Icons.how_to_reg_outlined,
  ),
  settings(
    title: 'Settings',
    navLabel: 'Settings',
    icon: Icons.settings_outlined,
  );

  const PlacementPortalPage({
    required this.title,
    required this.navLabel,
    required this.icon,
  });

  final String title;
  final String navLabel;
  final IconData icon;
}
