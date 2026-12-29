import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../models/resume_models.dart';

/// Live paper-style Resume Preview rendered directly from [ResumeContent] and
/// [ResumeTemplate] — identical structure, headings, ordering, and typography
/// to `ResumePdfService`.
///
/// Always renders as clean white paper so the preview accurately matches the
/// exported PDF in both Light and Dark app themes.
/// Never displays placeholder or fabricated student information.
class ResumePreviewWidget extends StatelessWidget {
  const ResumePreviewWidget({
    super.key,
    required this.content,
    required this.template,
  });

  final ResumeContent content;
  final ResumeTemplate template;

  static const Color _paperBg = Color(0xFFFFFFFF);
  static const Color _textDark = Color(0xFF1E293B);
  static const Color _textMuted = Color(0xFF475569);
  static const Color _ruleLight = Color(0xFFCBD5E1);
  static const Color _classicAccent = Color(0xFF334E7B);

  @override
  Widget build(BuildContext context) {
    final isModern = template == ResumeTemplate.modernClean;
    final primaryColor =
        isModern ? AppColors.brightCyanBlue : AppColors.darkNavyBlue;
    const headingColor = AppColors.darkNavyBlue;
    final orderedSections = content.orderedActiveSections;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
      decoration: BoxDecoration(
        color: _paperBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFCBD5E1)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: orderedSections.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: Text(
                  'No resume data available yet. Add information in the editor or update your student profile.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: _textMuted, fontSize: 13.5),
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: orderedSections.map((section) {
                return switch (section) {
                  ResumeSectionId.personalInfo => _buildHeader(
                      content.personalInfo,
                      isModern: isModern,
                      primaryColor: primaryColor,
                      headingColor: headingColor,
                    ),
                  ResumeSectionId.professionalSummary => _buildSection(
                      title: section.displayTitle,
                      accentColor: primaryColor,
                      headingColor: headingColor,
                      isModern: isModern,
                      child: Text(
                        content.professionalSummary,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: _textDark,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ResumeSectionId.education => _buildSection(
                      title: section.displayTitle,
                      accentColor: primaryColor,
                      headingColor: headingColor,
                      isModern: isModern,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: content.education
                            .where((e) => !e.isEmpty)
                            .map(_buildEducationItem)
                            .toList(),
                      ),
                    ),
                  ResumeSectionId.technicalSkills => _buildSection(
                      title: section.displayTitle,
                      accentColor: primaryColor,
                      headingColor: headingColor,
                      isModern: isModern,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: content.technicalSkills.nonEmptyGroups
                            .map(
                              (group) => Padding(
                                padding: const EdgeInsets.only(bottom: 5),
                                child: Text.rich(
                                  TextSpan(
                                    children: [
                                      TextSpan(
                                        text: '${group.key}: ',
                                        style: const TextStyle(
                                          fontSize: 12.2,
                                          fontWeight: FontWeight.w700,
                                          color: _textDark,
                                        ),
                                      ),
                                      TextSpan(
                                        text: group.value.join(', '),
                                        style: const TextStyle(
                                          fontSize: 12.2,
                                          color: _textDark,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ResumeSectionId.projects => _buildSection(
                      title: section.displayTitle,
                      accentColor: primaryColor,
                      headingColor: headingColor,
                      isModern: isModern,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: content.projects
                            .where((p) => !p.isEmpty)
                            .map(_buildProjectItem)
                            .toList(),
                      ),
                    ),
                  ResumeSectionId.experience => _buildSection(
                      title: section.displayTitle,
                      accentColor: primaryColor,
                      headingColor: headingColor,
                      isModern: isModern,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: content.experience
                            .where((e) => !e.isEmpty)
                            .map(_buildExperienceItem)
                            .toList(),
                      ),
                    ),
                  ResumeSectionId.certifications => _buildSection(
                      title: section.displayTitle,
                      accentColor: primaryColor,
                      headingColor: headingColor,
                      isModern: isModern,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: content.certifications
                            .where((c) => !c.isEmpty)
                            .map(_buildCertificationItem)
                            .toList(),
                      ),
                    ),
                  ResumeSectionId.training => _buildSection(
                      title: section.displayTitle,
                      accentColor: primaryColor,
                      headingColor: headingColor,
                      isModern: isModern,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: content.training
                            .where((t) => !t.isEmpty)
                            .map(_buildTrainingItem)
                            .toList(),
                      ),
                    ),
                };
              }).toList(),
            ),
    );
  }

  Widget _buildHeader(
    ResumePersonalInfo info, {
    required bool isModern,
    required Color primaryColor,
    required Color headingColor,
  }) {
    final name = info.fullName.trim();
    final contactParts = info.formattedContactParts;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 18),
      padding: EdgeInsets.only(bottom: 12, left: isModern ? 12 : 0),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isModern ? primaryColor : _classicAccent,
            width: isModern ? 2.2 : 1.5,
          ),
          left: isModern
              ? BorderSide(color: primaryColor, width: 4)
              : BorderSide.none,
        ),
      ),
      child: Column(
        crossAxisAlignment:
            isModern ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          if (name.isNotEmpty)
            Text(
              name,
              textAlign: isModern ? TextAlign.left : TextAlign.center,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: headingColor,
                letterSpacing: -0.3,
              ),
            ),
          if (contactParts.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              contactParts.join('  •  '),
              textAlign: isModern ? TextAlign.left : TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                color: _textMuted,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSection({
    required String title,
    required Color accentColor,
    required Color headingColor,
    required bool isModern,
    required Widget child,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(bottom: 4),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: isModern ? accentColor : _ruleLight,
                  width: isModern ? 1.4 : 1.0,
                ),
              ),
            ),
            child: Text(
              title.toUpperCase(),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: headingColor,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }

  Widget _buildEducationItem(ResumeEducationEntry entry) {
    final title = entry.formattedTitle;
    final meta = entry.formattedMeta;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title.isNotEmpty)
            Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _textDark,
              ),
            ),
          if (entry.institution.trim().isNotEmpty)
            Text(
              entry.institution.trim(),
              style: const TextStyle(fontSize: 12.2, color: _textDark),
            ),
          if (meta.isNotEmpty)
            Text(
              meta,
              style: const TextStyle(fontSize: 11.5, color: _textMuted),
            ),
          if (entry.highlights.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                entry.highlights.trim(),
                style: const TextStyle(
                  fontSize: 12,
                  color: _textDark,
                  height: 1.4,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildProjectItem(ResumeProjectEntry entry) {
    final headerParts = [
      if (entry.title.trim().isNotEmpty) entry.title.trim(),
      if (entry.projectType.trim().isNotEmpty) '(${entry.projectType.trim()})',
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            headerParts.join(' '),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
          if (entry.technologies.isNotEmpty)
            Text(
              'Technologies: ${entry.technologies.join(', ')}',
              style: const TextStyle(
                fontSize: 11.3,
                fontStyle: FontStyle.italic,
                color: _textMuted,
              ),
            ),
          if (entry.description.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                entry.description.trim(),
                style: const TextStyle(
                  fontSize: 12.2,
                  color: _textDark,
                  height: 1.45,
                ),
              ),
            ),
          if (entry.link.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                entry.link.trim(),
                style: const TextStyle(fontSize: 11.2, color: _classicAccent),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildExperienceItem(ResumeExperienceEntry entry) {
    final roleLine = [
      if (entry.role.trim().isNotEmpty) entry.role.trim(),
      if (entry.organization.trim().isNotEmpty) entry.organization.trim(),
    ].join(' — ');
    final subLine = [
      if (entry.experienceType.trim().isNotEmpty) entry.experienceType.trim(),
      if (entry.duration.trim().isNotEmpty) entry.duration.trim(),
    ].join(' • ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (roleLine.isNotEmpty)
            Text(
              roleLine,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: _textDark,
              ),
            ),
          if (subLine.isNotEmpty)
            Text(
              subLine,
              style: const TextStyle(fontSize: 11.4, color: _textMuted),
            ),
          if (entry.description.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                entry.description.trim(),
                style: const TextStyle(
                  fontSize: 12.2,
                  color: _textDark,
                  height: 1.45,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCertificationItem(ResumeCertificationEntry entry) {
    final meta = [
      if (entry.issuer.trim().isNotEmpty) entry.issuer.trim(),
      if (entry.date.trim().isNotEmpty) entry.date.trim(),
      if (entry.credentialId.trim().isNotEmpty) 'ID: ${entry.credentialId.trim()}',
    ].join(' • ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            entry.title.trim(),
            style: const TextStyle(
              fontSize: 12.6,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
          if (meta.isNotEmpty)
            Text(
              meta,
              style: const TextStyle(fontSize: 11.4, color: _textMuted),
            ),
          if (entry.link.trim().isNotEmpty)
            Text(
              entry.link.trim(),
              style: const TextStyle(fontSize: 11.2, color: _classicAccent),
            ),
        ],
      ),
    );
  }

  Widget _buildTrainingItem(ResumeTrainingEntry entry) {
    final meta = [
      if (entry.provider.trim().isNotEmpty) entry.provider.trim(),
      if (entry.duration.trim().isNotEmpty) entry.duration.trim(),
    ].join(' • ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            entry.title.trim(),
            style: const TextStyle(
              fontSize: 12.6,
              fontWeight: FontWeight.w700,
              color: _textDark,
            ),
          ),
          if (meta.isNotEmpty)
            Text(
              meta,
              style: const TextStyle(fontSize: 11.4, color: _textMuted),
            ),
          if (entry.details.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                entry.details.trim(),
                style: const TextStyle(
                  fontSize: 12,
                  color: _textDark,
                  height: 1.4,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
