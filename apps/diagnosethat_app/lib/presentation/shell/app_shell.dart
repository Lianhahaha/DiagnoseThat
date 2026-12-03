import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../app/dev_flags.dart';
import '../../app/theme/diagnosethat_theme.dart';
import '../../app/theme/diagnosethat_window_chrome.dart';
import '../../application/checkup_controller.dart';
import '../../application/diagnostics_controller.dart';
import '../../application/health_navigation.dart';
import '../../application/service_lifecycle_controller.dart';
import '../../application/settings_controller.dart';
import '../../application/shell_navigation.dart';
import '../../application/timeline_session_controller.dart';
import '../../application/update_check_controller.dart';
import '../../ipc/diagnosethat_ipc_client.dart';
import '../../logging/app_log_file.dart';
import '../../platform/crash_folders.dart';
import '../../platform/folder_opener.dart';
import '../../platform/diagnosethat_service_scm.dart';
import '../../platform/windows_tools.dart';
import '../assistant/assistant_host.dart';
import '../assistant/assistant_page.dart';
import '../checkup/checkup_page.dart';
import '../components/diagnosethat_content_frame.dart';
import '../components/connection_indicator.dart';
import '../components/diagnosethat_nav_rail.dart';
import '../components/diagnosethat_title_bar.dart';
import '../diagnostics/diagnostics_page.dart';
import '../health/health_view_models.dart';
import '../health/system_health_page.dart';
import '../inventory/inventory_page.dart';
import '../reports/reports_page.dart';
import '../settings/settings_category.dart';
import '../settings/settings_page.dart';
import '../timeline/timeline_page.dart';
import '../utils/diagnosethat_snack.dart';
import '../utils/diagnosethat_user_errors.dart';
import 'command_palette.dart';
import 'shortcuts_dialog.dart';

/// Sidebar / shell page indices.
abstract final class DiagnoseThatShellPages {
  static const timeline = 0;
  static const health = 1;
  static const inventory = 2;
  static const reports = 3;
  static const diagnostics = 4;
  static const settings = 5;
  static const assistant = 6;
  static const checkup = 7;
  static const count = 8;
}

