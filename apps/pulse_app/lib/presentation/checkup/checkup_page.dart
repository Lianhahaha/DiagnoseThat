import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../app/theme/pulse_theme.dart';
import '../../application/checkup_controller.dart';
import '../../application/connection_controller.dart';
import '../../application/health_navigation.dart';
import '../../application/shell_navigation.dart';
import '../../features/checkup/checkup_export.dart';
import '../../features/checkup/checkup_models.dart';
import '../../ipc/pulse_ipc_client.dart';
import '../components/pulse_app_bar.dart';
import '../components/pulse_button.dart';
import '../components/pulse_segmented_control.dart';
import '../components/service_lifecycle_controls.dart';
import '../design_system/pulse_skeleton.dart';
import '../health/health_view_models.dart';
import '../utils/pulse_snack.dart';

/// One-click system checkup: a single verdict, then the evidence behind it.
class CheckupPage extends StatefulWidget {
  const CheckupPage({super.key, required this.title});

  final String title;

  @override
  State<CheckupPage> createState() => _CheckupPageState();
}

class _CheckupPageState extends State<CheckupPage>
    with AutomaticKeepAliveClientMixin {
  CheckupSeverity? _filter;
  bool _autoRunStarted = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoRunIfIdle());
  }

  /// Opening the page is itself an intent to check, so the first visit runs a
  /// scan once. Later visits show the last report until the user asks again.
  void _autoRunIfIdle() {
    if (!mounted || _autoRunStarted) return;
    final checkup = context.read<CheckupController>();
    if (checkup.hasRun || checkup.isRunning) return;
    final state = context.read<PulseIpcClient>().status.state;
    if (state != IpcConnectionState.connected) return;
    _autoRunStarted = true;
    unawaited(checkup.run(silent: true));
  }

  Future<void> _copyReport(CheckupReport report) async {
    try {
      await Clipboard.setData(
        ClipboardData(text: checkupReportMarkdown(report)),
      );
      if (!mounted) return;
      PulseSnack.success(context, 'Checkup copied to the clipboard');
    } catch (e) {
      if (!mounted) return;
      PulseSnack.error(context, 'Could not copy the checkup: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final state = context.select<PulseIpcClient, IpcConnectionState>(
      (c) => c.status.state,
    );
    final connectionLabel = context.select<ConnectionController, String>(
      (c) => c.statusLabel,
    );
    final checkup = context.watch<CheckupController>();
    final report = checkup.report;

    if (state == IpcConnectionState.connected) {
      // A reconnect should make the page useful without a manual refresh.
      WidgetsBinding.instance.addPostFrameCallback((_) => _autoRunIfIdle());
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PulseAppBar(
          title: widget.title,
          connectionState: state,
          connectionLabel: connectionLabel,
          headerActions: [
            PulseHeaderAction(
              label: 'Copy report',
              icon: LucideIcons.clipboardCopy,
              tooltip: 'Copy this checkup as Markdown',
              onPressed:
                  report == null ? null : () => _copyReport(report),
            ),
            PulseHeaderAction(
              label: 'Run checkup',
              icon: LucideIcons.stethoscope,
              onPressed: checkup.isRunning
                  ? null
                  : () => unawaited(checkup.run()),
            ),
          ],
        ),
        Expanded(
          child: state == IpcConnectionState.disconnected ||
                  state == IpcConnectionState.error
              ? const ServiceOfflineRecovery(
                  titleFallback: 'Checkup needs PulseService',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(
                    PulseTokens.pagePadX,
                    PulseTokens.spaceSm,
                    PulseTokens.pagePadX,
                    PulseTokens.pagePadBottom,
                  ),
                  children: [
                    _VerdictBlock(checkup: checkup),
                    if (report != null) ...[
                      const SizedBox(height: PulseTokens.spaceLg),
                      _SummaryRow(
                        report: report,
                        onSelectSeverity: (value) =>
                            setState(() => _filter = value),
                      ),
                      const SizedBox(height: PulseTokens.spaceLg),
                      _FilterRow(
                        report: report,
                        selected: _filter,
                        onChanged: (value) => setState(() => _filter = value),
                      ),
                      const SizedBox(height: PulseTokens.spaceSm),
                      _FindingsList(
                        report: report,
                        filter: _filter,
                      ),
                      if (report.skipped.isNotEmpty) ...[
                        const SizedBox(height: PulseTokens.spaceXl),
                        _SkippedSection(report: report),
                      ],
                      const SizedBox(height: PulseTokens.spaceXl),
                      _ReadOnlyNote(generatedAt: report.generatedAt),
                    ] else if (checkup.isRunning)
                      _RunningBlock(step: checkup.step)
                    else if (checkup.phase == CheckupPhase.failed)
                      _FailedBlock(
                        message: checkup.error ?? 'The checkup did not finish.',
                        onRetry: () => unawaited(checkup.run()),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Verdict
// ---------------------------------------------------------------------------

class _VerdictBlock extends StatelessWidget {
  const _VerdictBlock({required this.checkup});

  final CheckupController checkup;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final report = checkup.report;
    final running = checkup.isRunning;

    final severity = report?.verdict ?? CheckupSeverity.ok;
    final color = _severityColor(severity, running: running);
    final headline = running
        ? (checkup.step.isEmpty ? 'Checking this PC' : checkup.step)
        : report?.headline ?? 'Ready when you are';
    final support = running
        ? 'Reading Windows as it is. Nothing is changed.'
        : report == null
            ? 'One scan covers disks, drivers, services, memory, recent '
                'crashes and pending Windows work.'
            : _supportLine(report);

    return Semantics(
      liveRegion: true,
      label: headline,
      child: Padding(
        padding: const EdgeInsets.only(top: PulseTokens.spaceMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _PulseDot(color: color, pulsing: running),
                const SizedBox(width: PulseTokens.spaceSm),
                Text(
                  running
                      ? 'RUNNING'
                      : report == null
                          ? 'NOT RUN YET'
                          : severity.label.toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: color,
                    letterSpacing: 0.9,
                  ),
                ),
                if (report != null) ...[
                  const SizedBox(width: PulseTokens.spaceSm),
                  Text(
                    '· ${_relativeTime(report.generatedAt)}',
                    style: theme.textTheme.labelSmall,
                  ),
                ],
              ],
            ),
            const SizedBox(height: PulseTokens.spaceSm),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: AnimatedSwitcher(
                duration: PulseTokens.motionNormal,
                child: Text(
                  headline,
                  key: ValueKey(headline),
                  style: theme.textTheme.headlineMedium,
                ),
              ),
            ),
            const SizedBox(height: PulseTokens.spaceSm),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Text(support, style: theme.textTheme.bodyLarge?.copyWith(
                color: PulseTokens.textSecondary,
              )),
            ),
            if (report != null && !running) ...[
              const SizedBox(height: PulseTokens.spaceMd),
              Wrap(
                spacing: PulseTokens.spaceSm,
                runSpacing: PulseTokens.spaceSm,
                children: [
                  PulseButton(
                    label: 'Run checkup again',
                    icon: LucideIcons.refreshCw,
                    variant: PulseButtonVariant.secondary,
                    dense: true,
                    onPressed: () => unawaited(checkup.run()),
                  ),
                  PulseButton(
                    label: 'Copy report',
                    icon: LucideIcons.clipboardCopy,
                    variant: PulseButtonVariant.ghost,
                    dense: true,
                    onPressed: () {
                      Clipboard.setData(
                        ClipboardData(text: checkupReportMarkdown(report)),
                      );
                      PulseSnack.success(
                          context, 'Checkup copied to the clipboard');
                    },
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _supportLine(CheckupReport report) {
    final critical = report.countOf(CheckupSeverity.critical);
    final warning = report.countOf(CheckupSeverity.warning);
    final notice = report.countOf(CheckupSeverity.notice);
    final skipped = report.skipped.length;
    if (report.findings.isEmpty) {
      final base = '${report.checksRun.length} checks ran in '
          '${_duration(report.duration)} and found nothing that needs a '
          'decision.';
      return skipped == 0
          ? base
          : '$base $skipped could not run — listed below.';
    }
    final parts = <String>[
      if (critical > 0) '$critical critical',
      if (warning > 0) '$warning needing attention',
      if (notice > 0) '$notice worth knowing',
    ];
    final tail = skipped == 0 ? '' : ' $skipped checks could not run.';
    return '${parts.join(', ')} — ranked below with the evidence and what to '
        'do next.$tail';
  }
}

class _PulseDot extends StatefulWidget {
  const _PulseDot({required this.color, required this.pulsing});

  final Color color;
  final bool pulsing;

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void initState() {
    super.initState();
    if (widget.pulsing) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _PulseDot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pulsing && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.pulsing && _controller.isAnimating) {
      _controller
        ..stop()
        ..value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final animate =
        widget.pulsing && !MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      width: 10,
      height: 10,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (animate)
            FadeTransition(
              opacity: Tween<double>(begin: 0.18, end: 0.4).animate(_controller),
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: widget.color,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: widget.color,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Summary and filters
// ---------------------------------------------------------------------------

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.report, required this.onSelectSeverity});

  final CheckupReport report;

  /// Tapping a count filters the list below. Owned by the page so this widget
  /// never reaches into another State's setState.
  final ValueChanged<CheckupSeverity?> onSelectSeverity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = <(String, int, Color, CheckupSeverity?)>[
      (
        'Critical',
        report.countOf(CheckupSeverity.critical),
        PulseTokens.error,
        CheckupSeverity.critical,
      ),
      (
        'Attention',
        report.countOf(CheckupSeverity.warning),
        PulseTokens.warning,
        CheckupSeverity.warning,
      ),
      (
        'Notes',
        report.countOf(CheckupSeverity.notice),
        PulseTokens.info,
        CheckupSeverity.notice,
      ),
      (
        'Passed',
        report.checksRun.length,
        PulseTokens.success,
        null,
      ),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: PulseTokens.spaceMd,
        vertical: PulseTokens.spaceMd,
      ),
      decoration: BoxDecoration(
        color: PulseTokens.surface,
        borderRadius: BorderRadius.circular(PulseTokens.radiusLg),
        border: Border.all(color: PulseTokens.stroke),
      ),
      child: Row(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            if (i > 0)
              Container(
                width: 1,
                height: 28,
                margin: const EdgeInsets.symmetric(
                  horizontal: PulseTokens.spaceLg,
                ),
                color: PulseTokens.divider,
              ),
            _SummaryStat(
              label: entries[i].$1,
              value: entries[i].$2,
              color: entries[i].$3,
              onTap: entries[i].$4 == null
                  ? null
                  : () => onSelectSeverity(entries[i].$4!),
            ),
          ],
          const Spacer(),
          Text(
            '${report.checksRun.length} checks · '
            '${_duration(report.duration)} · ${_formatTime(report.generatedAt)}',
            style: theme.textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  const _SummaryStat({
    required this.label,
    required this.value,
    required this.color,
    this.onTap,
  });

  final String label;
  final int value;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: PulseTokens.spaceSm),
          Text(
            '$value',
            style: theme.textTheme.titleLarge?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
              color: PulseTokens.textPrimary,
            ),
          ),
          const SizedBox(width: 6),
          Text(label, style: theme.textTheme.bodySmall),
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(PulseTokens.radiusSm),
      child: content,
    );
  }
}

class _FilterRow extends StatelessWidget {
  const _FilterRow({
    required this.report,
    required this.selected,
    required this.onChanged,
  });

  final CheckupReport report;
  final CheckupSeverity? selected;
  final ValueChanged<CheckupSeverity?> onChanged;

  @override
  Widget build(BuildContext context) {
    final attention = report.countOf(CheckupSeverity.critical) +
        report.countOf(CheckupSeverity.warning);
    final notes = report.countOf(CheckupSeverity.notice);
    return Row(
      children: [
        PulseSegmentedControl<CheckupSeverity?>(
          selected: selected,
          onChanged: onChanged,
          segments: [
            PulseSegment<CheckupSeverity?>(
              value: null,
              label: 'All (${report.findings.length})',
            ),
            PulseSegment<CheckupSeverity?>(
              value: CheckupSeverity.warning,
              label: 'Action ($attention)',
            ),
            PulseSegment<CheckupSeverity?>(
              value: CheckupSeverity.notice,
              label: 'Notes ($notes)',
            ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Findings
// ---------------------------------------------------------------------------

class _FindingsList extends StatelessWidget {
  const _FindingsList({required this.report, required this.filter});

  final CheckupReport report;
  final CheckupSeverity? filter;

  List<CheckupFinding> get _visible {
    if (filter == null) return report.findings;
    if (filter == CheckupSeverity.warning) {
      return report.findings
          .where((f) =>
              f.severity == CheckupSeverity.critical ||
              f.severity == CheckupSeverity.warning)
          .toList(growable: false);
    }
    return report.findings
        .where((f) => f.severity == filter)
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final findings = _visible;
    if (findings.isEmpty) {
      // An empty filter result is not a clean machine — say which it is.
      if (filter != null) return _FilterEmpty(filter: filter!);
      return _CleanPass(report: report);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < findings.length; i++) ...[
          if (i > 0)
            Divider(height: 1, color: PulseTokens.divider),
          _FindingRow(finding: findings[i]),
        ],
      ],
    );
  }
}

class _FindingRow extends StatelessWidget {
  const _FindingRow({required this.finding});

  final CheckupFinding finding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _severityColor(finding.severity);

    return Semantics(
      label: '${finding.severity.label}: ${finding.title}. ${finding.detail}',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: PulseTokens.spaceLg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 116,
              child: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        finding.area.label.toUpperCase(),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: PulseTokens.textTertiary,
                          letterSpacing: 0.7,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    finding.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontSize: 16,
                      color: PulseTokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: Text(
                      finding.detail,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  const SizedBox(height: PulseTokens.spaceSm),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          LucideIcons.arrowRight,
                          size: PulseTokens.iconSm,
                          color: PulseTokens.textTertiary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            finding.action,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: PulseTokens.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (finding.evidence.isNotEmpty) ...[
                    const SizedBox(height: PulseTokens.spaceMd),
                    Wrap(
                      spacing: PulseTokens.spaceSm,
                      runSpacing: 6,
                      children: [
                        for (final evidence in finding.evidence)
                          _EvidenceChip(evidence: evidence),
                      ],
                    ),
                  ],
                  if (finding.target != null) ...[
                    const SizedBox(height: PulseTokens.spaceMd),
                    _TargetLink(target: finding.target!),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EvidenceChip extends StatelessWidget {
  const _EvidenceChip({required this.evidence});

  final CheckupEvidence evidence;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: PulseTokens.surfaceVariant,
        borderRadius: BorderRadius.circular(PulseTokens.radiusSm),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '${evidence.label}  ',
              style: theme.textTheme.labelSmall?.copyWith(
                color: PulseTokens.textTertiary,
              ),
            ),
            TextSpan(
              text: evidence.value,
              style: theme.textTheme.bodySmall?.copyWith(
                color: PulseTokens.textSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TargetLink extends StatelessWidget {
  const _TargetLink({required this.target});

  final CheckupTarget target;

  @override
  Widget build(BuildContext context) {
    return PulseButton(
      label: _targetLabel(target),
      icon: LucideIcons.arrowUpRight,
      variant: PulseButtonVariant.ghost,
      dense: true,
      onPressed: () => _openTarget(context, target),
    );
  }
}

class _FilterEmpty extends StatelessWidget {
  const _FilterEmpty({required this.filter});

  final CheckupSeverity filter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: PulseTokens.space2xl),
      child: Column(
        children: [
          Icon(LucideIcons.filterX,
              size: PulseTokens.iconLg, color: PulseTokens.textTertiary),
          const SizedBox(height: PulseTokens.spaceSm),
          Text(
            'Nothing at this level',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: PulseTokens.spaceXs),
          Text(
            'No finding is marked "${filter.label.toLowerCase()}". '
            'Switch back to All to see the rest.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class _CleanPass extends StatelessWidget {
  const _CleanPass({required this.report});

  final CheckupReport report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: PulseTokens.spaceMd),
      padding: const EdgeInsets.all(PulseTokens.spaceLg),
      decoration: BoxDecoration(
        color: PulseTokens.surface,
        borderRadius: BorderRadius.circular(PulseTokens.radiusLg),
        border: Border.all(color: PulseTokens.stroke),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.circleCheck,
                  size: PulseTokens.iconLg, color: PulseTokens.success),
              const SizedBox(width: PulseTokens.spaceSm),
              Text('Every check passed', style: theme.textTheme.titleMedium),
            ],
          ),
          const SizedBox(height: PulseTokens.spaceSm),
          Text(
            'DiagnoseThat looked at the following and found nothing that '
            'needs a decision from you right now.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: PulseTokens.spaceMd),
          Wrap(
            spacing: PulseTokens.spaceSm,
            runSpacing: PulseTokens.spaceSm,
            children: [
              for (final check in report.checksRun)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: PulseTokens.surfaceVariant,
                    borderRadius:
                        BorderRadius.circular(PulseTokens.radiusPill),
                  ),
                  child: Text(check, style: theme.textTheme.bodySmall),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Skipped checks, running and failure states
// ---------------------------------------------------------------------------

class _SkippedSection extends StatelessWidget {
  const _SkippedSection({required this.report});

  final CheckupReport report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'WHAT COULD NOT BE CHECKED',
          style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 0.8),
        ),
        const SizedBox(height: PulseTokens.spaceSm),
        for (final skipped in report.skipped)
          Padding(
            padding: const EdgeInsets.only(bottom: PulseTokens.spaceSm),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 148,
                  child: Text(
                    skipped.check,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: PulseTokens.textSecondary,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    skipped.reason,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _RunningBlock extends StatelessWidget {
  const _RunningBlock({required this.step});

  final String step;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: PulseTokens.spaceLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            step.isEmpty ? 'Reading this PC' : step,
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: PulseTokens.spaceMd),
          const PulseSkeletonList(rows: 4, rowHeight: 64, spacing: 14),
        ],
      ),
    );
  }
}

class _FailedBlock extends StatelessWidget {
  const _FailedBlock({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(top: PulseTokens.spaceLg),
      padding: const EdgeInsets.all(PulseTokens.spaceLg),
      decoration: BoxDecoration(
        color: PulseTokens.errorSoft,
        borderRadius: BorderRadius.circular(PulseTokens.radiusLg),
        border: Border.all(color: PulseTokens.error.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('The checkup did not finish', style: theme.textTheme.titleMedium),
          const SizedBox(height: PulseTokens.spaceXs),
          Text(message, style: theme.textTheme.bodyMedium),
          const SizedBox(height: PulseTokens.spaceMd),
          PulseButton(
            label: 'Try again',
            icon: LucideIcons.refreshCw,
            dense: true,
            onPressed: onRetry,
          ),
        ],
      ),
    );
  }
}

class _ReadOnlyNote extends StatelessWidget {
  const _ReadOnlyNote({required this.generatedAt});

  final DateTime generatedAt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(LucideIcons.shieldCheck,
            size: PulseTokens.iconSm, color: PulseTokens.textTertiary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            'Read-only: this checkup queried Windows and changed nothing. '
            'Everything stayed on this PC.',
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Shared helpers
// ---------------------------------------------------------------------------

Color _severityColor(CheckupSeverity severity, {bool running = false}) {
  if (running) return PulseTokens.accent;
  return switch (severity) {
    CheckupSeverity.critical => PulseTokens.error,
    CheckupSeverity.warning => PulseTokens.warning,
    CheckupSeverity.notice => PulseTokens.info,
    CheckupSeverity.ok => PulseTokens.success,
  };
}

String _duration(Duration duration) {
  final ms = duration.inMilliseconds;
  if (ms < 1000) return '${ms.clamp(1, 999)} ms';
  if (ms < 60000) return '${(ms / 1000).toStringAsFixed(1)} s';
  return '${(ms / 60000).round()} min';
}

String _formatTime(DateTime time) {
  final local = time.toLocal();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

String _relativeTime(DateTime time) {
  final diff = DateTime.now().difference(time);
  if (diff.inSeconds < 45) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  return '${diff.inDays} d ago';
}

String _targetLabel(CheckupTarget target) => switch (target) {
      CheckupTarget.timeline => 'Open Timeline',
      CheckupTarget.inventoryStorage => 'Open Inventory → Storage',
      CheckupTarget.inventoryDrivers => 'Open Inventory → Drivers',
      CheckupTarget.inventoryServices => 'Open Inventory → Services',
      CheckupTarget.inventoryBattery => 'Open Inventory → Battery',
      CheckupTarget.inventorySystem => 'Open Inventory → System',
      CheckupTarget.inventoryDevices => 'Open Inventory → Devices',
      CheckupTarget.healthDisk => 'Open Health → Disk',
      CheckupTarget.healthMemory => 'Open Health → Memory',
      CheckupTarget.healthCpu => 'Open Health → CPU',
      CheckupTarget.healthGpu => 'Open Health → GPU',
      CheckupTarget.healthNetwork => 'Open Health → Network',
      CheckupTarget.diagnostics => 'Open Diagnostics',
    };

void _openTarget(BuildContext context, CheckupTarget target) {
  final shell = context.read<ShellNavigation>();
  final health = context.read<HealthNavigation>();
  switch (target) {
    case CheckupTarget.timeline:
      shell.open(PulseNavTarget.eventLogs);
    case CheckupTarget.inventoryStorage:
    case CheckupTarget.inventoryDrivers:
    case CheckupTarget.inventoryServices:
    case CheckupTarget.inventoryBattery:
    case CheckupTarget.inventorySystem:
    case CheckupTarget.inventoryDevices:
      shell.open(PulseNavTarget.inventory);
    case CheckupTarget.healthDisk:
      shell.open(PulseNavTarget.storage);
    case CheckupTarget.healthNetwork:
      shell.open(PulseNavTarget.network);
    case CheckupTarget.healthCpu:
      shell.open(PulseNavTarget.processes);
    case CheckupTarget.healthMemory:
      shell.open(PulseNavTarget.dashboard);
      health.openPanel(HealthPanelKind.memory);
    case CheckupTarget.healthGpu:
      shell.open(PulseNavTarget.dashboard);
      health.openPanel(HealthPanelKind.gpu);
    case CheckupTarget.diagnostics:
      shell.open(PulseNavTarget.diagnostics);
  }
}
