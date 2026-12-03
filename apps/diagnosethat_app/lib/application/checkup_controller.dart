import 'dart:async';

import 'package:flutter/foundation.dart';

import '../features/checkup/checkup_collector.dart';
import '../features/checkup/checkup_models.dart';
import '../features/checkup/checkup_rules.dart';
import '../ipc/diagnosethat_ipc_client.dart';
import '../logging/app_logger.dart';
import '../presentation/utils/diagnosethat_user_errors.dart';

enum CheckupPhase { idle, running, ready, failed }

/// Runs the System Checkup and holds its latest report.
///
/// One scan at a time: a second "Run checkup" while one is running is ignored
/// rather than queued, so the button cannot stack work on a slow machine.
class CheckupController extends ChangeNotifier {
  CheckupController({
    required this.collector,
    required this.logger,
  }) {
    collector.ipc.addListener(_onIpcStatus);
  }

  final CheckupCollector collector;
  final AppLogger logger;

  /// True when the user asked for a scan before the service was reachable.
  /// The next connected status runs it, so a cold launch into Checkup does not
  /// report a failure that fixes itself 200 ms later.
  bool _requested = false;

  CheckupPhase phase = CheckupPhase.idle;
  CheckupReport? report;
  String? error;
  String step = '';

  /// Set when the user has seen a report, so revisiting the page does not
  /// re-run a scan until they ask or the machine reconnects.
  bool _ranOnce = false;

  bool get isRunning => phase == CheckupPhase.running;
  bool get hasRun => _ranOnce;

  Future<void> run({bool silent = false}) async {
    if (isRunning) return;
    phase = CheckupPhase.running;
    error = null;
    step = CheckupSteps.hardware;
    notifyListeners();

    final started = DateTime.now();
    try {
      final input = await collector.collect(
        onStep: (next) {
          step = next;
          notifyListeners();
        },
      );
      step = CheckupSteps.evaluate;
      notifyListeners();

      final evaluation = evaluateCheckup(input);
      report = CheckupReport(
        generatedAt: DateTime.now(),
        duration: DateTime.now().difference(started),
        findings: evaluation.findings,
        checksRun: evaluation.checksRun,
        skipped: evaluation.skipped,
      );
      phase = CheckupPhase.ready;
      _ranOnce = true;
      logger.info(
        'checkup',
        'Checkup finished: ${report!.verdict.name}, '
            '${report!.findings.length} findings, '
            '${report!.skipped.length} skipped',
      );
    } catch (e) {
      phase = CheckupPhase.failed;
      error = silent ? 'Checkup could not run.' : DiagnoseThatUserErrors.fromObject(e);
      logger.warn('checkup', 'Checkup failed: $e');
    } finally {
      step = '';
      notifyListeners();
    }
  }

  /// Runs the first scan when the page becomes visible, and does nothing
  /// otherwise. The hidden page must not scan at launch: the checkup reads nine
  /// inventory domains and two event-log channels, and most sessions never open
  /// it.
  void ensureScanned() {
    if (isRunning || hasRun) return;
    _requested = true;
    if (collector.ipc.status.state == IpcConnectionState.connected) {
      _runRequested();
    }
  }

  void _onIpcStatus() {
    if (!_requested || isRunning || hasRun) return;
    if (collector.ipc.status.state == IpcConnectionState.connected) {
      _runRequested();
    }
  }

  void _runRequested() {
    _requested = false;
    unawaited(run(silent: true));
  }

  @override
  void dispose() {
    collector.ipc.removeListener(_onIpcStatus);
    super.dispose();
  }

  /// Clears the report without touching the service. Used by the empty state's
  /// "Run checkup" affordance and by tests.
  void reset() {
    phase = CheckupPhase.idle;
    report = null;
    error = null;
    step = '';
    _ranOnce = false;
    notifyListeners();
  }

  @visibleForTesting
  void debugSetReportForTest(CheckupReport? value, {String? error}) {
    report = value;
    this.error = error;
    phase = error == null ? CheckupPhase.ready : CheckupPhase.failed;
    _ranOnce = value != null;
    notifyListeners();
  }
}
