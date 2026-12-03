import 'package:flutter/material.dart';

import '../../app/theme/diagnosethat_theme.dart';

enum DiagnoseThatBadgeTone { neutral, accent, success, warning, error, info }

class DiagnoseThatBadge extends StatelessWidget {
  const DiagnoseThatBadge({
    super.key,
    required this.label,
    this.tone = DiagnoseThatBadgeTone.neutral,
    this.icon,
    this.iconWidget,
    this.compact = false,
  });

  final String label;
  final DiagnoseThatBadgeTone tone;
  final IconData? icon;
  final Widget? iconWidget;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = _colors(tone);
    final leading = iconWidget ??
        (icon != null
            ? Icon(icon, size: compact ? 12 : 13, color: colors.$2)
            : null);

    // Never use LayoutBuilder here — badges appear inside IntrinsicHeight
    // (timeline tiles). LayoutBuilder cannot compute dry layout and throws,
    // which then cascades into MouseTracker assertion floods.
    return AnimatedContainer(
      duration: DiagnoseThatTokens.motionNormal,
      curve: DiagnoseThatTokens.motionCurve,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: colors.$1,
        borderRadius: BorderRadius.circular(DiagnoseThatTokens.radiusPill),
        border: Border.all(color: colors.$2.withValues(alpha: 0.32)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leading != null) ...[
            leading,
            SizedBox(width: compact ? 5 : 6),
          ],
          // Cap width instead of LayoutBuilder — badges must stay safe inside
          // IntrinsicHeight (timeline) while still ellipsizing long labels.
          // Flexible lets the cap shrink when the parent is narrower than 220 px.
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: compact ? 140 : 220),
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: colors.$2,
                      fontWeight: FontWeight.w600,
                      fontSize: compact ? 11 : 12,
                      height: 1.1,
                    ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static (Color, Color) _colors(DiagnoseThatBadgeTone tone) {
    switch (tone) {
      case DiagnoseThatBadgeTone.accent:
        return (DiagnoseThatTokens.accentSoft, DiagnoseThatTokens.accent);
      case DiagnoseThatBadgeTone.success:
        return (
          DiagnoseThatTokens.success.withValues(alpha: 0.14),
          DiagnoseThatTokens.success,
        );
      case DiagnoseThatBadgeTone.warning:
        return (
          DiagnoseThatTokens.severityWarning.withValues(alpha: 0.14),
          DiagnoseThatTokens.severityWarning,
        );
      case DiagnoseThatBadgeTone.error:
        return (
          DiagnoseThatTokens.error.withValues(alpha: 0.14),
          DiagnoseThatTokens.error,
        );
      case DiagnoseThatBadgeTone.info:
        return (
          DiagnoseThatTokens.info.withValues(alpha: 0.14),
          DiagnoseThatTokens.info,
        );
      case DiagnoseThatBadgeTone.neutral:
        return (DiagnoseThatTokens.surfaceHover, DiagnoseThatTokens.textSecondary);
    }
  }
}
