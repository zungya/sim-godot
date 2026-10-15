# event-layer：执行汇报

- 任务 ID：event-layer
- 日期：2026-10-15（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：实现、全量验证与一次性清理完成，待 Claude Code 验收
- 依据：用户授权执行 [008-event-layer-plan.md](008-event-layer-plan.md)，含 D8 / P10 / AC13 的本机旧项目清理；计划交接提交为 1cd278fc3738a8dc2ad8a76b746151cf697539c0。计划文件虽保留交接前「待用户确认」状态，本次用户执行指令是全部计划范围的授权
- Git 基线：1cd278fc3738a8dc2ad8a76b746151cf697539c0
- 实际提交范围：上述基线之后至本报告引入提交；代码、资源、测试、正式文档、交接索引和本报告同提交，实际 head 由本文件的引入提交解析，不预填自身 SHA
- 问题 ID：无返工单；覆盖 AC1–AC13
- 下一接手者：Claude Code

## 完成与证据

| AC | 实际结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC1 | AGENTS 与格式演进改为开发阶段规则；不兼容变更（含 parent / 固定结构）升版、旧版本明确拒绝、旧项目重建，没有迁移 / 兼容分支；保留当前版本文件的缺失属性默认值 warning；移除 laser 修复与旧 camera 默认冲突说明及过时测试 | 文档核对、代码搜索；node_codec / project_storage 拒绝和默认值回归 | 已完成 |
| AC2 | sim-node 3、sim-project 3、sim-scene 2；schema 同步。ProjectStorage 先拒绝版本，不继续解码旧清单里的场景；项目管理页用 manifest 预检返回同一条版本消息，不加载节点文件或进入旧项目 | node_codec、project_storage、project_manager；v2 清单含旧场景结构仍只有一条 PROJECT_VERSION，v2 节点只有 VERSION | 已完成 |
| AC3 | 新增 event 固定 LogicLayer，位于 trigger 与 signal 之间；保留 id 不区分大小写；树显示 Event、无眼睛，仅提供 passEvent / signalEvent 创建 | scene_model、scene_context、scene_layers；event_layer 真实菜单与树检查 | 已完成 |
| AC4 | detection 只挂 semantic，trigger 只提供 timer / eventTrigger；继承 Semantic 显隐，导出 parent=semantic | scene_model、scene_context、scene_export、object_placement、event_layer 原生工具禁用回归 | 已完成 |
| AC5 | 删除 entrance 对象登记；terrain 在 IndependentOccupy 后增加 Collision / PassEvent（targets=passEvent、requires=kind）；切种类清空绑定，卸载仍按既有规则保留数据。静态库增加 entrance 卡片，棕色，其余数值与 wall 相同 | scene_model、node_codec、terrain_panel、terrain_inspector、event_layer 的卡片 / 引用菜单 / 撤销检查 | 已完成 |
| AC6 | passEvent 只有 name；signalEvent 有 name、signal、message，全部 sim=true；目标只接受 noticeCli，默认文字「测试信号」，沿用严格单行 1–256 码位规则 | scene_model、node_codec、scene_export；event_layer 真实目标菜单与非法文字恢复 / 历史不变检查 | 已完成 |
| AC7 | node_refs 为有序、无重复、0–100 项稳定 id 数组，事件列表只接受 passEvent / signalEvent；格式、目标类型、存在性、重复和第 101 项均拒绝，路径包含 [i]；提交 / 磁盘解码后数组只读，候选与默认值不别名 | scene_model、node_codec；精确路径 / 行号、上限、冻结 / 克隆检查 | 已完成 |
| AC8 | 新 NodeRefsEditor 使用静态行模板与添加菜单，只从模型派生值；可添加、移除、上下排序，每次独立撤销；菜单排除已加入事件，目标重命名刷新标签，最多 100 项；失败保留模型、历史及草稿 | editor_state、event_layer headless / native 的真实菜单、按钮、undo / redo、100 项、失败原子性检查 | 已完成 |
| AC9 | SceneRules 的列表引用诊断保留数组索引，SceneTransaction 从单值或列表路径定位被删除目标，统一具名拒绝；状态栏、画布、Output 一致指出引用者 | editor_state 的 events[1] 及信号检查；event_layer 分别删除被事件列表 / 门引用的对象；原 object_placement 回归 | 已完成 |
| AC10 | terrain 加载时导出 pass_event、卸载时省略；eventTrigger 导出有序 events，两个 Event 导出全部模拟字段；scene_format 写明对象 → Trigger → Event → Signal 的外部执行语义 | scene_export；非默认事件链 fixture、schema 与版本检查、文档核对 | 已完成 |
| AC11 | F5 改用 workspace_preview_v3；README、architecture、development、roadmap 与 fixture README 同步，剩余工作不再包含已移除的入口类型 | workspace_preview、workspace_slice、本地 Markdown 链接和文档 JSON 版本检查 | 已完成 |
| AC12 | 新 event_layer 注册 headless / native，新增 gd.uid 已导入；含两个事件、门与事件列表引用及非默认文字的模型进入 codec / storage / export fixture；再次保存复用未变节点文件，旧修订字节不变 | 全套 ./tools/verify.sh --native：31 个 headless + 20 个 native 套件，7423 项检查全部通过 | 已完成 |
| AC13 | 全套验证通过后删除 P10 的 29 个目录，保留全部 4 个其他目录；停止旧 F5 游戏实例后清理，Godot 编辑器保留；随后使用默认 F5 场景启动 native 预览并通过共享保存动作写出 v3 项目 | 下方删除前目录清单；cleanup-audit.json / cleanup.log；f5-preview.log 与磁盘清单 / 节点 JSON 复核 | 已完成 |

