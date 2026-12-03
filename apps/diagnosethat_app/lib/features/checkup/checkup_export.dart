/// Turns a checkup report into text a person can paste into an issue.
///
/// Pure function: no clipboard, no file system, no widgets — so the exact
/// output can be asserted in tests.
library;

import 'checkup_models.dart';

String checkupReportMarkdown(CheckupReport report) {
  final out = StringBuffer();
  final verdict = report.verdict;

  out.writeln('# DiagnoseThat checkup');
  out.writeln();
  out.writeln('**${verdict.verdictWord}.** ${report.headline}');
  out.writeln();
  out.writeln(
    '- Generated: ${_formatTimestamp(report.generatedAt)}',
  );
  out.writeln('- Checks run: ${report.checksRun.length}');
  out.writeln('- Findings: ${report.findings.length}');
  out.writeln(
    '- Severity: ${report.countOf(CheckupSeverity.critical)} critical, '
    '${report.countOf(CheckupSeverity.warning)} needs attention, '
    '${report.countOf(CheckupSeverity.notice)} worth knowing',
  );
  if (report.skipped.isNotEmpty) {
    out.writeln('- Checks that could not run: ${report.skipped.length}');
  }

  for (final finding in report.findings) {
    out.writeln();
    out.writeln('## ${finding.title}');
    out.writeln();
    out.writeln(
      '_${finding.severity.label} · ${finding.area.label} · '
      '`${finding.ruleId}`_',
    );
    out.writeln();
    if (finding.detail.isNotEmpty) {
      out.writeln(finding.detail);
      out.writeln();
    }
    if (finding.action.isNotEmpty) {
      out.writeln('**What to do:** ${finding.action}');
      out.writeln();
    }
    if (finding.evidence.isNotEmpty) {
      for (final evidence in finding.evidence) {
        out.writeln('- ${evidence.label}: ${evidence.value}');
      }
    }
  }

  if (report.skipped.isNotEmpty) {
    out.writeln();
    out.writeln('## Checks that could not run');
    out.writeln();
    for (final skipped in report.skipped) {
      out.writeln('- **${skipped.check}** — ${skipped.reason}');
    }
  }

  out.writeln();
  out.writeln('---');
  out.writeln('Generated locally by DiagnoseThat. Nothing was uploaded.');
  return out.toString();
}

String _formatTimestamp(DateTime time) {
  final local = time.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}
