# object-placement：画布工具通用化与 camera、jump、detection 放置

- 任务 ID：object-placement
- 日期：2026-10-14（Asia/Singapore）
- 内容作者：Claude PM
- 当前角色：PM
- 状态：已确认，待执行。执行授权由用户向 Codex 下达
- 依据：用户 2026-10-14 对话中的需求与答复，逐条记录在「需求与决策」；用户同日确认本计划（画布点选、删除对象都做，补充约定全部采纳）；[后续规划](../../roadmap.md#对象放置与专用属性)
- Git 基线：e24c2f3b02066ffb5f60a30f8bda8418b2126bbf
- 下一接手者：用户向 Codex 下达阶段 1 执行指令，由 Codex 执行阶段 1

## 需求与决策

### 用户已确认

| ID | 决策 |
| --- | --- |
| D1 | 所有位置用格子坐标，点状对象的位置是单个格子。timer、eventTrigger、noticeCli 不在画布上绘制 |
| D2 | camera 是一个实体点加一个检测区域。实体位置为单格，仿真中不移动（dynamic 指行为随时间变化）。检测区域由循环播放的动画帧定义，每帧有独立选区和持续 tick；选区存地图上的绝对格子 |
| D3 | camera 产生两个事件：检测到敌人、被摧毁。两个事件各绑定一个 eventTrigger 向外通知 |
| D4 | camera 的 Inspector 包括：名称；Visibility（visible、不透明度、颜色）；Collision（Layer 默认第 3 层，Mask 默认空，Priority，IndependentOccupy）；destory（canBeDestroyed、Timecost、被摧毁事件，与 terrain 同一组）；detectionAction（帧列表，每行显示持续 tick 和选区格子数）；property 栏暂不放属性 |
| D5 | jump 有起点和终点（各一格），没有实体和碰撞，有耗时 cost（tick）。画布在起点标 S、终点标 E |
| D6 | detection 是纯选区，编辑方式同 terrain。有 Visibility（visible、不透明度、颜色）和选中高亮；用 Collision 组但没有 Layer 和 IndependentOccupy，Mask 默认空；有一个「检测到敌人」事件绑定 eventTrigger |
| D7 | 删除 laser 类型 |
| D8 | 占位统一由 Collision 处理：所有带 Layer 的类型在 Collision 组增加 IndependentOccupy。两个对象都勾选且 Layer 有交集时，同格冲突；未勾选的完全不参与。terrain 三种预设和 camera 默认勾选。Layer 表示所在层，Mask 表示能检测哪些层，两者始终保存；本期只校验占位，不处理「看到」的信息 |
| D9 | 工具栏按选中内容切换，不对所有节点开放全部工具。terrain 保持现有的选择 + 6 个选区工具；选中 camera 时为选择 + 移动，移动表示更新 camera 位置；选中 camera 的某一帧时切换为类似 terrain 的选区工具，编辑该帧选区 |
| D10 | camera 和 jump 采用放置式创建：在树上选类型后进入待创建状态，此时不创建节点，Inspector 不变；点击单元格后才正式创建并选中。jump 依次点击 S、E |
| D11 | 第一期先把画布绘制和选区工具从 terrain 中抽成通用能力；已经通用的部分不重做 |
| D12 | 画布点选：用选择工具点击可见 camera 的标记或 jump 的 S / E，即选中该对象。地形和 detection 区域不参与点选，避免铺满全图的地面挡住点击 |
| D13 | 删除对象：对象节点的树右键菜单增加「删除」，非文本焦点下按 Delete 键删除选中对象，一个撤销步骤。固定节点不可删；有未应用草稿或仍被其他对象引用时拒绝并说明原因。编辑器此前没有删除对象节点的入口 |

Layer 与 Mask 按位保存：Inspector 第 N 个按钮对应数值 2^(N-1)，一个对象可以同时处于多层。Layer 3 的值是 4；3 表示同时在 Layer 1 和 Layer 2。这是现有 terrain 的格式，不改变。

### 默认处理（用户已确认）

| ID | 处理 |
| --- | --- |
| P1 | 删除 laser 不升节点版本，理由是项目尚无需要保留的数据（重构决策 D4）。含 laser 的节点文件读取时报 NODE_TYPE，场景以纯文本打开；把 type 改为同父层的现有类型（如 character）即可修复 |
| P2 | 缩小网格时，detection 和各帧超出范围的格子像 terrain 一样删除；camera 位置或 jump 端点会超出范围时，整次缩小被拒绝，诊断指出对象和字段 |
| P3 | 帧列表可新增、删除、上移、下移；至少 1 帧，最多 100 帧；每帧持续 1–2147483647 tick |
| P4 | 未选中的 camera 只画摄像头标记；只有选中某一帧时才画该帧选区 |
| P5 | jump 的 cost 为 0–2147483647 的整数 tick，默认 1 |
| P6 | property 栏在有属性之前不在 Inspector 显示 |

### 补充约定（用户已确认）

| ID | 约定 |
| --- | --- |
| A1 | detection 的 Collision 组保留 Priority（按「只是没有 IndependentOccupy 和 Layer」理解） |
| A2 | 选中 camera 某一帧时，工具栏只有选择 + 6 个选区工具，移动工具隐藏。再次点击已选中的帧行会取消帧选择，工具栏回到选择 + 移动 |
| A3 | 选中 jump 时工具栏为选择 + 移动，移动工具拖动 S 或 E 标记。S 与 E 可以同格，同格时拖动的是 E |
| A4 | detection 的选区工具与 terrain 相同（6 个）。detection 和帧选区都不参与占位 |
| A5 | 新增帧追加在末尾，1 tick、空选区；新建 camera 带 1 帧（1 tick、空选区） |
| A6 | 显示默认值：camera 颜色 [0.3, 0.75, 1.0]、不透明度 1.0；detection 颜色 [1.0, 0.55, 0.2]、不透明度 0.5。都是 sim=false 的显示属性 |
| A7 | 在 Script 模式下创建 camera 或 jump 时，先切回 2D 再进入待创建状态 |

## 范围与行为

### 做

- 阶段 1：画布能力通用化，格式和 terrain 行为不变。
- 阶段 2：IndependentOccupy、删除 laser、detection、jump（含放置和移动）、jump 标记的画布点选、删除对象。
- 阶段 3：camera（位置、碰撞、摧毁、帧列表、两个事件），以及 camera 标记的画布点选。
- 每阶段同步节点文本、项目存储、导出、schema、Inspector、画布、正式文档和测试。

### 不做

- entrance、object、character、area、timer、eventTrigger、noticeCli 的专用属性和绘制。
- 仿真语义：Mask 的「看到」处理、Priority、摧毁、检测和事件的执行。本期只保存、校验和导出数据。
- 帧动画在画布上的播放预览；相对摄像头的帧选区；朝向、视角、范围等传统摄像头参数。
- 多选、复制粘贴对象，以及用户自定义工具栏。
- 节点版本和导出版本升级。

### 工具栏状态

| 选中内容 | 工具栏 | 选中时的默认工具 |
| --- | --- | --- |
| 无选择、固定节点、其他对象 | 选择 | 选择 |
| terrain | 选择 + 涂选、直线添加、矩形添加、矩形边缘、擦除、矩形擦除 | 涂选（保持现有规则：当前工具仍可用时不切换） |
| detection | 同 terrain | 同 terrain |
| camera，未选帧 | 选择 + 移动 | 选择 |
| camera，选中某一帧 | 同 terrain，编辑该帧选区 | 涂选 |
| jump | 选择 + 移动 | 选择 |
| 待创建 camera / jump | 工具栏不变，由画布上的放置工具接管；点击任一工具按钮即取消待创建 | — |

对象或其父层隐藏时，该对象的移动和选区工具禁用，规则与 terrain 相同。

### 用户流程

1. **创建 camera**：右键 dynamicEntity → camera。画布提示「点击单元格放置 camera · Esc 取消」，光标所在格显示预览。点击网格内的格子后，以一个撤销步骤创建 camera（位置为该格）并选中，工具栏变为选择 + 移动。目标格被占用时（Layer 有交集且双方都勾选 IndependentOccupy），提示占用者并保持待创建状态。
2. **移动 camera**：选中 camera，用移动工具点击或拖到目标格，松开后更新位置，一个撤销步骤。帧选区不随之移动。
3. **编辑检测帧**：在 Inspector 的 detectionAction 列表中新增、删除、上下移动帧，或修改 tick。点击某行后，工具栏切换为选区工具（默认涂选），在画布上绘制该帧选区；再次点击该行取消帧选择。
4. **创建 jump**：右键 semantic → jump。依次点击 S、E，以一个撤销步骤创建并选中 jump。任何时候按 Esc 都取消，不留下节点。
5. **调整 jump**：用移动工具拖动 S 或 E 标记。
6. **detection**：右键 trigger → detection，立即创建（同 terrain），再用选区工具绘制。
7. **画布点选**：用选择工具点击可见 camera 的标记或 jump 的 S / E，即选中该对象；点击其他位置保持现有行为。
8. **删除对象**：在树上右键对象选「删除」，或在非文本焦点下按 Delete 键，以一个撤销步骤删除；被拒绝时提示原因。
9. **取消待创建**：Esc、切换工具、切换选择或地图、进入 Script、任何场景编辑或撤销 / 重做、关闭项目，都会取消待创建状态，不创建节点，也不产生历史。
10. **失败**：所有被拒绝的操作都不改模型、不进历史，并在画布提示栏或 Output 显示原因。

## 实现与阶段

### 数据格式

节点版本保持 2，导出版本保持 1：本期只新增属性和 kind，laser 按 P1 处理。磁盘文件缺少新属性时补默认值并报 PROPERTY_DEFAULTED；正常 Script 草稿缺少属性仍报 MISSING_PROPERTY；未知属性和帧对象中的未知字段一律拒绝。

新增 kind：

| kind | JSON | 规则 |
| --- | --- | --- |
| cell | `[x, y]` | 恰好两个整数，分量 0–2147483647，必须位于当前网格内（场景规则）；运行时为 Vector2i |
| cell_frames | `[{"ticks": 5, "cells": [[1, 2], [2, 2]]}, …]` | 1–100 项；每项恰好包含 ticks 和 cells；ticks 为 1–2147483647 的整数；cells 规则同 cells kind（不重复、最多 10000 项、位于网格内，写出时按 y、x 排序）。冻结后数组、每帧对象和每帧 cells 都只读 |

terrain 新增属性：

| 属性 | kind / 范围 | 默认值 | sim | 分组 / 标签 |
| --- | --- | --- | --- | --- |
| independent_occupy | bool | true（三种预设都写入 true） | true | Collision / IndependentOccupy；requires=kind，位于 priority 之后 |

camera 属性（顺序即文本和 Inspector 顺序）：

| 属性 | kind / 范围 | 默认值 | sim | 分组 / 标签 |
| --- | --- | --- | --- | --- |
| name | string | camera | true | 名称 |
| visible | bool | true | false | Visibility |
| position | cell | [0, 0] | true | 位置 |
| opacity | float 0–1 | 1.0 | false | Visibility / 不透明度 |
| color | color | [0.3, 0.75, 1.0] | false | Visibility / 颜色 |
| collision_layer | bitmask32 | 4（Layer 3） | true | Collision / Layer |
| collision_mask | bitmask32 | 0 | true | Collision / Mask |
| priority | float ≥ 0 | 1.0 | true | Collision / Priority |
| independent_occupy | bool | true | true | Collision / IndependentOccupy |
| can_be_destroyed | bool | false | true | destory / canBeDestoryed |
| destroy_timecost | int 0–2147483647 | 5 | true | destory / Timecost（tick） |
| destroy_event_trigger | node_ref → eventTrigger | 空 | true | destory / 被摧毁 eventTrigger |
| detection_action | cell_frames | `[{"ticks": 1, "cells": []}]` | true | detectionAction / 动画帧 |
| detect_event_trigger | node_ref → eventTrigger | 空 | true | detectionAction / 检测到敌人 eventTrigger |

jump 属性：

| 属性 | kind / 范围 | 默认值 | sim | 分组 / 标签 |
| --- | --- | --- | --- | --- |
| name | string | jump | true | 名称 |
| visible | bool | true | false | Visibility |
| start | cell | [0, 0] | true | 起点 S |
| end | cell | [0, 0] | true | 终点 E |
| cost | int 0–2147483647 | 1 | true | 耗时（tick） |

detection 属性（visible 为新增，现有 detection 节点读取时补默认值）：

| 属性 | kind / 范围 | 默认值 | sim | 分组 / 标签 |
| --- | --- | --- | --- | --- |
| name | string | detection | true | 名称 |
| visible | bool | true | false | Visibility |
| cells | cells | 空 | true | 选中单元格 |
| opacity | float 0–1 | 0.5 | false | Visibility / 不透明度 |
| color | color | [1.0, 0.55, 0.2] | false | Visibility / 颜色 |
| collision_mask | bitmask32 | 0 | true | Collision / Mask |
| priority | float ≥ 0 | 1.0 | true | Collision / Priority（A1） |
| detect_event_trigger | node_ref → eventTrigger | 空 | true | 检测到敌人 eventTrigger |

场景规则：

- **占位**：可占位对象指类型登记了 collision_layer 和 independent_occupy、requires 条件成立（terrain 需已加载种类）、independent_occupy 为 true 且 Layer 非 0 的对象。占用格是它的 cells 和 cell 属性（terrain 的 cells、camera 的 position）；帧选区不算。两个可占位对象占用同一格且 Layer 有交集时拒绝。诊断 code 由 TERRAIN_OVERLAP 改为 OCCUPANCY_OVERLAP，消息仍给出坐标、最低的共同 Layer 编号和对方名称。
- **网格范围**：cells、cell、cell_frames 的所有坐标都必须在当前网格内。缩小网格时裁掉 cells 和各帧中超出范围的格子；cell 超出范围由该规则拒绝整次缩小。
- **引用**：新的 node_ref 属性沿用现有引用规则；删除仍被引用的对象会被拒绝（D13）。
- **已知边界**：在本计划之前创建的多个 camera 读取时，都会补成 [0, 0]、Layer 3 并默认勾选 IndependentOccupy，因此互相冲突，场景以纯文本打开修复。项目尚无需要保留的数据，接受这一结果并写入格式文档。

导出：只输出 sim=true 且 requires 成立的属性（现有规则）。camera 导出 name、position、碰撞四项、摧毁三项、detection_action、detect_event_trigger；jump 导出 name、start、end、cost；detection 导出 name、cells、collision_mask、priority、detect_event_trigger；terrain 在 kind 非空时多导出 independent_occupy。schema 增加 cell、cell_frames 两种 kind，并移除 laser。

### 模块目标

- **core**：把涂刷、直线、矩形、矩形边的形状算法和填充 / 轮廓几何移到与地形无关的模块，移动时保留 `.gd.uid` 并更新引用。占位改为按登记识别可占位类型，SceneRules 与工具拖动时的增量检查共用同一逻辑。SceneRules 的网格范围检查和 SceneOps.resize_grid 覆盖所有格子属性。SceneOps 提供按「格子目标」编辑格子、按类型放置对象（add_node 加设置 cell 属性，一个事务）和删除对象的组合操作。
- **state**：EditorContext 派生「当前格子目标」：选中节点有 cells 属性时为该属性；选中 camera 的某一帧时为该帧的 cells。帧选择与节点选择一起放在 DocumentSession，由 context 修改并发出信号；切换节点或地图，或撤销 / 重做 / 编辑后该帧不存在时清除。待创建状态（父节点、类型、已点击的格子）由 EditorContext 持有，树和画布只发意图或读取状态。删除对象登记为 EditorActions 动作，树菜单与 Delete 键触发同一动作。
- **ui/canvas**：CanvasTools 按目标类型登记工具（格子集合 / 单格），不再写死节点类型名单。选区工具编辑当前格子目标。新增放置工具（不进工具栏）和移动工具（进工具栏，新图标）；选择工具支持点选 camera 标记和 jump 的 S / E。MapScene 按类型登记绘制格子集合和单格标记，选中高亮通用；几何缓存按节点、属性和帧失效，相机或缩放变化不重建拓扑。CanvasTool 基类去掉 terrain 专用的提示和格数逻辑。
- **ui/panels**：树的创建菜单对含 cell 属性的类型（camera、jump）进入待创建状态；对象节点的右键菜单增加「删除」。Inspector 增加 cell 控件（两个整数框，可编辑，越界由事务拒绝）和 detectionAction 帧列表分组。工具栏读取由目标派生的可用工具。

以上是目标设计，具体类名、文件拆分和信号命名由执行者按 AGENTS.md 决定，并在汇报中说明。

### 阶段 1：画布能力通用化

不改格式，不改 terrain 的用户行为。

1. 选区工具改为编辑「当前格子目标」，目标暂时只有 terrain 的 cells。
2. CanvasTools 按目标类型决定工具可用性和默认工具，terrain 工具栏组成与默认工具不变。
3. 形状和轮廓算法移到通用模块。
4. MapScene 的格子集合绘制（填充、选中高亮、轮廓）改为按类型登记，terrain 为第一个登记者。单格标记的绘制登记留到阶段 2 的 jump 时再加，不预建。
5. 占位、超出网格检查和缩小网格裁剪通用化，诊断 code 改名为 OCCUPANCY_OVERLAP。
6. 同步 architecture.md、development.md 中受影响的模块说明。

### 阶段 2：IndependentOccupy、删除 laser、detection、jump、点选与删除

1. terrain 增加 independent_occupy 及预设值，占位规则按 D8 生效。
2. 删除 laser，同步菜单、schema、文档和测试。
3. detection 的全部属性、选区工具、绘制和导出。
4. cell kind、jump 属性、放置式创建（S → E）、移动工具、S / E 绘制，以及缩小网格时拒绝越界端点。
5. jump 标记的画布点选（D12）；删除对象（D13）。
6. 同步 scene_format.md、README.md、architecture.md、development.md。

### 阶段 3：camera

1. camera 的全部属性与 cell_frames kind（编解码、冻结、事务、schema、导出）。
2. 放置式创建（单击）、移动工具、位置参与占位。
3. Inspector 的 detectionAction 帧列表、帧选择、在画布上编辑帧选区。
4. 摄像头标记和帧选区的绘制。
5. 缩小网格时裁剪帧格子、拒绝越界位置。
6. camera 标记的画布点选（D12）。
7. 同步正式文档，并更新 roadmap.md 的对象放置一节。

逐阶段验收：每个阶段完成后，Codex 提交执行汇报，Claude Code 验收通过后才开始下一阶段。阶段内可以分段提交。

## 验收标准

### 阶段 1

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC1.1 | 6 个选区工具通过当前格子目标编辑，代码中不再用节点类型名单判断选区工具可用性；terrain 的目标是其 cells | 代码审查；terrain_editing、terrain_shapes 不放宽断言通过 |
| AC1.2 | terrain 的用户行为不变：工具栏组成、默认工具、拖动只预览、松开一次提交、Esc 取消、隐藏时禁用、未加载种类可编辑选区、提示文字和「已选 N 格」 | 现有 terrain 相关 headless 与 native 套件全部通过，断言不放宽 |
| AC1.3 | 形状和轮廓算法位于与地形无关的模块，terrain 和后续类型共用；移动后 uid 保留，没有残留旧引用 | 代码审查；搜索旧类名；project 套件资源检查 |
| AC1.4 | 格子集合的填充、选中高亮和轮廓由按类型登记的通用绘制完成；几何缓存在格子变化时失效，相机或缩放变化不重建 | 代码审查；现有渲染与缓存相关断言 |
| AC1.5 | 占位规则由 SceneRules 与工具增量检查共用；诊断 code 为 OCCUPANCY_OVERLAP，消息含坐标、Layer 编号和对方名称 | scene_model、terrain_occupancy 改 code 后通过；画布拒绝提示仍显示 |
| AC1.6 | 超出网格检查与缩小网格裁剪覆盖所有 cells 属性，现有结果不变 | scene_model、editor_state 中缩小网格的现有用例通过 |
| AC1.7 | 格式不变：同一场景的节点文本、项目文件、导出文件和 dump_schema 输出与基线逐字节一致 | 用基线和阶段 1 各生成一次并比较，结果写入汇报 |
| AC1.8 | `./tools/verify.sh --native` 全部通过，`git diff --check` 通过 | 汇报附检查数和日志位置 |

### 阶段 2

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC2.1 | terrain 的 Collision 组显示 IndependentOccupy，新节点和三种预设默认勾选；两个已加载 terrain 都勾选且 Layer 有交集时同格冲突，任一未勾选或 Layer 无交集时不冲突；把已重叠的一方重新勾选会被拒绝；旧文件缺少该属性时补 true 并报 PROPERTY_DEFAULTED | scene_model、node_codec、terrain_occupancy 新用例；native 中勾选操作 |
| AC2.2 | laser 不再出现在创建菜单、schema 和文档中；含 laser 的节点文件报 NODE_TYPE，场景以纯文本打开，把 type 改为 character 后可修复；节点版本仍为 2，导出版本仍为 1 | node_codec 拒绝与修复用例；scene_context 菜单检查；schema 断言 |
| AC2.3 | detection 的属性、默认值和分组符合本计划；树上可切换显隐；导出包含 name、cells、collision_mask、priority、detect_event_trigger，不含 visible、opacity、color | scene_model、node_codec、project_storage、scene_export |
| AC2.4 | 选中 detection 时工具栏为选择 + 6 个选区工具，行为同 terrain（预览、松开提交、Esc、隐藏禁用、网格外忽略）；detection 不参与占位；按自身颜色和不透明度绘制，选中时有高亮轮廓 | native UI 真实拖动；与 terrain 重叠时不被拒绝 |
| AC2.5 | jump 的属性、默认值和范围符合本计划；S 与 E 可以同格；端点必须在网格内，越界由事务或文本应用拒绝并定位到字段 | scene_model、node_codec、scene_export |
| AC2.6 | 在树上选择 jump 进入待创建状态：不创建节点、不进历史、选择和 Inspector 不变，提示栏显示当前要点击的是 S 还是 E；第一次点击后显示 S 预览，第二次点击以一个撤销步骤创建 jump 并选中，撤销后节点消失、重做恢复；用户流程第 9 条列出的取消方式都不留下节点和历史；网格外点击被忽略；在 Script 模式下发起时先切回 2D | editor_state；native UI 走真实右键菜单和点击 |
| AC2.7 | 选中 jump 时工具栏为选择 + 移动；拖动 S 或 E 标记到目标格，松开一次提交并可撤销；按在其他格无效果；同格时移动 E；隐藏时禁用；Esc 取消拖动 | native UI |
| AC2.8 | 可见的 jump 在起点格画 S、终点格画 E，选中时高亮；自身或父层隐藏时不画 | UI 套件检查绘制结果或可观察的绘制数据 |
| AC2.9 | 缩小网格时，detection 超出范围的格子与 terrain 一起删除并可撤销；jump 端点会超出范围时整次缩小被拒绝，诊断指出对象和字段，模型与历史不变 | scene_model、editor_state |
| AC2.10 | 选择工具点击可见 jump 的 S 或 E 即选中该 jump；其他位置保持现有行为 | native UI |
| AC2.11 | 对象节点的树右键菜单有「删除」，Delete 键在非文本焦点时删除选中对象；一个撤销步骤；固定节点不可删；有未应用草稿或仍被其他对象引用时拒绝并说明原因 | editor_state；native UI |
| AC2.12 | scene_format.md、README.md、architecture.md、development.md 与实现一致，包括 cell kind、对象表、IndependentOccupy 规则、导出校验、laser 说明和新的用户操作 | 文档审查与链接检查 |
| AC2.13 | 新增套件同步 verify.sh；含新类型的项目第二次保存字节稳定；失败操作后节点对象身份和历史不变；`./tools/verify.sh --native` 全部通过 | 汇报附检查数和日志位置 |

### 阶段 3

| ID | 可观察的结果 | 验证方式 |
| --- | --- | --- |
| AC3.1 | camera 的属性、默认值、分组和 sim 符合本计划；节点文本、项目存储、导出往返一致；旧文件缺少属性时补默认值并报 warning | scene_model、node_codec、project_storage、scene_export |
| AC3.2 | cell_frames 接受 1–100 帧，拒绝 0 帧、超过 100 帧、ticks 越界、帧对象缺少或多出字段、cells 重复或越界；诊断路径形如 `properties.detection_action[2].cells[3]` 并定位到正确行；冻结后各层容器只读 | scene_model、node_codec |
| AC3.3 | 在树上选择 camera 进入待创建状态（取消规则同 AC2.6），点击格子后以一个撤销步骤创建 camera 并选中；目标格被占用时提示占用者并保持待创建状态 | editor_state；native UI |
| AC3.4 | 选中 camera 且未选帧时，工具栏为选择 + 移动；移动工具点击或拖到目标格，松开后更新位置，占位冲突时拒绝并提示；帧选区不随之移动 | native UI；scene_model 占位用例 |
| AC3.5 | Inspector 的 detectionAction 分组列出各帧的序号、持续 tick 和格子数；可新增、删除（保留至少 1 帧）、上移、下移；tick 连续调整合并为一个撤销步骤；每项操作都可撤销 | native UI；editor_state |
| AC3.6 | 点击某帧后，工具栏为选择 + 6 个选区工具、默认涂选；选区工具只修改该帧的格子，画布显示该帧选区和高亮；再次点击该行取消帧选择，工具栏回到选择 + 移动；切换节点或地图、撤销导致该帧不存在时自动取消；删除选中帧时取消选择，上下移动时选择跟随该帧 | native UI；editor_state |
| AC3.7 | 可见 camera 在位置格画摄像头图标，使用其颜色和不透明度，选中时高亮；只在选中某帧时画该帧选区；隐藏时不画，工具禁用 | UI 套件 |
| AC3.8 | 缩小网格时各帧超出范围的格子被删除并可撤销；camera 位置会超出范围时整次缩小被拒绝 | scene_model、editor_state |
| AC3.9 | camera 位置按 Layer 和 IndependentOccupy 与 terrain、其他 camera 参与占位；默认的 Layer 3 不与三种地形预设冲突 | scene_model、terrain_occupancy 或新的占位套件 |
| AC3.10 | 选择工具点击可见 camera 的标记即选中该 camera | native UI |
| AC3.11 | 正式文档与实现一致；roadmap.md 的对象放置一节更新为剩余工作 | 文档审查与链接检查 |
| AC3.12 | 新增套件同步 verify.sh；第二次保存字节稳定；`./tools/verify.sh --native` 全部通过 | 汇报附检查数和日志位置 |

## 交接

- 确认范围：用户 2026-10-14 确认本计划，范围为阶段 1–3 的全部验收标准（AC1.1–AC1.8、AC2.1–AC2.13、AC3.1–AC3.12），没有条件项。交接前如需调整，PM 直接修改本文件；交接后本文件冻结，之后的变化另建记录。
- 执行授权：本计划不包含执行授权。用户向 Codex 下达执行指令即为交接，例如：「按 docs/agent/2026-10-14/018-object-placement-plan.md 执行 object-placement 阶段 1」。Codex 以收到指令时的 HEAD 为 Git 基线。
- 执行者：Codex；验收者：Claude Code；按阶段 1 → 2 → 3 逐阶段验收。范围、格式契约或用户可见行为需要变化时，写明问题交回 PM，不自行扩大范围。
- 验证要求：每个阶段运行 `./tools/verify.sh --native`，涉及格式的阶段检查第二次保存字节稳定，新增或删除测试同步 verify.sh，并检查 `git diff --check`。执行汇报逐项对应本计划的 AC 编号。
- 风险：
  - 阶段 1 大幅改动画布、工具和渲染，terrain 有回归风险。阶段 1 不改行为，以全套 native 验证为准。
  - 待创建状态与焦点变化、模态窗口、Script 切换、文档切换交织。尤其要确认从树的右键菜单进入待创建时，菜单本身的焦点变化不会立刻取消该状态，需要 native 测试走真实菜单。
  - cell_frames 最坏可达 100 帧 × 10000 格，节点文本很大。本期只设上限，不做性能优化；若实测明显卡顿，在汇报中说明。
  - 读取时补默认值可能违反场景规则（见「已知边界」）。项目尚无需要保留的数据，接受并写入文档。
  - laser 删除按 P1 不升版本，偏离 AGENTS.md「删除属于不兼容变更」的一般规则，依据是重构决策 D4（尚无需要保留的数据）。
