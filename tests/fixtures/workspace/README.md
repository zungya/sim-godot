# 工作区开发底图

`example.png` 来自用户指定的 `/Users/zungya/Project/sim-front-project/test1/example.png`。源文件实际使用 AVIF 编码，此处通过 macOS `sips` 转成标准 PNG，保留 1080×1080 的尺寸和图像内容；不修改源文件。

默认开发场景为 [workspace_preview.tscn](../../scenes/workspace_preview.tscn)，复用完整应用与工作区。测试参数：测量线 `(110, 330)` → `(110, 514)`，184 图片像素对应 150 m，每格 20 m，图片偏移为零；生成 45×45、共 2,025 个单元格。这里的比例是开发预设，实际项目仍通过测量窗口校准。

开发入口通过 `ProjectController` 创建 v2 地图，项目目录默认为 `user://workspace_preview_v2`。首次进入时导入此目录的图片，点击保存将写入该用户目录；以后进入会读取已经保存的项目。自动测试将项目目录覆盖为可清理的临时目录。本目录只保留底图和说明，旧 v1 清单、节点文件与资产副本已删除；预览不会向这里写入项目数据。

测试参数可以在开发场景根节点的 Inspector 中调整。画布、树、通用 Inspector、Script 草稿与保存均使用新核心；正常应用仍从项目管理页进入，由独立校准窗口完成测量、预览与地图创建。
