# sim-front 开发约定

这是 Godot 4.7 的兵棋场景编辑器。先阅读 `docs/architecture.md`、`docs/development.md` 与 `docs/scene_format.md`，通过静态 `.tscn` 场景理解面板组成。用户场景是 JSON 数据，不执行用户提供的 GDScript。

文档分类见 [docs/README.md](docs/README.md)，任务与历史交接见 [docs/agent/README.md](docs/agent/README.md)。

## 项目协作流程

涉及需求、计划、执行、验收或返工时，使用 [sim-front-workflow](.agents/skills/sim-front-workflow/SKILL.md)。默认 Claude 与用户讨论需求并写计划，Codex 执行 / 返工，Claude Code 审查 / 验收并可按流程自行修复；用户明确指定的分工与授权优先。

所有实际交接 Markdown 放 `docs/agent/YYYY-MM-DD/`，每次交付提交 Git，标题用 `[Claude][plan / rework-plan / fix / review]` 或 `[Codex][execute / rework / review]` 加任务 ID 和具体动作。按 skill 记录交接时的计划提交、真实提交范围、问题 ID 和实际作者，不自动发送跨聊天消息；记录交接前可原地修改，交接后冻结。当前用户已经明确授权的实现步骤继续执行，无需反复确认。

## 边界校验与模型

只在四类边界校验：文本解析（StrictJson / NodeCodec / 清单）、文件系统 IO、SceneTransaction 编辑事务、用户表单输入。边界内直接读取已登记且通过校验的类型和属性，不重复检查模型类型，不用 `props.get` 补默认值，不对已有类型反复转换，不用生命周期守卫掩盖自身控件的初始化或清理问题。非法输入返回诊断并拒绝，不夹取或静默替换。

SceneDocument 持有场景，SceneNode.props 恰好包含类型登记的属性。已提交的节点及容器属性被冻结，不能原地写入；只能通过 SceneTransaction 的 `set_value`、`add_node`、`replace_node`、`remove_node` 修改候选副本，经 validate 后提交 SceneEdit。UI 和画布使用 `EditorContext.edit` / `edit_in`，常用操作组合到 SceneOps。失败不改变模型、历史或草稿，无变化不进入历史。

SceneDocument.create、NodeCodec.decode_scene 和 SceneEdit 管理节点集合；校准窗口同样用事务修改私有草稿。连续控件用「节点 id + 属性名」作为 merge_key，操作结束时封口历史，避免一次拖动产生大量撤销步骤。

## 新增对象类型与属性

1. 在 `editor/core/scene/node_types.gd` 的类型登记中定义类型、唯一允许的 parent 和完整 PropertySpec 列表。给已有类型加属性也修改这里；每项明确 kind、运行时默认值、范围、引用 targets、requires 及 UI 标签 / 分组。
2. 明确每项属性的 sim：模拟输入设 true，只影响编辑器显示设 false。visible、opacity、color 和 Basemap 的全部属性不导出。requires 指向的属性为空时，该属性仍保存在节点文本中，但 Inspector 禁用且导出省略。
3. 登记自动接入树的创建菜单、通用 Inspector、NodeCodec、ProjectStorage、SceneExport 和 schema，不复制类型名单或序列化分支。需要跨节点约束时修改 `editor/core/scene/scene_rules.gd`；需要 terrain 预设值时修改 `editor/core/terrain/terrain_presets.gd`。需要新 kind 才扩展 `property_spec.gd` 的编码 / 解码 / 检查及 `ui/components/inspector_property_row.gd/.tscn` 的控件映射。
4. 只有需要专用编辑体验时才增加 Inspector 分组、MapScene 渲染或 CanvasTool 子类；工具在 `ui/canvas/tools/canvas_tools.gd` 登记，按钮使用静态模板。所有修改仍走事务，控件不持有用户数据副本。
5. 在 `tests/verify_scene_model.gd`、`verify_node_codec.gd`、`verify_project_storage.gd`、`verify_scene_export.gd` 中补有意义的默认值、往返、拒绝和边界验证；涉及状态 / UI 时补 editor_state 或相应 UI 套件。特别检查 sim / requires、schema 默认值、未知 / 缺失属性、引用、失败后对象身份与历史不变，以及第二次保存字节稳定。
6. 同步 `docs/scene_format.md`；新增用户操作时更新 README / 开发文档；涉及导出或仿真时同步 pysim、测试和对拍场景。字段不能只存在于控件或运行时字典，保存不得静默丢失登记数据。

