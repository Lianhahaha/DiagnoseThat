import 'package:flutter/material.dart';

import '../../app/theme/diagnosethat_theme.dart';
import 'diagnosethat_metric_row.dart';

/// Titled group of [DiagnoseThatMetricRow]s. Renders nothing when [rows] is empty.
class DiagnoseThatMetricSection extends StatelessWidget {
  const DiagnoseThatMetricSection({
    super.key,
    this.title,
    required this.rows,
    this.compact = false,
  });

  final String? title;
  final List<DiagnoseThatMetricRow> rows;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final theme = context.DiagnoseThatTheme;
    final textTheme = Theme.of(context).textTheme;
    final hasTitle = title != null && title!.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasTitle) ...[
          Text(
            title!.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSmall?.copyWith(
              color: theme.textTertiary,
              letterSpacing: 0.7,
              fontWeight: FontWeight.w600,
              fontSize: compact ? 10 : null,
            ),
          ),
          SizedBox(height: compact ? 6 : theme.spaceSm),
        ],
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) SizedBox(height: compact ? 6 : 10),
          rows[i],
        ],
      ],
    );
  }
}
