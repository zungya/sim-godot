# interaction-rules：阶段 1 规则内核、格式与协议 v3 执行汇报

- 任务 ID：interaction-rules
- 日期：2026-10-19（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：实现与验证完成；待 Claude Code 独立验收
- 授权：用户「开始阶段 1，按 docs/agent/2026-10-19/001-interaction-rules-plan.md 执行」
- 依据：[已确认计划](001-interaction-rules-plan.md)（提交 7e4087e70559dc9b0c7e448eec701520a65e1bc9）的阶段 1、D1–D12 / P1–P13
- Git 基线：7e4087e70559dc9b0c7e448eec701520a65e1bc9（计划记录的前序验收基线为 e7ef67293e799bbb62619500969d0ce19de60704）
- 审查目标：代码、测试、正式文档、索引与本汇报同提交；实际 head 由本汇报引入提交解析，不预填自身 SHA
- 下一接手者：Claude Code（独立核对 AC1.1–AC1.11）

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC1.1 | Map 五项属性的顺序、默认值、范围、标签、分组、sim 与所属规则由模块登记。PropertySpec.rule 同步到 schema；v7 缺失新属性逐项 PROPERTY_DEFAULTED，Script 仍严格拒绝。所选 / 未选规则非默认值都保存在节点文本中 | scene_model 915、node_codec 829、project_storage 551、scene_export 52 项；新增 Map 注册、拒绝 / 精确行号、五项缺省；存储全属性往返与规范化后复用节点。interaction_rules_ui 真实打开缺省项目，确认 5 warning、修改标记、保存清除修改及再次保存节点字节稳定 | 已完成，待独立验收 |
| AC1.2 | Inspector 按专属规则隐藏分组，过滤也不能显示非当前设置；切换保留原值，一个撤销步骤。SceneExport 在 grid 后增加 rule，仅输出所选设置，键按 type 与登记顺序；节点 / 项目 / 导出仍为 7 / 7 / 6 | scene_export 分别核对 none / capture / fps 的完整 rule 字节顺序与 dormant 值；interaction_rules_ui 用真实枚举、整数、撤销和保存重开核对 | 已完成，待独立验收 |
| AC1.3 | NoneRule 无动作或额外状态；调度、碰撞、行为树与观测保持原行为。无规则消息新增 hello.scene.rule、world.state.characters.exists，并升协议版本；保留原有错误文字 | 现有 simulation、simulation_phase_2、behavior_runtime、behavior_simulation、sim_observation、sim_protocol 等全量回归；文档完整交换逐字节核对。独立参考模型比对交由 Claude Code，不冒充已完成的独立验收 | 已完成，待独立验收 |
| AC1.4 | CaptureRule 在移动 / jump 完成后判定目标格，包括被挡住的移动；捕方或逃方发起均处理。目标遍历用文档顺序，被抓立即取消后续动作，初始重合 / 同阵营 / 越界不抓 | interaction_rules：两种捕方阵营、双方发起、成功 / 被挡住、jump、多逃方及多捕方同格、Priority 与文档顺序区分、取消同刻待完成动作、初始重合 / wait / 越界拒绝 | 已完成，待独立验收 |
| AC1.5 | FpsRule 统一 health / attack 定义，物理视野内选最近敌人并按文档顺序平局；目标锁定，完成不复查距离 / 视野。伤害最低 0，首个致零者保留；同刻 health=0 仍在场并完成动作，时刻末按 Priority 出局 | interaction_rules：三档观测下遮挡、友军与范围、目标平局 / 跳离、3 quota / Quota 2 的 90 单位完成、定制 health / 伤害、互相致死、零 health 仍移动 / 被再次攻击、早先分数时刻出局导致 target_missing | 已完成，待独立验收 |
| AC1.6 | 公共 eliminate 移除角色、清理待动作 / waiting、停止行为树路径，按拾取顺序恢复物品到出局格；检测退出与触发保持原规则。其他角色 last_enemy 保留；已出局者无视野、不占格、不出现在 seen / global，world.state 保留身份 | interaction_rules：eliminated → drop → drop → exit / 触发顺序，重拾两件物品与再次触发，掉落物可摧毁，最后位置 / 朝向 / 空 carried、占位与视野、记忆保留；interaction_protocol 验证请求移除与世界字段 | 已完成，待独立验收 |
| AC1.7 | 协议 v3 的 health / exists 字段顺序、共享 attack、eliminated / drop 事件、observe eliminated 错误、终局 world 与游标、reset / close 完成。终局在整个时刻结束后生成，不再推进或发空 request。CLI 保留连接等待 reset / close | interaction_protocol 37 项（含真实 TCP 与两次逐字节记录）；sim_protocol 77 项（完整文档交换逐字节一致）；sim_runner 44 项（真实子进程终局、reset、close 与 Python v3 示例两回合自然出局） | 已完成，待独立验收 |
| AC1.8 | 行为树格式与参数菜单允许 act(attack)，角色 actions 数据仍只允许八种标准动作。act 使用统一可用列表，非 fps 中失败可回退；原巡逻守卫能追击并触发捕获 | scene_model 验证 attack 在 action_list 拒绝、在 act 接受；interaction_rules 三种规则的 act 分支、patrol_guard 抓捕及记忆保留；既有行为树套件回归 | 已完成，待独立验收 |
| AC1.9 | 静态运行页签增加 attack，原控制路径提交。出局角色的标记、视野、路线均隐藏；Output 记录攻击 / 抓捕 / 出局。自动结束先 flush 最后日志与发送 ended，再断开 / 还原编辑态 | interaction_rules_ui：headless 26 / native 27 项，真实按钮与 TCP、原生消失像素、末次 Output 日志、模型 / 历史 / 文件指纹隔离、停止与自动结束恢复 | 已完成，待独立验收 |
| AC1.10 | 新增 interaction_rules.md 写全选择、字段、固定结算顺序、capture、fps、出局 / 掉落 / 检测、终局与当前界面；README、scene_format、sim_protocol、behavior_tree、architecture、development、roadmap、文档导航及 Python 示例同步 | 完整交换示例由 sim_protocol 按实际序列化逐字节检查；本地链接 / 锚点提交前检查。规则独立参考模型由 Claude Code 验收 | 已完成，待独立验收 |
| AC1.11 | 新增 interaction_rules、interaction_protocol、interaction_rules_ui 登记 verify.sh（后者含 native）；共用 InteractionFixture 只用于临时有效项目。新资源生成 uid，未移动 / 删除既有资源 | 全量 88 套件 / 10,634 检查 / 0 失败，见下节 | 已完成，待独立验收 |