当前处于开发阶段，没有必须保留的项目或导出文件。不兼容变更（改名、删除、改变含义、收紧范围、改变 parent、新增固定节点）增加对应的节点 / 项目 / 导出版本；旧版本明确拒绝，旧项目重建，不写迁移、兼容分支或保留过时格式测试。项目结构变化使旧清单无法使用时同步增加 ProjectStorage.VERSION，让项目在打开入口按版本拒绝；更新格式文档与开发预览目录。

新增属性不升节点版本：当前版本磁盘文件缺失属性时补登记默认值，每项报 PROPERTY_DEFAULTED warning，文档视为已修改；正常 Script 草稿缺失属性仍拒绝。未知属性始终拒绝。新增对象类型不影响已有同版本文件。导出有独立版本，只增字段保持版本，读取方忽略未知字段；不兼容变更同步更新导出版本与格式文档，不预建迁移框架。

## Python 仿真同步

`pysim/` 读取导出文件，复刻 Godot 仿真，与命令行运行器逐字节一致。以后添加任何功能，都先判断是否影响 Python 仿真。凡改变以下任一项，必须在同一任务中同步修改 pysim 与测试、扩展对拍场景，并通过 `./tools/verify.sh`：

- 导出格式或 schema。
- 仿真语义：调度、动作、占位、视野、检测、事件、规则定时、行为树、交互规则。
- 观测、世界事件或协议。

纯编辑器界面或工具改动，在计划中注明不涉及 Python 仿真。计划的验收标准必须包含同步核对项，验收时检查代码、对拍覆盖和实际结果。当前 pysim 已支持行为树及 none / capture / fps 全部规则，可选 pysim.rl 提供张量与批量环境。影响策略输入时同步 rl 通道 / 特征 / 掩码和 torch_tests；torch 测试按文档单独运行。使用方式与模块对应见 [Python 仿真](docs/python_sim.md)。

## 新增逻辑规则类型

时机 / 条件 / 动作在 `editor/core/logic/types/` 添加可信 LogicType 模块，声明 id、category、固定英文 label、PropertySpec 参数及 matches / accepts / execute 钩子，再加入 LogicTypes.MODULES。参数的 targets、required、loaded 明确引用约束，对外通道 signalFormatOut 在实例 fields 声明字段名与默认值；NodeTypes.signal_payload 的 fields 使用 keys_from=fields 指向该声明。payload 的 key 与顺序必须一致。Inspector 字段编辑经 SceneOps 同一事务同步所有引用动作，改名 / 排序保留值，只改默认值不改已有动作；Script 未同步时整体拒绝，诊断定位到引用规则的具体 key。切换目标按同名字段保留值，新增字段取新通道默认值并按声明排序。NodeTypes、logic_rows、SceneRules 和 schema 共用登记，UI 不复制类型名单。

新增时机同步 Simulation 的分派钩子，规定与动作、出局、掉落、检测及 every 的顺序；本版动作不连锁，未来引发新时机时另行规定链路与上限。同一任务同步 pysim、schema 副本、默认真实对拍与定点顺序断言，并更新场景格式 / 协议 / 开发文档；影响观测时补 torch 测试。验证规则行的完整路径、必填 / 可空引用、payload、深度冻结、字节稳定及失败后的模型 / 历史不变。

## 对外文字与登记名称

协议的 message（含 link / busy / 预检）、schema、命令行工具和 pysim 库的固定输出一律用英文，不随系统或界面语言变化。用户输入的名称、字段和值保留原样，不翻译。错误判断使用 code 和稳定字段，不解析 message。

