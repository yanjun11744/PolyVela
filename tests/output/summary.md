# GBot 连通区域回归

素材：res://tests/fixtures/gBot_pieces.png；Alpha 阈值：0.08；留白：3 px。

| 组件 | 像素 | 参考轮廓 | 保形预览 | 顶点 | 原因 |
|---|---:|---|---|---:|---|
| 0 | 25026 | 失败 | — | — | Component contains an unsupported hole. |
| 1 | 39558 | 通过 | 通过 | 48 |  |
| 2 | 21620 | 失败 | — | — | Component contains an unsupported hole. |
| 3 | 71205 | 失败 | — | — | Padding touches another component. |
| 4 | 24832 | 通过 | 通过 | 54 |  |
| 5 | 24395 | 通过 | 通过 | 54 |  |
| 6 | 2 | 失败 | — | — | Padding touches another component. |
| 7 | 29739 | 通过 | 通过 | 52 |  |
