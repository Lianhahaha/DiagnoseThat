import 'dart:async';

import 'package:flutter/foundation.dart';

import '../logging/app_logger.dart';
import '../platform/diagnosethat_deployment.dart';
import '../platform/diagnosethat_service_launcher.dart';
import '../platform/diagnosethat_service_scm.dart';

/// Shared DiagnoseThatService SCM lifecycle for Diagnostics + first-run recovery.
///
/// IPC connectivity stays in [DiagnoseThatIpcClient]. This controller only manages
/// Windows service install/start/stop/restart and exposes human-readable copy.
///
/// Classic (GitHub/Inno): Repair / Install uses elevated `--install-start`.
/// Store (MSIX packaged): Windows owns registration via `desktop6:Service`;
/// Repair / Install and `--install-start` are never used.
class ServiceLifecycleController extends ChangeNotifier {
  ServiceLifecycleController({
    required this.logger,
    this._scm = const WindowsDiagnoseThatServiceScm(),
    this._launcher = const WindowsDiagnoseThatServiceLauncher(),
    this._deployment = const WindowsDiagnoseThatDeployment(),
  });

  final AppLogger logger;
  final DiagnoseThatServiceScm _scm;
  final DiagnoseThatServiceLauncher _launcher;
  final DiagnoseThatDeployment _deployment;

  DiagnoseThatServiceScmSnapshot _snapshot = const DiagnoseThatServiceScmSnapshot(
    state: DiagnoseThatServiceScmState.unknown,
  );
  bool actionBusy = false;
  String? lastError;
  String? lastSuccess;
  Timer? _pollTimer;
  bool _started = false;

  /// True when running under MSIX / Store package identity.
  bool get isPackagedMsix => _deployment.isPackagedMsix;

  DiagnoseThatServiceScmState get state => _snapshot.state;
  DiagnoseThatServiceScmSnapshot get snapshot => _snapshot;

  bool get canStart =>
      !actionBusy &&
      (state == DiagnoseThatServiceScmState.stopped ||
          state == DiagnoseThatServiceScmState.unknown);

  bool get canStop => !actionBusy && state == DiagnoseThatServiceScmState.running;

  bool get canRestart => !actionBusy && state == DiagnoseThatServiceScmState.running;

  /// Classic SCM only — Store packages never CreateService / --install-start.
  bool get canRepair =>
      !isPackagedMsix &&
      !actionBusy &&
      state == DiagnoseThatServiceScmState.notInstalled;

  bool get isTransitioning =>
      state == DiagnoseThatServiceScmState.startPending ||
      state == DiagnoseThatServiceScmState.stopPending;

  String get statusLabel => _snapshot.label;

  /// Level-1 explanation for offline / recovery surfaces.
  String get recoveryTitle => switch (state) {
        DiagnoseThatServiceScmState.notInstalled => isPackagedMsix
            ? 'DiagnoseThatService is not registered'
            : 'DiagnoseThatService is not installed',
        DiagnoseThatServiceScmState.stopped => 'DiagnoseThatService is stopped',
        DiagnoseThatServiceScmState.startPending => 'DiagnoseThatService is starting…',
        DiagnoseThatServiceScmState.stopPending => 'DiagnoseThatService is stopping…',
        DiagnoseThatServiceScmState.running => 'DiagnoseThatService is running',
        DiagnoseThatServiceScmState.unknown => 'DiagnoseThatService is not available',
      };

  String get recoveryMessage => switch (state) {
        DiagnoseThatServiceScmState.notInstalled => isPackagedMsix
            ? 'The Microsoft Store package registers DiagnoseThatService automatically. '
                'If it is missing, repair or reinstall DiagnoseThat from the Store. '
                'Classic Repair / Install is not used for Store builds.'
            : 'DiagnoseThat needs its Windows service to observe Event Log activity on this PC. '
                'The service is not registered yet — repair the install to continue.',
        DiagnoseThatServiceScmState.stopped =>
          'DiagnoseThat is ready, but DiagnoseThatService is not running. Timeline, System Health, '
              'and Diagnostics need the service to connect over a local named pipe.',
        DiagnoseThatServiceScmState.startPending =>
          'Windows is starting DiagnoseThatService. DiagnoseThat will connect automatically when it is ready.',
        DiagnoseThatServiceScmState.stopPending =>
          'Windows is stopping DiagnoseThatService. Timeline and Health will go offline until it runs again.',
        DiagnoseThatServiceScmState.running =>
          'DiagnoseThatService is running. If the app still shows Offline, wait a moment for the local connection.',
        DiagnoseThatServiceScmState.unknown => isPackagedMsix
            ? 'DiagnoseThat could not determine the packaged service state. Try Start, '
                'or repair the app from the Microsoft Store.'
            : 'DiagnoseThat could not determine the Windows service state. You can try starting '
                'DiagnoseThatService, or open Diagnostics for more detail.',
      };

  String? get primaryActionLabel => switch (state) {
        DiagnoseThatServiceScmState.notInstalled =>
          isPackagedMsix ? null : 'Repair / Install service',
        DiagnoseThatServiceScmState.stopped || DiagnoseThatServiceScmState.unknown =>
          'Start DiagnoseThatService',
        _ => null,
      };

