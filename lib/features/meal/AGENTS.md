# 餐食页面导航

- [根规范](../../../AGENTS.md) / [功能导航](../AGENTS.md) / [模块概览](doc/README.md) / [展示导航](presentation/AGENTS.md)
- [饮食历史](presentation/screens/meal_history_screen.dart)：日期、餐别、关键词筛选与分页。
- [单餐详情](presentation/screens/meal_detail_screen.dart)：来源、分析状态、已知与未知营养。
- [原生餐食分量](presentation/screens/native_meal_detail_screen.dart)：精简浮层逐菜编辑、视觉餐盘批量保存；切换与换算回归见 [分量功能测试](../../../test/meal_portion_functional_test.dart)。
- [分量预览](application/portion_preview.dart)：整份营养到逐菜摄入和本餐合计的换算入口。
- [真实全屏相册](presentation/screens/native_meal_gallery_screen.dart)：按 imageId 定位、多图翻页、缩放与无栈返回。
- [修正与手工新建](presentation/screens/meal_correction_screen.dart)：编辑草稿、离开保护及内存保存。
- [展示组件](presentation/widgets/meal_widgets.dart) / [共享演示状态](../../demo/demo_store.dart) / [展示模型](../../../packages/diet_models/lib/diet_models.dart)
- [页面导航](presentation/screens/AGENTS.md) / [组件导航](presentation/widgets/AGENTS.md)：真实照片与演示边界、查询接口和聚焦回归。

本文件仅导航，规范以根 AGENTS 为准。

历史与修正的公开入口先选择真实页或私有演示页，再创建对应状态；演示修正的离开保护见 [共享表单](../../core/presentation/unsaved_form.dart)，入口隔离回归见 [entry_gateway_test.dart](../../../test/entry_gateway_test.dart)。

Android/Windows 真实入口为同目录 `native_meal_*_screen.dart`，平台开关在原页面入口；Web 保留原演示。逐菜修正载荷见 [meal_edit.dart](application/meal_edit.dart)，共享查询与可见轮询见 [nutrition](../../core/nutrition/application/nutrition_providers.dart) 和 [analysis_polling.dart](../../core/nutrition/application/analysis_polling.dart)。聚焦回归见 [meal_functional_test.dart](../../../test/meal_functional_test.dart)。

真实与演示修正页共用 [离开保护](../../core/presentation/unsaved_form.dart)；无返回栈的删除／保存与宽屏离开检查回归见 [frontend_navigation_test](../../../test/frontend_navigation_test.dart)，真实窄屏与横屏键盘见 [native_layout_test](../../../test/native_layout_test.dart)。
原餐补图与批次续传见 `application/supplement_batch.dart` 和 `presentation/widgets/meal_supplement_sheet.dart`。
主分析与估残双状态、手调建议的单菜写入入口见 `presentation/screens/native_meal_detail_screen.dart`。
