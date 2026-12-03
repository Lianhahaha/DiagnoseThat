import 'package:flutter_test/flutter_test.dart';
import 'package:diagnosethat/features/checkup/checkup_export.dart';
import 'package:diagnosethat/features/checkup/checkup_models.dart';

void main() {
  final report = CheckupReport(
    generatedAt: DateTime(2026, 12, 2, 9, 30),
    duration: const Duration(milliseconds: 840),
    checksRun: const ['Disk health', 'Free space'],
    findings: const [
      CheckupFinding(
        ruleId: 'storage.smart_failure_predicted',
        severity: CheckupSeverity.critical,
        area: CheckupArea.storage,
        title: 'Samsung SSD 990 says it is failing',
        detail: 'The drive raised a failure prediction.',
        action: 'Back up now.',
        evidence: [CheckupEvidence('Bus', 'NVMe')],
      ),
    ],
    skipped: const [
      CheckupSkipped(
        check: 'Battery wear',
        reason: 'This machine did not report a battery.',
      ),
    ],
  );

  test('markdown carries the verdict, the rule id and the next step', () {
    final text = checkupReportMarkdown(report);

    expect(text, contains('**Something is broken.**'));
    expect(text, contains('Samsung SSD 990 says it is failing'));
    expect(text, contains('`storage.smart_failure_predicted`'));
    expect(text, contains('**What to do:** Back up now.'));
    expect(text, contains('- Bus: NVMe'));
    expect(text, contains('Checks that could not run'));
    expect(text, contains('This machine did not report a battery.'));
    expect(text, contains('Nothing was uploaded'));
  });

  test('a clean report still lists the checks that ran', () {
    final clean = CheckupReport(
      generatedAt: DateTime(2026, 12, 2, 9, 30),
      duration: const Duration(milliseconds: 400),
      checksRun: const ['Disk health'],
      findings: const [],
    );

    final text = checkupReportMarkdown(clean);

    expect(text, contains('**Nothing needs your attention.**'));
    expect(text, contains('Checks run: 1'));
    expect(text, isNot(contains('WHAT COULD NOT BE CHECKED')));
  });
}
