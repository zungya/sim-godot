# 阶段 2：项目存储 v2（新旧并存）

## 完成内容

- 新增 `editor/core/project/project_paths.gd`：项目相对路径解析，拒绝绝对路径、URI、反斜杠、冒号、空段、`.` / `..`、非法文件名、控制字符、符号链接（包括悬空链接）以及中间段为文件的路径。解析不创建目录。
- 新增 `project_storage.gd`：严格 v2 清单解析、完整场景读取、节点文件复用、版本暂存、清单原子提交、资产导入和文件指纹。用户诊断使用中文和八字段 `Diagnostic`。
- 新增独立结果类及 `.gd.uid`：`ProjectSnapshot`、`SceneSnapshot`、`ProjectSaveResult`、`AssetImportResult`。文件读取和清单解析的内部结果使用两个小型内部 `RefCounted` 类。
- 读取时保留清单中的文件映射和全部节点原文；损坏场景不构造替代模型，`document == null`；其他场景继续正常读取。底图纹理不在存储层加载。
- 保存时未变化节点复用旧路径，变化节点写入新的 revision；暂存前及清单提交前均核对指纹。失败保留旧清单、原输入模型和基线，已经暂存的版本不删除。
- 导入按内容哈希与实际格式命名，完整复制源字节；同内容复用，同名内容冲突拒绝覆盖。支持已登记的 PNG、JPEG、WebP、BMP、AVIF、HEIF；JPEG 后缀统一为 `jpg`。
- 新增 `tests/verify_project_storage.gd` 并加入 `tools/verify.sh`；测试只调用公共 API，所有项目、源图和符号链接位于套件管理的临时目录。
- 旧 `ProjectStore`、应用、面板和其他现有 `editor/` 文件保持不变；未接入 UI 或状态层。
- 阶段 1 的验收方复核通过记录随本阶段归档，保留任务开始时的原文。

## 偏差

- `AssetImportResult` 的具体字段在设计中未逐项定义，使用 `ok`、`relative_path`、`image`、`diagnostics`，对应设计所要求的相对路径、已解码 Image 和结构化错误。
- 读取快照的指纹使用本次实际读到的清单和节点字节计算；保存成功的指纹使用已写入的清单和节点文本计算。两者与公共 `fingerprint` 使用同一个算法，避免额外回读或把读写之后发生的外部修改误认作保存基线。
- 清单自身不能通过严格解析或结构校验时，其指纹只包含清单字节，不继续读取不可信节点引用；安全路径无法读取的节点使用 `missing` / `unsafe` 标记。正常清单下，指纹覆盖全部引用节点，始终不读取资产内容。
- 清单中的 `current_scene` 在非空项目中必须对应现有场景，空项目必须为空字符串；revision 为合法的非空目录段。节点映射允许引用不同 revision，文件名必须与节点键一致。
- 按设计，保存接收已验证的正常文档；损坏文档、清单状态和未应用草稿的保存前提由后续 `ProjectController` 保证。存储层不重复对可信模型做 JSON 编解码或属性类型校验。
- 本阶段只增加 headless 检查，原生检查列表不变。

## 验证

```sh
SIM_FRONT_GODOT=/Applications/Godot.app/Contents/MacOS/Godot ./tools/verify.sh
```

导入及 **25 组全部 PASS，共 5743 checks，0 failures**。最终统一验证日志没有 `SCRIPT ERROR:` / `ERROR:`。

| 组 | 阶段 1 返工后 | 阶段 2 | 结果 |
| --- | ---: | ---: | --- |
| headless | 38 | 38 | PASS |
| project | 3137 | 3151 | PASS（新增 7 个脚本的 14 项资源检查） |
| display | 129 | 129 | PASS |
| project_manager | 53 | 53 | PASS |
| basemap_loader | 30 | 30 | PASS |
| grid_calibration | 88 | 88 | PASS |
| grid_window_layout | 45 | 45 | PASS |
| map_tabs | 39 | 39 | PASS |
| workspace_preview | 27 | 27 | PASS |
| scene_layers | 44 | 44 | PASS |
| scene_context | 151 | 151 | PASS |
| terrain_panel | 35 | 35 | PASS |
| terrain_editing | 52 | 52 | PASS |
| terrain_shapes | 35 | 35 | PASS |
| terrain_inspector | 74 | 74 | PASS |
| terrain_occupancy | 42 | 42 | PASS |
| scene_codec | 272 | 272 | PASS |
| project_store | 36 | 36 | PASS |
| node_document_ui | 56 | 56 | PASS |
| scene_documents | 38 | 38 | PASS |
| document_edgecases | 22 | 22 | PASS |
| strict_json | 61 | 61 | PASS |
| scene_model | 369 | 369 | PASS |
| node_codec | 381 | 381 | PASS |
| project_storage | — | 475 | PASS（新增） |

