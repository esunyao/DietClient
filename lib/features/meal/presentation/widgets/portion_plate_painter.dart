import 'dart:math' as math;

import 'package:diet_ui/diet_ui.dart';
import 'package:flutter/material.dart';

class PortionPlatePainter extends CustomPainter {
  const PortionPlatePainter(this.ratio, this.ai);
  final double ratio;
  final double? ai;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 5;
    final disk = Rect.fromCircle(center: c, radius: r);
    final brush = Paint()..color = AppColors.surfaceMuted;
    canvas.drawCircle(c, r, brush);
    canvas.drawArc(
      disk,
      -math.pi / 2,
      math.pi * 2 * ratio.clamp(0, 1),
      true,
      brush..color = AppColors.primary.withValues(alpha: .24),
    );
    if (ratio > 0) {
      canvas.drawArc(
        disk,
        -math.pi / 2,
        math.pi * 2 * ratio.clamp(0, 1),
        ratio < 1,
        brush
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..color = AppColors.primary,
      );
    }
    brush
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = AppColors.line;
    canvas.drawCircle(c, r, brush);
    if (ratio > 1) {
      canvas.drawArc(
        disk.inflate(3),
        -math.pi / 2,
        math.pi * (ratio - 1),
        false,
        brush
          ..strokeWidth = 3
          ..color = AppColors.primary,
      );
    }
    if (ai != null) {
      final end = 2 * math.pi * ai!;
      for (double a = 0; a < end; a += .28) {
        canvas.drawArc(
          disk.deflate(4),
          a - math.pi / 2,
          math.min(.15, end - a),
          false,
          brush
            ..strokeWidth = 2
            ..color = AppColors.amberInk,
        );
      }
    }
    canvas.drawCircle(
      c,
      r * .6,
      brush
        ..style = PaintingStyle.fill
        ..color = AppColors.surface,
    );
  }

  @override
  bool shouldRepaint(PortionPlatePainter old) =>
      old.ratio != ratio || old.ai != ai;
}
