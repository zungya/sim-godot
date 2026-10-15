# character：角色、阵营、视野与行动控制

- 任务 ID：character
- 日期：2026-10-15（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认，待执行（用户 2026-10-15 确认全部范围，含 D1–D9、默认处理 P1–P16 和两个阶段）
- 依据：用户 2026-10-15 对话中关于 character、仿真行动模型、阵营、视野与 controller 的需求和答复，逐条记录在「需求与决策」；[object-signals 验收单](013-object-signals-review.md)的非阻塞说明 2；[后续规划](../../roadmap.md)
- Git 基线：3e90c818ee83c024b54bdf3b59d0128a87c5845b
- 下一接手者：用户向 Codex 下达阶段 1 执行指令后由 Codex 执行

## 需求与决策

### 用户已确认

| ID | 决策 |
| --- | --- |
| D1 | character 像 camera、object 一样放置后才正式创建，画布工具只有选择和移动 |
| D2 | 仿真行动模型：场景按 tick 推进；每个角色按自己的 Quota 有独立的行动时间轴，Quota 为 q 时在每个 tick 的 0、1/q、2/q… 时刻各请求一次动作；每次只请求一个动作，不做动作队列；动作耗时以 Quota 计，执行期间不再请求，也不能取消；昏迷 n tick 即跳过 n×q 次请求；同一时刻按 Priority 顺序行动。负责这些的行动额度调度器属于后续仿真任务 |
| D3 | Quota 范围 1–5，默认 1 |
| D4 | character 和 camera 都加阵营，用来区分红蓝双方。只靠 Layer / Mask 不方便判断队友和敌人，也无法快速判断摧毁或利用某个 camera 有没有意义 |
| D5 | 视野是扇形，有范围和角度，正方向跟随角色的移动方向；只被地形遮挡，即与角色同层且占位的格子，例如墙和未打开的门；视野内的格子像选区一样高亮；另加贴身感知；不做原地转向 |
| D6 | controller 组包含：Priority（1–10，各角色不能相同，所以每个场景最多 10 个角色）；Action 栏（默认 up、down、left、right、wait，可以添加 pick 和 destroy，暂不允许自定义动作）；Quota；控制方式菜单 directInput、patrolNpc、FormatInput(resp)、Algorithm。巡逻路线等移动方式以后再做 |
| D7 | 删除 Collision 组里的 Priority |
| D8 | 摧毁耗时和 jump 耗时都从 tick 改为 Quota |
| D9 | directInput 在轮到该角色时弹出界面，要求输入一个动作，体现「当前环境决定当前行动」 |

### 默认处理（用户已随计划一并确认）

