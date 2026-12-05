# Polygon Workshop — 核心算法原型

Godot 4.7.2 / GDScript 项目，包含可启用的只读编辑器插件和独立核心算法。不会写入 Polygon2D、场景或源 PNG。

## 接口

- `alpha_mask.gd`: `make(image, threshold)`，读取透明度，阈值默认由管线提供。
- `connected_components.gd`: `find(mask, minimum_area)` 以四连通识别区域；每个字典包含 id、pixel_count、bounds、centroid、mask、pixels。`at_point` 命中区域或返回 -1；`in_rect` 按实际重叠像素降序返回所有候选，选区只用于定位，不裁切素材。
- `contour_pipeline.gd`: `analyze(image, threshold = 0.08, minimum_area = 1)` 生成可复用分析结果；`generate(analysis, id, padding = 3, tolerance = 1.5, max_edge = 15.0)` 生成原始、外扩及细分轮廓和验证统计。`valid == false` 时不得应用。坐标是原始纹理像素坐标，输出为 `PackedVector2Array`，顺序按纹理坐标正面积，起点为最上方、最左侧顶点。轮廓不重复保存首尾。
- `contour_resampler.gd`: `subdivide(polygon, max_length)` 对闭合边逐边线性细分，保留所有原始顶点及形状。
- `contour_validator.gd`: `validate(polygon, texture_size, target_pixels, other_pixels, threshold)` 检查几何、像素中心覆盖、侵入和边长统计。

管线使用 `Image`、`BitMap.create_from_image_alpha`、`BitMap.grow_mask`、`BitMap.opaque_to_polygons` 和 `Geometry2D`。发生相邻区域外扩冲突、孔洞或多轮廓时返回错误；简化后如检查失败，则回退未简化轮廓重新验证。低于最小区域面积的组件仍参与冲突检查。分析结果可用于重复调整 padding 与采样，但目前尚无轮廓阶段缓存。

覆盖率按 alpha 严格大于阈值的目标像素的中心点计算；不保证低于阈值的半透明边缘及纹理过滤效果。外扩使用离散像素遮罩且受纹理边界裁切。第二阶段另提供闭环等距及基于局部误差的自适应采样；无法保证严格等距、最短边长和轮廓误差同时满足。大图上的遮罩和组件保存完整像素，内存与运算开销尚未优化。

## 运行测试

```sh
/Applications/Godot.app/Contents/MacOS/Godot --headless --path '/Users/yanjun/文档/godot/PolygonWorkshop' --script res://tests/run_tests.gd
```

Headless 回归脚本接受 PNG 文件、纹理像素点和输出 JSON 路径：

```sh
/Applications/Godot.app/Contents/MacOS/Godot --headless --path '/Users/yanjun/文档/godot/PolygonWorkshop' --script res://tests/real_asset.gd -- '/path/to/image.png' 180 700 '/tmp/report.json'
```

## 已执行的真实素材回归

只读 `PaperStudio/PaperAssets/Godot/asset-workshop-2/assets/subcomponent.png`，1024×1536，选择点 (180, 700)，threshold 0.08，padding 3，tolerance 1.5，max edge 15。找到 7 个组件；选中的组件包含 33918 个有效像素。提取原始轮廓 670 顶点，外扩轮廓 686 顶点，最终 107 顶点；最大边长 14.799 px，平均 8.523 px，目标像素中心覆盖 100%，未发现其他组件侵入。单次运行约 3.15 秒，不是性能基准。场景中 NearArm 原始轮廓为 37 顶点，已存在骨骼权重；未修改原场景。`tests/near_arm_report.json` 包含数组与统计，包含本机素材绝对路径。输出图红线为原场景轮廓，蓝线为生成轮廓。

## 尚未完成

现有轮廓匹配、严格 Hausdorff 距离及完整局部修复策略；可复用的场景读取；安全应用与 Undo/Redo；更全面的真实图片和自动化测试。下一步先补齐误差与边界测试、降低大图开销，再增加只读编辑器预览，最后实现带兼容性检查和原生撤销事务的安全应用。


## 第二阶段接口与限制

