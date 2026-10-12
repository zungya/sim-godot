# 工作区开发底图

`example.png` 来自用户指定的 `/Users/zungya/Project/sim-front-project/test1/example.png`。源文件实际使用 AVIF 编码，此处通过 macOS `sips` 转成标准 PNG，保留 1080×1080 的尺寸和图像内容；不修改源文件。

默认开发场景为 [workspace_preview.tscn](../../scenes/workspace_preview.tscn)，复用完整应用与工作区。测试参数：测量线 `(110, 330)` → `(110, 514)`，184 图片像素对应 150 m，每格 20 m，图片偏移为零；生成 45×45、共 2,025 个单元格。这里的比例是开发预设，实际项目仍通过测量窗口校准。

运行时仅读取此目录，地图保存在内存中。测试参数可以在开发场景根节点的 Inspector 中调整。
