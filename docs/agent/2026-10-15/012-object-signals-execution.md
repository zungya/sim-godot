# object-signals：执行汇报

- 任务 ID：object-signals
- 日期：2026-10-15（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：实现、全量验证与一次性清理完成，待 Claude Code 验收
- 依据：用户授权执行 [011-object-signals-plan.md](011-object-signals-plan.md)，交接提交为 9bd963554483a09869546f4b478d02dff5548122，包含 D1–D8、P1–P11 和 AC1–AC14
- Git 基线：9bd963554483a09869546f4b478d02dff5548122（计划记录的实现基线为 537cf1f491909ea023a8e7b742d3dd1e87424a20；本次从包含该计划的干净工作区开始）
- 实际提交范围：上述 Git 基线之后至本报告引入提交；实现、资源、测试、正式文档、交接索引和本报告同提交，实际 head 由本文件引入提交解析，不预填自身 SHA
- 问题 ID：无返工单；覆盖 AC1–AC14；P10 同时处理 object-placement 阶段 3 的非阻塞说明 2
- 下一接手者：Claude Code

## 完成与证据

| AC | 实际结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC1 | sim-node 4、sim-project 4、sim-scene 3；schema 同步；旧项目先报一条版本消息并拒绝进入，旧节点拒绝，不迁移；F5 默认目录为 workspace_preview_v4 | node_codec / project_storage 版本边界；project_manager 真实入口；workspace_preview / workspace_slice；下方 F5 磁盘复核 | 已完成 |
| AC2 | object 完整登记 position、显示 / 碰撞 / 摧毁、pickup 与 custom_properties；默认 Layer 2、金色、可拾取，无 independent_occupy；can_be_picked=false 仍保留并导出拾取引用 | scene_model 精确属性 / 顺序 / 分组 / 默认值；codec / storage / export 非默认 fixture | 已完成 |
| AC3 | object 单击完成待创建，选中后仅选择 / 移动；取消不留节点或历史；可与墙、camera、其他 object 同格；图标使用自身颜色 / 不透明度。CellMarkers 登记 shape，绘制与预览均按 shape 分派，消除 camera 标签判断 | object_signals headless / native 真实菜单、点击、移动、取消、重叠、点选、显隐及像素；原 camera_placement 两项 native 像素检查继续通过 | 已完成 |
| AC4 | key_values 为有序 0–100 行，每行恰含 key / value；键名限制、Unicode 首尾空白、区分大小写重复、空值 / 原样空格、单行与长度均检查，诊断包含行索引与字段；数组和行冻结，候选 / 克隆 / 默认值不别名 | scene_model；node_codec 精确路径 / 行号、默认值与冻结回归；project_storage 完整往返与第二次保存稳定 | 已完成 |
| AC5 | 静态键值行模板支持添加唯一默认键、改名 / 改值、删除和排序，独立撤销；Enter / 失焦 / 切节点 / 切地图 / 应用 / 保存提交当前输入；非法输入恢复模型值，不改变历史 | object_signals 真实文本与按钮操作、原对象身份 / 历史检查、保存后重新读取；editor_state 非法键值草稿原子拒绝 | 已完成 |
| AC6 | area 绿色、50% 不透明度，含 cells / Mask / Priority，无检测事件；接入六种工具，不占位；缩小网格同事务裁剪 cells | scene_model 默认值 / 占位；object_signals 六种真实笔划与缩小 / 撤销；codec / storage / export 非默认 area | 已完成 |
| AC7 | timer 的 interval 默认 1，严格整数 1–2147483647，拒绝非法输入且不夹取；位于事件列表上方，标注 tick；events 复用既有有序事件列表 | scene_model；node_codec；object_signals 原生非法 / 最大整数输入、撤销、事件菜单；event_layer 列表操作回归 | 已完成 |
| AC8 | noticeCli 只含 name；类型登记 max_count=1，菜单禁用第二个并提示原因；事务、文本与磁盘解码统一受数量校验，schema 包含 max_count | scene_model / node_codec / editor_state 第二个目标拒绝；object_signals 真实菜单禁用；scene_export schema | 已完成 |
| AC9 | signalEvent 只有 name / signals；signal_list 结构由 PropertySpec 检查，目标及格式由 SceneRules 检查；payload 来自目标类型 signal_payload，当前 noticeCli 为 message 文本；允许同目标重复；嵌套诊断与行号完整 | scene_model 结构 / 目标 / 缺多字段 / 非法文字 / 100 与 101 项；node_codec 嵌套精确路径 / 行号、旧字段拒绝；editor_state 非法草稿保留身份、历史和原文 | 已完成 |
| AC10 | 静态信号行 / 字段模板按格式登记生成；添加菜单包含已加入目标，无目标 / 100 行时禁用；新行展开，重新选择全部收起；收起显示摘要；文字、排序、删除可撤销，展开随排序及其撤销；目标改名刷新标签。展开状态仅存 UI | object_signals headless / native 全部真实菜单、文本、折叠、排序、undo / redo、删除、重命名、保存、100 行及关闭焦点清理；codec / storage / export 不含 UI 状态 | 已完成 |
| AC11 | 删除信号列表引用的 noticeCli、timer.events 引用的事件均具名拒绝；SceneTransaction 支持解析 signals[i].target；状态栏、画布提示、Output 同文，模型及历史不变 | scene_model / editor_state 精确嵌套字段与提示；object_signals 两条引用链的三个界面位置核对 | 已完成 |
| AC12 | 导出包含新增模拟字段与有序内容；schema 输出新 kind、max_count、signal_payload；正式文档写明完整属性、格式、字段清单与定时 / 拾取 / 信号语义约定 | scene_export 全字段 / schema 检查；scene_format、README、architecture、development、roadmap、fixture README；本地链接与 JSON 示例核对 | 已完成 |
| AC13 | 新 object_signals 注册 headless 与 native，资源 uid 已导入；codec / storage / export fixture 均含非默认 object、自定义属性、area、timer、重复目标信号；保留存储稳定性回归 | 全套 ./tools/verify.sh --native：32 个 headless + 21 个 native 套件，7890 项检查、0 失败 | 已完成 |
| AC14 | 全部验证通过后按 P9 删除 workspace_preview_v3；无测试残留；四个其他引擎目录原地保留；随后默认 F5 场景启动并保存 v4 预览 | 下方删除前清单、审计文件与 F5 输出；磁盘重新读取确认项目及 10 个节点均为 v4 | 已完成 |

