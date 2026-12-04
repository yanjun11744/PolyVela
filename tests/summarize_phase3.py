"""Summarize existing measured reports without modifying source assets."""
import json
from pathlib import Path

out = Path(__file__).resolve().parent / 'output'
r = json.loads((out / 'regression.json').read_text())
p = json.loads((out / 'timings.json').read_text())
s = json.loads((out / 'scan.json').read_text())
lines = ['# 第三阶段真实素材回归', '', f"素材：{r['image']}；Alpha 阈值 {r['threshold']}。", '',
         '## 各组件 AUTO 最终结果', '',
         '| 组件 | 模式 | 顶点 | 覆盖 | 侵入像素 | 采样偏差 / 保守上界 px | 最短 / 最长边 px | CV | 修复次数 | 回退 | 耗时 ms |',
         '|---|---|---:|---:|---:|---:|---:|---:|---:|---|---:|']
for c in r['results']:
    v = c['modes'].get('auto', {})
    if not v.get('valid'):
        lines.append(f"| {c['id']} | 失败 | - | - | - | - | - | - | - | {v.get('fallback_reason', '')} | {v.get('processing_time_ms', 0):.1f} |")
    else:
        lines.append('| %s | %s | %d | %.4f%% | %d | %.3f / %.3f | %.2f / %.2f | %.3f | %d | %s | %.1f |' % (
            c['id'], v['actual_mode'], v['vertices'], v['coverage'] * 100,
            v['foreign_pixels'], v['deviation_observed'], v['deviation_upper_bound'],
            v['min_edge'], v['max_edge'], v['edge_cv'], v['repair_iterations'],
            '是' if v['fallback_used'] else '否', v['processing_time_ms']))
lines += ['', '参数：外扩 3 px，简化 1.5 px，目标间距 15 px，最大边长 30 px，偏差上限 3 px。覆盖按 Alpha > 0.08 的像素中心计算，不保证所有半透明边缘。耗时包含候选及验证，受机器负载影响。', '', '## 指定模式通过率', '']
for mode in ['preserve', 'uniform', 'adaptive', 'auto']:
    n = sum(c['modes'].get(mode, {}).get('valid', False) for c in r['results'])
    lines.append(f'- {mode}: {n}/{len(r["results"])}。')
lines += ['', '## NearArm 与第二阶段', '', '第二阶段自适应：49 点，2 px 采样最大偏差 2.183 px，加 1 px 上界未通过。第三阶段 1 px 复查，观测最大偏差 2.183 px，上界 2.683 px，通过原有 3 px 限制。第三阶段 AUTO 为 50 点；候选生成和最长边约束有变化，不能把顶点数变化单独归因于采样精度。', '', '## 性能（预热 1 次、5 次测量，ms）', '', '| 阶段 | 旧中位数 | 新中位数 | 新 P95 |', '|---|---:|---:|---:|']
t = p['stats']
for name, before, after in [('连通组件', 'components_old', 'components_new'), ('外扩', 'padding_full', 'padding_cropped')]:
    lines.append('| %s | %.3f | %.3f | %.3f |' % (name, t[before]['median'], t[after]['median'], t[after]['p95']))
lines += ['', 'P95 为 nearest-rank；仅五次，等于最大值。不含偏差计算、局部修复、候选生成。连通像素及遍历顺序一致，七个旧边界框最左列均已修正；局部与整图外扩轮廓一致。', '', '## 诊断与安全限制', '', '- `diagnostics/stages.json` 使用旧 Godot 点包含接口；Component 1 和 5 的旧漏报点经双精度射线法复核在轮廓内。`diagnostics/validated_stages.json` 是新判定的阶段数据。', '- `diagnostics/component_1.png` 和 `component_5.png` 从左到右为原图、密集参考、旧细分及旧漏报点（洋红）、AUTO（红点是采样最大偏差位置）。', '- `repair/near_arm_uniform.png` 是等距修复前后；`auto_quality/` 是各组件最终轮廓；`comparison.png` 从左到右为 NearArm 原图、等距修复前、修复后、AUTO。', '- 修复是有界启发式；不能保证解决所有拓扑、侵入和边界冲突。采样几何上界未计入 Godot 浮点舍入误差，不能称为严格数值证明。无法证明安全时返回 FAILED。最小边长仍是软目标；自适应方法不是完整的多尺度曲率优化。', '- 无场景写入；通过本素材测试不代表已适配编辑器或所有素材。', '', f'本次扫描 {s["scan_count"]} 个参数组合；详见 scan.json。', '自动化测试 92 项断言，0 失败；真实素材 7 个组件的参考及细分覆盖一致性专项测试 0 失败。']
(out / 'summary.md').write_text('\n'.join(lines) + '\n')
