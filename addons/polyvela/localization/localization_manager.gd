@tool
extends RefCounted

# Plugin-local catalog: no TranslationServer locale or project resources are changed.
const ZH := {
 "Apply the validated contour. Changes can be undone.": "应用已验证的轮廓，可使用撤销恢复。", "Generate a valid preview before applying.": "请先生成通过验证的预览。", "The original remains visible; the two nodes overlap.": "原节点仍然显示，两个节点会重叠。", "Ready to apply; changes can be undone.": "可应用轮廓；修改可撤销。", "Cannot apply: ": "无法应用：", "Contour applied. Use Undo to restore.": "已应用轮廓，可使用撤销恢复。", "Created unskinned polygon: ": "已创建未蒙皮多边形：", "Zoom percentage": "缩放比例", "Preparing preview…": "正在准备预览…", "PolyVela": "多边形工作室", "Open Workshop": "编辑轮廓", "Select one Polygon2D.": "选择一个 Polygon2D 节点以编辑轮廓。",
 "Contour Settings": "轮廓设置", "Advanced Settings": "高级选项", "Selection": "选择方式", "Click Component": "点击选择", "Rectangle Selection": "框选", "Pan": "平移", "Match Existing Polygon": "匹配现有轮廓",
 "Fit Texture": "适应纹理", "Fit Component": "适应选区", "100% / Reset View": "重置视图", "Zoom In": "放大", "Zoom Out": "缩小",
 "Mode": "生成方式", "Auto": "自动（推荐）", "Preserve Shape": "保持形状", "Uniform": "均匀分布", "Adaptive": "自适应",
 "Padding (px)": "边缘留白（px）", "Target spacing (px)": "顶点间距（px）", "Alpha threshold": "透明度阈值", "Minimum area (px²)": "最小组件面积（px²）", "Component ID": "组件编号",
 "Simplification (px)": "简化容差（px）", "Deviation limit (px)": "最大轮廓偏差（px）", "Target count (0 = spacing)": "目标顶点数（0 为按间距）", "Min spacing target (px)": "最小顶点间距（px）", "Max edge length (px)": "最大边长（px）", "Curvature sensitivity": "曲率敏感度",
 "Display": "显示选项", "Texture": "纹理", "Original contour": "原始轮廓", "Reference contour": "密集参考轮廓", "Simplified contour": "简化轮廓", "Generated contour": "生成轮廓", "Vertices": "显示顶点", "Vertex indices": "顶点编号", "Components": "其他组件", "Protected vertices": "关键顶点", "Deviation marker": "偏差位置",
 "Validation / statistics": "详细诊断", "Reset Defaults": "重置", "Generate Preview": "生成预览", "Live Preview": "实时预览", "Apply Contour": "应用轮廓", "Create New Polygon2D": "新建多边形", "Cancel": "取消", "More": "更多", "Export…": "导出…", "Contour JSON": "轮廓 JSON", "PackedVector2Array text": "轮廓数组", "Statistics JSON": "统计 JSON", "Preview PNG": "预览图片",
 "Language": "语言", "Follow Editor": "跟随编辑器", "Simplified Chinese": "简体中文", "English": "English", "None": "无", "Preview-only development version; scene writing is not available.": "当前为预览开发版本，正式写入尚未开放。", "Skinned node; an independent unskinned node would be created.": "当前节点已绑定骨骼，将创建独立的未蒙皮节点。",
 "Analyzing texture in background…": "正在后台分析纹理…", "Texture analyzed. Select a component.": "纹理分析完成，请选择组件。", "Select a component first.": "请先选择组件。", "Preview outdated. Generate a new preview before applying.": "当前预览已过期，请重新生成。", "Generating preview… Previous contour, if shown, is outdated.": "正在生成预览…当前显示的旧轮廓已过期。", "No eligible component at that texture pixel.": "该位置没有可选组件。", "No eligible component intersects the rectangle.": "选区内没有可选组件。", "Multiple candidates; choose a Component ID:\n": "存在多个候选组件，请选择组件编号：\n", "Matching component…": "正在匹配组件…", "Generate a valid preview before exporting.": "请先生成有效预览再导出。", "The selected node no longer exists. Select a Polygon2D again.": "所选节点已不存在，请重新选择 Polygon2D。", "Export refused: destination is the source texture or scene.": "无法导出：目标是原始纹理或场景。", "Wheel: zoom at cursor  |  Middle drag: pan": "滚轮缩放 · 中键或空格加左键平移", "Debounced; old previews remain visible but cannot be applied.": "调整后自动生成；旧预览不可应用。", "Scene writes remain locked until real-editor GUI and safety acceptance are complete.": "真实编辑器交互和安全验收完成前，正式写入保持锁定。",
 "Selected component %d; rectangle only identifies the whole component.": "已选择组件 %d；框选仅用于识别完整组件。", "%d: %d overlapping pixels\n": "%d：重叠 %d 像素\n", "Matched component %d (%d overlapping pixel centers).": "已匹配组件 %d（%d 个重叠像素中心）。", "Export failed: ": "导出失败：", "Export complete: ": "导出完成：",
 "%s — contour validation\nOriginal / generated vertices: %d / %d\nRequested / actual: %s / %s\nFallback: %s (%s)  |  Repairs: %d\nPerimeter / area: %.2f / %.2f\nMin / max / mean edge: %.2f / %.2f / %.2f px\nEdge CV: %.3f\nTarget coverage: %.4f%%  |  Uncovered: %d  |  Foreign: %d\nObserved deviation: %.4f px\nSampling bound: %.4f px  |  Geometric upper: %.4f px\nLimit: %.2f px  |  Sampling step: %.2f px\nEngineering margin: %.3f px (not a proof)\nTime: %.1f ms\n%s": "%s — 轮廓验证\n原始 / 生成顶点：%d / %d\n请求 / 实际方式：%s / %s\n回退：%s（%s）  |  修复：%d\n周长 / 面积：%.2f / %.2f\n最短 / 最长 / 平均边长：%.2f / %.2f / %.2f px\n边长变异系数：%.3f\n覆盖率：%.4f%%  |  未覆盖：%d  |  其他组件侵入：%d\n观测偏差：%.4f px\n采样误差上界：%.4f px  |  几何上界：%.4f px\n限制：%.2f px  |  采样间距：%.2f px\n工程余量：%.3f px（非严格证明）\n耗时：%.1f ms\n%s",
 "Numeric uncertainty; writing unavailable.": "数值结果存在不确定性，无法写入。", "Preview failed; previous contour is outdated.": "预览验证失败；当前显示的旧轮廓已过期。", "Texture analysis failed.": "纹理分析失败。", "Contour validation passed": "轮廓验证通过", "Preview": "预览", "Details": "诊断", "No component selected": "尚未选择组件", "Component": "组件", "vertices": "个顶点", "Skinned": "已绑定骨骼", "Unskinned": "未绑定骨骼"
}
var choice := "follow"
func text(source: String) -> String:
	return ZH.get(source, source) if effective_language() == "zh_CN" else source
func effective_language() -> String:
	if choice == "zh_CN" or choice == "en": return choice
	var language := "en"
	if Engine.is_editor_hint(): language = EditorInterface.get_editor_language()
	return "zh_CN" if language.begins_with("zh") else "en"
