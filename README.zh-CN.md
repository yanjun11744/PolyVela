<h1 align="center">PolyVela</h1>

<p align="center"><strong>在 Godot 编辑器中，将透明贴图转换为可编辑的 Polygon2D 轮廓。</strong></p>

<p align="center">
  <a href="https://github.com/yanjun11744/PolyVela/releases/tag/v0.5.0"><img alt="发行版：0.5.0 预览版" src="https://img.shields.io/badge/release-0.5.0%20preview-5865F2?style=flat-square"></a>
  <img alt="已测试：Godot 4.7.2" src="https://img.shields.io/badge/tested%20with-Godot%204.7.2-478CBF?style=flat-square&amp;logo=godotengine&amp;logoColor=white">
  <a href="LICENSE"><img alt="许可证：MIT" src="https://img.shields.io/badge/license-MIT-3DA639?style=flat-square"></a>
  <img alt="语言：英语和中文" src="https://img.shields.io/badge/languages-English%20%7C%20%E4%B8%AD%E6%96%87-6C757D?style=flat-square">
</p>

PolyVela 可以识别贴图中的独立组件，生成和验证轮廓，并通过 Godot 撤销/重做安全应用。使用侧边面板快速处理，也可以打开可视化工作区进行更细致的调整。

[English](README.md) · [下载发行版](https://github.com/yanjun11744/PolyVela/releases) · [报告问题](https://github.com/yanjun11744/PolyVela/issues)

> [!IMPORTANT]
> **早期预览版 · Godot 4.7.2**
>
> 写入前会执行安全检查，但不同平台和编辑器配置下的完整交互验收尚未完成，建议先在场景副本中试用。

## 功能

- 根据透明度识别独立组件，从贴图或图集中提取轮廓。
- 提供自动、保持形状、均匀和自适应模式，可调整边缘留白及顶点间距。
- 在工作区查看原始轮廓、生成结果、顶点和验证状态。
- 侧边面板支持选择纹理、调整基本参数、生成预览及应用兼容结果。
- 写入前检查像素覆盖、其他组件侵入、几何有效性、预览是否过期及场景兼容性，操作接入 Godot 撤销/重做。
- 支持中英文界面、缩放输入、选择工具与 Godot 触控板手势。

## 界面预览

### 选择贴图组件

在 PolyVela 侧边面板中通过缩略图列表选择组件。

![PolyVela 侧边面板中的组件缩略图列表](docs/images/component-selection.png)

### 应用轮廓

直接在侧边面板生成并应用轮廓。

![在 Godot 中应用到 Polygon2D 的轮廓](docs/images/contour-applied.png)

## 安装

1. 在 [Releases](https://github.com/yanjun11744/PolyVela/releases) 下载插件 ZIP，解压到目标 Godot 项目，确保存在 `res://addons/polyvela/plugin.cfg`。
2. 在 Godot 的 **项目 → 项目设置 → 插件** 中启用 **PolyVela**。
3. 选择一个 `Polygon2D` 节点，使用 PolyVela 侧边面板。

> [!NOTE]
> Godot 编辑器插件需要**按项目安装**。当前版本使用 **Godot 4.7.2** 开发和测试，尚未确认其他版本的兼容性。

## 快速开始

1. 选择 `Polygon2D`；没有纹理时，可在 PolyVela 面板中选择纹理，此操作支持撤销。
2. 设置生成方式、边缘留白和顶点间距，点击“生成预览”。
3. 已有轮廓会尝试自动匹配组件；空轮廓或匹配不明确时，可通过侧边面板或工作区中的缩略图选择目标组件。
4. 检查预览，通过验证后应用；可使用 Godot 撤销/重做恢复或重做修改。

工作区支持滚轮缩放、中键或空格加拖动平移；顶部工具栏提供缩放比例输入、适应纹理、适应选区、显示选项和语言切换。诊断信息及导出功能位于工作区。

当前开发分支（尚未包含在 v0.5.0 中）默认使用严格检查，所有其他不透明区域都会受到保护。若贴图中有微小孤立噪点，可在“更多选项”中主动勾选“忽略小型独立区域”；小于“最小组件面积”的其他区域将不再阻止轮廓覆盖。预览会显示忽略的区域数、像素数及落入轮廓的像素数。小区域也可能是有效素材，应用前请检查；取消勾选或将最小面积设为 1 可恢复严格检查。

`dev` 分支的“更多选项”包含实验性的“预览内部网格”。它在后台生成并显示三角形和内部顶点，支持调整间距，并报告最小角度。通过验证后，可将顶点、UV 和拓扑作为一次可撤销操作写入场景；密集轮廓细节附近仍可能出现过小角度，用于变形前请检查提示和结果。

启用网格预览后，可以勾选“在骨骼关节附近加密”，按照所选 `Polygon2D` 指定的 `Skeleton2D` 和影响半径增加局部顶点。位置取编辑器**当前姿势**，并非静止姿势；骨骼姿势变化后预览会失效。对绑定骨骼的节点，插件按顶点到骨骼线段的距离自动重算权重，每个顶点最多受四根骨骼影响；可选择骨骼查看蓝色（零）到红色（一）的权重。“骨骼影响半径”（默认 80 px）限制影响距离；若顶点超出所有骨骼的半径，则分配给最近的骨骼，预览会报告数量。“应用”修改原节点，“新建多边形”保留原节点，两者均支持撤销。距离算法不保证适合所有骨架，请测试变形并手动调整权重。此实验流程仅支持默认纹理变换及与顶点一致的 UV。

## 安全与已知限制

- 对绑定骨骼的节点应用时会以自动生成的权重替换原权重，撤销可恢复原顶点和权重。解除绑定后可直接覆盖并保留历史权重，但旧权重可能与新顶点不再对应。
- 自定义 UV、无效拓扑、不兼容纹理变换、动画依赖及过期预览会被保守拒绝；兼容的已有拓扑可以覆盖并通过撤销恢复。检查不覆盖所有可能的项目配置。
- 轮廓偏差使用双向边采样和点到线段距离估算；采样上界不是覆盖所有浮点误差的严格证明。
- 像素中心覆盖不保证透明边缘和纹理过滤下的所有视觉效果；留白触及其他组件时会被拒绝。
- 已执行针对性的编辑器测试，场景切换、浅色主题和 macOS 触控板仍需完整人工验收。

## 开发与测试

将仓库作为 Godot 项目打开，GBot 测试场景为 `tests/fixtures/gbot_fixture.tscn`。测试命令见 [英文 README](README.md#development-and-testing)，输出保存在 `tests/output/`。

本机开发可将测试项目的 `addons/polyvela` 指向本仓库插件目录的相对符号链接；切换前应保存原副本。符号链接依赖两项目间的相对位置，不适合作为独立分发方式；发布或复制项目时应改用包含实际文件的 ZIP 安装包。

## 许可与致谢

PolyVela 使用 [MIT 许可证](LICENSE)。GBot 测试素材由 Andreas Esau 创作，独立的 MIT 署名与来源见 [GBOT_LICENSE.md](tests/fixtures/GBOT_LICENSE.md)；该素材不包含在插件 ZIP 中。
