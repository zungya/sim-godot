# logic-rules：阶段 2 编辑体验执行汇报

- 任务 ID：logic-rules
- 日期：2026-10-28（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 2 已完成，验证通过，待 Claude Code 验收
- 依据：用户授权「开始阶段 2，按 docs/agent/2026-10-27/001-logic-rules-plan.md 执行」；[原计划](../2026-10-27/001-logic-rules-plan.md)，交接提交 `3e8e6d4dc9ef0408d873ca43e890a8a304458eb1`；[阶段 1 复审](003-logic-rules-phase-1-review.md)（`a3636e1`，R1–R2 已关闭，阶段 1 通过）。
- Git 基线：`a3636e15e192ffcd81efe0047720460d690d3038`。
- 审查目标：实现、测试、正式文档与本报告同提交；实际范围为上述基线至本报告的引入提交，由引入提交解析真实 head。
- 范围：AC2.1–AC2.6；纯编辑器与创建操作，不改格式、schema、仿真语义、观测、协议或张量布局。
- 下一接手者：Claude Code（阶段 2 验收）。

## 完成与证据

| AC | 实现与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC2.1 | LogicRowsEditor / LogicRowEditor / LogicParameterEditor 取代只读列表，三类菜单与参数来自 LogicTypes；引用按 targets / loaded 筛选，阵营取参数 option_labels，通道字段取 signal_payload。支持排序、删除、折叠句子摘要与 100 行上限。修改走事务，数字长按合并并在结束时封口，非法输入恢复且不改身份或历史；折叠不写入节点 | logic_editor_ui 的真实菜单、键入、长按、排序 / 删除单步撤销、非法整数 / 信号名 / 重复字段精确路径、可空出局引用、折叠字节不变与保存重开 | 已完成，待验收 |
| AC2.2 | NodeRulesGroup 位于 Inspector 末尾，从当前规则行引用派生规则名与用途；点击选中规则。文档编辑、引用增删、重命名、撤销 / 重做同步刷新 | logic_templates_ui 的正反向跳转、修改其他节点时刷新、引用删除及撤销恢复；logic_rules_ui 保留具名删除拒绝 | 已完成，待验收 |
| AC2.3 | 各可信模块声明 template_label，来源从 when / actions 的引用参数推导。物品、camera、detection、区域、角色、已加载地形和两种通道均覆盖；SceneOps.add_rule 在同一事务创建、预填与唯一命名，成功后选中规则 | 测试独立列出计划规定的模板清单，逐项真实选择菜单、核对预填、节点数、名称与单步撤销；未加载地形不提供模板 | 已完成，待验收 |
| AC2.4 | NodeReferenceEditor 为规则参数与通用 node_ref 提供「转到」。信号选择器按通道登记提供快速新建，noticeCli 的数量限制带禁用原因；创建通道与设置引用 / 格式字段是一个事务 | 实际点击规则与角色行为树的转到；新建 noticeCli / signalCli、唯一通道禁用且实际点击无变化、一次撤销 / 重做同时恢复通道和规则、同类型保留 payload 与异类型原子换格式 | 已完成，待验收 |
| AC2.5 | 两个新 UI 套件用真实输入覆盖用户流程 1–6、大小窗口、运行锁、选择切换提交和保存重开。README 更新完整用户流程，开发 / 架构 / 格式 / roadmap 同步现状 | 最终 headless / native：logic_editor_ui 各 52 项、logic_templates_ui 各 96 项均通过；两种窗口尺寸均用真实控件输入验证 | 已完成，待验收 |
| AC2.6 | 未改 pysim、schema 副本、内核或协议。core 的变化仅为模板显示元数据、阵营选项标签及编辑事务组合；新增两个套件已登记默认 / native 验证 | 最终 ./tools/verify.sh --native 退出码 0；schema 副本逐字节测试、462 项 pytest 与 154 个真实对拍会话全部通过 | 已完成，待验收 |

## 实现细节与默认处理