| ID | 处理 |
| --- | --- |
| P1 | 阵营选项为 red、blue，显示为红方、蓝方；character 默认红方，camera 默认蓝方。以后增加选项不用升版本 |
| P2 | detection 也加阵营（默认蓝方），因为它的「检测到敌人 eventTrigger」同样需要知道谁是敌人 |
| P3 | Priority 从 terrain、camera、object、detection、area 全部删除 |
| P4 | 所有 Quota 耗时都是 1–100 的整数。每个动作至少占一次行动机会，所以最小为 1。摧毁默认 5，jump 默认 1，Action 栏各动作默认 1。以后放宽范围不用升版本 |
| P5 | 本次新增和改名的整数属性使用 timer 间隔那种严格整数输入；拒绝时的提示使用属性标签，不再写死「间隔」。这同时处理 object-signals 验收单的非阻塞说明 2 |
| P6 | character 默认红色 [0.9, 0.3, 0.3]、Layer 2、Mask 空、IndependentOccupy 勾选、canBeDestoryed 不勾选。角色与墙、门同层，所以不能放进墙、门或另一个角色所在的格子，可以与 object、camera、地面同格 |
| P7 | 视野默认值：初始朝向 up；视野范围 5 格（1–30，按格子中心的直线距离）；视野角度 90°（1–360，360 为全向）；贴身感知 1 圈（0–5，指周围几圈格子，含斜角，0 为关闭）。以后放宽范围不用升版本 |
| P8 | 遮挡规则见下文「视野规则」：挡视线的格子本身可见，后面的不可见；两个挡视线的格子斜角相接时，视线不能从中间穿过 |
| P9 | Action 栏只能包含 up、down、left、right、wait、pick、destroy，每种最多一次。wait 不能删除，保证角色被挡住时也有合法动作；四个方向可以删除，例如固定不动的角色。动作按固定顺序显示和保存，不能手动排序。destroy 的耗时取被摧毁对象的 QuotaCost，所以 destroy 一行没有自己的 Quota |
| P10 | Priority 为 1 的角色最先行动。新建角色自动取最小的空闲值。Inspector 用下拉列表显示每个数字当前由哪个角色使用，选择已被占用的数字时两个角色交换，作为一个撤销步骤；10 个角色都存在时没有空位，只能靠交换调整。唯一性做成通用的登记标记，并在 schema 中标注 |
| P11 | 控制方式默认 directInput。本次只保存选择；巡逻路线、端口、算法等参数和运行以后再做 |
| P12 | 每个场景最多 10 个 character，巡逻 NPC 也占名额。以后放宽上限不用升版本 |
| P13 | 同一时刻到期的角色基于同一份状态决策，再按 Priority 依次执行；因为先执行的动作而无法执行的动作失败，并报告给该角色。这条和 D2 一起作为约定写进格式文档，编辑器不执行 |
| P14 | 画布用人形图标表示角色，带朝向指示，颜色和不透明度取自身属性 |
| P15 | 删属性、改名和改含义都是不兼容变更，升为 sim-node 5、sim-project 5、sim-scene 4。沿用之前的要求，阶段 1 全部验证通过后删除本机旧项目，范围限于 Godot 用户数据目录 `~/Library/Application Support/Godot/app_userdata/sim-front/` 下的 `workspace_preview_v4` 和届时存在的测试残留，不动 `logs`、`shader_cache`、`vulkan`、`objectdb_snapshots` 等引擎数据 |
| P16 | 分两个阶段、逐阶段验收：阶段 1 做格式变化和 character 的数据与编辑；阶段 2 做视野计算和画布高亮 |

## 范围与行为

### 做

- 删除五种类型的 Priority；摧毁耗时和 jump 耗时改为 Quota。
- character 的完整属性、放置、移动、人形图标、Action 栏、Priority 唯一与交换、数量上限。
- camera、detection 的阵营。
- 新增和改名的整数属性使用严格整数输入。
- 视野计算（core）和选中角色时的画布高亮。
- 版本升级、F5 预览目录更换；阶段 1 全部验证通过后按 P15 删除本机旧项目。
- 把行动模型、阵营和视野的约定写进 scene_format.md。

### 不做

- 任何执行语义：不实现调度器，不运行动作，不弹出 directInput 输入界面，不连接外部端口。
- 巡逻路线、Algorithm 等控制方式的参数；自定义动作；原地转向；昏迷等状态。
- pick、destroy 的目标规则，例如拾取脚下的物品还是面前一格的物品，以及其他留给仿真任务的规则。
- 迁移或读取旧版本文件。

### 用户流程

1. **放置角色**：右键 dynamicEntity 创建 character，进入待创建状态；点击格子后创建并选中，一个撤销步骤。放在墙、门或其他角色所在的格子时被拒绝，并提示占用者。已有 10 个角色时，菜单项置灰并提示原因。
2. **阵营与外观**：在 Inspector 顶部选择红方或蓝方，在 Visibility 组改颜色；画布图标显示朝向。
3. **视野**：在 vision 组设置初始朝向、视野范围、视野角度和贴身感知；选中角色时，画布高亮视野内的格子，墙和未打开的门挡住后面的格子（阶段 2）。
4. **行动控制**：在 controller 组的 Priority 下拉列表选择行动顺序，选已被占用的数字时与那个角色交换；在 Action 栏修改各动作的耗时，点「+ 添加动作」加入 pick 或 destroy；设置 Quota 和控制方式。
5. **耗时**：terrain、camera、object、character 的 destory 组显示 QuotaCost；jump 也显示 QuotaCost。
6. **打开旧项目**：本机旧项目已按 P15 删除；其他位置如果还有旧项目，项目管理页提示「仅支持 sim-project 格式版本 5。」，不打开，需要重建。F5 首次运行在新目录创建示例项目。

