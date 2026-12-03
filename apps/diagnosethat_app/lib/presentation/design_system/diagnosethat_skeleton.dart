import 'package:flutter/material.dart';

import '../../app/theme/diagnosethat_theme.dart';
import '../components/diagnosethat_loading.dart';

/// Shimmer / placeholder box for loading states.
///
/// Thin wrapper over [DiagnoseThatLoadingBlock] that reads radii from the active theme.
class DiagnoseThatSkeleton extends StatelessWidget {
  const DiagnoseThatSkeleton({
    super.key,
    this.height = 64,
    this.width,
    this.borderRadius,
  });

  final double height;
  final double? width;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final theme = context.DiagnoseThatTheme;
    return DiagnoseThatLoadingBlock(
      height: height,
      width: width,
      borderRadius:
          borderRadius ?? BorderRadius.circular(theme.radiusCard),
    );
  }
}

/// Multi-row skeleton list for page-level loading placeholders.
class DiagnoseThatSkeletonList extends StatelessWidget {
  const DiagnoseThatSkeletonList({
    super.key,
    this.rows = 5,
    this.rowHeight = 72,
    this.spacing = 12,
  });

  final int rows;
  final double rowHeight;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final theme = context.DiagnoseThatTheme;
    return Column(
      children: [
        for (var i = 0; i < rows; i++) ...[
          if (i > 0) SizedBox(height: spacing),
          DiagnoseThatSkeleton(
            height: rowHeight,
            borderRadius: BorderRadius.circular(theme.radiusCard),
          ),
        ],
      ],
    );
  }
}
