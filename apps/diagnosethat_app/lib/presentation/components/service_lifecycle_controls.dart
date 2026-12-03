import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../application/service_lifecycle_controller.dart';
import '../../app/theme/diagnosethat_theme.dart';
import '../../platform/diagnosethat_service_scm.dart';
import 'diagnosethat_badge.dart';
import 'diagnosethat_button.dart';
import 'diagnosethat_card.dart';
import '../utils/diagnosethat_snack.dart';
import '../utils/diagnosethat_user_errors.dart';

/// Start / Stop / Restart / Repair controls shared by Diagnostics + offline UX.
class ServiceLifecycleControls extends StatelessWidget {
  const ServiceLifecycleControls({
    super.key,
    this.compact = false,
    this.showStopRestart = true,
  });

  final bool compact;
  final bool showStopRestart;

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action, {
    required String fallbackOk,
    bool confirmStop = false,
    bool confirmRestart = false,
  }) async {
    final life = context.read<ServiceLifecycleController>();
    if (confirmStop) {
      final ok = await _confirm(
        context,
        title: 'Stop DiagnoseThatService?',
        body:
            'Timeline and System Health will go offline until the service starts again.',
        confirmLabel: 'Stop service',
        danger: true,
      );
      if (!ok || !context.mounted) return;
    }
    if (confirmRestart) {
      final ok = await _confirm(
        context,
        title: 'Restart DiagnoseThatService?',
        body:
            'DiagnoseThat will disconnect briefly while Windows restarts the service.',
        confirmLabel: 'Restart service',
      );
      if (!ok || !context.mounted) return;
    }

    try {
      await action();
      if (!context.mounted) return;
      final msg = life.lastSuccess ?? fallbackOk;
      DiagnoseThatSnack.success(context, msg);
    } catch (e) {
      if (!context.mounted) return;
      DiagnoseThatSnack.error(context, DiagnoseThatUserErrors.fromObject(e));
    }
  }

  static Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String body,
    required String confirmLabel,
    bool danger = false,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: DiagnoseThatTokens.surfaceElevated,
          title: Text(title),
          content: Text(
            body,
            style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                  color: DiagnoseThatTokens.textSecondary,
                  height: 1.5,
                ),
          ),
          actions: [
            DiagnoseThatButton(
              label: 'Cancel',
              variant: DiagnoseThatButtonVariant.ghost,
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
            DiagnoseThatButton(
              label: confirmLabel,
              variant: danger
                  ? DiagnoseThatButtonVariant.danger
                  : DiagnoseThatButtonVariant.primary,
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
          ],
        );
      },
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final life = context.watch<ServiceLifecycleController>();
    final busy = life.actionBusy || life.isTransitioning;

    final buttons = <Widget>[
      if (life.canRepair)
        DiagnoseThatButton(
          label: 'Repair / Install',
          icon: LucideIcons.wrench,
          loading: busy && life.state == DiagnoseThatServiceScmState.notInstalled,
          onPressed: busy
              ? null
              : () => _run(
                    context,
                    life.repairInstall,
                    fallbackOk: 'DiagnoseThatService installed and started',
                  ),
        ),
      if (life.canStart ||
          life.state == DiagnoseThatServiceScmState.stopped ||
          life.state == DiagnoseThatServiceScmState.unknown)
        DiagnoseThatButton(
          label: 'Start',
          icon: LucideIcons.play,
          loading: busy &&
              (life.state == DiagnoseThatServiceScmState.stopped ||
                  life.state == DiagnoseThatServiceScmState.unknown ||
                  life.state == DiagnoseThatServiceScmState.startPending),
          onPressed: life.canStart
              ? () => _run(
                    context,
                    life.startService,
                    fallbackOk: 'DiagnoseThatService started',
                  )
              : null,
        ),
      if (showStopRestart &&
          (life.canStop || life.state == DiagnoseThatServiceScmState.running))
        DiagnoseThatButton(
          label: 'Stop',
          icon: LucideIcons.square,
          variant: DiagnoseThatButtonVariant.danger,
          loading: busy && life.state == DiagnoseThatServiceScmState.stopPending,
          onPressed: life.canStop
              ? () => _run(
                    context,
                    life.stopService,
                    fallbackOk: 'DiagnoseThatService stopped',
                    confirmStop: true,
                  )
              : null,
        ),
      if (showStopRestart &&
          (life.canRestart || life.state == DiagnoseThatServiceScmState.running))
        DiagnoseThatButton(
          label: 'Restart',
          icon: LucideIcons.refreshCw,
          variant: DiagnoseThatButtonVariant.secondary,
          loading: busy && life.state == DiagnoseThatServiceScmState.startPending,
          onPressed: life.canRestart
              ? () => _run(
                    context,
                    life.restartService,
                    fallbackOk: 'DiagnoseThatService restarted',
                    confirmRestart: true,
                  )
              : null,
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'Windows service',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: DiagnoseThatTokens.textSecondary,
                  ),
            ),
            const SizedBox(width: 10),
            DiagnoseThatBadge(
              label: life.statusLabel,
              tone: switch (life.state) {
                DiagnoseThatServiceScmState.running => DiagnoseThatBadgeTone.success,
                DiagnoseThatServiceScmState.stopped ||
                DiagnoseThatServiceScmState.notInstalled =>
                  DiagnoseThatBadgeTone.warning,
                DiagnoseThatServiceScmState.startPending ||
                DiagnoseThatServiceScmState.stopPending =>
                  DiagnoseThatBadgeTone.info,
                DiagnoseThatServiceScmState.unknown => DiagnoseThatBadgeTone.neutral,
              },
            ),
          ],
        ),
        if (!compact) ...[
          const SizedBox(height: 8),
          Text(
            life.recoveryMessage,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: DiagnoseThatTokens.textTertiary,
                  height: 1.45,
                ),
          ),
        ],
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: buttons,
        ),
        if (life.lastError != null) ...[
          const SizedBox(height: 10),
          Text(
            life.lastError!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: DiagnoseThatTokens.error,
                  height: 1.4,
                ),
          ),
        ],
      ],
    );
  }
}