## 验证与偏差

- `./tools/verify.sh --native`：资源导入通过；32 个 headless 套件共 6576 项，21 个 native 套件共 1314 项，总计 7890 项检查、0 失败。最终日志 `.godot/object-signals/full-native-final.log` 与各套件 `.godot/verification/`，无 SCRIPT ERROR / ERROR。
- 新增 object_signals：headless 76 项、native 77 项；editor_state 增至 661 项；scene_model 770 项、node_codec 696 项、project_storage 528 项、scene_export 42 项。原 camera_placement 原生 52 项继续通过。
- 定向开发先更新了旧 signal / message 与版本断言；新增 UI 套件首次运行修正了占位查询 API 名称，并在新布局 / 切换节点后等待布局完成再发送真实输入，避免测试点错控件。失败均立即退出套件，修正后全套通过；开发日志保留在 `.godot/object-signals/`。
- `git diff --check`、修改文档的本地链接、scene_format 三个 JSON 示例检查通过；示例版本分别为节点 4、项目 4、导出 3。Godot 为 4.7.2 / macOS / Forward+。未改窗口控制与显示设置，未运行 --display。

无范围扩展。object 的属性顺序以计划的属性表为准（name、position、visible…）；camera 与 terrain 的既有属性顺序不变。timer 使用严格 JSON 整数表单，不经 SpinBox 夹取。节点 / 地图切换由 context 在改变选择前统一提交表单，ScriptController.apply 与保存也先提交；行清理先断开焦点回调。编辑器仍只编辑数据，没有运行定时器、拾取、事件或信号，也没有增加自动删除用户项目的功能。计划及历史交接记录未改写。

## 本机一次性清理与 F5 复核

清理时间：`2026-10-15T17:16:03.489866+08:00`，在全套验证返回 0 失败之后。唯一清理根目录：

`/Users/zungya/Library/Application Support/Godot/app_userdata/sim-front/`

删除前扫描没有发现旧 F5 游戏进程，保留 Godot 编辑器；测试临时目录已由夹具清理。本次实际删除前清单如下：

| 目录名 | 文件数 | 字节数 | 删除结果 |
| --- | ---: | ---: | --- |
| workspace_preview_v3 | 17 | 216700 | 已删除 |

其余只有 `logs`、`shader_cache`、`vulkan`、`objectdb_snapshots` 四个引擎目录；没有删除或重建，清理前后的设备号与 inode 相同。删除后匹配的旧目录 / 测试残留为 0。审计记录 `.godot/object-signals/cleanup-audit.json` 包含删除前目录清单、逐项结果和四个保留目录的身份，终端记录 `.godot/object-signals/cleanup.log`。未清理其他位置的项目。

随后用 native Godot 加载 ProjectSettings.application/run/main_scene 指定的默认 F5 场景，通过公开 project.save 动作保存；验证脚本 `.godot/object-signals/check_f5.gd` 和日志 `.godot/object-signals/f5-preview.log` 留在忽略目录，没有增加产品入口：

```text
F5 preview verified: /Users/zungya/Library/Application Support/Godot/app_userdata/sim-front/workspace_preview_v4 · project v4 · nodes v4 · 10 nodes · Event present · grid 45 × 45
```

再次从磁盘读取 `workspace_preview_v4/project.sim.json`，确认清单为版本 4、一张地图、包含 event 的 10 个节点全部为版本 4。最终根目录只有四个引擎目录和新的 workspace_preview_v4，旧 workspace_preview_v3 不存在。

## 交接

请 Claude Code 以本报告引入提交为 head、9bd963554483a09869546f4b478d02dff5548122 为 base，复核 AC1–AC14。重点检查两种复合 kind 的边界 / 冻结 / 行号，目标格式登记与信号列表，文本提交 / 失焦清理 / 排序展开状态，具名删除提示，shape 登记对 camera 的影响，以及本机清理和 v4 预览。当前结论为实现与验证完成，待独立验收。
