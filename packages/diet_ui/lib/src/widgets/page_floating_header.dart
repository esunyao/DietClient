import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';
import 'glass_surface.dart';

typedef _HeaderLayout = ({
  Size expanded,
  Size compact,
  double sideWidth,
  double titleHeight,
  double compactTitleHeight,
  double detailsHeight,
});

/// 窄屏共享页头；形变由正文的实际滚动偏移驱动。
class PageFloatingHeader extends SliverPersistentHeaderDelegate {
  PageFloatingHeader({
    required BuildContext context,
    required this.title,
    required this.titleStyle,
    required this.expandedWidth,
    required this.glassMode,
    required this.reduceTransparency,
    required this.canCollapse,
    this.eyebrow,
    this.subtitle,
    this.compactEyebrow,
    this.leading,
    this.trailing,
    this.avatar,
  }) : _layout = _measure(
         context,
         title: title,
         titleStyle: titleStyle,
         width: expandedWidth,
         eyebrow: eyebrow,
         subtitle: subtitle,
         compactEyebrow: compactEyebrow,
         hasLeading: leading != null,
         hasTrailing: trailing != null,
         hasAvatar: avatar != null,
       );

  final String title;
  final TextStyle titleStyle;
  final double expandedWidth;
  final GlassMode glassMode;
  final bool reduceTransparency;
  final bool canCollapse;
  final String? eyebrow;
  final String? subtitle;
  final String? compactEyebrow;
  final Widget? leading;
  final Widget? trailing;
  final Widget? avatar;
  final _HeaderLayout _layout;

  static const _top = 8.0;
  static const _bodyGap = 18.0;
  static const _horizontalPadding = 16.0;
  static const _verticalPadding = 6.0;
  static const _slotGap = 8.0;
  static const _actionExtent = 44.0;
  static const _expandedAvatar = 36.0;
  static const _compactAvatar = 28.0;
  static const _eyebrowGap = 2.0;
  static const _subtitleGap = 6.0;
  static const _collapseDistance = 48.0;
  static const _compactTitleSize = 16.0;

  static final _caption = AppTypography.caption.copyWith(
    color: AppColors.ink,
    height: 1.2,
  );
  static final _compactEyebrowStyle = _caption.copyWith(fontSize: 14);

  static TextStyle _titleStyleAt(TextStyle style, double progress) {
    final size = style.fontSize;
    if (size == null || size <= _compactTitleSize || progress == 0) {
      return style;
    }
    return style.copyWith(
      fontSize: lerpDouble(size, _compactTitleSize, progress),
    );
  }

  @override
  double get maxExtent => _top + _layout.expanded.height + _bodyGap;

  @override
  double get minExtent =>
      _top + (canCollapse ? _layout.compact.height : _layout.expanded.height);

  static _HeaderLayout _measure(
    BuildContext context, {
    required String title,
    required TextStyle titleStyle,
    required double width,
    required bool hasLeading,
    required bool hasTrailing,
    required bool hasAvatar,
    String? eyebrow,
    String? subtitle,
    String? compactEyebrow,
  }) {
    final sideWidth = hasTrailing
        ? math.max(_actionExtent, math.min(76.0, width / 4))
        : hasLeading
        ? _actionExtent
        : 0.0;
    final sides =
        (hasLeading ? sideWidth + _slotGap : 0) + _slotInset(sideWidth);
    final expandedInsets =
        (hasLeading ? 2 * _horizontalPadding : _horizontalPadding) +
        sides +
        (hasAvatar ? _expandedAvatar + _slotGap : 0);
    final compactInsets =
        2 * _horizontalPadding +
        sides +
        (hasAvatar ? _compactAvatar + _slotGap : 0);
    final defaultStyle = DefaultTextStyle.of(context).style;
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    );
    final compactLabel = compactEyebrow ?? title;
    final compactStyle = compactEyebrow == null
        ? _titleStyleAt(titleStyle, 1)
        : _compactEyebrowStyle;

    Size measure(
      String text,
      TextStyle style, [
      double maxWidth = double.infinity,
    ]) {
      painter.text = TextSpan(text: text, style: defaultStyle.merge(style));
      painter.layout(maxWidth: math.max(1.0, maxWidth));
      return painter.size;
    }

