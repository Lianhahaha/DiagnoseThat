import 'package:flutter/material.dart';

import '../../app/theme/diagnosethat_theme.dart';
import 'safe_hover.dart';

class DiagnoseThatCard extends StatefulWidget {
  const DiagnoseThatCard({
    super.key,
    required this.child,
    this.padding,
    this.onTap,
    this.selected = false,
    this.elevated = false,
    this.fillHeight = false,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final bool selected;
  final bool elevated;
  /// When true (e.g. equal-height Diagnostics cards), expand to the parent's
  /// max height. Only safe under bounded height (IntrinsicHeight + stretch).
  final bool fillHeight;

  @override
  State<DiagnoseThatCard> createState() => _DiagnoseThatCardState();
}

class _DiagnoseThatCardState extends State<DiagnoseThatCard> with SafeHoverState {
  @override
  Widget build(BuildContext context) {
    final interactive = widget.onTap != null;
    final highlighted = interactive && (hover || widget.selected);
    // Midnight (ADR-012): every card is a flat panel; [elevated] no longer
    // changes the fill. Hover lifts one surface step instead of a shadow.
    final bg = widget.selected
        ? DiagnoseThatTokens.accentSoft
        : highlighted
            ? DiagnoseThatTokens.surfaceElevated
            : DiagnoseThatTokens.surface;
    final border = widget.selected
        ? DiagnoseThatTokens.accent.withValues(alpha: 0.45)
        : highlighted
            ? DiagnoseThatTokens.strokeStrong
            : DiagnoseThatTokens.stroke;

    final content = Padding(
      padding: widget.padding ?? const EdgeInsets.all(DiagnoseThatTokens.spaceMd),
      child: widget.child,
    );

    final animate = !MediaQuery.disableAnimationsOf(context);
    // No hover transform — moving hit-test bounds causes enter/exit loops.
    // No nested MouseRegion + InkWell — use InkWell.onHover only.
    return AnimatedContainer(
      duration: animate ? DiagnoseThatTokens.motionNormal : Duration.zero,
      curve: DiagnoseThatTokens.motionCurve,
      width: double.infinity,
      height: widget.fillHeight ? double.infinity : null,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(DiagnoseThatTokens.radiusCard),
        border: Border.all(color: border),
        boxShadow: DiagnoseThatTokens.elevationSoft,
      ),
      child: interactive
          ? Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: widget.onTap,
                onHover: setHovered,
                borderRadius: BorderRadius.circular(DiagnoseThatTokens.radiusCard),
                splashColor: DiagnoseThatTokens.accent.withValues(alpha: 0.08),
                highlightColor: DiagnoseThatTokens.accent.withValues(alpha: 0.04),
                mouseCursor: SystemMouseCursors.click,
                child: content,
              ),
            )
          : content,
    );
  }
}
