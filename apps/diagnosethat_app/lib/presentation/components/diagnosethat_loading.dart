import 'package:flutter/material.dart';

import '../../app/theme/diagnosethat_theme.dart';

/// Soft shimmer block used by skeleton layouts.
class DiagnoseThatLoadingBlock extends StatefulWidget {
  const DiagnoseThatLoadingBlock({
    super.key,
    this.height = 64,
    this.width,
    this.borderRadius,
  });

  final double height;
  final double? width;
  final BorderRadius? borderRadius;

  @override
  State<DiagnoseThatLoadingBlock> createState() => _DiagnoseThatLoadingBlockState();
}

class _DiagnoseThatLoadingBlockState extends State<DiagnoseThatLoadingBlock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        return Container(
          width: widget.width ?? double.infinity,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: widget.borderRadius ??
                BorderRadius.circular(DiagnoseThatTokens.radiusCard),
            gradient: LinearGradient(
              begin: Alignment(-1.2 + (t * 2.8), 0),
              end: Alignment(-0.2 + (t * 2.8), 0),
              colors: [
                DiagnoseThatTokens.surface.withValues(alpha: 0.55),
                DiagnoseThatTokens.surfaceHover.withValues(alpha: 0.75),
                DiagnoseThatTokens.surface.withValues(alpha: 0.55),
              ],
            ),
            border: Border.all(color: DiagnoseThatTokens.strokeSubtle),
          ),
        );
      },
    );
  }
}

class DiagnoseThatInlineSpinner extends StatelessWidget {
  const DiagnoseThatInlineSpinner({super.key, this.size = 18, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(
        strokeWidth: 2,
        color: color ?? DiagnoseThatTokens.accent,
      ),
    );
  }
}

/// Timeline-shaped skeleton used while the service connects or list settles.
class TimelineSkeleton extends StatelessWidget {
  const TimelineSkeleton({super.key, this.rows = 5});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        DiagnoseThatTokens.pagePadX,
        12,
        DiagnoseThatTokens.pagePadX,
        DiagnoseThatTokens.pagePadBottom,
      ),
      itemCount: rows,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 22, right: 14),
              child: DiagnoseThatLoadingBlock(
                width: 10,
                height: 10,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Expanded(
              child: DiagnoseThatLoadingBlock(
                height: index == 0 ? 88 : 76,
              ),
            ),
          ],
        );
      },
    );
  }
}
