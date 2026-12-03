import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:diagnosethat/platform/diagnosethat_service_launcher.dart';

/// The elevated launch runs ShellExecuteEx + WaitForSingleObject on a
/// background isolate (blocking them on the UI thread crashed diagnosethat.exe).
/// Failures must still arrive as [DiagnoseThatServiceLaunchException].
void main() {
  test(
    'elevated launch errors cross the isolate as DiagnoseThatServiceLaunchException',
    () async {
      const launcher = WindowsDiagnoseThatServiceLauncher();
      final missing =
          '${Directory.systemTemp.path}\\diagnosethat-missing-${DateTime.now().microsecondsSinceEpoch}.exe';

      // A missing file fails inside ShellExecuteEx before any UAC prompt.
      await expectLater(
        launcher.runElevatedAt(
          missing,
          '--status',
          timeout: const Duration(seconds: 5),
        ),
        throwsA(isA<DiagnoseThatServiceLaunchException>()),
      );
    },
    skip: Platform.isWindows ? false : 'Windows-only',
  );
}
