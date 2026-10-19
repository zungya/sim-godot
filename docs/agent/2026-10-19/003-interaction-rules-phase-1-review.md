# interaction-rules：阶段 1 验收

- 任务 ID：interaction-rules
- 日期：2026-10-19（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 1）
- 依据：[计划](001-interaction-rules-plan.md)（交接时的提交 7e4087e）；[Codex 阶段 1 执行汇报](002-interaction-rules-phase-1-execution.md)
- Git 基线：7e4087e70559dc9b0c7e448eec701520a65e1bc9
- 审查目标：8c6943b8f7f559306341a5da8d14c941c9816212（interaction-rules 阶段 1 执行提交）
- 下一接手者：用户（向 Codex 下达阶段 2 执行指令）

## 审查范围

7e4087e..8c6943b 的 51 个文件：

- core：规则登记表 InteractionRules 与 NoneRule、CaptureRule、FpsRule 三个模块，基类 InteractionRule 的固定钩子；PropertySpec.rule；NodeTypes 从登记表取 Map 属性；SceneExport 的 rule 对象与 schema 标记；行为树 act 允许规则动作。
- 内核：Simulation 合并可用动作、调用规则钩子，新增 eliminate、record_rule_event、external_eliminated，出局角色退出调度、占位、视野与检测；SimulationObservation 的 health、exists 与规则事件投影；SimulationProtocol 升为 v3，增加自动结束与 observe 出局错误。
- 宿主与界面：编辑器宿主处理自动结束并先排出日志；运行页签增加 attack 按钮；画布不画出局角色的路线；Inspector 按所属规则过滤。
- 测试：新增 interaction_rules、interaction_protocol、interaction_rules_ui 与 InteractionFixture，修改 7 个现有套件与 verify.sh；Python 示例客户端改为 v3。
- 文档：新建 interaction_rules.md；scene_format、sim_protocol、behavior_tree、README、architecture、development、roadmap、文档导航。

逐行阅读差异，对照计划的 D1–D12、P1–P13 与 AC1.1–AC1.11。另做六项独立核对：

1. 重跑 `./tools/verify.sh --native`。
2. 在 behavior-tree 阶段 2 的参考模型上，按计划与 interaction_rules.md 独立加入两个规则、出局、掉落与自动结束，与命令行运行器逐字节比对随机项目和定点场景。
3. 对参考模型做 18 种规则变异，确认比对能发现每一种。
4. 在进程内比对编辑器模式与命令行模式的协议。
5. 用 behavior-tree 阶段 2 的无规则项目重跑命令行，与当时的消息记录比对。
6. 探针抽查 schema、导出的 rule 对象和旧项目补默认值。

## 结论

通过。AC1.1–AC1.11 全部满足，没有需要返工的问题。

| AC | 核对结果 |
| --- | --- |
| AC1.1 | 满足。Map 五项属性的顺序、默认值、范围、分组、标签、sim 与所属规则符合计划；schema 只给 capture_catcher 与三项 fps 设置标出所属规则；行为树阶段 2 留下的 v7 项目打开时恰好报五条 PROPERTY_DEFAULTED；往返、第二次保存与拒绝由套件覆盖 |
| AC1.2 | 满足。Inspector 按所属规则隐藏分组，过滤也显示不出未选规则；导出顶层顺序为 format、version、uid、name、grid、rule、nodes，三种 rule 对象只含所选规则的设置（探针输出 `{"type":"none"}`、`{"type":"capture","catcher":"blue"}`、`{"type":"fps","health":9,"attack_quota":1,"attack_damage":1}`）；sim-scene 仍为 6 |
| AC1.3 | 满足。behavior-tree 阶段 2 的 100 个无规则项目在新 head 重跑命令行，只抹平计划列出的三处差异（版本号、hello.scene.rule、world.state.characters.exists）后，100 份消息记录与当时逐字节相同；同时与参考模型一致 |
| AC1.4 | 满足。参考模型核对了两种发起方向、被挡住与成功的移动、jump（终点被占与终点上是不占位的逃方两种）、多个逃方同格按文档顺序出局、逃方撞进两个捕方时 by 为文档顺序最前者、被抓后同刻待完成动作作废；变异测试能发现「只算捕方发起」「只算被挡住的移动」「忽略 jump」「按 Priority 抓多个逃方」 |
| AC1.5 | 满足。参考模型核对了 attack 的可用条件、等距目标按文档顺序、锁定后目标走出视野仍命中、目标已出局时 target_missing、自定义耗时与伤害、同一时刻互相击倒（两人在时刻末按 Priority 依次出局）、对已降到 0 的目标再次攻击仍成功、降到 0 的角色当刻仍完成移动后在新位置掉落；变异测试能发现「降到 0 立即出局」「时刻末逆序出局」「每次出局都单独检测」「按 Priority 或欧氏距离选目标」「完成时判定命中」「by 取最后一次攻击」「attack 排在最前」 |
| AC1.6 | 满足。参考模型核对了出局后不占格、不被看到、不进入请求阶段；物品按拾取顺序掉落在出局格，可被再次拾取并照常触发拾取事件；检测把出局者视为离开，出局触发 camera 的离开触发并开门；变异测试能发现「掉落在 eliminated 之前」「逆序掉落」「掉在初始位置」「出局不产生 exit」 |
| AC1.7 | 满足。v3 的字段、顺序、attack 动作与 reason、eliminated / drop 事件、ended eliminated 附 world、observe 出局错误都与参考模型逐字节一致；变异测试能发现「ended 不带终局事件」「出局后立即结束而不结算完本时刻」；示例客户端检查 v3，由 sim_runner 实际运行 |
| AC1.8 | 满足。随机项目中至少四分之一的树用 act(attack)，fps 中按可用动作攻击、其他规则中失败转入后续分支；追逃中的巡逻守卫追上逃方即抓到，均与参考模型一致 |
| AC1.9 | 满足。interaction_rules_ui 以真实按钮、TCP 与 native 像素覆盖 attack 按钮、出局角色消失、Output 记录、自动结束及运行后模型 / 历史 / 磁盘不变；我的全量运行中该套件 headless 26 项、native 27 项通过 |
| AC1.10 | 满足。interaction_rules.md 写全规则：参考模型按文档实现后与内核逐字节一致；其他文档同步，链接有效 |
| AC1.11 | 满足。新套件登记 verify.sh；全量验证见「验收证据」 |

