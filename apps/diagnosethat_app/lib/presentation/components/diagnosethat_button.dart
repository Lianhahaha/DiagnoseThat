import 'package:flutter/material.dart';

import '../../app/theme/diagnosethat_theme.dart';
import 'diagnosethat_focus.dart';
import 'safe_hover.dart';

enum DiagnoseThatButtonVariant { primary, secondary, ghost, danger }

class DiagnoseThatButton extends StatefulWidget {
  const DiagnoseThatButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.variant = DiagnoseThatButtonVariant.primary,
    this.loading = false,
    this.expanded = false,
    this.iconOnly = false,
    this.dense = false,
    this.tooltip,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final DiagnoseThatButtonVariant variant;
  final bool loading;
  final bool expanded;

  /// When true, render only the icon (label used as tooltip fallback).
  final bool iconOnly;

  /// Compact padding for 36px app-bar rows (avoids vertical clipping).
  final bool dense;
  final String? tooltip;

  @override
  State<DiagnoseThatButton> createState() => _DiagnoseThatButtonState();
}

class _DiagnoseThatButtonState extends State<DiagnoseThatButton> with SafeHoverState {
  @override
  Widget build(BuildContext context) {
    // Depend on Material theme so Dark/Light switches repaint immediately.
    Theme.of(context);
    final enabled = widget.onPressed != null && !widget.loading;
    final colors = _palette(widget.variant, enabled, hover);
    final iconOnly = widget.iconOnly && widget.icon != null;

    final child = Row(
      mainAxisSize: widget.expanded ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.loading)
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: colors.$2,
            ),
          )
        else if (widget.icon != null)
          Icon(widget.icon, size: 16, color: colors.$2),
        if (!iconOnly) ...[
          if (widget.loading || widget.icon != null) const SizedBox(width: 8),
          Flexible(
            child: Text(
              widget.label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: colors.$2,
                  ),
            ),
          ),
        ],
      ],
    );

    final button = AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : DiagnoseThatTokens.motionFast,
      curve: DiagnoseThatTokens.motionCurve,
      decoration: BoxDecoration(
        color: colors.$1,
        borderRadius: BorderRadius.circular(DiagnoseThatTokens.radiusMd),
        border: Border.all(color: colors.$3),
        boxShadow: widget.variant == DiagnoseThatButtonVariant.primary && enabled
            ? [
                BoxShadow(
                  color: DiagnoseThatTokens.accent.withValues(alpha: 0.18),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? widget.onPressed : null,
          onHover: enabled ? setHovered : null,
          borderRadius: BorderRadius.circular(DiagnoseThatTokens.radiusMd),
          mouseCursor:
              enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
          child: Padding(
            padding: iconOnly
                ? EdgeInsets.all(widget.dense ? 7 : 9)
                : EdgeInsets.symmetric(
                    horizontal: widget.dense ? 12 : 16,
                    vertical: widget.dense ? 6 : 10,
                  ),
            child: child,
          ),
        ),
      ),
    );

    Widget result = button;
    if (widget.variant == DiagnoseThatButtonVariant.primary) {
      result = DiagnoseThatFocus(
        enabled: enabled,
        onPressed: enabled ? widget.onPressed : null,
        borderRadius: BorderRadius.circular(DiagnoseThatTokens.radiusMd),
        child: button,
      );
    }

    final tip = widget.tooltip ?? (iconOnly ? widget.label : null);
    if (tip != null && tip.isNotEmpty) {
      return Tooltip(message: tip, child: result);
    }
    return result;
  }

  /// bg, fg, border
  (Color, Color, Color) _palette(
    DiagnoseThatButtonVariant variant,
    bool enabled,
    bool hovered,
  ) {
    if (!enabled) {
      return (
        DiagnoseThatTokens.surface,
        DiagnoseThatTokens.textDisabled,
        DiagnoseThatTokens.strokeSubtle,
      );
    }
    switch (variant) {
      case DiagnoseThatButtonVariant.primary:
        return (
          hovered
              ? Color.lerp(DiagnoseThatTokens.accent, DiagnoseThatTokens.onAccent, 0.12)!
              : DiagnoseThatTokens.accent,
          DiagnoseThatTokens.onAccent,
          Colors.transparent,
        );
      case DiagnoseThatButtonVariant.secondary:
        return (
          hovered ? DiagnoseThatTokens.surfaceHover : DiagnoseThatTokens.surfaceElevated,
          DiagnoseThatTokens.textPrimary,
          DiagnoseThatTokens.stroke,
        );
      case DiagnoseThatButtonVariant.ghost:
        return (
          hovered ? DiagnoseThatTokens.surfaceHover : Colors.transparent,
          DiagnoseThatTokens.textSecondary,
          Colors.transparent,
        );
      case DiagnoseThatButtonVariant.danger:
        return (
          hovered
              ? DiagnoseThatTokens.error.withValues(alpha: 0.22)
              : DiagnoseThatTokens.error.withValues(alpha: 0.14),
          DiagnoseThatTokens.error,
          DiagnoseThatTokens.error.withValues(alpha: 0.35),
        );
    }
  }
}
