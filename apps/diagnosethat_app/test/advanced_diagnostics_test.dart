import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:diagnosethat/app/theme/diagnosethat_theme.dart';
import 'package:diagnosethat/application/client_frame_metrics.dart';
import 'package:diagnosethat/application/connection_controller.dart';
import 'package:diagnosethat/application/diagnostics_controller.dart';
import 'package:diagnosethat/application/health_navigation.dart';
import 'package:diagnosethat/application/service_lifecycle_controller.dart';
import 'package:diagnosethat/application/settings_controller.dart';
import 'package:diagnosethat/application/timeline_session_controller.dart';
import 'package:diagnosethat/ipc/diagnosethat_ipc_client.dart';
import 'package:diagnosethat/logging/app_logger.dart';
import 'package:diagnosethat/platform/diagnosethat_service_scm.dart';
import 'package:diagnosethat/presentation/diagnostics/diagnostics_page.dart';
import 'package:diagnosethat_protocol/diagnosethat_wire.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RunningScm implements DiagnoseThatServiceScm {
  @override
  DiagnoseThatServiceScmSnapshot query() =>
      const DiagnoseThatServiceScmSnapshot(state: DiagnoseThatServiceScmState.running);
}

Future<(Widget, SettingsController, DiagnosticsController, DiagnoseThatIpcClient)>
    _harness({required bool advanced}) async {
  SharedPreferences.setMockInitialValues({
    'diagnostics.show_advanced': advanced,
    'onboarding.welcome_completed': true,
  });
  final ipc = DiagnoseThatIpcClient();
  ipc.debugSetStatusForTest(
    const IpcStatus(state: IpcConnectionState.connected, message: 'test'),
  );
  final logger = AppLogger();
  final connection = ConnectionController(ipc: ipc, logger: logger);
  final settings = SettingsController(logger: logger);
  await settings.load();
  final timeline = TimelineSessionController(
    ipc: ipc,
    settings: settings,
    logger: logger,
  );
  final frameMetrics = ClientFrameMetrics();
  final diagnostics = DiagnosticsController(
    ipc: ipc,
    timeline: timeline,
    settings: settings,
    logger: logger,
    frameMetrics: frameMetrics,
  );
  diagnostics.debugSetSnapshotForTest(
    DiagnosticsSnapshot(
      serviceVersion: '1.0.0',
      protocolVersion: 1,
      serviceStartUnixMs: DateTime.now().millisecondsSinceEpoch,
      serviceUptimeMs: 60000,
      runMode: 'Windows Service',
      ipcListening: true,
      liveSubscribed: true,
      liveChannel: 'System',
      liveEventsPushed: 10,
      liveEventsDropped: 0,
      liveSubscriberReconnects: 0,
      liveQueueDepth: 0,
      liveQueueCapacity: 1000,
      servicePid: 1,
      workingSetBytes: 20 * 1024 * 1024,
      threadCount: 8,
      handleCount: 100,
      healthMonitoringActive: true,
      healthSampleRateHz: 1,
      scmState: 'Running',
      scmStartupType: 'Automatic',
    ),
  );
  final lifecycle = ServiceLifecycleController(
    logger: logger,
    scm: _RunningScm(),
  );
  lifecycle.refresh();
  final tree = MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: ipc),
      ChangeNotifierProvider.value(value: connection),
      ChangeNotifierProvider.value(value: settings),
      ChangeNotifierProvider.value(value: timeline),
      ChangeNotifierProvider.value(value: diagnostics),
      ChangeNotifierProvider.value(value: frameMetrics),
      ChangeNotifierProvider.value(value: lifecycle),
      ChangeNotifierProvider(create: (_) => HealthNavigation()),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: DiagnoseThatTheme.dark(),
      darkTheme: DiagnoseThatTheme.dark(),
      themeMode: ThemeMode.dark,
      builder: (context, child) {
        final diagnosethat = Theme.of(context).extension<DiagnoseThatThemeData>();
        if (diagnosethat != null) {
          DiagnoseThatThemeScope.current = diagnosethat;
        }
        return child ?? const SizedBox.shrink();
      },
      home: Scaffold(
        backgroundColor: DiagnoseThatTokens.canvas,
        body: const DiagnosticsPage(title: 'Diagnostics'),
      ),
    ),
  );
  return (tree, settings, diagnostics, ipc);
}

Future<void> _openSection(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).first);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('advanced off: budgets visible, identity and tools hidden',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final (tree, settings, _, _) = await _harness(advanced: false);
    expect(settings.showAdvancedDiagnostics, isFalse);

    await tester.pumpWidget(tree);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);

    await _openSection(tester, 'Health Checks');
    expect(find.text('Performance budgets'), findsOneWidget);

    await _openSection(tester, 'Live Monitoring');
    expect(find.text('Events dropped (service)'), findsOneWidget);

    await _openSection(tester, 'Service');
    expect(find.text('Binary SHA-256'), findsNothing);

    await _openSection(tester, 'Advanced');
    expect(find.textContaining('Inject'), findsNothing);
    expect(
      find.textContaining('Show advanced diagnostics'),
      findsOneWidget,
    );
  });

  testWidgets('advanced on: identity and developer tools visible',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final (tree, settings, diag, ipc) = await _harness(advanced: true);
    expect(settings.showAdvancedDiagnostics, isTrue);
    expect(ipc.status.state, IpcConnectionState.connected);
    expect(diag.snapshot, isNotNull);

    await tester.pumpWidget(tree);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(find.text('Live Monitoring'), findsWidgets);

    await _openSection(tester, 'Health Checks');
    expect(find.text('Performance budgets'), findsOneWidget);

    await _openSection(tester, 'Service');
    expect(find.text('Binary SHA-256'), findsOneWidget);

    await _openSection(tester, 'Advanced');
    expect(find.text('Inject Test Event'), findsOneWidget);
  });
}
