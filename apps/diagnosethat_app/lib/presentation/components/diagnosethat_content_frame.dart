import 'package:flutter/material.dart';

import '../../app/theme/diagnosethat_theme.dart';

/// Centers page content and caps width on ultrawide displays.
class DiagnoseThatContentFrame extends StatelessWidget {
  const DiagnoseThatContentFrame({
    super.key,
    required this.child,
    this.maxWidth = DiagnoseThatTokens.contentMaxWidth,
  });

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth.clamp(0, maxWidth).toDouble()
            : maxWidth;
        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: width,
            child: child,
          ),
        );
      },
    );
  }
}