- 新测试覆盖多个场景和全部对象类型的往返，包含 32 位掩码、未加载种类副本、网格外保留坐标、引用、偏移和显隐；恢复当前场景、节点顺序、全部路径和原文。
- 第二次保存只改一个 terrain 节点，验证仅增加一个文件、其他路径复用、旧版本字节不变，混合 revision 可正常读取；无变化保存不增加节点文件。
- 外部清单编辑、节点编辑、节点删除、节点符号链接替换均改变指纹或拒绝保存，并保留清单原有字节；改变资产内容不改变指纹。
- PNG / JPEG / WebP / BMP 使用错误源后缀验证实际格式命名、内容寻址、字节保留、复用及资产冲突拒绝；链接资产目录不能写入外部目标。
- 某个节点缺失或 JSON 损坏时，对应场景只保留文本，其他场景正常；逐节点验证整包原文完整保留。清单字段、版本、类型、UID、文件名及布局错误均返回项目级诊断，不产生部分场景列表。
- 暂存阶段在后续场景遇到文件阻塞时失败，验证前一场景的新版本保留、没有提交清单，输入文档与文件基线均不变；还覆盖空项目保存、无效根目录、清单目录及清单符号链接。
- 代码审查确认：两次指纹检查分别在暂存前及临时清单写完后、重命名前；未加生产测试钩子。写入函数只接收已解析的绝对路径，写入路径不二次解析、不回读比对；指纹只遍历清单中的节点文件。
- `git diff --check` 通过；新增代码无 `.get` 默认值、UI 生命周期守卫或跨模块私有调用。类型判断限于清单解析边界，内存模型直接读取。
- `verify.sh --native`：未运行，本阶段仅新增纯数据与文件服务，不修改原生输入或 UI 布局。
- 最终日志：`.godot/refactor-phase-2.log`；单组日志：`.godot/refactor-phase-2-storage.log`；逐组日志位于 `.godot/verification/`。

## 验收自查

- [x] 多场景、全部节点类型保存及读取深度相等，当前场景和节点顺序恢复。
- [x] 未改节点复用旧文件，只为改动节点创建新文件；混合 revision 能读取。
- [x] 外部清单或节点修改报 `EXTERNAL_CHANGE`，清单字节保持；提交前的第二次核对已审查。
- [x] 指纹不读取资产；清单或节点变化、节点删除均改变指纹。
- [x] ProjectPaths 拒绝要求中的全部危险路径类型，包含悬空符号链接和中间文件。
- [x] 资产内容寻址、复用、源字节保留，BMP / JPEG / WebP / PNG 后缀按真实格式。
- [x] 损坏场景的 document 为 null，全部原文保留，其他场景正常；清单损坏时 manifest_ok 为 false。
- [x] 写入路径只解析一次，无写后回读比对。
- [x] 原有 24 组检查全部通过，除资源扫描外检查数不变。

## 遗留问题

- 没有已知验证失败。需要验收方确认上述指纹计算和未明定字段的解释。
- 本阶段以 `refactor-p2` 标记，审查范围为 `git diff refactor-p1..refactor-p2`。按协作流程，阶段 2 验收通过后再开始阶段 3。

## 阶段 3 前的 follow-up

按 `reviews/phase-2.md` 的 S1–S3 完成小修复：场景诊断只留在 `SceneSnapshot`；清单重命名失败会删除临时清单；三个调用方统一使用缓存正则的 `NodeTypes.is_valid_id`。同时处理 S4：有读取失败时保留整包原文和读取诊断，不把缺失文件的空文本再报成 JSON 错误。

新增诊断归属、实际清单提交失败及临时文件清理、ID 长度和路径边界回归。`verify.sh` 的 25 组全部 PASS，`scene_model` 379、`project_storage` 479，其他组不变，共 5757 checks、0 failures。日志：`.godot/refactor-phase-2-follow-up.log`。提交信息为 `refactor: phase 2 follow-up`，保留原阶段 2 标签。
