# 第四阶段验证记录

Godot 4.7.2；本阶段为只读预览，Apply 禁用。

## NearArm 测试夹具

| 模式 | 实际模式 | 顶点数 | 耗时 ms | 状态 |
|---|---|---:|---:|---|
| preserve | preserve | 44 | 1724 | PREVIEW_VALID |
| uniform | uniform | 62 | 1673 | PREVIEW_VALID |
| adaptive | adaptive | 50 | 942 | PREVIEW_VALID |
| auto | adaptive | 50 | 3275 | PREVIEW_VALID |

Component 3：0.25 px 标量采样，观测 2.498745 px，几何采样上界 2.623745 px，限值 3 px。0.01 px 工程余量不是严格浮点误差界。
实测数值表示：标量 delta=9.31322574615479e-10，Vector2 delta=0.0，PackedVector2Array delta=0.0。

## 测试结果

- 核心测试：92 项断言通过。
- 编辑器适配和模拟窗口交互：41 项断言，0 项失败。
- 临时独立项目插件启停：{'disabled': True, 'dock_count': 1, 'initial': True, 'reenabled': True, 'repeated': True}。
- 测试前后外部原图、外部角色场景和本项目夹具 SHA-256 一致：True。

预览计算运行于主线程，耗时为单次测量；缓存复用断言通过，但上述数字包含首次及后续调用，不能直接视为性能基准。

真实 GUI 中观察到 Dock 识别蒙皮节点、打开 Workshop 并显示原图及原轮廓；自动化继续交互时窗口句柄不可用，未完成真实鼠标滚轮、平移、选择和导出的人工作业验收，未保存实际编辑器窗口截图。`editor_export_3.png` 是算法导出的贴图轮廓 PNG，不是编辑器截图。

当前没有未覆盖像素逐点图层、手动锁定顶点 UI 或后台计算；结果仅供预览，未实现安全写入和 Undo/Redo。
