# logic-rules：阶段 2 验收

- 任务 ID：logic-rules
- 日期：2026-10-28（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过（阶段 2；logic-rules 任务完成）
- 依据：[计划](../2026-10-27/001-logic-rules-plan.md)（交接时的提交 3e8e6d4）的阶段 2、用户流程与 AC2.1–AC2.6；[Codex 阶段 2 执行汇报](004-logic-rules-phase-2-execution.md)；[阶段 1 复审](003-logic-rules-phase-1-review.md)
- Git 基线：a3636e15e192ffcd81efe0047720460d690d3038
- 审查目标：ac48c7bb0a25e034659377afecb089ebf9c8020f（logic-rules 阶段 2 执行提交）
- 下一接手者：用户（logic-rules 已完成；新需求从 PM 讨论开始）

## 审查范围

a3636e1..ac48c7b 的 47 个文件：

- **核心（13 个文件）：**
  - LogicType 增加 template_label，10 个模块声明模板标签；
  - actor_faction 的阵营参数复用角色 faction 的选项标签；
  - SceneOps.add_rule 在同一事务内创建规则、预填行并生成不重名的名称。
- **编辑器：**
  - LogicRowsEditor / LogicRowEditor / LogicParameterEditor 取代阶段 1 的只读摘要；
  - NodeReferenceEditor 提供转到与通道快速新建；
  - NodeRulesGroup 提供反向引用与模板；
  - LogicPresentation 生成摘要句子与用途；
  - KeyValuesEditor 增加只读绑定；
  - Inspector 的接入，以及撤销新建节点时的解绑顺序修正。
- **测试与文档：**
  - 新增 logic_editor_ui（52 项）与 logic_templates_ui（96 项），已登记 verify.sh；
  - 更新 README 的用户流程，以及 development、architecture、scene_format、roadmap。

逐行阅读差异，对照计划阶段 2 的条目、用户流程 1–6 与 AC2.1–AC2.6。另做三项独立核对：

1. 重跑 `./tools/verify.sh --native`。
2. 自写 native 探针：用真实点击和键入从零编写一条完整规则；逐步撤销到初始字节再重做；截取两种窗口尺寸；最后经协议运行验证结果。
3. 范围核对：确认 pysim、导出、仿真与 schema 没有变化，并检查文档链接与 `git diff --check`。

## 结论

通过。AC2.1–AC2.6 全部满足，logic-rules 阶段 1–2 完成，任务结束。

| AC | 核对结果 |
| --- | --- |
| AC2.1 | 满足。三段「+ 添加」菜单逐项来自 LogicTypes 的类别与中文标签。每行按参数声明生成控件：引用（按 targets / loaded 筛选）、阵营（选项标签取自声明）、tick 与通道格式字段。上移 / 下移 / 删除各占一个撤销步骤；长按加减合并为一步。收起后显示一句话摘要，不改字节与历史。非法 tick（1.0 / bad / 0 / 2147483648）、空白信号名、重复字段都恢复原值，模型身份与历史不变，诊断路径精确到参数 |
| AC2.2 | 满足。Inspector 末尾的「规则」组从当前规则行派生，列出规则名与用途，例如「钥匙·被拾取时 · 执行：打开此地形」；点击即选中规则。编辑、增删引用、改名、撤销 / 重做后都会刷新。实体名称尚未提交时点击，跳转仍然生效 |
| AC2.3 | 满足。测试中的模板表与计划逐项相同，覆盖物品、camera、detection、区域、角色、已加载地形与两种通道；未加载的地形不提供模板。SceneOps.add_rule 在一个事务内于 rule 分类下创建、预填并命名，重名时加序号，如「钥匙·被拾取时 (2)」；成功后选中新规则 |
| AC2.4 | 满足。规则参数和角色行为树等通用引用都有「转到」。发送信号的通道下拉提供「新建 noticeCli」与「新建自定义信号」；已有 noticeCli 时该项置灰，提示里说明原因。新建通道与设置引用、格式字段是同一个事务；切换通道种类时一并换成新格式的默认字段，撤销可恢复原内容 |
| AC2.5 | 满足。两个新套件在 headless 与 native 下用真实点击和键入覆盖用户流程 1–6，包括 camera 报警、每隔 N tick 和删除被引用对象时的拒绝，并在 960×600 与 1440×900 下实际操作。README 用户流程与开发文档已更新 |
| AC2.6 | 满足。pysim、导出与仿真代码没有改动：差异中的核心文件只有上述 13 个。pysim 的 schema 副本逐字节测试与默认对拍都通过，说明 schema 未变。`./tools/verify.sh --native` 全部通过 |

阶段 1 复审留下的只读摘要说明也已处理：摘要逐个显示通道字段，阵营使用声明的选项标签，不再显示 JSON 或写死的中文。

### 独立探针

探针是一个 native VerifySuite，只通过真实控件操作编写规则：

1. 选中钥匙，在「规则」组选择模板「被拾取时」。
2. 添加「打开地形」，参数自动预填唯一已加载的门。
3. 添加「发送信号」。此时还没有通道，编辑器先显示通道选择器，不把缺引用的半成品写入场景；在选择器中快速新建 noticeCli，再键入含 emoji 的终端文字。
4. 再添加一条「发送信号」：下拉中「新建 noticeCli」已置灰。改为快速新建自定义信号，格式随之替换为信号名加字段，再键入信号名和一条字段。
5. 添加阵营条件，用真实弹出菜单切到蓝方再切回红方。
6. 把信号名清成空白，被拒绝；最后把「最多执行次数」设为 1。

结果：

- 31 项全部通过。共 14 个撤销步骤，逐步撤销恰好回到初始字节，重做恢复编写后的字节。
- 导出后经 SimulationProtocol 拾取钥匙，世界事件依次为 action、rule、open、notice、signal；文字、信号名与字段（含中文和 emoji）与编写的一致。
- 截图：两种尺寸下，规则的三行动作展开后，参数、转到按钮与格式字段都不溢出；门的「规则」组正确列出引用它的规则。

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head ac48c7b）：
  - 59 个 headless、36 个 native 共 95 个 Godot 套件，11,064 项检查全部通过；
  - logic_editor_ui 52 项、logic_templates_ui 96 项在两种模式下都通过；
  - pytest 462 项通过，用时 154.7 秒；
  - 日志中没有 SCRIPT ERROR / ERROR，整轮 7 分 58 秒，与汇报一致。
- 默认对拍：120 个随机、34 个定点会话，308 回合、13,950 条消息全部一致。规则覆盖与阶段 1 相同：八种时机、三种条件、三种动作，关门的成功、冲突失败、无变化三种结果都出现。
- 探针脚本、日志、截图与编写出的导出文件在 `.godot/logic-rules-review/p2/`，不纳入 Git。
- 7 个变更 Markdown 的 203 个本地链接与锚点有效；`git diff --check a3636e1..ac48c7b` 通过。

## 非阻塞说明

1. **参数标题：** 规则行的参数标题显示参数名本身，如 terrain、target、object、faction。原因是模块用 node_parameter 等声明参数时没有给中文标签，PropertySpec 的 label 默认取名称。这属于显示打磨，可在后续任务中给参数补中文标签。注意 schema 的 logic 段会导出参数 label，补标签会改变 schema 文本，需要同步 pysim 的 schema 副本，但不涉及语义。
2. **计划记录：** 阶段 1 记录的计划残留（状态行与 AC1.2 的「trigger 下」）不变，计划已冻结。

## 交接

logic-rules 阶段 1–2 全部验收通过，任务完成。后续新需求由用户提出，按流程从 PM 讨论开始。