- 控件只保存模型绑定、行地址和展开等视图状态。KeyValuesEditor 增加只读 getter 绑定，供物品与信号字段共用；候选只在表单提交时复制，提交后仍由既有事务规范化、冻结。
- 添加需要引用的行时预填首个符合声明的目标；没有可用对象时置灰并提示先创建对象。发送信号尚无通道时先在表单中选择 / 新建通道，再一次性提交有效行，不把缺失必填引用的中间态写入场景。
- 同类型通道切换与快速新建保留已写 payload；切换通道类型时一起换成新格式的登记默认值，撤销恢复原完整内容。
- 规则反向引用的用途取登记的模板标签或类型标签，阵营摘要不再写死中文，信号摘要逐个显示通道字段，处理阶段 1 复审保留的非阻塞编辑说明。
- 修正 Inspector 在撤销新建节点、选择已由上下文恢复时的解绑顺序，避免继续绑定已移除的规则；数字控件刷新保持当前可见性，长按不会因重新绑定而中断；反向引用关系不变时复用按钮，提交名称后的同一次点击仍能跳转。
- 版本仍为 sim-node / sim-project / sim-scene / sim-protocol = 8 / 8 / 7 / 4。没有增加模型字段或运行状态。

## 验证与偏差

- 局部命令 `./tools/verify.sh --native logic_editor_ui logic_templates_ui logic_rules_ui behavior_format_ui object_signals` 通过，涵盖共用引用与键值控件的原有用户。日志 `.godot/logic-phase-2-native-local.log`。
- 追加可空角色引用与重复 payload 字段的拒绝用例时，首次全量中的新测试把第二行写成索引 2。对应套件立即退出，整轮在 headless 阶段主动停止；修正测试索引后 `./tools/verify.sh logic_editor_ui` 52 项通过，再重新运行完整 native。中止记录 `.godot/logic-rules-phase-2/full-native-interrupted.log`，局部最终记录 `editor-final-local.log`；不将中止轮计为全量通过。
- 焦点边界探针发现，实体名称未提交时点击反向引用，刷新重建按钮会吞掉该次跳转。修正为按规则 id / 参数路径复用按钮，正式用例已覆盖；`./tools/verify.sh --native logic_templates_ui` 的 headless / native 各 96 项均通过（`templates-final-local.log`）。修复前正在运行的全量主动停止，记录 `full-native-pre-focus-fix.log`，随后再次完整验证。
- 最终命令 `./tools/verify.sh --native`；日志 `.godot/logic-rules-phase-2/full-native.log`；退出码 0。59 个 headless、36 个 native 共 95 个 Godot 套件、11,064 项检查全部通过；资源导入通过，全部相关日志无 SCRIPT ERROR / ERROR。Python 462 项测试全部通过，耗时 161.21 秒。汇总 `verification-summary.json`。
- 真实对拍为 120 个随机、34 个定点会话，308 回合、13,950 条服务端消息全部逐字节一致；时机 / 条件 / 动作覆盖仍完整。原始 `.godot/pysim-parity/summary.json`，本轮副本 `.godot/logic-rules-phase-2/parity-summary.json`。
- 本阶段没有影响策略输入或张量语义，未另行运行可选 torch 套件。Python 源码与测试没有变更，最终默认流程已通过真实 Godot 对拍。
- 变更 Markdown 的 203 个本地链接 / 锚点检查通过（`links.json`），`git diff --check` 通过。计划、阶段 1 执行 / 返工 / 复审均保持冻结。
- 无新增产品范围，无未决需求；实现完成与最终验收结论分开记录。

## 交接

请 Claude Code 按本报告引入提交验收 AC2.1–AC2.6，重点核对声明驱动的控件 / 模板、反向引用刷新、通道快速新建与格式切换的事务原子性、连续输入与非法输入后的历史、运行只读、960×600 / 1440×900 的真实操作，以及导出 / schema / pysim 对拍未变化。阶段 2 的通过结论由独立验收记录给出。
