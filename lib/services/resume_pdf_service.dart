import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/resume_models.dart';

/// Generates downloadable multi-page PDF documents strictly from the unified
/// [ResumeContent] produced by the Rule-Based Resume Generation Algorithm.
///
/// Section order, headings, and formatting match `ResumePreviewWidget` 1:1.
class ResumePdfService {
  const ResumePdfService();

  static const PdfColor _classicPrimary = PdfColor.fromInt(0xFF20375D);
  static const PdfColor _classicAccent = PdfColor.fromInt(0xFF334E7B);
  static const PdfColor _modernAccent = PdfColor.fromInt(0xFF00ABE4);
  static const PdfColor _textDark = PdfColor.fromInt(0xFF1E293B);
  static const PdfColor _textMuted = PdfColor.fromInt(0xFF475569);
  static const PdfColor _ruleLight = PdfColor.fromInt(0xFFCBD5E1);

  /// Builds a sanitized PDF filename suitable for placement applications.
  static String buildFileName(ResumeContent content) {
    final base = content.personalInfo.fullName.trim().isNotEmpty
        ? content.personalInfo.fullName.trim()
        : content.title.trim();
    final safe = base
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return '${safe.isEmpty ? 'IntelliCareer' : safe}_Resume.pdf';
  }

  /// Renders the exact [content] in [template] style into multi-page PDF bytes.
  Future<Uint8List> generatePdfBytes(
    ResumeContent content, {
    ResumeTemplate template = ResumeTemplate.classicProfessional,
  }) async {
    final pdf = pw.Document(
      title: content.title,
      author: content.personalInfo.fullName,
      creator: 'IntelliCareer AI Resume Builder',
    );

    final isModern = template == ResumeTemplate.modernClean;
    final primaryColor = isModern ? _modernAccent : _classicPrimary;
    final headingColor = isModern ? _classicPrimary : _classicPrimary;
    final orderedSections = content.orderedActiveSections;

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.symmetric(horizontal: 40, vertical: 36),
        footer: (context) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            context.pagesCount > 1
                ? 'Page ${context.pageNumber} of ${context.pagesCount}'
                : '',
            style: const pw.TextStyle(fontSize: 8.5, color: _textMuted),
          ),
        ),
        build: (context) {
          final widgets = <pw.Widget>[];

          for (final section in orderedSections) {
            switch (section) {
              case ResumeSectionId.personalInfo:
                widgets.add(
                  _buildHeader(
                    content.personalInfo,
                    isModern: isModern,
                    primaryColor: primaryColor,
                    headingColor: headingColor,
                  ),
                );
                widgets.add(pw.SizedBox(height: 14));
              case ResumeSectionId.professionalSummary:
                widgets.add(
                  _buildSectionBlock(
                    title: section.displayTitle,
                    accentColor: primaryColor,
                    headingColor: headingColor,
                    isModern: isModern,
                    children: [
                      pw.Text(
                        _toPdfSafeText(content.professionalSummary),
                        style: const pw.TextStyle(
                          fontSize: 9.8,
                          color: _textDark,
                          lineSpacing: 3,
                        ),
                      ),
                    ],
                  ),
                );
              case ResumeSectionId.education:
                widgets.add(
                  _buildSectionBlock(
                    title: section.displayTitle,
                    accentColor: primaryColor,
                    headingColor: headingColor,
                    isModern: isModern,
                    children: content.education
                        .where((e) => !e.isEmpty)
                        .map(_buildEducationItem)
                        .toList(),
                  ),
                );
              case ResumeSectionId.technicalSkills:
                widgets.add(
                  _buildSectionBlock(
                    title: section.displayTitle,
                    accentColor: primaryColor,
                    headingColor: headingColor,
                    isModern: isModern,
                    children: content.technicalSkills.nonEmptyGroups
                        .map(
                          (group) => pw.Padding(
                            padding: const pw.EdgeInsets.only(bottom: 4),
                            child: pw.RichText(
                              text: pw.TextSpan(
                                children: [
                                  pw.TextSpan(
                                    text: '${group.key}: ',
                                    style: pw.TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: pw.FontWeight.bold,
                                      color: _textDark,
                                    ),
                                  ),
                                  pw.TextSpan(
                                    text: group.value.join(', '),
                                    style: const pw.TextStyle(
                                      fontSize: 9.5,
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
                );
              case ResumeSectionId.projects:
                widgets.add(
                  _buildSectionBlock(
                    title: section.displayTitle,
                    accentColor: primaryColor,
                    headingColor: headingColor,
                    isModern: isModern,
                    children: content.projects
                        .where((p) => !p.isEmpty)
                        .map(_buildProjectItem)
                        .toList(),
                  ),
                );
              case ResumeSectionId.experience:
                widgets.add(
                  _buildSectionBlock(
                    title: section.displayTitle,
                    accentColor: primaryColor,
                    headingColor: headingColor,
                    isModern: isModern,
                    children: content.experience
                        .where((e) => !e.isEmpty)
                        .map(_buildExperienceItem)
                        .toList(),
                  ),
                );
              case ResumeSectionId.certifications:
                widgets.add(
                  _buildSectionBlock(
                    title: section.displayTitle,
                    accentColor: primaryColor,
                    headingColor: headingColor,
                    isModern: isModern,
                    children: content.certifications
                        .where((c) => !c.isEmpty)
                        .map(_buildCertificationItem)
                        .toList(),
                  ),
                );
              case ResumeSectionId.training:
                widgets.add(
                  _buildSectionBlock(
                    title: section.displayTitle,
                    accentColor: primaryColor,
                    headingColor: headingColor,
                    isModern: isModern,
                    children: content.training
                        .where((t) => !t.isEmpty)
                        .map(_buildTrainingItem)
                        .toList(),
                  ),
                );
            }
          }

          return widgets;
        },
      ),
    );

    return pdf.save();
  }

  /// Generates and triggers a cross-platform PDF download / share sheet.
  Future<void> downloadPdf(
    ResumeContent content, {
    ResumeTemplate template = ResumeTemplate.classicProfessional,
    Uint8List? prebuiltBytes,
  }) async {
    final bytes = prebuiltBytes ??
        await generatePdfBytes(content, template: template);
    final fileName = buildFileName(content);
    await Printing.sharePdf(bytes: bytes, filename: fileName);
  }

  pw.Widget _buildHeader(
    ResumePersonalInfo info, {
    required bool isModern,
    required PdfColor primaryColor,
    required PdfColor headingColor,
  }) {
    final name = info.fullName.trim().isNotEmpty ? info.fullName.trim() : '';
    final contactLine = _toPdfSafeText(info.formattedContactParts.join('  |  '));

    return pw.Container(
      width: double.infinity,
      padding: pw.EdgeInsets.only(bottom: 10, left: isModern ? 10 : 0),
      decoration: pw.BoxDecoration(
        border: pw.Border(
          bottom: pw.BorderSide(
            color: isModern ? primaryColor : _classicAccent,
            width: isModern ? 2 : 1.4,
          ),
          left: isModern
              ? pw.BorderSide(color: primaryColor, width: 4)
              : pw.BorderSide.none,
        ),
      ),
      child: pw.Column(
        crossAxisAlignment:
            isModern ? pw.CrossAxisAlignment.start : pw.CrossAxisAlignment.center,
        children: [
          if (name.isNotEmpty)
            pw.Text(
              name,
              style: pw.TextStyle(
                fontSize: 20,
                fontWeight: pw.FontWeight.bold,
                color: headingColor,
              ),
            ),
          if (contactLine.isNotEmpty) ...[
            pw.SizedBox(height: 5),
            pw.Text(
              contactLine,
              textAlign: isModern ? pw.TextAlign.left : pw.TextAlign.center,
              style: const pw.TextStyle(
                fontSize: 9,
                color: _textMuted,
                lineSpacing: 2,
              ),
            ),
          ],
        ],
      ),
    );
  }

  pw.Widget _buildSectionBlock({
    required String title,
    required PdfColor accentColor,
    required PdfColor headingColor,
    required bool isModern,
    required List<pw.Widget> children,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 12),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.only(bottom: 3),
            decoration: pw.BoxDecoration(
              border: pw.Border(
                bottom: pw.BorderSide(
                  color: isModern ? accentColor : _ruleLight,
                  width: isModern ? 1.2 : 0.9,
                ),
              ),
            ),
            child: pw.Text(
              title.toUpperCase(),
              style: pw.TextStyle(
                fontSize: 10.5,
                fontWeight: pw.FontWeight.bold,
                color: headingColor,
                letterSpacing: 0.7,
              ),
            ),
          ),
          pw.SizedBox(height: 6),
          ...children,
        ],
      ),
    );
  }

  pw.Widget _buildEducationItem(ResumeEducationEntry entry) {
    final title = _toPdfSafeText(entry.formattedTitle);
    final meta = _toPdfSafeText(entry.formattedMeta);
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 6),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          if (title.isNotEmpty)
            pw.Text(
              title,
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                color: _textDark,
              ),
            ),
          if (entry.institution.trim().isNotEmpty)
            pw.Text(
              _toPdfSafeText(entry.institution.trim()),
              style: const pw.TextStyle(fontSize: 9.5, color: _textDark),
            ),
          if (meta.isNotEmpty)
            pw.Text(
              meta,
              style: const pw.TextStyle(fontSize: 9, color: _textMuted),
            ),
          if (entry.highlights.trim().isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 2),
              child: pw.Text(
                _toPdfSafeText(entry.highlights.trim()),
                style: const pw.TextStyle(
                  fontSize: 9.2,
                  color: _textDark,
                  lineSpacing: 2.5,
                ),
              ),
            ),
        ],
      ),
    );
  }

  pw.Widget _buildProjectItem(ResumeProjectEntry entry) {
    final headerParts = [
      if (entry.title.trim().isNotEmpty) entry.title.trim(),
      if (entry.projectType.trim().isNotEmpty) '(${entry.projectType.trim()})',
    ];
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 7),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Text(
                  _toPdfSafeText(headerParts.join(' ')),
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                    color: _textDark,
                  ),
                ),
              ),
              if (entry.technologies.isNotEmpty)
                pw.SizedBox(width: 8),
            ],
          ),
          if (entry.technologies.isNotEmpty)
            pw.Text(
              'Technologies: ${entry.technologies.join(', ')}',
              style: pw.TextStyle(
                fontSize: 8.8,
                fontStyle: pw.FontStyle.italic,
                color: _textMuted,
              ),
            ),
          if (entry.description.trim().isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 2),
              child: pw.Text(
                _toPdfSafeText(entry.description.trim()),
                style: const pw.TextStyle(
                  fontSize: 9.4,
                  color: _textDark,
                  lineSpacing: 2.5,
                ),
              ),
            ),
          if (entry.link.trim().isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 1.5),
              child: pw.Text(
                entry.link.trim(),
                style: const pw.TextStyle(
                  fontSize: 8.6,
                  color: _classicAccent,
                ),
              ),
            ),
        ],
      ),
    );
  }

  pw.Widget _buildExperienceItem(ResumeExperienceEntry entry) {
    final roleLine = _toPdfSafeText([
      if (entry.role.trim().isNotEmpty) entry.role.trim(),
      if (entry.organization.trim().isNotEmpty) entry.organization.trim(),
    ].join(' - '));
    final subLine = _toPdfSafeText([
      if (entry.experienceType.trim().isNotEmpty) entry.experienceType.trim(),
      if (entry.duration.trim().isNotEmpty) entry.duration.trim(),
    ].join(' | '));
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 7),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          if (roleLine.isNotEmpty)
            pw.Text(
              roleLine,
              style: pw.TextStyle(
                fontSize: 10,
                fontWeight: pw.FontWeight.bold,
                color: _textDark,
              ),
            ),
          if (subLine.isNotEmpty)
            pw.Text(
              subLine,
              style: const pw.TextStyle(fontSize: 8.9, color: _textMuted),
            ),
          if (entry.description.trim().isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 2),
              child: pw.Text(
                _toPdfSafeText(entry.description.trim()),
                style: const pw.TextStyle(
                  fontSize: 9.4,
                  color: _textDark,
                  lineSpacing: 2.5,
                ),
              ),
            ),
        ],
      ),
    );
  }

  pw.Widget _buildCertificationItem(ResumeCertificationEntry entry) {
    final meta = _toPdfSafeText([
      if (entry.issuer.trim().isNotEmpty) entry.issuer.trim(),
      if (entry.date.trim().isNotEmpty) entry.date.trim(),
      if (entry.credentialId.trim().isNotEmpty) 'ID: ${entry.credentialId.trim()}',
    ].join(' | '));
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 5),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          if (entry.title.trim().isNotEmpty)
            pw.Text(
              _toPdfSafeText(entry.title.trim()),
              style: pw.TextStyle(
                fontSize: 9.6,
                fontWeight: pw.FontWeight.bold,
                color: _textDark,
              ),
            ),
          if (meta.isNotEmpty)
            pw.Text(
              meta,
              style: const pw.TextStyle(fontSize: 8.9, color: _textMuted),
            ),
          if (entry.link.trim().isNotEmpty)
            pw.Text(
              entry.link.trim(),
              style: const pw.TextStyle(fontSize: 8.5, color: _classicAccent),
            ),
        ],
      ),
    );
  }

  pw.Widget _buildTrainingItem(ResumeTrainingEntry entry) {
    final meta = _toPdfSafeText([
      if (entry.provider.trim().isNotEmpty) entry.provider.trim(),
      if (entry.duration.trim().isNotEmpty) entry.duration.trim(),
    ].join(' | '));
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 5),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          if (entry.title.trim().isNotEmpty)
            pw.Text(
              _toPdfSafeText(entry.title.trim()),
              style: pw.TextStyle(
                fontSize: 9.6,
                fontWeight: pw.FontWeight.bold,
                color: _textDark,
              ),
            ),
          if (meta.isNotEmpty)
            pw.Text(
              meta,
              style: const pw.TextStyle(fontSize: 8.9, color: _textMuted),
            ),
          if (entry.details.trim().isNotEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 1.5),
              child: pw.Text(
                _toPdfSafeText(entry.details.trim()),
                style: const pw.TextStyle(
                  fontSize: 9.2,
                  color: _textDark,
                  lineSpacing: 2.3,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Converts common typographic punctuation unsupported by built-in PDF
  /// Helvetica into crisp ASCII equivalents so no missing glyphs appear.
  static String _toPdfSafeText(String raw) {
    return raw
        .replaceAll('•', '|')
        .replaceAll('–', '-')
        .replaceAll('—', ' - ')
        .replaceAll('’', "'")
        .replaceAll('‘', "'")
        .replaceAll('“', '"')
        .replaceAll('”', '"')
        .replaceAll('…', '...');
  }
}
