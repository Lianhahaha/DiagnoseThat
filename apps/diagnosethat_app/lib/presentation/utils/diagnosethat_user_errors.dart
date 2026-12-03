import '../../ipc/diagnosethat_ipc_client.dart';
import '../../platform/export_writer.dart';

/// Maps technical IPC / transport failures to calm, user-facing copy.
abstract final class DiagnoseThatUserErrors {
  static String fromObject(Object error) {
    if (error is ExportWriteException) return error.message;
    final raw = error.toString();
    return fromMessage(raw);
  }

  static String fromMessage(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('timeout')) {
      return 'The service took too long to respond. DiagnoseThat will keep trying.';
    }
    if (lower.contains('createfile') ||
        lower.contains('named pipe') ||
        (lower.contains('pipe') &&
            (lower.contains('2') ||
                lower.contains('fail') ||
                lower.contains('error') ||
                lower.contains('broken'))) ||
        lower.contains('offline') ||
        lower.contains('not connected') ||
        lower.contains('disconnected')) {
      return 'DiagnoseThatService is offline. Start it to resume observation.';
    }
    if (lower.contains('protocol') || lower.contains('version')) {
      return 'DiagnoseThat and DiagnoseThatService protocol versions do not match.';
    }
    if (lower.contains('unsupported') ||
        lower.contains('only the system') ||
        lower.contains('diagnostics event log channel set')) {
      return 'That channel is not available in this build.';
    }
    if (lower.contains('another diagnostics action') ||
        lower.contains('another service action')) {
      return 'Wait for the current action to finish.';
    }
    // Keep "you said No" apart from "Windows refused": the old single
    // message hid policy / security-software blocks behind a consent prompt.
    if (lower.contains('administrator approval was cancelled')) {
      return 'The administrator prompt was cancelled. DiagnoseThatService was not changed.';
    }
    if (lower.contains('windows blocked the administrator request')) {
      return 'Windows blocked the administrator request (error 5). A security '
          'policy or security software may be preventing DiagnoseThat from controlling '
          'DiagnoseThatService. You can use Services (services.msc) instead.';
    }
    if (lower.contains('not installed') ||
        lower.contains('not registered by this store') ||
        lower.contains('repair or reinstall diagnosethat diagnostics from the microsoft store') ||
        lower.contains('repair or reinstall diagnosethat from the microsoft store')) {
      if (lower.contains('store')) {
        return 'DiagnoseThatService is registered by the Store package. '
            'Repair or reinstall DiagnoseThat from the Microsoft Store.';
      }
      return 'DiagnoseThatService is not installed. Use Repair / Install service.';
    }
    if (lower.contains('diagnosethatservice.exe was not found') ||
        lower.contains('diagnosethatservice.exe is missing') ||
        lower.contains('could not locate the installed diagnosethatservice') ||
        lower.contains('could not locate diagnosethatservice in this store')) {
      if (lower.contains('store')) {
        return 'DiagnoseThatService is missing from this Store package. '
            'Repair or reinstall DiagnoseThat from the Microsoft Store.';
      }
      return 'DiagnoseThatService.exe is missing from the install folder. '
          'Reinstall DiagnoseThat, then try Repair / Install service.';
    }
    // Strip StateError / Exception wrappers when present.
    final cleaned = raw
        .replaceFirst(RegExp(r'^Bad state:\s*'), '')
        .replaceFirst(RegExp(r'^Exception:\s*'), '')
        .replaceFirst(RegExp(r'^StateError:\s*'), '')
        .trim();
    if (cleaned.length > 160) {
      return '${cleaned.substring(0, 157)}…';
    }
    return cleaned.isEmpty
        ? 'Something went wrong talking to DiagnoseThatService.'
        : cleaned;
  }

  static String connectionHint(IpcConnectionState state) {
    return switch (state) {
      IpcConnectionState.connected =>
        'Connected to DiagnoseThatService over the local named pipe.',
      IpcConnectionState.connecting =>
        'Looking for DiagnoseThatService on this PC…',
      IpcConnectionState.disconnected || IpcConnectionState.error =>
        'Offline — start DiagnoseThatService from this screen to observe Windows events.',
    };
  }
}