- `contour_resampler.gd`: `uniform(poly, spacing, count, protected)` 按闭环累计弧长采样；`adaptive(poly, min_spacing, target_spacing, max_spacing, sensitivity, max_error, protected)` 以误差约束简化并细分；`simplify` 和 `important_corners` 分别支持受保护位置和弧长窗口转角识别。保护项以源顶点坐标表示，源数组不含该点时拒绝，避免索引漂移。
- `contour_deviation.gd`: `measure(reference, candidate, spacing)` 双向采样闭环边，计算样本到另一轮廓线段的最近距离；`maximum` 为近似值，真实双向最大距离不超过 `maximum + spacing/2`。`mean` 为双向采样点均值，不是精确连续积分均值。
- `contour_quality.gd`: `generate(reference, size, target_pixels, foreign_pixels, mode, options)` 支持 `original`、`preserve`、`uniform`、`adaptive`，输出验证统计、耗时和多边形。支持 `protected`、`auto_corners`、`spacing`、`count`、`max_error`、`deviation_spacing` 和 `repair`。候选不满足覆盖、侵入、几何或偏差上界时返回无效。局部修复最多尝试插入 16 个偏离最大的参考顶点，每次重新验证；无法修复时仍返回无效。
- `contour_validator.gd` 新增中位数、标准差、变异系数、短长边数量和外部像素数；原字段名称仍保留。默认短边界 5 px、长边界 30 px，仅报告，不强制满足。像素中心判断先过滤轮廓包围盒。

自适应采样的曲率信息通过简化过程的多点线段偏差体现，并非完整的显式曲率优化；`min_spacing` 目前用于参数检查和短边统计，不强行删除安全或保护点。均匀采样不能同时保证固定数量、完全均匀与安全覆盖；调用者必须检查结果。自动转角检测在圆滑或像素阶梯轮廓上仍需更多校准。局部修复不是全局最优求解，也不会修复仅由偏差限制导致的失败。

## 第二阶段回归与输出

所有新输出位于 `tests/output/`。`scan_real.gd` 执行 5×5×6×4 = 600 组 NearArm 扫描，逐候选验证覆盖、侵入、自交和双向近似偏差；扫描使用偏差上限 3 px、采样间距 2 px，并以采样最大值加 1 px 上界决定是否通过。扫描阶段不启用局部修复，以便比较各模式原始质量；局部修复由自动化测试单独覆盖。`regression_quality.gd` 对所有组件执行独立回归；`benchmark.gd` 记录阶段耗时；`render_scan.gd` 生成使用真实贴图的六种视图，颜色：蓝色普通边、黄色短于 5 px、红色长于 30 px、白点为顶点、洋红色为未覆盖的目标像素。可加 `--indices` 或 `--lengths` 显示标记。显示标签可能重叠，尤其是密集参考轮廓。

测试报告含输入素材绝对路径。扫描输出中的 `original` 是以当前容差简化后的输入轮廓，不是原场景手工绘制的轮廓。测试生成图像中的 `manual` 才是场景原始轮廓。相同参数并不适合所有素材，需针对每个组件独立验证。上述为第二阶段基线；当前已增加只读编辑器 UI，仍无 Polygon2D 写入、Undo/Redo、蒙皮或网格生成。

运行示例（将路径替换为实际素材）：

```sh
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
PROJECT='/Users/yanjun/文档/godot/PolygonWorkshop'
IMAGE='/Users/yanjun/文档/PaperStudio/PaperAssets/Godot/asset-workshop-2/assets/subcomponent.png'
"$GODOT" --headless --path "$PROJECT" --script res://tests/scan_real.gd -- "$IMAGE" "$PROJECT/tests/output/scan.json"
"$GODOT" --headless --path "$PROJECT" --script res://tests/regression_quality.gd -- "$IMAGE" "$PROJECT/tests/output/regression.json"
"$GODOT" --headless --path "$PROJECT" --script res://tests/benchmark.gd -- "$IMAGE" "$PROJECT/tests/output/timings.json"
"$GODOT" --headless --path "$PROJECT" --script res://tests/render_scan.gd -- "$PROJECT/tests/output/scan.json" "$PROJECT/tests/near_arm_report.json" "$PROJECT/tests/output" --indices --lengths
```