## 实现与阶段

### 阶段 1：格式变化与 character 的数据、编辑

#### 删除与改名

| 类型 | 变化 |
| --- | --- |
| terrain、camera、object | 删除 priority；destroy_timecost 改为 destroy_quota_cost（int 1–100，默认 5，标签 QuotaCost，单位 quota） |
| detection、area | 删除 priority |
| jump | cost 改为 quota_cost（int 1–100，默认 1，标签 QuotaCost，单位 quota） |
| camera | position 之后增加 faction（默认 blue） |
| detection | cells 之后增加 faction（默认 blue） |

TerrainPresets 的种类默认值同步删除 priority，并使用新的摧毁耗时字段。

#### character 属性

| 属性 | kind / 范围 | 默认值 | sim | 分组 / 标签 |
| --- | --- | --- | --- | --- |
| name | string | character | true | 名称 |
| position | cell | [0, 0]，放置时写入点击的格子 | true | 位置 |
| faction | enum red / blue | red | true | 阵营（红方 / 蓝方） |
| visible | bool | true | false | Visibility / Visible |
| opacity | float 0–1 | 1.0 | false | Visibility / 不透明度 |
| color | color | [0.9, 0.3, 0.3] | false | Visibility / 颜色 |
| collision_layer | bitmask32 | 2（Layer 2） | true | Collision / Layer |
| collision_mask | bitmask32 | 0 | true | Collision / Mask |
| independent_occupy | bool | true | true | Collision / IndependentOccupy |
| can_be_destroyed | bool | false | true | destory / canBeDestoryed |
| destroy_quota_cost | int 1–100 | 5 | true | destory / QuotaCost（quota） |
| destroy_event_trigger | node_ref → eventTrigger | 空 | true | destory / 被摧毁 eventTrigger |
| facing | enum up / down / left / right | up | true | vision / 初始朝向（上 / 下 / 左 / 右） |
| vision_range | int 1–30 | 5 | true | vision / 视野范围（格） |
| vision_angle | int 1–360 | 90 | true | vision / 视野角度（°） |
| awareness_range | int 0–5 | 1 | true | vision / 贴身感知（圈） |
| action_priority | int 1–10，同场景唯一 | 新建时取最小空闲值 | true | controller / Priority |
| actions | action_list | up、down、left、right、wait 各 1 | true | controller / Action |
| quota | int 1–5 | 1 | true | controller / Quota（次 / tick） |
| controller | enum directInput / patrolNpc / formatInput / algorithm | directInput | true | controller / Controller（directInput / patrolNpc / FormatInput(resp) / Algorithm） |

#### 新增 kind

| kind | JSON | 规则 |
| --- | --- | --- |
| action_list | `[{"name": "up", "quota": 1}, {"name": "wait", "quota": 1}, {"name": "pick", "quota": 2}, {"name": "destroy"}]` | name 只能是 up、down、left、right、wait、pick、destroy，每种最多一次，必须包含 wait；destroy 只含 name，其他动作恰好包含 name 和 quota（int 1–100）。读取时接受任意顺序，运行时和保存时按 up、down、left、right、wait、pick、destroy 的固定顺序排列。诊断定位到 `properties.<name>[i].name` / `.quota` |

#### 唯一值与数量上限

- PropertySpec 增加唯一标记，表示同一类型的节点之间该属性不能重复。SceneRules 做通用检查，重复时在每个相关节点上报诊断；新建节点时自动取范围内最小的空闲值；schema 的属性条目输出 `"unique": true`。目前只有 character.action_priority 使用。
- character 的 max_count 为 10，沿用 noticeCli 的数量上限机制。

