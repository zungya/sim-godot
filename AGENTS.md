# sim-front 开发约定

**重构进行中。** 在 `docs/refactor/` 的全部阶段完成前，`docs/refactor/design.md` 与 `docs/refactor/phases.md` 优先于本文件及 `docs/` 中绑定旧实现的条款（例如 `mark_map_changed`、`SceneDocumentController`、`SceneDocumentSession`、`UNREGISTERED_PROPERTY`、`MapLayers`、v1 字段名、Script 模式解绑 G / C accelerator）。本文件中关于数据完整往返、失败不修改模型、结构化诊断、2D / Script 常驻实例、BottomDock 独立、保存与关闭流程的原则继续有效。每次只实施 `phases.md` 中当前阶段的范围。

这是 Godot 4.7 的兵棋场景编辑器。先阅读 `docs/architecture.md`、`docs/development.md` 与 `docs/scene_format.md`，通过静态 `.tscn` 场景理解面板组成。用户项目的节点描述是 JSON 数据，不执行用户提供的 GDScript。

## 新功能必须进入节点文本体系

- 新增场景节点或持久属性时，同时实现模型、Inspector、节点文本、校验和保存/读取。不得仅在控件或内存字典里保存用户数据。
- `SceneCodec` 是节点文本格式的权威入口。模型字段必须加入明确的运行时字段集合；未登记字段会报 `UNREGISTERED_PROPERTY`，禁止在保存时静默丢失。新增字段同时补齐编码、必需/可选字段检查、类型与范围检查、模型转换，以及适用的跨节点约束。未知字段保持拒绝，格式不兼容时明确增加版本并提供迁移方案。
- 场景使用稳定 UUID，对象使用稳定 ID。名称不是身份，改名不能改变引用或文件对应关系。引用不得使用显示名称、数组下标或 UI 节点路径。
- JSON 不保存 Texture2D、渲染缓存或交互预览。地形坐标、未加载种类的属性副本、32 位掩码、引用、校准和显隐属于用户数据，必须完整往返。
- 文本编辑进入 `SceneDocumentSession` 的草稿；经 `SceneCodec` 生成和校验候选副本后，才由 `SceneDocumentController` 提交。关联编辑使用 `compile_scene` 一次验证，不能部分应用失败事务。
- Inspector/画布更改通过模型入口完成，再调用 `EditorWorkspace.mark_map_changed` 统一同步文本、诊断和修改标记。不得绕过现有占位或引用校验。
- 当前有效模型、待修复草稿和磁盘基线分别管理。同节点文本与 Inspector 的并发修改必须保留冲突，不能静默覆盖。损坏项目恢复必须保留整个场景的原始文本，不能把临时显示用的替代数据当作原文件保存。

## 模块边界与保存

- `editor/core` 保存纯数据规则和文件服务，不访问 UI 场景节点。`controllers` 协调跨面板行为；`ui` 定义控件、绑定值并发出操作信号。
- 静态布局在 `.tscn` 维护，相关脚本与场景相邻。跨模块调用公共接口，不调用其他模块的私有方法。
- 用户项目文件写入集中在 `ProjectStore`：先验证完整项目、暂存新版本和资源，再原子提交清单。保持外部文件指纹检查，失败保留之前的磁盘版本及未保存内容。
- 资源引用使用项目相对路径，导入资源保存时复制到项目；禁止覆盖用户的源文件。旧版本和资产未经明确的保留策略不得自动删除。
- 错误使用结构化诊断：severity、code、message、scene_uid、node_id、file、line、field。Output 可定位，树节点可标红；清空活动日志不清除当前错误。日志通过 `OutputPanel.log_message` 写入。
- 修改标记由保存基线与草稿比较得出，不能只依赖一个永久置真的布尔值。退出/关闭/重新读取沿用保存、放弃、取消流程，保存失败不能继续关闭。

## 中心工作区与常驻实例

- `ViewportSplit/MainWorkspace` 下的 `CanvasWorkspace(Toolbar + MapView)` 与 `NodeScriptPanel` 必须保持静态常驻。顶部 2D / Script 切换互斥显示，沿用 `ViewportWorkspace.show_2d` / `show_script` 和菜单状态同步。
- 不得用 `queue_free`、移除 / 重建画布、重复实例化、`set_process(false)` 或 `PROCESS_MODE_DISABLED` 实现 2D / Script 切换。后台画布隐藏但继续 process，保留地图、纹理、相机与选择，resize 与视图适配持续有效。关闭项目后清理用户数据与项目管理页生命周期不受此模式切换约束影响。
- 进入 Script 必须取消未完成的画布手势和预览，并阻断隐藏画布的鼠标、全局按键与快捷键输入。隐藏 MapView 的输入先检查可见性；Script 模式移除 G / C 菜单 accelerator，回到 2D 恢复。文本编辑的应用、保存和光标操作保持可用。
- `BottomDock` 独立于中心模式，包含 Output、Validation、Map overview 三个常驻页及条件 Terrain 页。Script 与 Output 必须可同时显示；切模式不得自动调整底部高度、页签或折叠状态。
- 切换地图在当前中心模式中绑定对应文档，继续按地图保存和恢复视图；删除最后地图或关闭项目必须回到 2D 并清理 Script 上下文和焦点。布局验证覆盖大小窗口、Script 中 resize、相机 / 纹理保留和隐藏输入，不能只检查控件 visible 值。

## 验证

数据变更添加有意义的往返、失败不修改和边界验证，覆盖新增字段、跨节点引用与损坏文件修复。UI 更改检查原生输入及大小窗口布局。运行 `./tools/verify.sh`；需要检查原生窗口时运行 `./tools/verify.sh --native`。环境可通过 `SIM_FRONT_GODOT` 指定 Godot 路径。

资源移动保留 `.gd.uid` 并更新 `res://` 引用。生成缓存、截图与测试日志放在 `.godot/`；自动测试使用临时项目，不在仓库的示例项目中保存测试数据。
