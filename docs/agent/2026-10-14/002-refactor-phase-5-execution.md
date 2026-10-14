# 阶段 5：损坏场景修复与诊断视图

审查范围 `refactor-p4..refactor-p5`。阶段 4 验收已提交为 `2b17043`；阶段 5 首个实施提交为 `c5c7ad9`，先处理 X1–X4，随后完成本阶段主体。

## 完成内容

### 首个提交：阶段 4 验收修复 X1–X4

- X1：浮点 / vec2 的 SpinBox 步长为 0，箭头增量另设。向量每个分量独立提交，另一个分量直接取冻结节点中的值。真实输入覆盖多位小数、未编辑字段保存不变和一次撤销。
- X2：显示名、数值后缀与枚举项显示名放入 PropertySpec / NodeTypes；通用行读取注册表，不再按属性名分支。测试使用新属性名检查显示元数据，保留既有单位。
- X3：本阶段触及的汇总断言记录失败项，Inspector 布局失败消息列出窗口尺寸；后续新增汇总检查沿用此方式。
- X4：EditorContext 在 document_edited / document_replaced 前恢复选择，在信号之后再发 selection_changed。状态层回归在撤销新建节点的 document_edited 回调中读取 map，并核对信号顺序；删除 ScriptController 的临时选择缺失判断。
- 用户要求测试报错即停：VerifySuite 的断言失败直接 abort，日志钩子捕获运行 / 脚本错误后结束；保留 20 秒无进展检测与 runner 的最终时限。错误探针验证非零退出、报告失败项 / 文件行号，并清理临时目录，不等待 finish。

首个提交验证：editor_state 633 项、terrain_inspector headless / native 各 35 项，全部通过。故意触发断言失败 / 脚本错误的探针分别在 0.16 / 0.17 秒内以退出码 1 结束，临时目录清理。日志在 `.godot/phase5/x1-x4.log`（editor_state 最终通过）、`x1-native.log` 与 `abort-{assertion,script}.log`。开发中一次测试局部变量重名导致解析失败，进程立即退出，改名后回归通过。

### 损坏场景修复与诊断视图

- ScriptController 对损坏文档使用 `disk_texts[id]` 建立草稿基线，开放编辑 / 应用 / 放弃，继续调用既有 validate_drafts / apply_drafts。原文、草稿与正常模型不混用；修复前 document 为 null，只有整套原文叠加草稿通过解码后才整体替换。放弃恢复最初磁盘文本，其他节点草稿保持不变。
- SceneTreePanel 从 NodeCodec.outline 读取当前原文 / 草稿的身份、类型、parent。固定节点始终在注册表位置；能解析的对象按声明的 parent 组织，无法解析或父链无法组织的对象挂在根下并标红，所有已有源文件仍可选。没有按名称推测类型或构造替代模型。缺少源文本的固定行不提供编辑按钮；损坏地图的右键菜单保留删除地图。
- outline 是派生渲染缓存，诊断变化但 outline 未变时只更新颜色和提示，避免防抖校验关闭正在操作的右键菜单。父链缺失 / 循环的处理只保证树可组织并让原文可访问，不修改数据或另做模型校验。
- ValidationPanel 的静态布局包含汇总、错误 / 警告筛选和两列 Tree；显示项目级与当前场景诊断，按节点 ID 分组，提供文件 / 行号 / 字段提示。点击可定位诊断经 context.reveal 打开 Script 并移动光标；项目级无节点诊断展示但不伪造定位。
- Output 继续显示所有场景，计数按当前 severity 筛选；两面板提供 visible_diagnostics 公共查询，与各自实际筛选结果一致。相同场景范围和 severity 条件下数量相同，清日志不删除诊断。Validation 不显示非活动场景的错误。
- MapView 对底图加载失败的正常文档显示「无底图」，保留文档、网格与已有数据；对应 scene 通道诊断可定位。恢复资产并 Revert 后纹理和状态恢复。损坏 JSON 与底图缺失仍是不同的状态。
- ToolbarPanel、TerrainPanel、ViewportWorkspace 补充 document_replaced 绑定，修复后即使选择 ID 不变，也能立即恢复工具、种类和条件 Terrain 页。
- UIFixture 根据 Tree 按钮 ID 查实际按钮下标，覆盖损坏行只有文本按钮的情况；嵌入窗口坐标使用父 Viewport 的逻辑坐标，独立 OS 窗口继续使用各自内容变换。960×640 缩放窗口的右键菜单与删除确认均以真实输入验证。
- document_edgecases 保留阶段 4 的只读图片几何、非活动草稿、外部指纹、status 与导入失败等 15 项，补回阶段 4 暂缓的完整恢复流程；新增原生变体并加入 verify.sh。没有添加截图或新测试套件。

## 验证