## 第三阶段：安全参考、修复及 AUTO

`contour_reference.prepare(analysis, component_id, padding)` 在局部遮罩中完成外扩，恢复纹理坐标后检查参考轮廓、目标覆盖及邻近像素；参考不安全时停止采样。孔洞和多轮廓仍被拒绝。原 `contour_pipeline.generate` 与 `contour_quality.generate` 也会在采样前验证参考。

`contour_validator` 的像素中心测试使用按扫描行缓存的双精度射线交点，边界视作包含。原生点包含接口在本素材的大坐标／密集轮廓上会对个别内部点漏报：Component 1 的 (800.5, 556.5) 在简化后包含，细分后旧接口漏报；Component 5 的密集轮廓有 5 个类似漏报，简化轮廓有 1 个。`tests/output/diagnostics/stages.json` 保存旧方法记录；新回归使用新的计算。连通组件旧边界框还漏掉部分区域最左列，现按实际像素修正。

`contour_deviation.validate_limit` 依次以 2、1、0.5 px 采样；仅在上界无法确认、已观测值尚未超限时加密。对封闭折线，每个点距最近采样点不超过半个采样步长，加上点到闭合集合距离的 1-Lipschitz 性质，得到最大偏差上界。该值不是精确 Hausdorff 距离，最后一级仍无法证明时返回 inconclusive。上述几何上界假设采样位置和点到线段距离采用精确实数；Godot `Vector2` 存储及几何函数有浮点舍入，代码尚未给出通用的舍入误差上界，因此不能把数值结果宣称为严格数学证明，接近限值时尤其需要谨慎。

`contour_simplify.generate` 在完整覆盖、邻近隔离、几何和偏差检查通过后接受简化；否则保留已验证参考。`contour_repair.repair` 迭代恢复参考上距候选边最远的顶点，再重新验证覆盖、几何和分级偏差；超过最长边时执行保形细分并再次验证。输出迭代操作和终止原因，支持迭代数、顶点数和时间预算。该方法是有界启发式，不能保证修复所有拓扑、侵入或覆盖失败；无法证明安全时返回失败。

`contour_auto.generate` 默认比较自适应、等距、保形和密集参考候选，只对通过覆盖、隔离、拓扑、偏差和最长边硬约束的结果评分。评分综合顶点数、边长变异系数、短边数、偏差上界与修复次数；为了确定性，耗时记录但不纳入排序。显式指定模式不会静默换模式。支持的最多候选数为四；时间预算在阶段之间检查，单次验证本身不可中断。结果仍只是核心预览数据，不能据此直接写入场景。

`contour_cache` 拥有独立的图像快照，按 threshold 清除全量下游缓存，按组件和 padding 缓存安全参考，按 tolerance、保护点及误差上限缓存安全简化；改变间距或模式复用分析、参考与简化，仍重新校验候选。缓存结果按只读使用；替换源图必须调用 `set_image`。无全局单例或后台并发。

重复性能比较的入口为 `tests/performance_phase3.gd`：预热 1 次、成对运行 5 次、P95 使用 nearest-rank。`tests/baseline_connected.gd` 保留旧实现，仅用于测试对照。时间不包含偏差、修复和候选生成。采样数较少，P95 等于本次最大值，不应解释为稳态性能保证。


## 安装和使用编辑器插件（第五阶段开发中）

### 安装与启用