#### 导出与 schema

- character 导出除 visible、opacity、color 以外的全部属性。
- camera、detection 增加 faction；五种类型不再有 priority；摧毁与 jump 导出新的耗时字段。
- schema：node_version=5、export_version=4，包含 action_list kind、character 的 max_count 和 action_priority 的 unique。

#### 行动与阵营约定（写入 scene_format.md，编辑器不执行）

- 时间按 tick 计；camera 帧时长、timer 间隔属于场景时间，仍按 tick。
- Quota 为 q 的角色在第 k 个 tick 的 k、k + 1/q … k + (q − 1)/q 时刻各有一次行动机会。每次机会向它的控制方式请求恰好一个动作，动作必须在它的 Action 栏内。
- 动作耗时按 Quota 计：方向移动、wait、pick 使用 Action 栏中的耗时，destroy 使用目标的 destroy_quota_cost，使用 jump 时使用该 jump 的 quota_cost。耗时为 c 的动作占用 c 次行动机会，期间不再请求，动作不能取消。以后加入昏迷时，昏迷 n tick 即跳过 n×q 次机会。
- up、down、left、right 移动一格，并把朝向转为该方向；wait 不做任何事。
- 同一时刻到期的角色基于同一份状态决策，再按 action_priority 从小到大执行；因为先执行的动作而无法执行的动作失败，并报告给该角色。
- 每个动作执行后重新判断占位、检测和视野，角色不会跳过格子。
- 阵营不同即为敌人；camera 和 detection 的「检测到敌人」只对敌方角色触发。
- 控制方式：directInput 在轮到该角色时由界面要求输入一个动作；formatInput 通过端口由外部程序（强化学习）给出动作；patrolNpc、algorithm 待以后设计。
- 留给仿真任务的规则：动作效果在开始还是结束时生效；失败的动作是否消耗耗时；pick 与 destroy 的目标；整数时刻上 camera 帧切换、timer 与角色动作的先后。

#### 模块要点

- NodeTypes：character 登记；camera、detection 的 faction；删除 priority；摧毁耗时与 jump 耗时的改名和范围；公共的显示 / 碰撞 / 摧毁定义不再含 priority；action_priority 的唯一标记；character 的 max_count。
- PropertySpec：action_list 的解码、编码和检查；唯一标记。SceneNode.freeze、SceneTransaction 和 NodeCodec 对 action_list 的冻结、深复制和默认值处理与 key_values 一致。
- SceneRules：唯一值检查。SceneTransaction.add_node 为唯一属性取最小空闲值。
- TerrainPresets：种类默认值同步。
- 画布：CellMarkers 登记 character 的 position，形状为带朝向的人形；MapScene 负责绘制；放置预览使用登记的形状。
- Inspector：action_list 的列表控件和静态行模板；Priority 下拉列表和交换操作（一个事务同时修改两个角色）；新增与改名的整数属性使用严格整数输入，拒绝提示使用属性标签。
- 版本：NodeCodec、ProjectStorage、SceneExport 的版本常量与拒绝消息；WorkspacePreview 的默认项目目录改为 `user://workspace_preview_v5`。

### 阶段 2：视野计算与画布高亮

#### 视野规则

格子 (x, y) 的中心是 (x + 0.5, y + 0.5)，y 向下增大；朝向向量为 up (0, −1)、down (0, 1)、left (−1, 0)、right (1, 0)。角色所在格为 P，网格内的目标格为 C，d = C − P。

1. 候选格包括：
   - P 本身；
   - 扇形内的格子：dx² + dy² ≤ 视野范围²，且 d 与朝向的夹角 ≤ 视野角度 / 2（边界包含，比较时允许 1e-9 度误差）；
   - 贴身感知内的格子：max(|dx|, |dy|) ≤ 贴身感知。
2. 遮挡格：kind 非空、independent_occupy 为 true、collision_layer 与角色的 collision_layer 有交集的 terrain 格子。其他角色、camera、object、未加载种类的地形和不同层的地形都不遮挡。
3. 候选格 C 可见，当且仅当 P、C 两个中心的连线同时满足：
   - 不经过 P、C 以外任何遮挡格的内部；
   - 恰好穿过格点时，该格点四周不在连线上的两个格子不同时是遮挡格。
