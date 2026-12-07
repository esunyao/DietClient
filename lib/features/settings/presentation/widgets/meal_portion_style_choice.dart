import 'package:diet_ui/diet_ui.dart';
import 'package:flutter/material.dart';

import '../../../../core/presentation/ui_preferences.dart';

class MealPortionStyleChoice extends StatelessWidget {
  const MealPortionStyleChoice({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.radius,
  });
  final double radius;
  final MealPortionStyle selected;
  final ValueChanged<MealPortionStyle>? onSelect;

  @override
  Widget build(BuildContext context) => AppCard(
    radius: radius,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeading(title: '餐食分量显示方式'),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final single =
                constraints.maxWidth < 340 ||
                MediaQuery.textScalerOf(context).scale(14) >= 21;
            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final style in MealPortionStyle.values)
                  SizedBox(
                    width: single
                        ? constraints.maxWidth
                        : (constraints.maxWidth - 12) / 2,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Semantics(
                        selected: selected == style,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: selected == style
                                  ? AppColors.primary
                                  : AppColors.line,
                              width: selected == style ? 2 : 1,
                            ),
                            backgroundColor: selected == style
                                ? AppColors.greenSoft
                                : AppColors.surface,
                            foregroundColor: AppColors.primary,
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                              horizontal: 4,
                            ),
                          ),
                          onPressed: onSelect == null
                              ? null
                              : () => onSelect!(style),
                          child: Column(
                            children: [
                              SizedBox(
                                height: 48,
                                width: 84,
                                child: CustomPaint(
                                  painter: _StylePreview(style),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                style == MealPortionStyle.sheet
                                    ? '精简浮层'
                                    : '视觉餐盘',
                              ),
                              Text(
                                style == MealPortionStyle.sheet
                                    ? '逐菜打开微调'
                                    : '页内批量调整',
                                textAlign: TextAlign.center,
                              ),
                              SizedBox(
                                height: 18,
                                child: selected == style
                                    ? const Icon(Icons.check, size: 18)
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    ),
  );
}

class _StylePreview extends CustomPainter {
  const _StylePreview(this.style);
  final MealPortionStyle style;
  @override
  void paint(Canvas canvas, Size size) {
    final brush = Paint();
    void bar(double x, double y, double w, double h, Color color) =>
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h),
            Radius.circular(h / 2),
          ),
          brush..color = color,
        );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(6)),
      brush..color = AppColors.surfaceMuted,
    );
    if (style == MealPortionStyle.sheet) {
      bar(8, 8, 30, 3, AppColors.muted);
      bar(52, 6, 24, 8, AppColors.greenSoft);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(4, 20, 76, 25),
          const Radius.circular(5),
        ),
        brush..color = AppColors.surface,
      );
      bar(12, 30, 60, 3, AppColors.line);
      bar(12, 30, 36, 3, AppColors.primary);
      canvas.drawCircle(const Offset(48, 31.5), 4, brush);
    } else {
      const plate = Rect.fromLTWH(10, 5, 26, 26);
      canvas.drawOval(plate, brush..color = AppColors.line);
      canvas.drawArc(plate, -1.57, 3.9, true, brush..color = AppColors.primary);
      bar(43, 11, 28, 3, AppColors.muted);
      bar(43, 18, 20, 3, AppColors.primary);
      for (var i = 0; i < 4; i++) {
        bar(8 + i * 17, 35, 13, 6, i == 1 ? AppColors.primary : AppColors.line);
      }
    }
  }

  @override
  bool shouldRepaint(_StylePreview oldDelegate) => oldDelegate.style != style;
}