1. 本测试项目默认启用插件。复制安装到其他 Godot 4.7.2 项目时，将整个 `addons/polygon_workshop/` 目录复制到目标项目相同路径。
2. 在 Godot 中打开目标项目，进入 **Project → Project Settings → Plugins**，启用 **Polygon Workshop**。插件不依赖测试工程、绝对路径或特定节点名称。
3. 在场景树中选择一个 `Polygon2D`，在右侧 **Polygon Workshop** Dock 点击 **Open Workshop**。本项目可打开 `tests/fixtures/workshop_fixture.tscn` 并选择 `NearArm_Skinned` 测试。
4. 使用 **Match Existing Polygon**、在贴图上点击，或将 Selection 切换为 Rectangle Selection 后拖拽选区。矩形包含多个区域时，在 Component ID 列表中明确选择；选区仅用于识别，不裁切组件。
5. 调整参数后点击 **Generate Preview**。鼠标滚轮围绕光标缩放，中键拖动平移；可使用 Fit Texture、Fit Component 和 100% 重置视图。图层开关仅影响绘制。
6. 验证面板显示采样模式、覆盖率、偏差、回退和耗时。可选择导出轮廓 JSON、`PackedVector2Array` 文本、统计 JSON 或纹理坐标下的轮廓 PNG。导出结果仅用于诊断，不能直接覆盖已蒙皮节点。

**Apply 始终禁用。** 即使几何预览状态通过，也未开放场景写入。预览 PNG 是原始纹理加生成轮廓，不是编辑器窗口截图。

### 支持范围和限制

- 纹理必须能通过 `Texture2D.get_image()` 读取，且 Image 尺寸与纹理尺寸一致；`AtlasTexture`、`ViewportTexture` 不支持。原图不被修改。
- 对默认纹理变换、无内部顶点及无自定义网格拓扑的节点，显式 UV 与 polygon 顶点数量一致时用 UV 绘制纹理坐标轮廓；无 UV 时使用 polygon 坐标，但要求 polygon offset 为零。非默认 texture_offset/rotation/scale、内部顶点、自定义拓扑、UV 数量不符或 UV 超出纹理范围时，停止原轮廓匹配并提示；仍可点击或框选纹理独立预览。
- 读取骨骼数量和权重状态；不设置 polygon、UV、骨骼、权重或场景属性。显示节点路径为相对当前场景根的路径。
- 默认手动生成，可选开启 Live Preview（250 ms 防抖）。图像数据在主线程复制后由受限后台工作线程计算，缓存归工作线程所有；参数变化使旧结果失效，工作期间保留并标记旧轮廓。图像提取和数据复制仍在主线程执行，真实 GUI 响应性尚待验收。
- 当前没有未覆盖像素的逐点错误图层，也没有交互式保护顶点编辑；失败原因在统计面板显示，偏差最大采样点可单独显示。过期或失败的结果不会显示为可应用。
- 0.25 px 精查使用 GDScript 标量计算；输入的 `Vector2` / `PackedVector2Array` 仍使用本机构建的存储精度。0.01 px 工程余量并非通用数值误差证明，接近阈值时显示警告。

### 测试

```sh
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
PROJECT='/Users/yanjun/文档/godot/PolygonWorkshop'
"$GODOT" --headless --path "$PROJECT" --script res://tests/run_tests.gd
"$GODOT" --headless --editor --path "$PROJECT" --quit
python3 "$PROJECT/tests/test_preview_protection.py"
```

测试场景使用原 PNG 的独立副本。`test_preview_protection.py` 比较预览前后原始 PNG、原始角色场景及测试夹具的 SHA-256，并运行窗口、四种模式和四种导出检查。该脚本的真实素材路径仅属于本机测试，不属于插件安装依赖。Headless 自动化不等同于所有 GUI 操作已人工验收。


## 第五阶段状态与人工验收

预览后台线程最多同时运行一个计算，待执行请求只保留最新一项；取消和关闭会使旧结果失效。窗口关闭或插件停用时，正在运行的计算完成后释放工作对象；编辑器进程最终关闭时为安全退出可能等待该任务完成。支持中键或 Space + 左键平移。

写入相关的快照、兼容性检查和 Undo/Redo 事务目前仅供隔离测试：**Apply to Existing 和 Create New 均保持锁定**，直到完成真实 GUI 验收。禁止覆盖已蒙皮节点；在支持的默认坐标映射下，独立新节点的事务可保留静态变换和纹理，但不复制骨骼权重或动画姿势。复杂 UV、非默认纹理变换、内部顶点、自定义拓扑、顶点颜色、继承场景及动画场景采用保守拒绝。测试不是正式写入能力开放的许可。

