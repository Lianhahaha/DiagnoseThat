/// Pure close / exit policy for DiagnoseThat.exe (UI process only).
///
/// Never stops, uninstalls, or reconfigures DiagnoseThatService.
enum DiagnoseThatUiCloseDecision {
  /// Hide the main window; keep DiagnoseThat.exe, IPC, tray, and alerts alive.
  hideToTray,

  /// Terminate DiagnoseThat.exe. DiagnoseThatService is unaffected.
  exitUi,
}

/// Window Close button / WM_CLOSE while Background Mode is considered.
DiagnoseThatUiCloseDecision resolveWindowCloseDecision({
  required bool backgroundModeEnabled,
}) {
  return backgroundModeEnabled
      ? DiagnoseThatUiCloseDecision.hideToTray
      : DiagnoseThatUiCloseDecision.exitUi;
}

/// Tray → Exit DiagnoseThat always terminates the UI process.
DiagnoseThatUiCloseDecision resolveTrayExitDecision() => DiagnoseThatUiCloseDecision.exitUi;
