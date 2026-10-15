# object-signals：验收

- 任务 ID：object-signals
- 日期：2026-10-15（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过
- 依据：[计划](011-object-signals-plan.md)（交接时的提交 9bd9635）；[Codex 执行汇报](012-object-signals-execution.md)
- Git 基线：9bd963554483a09869546f4b478d02dff5548122
- 审查目标：12d9b130745f63c4b8a79982d8d5a50f798b7eb4（object-signals 执行提交）
- 下一接手者：用户

## 审查范围

9bd9635..12d9b13 的 49 个文件：

- core：版本常量；object、area、timer、signalEvent 的登记；noticeCli 的 max_count 与 signal_payload；key_values、signal_list 两种 kind 的校验、编码、冻结与深复制；SceneRules 的 payload 检查与数量上限；删除提示改写对 `.target` 字段的支持；schema 的新字段。
- state / controllers：节点、地图切换以及应用前统一发出 commit_pending_requested。
- UI：KeyValuesEditor、SignalListEditor 及其静态行模板；timer 间隔的严格整数输入；Inspector 映射与改名刷新；树菜单按数量上限置灰；CellMarkers 的 shape 登记、物品图标绘制与放置预览；area 的选区登记。
- 测试：新增 object_signals 套件，修改 9 个现有套件、UIFixture 和 verify.sh。
- 文档：scene_format、README、architecture、development、roadmap、fixture README。
- 本机清理：用户数据目录的删除结果与 v4 预览。

逐个文件阅读差异并对照 D1–D8、P1–P11 和 AC1–AC14。删除提示、数量上限、非法输入、导出和旧版本拒绝另用 `.godot/object-signals-review/probe_object_signals.gd` 在原生窗口实测，并截图核对物品图标和信号列表的实际显示。

## 结论

通过。AC1–AC14 全部满足；P10 同时处理了 object-placement 阶段 3 验收单的非阻塞说明 2。

| AC | 核对结果 |
| --- | --- |
| AC1 | sim-node 4、sim-project 4、sim-scene 3，schema 同步；探针确认 v3 清单只得到一条「仅支持 sim-project 格式版本 4。」；没有迁移分支；F5 预览目录为 `user://workspace_preview_v4` |
| AC2 | object 的 14 项属性、顺序、默认值、分组、标签和 sim 与计划逐项一致，没有 independent_occupy（复用公共定义时去掉该项）；测试中与 wall、camera、另一个 object 同格时场景校验为空 |
| AC3 | 放置复用通用的 cell 待创建流程，工具栏只有选择和移动；CellMarkers 登记 shape，MapScene 与 PlacementTool 按 shape 分派，不再比较标签文字；截图确认物品图标为自身颜色的六边形，选中时有高亮圈，camera 图标不变；原 camera 像素检查继续通过 |
| AC4 | key_values 校验覆盖结构、缺 / 多字段、空属性名、Unicode 首尾空白、换行、超长、区分大小写的重名，诊断定位到 `[i].key` / `.value`；值允许为空且原样保留空格 |
| AC5 | 键值行的添加（生成 property、property_2…）、改名、改值、排序、删除各为一步撤销；非法输入经 edit_rejected 重新绑定恢复显示，模型和历史不变 |
| AC6 | area 复用 detection 的选区定义并去掉检测事件，绿色、50%；六种工具真实笔划、缩小网格同事务裁剪及撤销均有测试；不参与占位 |
| AC7 | timer 的 interval 改用严格整数输入，不经 SpinBox 夹取；探针输入 0、2.5、abc、2147483648 均被拒绝且输入框恢复为 1，输入 30 生效；位于事件列表上方，事件列表复用 eventTrigger 的定义 |
| AC8 | 探针确认：事务添加第二个 noticeCli 报 NODE_COUNT「每个场景最多只能有 1 个 noticeCli。」；signal 的右键菜单中该项置灰，提示同一句话；schema 中 noticeCli 的 max_count 为 1 |
| AC9 | signalEvent 只有 name、signals；结构检查在 PropertySpec，target 与 payload 检查在 SceneRules，payload 字段取自目标类型的 signal_payload；非法行的诊断都以 `properties.signals[0].` 开头；100 行重复目标通过、101 行拒绝 |
| AC10 | 截图与计划确认的样式一致：第 1 行展开显示「文字」输入框，第 2 行收起并显示「2. noticeCli · 第二条」，下方为「+ 添加信号」。展开状态只在控件内，重排跟随行，重新选中节点时清空；探针确认空白文字被拒绝、输入框恢复原文、历史不变 |
| AC11 | 探针确认删除被信号列表引用的 noticeCli 时显示「不能删除「noticeCli」：对象「signalEvent」仍引用它。」；timer.events 的引用由 scene_model 测试覆盖，字段为 `properties.events[0]` |
| AC12 | 探针导出确认 object、area、timer、signalEvent、noticeCli 的字段与计划一致，signals 保留顺序和重复目标；schema 含 max_count 与 signal_payload；各文档与实现一致 |
| AC13 | object_signals 已登记到 headless 与 native；编解码、存储、导出的回归数据含非默认的 object、自定义属性、area、timer 和重复目标的信号列表 |
| AC14 | 复查用户数据目录：只剩 logs、objectdb_snapshots、shader_cache、vulkan 和 workspace_preview_v4；后者清单版本 4，10 个固定节点含 event，全部节点文件为版本 4。审计文件记录只删除了 workspace_preview_v3（17 个文件），删除在全套验证通过之后进行，四个引擎目录 inode 未变 |

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head 12d9b13）：53 个套件共 7890 项检查全部通过；日志中没有 SCRIPT ERROR / ERROR。总数与汇报一致。日志在 `.godot/object-signals-review/full-native.log`。
- 探针 `.godot/object-signals-review/probe_object_signals.gd`（不纳入 Git）：结果见上表；截图 `object.png`、`signals.png` 在同一目录。
- `git diff --check 9bd9635..12d9b13` 与本审查提交的 `git diff --check` 通过，本地 Markdown 链接全部有效。

## 非阻塞说明

1. 信号的「文字」为空白时，提示是「名称必须为非空白的单行文本…」。这是 string kind 所有属性共用的消息，event-layer 中 signalEvent.message 也是如此；以后可以让消息引用属性标签。
2. 新增的严格整数输入（editor=integer）把拒绝消息写成了「间隔必须为整数」。目前只有 timer 使用，结果正确；以后其他属性使用时应改用属性标签。
3. 其他整数属性（如 Timecost、jump 的耗时）仍用 SpinBox，输入超范围的值会被夹到边界，而不是像 timer 一样拒绝。这是原有行为，不属于本任务；如果要统一成「拒绝不夹取」，可作为单独的小任务。
