import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:diagnosethat/application/checkup_controller.dart';
import 'package:diagnosethat/features/checkup/checkup_collector.dart';
import 'package:diagnosethat/features/checkup/checkup_input.dart';
import 'package:diagnosethat/features/checkup/checkup_models.dart';
import 'package:diagnosethat/ipc/diagnosethat_ipc_client.dart';
import 'package:diagnosethat/logging/app_logger.dart';

/// Counts scans and returns one clean machine, so the lifetime rules can be
/// asserted without a service.
class _CountingCollector extends CheckupCollector {
  _CountingCollector() : super(ipc: DiagnoseThatIpcClient());

  int scans = 0;
  Completer<void>? gate;

  /// Marks the pipe connected so the controller will start a scan.
  void connect() => ipc.debugSetStatusForTest(
        const IpcStatus(state: IpcConnectionState.connected),
      );

  @override
  Future<CheckupInput> collect({
    CheckupStepCallback? onStep,
    DateTime? now,
  }) async {
    scans++;
    if (gate != null) await gate!.future;
    return CheckupInput(now: now ?? DateTime.now());
  }
}

void main() {
  test('the first visibility runs one scan', () async {
    final collector = _CountingCollector()..connect();
    final controller = CheckupController(
      collector: collector,
      logger: AppLogger(),
    );

    controller.ensureScanned();
    expect(controller.isRunning, isTrue);
    await Future<void>.delayed(Duration.zero);

    expect(collector.scans, 1);
    expect(controller.phase, CheckupPhase.ready);
    expect(controller.hasRun, isTrue);
  });

  test('revisiting the page does not scan again', () async {
    final collector = _CountingCollector()..connect();
    final controller = CheckupController(
      collector: collector,
      logger: AppLogger(),
    );

    controller.ensureScanned();
    await Future<void>.delayed(Duration.zero);
    controller.ensureScanned();
    controller.ensureScanned();
    await Future<void>.delayed(Duration.zero);

    expect(collector.scans, 1);
  });

  test('a scan in flight is not started twice', () async {
    final collector = _CountingCollector()..connect()..gate = Completer<void>();
    final controller = CheckupController(
      collector: collector,
      logger: AppLogger(),
    );

    controller.ensureScanned();
    controller.ensureScanned();
    expect(collector.scans, 1);

    collector.gate!.complete();
    await Future<void>.delayed(Duration.zero);
    expect(controller.phase, CheckupPhase.ready);
  });

  test('an explicit run always rescans, even after a report exists', () async {
    final collector = _CountingCollector()..connect();
    final controller = CheckupController(
      collector: collector,
      logger: AppLogger(),
    );

    controller.ensureScanned();
    await Future<void>.delayed(Duration.zero);
    await controller.run();

    expect(collector.scans, 2);
  });

  test('a scan requested before the pipe connects waits for it', () async {
    final collector = _CountingCollector();
    final controller = CheckupController(
      collector: collector,
      logger: AppLogger(),
    );

    controller.ensureScanned();
    await Future<void>.delayed(Duration.zero);
    expect(collector.scans, 0);
    expect(controller.phase, CheckupPhase.idle);

    collector.connect();
    await Future<void>.delayed(Duration.zero);

    expect(collector.scans, 1);
    expect(controller.phase, CheckupPhase.ready);
  });

  test('a clean machine reports ok and lists what ran', () async {
    final controller = CheckupController(
      collector: _CountingCollector(),
      logger: AppLogger(),
    );

    await controller.run();

    expect(controller.report, isNotNull);
    expect(controller.report!.verdict, CheckupSeverity.ok);
    expect(controller.report!.skipped, isNotEmpty);
  });
}