/// Palette icons for the built-in Windows diagnostic tools.
const Map<WindowsTool, IconData> kWindowsToolIcons = {
  WindowsTool.eventViewer: LucideIcons.list,
  WindowsTool.reliabilityMonitor: LucideIcons.history,
  WindowsTool.resourceMonitor: LucideIcons.gauge,
  WindowsTool.performanceMonitor: LucideIcons.activity,
  WindowsTool.deviceManager: LucideIcons.usb,
  WindowsTool.systemInformation: LucideIcons.info,
  WindowsTool.diskManagement: LucideIcons.hardDrive,
  WindowsTool.services: LucideIcons.server,
  WindowsTool.directXDiagnostics: LucideIcons.monitor,
};

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = kStartPage >= 0 && kStartPage < DiagnoseThatShellPages.count
      ? kStartPage
      : DiagnoseThatShellPages.timeline;
  bool _paletteOpen = false;
  ShellNavigation? _shellNav;

  /// Stable page instances — IndexedStack keeps state alive so Timeline ↔
  /// Inventory never tears down Inventory (root cause of the open flash).
  late final List<Widget> _pages = [
    for (var i = 0; i < DiagnoseThatShellPages.count; i++)
      KeyedSubtree(
        key: ValueKey('shell-page-$i'),
        child: _pageFor(i, _titles[i]),
      ),
  ];

  static const _primaryNav = [
    DiagnoseThatNavItem(
      label: 'Timeline',
      icon: LucideIcons.listTree,
      pageIndex: DiagnoseThatShellPages.timeline,
      tooltip: 'Timeline (Ctrl+1)',
    ),
    DiagnoseThatNavItem(
      label: 'Checkup',
      icon: LucideIcons.stethoscope,
      pageIndex: DiagnoseThatShellPages.checkup,
      tooltip: 'System Checkup (Ctrl+8)',
    ),
    DiagnoseThatNavItem(
      label: 'Health',
      icon: LucideIcons.heartPulse,
      pageIndex: DiagnoseThatShellPages.health,
      tooltip: 'System Health (Ctrl+2)',
    ),
    DiagnoseThatNavItem(
      label: 'Inventory',
      icon: LucideIcons.packageSearch,
      pageIndex: DiagnoseThatShellPages.inventory,
      tooltip: 'Inventory (Ctrl+3)',
    ),
    DiagnoseThatNavItem(
      label: 'Reports',
      icon: LucideIcons.fileText,
      pageIndex: DiagnoseThatShellPages.reports,
      tooltip: 'Reports (Ctrl+4)',
    ),
    DiagnoseThatNavItem(
      label: 'Diagnostics',
      icon: LucideIcons.stethoscope,
      pageIndex: DiagnoseThatShellPages.diagnostics,
      tooltip: 'Diagnostics (Ctrl+5)',
    ),
  ];

  static const _secondaryNav = [
    DiagnoseThatNavItem(
      label: 'Assistant',
      icon: LucideIcons.sparkles,
      pageIndex: DiagnoseThatShellPages.assistant,
      tooltip: 'Assistant (Ctrl+7)',
    ),
    DiagnoseThatNavItem(
      label: 'Settings',
      icon: LucideIcons.settings,
      pageIndex: DiagnoseThatShellPages.settings,
      tooltip: 'Settings (Ctrl+6)',
    ),
  ];

  static const _titles = [
    'Timeline',
    'System Health',
    'Inventory',
    'Reports',
    'Diagnostics',
    'Settings',
    'Assistant',
    'Checkup',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _syncPageVisibility(_index);
      _shellNav = context.read<ShellNavigation>();
      _shellNav!.addListener(_onShellNavigation);
      _onShellNavigation();
    });
  }

  @override
  void dispose() {
    _shellNav?.removeListener(_onShellNavigation);
    super.dispose();
  }

  void _onShellNavigation() {
    final nav = _shellNav;
    if (nav == null || !mounted) return;
    final page = nav.pendingShellPage;
    final panel = nav.pendingHealthPanel;
    final clearPanel = nav.clearHealthPanel;
    if (page == null && panel == null && !clearPanel) return;

    if (page != null) {
      _selectPage(page);
    }
    final healthNav = context.read<HealthNavigation>();
    if (clearPanel) {
      healthNav.clearPanel();
    } else if (panel != null) {
      healthNav.openPanel(panel);
    }
    nav.consume();
  }

  void _selectPage(int index) {
    if (index < 0 || index >= DiagnoseThatShellPages.count) return;
    if (_index == index) return;
    setState(() => _index = index);
    _syncPageVisibility(index);
  }

  /// IndexedStack keeps pages mounted — visibility side-effects must be driven
  /// by the shell, not by State.deactivate (which no longer fires on nav).
  void _syncPageVisibility(int index) {
    final timeline = context.read<TimelineSessionController>();
    final diag = context.read<DiagnosticsController>();
    unawaited(timeline.setPageVisible(index == DiagnoseThatShellPages.timeline));
    if (index == DiagnoseThatShellPages.diagnostics) {
      diag.frameMetrics.noteRebuild();
      diag.startPolling();
    } else {
      diag.stopPolling();
    }
    if (index == DiagnoseThatShellPages.checkup) {
      // First visit (or a deep link) is the signal to scan, not app startup.
      context.read<CheckupController>().ensureScanned();
    }
    if (index == DiagnoseThatShellPages.inventory) {
      // Inventory may have mounted before IPC was ready — nudge a load.
      InventoryPage.visibilityTick.value++;
    }
  }

  Future<void> _openCommandPalette({String initialQuery = ''}) async {
    if (_paletteOpen || !mounted) return;
    _paletteOpen = true;
    try {
      await showCommandPalette(
        context,
        initialQuery: initialQuery,
        commands: _buildCommands(),
      );
    } finally {
      _paletteOpen = false;
    }
  }

  List<DiagnoseThatCommand> _buildCommands() {
    final settings = context.read<SettingsController>();
    final healthNav = context.read<HealthNavigation>();
    final service = context.read<ServiceLifecycleController>();
    final diag = context.read<DiagnosticsController>();

    void go(int page) => _selectPage(page);

    void openHealthPanel(HealthPanelKind kind) {
      _selectPage(DiagnoseThatShellPages.health);
      healthNav.openPanel(kind);
    }

    Future<void> exportSettings() async {
      try {
        final saved = await settings.exportSettingsJson();
        if (!mounted) return;
        DiagnoseThatSnack.success(context, saved.summary);
      } catch (e) {
        if (!mounted) return;
        DiagnoseThatSnack.error(context, 'Failed: $e');
      }
    }

    Future<void> runService(Future<void> Function() action) async {
      try {
        await action();
        if (!mounted) return;
        DiagnoseThatSnack.success(
          context,
          service.lastSuccess ?? 'DiagnoseThatService updated',
        );
      } catch (e) {
        if (!mounted) return;
        DiagnoseThatSnack.error(context, DiagnoseThatUserErrors.fromObject(e));
      }
    }

    Future<void> checkForUpdates() async {
      final updates = context.read<UpdateCheckController>();
      try {
        await updates.check();
        if (!mounted) return;
        if (updates.status == UpdateCheckStatus.available) {
          final latest = updates.latest;
          DiagnoseThatSnack.success(
            context,
            latest == null
                ? 'A newer version is available'
                : 'Update ${latest.version} is available',
          );
        } else if (updates.status == UpdateCheckStatus.upToDate) {
          DiagnoseThatSnack.success(context, 'DiagnoseThat is up to date');
        } else if (updates.status == UpdateCheckStatus.failed) {
          DiagnoseThatSnack.error(context, updates.error ?? 'Update check failed');
        }
      } catch (e) {
        if (!mounted) return;
        DiagnoseThatSnack.error(context, 'Failed: $e');
      }
    }

    Future<void> exportDiagnostics() async {
      try {
        final saved = await diag.exportReport();
        if (!mounted) return;
        DiagnoseThatSnack.success(context, saved.summary);
      } catch (e) {
        if (!mounted) return;
        DiagnoseThatSnack.error(context, 'Failed: $e');
      }
    }

    Future<void> exportLogs() async {
      try {
        final saved = await diag.exportLogsOnly();
        if (!mounted) return;
        DiagnoseThatSnack.success(context, saved.summary);
      } catch (e) {
        if (!mounted) return;
        DiagnoseThatSnack.error(context, 'Failed: $e');
      }
    }

    Future<void> openLogsFolder() async {
      try {
        final dir = AppLogFile.defaultDirectory;
        if (dir == null) {
          if (!mounted) return;
          DiagnoseThatSnack.error(context, 'Log folder is unavailable');
          return;
        }
        await openDirectory(dir);
      } catch (e) {
        if (!mounted) return;
        DiagnoseThatSnack.error(context, 'Failed: $e');
      }
    }

    Future<void> launchWindowsTool(WindowsTool tool) async {
      try {
        await tool.launch();
      } catch (e) {
        if (!mounted) return;
        DiagnoseThatSnack.error(context, 'Could not open ${tool.label}: $e');
      }
    }

    Future<void> openCrashFolder(String label, Directory? dir) async {
      if (dir == null) {
        if (!mounted) return;
        DiagnoseThatSnack.error(context, '$label is unavailable');
        return;
      }
      try {
        await openCrashEvidence(dir);
      } catch (e) {
        if (!mounted) return;
        DiagnoseThatSnack.error(context, '$label is not available: $e');
      }
    }

    Future<void> openExportsFolder() async {
      try {
        final custom = settings.exportDirectory;
        final Directory dir;
        if (custom.isNotEmpty) {
          dir = Directory(custom);
        } else {
          final root = await getDownloadsDirectory();
          if (root == null) {
            if (!mounted) return;
            DiagnoseThatSnack.error(context, 'Downloads folder is unavailable');
            return;
          }
          dir = Directory(
            [root.path, 'DiagnoseThat'].join(Platform.pathSeparator),
          );
        }
        await openDirectory(dir);
      } catch (e) {
        if (!mounted) return;
        DiagnoseThatSnack.error(context, 'Failed: $e');
      }
    }

    final serviceStateLabel = switch (service.state) {
      DiagnoseThatServiceScmState.running => 'Running',
      DiagnoseThatServiceScmState.stopped => 'Stopped',
      DiagnoseThatServiceScmState.startPending => 'Starting…',
      DiagnoseThatServiceScmState.stopPending => 'Stopping…',
      DiagnoseThatServiceScmState.notInstalled => 'Not installed',
      DiagnoseThatServiceScmState.unknown => 'Status unknown',
    };

    return [
      DiagnoseThatCommand(
        id: 'nav.timeline',
        title: 'Go to Timeline',
        subtitle: 'Ctrl+1',
        icon: LucideIcons.listTree,
        keywords: const ['navigate', 'page'],
        onInvoke: () => go(DiagnoseThatShellPages.timeline),
      ),
      DiagnoseThatCommand(
        id: 'nav.checkup',
        title: 'Go to Checkup',
        subtitle: 'Ctrl+8',
        icon: LucideIcons.stethoscope,
        keywords: const ['navigate', 'page', 'diagnose', 'scan', 'health'],
        onInvoke: () => go(DiagnoseThatShellPages.checkup),
      ),
      DiagnoseThatCommand(
        id: 'checkup.run',
        title: 'Run system checkup',
        subtitle: 'Disks, drivers, services, crashes and Windows state',
        icon: LucideIcons.play,
        keywords: const ['diagnose', 'scan', 'health', 'check', 'why slow'],
        onInvoke: () {
          go(DiagnoseThatShellPages.checkup);
          unawaited(context.read<CheckupController>().run());
        },
      ),
      DiagnoseThatCommand(
        id: 'nav.health',
        title: 'Go to System Health',
        subtitle: 'Ctrl+2',
        icon: LucideIcons.heartPulse,
        keywords: const ['navigate', 'page', 'health'],
        onInvoke: () => go(DiagnoseThatShellPages.health),
      ),
      DiagnoseThatCommand(
        id: 'nav.inventory',
        title: 'Go to Inventory',
        subtitle: 'Ctrl+3',
        icon: LucideIcons.packageSearch,
        keywords: const ['navigate', 'page', 'services', 'drivers', 'software'],
        onInvoke: () => go(DiagnoseThatShellPages.inventory),
      ),
      DiagnoseThatCommand(
        id: 'nav.reports',
        title: 'Go to Reports',
        subtitle: 'Ctrl+4',
        icon: LucideIcons.fileText,
        keywords: const ['navigate', 'page', 'export'],
        onInvoke: () => go(DiagnoseThatShellPages.reports),
      ),
      DiagnoseThatCommand(
        id: 'nav.diagnostics',
        title: 'Go to Diagnostics',
        subtitle: 'Ctrl+5',
        icon: LucideIcons.activity,
        keywords: const ['navigate', 'page'],
        onInvoke: () => go(DiagnoseThatShellPages.diagnostics),
      ),
      DiagnoseThatCommand(
        id: 'nav.settings',
        title: 'Go to Settings',
        subtitle: 'Ctrl+6',
        icon: LucideIcons.settings,
        keywords: const ['navigate', 'page', 'preferences'],
        onInvoke: () => go(DiagnoseThatShellPages.settings),
      ),
      for (final category in SettingsCategoryId.values)
        DiagnoseThatCommand(
          id: 'settings.${category.name}',
          title: 'Settings · ${category.label}',
          subtitle: 'Open the ${category.label} section',
          icon: category.icon,
          keywords: [
            'settings',
            'preferences',
            category.label.toLowerCase(),
            category.name,
          ],
          onInvoke: () {
            context.read<ShellNavigation>().openSettingsCategory(category);
          },
        ),
      DiagnoseThatCommand(
        id: 'nav.assistant',
        title: 'Go to Assistant',
        subtitle: 'Local AI diagnostics chat · Ctrl+7',
        icon: LucideIcons.bot,
        keywords: const ['assistant', 'ai', 'chat', 'ollama', 'lm studio'],
        onInvoke: () => go(DiagnoseThatShellPages.assistant),
      ),
      DiagnoseThatCommand(
        id: 'theme.cycle',
        title: 'Toggle theme',
        subtitle: 'Cycle light / dark / system',
        icon: LucideIcons.sun,
        keywords: const ['appearance', 'dark', 'light', 'system'],
        onInvoke: () {
          settings.cycleThemeMode();
        },
      ),
      DiagnoseThatCommand(
        id: 'health.cpu',
        title: 'Open CPU panel',
        icon: LucideIcons.cpu,
        keywords: const ['health', 'panel'],
        onInvoke: () => openHealthPanel(HealthPanelKind.cpu),
      ),
      DiagnoseThatCommand(
        id: 'health.memory',
        title: 'Open Memory panel',
        icon: LucideIcons.memoryStick,
        keywords: const ['health', 'panel', 'ram'],
        onInvoke: () => openHealthPanel(HealthPanelKind.memory),
      ),
      DiagnoseThatCommand(
        id: 'health.gpu',
        title: 'Open GPU panel',
        icon: LucideIcons.circuitBoard,
        keywords: const ['health', 'panel'],
        onInvoke: () => openHealthPanel(HealthPanelKind.gpu),
      ),
      DiagnoseThatCommand(
        id: 'health.network',
        title: 'Open Network panel',
        icon: LucideIcons.wifi,
        keywords: const ['health', 'panel'],
        onInvoke: () => openHealthPanel(HealthPanelKind.network),
      ),
      DiagnoseThatCommand(
        id: 'health.disk',
        title: 'Open Disk panel',
        icon: LucideIcons.hardDrive,
        keywords: const ['health', 'panel', 'storage'],
        onInvoke: () => openHealthPanel(HealthPanelKind.disk),
      ),
      DiagnoseThatCommand(
        id: 'health.hardware',
        title: 'Open Hardware panel',
        icon: LucideIcons.thermometer,
        keywords: const ['health', 'panel', 'sensors'],
        onInvoke: () => openHealthPanel(HealthPanelKind.hardware),
      ),
      DiagnoseThatCommand(
        id: 'settings.export',
        title: 'Export settings',
        icon: LucideIcons.download,
        keywords: const ['backup', 'json'],
        onInvoke: () {
          exportSettings();
        },
      ),
      DiagnoseThatCommand(
        id: 'updates.check',
        title: 'Check for updates',
        subtitle: 'Look for a newer release on GitHub',
        icon: LucideIcons.circleArrowUp,
        keywords: const ['update', 'version', 'upgrade', 'release'],
        onInvoke: () {
          unawaited(checkForUpdates());
        },
      ),
      DiagnoseThatCommand(
        id: 'diagnostics.export',
        title: 'Export diagnostic report',
        subtitle: 'Save a snapshot for troubleshooting',
        icon: LucideIcons.save,
        keywords: const ['diagnostics', 'export', 'report', 'snapshot'],
        onInvoke: () {
          unawaited(exportDiagnostics());
        },
      ),
      DiagnoseThatCommand(
        id: 'logs.export',
        title: 'Export logs',
        subtitle: 'Save the recent app log file',
        icon: LucideIcons.arrowDownToLine,
        keywords: const ['logs', 'log', 'export', 'troubleshooting'],
        onInvoke: () {
          unawaited(exportLogs());
        },
      ),
      DiagnoseThatCommand(
        id: 'logs.open',
        title: 'Open logs folder',
        subtitle: 'Show app logs in Explorer',
        icon: LucideIcons.folderOpen,
        keywords: const ['logs', 'log', 'folder', 'explorer', 'open'],
        onInvoke: () {
          unawaited(openLogsFolder());
        },
      ),
      DiagnoseThatCommand(
        id: 'exports.open',
        title: 'Open exports folder',
        subtitle: 'Show saved reports, logs, and snapshots',
        icon: LucideIcons.folder,
        keywords: const [
          'exports',
          'reports',
          'snapshots',
          'folder',
          'downloads',
        ],
        onInvoke: () {
          unawaited(openExportsFolder());
        },
      ),
      DiagnoseThatCommand(
        id: 'crash.minidumps',
        title: 'Open crash dump folder',
        subtitle: 'Kernel dumps Windows wrote after a blue screen',
        icon: LucideIcons.triangleAlert,
        keywords: const [
          'crash',
          'dump',
          'minidump',
          'bsod',
          'blue screen',
          'stop error',
        ],
        onInvoke: () {
          unawaited(
            openCrashFolder('Crash dump folder', CrashFolders.minidumps()),
          );
        },
      ),
      DiagnoseThatCommand(
        id: 'crash.wer',
        title: 'Open crash reports folder',
        subtitle: 'Windows Error Reporting history for app crashes',
        icon: LucideIcons.bug,
        keywords: const [
          'crash',
          'wer',
          'fault',
          'application error',
          'report',
        ],
        onInvoke: () {
          unawaited(
            openCrashFolder(
              'Crash reports folder',
              CrashFolders.werReports(),
            ),
          );
        },
      ),
      for (final tool in WindowsTool.values)
        DiagnoseThatCommand(
          id: 'windows.${tool.name}',
          title: 'Open ${tool.label}',
          subtitle: tool.purpose,
          icon: kWindowsToolIcons[tool] ?? LucideIcons.monitor,
          keywords: ['windows', tool.label.toLowerCase(), ...tool.keywords],
          onInvoke: () {
            unawaited(launchWindowsTool(tool));
          },
        ),
      DiagnoseThatCommand(
        id: 'service.start',
        title: 'Start DiagnoseThatService',
        subtitle: 'Service status: $serviceStateLabel',
        icon: LucideIcons.play,
        keywords: const ['service', 'diagnosethat service', 'start', 'run'],
        onInvoke: () {
          unawaited(runService(service.startService));
        },
      ),
      DiagnoseThatCommand(
        id: 'service.stop',
        title: 'Stop DiagnoseThatService',
        subtitle: 'Service status: $serviceStateLabel',
        icon: LucideIcons.square,
        keywords: const ['service', 'diagnosethat service', 'stop', 'halt'],
        onInvoke: () {
          unawaited(runService(service.stopService));
        },
      ),
      DiagnoseThatCommand(
        id: 'service.restart',
        title: 'Restart DiagnoseThatService',
        subtitle: 'Service status: $serviceStateLabel',
        icon: LucideIcons.refreshCw,
        keywords: const ['service', 'diagnosethat service', 'restart', 'reload'],
        onInvoke: () {
          unawaited(runService(service.restartService));
        },
      ),
      DiagnoseThatCommand(
        id: 'service.repair',
        title: 'Repair or install DiagnoseThatService',
        subtitle: 'Service status: $serviceStateLabel',
        icon: LucideIcons.wrench,
        keywords: const ['service', 'repair', 'install', 'fix', 'missing'],
        onInvoke: () {
          unawaited(runService(service.repairInstall));
        },
      ),
      DiagnoseThatCommand(
        id: 'shortcuts.show',
        title: 'Keyboard shortcuts',
        subtitle: 'Show every shell shortcut',
        icon: LucideIcons.keyboard,
        keywords: const ['help', 'keys', 'hotkeys', 'shortcuts'],
        onInvoke: () {
          unawaited(showShortcutsDialog(context));
        },
      ),
      DiagnoseThatCommand(
        id: 'search.focus',
        title: 'Focus search',
        subtitle: 'Open command palette',
        icon: LucideIcons.search,
        keywords: const ['find', 'command'],
        onInvoke: () {
          // Palette already closed; reopen empty for focus.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _openCommandPalette();
          });
        },
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // Bind the whole shell + active page to Material theme animation frames so
    // DiagnoseThatTokens.* never lag behind Dark/Light switches.
    final materialTheme = Theme.of(context);
    final diagnosethat = materialTheme.extension<DiagnoseThatThemeData>();
    if (diagnosethat != null) {
      DiagnoseThatThemeScope.sync(diagnosethat);
    }
    DiagnoseThatWindowChrome.syncLater(materialTheme.brightness);

    // Do not watch IPC here — that rebuilt the entire page tree (and every
    // MouseRegion) on each connection tick. Sidebar status is isolated below.
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            () => _openCommandPalette(),
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
            () => _openCommandPalette(),
        const SingleActivator(LogicalKeyboardKey.digit1, control: true):
            () => _selectPage(DiagnoseThatShellPages.timeline),
        const SingleActivator(LogicalKeyboardKey.digit2, control: true):
            () => _selectPage(DiagnoseThatShellPages.health),
        const SingleActivator(LogicalKeyboardKey.digit3, control: true):
            () => _selectPage(DiagnoseThatShellPages.inventory),
        const SingleActivator(LogicalKeyboardKey.digit4, control: true):
            () => _selectPage(DiagnoseThatShellPages.reports),
        const SingleActivator(LogicalKeyboardKey.digit5, control: true):
            () => _selectPage(DiagnoseThatShellPages.diagnostics),
        const SingleActivator(LogicalKeyboardKey.digit6, control: true):
            () => _selectPage(DiagnoseThatShellPages.settings),
        const SingleActivator(LogicalKeyboardKey.digit7, control: true):
            () => _selectPage(DiagnoseThatShellPages.assistant),
        const SingleActivator(LogicalKeyboardKey.digit8, control: true):
            () => _selectPage(DiagnoseThatShellPages.checkup),
        const SingleActivator(LogicalKeyboardKey.digit1, meta: true):
            () => _selectPage(DiagnoseThatShellPages.timeline),
        const SingleActivator(LogicalKeyboardKey.digit2, meta: true):
            () => _selectPage(DiagnoseThatShellPages.health),
        const SingleActivator(LogicalKeyboardKey.digit3, meta: true):
            () => _selectPage(DiagnoseThatShellPages.inventory),
        const SingleActivator(LogicalKeyboardKey.digit4, meta: true):
            () => _selectPage(DiagnoseThatShellPages.reports),
        const SingleActivator(LogicalKeyboardKey.digit5, meta: true):
            () => _selectPage(DiagnoseThatShellPages.diagnostics),
        const SingleActivator(LogicalKeyboardKey.digit6, meta: true):
            () => _selectPage(DiagnoseThatShellPages.settings),
        const SingleActivator(LogicalKeyboardKey.digit7, meta: true):
            () => _selectPage(DiagnoseThatShellPages.assistant),
        const SingleActivator(LogicalKeyboardKey.digit8, meta: true):
            () => _selectPage(DiagnoseThatShellPages.checkup),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: DiagnoseThatTokens.canvas,
          body: AssistantHost(
            child: Column(
              children: [
                DiagnoseThatTitleBar(
                  onOpenSearch: () => _openCommandPalette(),
                ),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          DiagnoseThatTokens.shellGutter,
                          0,
                          0,
                          DiagnoseThatTokens.shellGutter,
                        ),
                        child: DiagnoseThatNavRail(
                          selectedIndex: _index,
                          onSelected: _selectPage,
                          primaryItems: _primaryNav,
                          secondaryItems: _secondaryNav,
                          footer: const _RailServiceStatus(),
                        ),
                      ),
                      Expanded(
                        child: ColoredBox(
                          color: DiagnoseThatTokens.canvas,
                          child: DiagnoseThatContentFrame(
                            // Keep every page Element alive. AnimatedSwitcher was
                            // fading through a transparent frame (canvas flash)
                            // and disposing Inventory on every leave.
                            child: IndexedStack(
                              index: _index,
                              sizing: StackFit.expand,
                              children: [
                                for (var i = 0; i < _pages.length; i++)
                                  // IndexedStack only paints the active child,
                                  // but hidden children keep ticking animations
                                  // and repainting shadows/skeletons forever.
                                  // TickerMode stops their tickers without
                                  // disposing state.
                                  TickerMode(
                                    enabled: i == _index,
                                    child: _pages[i],
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pageFor(int index, String title) {
    switch (index) {
      case DiagnoseThatShellPages.timeline:
        return TimelinePage(title: title);
      case DiagnoseThatShellPages.health:
        return SystemHealthPage(title: title);
      case DiagnoseThatShellPages.inventory:
        return InventoryPage(title: title);
      case DiagnoseThatShellPages.reports:
        return ReportsPage(title: title);
      case DiagnoseThatShellPages.diagnostics:
        return DiagnosticsPage(title: title);
      case DiagnoseThatShellPages.settings:
        return SettingsPage(title: title);
      case DiagnoseThatShellPages.assistant:
        return AssistantPage(title: title);
      case DiagnoseThatShellPages.checkup:
        return CheckupPage(title: title);
      default:
        return SettingsPage(title: title);
    }
  }
}

/// Rail footer: a calm status dot for DiagnoseThatService. Rebuilds only when the
/// connection state or service version changes.
class _RailServiceStatus extends StatelessWidget {
  const _RailServiceStatus();

  static const double _dotSize = 9;
  static const double _hitSize = 44;

  @override
  Widget build(BuildContext context) {
    final state = context.select<DiagnoseThatIpcClient, IpcConnectionState>(
      (c) => c.status.state,
    );
    final version = context.select<DiagnoseThatIpcClient, String>(
      (c) => c.status.serviceVersion,
    );
    final status = switch (state) {
      IpcConnectionState.connected => 'DiagnoseThatService connected',
      IpcConnectionState.connecting => 'Connecting to DiagnoseThatService',
      IpcConnectionState.error => 'DiagnoseThatService unavailable',
      IpcConnectionState.disconnected => 'DiagnoseThatService offline',
    };
    final message = version.isEmpty ? status : '$status · v$version';
    return Tooltip(
      message: message,
      preferBelow: false,
      child: Semantics(
        label: message,
        child: SizedBox(
          width: _hitSize,
          height: _hitSize,
          child: Center(child: ConnectionDot(state: state, size: _dotSize)),
        ),
      ),
    );
  }
}
