import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:diagnosethat_protocol/diagnosethat_constants.dart';
import 'package:win32/win32.dart';

/// SCM lifecycle states for DiagnoseThatService (not IPC connectivity).
enum DiagnoseThatServiceScmState {
  notInstalled,
  stopped,
  startPending,
  stopPending,
  running,
  unknown,
}

class DiagnoseThatServiceScmSnapshot {
  const DiagnoseThatServiceScmSnapshot({
    required this.state,
    this.win32Error,
  });

  final DiagnoseThatServiceScmState state;
  final int? win32Error;

  String get label => switch (state) {
        DiagnoseThatServiceScmState.notInstalled => 'Not installed',
        DiagnoseThatServiceScmState.stopped => 'Stopped',
        DiagnoseThatServiceScmState.startPending => 'Starting…',
        DiagnoseThatServiceScmState.stopPending => 'Stopping…',
        DiagnoseThatServiceScmState.running => 'Running',
        DiagnoseThatServiceScmState.unknown => 'Unknown',
      };
}

/// Read-only query of the Windows Service Control Manager.
abstract class DiagnoseThatServiceScm {
  DiagnoseThatServiceScmSnapshot query();
}

/// Production SCM query (no elevation required for QUERY_STATUS).
class WindowsDiagnoseThatServiceScm implements DiagnoseThatServiceScm {
  const WindowsDiagnoseThatServiceScm();

  @override
  DiagnoseThatServiceScmSnapshot query() {
    if (!Platform.isWindows) {
      return const DiagnoseThatServiceScmSnapshot(state: DiagnoseThatServiceScmState.unknown);
    }

    final scm = OpenSCManager(nullptr, nullptr, SC_MANAGER_CONNECT);
    if (scm == NULL) {
      return DiagnoseThatServiceScmSnapshot(
        state: DiagnoseThatServiceScmState.unknown,
        win32Error: GetLastError(),
      );
    }

    try {
      final name = kServiceName.toNativeUtf16();
      try {
        final svc = OpenService(scm, name, SERVICE_QUERY_STATUS);
        if (svc == NULL) {
          final err = GetLastError();
          if (err == ERROR_SERVICE_DOES_NOT_EXIST) {
            return const DiagnoseThatServiceScmSnapshot(
              state: DiagnoseThatServiceScmState.notInstalled,
            );
          }
          return DiagnoseThatServiceScmSnapshot(
            state: DiagnoseThatServiceScmState.unknown,
            win32Error: err,
          );
        }

        try {
          final status = calloc<SERVICE_STATUS_PROCESS>();
          final bytesNeeded = calloc<DWORD>();
          try {
            final ok = QueryServiceStatusEx(
              svc,
              SC_STATUS_PROCESS_INFO,
              status.cast(),
              sizeOf<SERVICE_STATUS_PROCESS>(),
              bytesNeeded,
            );
            if (ok == FALSE) {
              return DiagnoseThatServiceScmSnapshot(
                state: DiagnoseThatServiceScmState.unknown,
                win32Error: GetLastError(),
              );
            }
            return DiagnoseThatServiceScmSnapshot(
              state: _mapState(status.ref.dwCurrentState),
            );
          } finally {
            calloc.free(status);
            calloc.free(bytesNeeded);
          }
        } finally {
          CloseServiceHandle(svc);
        }
      } finally {
        free(name);
      }
    } finally {
      CloseServiceHandle(scm);
    }
  }

  static DiagnoseThatServiceScmState _mapState(int dwCurrentState) {
    return switch (dwCurrentState) {
      SERVICE_STOPPED => DiagnoseThatServiceScmState.stopped,
      SERVICE_START_PENDING => DiagnoseThatServiceScmState.startPending,
      SERVICE_STOP_PENDING => DiagnoseThatServiceScmState.stopPending,
      SERVICE_RUNNING => DiagnoseThatServiceScmState.running,
      _ => DiagnoseThatServiceScmState.unknown,
    };
  }
}