PropertySpec 的 label / option_labels、逻辑规则、交互规则、行为树节点与模板、分析规则与目标、本机设置分类与设置项的名称统一用固定英文；界面、schema 与文档使用相同名称。新建时自动生成的默认名称也使用英文。StrictJson 等双用途诊断先产生固定英文，界面翻译留在展示边界，不改协议或文件字节。分类与完整名称见 [文字规范](docs/i18n.md)。

## 状态与模块边界

- `core/` 只依赖 core 和 Godot 非 UI API，保存数据规则与文件服务。
- `state/` 持有编辑器状态：EditorContext 管理项目、文档、选择与工具，只持有仿真引用、端口与展示信号，不驱动仿真运行，在项目 / 活动文档切换前发出状态信号。DocumentSession 管理历史 / 保存点、草稿和磁盘原文，DiagnosticStore 管理诊断，BasemapCache 管理纹理。state 不引用 Control，唯一例外是 EditorActions 判断文本框焦点。
- `controllers/` 协调公共流程，SimulationController 驱动仿真生命周期、每帧推进、日志和退役连接回收；ProjectController 不引用面板，ScriptController 只使用 setup 传入面板的公共接口。面板 bind(context)，按信号观察并刷新，不互相查找或调用。
- Workspace 是组装根，持有对话框、动作注册和视图信号转接，不复制模型、草稿、选择或修改标记。相机与坐标显示由 MapView 管理，各文档视图快照保存在 session.view。
- 布局在 `.tscn` 维护，相关脚本与场景相邻。跨模块及测试只使用公共接口，不访问其他模块以 `_` 开头的成员。快捷键只由 EditorActions 分派，菜单 / 工具栏 / 操作按钮触发同一动作；MapView 只处理画布手势输入。

## 分析工作线程

分析核心在专用工作线程中运行，只读取开始时的 SceneDocument.overlay 快照，不访问当前可编辑文档、场景树、Node / Control、主线程专用 API 或可变静态状态。登记表构造后只读；预演缓存与跨线程状态通过 Mutex 发布，主线程每帧只读一次状态快照，再更新界面。取消只请求标记，协程由原驱动线程继续推进；关闭 / 退出必须回收线程。按规模增长的分析循环按固定间隔调用 checkpoint（沿用同文件惯例），以保证取消响应；按步驱动仍遵守预算，工作线程用大预算连续推进，不为界面帧率插入等待。算法与计算顺序不因调度方式改变。

## 数据完整性、保存与恢复

场景使用稳定 UUID v4，对象使用稳定 ID。名称不是身份，改名不改变引用或文件关联；引用不用显示名称、数组位置或 UI 路径。JSON 不保存 Texture2D、渲染缓存、相机或交互预览。terrain 的 cells、未加载时保留的当前属性、完整 32 位掩码、引用、校准和显隐必须往返。切换 / 加载种类写入新预设，卸载只清空 kind；缩小网格在同一事务中删除范围外 cells，均可撤销。

有效模型、SourceDrafts 和 disk_texts 分开管理。正常场景的全部草稿作为一个事务应用；同节点文本与 Inspector 的并发修改保留 SOURCE_CONFLICT，不能静默覆盖。带草稿的节点不能被删除或由撤销 / 重做移除。损坏场景只有整场景原文，没有替代模型；用原文叠加草稿整体解码修复，失败保留全部原文。

项目写入集中在 ProjectStorage：复用未变节点文件，为变化节点暂存新版本，再原子替换清单。保留提交前后的外部文件指纹检查；失败保留旧清单及未保存内容。创建地图时导入底图到 `assets/`，引用使用项目相对路径，禁止覆盖源文件。旧版本、失败暂存文件和未使用资产未经明确保留策略不得自动删除。独立导出由 SceneExport 同目录暂存后重命名，导出不标记项目已保存。

修改标记由 history.state_id 与 saved_state、草稿和文档顺序得出。关闭 / 退出沿用保存、放弃、取消；重新读取有修改时先确认，保存失败不能继续关闭。外部变化时，干净项目重新读取，有修改则保留内存内容并报告冲突。

