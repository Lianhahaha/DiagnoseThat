/// Result models for the System Checkup.
///
/// Pure Dart on purpose: rules and models must be testable without a Windows
/// host, a live service, or a widget tree.
library;

/// How much a finding matters, worst first so list order is also priority.
enum CheckupSeverity { critical, warning, notice, ok }

extension CheckupSeverityX on CheckupSeverity {
  String get label => switch (this) {
        CheckupSeverity.critical => 'Critical',
        CheckupSeverity.warning => 'Needs attention',
        CheckupSeverity.notice => 'Worth knowing',
        CheckupSeverity.ok => 'Fine',
      };

  /// Short verb for the verdict sentence.
  String get verdictWord => switch (this) {
        CheckupSeverity.critical => 'Something is broken',
        CheckupSeverity.warning => 'Something needs attention',
        CheckupSeverity.notice => 'Mostly healthy, with notes',
        CheckupSeverity.ok => 'Nothing needs your attention',
      };
}

/// Which part of the machine a finding belongs to.
enum CheckupArea {
  storage,
  hardware,
  memory,
  processor,
  graphics,
  network,
  operatingSystem,
  software,
  security,
  crashes,
}

extension CheckupAreaX on CheckupArea {
  String get label => switch (this) {
        CheckupArea.storage => 'Storage',
        CheckupArea.hardware => 'Hardware',
        CheckupArea.memory => 'Memory',
        CheckupArea.processor => 'Processor',
        CheckupArea.graphics => 'Graphics',
        CheckupArea.network => 'Network',
        CheckupArea.operatingSystem => 'Windows',
        CheckupArea.software => 'Software',
        CheckupArea.security => 'Security',
        CheckupArea.crashes => 'Crashes',
      };
}

/// Where the user can go to see the raw evidence for a finding.
enum CheckupTarget {
  timeline,
  inventoryStorage,
  inventoryDrivers,
  inventoryServices,
  inventoryBattery,
  inventorySystem,
  inventoryDevices,
  healthDisk,
  healthMemory,
  healthCpu,
  healthGpu,
  healthNetwork,
  diagnostics,
}

class CheckupEvidence {
  const CheckupEvidence(this.label, this.value);

  final String label;
  final String value;
}

class CheckupFinding {
  const CheckupFinding({
    required this.ruleId,
    required this.severity,
    required this.area,
    required this.title,
    required this.detail,
    required this.action,
    this.evidence = const [],
    this.target,
    this.count = 0,
  });

  /// Stable identifier, e.g. `storage.smart_failure_predicted`.
  /// Tests and deduplication depend on it staying stable.
  final String ruleId;
  final CheckupSeverity severity;
  final CheckupArea area;

  /// Level 1: the plain-language finding. No Event IDs in here.
  final String title;

  /// Level 2: why it matters, in one or two sentences.
  final String detail;

  /// What the user can do next. Never a destructive action.
  final String action;

  final List<CheckupEvidence> evidence;
  final CheckupTarget? target;

  /// Number of occurrences for event-based findings (0 when not applicable).
  final int count;
}

/// A check that could not run, and why. Silently skipping a check would make
/// a clean report a lie, so these are surfaced next to the findings.
class CheckupSkipped {
  const CheckupSkipped({required this.check, required this.reason});

  final String check;
  final String reason;
}

class CheckupReport {
  const CheckupReport({
    required this.generatedAt,
    required this.duration,
    required this.findings,
    required this.checksRun,
    this.skipped = const [],
  });

  final DateTime generatedAt;
  final Duration duration;
  final List<CheckupFinding> findings;
  final List<String> checksRun;
  final List<CheckupSkipped> skipped;

  bool get isClean => findings.every((f) => f.severity == CheckupSeverity.ok);

  CheckupSeverity get verdict {
    var worst = CheckupSeverity.ok;
    for (final finding in findings) {
      if (finding.severity.index < worst.index) worst = finding.severity;
    }
    return worst;
  }

  int countOf(CheckupSeverity severity) =>
      findings.where((f) => f.severity == severity).length;

  List<CheckupFinding> findingsIn(CheckupArea? area) => area == null
      ? findings
      : findings.where((f) => f.area == area).toList(growable: false);

  /// One sentence that states the verdict and the strongest evidence for it.
  String get headline {
    final actionable = findings
        .where((f) => f.severity != CheckupSeverity.ok)
        .toList(growable: false);
    if (actionable.isEmpty) {
      if (checksRun.isEmpty) return 'No checks could run.';
      if (checksRun.length == 1) return 'The check passed.';
      return 'All ${checksRun.length} checks passed.';
    }
    if (actionable.length == 1) {
      return actionable.single.title;
    }
    // A critical finding is the headline; naming it beats counting it.
    if (actionable.first.severity == CheckupSeverity.critical) {
      return actionable.first.title;
    }
    return '${actionable.length} things to look at.';
  }
}