## 验证与偏差

- `./tools/verify.sh --native` 最终复跑通过：31 个 headless 套件 6188 项、20 个 native 套件 1235 项，共 7423 项检查、0 失败；资源导入通过，最终日志无 SCRIPT ERROR / ERROR。日志：`.godot/event-layer/full-native-final.log` 与 `.godot/verification/`。
- 定向检查包括模型 / 编解码 / 存储 / 导出、项目管理页、开发预览、editor_state，以及 event_layer / terrain_panel / object_placement 的原生控件操作。
- 首轮全量发现 grid_calibration 与 scene_documents 仍按原来的 9 个固定节点计算数量，已改用 NodeTypes.FIXED_NODES.size()；之后完整复跑通过。开发中原有版本 / 类型名单断言也随新契约更新。失败过程日志保留在 `.godot/event-layer/`，不纳入 Git。
- `git diff --check`、修改文档的本地链接检查通过。scene_format 的三个 JSON 示例分别校对为 sim-node 3、sim-project 3、sim-scene 2。
- Godot 为 4.7.2。未修改窗口控制 / 显示设置，未运行 --display。

无范围扩展。terrain / camera 原来共享整段地形属性；本次抽出共同的显示 / 碰撞 / 摧毁登记，单独给 terrain 插入 pass_event，避免 camera 意外增加门属性。版本预检只读取清单，完整项目仍由既有 controller 加载。编辑器没有增加执行器或自动删除项目功能。

## 本机一次性清理与 F5 复核

清理时间：`2026-10-15T14:32:03.095441+08:00`，在最终全套验证返回 0 失败之后执行。唯一根目录：

`/Users/zungya/Library/Application Support/Godot/app_userdata/sim-front/`

清理前确认并停止了旧 F5 预览进程 PID 80374（命令指向本仓库的 tests/scenes/workspace_preview.tscn，编辑器 PID 50902）；未停止编辑器，避免旧进程随后把旧项目写回。按 P10 的准确名称 / 前缀匹配删除以下目录，没有扩大到其他位置或其他名称。

