# Polygon Workshop — 核心算法原型

Godot 4.7.2 / GDScript 项目。当前实现独立核心和 Headless 测试，不是可启用的编辑器插件；不会写入 Polygon2D、场景或源 PNG。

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

现有轮廓匹配、严格 Hausdorff 距离及完整局部修复策略；可复用的场景读取；插件入口、编辑器预览、Polygon2D 适配、安全应用与 Undo/Redo；更全面的真实图片和自动化测试。下一步先补齐误差与边界测试、降低大图开销，再增加只读编辑器预览，最后实现带兼容性检查和原生撤销事务的安全应用。


## 第二阶段接口与限制

- `contour_resampler.gd`: `uniform(poly, spacing, count, protected)` 按闭环累计弧长采样；`adaptive(poly, min_spacing, target_spacing, max_spacing, sensitivity, max_error, protected)` 以误差约束简化并细分；`simplify` 和 `important_corners` 分别支持受保护位置和弧长窗口转角识别。保护项以源顶点坐标表示，源数组不含该点时拒绝，避免索引漂移。
- `contour_deviation.gd`: `measure(reference, candidate, spacing)` 双向采样闭环边，计算样本到另一轮廓线段的最近距离；`maximum` 为近似值，真实双向最大距离不超过 `maximum + spacing/2`。`mean` 为双向采样点均值，不是精确连续积分均值。
- `contour_quality.gd`: `generate(reference, size, target_pixels, foreign_pixels, mode, options)` 支持 `original`、`preserve`、`uniform`、`adaptive`，输出验证统计、耗时和多边形。支持 `protected`、`auto_corners`、`spacing`、`count`、`max_error`、`deviation_spacing` 和 `repair`。候选不满足覆盖、侵入、几何或偏差上界时返回无效。局部修复最多尝试插入 16 个偏离最大的参考顶点，每次重新验证；无法修复时仍返回无效。
- `contour_validator.gd` 新增中位数、标准差、变异系数、短长边数量和外部像素数；原字段名称仍保留。默认短边界 5 px、长边界 30 px，仅报告，不强制满足。像素中心判断先过滤轮廓包围盒。

自适应采样的曲率信息通过简化过程的多点线段偏差体现，并非完整的显式曲率优化；`min_spacing` 目前用于参数检查和短边统计，不强行删除安全或保护点。均匀采样不能同时保证固定数量、完全均匀与安全覆盖；调用者必须检查结果。自动转角检测在圆滑或像素阶梯轮廓上仍需更多校准。局部修复不是全局最优求解，也不会修复仅由偏差限制导致的失败。

## 第二阶段回归与输出

所有新输出位于 `tests/output/`。`scan_real.gd` 执行 5×5×6×4 = 600 组 NearArm 扫描，逐候选验证覆盖、侵入、自交和双向近似偏差；扫描使用偏差上限 3 px、采样间距 2 px，并以采样最大值加 1 px 上界决定是否通过。扫描阶段不启用局部修复，以便比较各模式原始质量；局部修复由自动化测试单独覆盖。`regression_quality.gd` 对所有组件执行独立回归；`benchmark.gd` 记录阶段耗时；`render_scan.gd` 生成使用真实贴图的六种视图，颜色：蓝色普通边、黄色短于 5 px、红色长于 30 px、白点为顶点、洋红色为未覆盖的目标像素。可加 `--indices` 或 `--lengths` 显示标记。显示标签可能重叠，尤其是密集参考轮廓。

测试报告含输入素材绝对路径。扫描输出中的 `original` 是以当前容差简化后的输入轮廓，不是原场景手工绘制的轮廓。测试生成图像中的 `manual` 才是场景原始轮廓。相同参数并不适合所有素材，需针对每个组件独立验证。当前无编辑器 UI、Polygon2D 写入、Undo/Redo、蒙皮或网格生成。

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