诊断字段为 severity、code、message、text、scene_uid、node_id、file、line、field；message 保存固定英文说明，text 保存供界面翻译的消息 id 与参数，显示时用 UiText.render(text)，不把译文写回 message；行号从 1 开始。DiagnosticStore 与 Output 活动日志独立，清空日志不清除诊断；warning 不让树标红且不阻止保存。日志经 context.log_message 信号绑定到 OutputPanel，失败命令通过 output_requested 显示 Output。

## 常驻工作区与输入

`ViewportSplit/MainWorkspace` 下的 CanvasWorkspace（Toolbar + MapView）与 NodeScriptPanel 静态常驻，顶部 2D / Script / Analyse 互斥显示，2D 与 Analyse 共用画布，使用 ViewportWorkspace.show_2d / show_script / show_analyse 并同步动作状态。不得用 queue_free、移除 / 重建画布、重复实例化、set_process(false) 或 PROCESS_MODE_DISABLED 切换中心模式。隐藏画布继续 process / resize，保留地图、纹理、相机与选择。

进入 Script 先取消画布手势与预览；隐藏 MapView 先检查可见性再处理输入。G / C / Home 通过 canvas 作用域阻断，菜单快捷键只显示、不分派。文本框保留自身撤销，应用与保存动作在文本焦点下可用；模态窗口阻断全局动作。

BottomDock 独立于中心模式，Output、Validation、Map overview 常驻，Terrain 为条件页。Script 与 Output 可同时显示，切模式不改底部高度、页签或折叠状态。切地图保持中心模式并绑定新会话，保存 / 恢复每张地图视图；删除最后地图或关闭项目回到 2D，清理 Script 上下文与焦点。项目管理页和整个项目区域的导航可按各自生命周期清理数据。

## 验证与资源

运行 `./tools/verify.sh`；UI / 输入改动运行 `./tools/verify.sh --native`，窗口控制 / 显示设置改动再加 `--display`。局部开发可指定套件；SIM_FRONT_GODOT 指定 Godot 路径。默认流程还运行 uv 管理的 pysim 测试和真实 Godot 对拍，缺少 uv 或对拍不能运行时失败；也可指定 `pysim` 单独运行。验证覆盖大小窗口、Script 中 resize、相机 / 纹理保留、隐藏输入和真实控件操作，不只看 visible 值。

测试使用 VerifySuite、UIFixture 的公共 API 与真实输入，失败或脚本报错立即退出对应套件。循环汇总失败项后断言，不为等价数据重复检查。临时项目由夹具创建并清理，不向仓库 fixture 写测试数据；自动测试不输出截图。生成缓存、探针、人工截图和日志放 `.godot/`。

移动资源保留 `.gd.uid` 并更新 res:// 引用，删除脚本一并删除 uid；新增 / 删除测试同步 tools/verify.sh。修改后确认资源导入、必要验证和 git diff --check 通过。

## 界面 i18n

编辑器界面源文一律英文，中文只写 editor/i18n/zh_CN.po；分类按 docs/i18n.md，登记标签、专业名、动作 / 节点 id、文件与协议固定英文，用户名称与数据不翻译。静态 .tscn 说明控件显式开启自动翻译，动态说明先 UiText.t 翻译模板再填参，不翻译节点路径 / 字典 key 或拼好的整句。应用根禁用自动翻译以保护用户数据。

语言启动时由 Interface / Language 确定，缺失为 en；更改重启后生效。UiText 只在主线程使用。分析与 core 不调用 tr / TranslationServer；线程说明用 TextMessage 的 id + args 交给主线程 UiText.render。Diagnostic.message 和机器输出始终英文，text 只供界面，协议 / 导出 / 保存不得使用翻译。新增文案补 PO 条目与 i18n / i18n_ui 覆盖；测试使用临时设置文件，重启以替身验证。

监控网页源文同样使用英文，中文目录为 pysim/src/pysim/gateway/static/zh_CN.json。Python 只向展示层提供英文消息 id 与参数，浏览器翻译；用户名称、协议 JSON 和记录原文保持原样。面板 --language 覆盖保存的语言，网页切换独立保存到 gateway.json，不改编辑器设置。修改面板文字时同步目录与 gateway 测试，不把 CLI 或 Python f-string 条目复制进编辑器 PO。
