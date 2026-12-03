import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../application/settings_controller.dart';
import '../presentation/onboarding/welcome_page.dart';
import '../presentation/shell/app_shell.dart';
import '../presentation/utils/diagnosethat_formatters.dart';
import 'theme/diagnosethat_theme.dart';
import 'theme/diagnosethat_window_chrome.dart';

class DiagnoseThatApp extends StatelessWidget {
  const DiagnoseThatApp({super.key});

  static const _themeCrossfade = Duration(milliseconds: 150);

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final accent = settings.resolvedAccent;
    DiagnoseThatFormatters.binaryUnits = settings.byteUnitBinary;
    DiagnoseThatFormatters.temperatureCelsius = settings.temperatureCelsius;
    DiagnoseThatFormatters.clock24h = settings.clock24h;

    final light = DiagnoseThatTheme.light(accent: accent);
    final dark = DiagnoseThatTheme.dark(accent: accent);

    return MaterialApp(
      title: 'DiagnoseThat',
      debugShowCheckedModeBanner: false,
      theme: light,
      darkTheme: dark,
      themeMode: settings.materialThemeMode,
      themeAnimationDuration: settings.animationsEnabled
          ? _themeCrossfade
          : Duration.zero,
      themeAnimationCurve: Curves.easeInOutCubic,
      color: Colors.transparent,
      builder: (context, child) {
        final theme = Theme.of(context);
        final diagnosethat = theme.extension<DiagnoseThatThemeData>() ??
            (theme.brightness == Brightness.dark
                ? DiagnoseThatThemeData.dark(accent: accent)
                : DiagnoseThatThemeData.light(accent: accent));

        // Sync ambient tokens on every Material theme animation frame so
        // DiagnoseThatTokens.* callers never paint the previous palette.
        DiagnoseThatThemeScope.sync(diagnosethat);
        DiagnoseThatWindowChrome.syncLater(theme.brightness);

        final media = MediaQuery.of(context);
        final compactFactor = settings.compactMode ? 0.94 : 1.0;
        final scale = (settings.textScale * compactFactor).clamp(0.85, 1.35);

        return MediaQuery(
          data: media.copyWith(
            disableAnimations: !settings.animationsEnabled,
            textScaler: TextScaler.linear(scale.toDouble()),
          ),
          child: _DiagnoseThatThemeBridge(
            theme: diagnosethat,
            themeMode: settings.themeMode,
            accentArgb: accent.toARGB32(),
            child: child ?? const SizedBox.shrink(),
          ),
        );
      },
      home: settings.welcomeCompleted
          ? const AppShell()
          : WelcomePage(
              onFinished: () {
                settings.completeWelcome();
              },
            ),
    );
  }
}

/// Inherited bridge — notifies dependents when the active palette identity
/// changes (mode, accent, or animated canvas). Combined with [Theme.of] in
/// [AppShell], this keeps DiagnoseThatTokens consumers in sync during the 150ms
/// theme crossfade.
class _DiagnoseThatThemeBridge extends InheritedWidget {
  const _DiagnoseThatThemeBridge({
    required this.theme,
    required this.themeMode,
    required this.accentArgb,
    required super.child,
  });

  final DiagnoseThatThemeData theme;
  final String themeMode;
  final int accentArgb;

  @override
  bool updateShouldNotify(_DiagnoseThatThemeBridge oldWidget) {
    return themeMode != oldWidget.themeMode ||
        accentArgb != oldWidget.accentArgb ||
        theme.brightness != oldWidget.theme.brightness ||
        theme.canvas != oldWidget.theme.canvas ||
        theme.accent != oldWidget.theme.accent;
  }
}