/// Offline empty / recovery surface with a primary Start/Repair CTA.
class ServiceOfflineRecovery extends StatelessWidget {
  const ServiceOfflineRecovery({
    super.key,
    required this.titleFallback,
    this.showFullControls = false,
  });

  final String titleFallback;
  final bool showFullControls;

  @override
  Widget build(BuildContext context) {
    final life = context.watch<ServiceLifecycleController>();
    final busy = life.actionBusy || life.isTransitioning;
    final actionLabel = life.primaryActionLabel;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: DiagnoseThatTokens.spaceXl,
            vertical: DiagnoseThatTokens.space2xl,
          ),
          child: DiagnoseThatCard(
            elevated: true,
            padding: const EdgeInsets.all(DiagnoseThatTokens.spaceXl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  life.state == DiagnoseThatServiceScmState.running
                      ? titleFallback
                      : life.recoveryTitle,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontSize: 22,
                        letterSpacing: -0.3,
                        height: 1.25,
                      ),
                ),
                const SizedBox(height: 12),
                Text(
                  life.recoveryMessage,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: DiagnoseThatTokens.textSecondary,
                        height: 1.6,
                        fontSize: 14,
                      ),
                ),
                const SizedBox(height: DiagnoseThatTokens.spaceLg),
                if (actionLabel != null)
                  DiagnoseThatButton(
                    label: actionLabel,
                    icon: life.state == DiagnoseThatServiceScmState.notInstalled
                        ? LucideIcons.wrench
                        : LucideIcons.play,
                    loading: busy,
                    onPressed: busy
                        ? null
                        : () async {
                            try {
                              await life.runPrimaryRecoveryAction();
                              if (!context.mounted) return;
                              DiagnoseThatSnack.success(
                                context,
                                life.lastSuccess ?? 'DiagnoseThatService updated',
                              );
                            } catch (e) {
                              if (!context.mounted) return;
                              DiagnoseThatSnack.error(
                                context,
                                DiagnoseThatUserErrors.fromObject(e),
                              );
                            }
                          },
                  ),
                if (showFullControls) ...[
                  const SizedBox(height: DiagnoseThatTokens.spaceLg),
                  Divider(height: 1, color: DiagnoseThatTokens.strokeSubtle),
                  const SizedBox(height: DiagnoseThatTokens.spaceLg),
                  const ServiceLifecycleControls(compact: true),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
