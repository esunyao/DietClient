import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_layout.dart';
import '../theme/app_typography.dart';
import 'glass_surface.dart';
import 'page_floating_header.dart';

/// 向设计系统内部页面传递导航覆盖量与回退能力，不引入应用路由。
class AppPageScope extends InheritedWidget {
  const AppPageScope({
    super.key,
    required super.child,
    required this.onBackFallback,
    this.onLogout,
    this.bottomInset = 0,
    this.topInset = 0,
    this.uiPreview = false,
    this.glassMode = GlassMode.standard,
    this.reduceTransparency = false,
  });
  final VoidCallback onBackFallback;
  final VoidCallback? onLogout;
  final double bottomInset;
  final double topInset;
  final bool uiPreview;
  final GlassMode glassMode;
  final bool reduceTransparency;

  /// 读取当前构建树上最近的 [AppPageScope]。
  static AppPageScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppPageScope>();
  @override
  bool updateShouldNotify(AppPageScope oldWidget) =>
      oldWidget.uiPreview != uiPreview ||
      oldWidget.bottomInset != bottomInset ||
      oldWidget.topInset != topInset ||
      oldWidget.glassMode != glassMode ||
      oldWidget.reduceTransparency != reduceTransparency ||
      oldWidget.onLogout != onLogout ||
      oldWidget.onBackFallback != onBackFallback;
}