实际纹理过滤和任意浮点输入不存在通用严格误差证明；接近阈值的结果拒绝写入。预览和导出不会修改原角色场景或原 PNG。

人工 GUI 验收：打开 `tests/fixtures/workshop_fixture.tscn`，选择 `NearArm_Skinned`；逐项检查 Dock、Open Workshop、真实纹理与原轮廓对齐、光标中心滚轮缩放、中键及 Space+左键平移、触控板、点选透明区与部件、矩形选择、Match Existing、四种模式与参数变化、图层、统计、窗口大小、关闭重开、切换场景、删除节点和禁用插件。生成过程中检查缩放和平移响应、旧结果标记和连续更改参数后的最新结果。另行验证 JSON、顶点和 PNG 导出，并记录真实编辑器截图。未完成前不得开放写入。

新增隔离测试：

```sh
"$GODOT" --headless --path "$PROJECT" --script res://tests/test_preview_worker.gd
"$GODOT" --headless --path "$PROJECT" --script res://tests/test_write_transactions.gd
python3 "$PROJECT/tests/test_editor_undo.py"
"$GODOT" --headless --path "$PROJECT" --script res://tests/performance_preview_worker.gd
```

性能测试的提交调用耗时不等于整个编辑器主线程阻塞时间；headless 帧数也不能替代真实鼠标交互测量。


## 界面重排与语言切换（开发中）

主窗口将预览置于左侧，右侧显示生成方式、边缘留白、顶点间距和组件；其他参数默认收起。底部提供重置、取消和唯一的场景写入主按钮，导出位于“更多”。实时预览默认开启，关闭后显示手动生成按钮；选择组件后触发防抖后台预览。

窗口顶部的语言菜单支持跟随编辑器、简体中文及英文。插件通过 `EditorInterface.get_editor_language()` 获取编辑器语言，使用自身词典，不注册宿主项目的翻译资源，也不修改 `TranslationServer` 的游戏语言。部分底层动态错误和诊断值仍会以英文显示；完整本地化尚未完成。

正式写入仍处于锁定状态，界面会说明原因；已蒙皮节点的主按钮显示“新建多边形”，其他节点显示“应用轮廓”。这不意味着隔离写入事务已完成真实编辑器验收。

自动化检查可运行：

```sh
"$GODOT" --headless --path "$PROJECT" --script res://tests/test_localized_ui.gd
```

真实 GUI 尚需人工确认：重新加载插件后，在中文、英文及跟随编辑器三种语言下检查窗口默认/最小/最大尺寸、深浅主题和编辑器缩放；检查高级选项与诊断展开、四种模式、选择和缩放平移、实时预览和错误状态；分别选择已蒙皮与未蒙皮节点，确认主按钮名称及锁定原因；检查导出和窗口关闭重开。还需拍摄实际中英文及各操作状态的编辑器截图。本次自动化未能可靠取得重构后的窗口，因此尚无这些截图。

## PolyKit 工作区更新

编辑器中显示的产品名暂定为 PolyKit；项目和插件目录名称保持不变，安装方式不变。Dock 可直接调整生成方式和边缘留白；编辑窗口标题显示节点、纹理和顶点数量。右侧设置区域的分栏位置保存在 Godot 的项目级编辑器元数据中。工具栏在主题提供相应 EditorIcons 时使用图标，否则回退文字。

窗口支持 Godot 的 `InputEventMagnifyGesture` 和 `InputEventPanGesture`；实际触控板事件由平台和编辑器设置决定，仍需在 macOS 真机验证。重新打开窗口时，已选组件的实时预览会重新生成。匹配现有轮廓改为后台计算，关闭窗口时丢弃过期结果，不等待匹配完成。

应用按钮已连接现有事务入口，但正式写入仍被发布验收开关锁定：此前要求的真实 GUI 写入、撤销和复杂节点验收尚未完成。不要修改发布开关来绕过验收。没有支持对已蒙皮节点直接覆盖；现有事务仍会拒绝不兼容的 UV、骨骼、拓扑和过期快照。