4. 遮挡格本身可以可见。结果只取决于以上输入，与绘制、选择或缩放无关。

#### 实现要点

- 计算放在 core，不依赖 UI，供以后的仿真复用；用整数运算判断格点和穿越，避免浮点误差。
- 只在相关输入变化时重算，包括：角色的位置、朝向、视野参数和 Layer；地形的格子、种类、Layer 和 IndependentOccupy；网格大小。
- 画布只为选中且可见的 character 绘制视野：用角色颜色的半透明填充加轮廓线，不受角色不透明度影响，不妨碍辨认地形；视野格子不可编辑，也不参与点选。

## 验收标准

### 阶段 1

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC1.1 | sim-node 5、sim-project 5、sim-scene 4，schema 同步；打开 v4 项目时只显示「仅支持 sim-project 格式版本 5。」且不打开；v4 节点文本报 VERSION；没有迁移分支；F5 预览使用 `user://workspace_preview_v5` | project_storage、node_codec、project_manager、workspace_preview；代码审查 |
| AC1.2 | terrain、camera、object、detection、area 的登记、地形预设、Inspector、导出、schema 和文档中都不再有 priority | scene_model、terrain_inspector、scene_export；文档审查 |
| AC1.3 | terrain、camera、object、character 使用 destroy_quota_cost，jump 使用 quota_cost：范围 1–100，默认分别为 5 和 1，标签 QuotaCost、单位 quota；加载地形种类时写入新字段 | scene_model、node_codec、terrain_inspector、scene_export |
| AC1.4 | 本计划新增和改名的整数属性（两种 QuotaCost、视野范围、视野角度、贴身感知、Quota）使用严格整数输入：超出各自范围的值、小数和非数字都被拒绝，输入框恢复原值，模型和历史不变；拒绝提示使用属性标签 | native UI 真实输入 |
| AC1.5 | character（默认红方）、camera 和 detection（默认蓝方）有 faction，只能是 red / blue，Inspector 显示为红方 / 蓝方；导出和 schema 包含该字段 | scene_model、node_codec、scene_export |
| AC1.6 | character 的属性、顺序、默认值、分组、标签和 sim 与本计划一致；放在墙、门或另一个角色所在的格子时被拒绝并提示占用者；可以与 object、camera、地面同格 | scene_model；放置测试 |
| AC1.7 | character 从树创建后进入待创建状态，点击格子创建并选中，一个撤销步骤，Esc 与切换取消；工具栏只有选择和移动，移动是一个撤销步骤；画布画出带朝向的人形图标（自身颜色与不透明度，选中时高亮），修改朝向后图标随之变化；隐藏时不画且移动禁用；选择工具点击图标可以选中角色；放置预览显示该图标 | 新套件；native 像素与真实输入检查 |
| AC1.8 | action_list 按本计划校验：未知动作、重复、缺少 wait、destroy 带 quota、其他动作缺字段或多字段、quota 越界或不是整数都被拒绝，定位到 `properties.actions[i].name` / `.quota` 及行号；任意顺序的合法列表读取后按固定顺序保存 | scene_model、node_codec |
| AC1.9 | Inspector 的 Action 栏按固定顺序显示，可以修改耗时，destroy 显示「由目标决定」，wait 不能删除；「+ 添加动作」只列出尚未加入的动作；添加、删除、修改耗时各是一个撤销步骤；非法耗时被拒绝并恢复显示 | editor_state；native UI 真实操作 |
| AC1.10 | action_priority 为 1–10 且同场景唯一；新建角色取最小空闲值；下拉列表显示各数字的使用者，选择已被占用的数字时两个角色交换，是一个撤销步骤，撤销后两者都恢复；节点文本造成重复时整体拒绝，并在两个角色上报诊断；schema 标注 unique | scene_model、editor_state；native UI |
| AC1.11 | 已有 10 个 character 时，创建菜单项置灰并提示原因；任何途径出现第 11 个都被拒绝；schema 中 character 的 max_count 为 10 | scene_model、scene_context、scene_export |
| AC1.12 | 导出包含本计划列出的字段；scene_format.md 写明新属性、action_list、唯一值与数量上限、行动与阵营约定；README、architecture、development、roadmap 和 fixture README 与实现一致 | scene_export；文档审查与链接检查 |
| AC1.13 | 新增套件同步 verify.sh 的 headless 与 native；编解码、存储、导出的回归数据包含非默认的 character（含 pick、destroy、非默认耗时、朝向和阵营）；第二次保存字节稳定；`./tools/verify.sh --native` 全部通过 | 汇报附检查数和日志位置 |
| AC1.14 | AC1.13 通过后按 P15 清理：列出的目录已删除，引擎数据未动；执行汇报列出删除前的目录清单与删除结果；随后运行一次 F5，确认在 `user://workspace_preview_v5` 创建了 v5 项目 | 汇报中的目录清单；Claude Code 验收时复查用户数据目录 |

