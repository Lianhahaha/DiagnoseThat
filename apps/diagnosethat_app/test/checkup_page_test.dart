import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:diagnosethat/app/theme/diagnosethat_theme.dart';
import 'package:diagnosethat/application/checkup_controller.dart';
import 'package:diagnosethat/application/connection_controller.dart';
import 'package:diagnosethat/application/health_navigation.dart';
import 'package:diagnosethat/application/service_lifecycle_controller.dart';
import 'package:diagnosethat/application/shell_navigation.dart';
import 'package:diagnosethat/features/checkup/checkup_collector.dart';
import 'package:diagnosethat/features/checkup/checkup_models.dart';
import 'package:diagnosethat/ipc/diagnosethat_ipc_client.dart';
import 'package:diagnosethat/logging/app_logger.dart';
import 'package:diagnosethat/platform/diagnosethat_service_scm.dart';
import 'package:diagnosethat/presentation/checkup/checkup_page.dart';
import 'package:diagnosethat/presentation/components/service_lifecycle_controls.dart';

class _StoppedScm implements DiagnoseThatServiceScm {
  @override
  DiagnoseThatServiceScmSnapshot query() =>
      const DiagnoseThatServiceScmSnapshot(state: DiagnoseThatServiceScmState.stopped);
}

CheckupFinding _finding({
  String ruleId = 'storage.volume_low_space',
  CheckupSeverity severity = CheckupSeverity.warning,
  CheckupArea area = CheckupArea.storage,
  String title = 'Windows (C:) has 8.4% free',
  String detail = 'Below 10% free, Windows Update starts to struggle.',
  String action = 'Free space in Settings → System → Storage.',
  List<CheckupEvidence> evidence = const [
    CheckupEvidence('Free', '42.0 GB'),
    CheckupEvidence('Total', '500.0 GB'),
  ],
  CheckupTarget? target = CheckupTarget.healthDisk,
}) =>
    CheckupFinding(
      ruleId: ruleId,
      severity: severity,
      area: area,
      title: title,
      detail: detail,
      action: action,
      evidence: evidence,
      target: target,
    );

CheckupReport _report({
  List<CheckupFinding>? findings,
  List<CheckupSkipped> skipped = const [],
  List<String> checksRun = const [
    'Disk health',
    'Free space',
    'Memory pressure',
    'Service state',
  ],
}) =>
    CheckupReport(
      generatedAt: DateTime(2026, 12, 2, 9, 30),
      duration: const Duration(milliseconds: 840),
      findings: findings ?? [_finding()],
      checksRun: checksRun,
      skipped: skipped,
    );

Future<void> _pump(
  WidgetTester tester,
  CheckupController checkup, {
  bool connected = true,
  Size size = const Size(1280, 900),
}) async {
  final ipc = DiagnoseThatIpcClient();
  ipc.debugSetStatusForTest(IpcStatus(
    state: connected
        ? IpcConnectionState.connected
        : IpcConnectionState.disconnected,
  ));
  final logger = AppLogger();
  final connection = ConnectionController(ipc: ipc, logger: logger);
  final lifecycle = ServiceLifecycleController(
    logger: logger,
    scm: _StoppedScm(),
  )..refresh();

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: ipc),
        ChangeNotifierProvider.value(value: connection),
        ChangeNotifierProvider.value(value: checkup),
        ChangeNotifierProvider.value(value: lifecycle),
        ChangeNotifierProvider.value(value: ShellNavigation()),
        ChangeNotifierProvider.value(value: HealthNavigation()),
      ],
      child: MaterialApp(
        theme: DiagnoseThatTheme.dark(),
        home: Scaffold(body: CheckupPage(title: 'Checkup')),
      ),
    ),
  );
  await tester.pump();
}

CheckupController _controller(AppLogger logger) => CheckupController(
      collector: CheckupCollector(ipc: DiagnoseThatIpcClient()),
      logger: logger,
    );

void main() {
  testWidgets('shows the verdict, the finding and its evidence', (tester) async {
    final checkup = _controller(AppLogger())
      ..debugSetReportForTest(_report());

    await _pump(tester, checkup);

    expect(find.text('Checkup'), findsOneWidget);
    expect(find.text('Something needs attention'), findsNothing);
    expect(find.text('Windows (C:) has 8.4% free'), findsWidgets);
    expect(find.textContaining('Below 10% free'), findsOneWidget);
    expect(find.textContaining('Free space in Settings'), findsOneWidget);
    expect(find.textContaining('42.0 GB'), findsOneWidget);
    expect(find.text('Open Health → Disk'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a clean report lists what was checked', (tester) async {
    final checkup = _controller(AppLogger())
      ..debugSetReportForTest(_report(findings: const []));

    await _pump(tester, checkup);

    expect(find.text('Every check passed'), findsOneWidget);
    expect(find.text('Disk health'), findsOneWidget);
    expect(find.text('Free space'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('skipped checks are shown, not hidden', (tester) async {
    final checkup = _controller(AppLogger())
      ..debugSetReportForTest(_report(
        skipped: const [
          CheckupSkipped(
            check: 'CPU temperature',
            reason: 'The firmware did not expose a CPU temperature sensor.',
          ),
        ],
      ));

    await _pump(tester, checkup);

    expect(find.text('WHAT COULD NOT BE CHECKED'), findsOneWidget);
    expect(find.textContaining('temperature sensor'), findsOneWidget);
  });

  testWidgets('the filters narrow the list to actionable findings',
      (tester) async {
    final checkup = _controller(AppLogger())
      ..debugSetReportForTest(_report(findings: [
        _finding(),
        _finding(
          ruleId: 'os.pending_reboot',
          severity: CheckupSeverity.notice,
          area: CheckupArea.operatingSystem,
          title: 'Windows is waiting for a restart',
          detail: 'An update finished but needs a reboot.',
          action: 'Restart when it suits you.',
          evidence: const [],
          target: CheckupTarget.diagnostics,
        ),
      ]));

    await _pump(tester, checkup);
    expect(find.text('Windows is waiting for a restart'), findsOneWidget);

    await tester.tap(find.textContaining('Attention ('));
    await tester.pumpAndSettle();

    expect(find.text('Windows is waiting for a restart'), findsNothing);
    expect(find.text('Windows (C:) has 8.4% free'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an empty filter says so instead of claiming a clean machine',
      (tester) async {
    final checkup = _controller(AppLogger())
      ..debugSetReportForTest(_report());

    await _pump(tester, checkup);
    // The one finding is a warning, so Notes must be empty.
    await tester.tap(find.textContaining('Notes ('));
    await tester.pumpAndSettle();

    expect(find.text('Nothing at this level'), findsOneWidget);
    expect(find.text('Every check passed'), findsNothing);
  });

  testWidgets('offline shows the recovery panel instead of a false pass',
      (tester) async {
    final checkup = _controller(AppLogger());

    await _pump(tester, checkup, connected: false);

    expect(find.byType(ServiceOfflineRecovery), findsOneWidget);
    expect(find.text('Every check passed'), findsNothing);
  });

  testWidgets('narrow window does not overflow', (tester) async {
    final checkup = _controller(AppLogger())
      ..debugSetReportForTest(_report());

    await _pump(tester, checkup, size: const Size(1100, 780));

    expect(tester.takeException(), isNull);
  });
}