| 删除前的目录名 | 文件数 | 字节数 | 结果 |
| --- | ---: | ---: | --- |
| calibration_check_41320_196261_0 | 1 | 2360 | 已删除 |
| calibration_check_45252_199388_0 | 1 | 2360 | 已删除 |
| calibration_check_81273 | 1 | 2360 | 已删除 |
| document_integration_146683 | 14 | 4182 | 已删除 |
| map_tabs_check_85786 | 1 | 2324 | 已删除 |
| previews | 1 | 18236 | 已删除 |
| project_manager_checks_143736 | 0 | 0 | 已删除 |
| project_manager_checks_41311_193872_0 | 1 | 14 | 已删除 |
| project_manager_checks_45243_196442_0 | 1 | 14 | 已删除 |
| storage_asset_project_66755_98859_2 | 0 | 0 | 已删除 |
| storage_asset_source_66755_98920_3 | 1 | 117 | 已删除 |
| storage_path_target_66755_87138_1 | 1 | 16 | 已删除 |
| storage_paths_66755_86689_0 | 3 | 13 | 已删除 |
| storage_roundtrip_66755_99291_4 | 0 | 0 | 已删除 |
| storage_roundtrip_source_66755_99343_5 | 1 | 117 | 已删除 |
| store_check_74939 | 0 | 0 | 已删除 |
| workspace_fixture_41381_223629_0 | 2 | 423706 | 已删除 |
| workspace_fixture_41398_229316_0 | 2 | 423706 | 已删除 |
| workspace_fixture_41504_216162_0 | 2 | 423706 | 已删除 |
| workspace_fixture_44444_260706_0 | 2 | 423706 | 已删除 |
| workspace_fixture_44449_292653_0 | 2 | 423706 | 已删除 |
| workspace_fixture_44454_285764_0 | 2 | 423706 | 已删除 |
| workspace_fixture_45311_224820_0 | 2 | 423706 | 已删除 |
| workspace_fixture_45328_227218_0 | 2 | 423706 | 已删除 |
| workspace_fixture_45430_216504_0 | 2 | 423706 | 已删除 |
| workspace_fixture_46566_228555_0 | 2 | 423706 | 已删除 |
| workspace_fixture_46571_256005_0 | 2 | 423706 | 已删除 |
| workspace_fixture_46576_252726_0 | 2 | 423706 | 已删除 |
| workspace_preview_v2 | 12 | 215109 | 已删除 |

上述 29 项全部删除，清理后匹配项为 0。其余目录 `logs`、`shader_cache`、`vulkan`、`objectdb_snapshots` 的设备号与 inode 在清理前后完全一致；没有删除或重建这些引擎目录。审计文件：`.godot/event-layer/cleanup-audit.json`，包含删除前清单、逐项结果与保留目录身份；终端记录为 `.godot/event-layer/cleanup.log`。

随后用 native Godot 加载 ProjectSettings.application/run/main_scene 指定的 F5 场景（WorkspacePreview 默认参数），通过公开的 project.save 动作保存。实际验证脚本位于 `.godot/event-layer/check_f5.gd`，不是新产品入口；运行日志 `.godot/event-layer/f5-preview.log`：

```text
F5 preview verified: /Users/zungya/Library/Application Support/Godot/app_userdata/sim-front/workspace_preview_v3 · project v3 · nodes v3 · 10 nodes · Event present · grid 45 × 45
```

再次读取磁盘确认 `workspace_preview_v3/project.sim.json` 为版本 3、只有一张地图，10 个固定节点文件均为版本 3，包含 event。清理与复核后根目录仅有上述 4 个引擎目录和新 `workspace_preview_v3`。本机其他位置的用户项目未纳入清理。

## 交接

请 Claude Code 以本报告引入提交为 head，复核 AC1–AC13，重点检查 node_refs 的精确诊断 / 冻结 / 失败原子性、列表菜单 / 排序 / 撤销、两个来源的删除拒绝、detection 显隐与 parent、门预设、版本拒绝入口和磁盘 v3 预览。当前结论是实现与验证完成，未代替独立验收。历史 object-placement 交接不改写。
