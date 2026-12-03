import 'package:flutter/foundation.dart';

import '../presentation/health/health_view_models.dart';
import '../presentation/settings/settings_category.dart';
import '../presentation/shell/app_shell.dart';
import 'alert_state_engine.dart';

/// Cross-cutting shell navigation used by tray menu and notification clicks.
class ShellNavigation extends ChangeNotifier {
  int? _pendingShellPage;
  HealthPanelKind? _pendingHealthPanel;
  bool _clearHealthPanel = false;
  SettingsCategoryId? _pendingSettingsCategory;

  int? get pendingShellPage => _pendingShellPage;
  HealthPanelKind? get pendingHealthPanel => _pendingHealthPanel;
  bool get clearHealthPanel => _clearHealthPanel;
  SettingsCategoryId? get pendingSettingsCategory => _pendingSettingsCategory;

  void open(DiagnoseThatNavTarget target) {
    switch (target) {
      case DiagnoseThatNavTarget.open:
      case DiagnoseThatNavTarget.dashboard:
      case DiagnoseThatNavTarget.systemHealth:
        _pendingShellPage = DiagnoseThatShellPages.health;
        _pendingHealthPanel = null;
        _clearHealthPanel = true;
        _pendingSettingsCategory = null;
      case DiagnoseThatNavTarget.checkup:
        _pendingShellPage = DiagnoseThatShellPages.checkup;
        _pendingHealthPanel = null;
        _clearHealthPanel = false;
        _pendingSettingsCategory = null;
      case DiagnoseThatNavTarget.processes:
        _pendingShellPage = DiagnoseThatShellPages.health;
        _pendingHealthPanel = HealthPanelKind.cpu;
        _clearHealthPanel = false;
        _pendingSettingsCategory = null;
      case DiagnoseThatNavTarget.hardware:
        _pendingShellPage = DiagnoseThatShellPages.health;
        _pendingHealthPanel = HealthPanelKind.hardware;
        _clearHealthPanel = false;
        _pendingSettingsCategory = null;
      case DiagnoseThatNavTarget.storage:
        _pendingShellPage = DiagnoseThatShellPages.health;
        _pendingHealthPanel = HealthPanelKind.disk;
        _clearHealthPanel = false;
        _pendingSettingsCategory = null;
      case DiagnoseThatNavTarget.network:
        _pendingShellPage = DiagnoseThatShellPages.health;
        _pendingHealthPanel = HealthPanelKind.network;
        _clearHealthPanel = false;
        _pendingSettingsCategory = null;
      case DiagnoseThatNavTarget.eventLogs:
        _pendingShellPage = DiagnoseThatShellPages.timeline;
        _pendingHealthPanel = null;
        _clearHealthPanel = false;
        _pendingSettingsCategory = null;
      case DiagnoseThatNavTarget.inventory:
        _pendingShellPage = DiagnoseThatShellPages.inventory;
        _pendingHealthPanel = null;
        _clearHealthPanel = false;
        _pendingSettingsCategory = null;
      case DiagnoseThatNavTarget.reports:
        _pendingShellPage = DiagnoseThatShellPages.reports;
        _pendingHealthPanel = null;
        _clearHealthPanel = false;
        _pendingSettingsCategory = null;
      case DiagnoseThatNavTarget.diagnostics:
        _pendingShellPage = DiagnoseThatShellPages.diagnostics;
        _pendingHealthPanel = null;
        _clearHealthPanel = false;
        _pendingSettingsCategory = null;
      case DiagnoseThatNavTarget.assistant:
        _pendingShellPage = DiagnoseThatShellPages.assistant;
        _pendingHealthPanel = null;
        _clearHealthPanel = false;
        _pendingSettingsCategory = null;
      case DiagnoseThatNavTarget.settings:
        _pendingShellPage = DiagnoseThatShellPages.settings;
        _pendingHealthPanel = null;
        _clearHealthPanel = false;
        _pendingSettingsCategory = null;
    }
    notifyListeners();
  }

  void openSettingsCategory(SettingsCategoryId category) {
    _pendingShellPage = DiagnoseThatShellPages.settings;
    _pendingHealthPanel = null;
    _clearHealthPanel = false;
    _pendingSettingsCategory = category;
    notifyListeners();
  }

  void openForAlert(AlertKind kind) {
    switch (kind) {
      case AlertKind.cpu:
        open(DiagnoseThatNavTarget.processes);
      case AlertKind.memory:
        _pendingShellPage = DiagnoseThatShellPages.health;
        _pendingHealthPanel = HealthPanelKind.memory;
        _clearHealthPanel = false;
        _pendingSettingsCategory = null;
        notifyListeners();
      case AlertKind.systemHealth:
        open(DiagnoseThatNavTarget.dashboard);
      case AlertKind.eventLog:
        open(DiagnoseThatNavTarget.eventLogs);
    }
  }

  void consume() {
    _pendingShellPage = null;
    _pendingHealthPanel = null;
    _clearHealthPanel = false;
  }

  /// Clears settings deep-link after [SettingsPage] applies it.
  void consumeSettingsCategory() {
    _pendingSettingsCategory = null;
  }
}

/// Target page (and optional Health panel) for tray / notification deep links.
enum DiagnoseThatNavTarget {
  open,
  dashboard,
  systemHealth,
  processes,
  hardware,
  storage,
  network,
  eventLogs,
  inventory,
  reports,
  diagnostics,
  assistant,
  checkup,
  settings,
}
