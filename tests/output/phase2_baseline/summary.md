# 第二阶段实测结果

素材：/Users/yanjun/文档/PaperStudio/PaperAssets/Godot/asset-workshop-2/assets/subcomponent.png

## NearArm 四种模式

| 模式 | 有效 | 顶点数 | 最短 / 最长边 px | 边长变异系数 | 采样最大偏差 px | 覆盖率 |
|---|---:|---:|---:|---:|---:|---:|
| original | 是 | 68 | 1.00 / 162.79 | 1.796 | 1.488 | 100.00% |
| preserve | 是 | 107 | 1.00 / 14.80 | 0.600 | 1.488 | 100.00% |
| uniform | 是 | 61 | 12.87 / 14.95 | 0.031 | 1.873 | 100.00% |
| adaptive | 否 | 49 | 13.00 / 22.37 | 0.154 | 2.183 | 100.00% |

参数：padding 3 px，simplification 1.5 px，spacing 15 px；采样间距 2 px、最大误差限值 3 px，使用测量最大值 + 1 px 上界进行保守验收。adaptive 不通过偏差上界。

## 全部组件回归

| 组件 | 像素 | 基础保形 | 等距 | 自适应 |
|---|---:|---|---|---|
| Component 0 | 185900 | 通过 (181) | 失败 (107) | 失败 (89) |
| Component 1 | 88472 | 失败 (143) | 失败 (87) | 失败 (76) |
| NearArm | 33918 | 通过 (107) | 通过 (61) | 失败 (49) |
| Component 3 | 33791 | 通过 (112) | 失败 (61) | 失败 (54) |
| Component 4 | 68520 | 通过 (138) | 通过 (88) | 失败 (75) |
| Component 5 | 69367 | 失败 (765) | 通过 (107) | 通过 (75) |
| Component 6 | 52595 | 通过 (440) | 失败 (76) | 失败 (56) |

具体错误、参数和边长统计参见 regression.json、scan.json。组件名称不明的不作推断。

## 单次阶段耗时（ms）

| 阶段 | 耗时 |
|---|---:|
| image_loading_ms | 12.018 |
| alpha_mask_ms | 3.452 |
| connected_components_ms | 604.019 |
| padding_ms | 214.533 |
| contour_extraction_ms | 6.754 |
| simplification_ms | 6.378 |
| uniform_resampling_ms | 0.937 |
| adaptive_resampling_ms | 0.316 |
| validation_ms | 16.660 |
| total_ms | 865.499 |

时间为一次样本，可能受其他进程影响；总计包含额外调度，不包含双向偏差计算和全部候选扫描。

## 对比图

comparison.png 从左到右为贴图、手绘原轮廓、密集参考、保形、等距、自适应。各模式对应同名 PNG；annotated/ 包含顶点索引和边长标记。

建议先以 NearArm 使用 3 px 外扩、1.5 px 简化、15 px 等距和 3 px 保守偏差上限：61 点、CV 0.031、覆盖 100%、无其他组件侵入。此建议只对当前素材和阈值有效；组件 1、5 的默认保形结果仍不通过覆盖验证，不能应用。