## 模块与范围

- InteractionRules 是可信规则登记表，NoneRule / CaptureRule / FpsRule 各提供 id、显示名、Map PropertySpec、动作名与运行实例。基类固定 setup / actions / complete_action / after_action / after_time / character_fields，传入内核公共接口，不持有内核引用。规则钩子不直接声明 Simulation 类型，避免 NodeTypes 初始化登记时形成加载依赖环。
- Simulation 只增加统一钩子、可用动作合并、eliminate、record_rule_event 与全部外部角色出局检查。capture / fps 的选择、目标、伤害和规则专有状态都在模块内；无需在宿主重复实现。规则事件字段复制后按插入顺序进入世界投影，角色事件仍限 action / enter / exit。
- Inspector 复用登记的枚举和严格整数；所属规则过滤为通用逻辑。behavior_tree 允许登记规则动作，角色 action_list 保持原名单。没有新增固定节点、迁移或旧版协议兼容路径。
- 本次仅阶段 1。阶段 2 的 Action 栏同步 attack 行、运行页签 health / 已出局原因尚未实现，正式文档已标明。

## 验证与偏差

- 最终 `./tools/verify.sh --native`（Godot 4.7.2）：**55 个 headless、33 个 native，共 88 个套件、10,634 项检查，0 失败**。导入及全部套件日志无 SCRIPT ERROR / ERROR；完整日志 `.godot/interaction-rules-1/full-native.log`，逐套件副本 `verification-final/`，汇总 `summary.json`。随后单独复跑 sim_protocol（77 项）通过，核对保留原无规则错误文字后的最终协议代码。
- 局部新套件：interaction_rules 51 项；interaction_protocol 37 项；interaction_rules_ui 26 / 27 项（headless / native）。原生 terrain_inspector 41 项单独复跑通过，确认加载顺序修复；sim_runner 44 项包括实际执行 Python v3 示例（两回合 reason=eliminated、reset、close），其项目指纹不变。
- 数据夹具为 node_codec、project_storage、scene_export 加入未选中的 capture_catcher=blue 和选中的 fps=7 / 3 / 2；缺省存储夹具同时删除 Map 五项规则属性、visible 与 terrain.opacity，核对 7 条精确 warning 以及规范化节点复用。节点字节稳定不要求每次保存生成相同清单 revision。
- 开发中修正：参数类型推断、未知动作拒绝用例更新为 fly、文档协议示例增加 rule / v3。测试夹具修正空事务没有 SceneEdit 的用法、可摧毁物品显式设置，以及第二次保存误将清单 revision 指纹当作节点字节稳定的断言。
- 首轮全量发现 terrain_inspector 的脚本加载顺序可触发规则模块 ID 尚未就绪；已解除模块钩子到 Simulation 类的初始化依赖，headless / native 均复跑通过。失败日志保留在 `.godot/interaction-rules-1/full-native-first.log`。失败未作为验收通过；最终结果以下方日志为准。
- `git diff --check` 通过；11 份变更 Markdown 的 212 个本地链接 / 锚点检查通过，结果 `.godot/interaction-rules-1/document-links.json`。
- 没有需求或格式范围偏差，未修改已交接的 001 计划，没有向其他聊天发送消息。

## 交接

请 Claude Code 从本报告引入提交解析 head，以上述基线审查 AC1.1–AC1.11，独立核对规则与协议记录。重点为同刻 health=0 角色仍能完成动作、capture 立即取消后续动作、文档顺序 / Priority 区分、检测退出与掉落事件顺序、最后世界游标和编辑器日志 / 终局消息排空。阶段 1 验收通过后，再由用户授权阶段 2。