    final titleWidth = width - expandedInsets;
    // 长标题保留整行宽度，避免收窄过程中挤出额外行。
    final wraps =
        compactEyebrow == null &&
        measure(title, titleStyle).width > width - compactInsets;
    final compactWidth = wraps
        ? width
        : math.min(
            width,
            math.max(
              100.0,
              measure(compactLabel, compactStyle).width.ceilToDouble() +
                  compactInsets,
            ),
          );
    final compactTextHeight = measure(
      compactLabel,
      compactStyle,
      compactWidth - compactInsets,
    ).height;
    final titleHeight = measure(title, titleStyle, titleWidth).height;
    final eyebrowHeight = eyebrow == null
        ? 0.0
        : measure(eyebrow, _caption, width - expandedInsets).height +
              _eyebrowGap;
    final subtitleHeight = subtitle == null
        ? 0.0
        : measure(subtitle, _caption, width - expandedInsets).height +
              _subtitleGap;
    painter.dispose();

    final compactHeight = math.max(
      _actionExtent,
      compactTextHeight + 2 * _verticalPadding,
    );
    final expandedHeight = math.max(
      math.max(56.0, compactHeight),
      titleHeight + eyebrowHeight + subtitleHeight + 2 * _verticalPadding,
    );
    return (
      expanded: Size(width, expandedHeight),
      compact: Size(compactWidth, compactHeight),
      sideWidth: sideWidth,
      titleHeight: titleHeight,
      compactTitleHeight: compactEyebrow == null
          ? compactTextHeight
          : titleHeight,
      detailsHeight: eyebrowHeight + subtitleHeight,
    );
  }

  static double _slotInset(double width) => width > 0 ? width + _slotGap : 0;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final offset = canCollapse ? shrinkOffset : 0.0;
    final progress = (offset / _collapseDistance).clamp(0.0, 1.0);
    final widthProgress = Curves.easeInOutCubic.transform(progress);
    // 字号与高度在 sliver 到达最小高度前完成过渡。
    final verticalDistance = math.min(_collapseDistance, maxExtent - minExtent);
    final verticalProgress = (offset / verticalDistance).clamp(0.0, 1.0);
    final height = lerpDouble(
      _layout.expanded.height,
      _layout.compact.height,
      verticalProgress,
    )!;
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(top: _top),
        child: _capsule(
          width: lerpDouble(
            expandedWidth,
            _layout.compact.width,
            widthProgress,
          )!,
          height: height,
          offset: offset,
          widthProgress: widthProgress,
          titleProgress: verticalProgress,
          compact: progress == 1,
          avatarSize: avatar == null
              ? 0
              : lerpDouble(_expandedAvatar, _compactAvatar, widthProgress)!,
        ),
      ),
    );
  }

  Widget _capsule({
    required double width,
    required double height,
    required double offset,
    required double widthProgress,
    required double titleProgress,
    required bool compact,
    required double avatarSize,
  }) {
    final side = _layout.sideWidth;
    final start = leading == null
        ? _horizontalPadding * widthProgress
        : _horizontalPadding + _slotInset(side);
    final end = _horizontalPadding + _slotInset(side) + _slotInset(avatarSize);
    final alignment = leading == null && compactEyebrow == null
        ? AlignmentDirectional.lerp(
            AlignmentDirectional.centerStart,
            AlignmentDirectional.center,
            widthProgress,
          )!
        : _expandedAlignment;
    return SizedBox(
      key: const ValueKey('page-floating-header-content'),
      width: width,
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (canCollapse)
            Positioned.fill(
              child: IgnorePointer(
                child: Offstage(
                  offstage: !compact,
                  child: GlassSurface(
                    radius: height / 2,
                    mode: glassMode,
                    reduceTransparency: reduceTransparency,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          PositionedDirectional(
            start: start,
            end: end,
            top: _verticalPadding,
            bottom: _verticalPadding,
            child: IgnorePointer(
              child: Semantics(
                header: true,
                label: [title, ?eyebrow, ?subtitle].join('。\n'),
                excludeSemantics: true,
                child: _titleContent(offset, height, titleProgress, alignment),
              ),
            ),
          ),
          if (leading != null) _leadingSlot(side),
          if (trailing != null) _trailingSlot(side),
          if (avatar != null)
            PositionedDirectional(
              end: _horizontalPadding + _slotInset(side),
              top: (height - avatarSize) / 2,
              width: avatarSize,
              height: avatarSize,
              child: IgnorePointer(child: FittedBox(child: avatar!)),
            ),
        ],
      ),
    );
  }

  Widget _leadingSlot(double width) => PositionedDirectional(
    start: _horizontalPadding,
    top: 0,
    bottom: 0,
    width: width,
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: SizedBox.square(dimension: _actionExtent, child: leading),
    ),
  );

  Widget _trailingSlot(double width) => PositionedDirectional(
    end: _horizontalPadding,
    top: 0,
    bottom: 0,
    width: width,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minWidth: _actionExtent,
          minHeight: _actionExtent,
        ),
        child: trailing,
      ),
    ),
  );

  AlignmentGeometry get _expandedAlignment =>
      leading == null ? AlignmentDirectional.centerStart : Alignment.center;

  TextAlign get _textAlign =>
      leading == null ? TextAlign.start : TextAlign.center;

  Widget _titleContent(
    double offset,
    double height,
    double progress,
    AlignmentGeometry alignment,
  ) {
    if (compactEyebrow == null) {
      return _fullTitle(offset, height, progress, alignment);
    }

    final fullOpacity = (1 - offset / 16).clamp(0.0, 1.0);
    final compactOpacity = ((offset - 8) / 16).clamp(0.0, 1.0);
    return Stack(
      alignment: alignment,
      fit: StackFit.expand,
      children: [
        if (fullOpacity > 0)
          Opacity(
            opacity: fullOpacity,
            child: _fullTitle(offset, height, 0, alignment),
          ),
        if (compactOpacity > 0)
          Align(
            alignment: alignment,
            child: Opacity(
              opacity: compactOpacity,
              child: Text(
                compactEyebrow!,
                style: _compactEyebrowStyle,
                textAlign: _textAlign,
              ),
            ),
          ),
      ],
    );
  }

  Widget _fullTitle(
    double offset,
    double height,
    double progress,
    AlignmentGeometry alignment,
  ) {
    final detailHeight = _layout.detailsHeight;
    final titleHeight = lerpDouble(
      _layout.titleHeight,
      _layout.compactTitleHeight,
      progress,
    )!;
    final details = detailHeight == 0
        ? 0.0
        : math.min(
            (1 - offset / 24).clamp(0.0, 1.0),
            ((height - 2 * _verticalPadding - titleHeight) / detailHeight)
                .clamp(0.0, 1.0),
          );
    return ClipRect(
      child: Align(
        alignment: alignment,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: leading == null
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            if (eyebrow != null && details > 0)
              _detail(
                eyebrow!,
                const EdgeInsets.only(bottom: _eyebrowGap),
                details,
              ),
            Flexible(
              child: Text(
                title,
                style: _titleStyleAt(titleStyle, progress),
                textAlign: _textAlign,
              ),
            ),
            if (subtitle != null && details > 0)
              _detail(
                subtitle!,
                const EdgeInsets.only(top: _subtitleGap),
                details,
              ),
          ],
        ),
      ),
    );
  }

  Widget _detail(String text, EdgeInsets padding, double progress) => ClipRect(
    child: Align(
      alignment: _expandedAlignment,
      widthFactor: 1,
      heightFactor: progress,
      child: Opacity(
        opacity: progress,
        child: Padding(
          padding: padding,
          child: Text(text, style: _caption, textAlign: _textAlign),
        ),
      ),
    ),
  );

  @override
  bool shouldRebuild(PageFloatingHeader oldDelegate) =>
      oldDelegate._layout != _layout ||
      oldDelegate.title != title ||
      oldDelegate.titleStyle != titleStyle ||
      oldDelegate.eyebrow != eyebrow ||
      oldDelegate.subtitle != subtitle ||
      oldDelegate.compactEyebrow != compactEyebrow ||
      oldDelegate.leading != leading ||
      oldDelegate.trailing != trailing ||
      oldDelegate.avatar != avatar ||
      oldDelegate.glassMode != glassMode ||
      oldDelegate.reduceTransparency != reduceTransparency ||
      oldDelegate.canCollapse != canCollapse;
}