Godot 4.7.2 / macOS / Forward+。最终 `./tools/verify.sh --native` 导入、**25 组 headless、15 组原生全部 PASS**，分别 **5427 / 986 checks，0 failures**。按 runner 当前套件列表逐项核对最终日志，无 SCRIPT ERROR / ERROR。没有修改窗口控制 / 显示设置，未运行 --display。

| 套件 | 阶段 4 headless | 阶段 5 headless | 阶段 5 native |
| --- | ---: | ---: | ---: |
| headless | 38 | 38 | — |
| project | 2791 | 2823 | — |
| display | 4 | 4 | 未运行 |
| project_manager | 19 | 19 | — |
| basemap_loader | 30 | 30 | — |
| grid_calibration | 21 | 21 | 24 |
| grid_window_layout | 45 | 45 | 46 |
| map_tabs | 13 | 13 | 13 |
| workspace_preview | 10 | 10 | — |
| scene_layers | 13 | 13 | 15 |
| scene_context | 18 | 18 | 18 |
| terrain_panel | 19 | 19 | 20 |
| terrain_editing | 20 | 20 | 25 |
| terrain_shapes | 17 | 17 | 17 |
| terrain_inspector | 31 | 35 | 35 |
| terrain_occupancy | 14 | 14 | 14 |
| node_document_ui | 25 | 25 | 25 |
| scene_documents | 14 | 14 | 14 |
| document_edgecases | 15 | 42 | 42（新增原生变体） |
| strict_json | 61 | 61 | — |
| scene_model | 502 | 502 | — |
| node_codec | 456 | 456 | — |
| project_storage | 510 | 510 | — |
| editor_state | 632 | 633 | 633 |
| workspace_slice | 45 | 45 | 45 |

project 的 +32 来自 Validation 静态节点布局的资源扫描，扫描规则未缩小。terrain_inspector 的 +4 覆盖 X1 / X2；editor_state 的 +1 覆盖 X4。document_edgecases 的 +27 是修复与诊断集成检查，按文件 ID / 窗口尺寸汇总的失败消息列出具体失败项。其他检查数不变。

新增集成覆盖：所有损坏场景源文本逐项经真实文本图标打开并核对；固定位置、未知类型声明的 parent、自循环和 id 不匹配；Validation / Output 数量、筛选、实际定位与日志清理；部分修复失败不修改；放弃合法依赖原文 / 损坏 Grid 原文；修复前保存保留清单；多节点整体修复、空历史、修改标记与面板恢复；新 revision 保留旧坏文件；保存关闭重开深度相等；非活动诊断隔离；资产缺失 / 恢复；清单损坏 / notice / 恢复；两个窗口比例的底部布局；损坏地图删除确认、scene / draft 清理、待校验计时不重新引入诊断与空项目保存。

最终日志 `.godot/phase5/final-native.log`，逐组日志 `.godot/verification/`；局部修复回归 `.godot/phase5/repair-native.log`。开发中的失败套件均自行立即退出，未出现等待 runner 上限的情况；临时项目由 VerifySuite 统一清理。

## 偏差

- PropertySpec 新增 suffix 和 option_labels 作为显示元数据，补充到 design.md 4.1；它们不进入节点 JSON，不改变模型字段或格式版本。
- 为遵循用户「测试报错直接结束」的要求，普通断言也立即 abort，覆盖了验收版辅助代码原先「普通断言照常跑完」的行为。runner 仍汇报其他独立套件的结果；失败的 Godot 进程立即退出。
- Validation 只显示项目 / 当前场景，Output 按设计保留所有场景。比较计数时使用相同作用域和 severity 筛选，没有让 Output 隐藏其他文档的问题。
- 损坏父链无法组织时保留到根下，标红原文入口；没有给模型修复父节点。缺失原文的固定行保持固定位置，但不建立虚构文本。
- 阶段 6 工具拆分、阶段 7 快捷键统一和后续导出 / 最终文档重写未提前实施。development.md 只同步阶段状态、恢复行为与出错即停说明。

## 验收自查

- [x] 第一个提交完成 X1–X4；各有回归验证。
- [x] 损坏文档全量原文保留、可编辑与定位；outline 不推测类型，没有替代模型。
- [x] 修复失败不提交；成功后整体替换、保存写新文件，旧坏文件保留；保存前禁止损坏文档提交。
- [x] Discard 恢复磁盘原文，保留其他草稿。
- [x] 清单损坏没有文档，项目级诊断可见、保存阻止；磁盘修复后 Revert 恢复。
- [x] 删除损坏文档清理 scene / draft 通道，待校验计时不会重新写入。
- [x] Validation / Output 在同一筛选条件下诊断数量一致，两个入口均由真实点击定位。
- [x] 旧 document_edgecases 覆盖保留或按 D3 改写；新增完整修复与原生变体。
- [x] 全部 headless / native 通过；跨模块私有访问和旧模块引用扫描为空，git diff --check 通过。

## 遗留问题

没有已知阶段 5 阻塞项。等待阶段 5 验收，之后按 phases.md 进入阶段 6。