### 参考模型核对

- 随机项目：120 个，网格 6–12；规则为无 30、追逃 52、fps 38，追逃的捕方与 fps 设置随机（health 1–4、耗时与伤害 1–3）。每个项目 3–6 个角色，第一个为 formatInput，其余约七成用行为树；树中约四分之一为「看见敌人就 attack，否则巡逻」，其余为四个模板或随机树（act 可选 attack）；另含可拾取物品、camera、detection、门与 timer。
- 结果：120 个会话共 13,877 条消息与参考模型逐字节一致；前 3 个会话重跑记录相同。覆盖抓捕出局 106 次（捕方发起 52、逃方发起 54）、击倒出局 122 次、attack 成功 298 次与 target_missing 8 次、自动结束 20 次（8 次附 state）、出局后立即触发 exit 42 次、observe 出局错误 1 次。
- 定点场景：随机项目里没有出现同刻互相击倒、一步抓到多个逃方、jump 抓捕、等距攻击目标，掉落也只有 2 次，所以另建 10 个定点场景，全部与参考模型逐字节一致：
  1. 同一时刻互相击倒。
  2. 同一时刻两人被击倒，按 Priority 依次出局并掉落，之后统一检测：第一人离开 camera 范围触发开门，第二人不再重复开门；第三个角色随后再拾取掉落物，拾取提示再次触发。
  3. 捕方一步抓到同格的两个逃方，出局顺序按文档顺序而非 Priority。
  4. 逃方撞进两个捕方所在格。
  5. 唯一的外部角色在一个时刻中途被抓，同刻之后的动作仍进入 ended 的 world。
  6. 两次攻击同时打中一个目标，目标当刻仍完成移动，在新位置掉落。
  7. 慢速攻击锁定后目标走出攻击者视野，仍然命中。
  8. 目标在更早的分数时刻出局，后到的两次攻击都是 target_missing。
  9. jump 终点被占与终点上是不占位的逃方，两种都抓到。
  10. 等距的两个敌人中按文档顺序选目标。
- 变异测试：18 种规则改动全部被发现，见上表 AC1.4–AC1.7，其中 6 种只由定点场景发现。
- 编辑器与命令行：在进程内对 120 个随机项目分别用两种模式的协议驱动（编辑器模式中 directInput 立即提交 wait），13,391 条消息逐字节相同，其中 9 次自动结束。

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head 8c6943b）：55 个 headless、33 个 native 共 88 个套件，10,634 项检查全部通过，总数与汇报一致；日志中没有 SCRIPT ERROR / ERROR；结束后用户数据目录只有引擎目录和 workspace_preview_v7。日志在 `.godot/interaction-rules-review/p1/full-native.log`。
- `git diff --check 7e4087e..8c6943b` 通过；11 份变更文档的 212 个本地链接与锚点有效。
- 参考模型、会话记录、定点场景、变异测试与各探针在 `.godot/interaction-rules-review/p1/`，不纳入 Git。

## 非阻塞说明

1. interaction_rules.md「动作与结算顺序」写「角色的可用动作先是自身 actions 的八种标准动作」，容易读成八种都可用。实际是角色 actions 里已有的标准动作，协议文档的写法「标准 Action 栏后追加所选规则动作」是准确的。建议阶段 2 更新文档时顺带改成「先是自身 actions 中的标准动作」。
2. 汇报记录了首轮全量中规则模块的脚本加载顺序问题，已通过去掉钩子对 Simulation 类型的声明解决；我的全量运行中相关套件都通过。以后给规则模块加类型声明时要留意这一点。
3. behavior-tree 阶段 2 验收单中 global 等级观测的耗时问题仍然存在，留待以后需要时处理。

## 交接

阶段 1 验收通过。用户可以向 Codex 下达阶段 2（编辑界面：Action 栏的 attack 行、「运行」页签的 health 与出局状态）的执行指令；验收时我会用真实输入与 native 像素核对。
