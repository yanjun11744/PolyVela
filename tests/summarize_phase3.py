"""Summarize the current GBot regression without hard-coded historical results."""
import json
from pathlib import Path
out = Path(__file__).resolve().parent / 'output'
report = json.loads((out / 'gbot_regression.json').read_text())
lines = ['# GBot 连通区域回归', '', f"素材：{report['image']}；Alpha 阈值：{report['alpha_threshold']}；留白：{report['padding']} px。", '', '| 组件 | 像素 | 参考轮廓 | 保形预览 | 顶点 | 原因 |', '|---|---:|---|---|---:|---|']
for row in report['components']:
    lines.append(f"| {row['id']} | {row['pixels']} | {'通过' if row['reference_valid'] else '失败'} | {'通过' if row.get('preview_valid') else '—'} | {row.get('vertex_count', '—')} | {', '.join(row.get('errors', []))} |")
(out / 'summary.md').write_text('\n'.join(lines) + '\n')