### 阶段 2

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC2.1 | core 中的视野计算按本计划规则返回可见格：扇形用格子中心的直线距离和夹角（边界包含），贴身感知按周围圈数（含斜角），角色所在格始终可见，结果只含网格内的格子 | 新的视野套件 |
| AC2.2 | 只有本计划定义的遮挡格挡视线；遮挡格本身可见，其后的格子不可见；两个遮挡格斜角相接时视线不能穿过，只擦过一个角时可见；其他角色、camera、object、未加载种类和不同层的地形不挡；遮挡判断对两个端点对称 | 视野套件，覆盖墙后、关闭的门、斜角相接、擦角、网格边缘、360°、角度边界、贴身感知覆盖身后等用例 |
| AC2.3 | 选中且可见的 character 时，画布用角色颜色的半透明填充加轮廓线高亮视野格子，不可编辑、不参与点选；隐藏或取消选中后不显示 | native 像素检查 |
| AC2.4 | 移动角色，修改朝向、视野参数或 Layer，绘制或擦除地形，加载或卸载种类，修改地形的 Layer 或 IndependentOccupy，缩放网格，以及撤销 / 重做之后，高亮立即更新；只在相关输入变化时重算；汇报给出 100 × 100 网格、范围 30、全向时一次计算的实测耗时 | 视野套件与 UI 套件；汇报 |
| AC2.5 | scene_format.md 写明视野规则，外部程序可以据此算出相同结果；architecture、development 同步；新增套件同步 verify.sh；`./tools/verify.sh --native` 全部通过 | 文档审查；汇报附检查数 |

## 交接

- 用户已确认本计划的全部范围。交接前如需调整，PM 直接修改本文件；用户向 Codex 下达阶段 1 执行指令即为交接，交接后本文件冻结。
- 执行者：Codex；验收者：Claude Code。逐阶段验收：阶段 1 验收通过后，由用户下达阶段 2 执行指令。范围、格式契约或用户可见行为需要变化时，写明问题交回 PM。
- 验证要求：每个阶段运行 `./tools/verify.sh --native`，新增或删除测试同步 verify.sh，`git diff --check`。执行汇报逐项对应 AC 编号。
- 风险：
  - 删除 priority、改名耗时会牵动大量现有测试和文档，需要逐处更新含义，不能只替换字段名或断言数字。
  - Priority 交换是 Inspector 中第一个同时修改两个节点的操作，失败时两个节点都不能改变。
  - 视野规则是对外契约的一部分，外部程序要能算出同样的结果；格点、斜角和角度边界必须有测试。
  - 视野范围为 30、全向时，100 × 100 网格上要检查的格子较多，需要缓存，并在汇报中给出实测耗时。
  - 版本升级后旧项目无法打开，本机旧项目按 P15 删除。删除不可恢复，必须在阶段 1 全部验证通过后进行，且只删 P15 范围内的目录。
