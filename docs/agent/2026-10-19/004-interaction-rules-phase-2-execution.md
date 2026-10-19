# interaction-rules：阶段 2 执行汇报

- 任务 ID：interaction-rules
- 日期：2026-10-19（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：实现完成，待 Claude Code 独立验收
- 执行授权：用户「开始阶段 2（Action 栏的 attack 行、‘运行’页签的 health 和出局状态）」。
- 依据：[计划](001-interaction-rules-plan.md)（交接时的提交 `7e4087e70559dc9b0c7e448eec701520a65e1bc9`）阶段 2、[阶段 1 验收单](003-interaction-rules-phase-1-review.md)（提交 `106396b6deee193f45a264e342a4d68f24404756`）。
- Git 基线：`106396b6deee193f45a264e342a4d68f24404756`，开始时工作区干净。
- 审查目标：代码、测试、正式文档、本汇报和索引同提交；实际 head 由本文件的引入提交解析，不预填自身 SHA。审查范围为上述基线到该提交。
- 下一接手者：Claude Code（独立验收 AC2.1–AC2.3）。

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC2.1 | fps 角色 Action 栏末尾的独立静态只读 attack 行显示耗时 / 伤害，提示在地图 fps 设置中修改；Map 编辑、规则切换及撤销 / 重做立即刷新已打开的角色 Inspector。共享行不进入 actions，不提供单独编辑、添加或删除；非 fps 隐藏 | 新增 interaction_rules_phase_2_ui：真实 Map 表单、标准动作编辑 / 添加、已绑定角色的 Map 依赖刷新、单步撤销 / 重做、两种非 fps 规则、第二个角色、大小窗口及正常项目保存 | 已完成，待独立验收 |
| AC2.2 | 运行页签优先展示所选角色，未选中角色时取当前待输入角色；fps 显示实时 health，出局者保留 0，并显示击倒 / 抓捕原因、对方名称与精确出局 tick。其他非当前输入角色按钮禁用，出局者没有动作按钮；停止清空新增显示，重开与 reset 重建状态 | 新套件以真实 attack / wait / right 按钮验证 health 4 → 2 → 0、选择 / 回退、禁止误提交、两类出局、重开、真实 TCP reset、原生文本像素、模型 / 历史 / 磁盘不变 | 已完成，待独立验收 |
| AC2.3 | README 补充共享 attack 和运行查看方式；同步交互规则、格式、架构、开发与路线图。新套件登记 verify.sh 的 headless / native 两份清单 | 专项、受影响套件与全量 native 验证通过，文档链接有效 | 已完成，待独立验收 |

## 实现说明

- ActionListEditor 的共享行直接读取冻结的 Map 属性，不持有另一份动作配置。Inspector 收到 Map 的 document_edited 时只调用 bind_rule 更新共享行；不会重置正在输入、尚未提交的标准动作耗时，专项覆盖该输入继续正常提交。
- Simulation 新增公共 elimination 查询，返回独立的 time / by / cause / message 快照；eliminate 时记录，随新内核重建。界面无需扫描逐渐增长的世界事件，也不读取私有规则状态。health 仍来自规则的 character_fields。
- SimulationPanel 的 health / 出局 Label 由相邻 .tscn 静态维护，显示名称、携带物品、上个动作及动作按钮与当前展示角色保持一致。原有开始 / 新输入时自动选择待输入角色的行为保留。
- 本阶段未改变节点 / 项目 v7、场景导出 v6、协议 v3 或任何结算规则；新增查询只供运行展示，不进入保存、导出或协议字段。

## 阶段 1 非阻塞说明的处理

1. 已按验收单说明 1 将 interaction_rules.md 改为「先是自身 actions 中的标准动作」，避免误读成所有八种动作默认可用。
2. 说明 2 的类初始化环约束保留：规则钩子没有新增对 Simulation 的类型声明。
3. 说明 3 的 global 等级观测耗时仍留待以后需要时处理，本阶段没有扩大到观测性能改造。

## 验证与偏差

- `./tools/verify.sh --native interaction_rules_phase_2_ui character simulation_ui sim_interface_ui behavior_ui interaction_rules_ui`：6 个 headless 与 6 个 native 套件通过，覆盖角色标准动作、运行输入 / 锁定、混合外部输入、行为树显示及阶段 1 规则界面。之后细化 Map 依赖刷新以保留未提交标准动作输入。
- 最终专项 `./tools/verify.sh --native interaction_rules_phase_2_ui`：headless **43** 项、native **44** 项，均为 0 failures。日志：`.godot/interaction-rules-2/targeted-final.log`。
- 全量 `./tools/verify.sh --native`：Godot 4.7.2，**56 个 headless + 34 个 native = 90 个套件，10,799 项检查，0 failures / 0 failed suites**。资源导入通过，最终各套件日志无 SCRIPT ERROR / ERROR。汇总日志：`.godot/interaction-rules-2/full-native.log`；91 份本轮日志（含 import）：`.godot/interaction-rules-2/verification-final/`；统计：`.godot/interaction-rules-2/summary.json`。
- `git diff --check` 通过；8 份变更 Markdown 的 186 个本地链接与锚点检查通过，结果：`.godot/interaction-rules-2/document-links.json`。
- 首轮专项的 TCP 夹具漏传 start 必填的 world_state，被协议正确拒绝；夹具随后误读错误消息的 time，两个测试进程被 VerifySuite 立即终止。已补 world_state=false，后续专项通过；初始日志保留在 `.godot/interaction-rules-2/first-targeted/`。未改变协议校验。
- 本阶段没有修改窗口模式 / 显示设置，未运行 `--display`；原生测试只在内存读取像素，没有生成截图文件。自动生成缓存、探针和日志均在 `.godot/`。
- 无需求或格式偏差；本汇报中的实现完成不替代 Claude Code 的独立验收。

## 交接

请从本报告引入提交取得实际 head，审查 `106396b6deee193f45a264e342a4d68f24404756..head`。重点核对 AC2.1 的真实输入与 Map 依赖刷新、AC2.2 的角色选择和输入边界，以及停止 / reset 后无旧 health 或出局说明；结合原生窗口像素与全量验证证据形成阶段 2 验收单。
