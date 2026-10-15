# event-layer：验收

- 任务 ID：event-layer
- 日期：2026-10-15（Asia/Singapore）
- 内容作者：Claude Code
- 当前角色：审查者
- 状态：通过
- 依据：[计划](008-event-layer-plan.md)（交接时的提交 1cd278f）；[Codex 执行汇报](009-event-layer-execution.md)
- Git 基线：1cd278fc3738a8dc2ad8a76b746151cf697539c0
- 审查目标：2183ca0（event-layer 执行提交）
- 下一接手者：用户

## 审查范围

1cd278f..2183ca0 的 48 个文件：

- 规则与文档：AGENTS.md 的开发阶段格式规则；scene_format、README、architecture、development、roadmap、fixture README。
- core：版本常量与旧版本拒绝、event 固定节点、passEvent / signalEvent、eventTrigger.events、detection 改挂 semantic、entrance 删除、terrain.pass_event、entrance_preset、node_refs kind 的校验 / 冻结 / 复制、列表引用检查与删除提示改写。
- UI：NodeRefsEditor 与行模板、Inspector 映射、TerrainPanel 的 entrance 卡片、树的 Event 标题、项目管理页的版本预检、F5 预览目录。
- 测试：新增 event_layer 套件，修改 16 个现有套件和 verify.sh。
- 本机清理：用户数据目录的删除结果。

逐个文件阅读差异并对照 AC1–AC13。删除提示和版本拒绝另用 `.godot/object-placement-review/probe_event_layer.gd` 实测。

## 结论

通过。AC1–AC13 全部满足。

| AC | 核对结果 |
| --- | --- |
| AC1 | AGENTS.md 与 scene_format「格式演进」改为开发阶段规则：不兼容变更只升版本号、旧版本明确拒绝、旧项目重建、不写迁移和兼容代码；新增属性补默认值的规则保留；laser 修复、旧 camera 冲突说明及对应测试已删除 |
| AC2 | sim-node 3、sim-project 3、sim-scene 2，schema 同步；清单版本不符时立即返回，不再解析其中的场景；项目管理页先做版本预检。探针确认 v2 清单只得到一条「仅支持 sim-project 格式版本 3。」 |
| AC3 | event 固定节点位于 trigger 与 signal 之间，类型为 LogicLayer，树中标题为 Event、无显隐按钮，只能创建 passEvent、signalEvent；event 是保留 id |
| AC4 | detection 的 parent 改为 semantic，trigger 下只剩 timer、eventTrigger；显隐随 semantic；导出 parent 为 semantic |
| AC5 | entrance 类型删除；terrain 在 IndependentOccupy 之后增加 Collision / PassEvent（只能指向 passEvent，requires=kind，切换种类时清空）。camera 改为复用公共的显示 / 碰撞 / 摧毁登记，不会多出 PassEvent。entrance 卡片已加入种类库，数值同 wall，颜色为棕色；探针确认加载后为 Layer 2 |
| AC6 | passEvent 只有 name；signalEvent 有 name、signal（只能指向 noticeCli）、message（默认「测试信号」，沿用单行 1–256 码位规则），全部 sim=true |
| AC7 | node_refs 校验有序、不重复、最多 100 项、id 格式和目标类型；诊断定位到 `properties.events[i]`；提交后数组冻结，事务中深复制 |
| AC8 | NodeRefsEditor 的添加菜单只列出可选且未加入的事件，移除、上移、下移各为一步撤销；引用对象改名后标签随之刷新；控件只从模型取值 |
| AC9 | 删除提示改写支持单值和列表两种引用字段。探针确认：被事件列表引用时显示「不能删除「passEvent」：对象「eventTrigger」仍引用它。」，被门引用时指出 terrain |
| AC10 | 导出包含 terrain 的 pass_event（kind 非空时）、eventTrigger.events 和两种 Event 的全部模拟属性；scene_format 写明「对象 → eventTrigger → Event → Signal」的语义约定，并说明编辑器不执行 |
| AC11 | F5 预览改用 `user://workspace_preview_v3`；各文档与实现一致，三个 JSON 示例分别为 sim-node 3、sim-project 3、sim-scene 2 |
| AC12 | event_layer 已登记 headless 与 native；带门、事件链和非默认文字的模型进入编解码、存储、导出的回归数据；再次保存复用未变节点文件 |
| AC13 | 复查用户数据目录 `~/Library/Application Support/Godot/app_userdata/sim-front/`：只剩 logs、objectdb_snapshots、shader_cache、vulkan 和 workspace_preview_v3；后者清单版本 3，10 个固定节点含 event。汇报列出了删除前的 29 个目录及大小，删除在全套验证通过之后进行 |

## 验收证据

- `./tools/verify.sh --native`（Godot 4.7.2，head 2183ca0）：31 个 headless 套件 6188 项、20 个 native 套件 1235 项，共 7423 项检查全部通过；日志中没有 SCRIPT ERROR / ERROR；运行后用户数据目录没有新增残留。总数与汇报一致。
- 探针 `.godot/object-placement-review/probe_event_layer.gd`（不纳入 Git）：两种引用来源的删除提示、门预设数值、v2 清单拒绝消息，结果见上表。
- 本审查提交的 `git diff --check` 通过，本地 Markdown 链接全部有效。

## 非阻塞说明

1. NodeRefsEditor 的「+ 添加事件」按钮文字，以及 node_refs 校验消息里的「事件列表」，都按事件写死了。node_refs 现在只用于事件列表，结果正确；以后其他属性使用 node_refs 时，应改用属性标签。
2. 流程上：计划文件的状态停在「待用户确认」，用户直接向 Codex 下达了执行指令。执行指令本身就是授权，这次没有影响。以后用户确认计划时，PM 先把状态改为「已确认，待执行」再交接。