/// 标准业务页面骨架，统一装配窄屏胶囊、正文、安全区和底部操作。
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.title,
    this.subtitle,
    this.eyebrow,
    this.compactEyebrow,
    this.demoLabel,
    required this.children,
    this.trailing,
    this.headerAvatar,
    this.showBack = false,
    this.footer,
    this.titleStyle,
    this.mobileGutter,
  });
  final String title;
  final TextStyle? titleStyle;
  final double? mobileGutter;
  final String? subtitle;
  final String? eyebrow;

  /// 窄屏胶囊的可选收起文案，缺省时继续显示标题。
  final String? compactEyebrow;
  final String? demoLabel;
  final List<Widget> children;
  final Widget? trailing;

  /// 可随胶囊缩放的装饰头像；交互控件使用 [trailing]。
  final Widget? headerAvatar;
  final bool showBack;
  final Widget? footer;

  Future<void> _handleBackPressed(BuildContext context) async {
    final popped = await Navigator.of(context).maybePop();
    if (!popped && context.mounted) {
      AppPageScope.of(context)?.onBackFallback();
    }
  }

  Widget _backButton(BuildContext context) => IconButton(
    tooltip: '返回',
    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
    onPressed: () => _handleBackPressed(context),
    icon: const Icon(Icons.arrow_back),
  );

  Widget _wideTitleBlock() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (eyebrow != null) ...[
        Text(eyebrow!, style: AppTypography.caption),
        const SizedBox(height: 4),
      ],
      Text(
        title,
        textAlign: TextAlign.start,
        style:
            titleStyle ??
            AppTypography.pageTitle.copyWith(fontWeight: FontWeight.w600),
      ),
      if (subtitle != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            subtitle!,
            style: AppTypography.body.copyWith(color: AppColors.muted),
          ),
        ),
    ],
  );

  Widget _wideHeader(BuildContext context, double gutter) => Padding(
    padding: EdgeInsets.fromLTRB(gutter, 32, gutter, 20),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showBack) ...[_backButton(context), const SizedBox(width: 8)],
        Expanded(child: _wideTitleBlock()),
        if (demoLabel != null || trailing != null || headerAvatar != null)
          Padding(
            padding: const EdgeInsets.only(left: 24, top: 4),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (demoLabel != null)
                    Text(
                      demoLabel!,
                      textAlign: TextAlign.right,
                      style: AppTypography.caption,
                    ),
                  if (demoLabel != null &&
                      (trailing != null || headerAvatar != null))
                    const SizedBox(height: 8),
                  ?trailing,
                  ?headerAvatar,
                ],
              ),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.canvas,
    body: SafeArea(
      bottom: footer != null,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppLayout.maxPageWidth),
          child: LayoutBuilder(builder: _buildLayout),
        ),
      ),
    ),
  );

  Widget _buildLayout(BuildContext context, BoxConstraints constraints) {
    final scope = AppPageScope.of(context);
    final wide = constraints.maxWidth >= AppLayout.navigationBreakpoint;
    final gutter = !wide && mobileGutter != null
        ? mobileGutter!
        : AppLayout.pageGutter(constraints.maxWidth);
    final topInset = scope?.topInset ?? 0;
    final short =
        constraints.maxHeight - topInset <
        MediaQuery.textScalerOf(context).scale(300);
    final systemBottom = MediaQuery.paddingOf(context).bottom;
    final bottomInset = scope?.bottomInset ?? 0;
    final wideHeader = wide ? _wideHeader(context, gutter) : null;
    final canCollapse = !short && !MediaQuery.disableAnimationsOf(context);
    final headerSliver = wide
        ? SliverToBoxAdapter(child: short ? wideHeader : null)
        : SliverPersistentHeader(
            pinned: canCollapse,
            delegate: _floatingHeader(
              context,
              scope,
              constraints.maxWidth - 2 * gutter,
              canCollapse: canCollapse,
            ),
          );
    final footerWidget = footer == null
        ? null
        : Container(
            padding: EdgeInsets.fromLTRB(
              short ? 0 : gutter,
              12,
              short ? 0 : gutter,
              16 + bottomInset,
            ),
            decoration: const BoxDecoration(
              color: AppColors.canvas,
              border: Border(top: BorderSide(color: AppColors.line)),
            ),
            child: footer,
          );
    final bodyPadding = EdgeInsets.fromLTRB(
      gutter,
      0,
      gutter,
      footer == null ? 24 + systemBottom + bottomInset : 24,
    );
    final body = <Widget>[
      // 演示说明占用固定槽位，布局变化不改变正文子项索引。
      if (!wide && demoLabel != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text(demoLabel!, style: AppTypography.small),
        )
      else
        const SizedBox.shrink(),
      for (var i = 0; i < children.length; i++) ...[
        children[i],
        if (i < children.length - 1)
          const SizedBox(height: AppLayout.sectionGap),
      ],
      if (short && footerWidget != null) footerWidget,
    ];
    return Padding(
      padding: EdgeInsets.only(top: topInset),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 高度模式切换时保留外层槽位，避免连带重建正文视口。
          SizedBox(child: short ? null : wideHeader),
          Expanded(
            child: CustomScrollView(
              key: PageStorageKey(title),
              semanticChildCount: body.length,
              physics: wide ? null : const ClampingScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                headerSliver,
                SliverPadding(
                  padding: bodyPadding,
                  sliver: SliverList.list(children: body),
                ),
              ],
            ),
          ),
          if (!short && footerWidget != null) footerWidget,
        ],
      ),
    );
  }

  PageFloatingHeader _floatingHeader(
    BuildContext context,
    AppPageScope? scope,
    double width, {
    required bool canCollapse,
  }) => PageFloatingHeader(
    context: context,
    title: title,
    titleStyle: compactEyebrow != null
        ? AppTypography.pageTitle.copyWith(fontSize: 22, height: 1.15)
        : titleStyle ??
              (showBack
                  ? AppTypography.secondaryTitle
                  : AppTypography.pageTitle),
    eyebrow: eyebrow,
    subtitle: subtitle,
    compactEyebrow: compactEyebrow,
    leading: showBack ? _backButton(context) : null,
    trailing: trailing,
    avatar: headerAvatar,
    expandedWidth: width,
    glassMode: scope?.glassMode ?? GlassMode.standard,
    reduceTransparency: scope?.reduceTransparency ?? false,
    canCollapse: canCollapse,
  );
}
