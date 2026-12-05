# PolyVela

PolyVela 是一个 Godot 4 编辑器插件，用于从透明纹理预览 Polygon2D 素材的轮廓。项目从 Polygon Workshop / PolyKit 迁移而来，当前使用 Godot 4.7.2。

## 当前状态

插件支持透明度遮罩、连通区域识别、轮廓提取、边缘留白、简化和四种采样模式；生成预览在后台执行，提供覆盖率、侵入和双向采样偏差检查。编辑器界面支持中文和英文。

通过验证且兼容的未蒙皮 Polygon2D 可以应用轮廓，操作接入 Godot Undo/Redo。已绑定骨骼的节点禁止直接覆盖；满足兼容条件时可以新建未蒙皮节点。复杂 UV、拓扑、场景动画和过期预览仍会拒绝写入。真实鼠标、触控板及场景切换的完整 GUI 验收尚未完成，建议先在场景副本中使用。

## 安装与使用

1. 将 `addons/polyvela/` 完整复制到目标 Godot 项目的 `addons/` 下。
2. 在 **项目 → 项目设置 → 插件** 中启用 **PolyVela**。
3. 选择 `Polygon2D`。如果尚未指定纹理，可在 PolyVela 面板或编辑窗口中选择纹理；此更改支持撤销。
4. 在 PolyVela 面板中选择生成方式、边缘留白和顶点间距，然后生成预览。已有轮廓会尝试匹配组件；空轮廓需要点击“高级选项”并在工作区中选择目标组件。验证通过后即可应用，也可在工作区调整更多参数。
5. 应用使用 Godot 的撤销/重做并保留写入检查；更多菜单提供诊断导出。本项目的测试场景是 `tests/fixtures/gbot_fixture.tscn`。

工作区支持滚轮缩放、中键或空格加左键平移，以及 Godot 提供的触控板缩放和平移事件。顶部可输入缩放百分比；“显示选项”菜单集中管理轮廓图层和实时预览。坐标显示在工作区左下角。触控板效果需在实际 macOS 设备上验证。

## 示例素材与许可

`tests/fixtures/gBot_pieces.png` 是用户提供的 GBot 图片，与 Godot 文档中的原图 SHA-256 一致。GBot 角色由 Andreas Esau 创作，使用 MIT 许可证；作者声明、许可全文与来源见 `tests/fixtures/GBOT_LICENSE.md`。此声明只覆盖该素材，不自动为整个 PolyVela 项目授予许可。

测试夹具中的多边形和骨骼是为了本项目测试构造的，并非完整角色绑定。真实素材的透明孔洞可由外轮廓和原始纹理透明度显示；如果孔内包含其他不透明组件，或留白触及其他组件，验证仍会拒绝。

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
python3 tests/test_editor_apply_ui.py
"$GODOT" --headless --path . --script res://tests/test_apply_ui.gd
"$GODOT" --headless --path . --script res://tests/regression_gbot.gd
```

生成的测试结果写入 `tests/output/`；该目录已加入 Git 忽略规则，历史上已跟踪的旧输出需在提交迁移时记录删除后，忽略规则才会完全生效。旧 NearArm 素材和历史输出在迁移时另行备份，不作为当前插件资源或 gBot 测试基线。

## 已知限制

- 轮廓偏差通过边采样与点到线段距离估计；几何采样上界不构成任意浮点误差的严格证明。
- 会触及其他组件的留白，以及包围其他不透明组件的轮廓，会被拒绝；透明边缘及纹理过滤的所有视觉结果不由像素中心覆盖率保证。
- 已蒙皮节点不能直接覆盖，复杂 UV、非默认纹理映射及其他不兼容数据会被保守拒绝。
- 完整的真实 GUI 写入、Undo/Redo、浅色主题和 macOS 触控板验收尚未完成。