  void startPolling({Duration interval = const Duration(seconds: 2)}) {
    if (_started) return;
    _started = true;
    refresh();
    _pollTimer = Timer.periodic(interval, (_) => refresh());
  }

  void stopPolling() {
    _started = false;
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  void refresh() {
    try {
      _snapshot = _scm.query();
      notifyListeners();
    } catch (e) {
      logger.warn('ServiceLifecycle', 'SCM query failed: $e');
      _snapshot = const DiagnoseThatServiceScmSnapshot(
        state: DiagnoseThatServiceScmState.unknown,
      );
      notifyListeners();
    }
  }

  Future<void> startService() => _runAction(
        label: 'start',
        action: () async {
          if (isPackagedMsix) {
            // Package owns CreateService; only start the declared service.
            if (state == DiagnoseThatServiceScmState.notInstalled) {
              throw const DiagnoseThatServiceLaunchException(
                'DiagnoseThatService is not registered by this Store package. '
                'Repair or reinstall DiagnoseThat from the Microsoft Store.',
              );
            }
            return _elevated('--start');
          }
          if (state == DiagnoseThatServiceScmState.notInstalled) {
            return _elevated('--install-start');
          }
          final code = await _elevated('--start');
          if (code == 2) {
            // Not installed — fall through to repair (classic only).
            return _elevated('--install-start');
          }
          return code;
        },
        successMessage: 'DiagnoseThatService started. Connecting…',
      );

  Future<void> stopService() => _runAction(
        label: 'stop',
        action: () => _elevated('--stop'),
        successMessage:
            'DiagnoseThatService stopped. Timeline and Health are offline until it starts again.',
      );

  Future<void> restartService() => _runAction(
        label: 'restart',
        action: () => _elevated('--restart'),
        successMessage: 'DiagnoseThatService restarted. Reconnecting…',
      );

  Future<void> repairInstall() {
    if (isPackagedMsix) {
      return Future.error(
        const DiagnoseThatServiceLaunchException(
          'Repair / Install is not available for the Microsoft Store edition. '
          'DiagnoseThatService is registered by the package. Repair the app from the Store if needed.',
        ),
      );
    }
    return _runAction(
      label: 'install-start',
      action: () => _elevated('--install-start'),
      successMessage: 'DiagnoseThatService installed and started. Connecting…',
    );
  }

  /// Runs the recovery primary action for the current SCM state.
  Future<void> runPrimaryRecoveryAction() async {
    if (state == DiagnoseThatServiceScmState.notInstalled) {
      if (isPackagedMsix) {
        throw const DiagnoseThatServiceLaunchException(
          'DiagnoseThatService is not registered by this Store package. '
          'Repair or reinstall DiagnoseThat from the Microsoft Store.',
        );
      }
      await repairInstall();
      return;
    }
    if (state == DiagnoseThatServiceScmState.stopped ||
        state == DiagnoseThatServiceScmState.unknown) {
      await startService();
    }
  }

  Future<int> _elevated(String args) => _launcher.runElevated(args);

  Future<void> _runAction({
    required String label,
    required Future<int> Function() action,
    required String successMessage,
  }) async {
    if (actionBusy) {
      throw StateError('Another service action is already running.');
    }
    actionBusy = true;
    lastError = null;
    lastSuccess = null;
    notifyListeners();
    logger.info('ServiceLifecycle', 'Begin $label');
    try {
      final code = await action();
      refresh();
      if (code != 0) {
        lastError = _messageForExitCode(code, label);
        logger.warn('ServiceLifecycle', '$label failed exit=$code');
        throw StateError(lastError!);
      }
      lastSuccess = successMessage;
      logger.info('ServiceLifecycle', '$label succeeded');
      // Poll briefly so pending → running transitions refresh the UI.
      for (var i = 0; i < 8; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        refresh();
        if (state == DiagnoseThatServiceScmState.running ||
            state == DiagnoseThatServiceScmState.stopped ||
            state == DiagnoseThatServiceScmState.notInstalled) {
          break;
        }
      }
    } on DiagnoseThatServiceLaunchException catch (e) {
      lastError = e.message;
      logger.warn('ServiceLifecycle', '$label launch error: ${e.message}');
      rethrow;
    } catch (e) {
      lastError ??= e.toString();
      rethrow;
    } finally {
      actionBusy = false;
      refresh();
      notifyListeners();
    }
  }

  String _messageForExitCode(int code, String label) {
    if (code == 2) {
      if (isPackagedMsix) {
        return 'DiagnoseThatService is not registered. Repair DiagnoseThat from the Microsoft Store.';
      }
      return 'DiagnoseThatService is not installed. Use Repair / Install service.';
    }
    return 'Could not $label DiagnoseThatService (exit code $code). '
        'Approve UAC if prompted, or reinstall DiagnoseThat.';
  }

  @override
  void dispose() {
    stopPolling();
    super.dispose();
  }
}
