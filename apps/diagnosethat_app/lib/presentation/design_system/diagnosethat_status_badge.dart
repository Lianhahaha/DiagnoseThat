import 'package:flutter/material.dart';

import '../components/diagnosethat_badge.dart';

/// Status / tone badge — thin re-export of [DiagnoseThatBadge] for the design system.
typedef DiagnoseThatStatusBadge = DiagnoseThatBadge;

/// Re-export tone enum alongside the badge typedef.
typedef DiagnoseThatStatusBadgeTone = DiagnoseThatBadgeTone;

/// Convenience constructor alias matching design-system naming.
DiagnoseThatBadge diagnoseThatStatusBadge({
  Key? key,
  required String label,
  DiagnoseThatBadgeTone tone = DiagnoseThatBadgeTone.neutral,
  IconData? icon,
  Widget? iconWidget,
  bool compact = false,
}) {
  return DiagnoseThatBadge(
    key: key,
    label: label,
    tone: tone,
    icon: icon,
    iconWidget: iconWidget,
    compact: compact,
  );
}
