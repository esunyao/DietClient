# 设置导航

[根规范](../../../AGENTS.md) · [上级](../AGENTS.md) · [说明](doc/README.md) · [展示导航](presentation/AGENTS.md)

入口：[settings_screen.dart](presentation/screens/settings_screen.dart)，业务协调：[settings_manager.dart](application/settings_manager.dart)，历史布局选择与 Flutter 小样见 [meal_history_layout_choice.dart](presentation/widgets/meal_history_layout_choice.dart)，有界玻璃示例见 [glass_choice.dart](presentation/widgets/glass_choice.dart)。外观状态见 [core](../../core/AGENTS.md)，真实模式、隐私见 [display_state](../../core/presentation/display_state.dart)，演示重置见 [demo](../../demo/AGENTS.md)，玻璃绘制见 [diet_ui](../../../packages/diet_ui/AGENTS.md)。

预览使用有界的实体插画背景和独立镜片；Windows 后端由共享 GlassBackdrop 承载。[聚焦回归](../../../test/glass_backdrop_test.dart)。

Android/Windows 外观持久化入口：[ui_preferences.dart](../../core/presentation/ui_preferences.dart)；真实重置只恢复外观（含紧凑历史列表与精简分量浮层）。[分量选择](presentation/widgets/meal_portion_style_choice.dart) · [偏好回归](../../../test/preferences_functional_test.dart)。

真实模式和遮罩来自 [display_state](../../core/presentation/display_state.dart)，与 Web 预览的 demo 状态独立；回归见 [display_state_test](../../../test/display_state_test.dart)。
