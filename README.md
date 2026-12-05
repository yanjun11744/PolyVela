# PolyVela

PolyVela 是一个 Godot 4 编辑器插件，用于从透明纹理预览 Polygon2D 素材的轮廓。项目从 Polygon Workshop / PolyKit 迁移而来，当前使用 Godot 4.7.2。

## 当前状态

插件支持透明度遮罩、连通区域识别、轮廓提取、边缘留白、简化和四种采样模式；生成预览在后台执行，提供覆盖率、侵入和双向采样偏差检查。编辑器界面支持中文和英文。

**场景写入仍未开放。** 现有写入适配器与 Undo/Redo 只经过隔离测试；真实编辑器交互、安全验收完成前，应用和新建按钮保持锁定。不要将本插件用于覆盖已有蒙皮或动画数据。

## 安装与使用

1. 将 `addons/polyvela/` 完整复制到目标 Godot 项目的 `addons/` 下。
2. 在 **项目 → 项目设置 → 插件** 中启用 **PolyVela**。
3. 选择 `Polygon2D`，在 PolyVela 面板中点击“编辑轮廓”。本项目的测试场景是 `tests/fixtures/gbot_fixture.tscn`，可选择 `GBotBody_Skinned`。
4. 点击纹理中的组件或使用“匹配现有轮廓”，调整参数并查看预览；Dock 可直接调整生成方式和边缘留白。可通过“更多”导出诊断数据。

工作区支持滚轮缩放、中键或空格加左键平移，以及 Godot 提供的触控板缩放和平移事件。触控板效果需在实际 macOS 设备上验证。

## 示例素材与许可

`tests/fixtures/gBot_pieces.png` 是用户提供的 GBot 图片，与 Godot 文档中的原图 SHA-256 一致。GBot 角色由 Andreas Esau 创作，使用 MIT 许可证；作者声明、许可全文与来源见 `tests/fixtures/GBOT_LICENSE.md`。此声明只覆盖该素材，不自动为整个 PolyVela 项目授予许可。

测试夹具中的多边形和骨骼是为了本项目测试构造的，并非完整角色绑定。真实素材中部分连通区域可能包含不支持的孔洞，或者留白会触及其他区域，插件会报告验证失败而不是强行生成。

## 测试

```sh
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
"$GODOT" --headless --editor --path . --quit
"$GODOT" --headless --path . --script res://tests/run_tests.gd
"$GODOT" --headless --path . --script res://tests/test_preview_worker.gd
"$GODOT" --headless --path . --script res://tests/test_localized_ui.gd
"$GODOT" --headless --path . --script res://tests/test_write_transactions.gd
python3 tests/test_preview_protection.py
python3 tests/test_portability.py
python3 tests/test_editor_undo.py
"$GODOT" --headless --path . --script res://tests/regression_gbot.gd
```

生成的测试结果写入 `tests/output/`；该目录已加入 Git 忽略规则，历史上已跟踪的旧输出需在提交迁移时记录删除后，忽略规则才会完全生效。旧 NearArm 素材和历史输出在迁移时另行备份，不作为当前插件资源或 gBot 测试基线。

## 已知限制

- 轮廓偏差通过边采样与点到线段距离估计；几何采样上界不构成任意浮点误差的严格证明。
- 有孔洞的组件和会触及其他组件的留白可能无法通过验证；透明边缘及纹理过滤的所有视觉结果不由像素中心覆盖率保证。
- 已蒙皮节点不能直接覆盖，复杂 UV、非默认纹理映射及其他不兼容数据会被保守拒绝。
- 完整的真实 GUI 写入、Undo/Redo、浅色主题和 macOS 触控板验收尚未完成。
