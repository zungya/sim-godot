# analyse：阶段 4b 动态分析界面执行汇报

- 任务 ID：analyse
- 日期：2026-11-26（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 4b 实现、验证完成，待 Claude Code 验收
- 依据：[阶段 4 修订](../2026-11-25/007-analyse-phase-4-plan-revision.md)（交接提交 `b3b590c`，用户已确认），未替换部分遵循[原阶段 4 计划](../2026-11-25/005-analyse-phase-4-plan.md)（`bb01f43`）；[阶段 4a 验收单](004-analyse-phase-4a-review.md)（`1115e75`）及本次用户指令，仅授权 4b。
- Git 基线：`1115e75d187f05ef0e3bd85e8a1637d57ea54856`，`master`，开始时工作区干净。
- 审查目标：本汇报与代码、测试、正式文档及索引同提交；实际 head 由本文件的引入提交解析，不预填自身 SHA。
- 下一接手者：Claude Code（AC4.15–AC4.21 验收）。

## 实现与边界

规则行通过 `AnalysisRules.node_types(true)`、`entries(type, true)`、`targets()` 和 `new_rule(..., include_dynamic=true)` 生成 character / camera 及动态种类，不复制模块名单。同阵营来源、入侵者自身和无效目标在规则行 / 结果说明显示原因。新增控件在 `analysis_panel.tscn` 中静态维护：时间上限、自动值提示、强度下拉框、进度条和滚动区外的取消按钮。默认时间留空、强度中；非法文本（包括非空的 `null`）拒绝并恢复旧值，准备完成后显示自动 tick 数。

每张地图的 AnalysisState 持有参数、预演缓存、运行阶段 / 进度和结果。AnalysisController 用 `SceneAnalysis.create_task()`，每个 process frame 最多调用一次 `step(12000)`；状态显示预演、搜索、复核条数和修正轮次。普通状态变化刷新表单 / 画布，独立 `analysis_progress_changed` 信号只刷新进度，避免每帧重建输入。完成前不发布部分结果，运行期间分析输入和画布分析工具锁定，滚动与取消仍可用。

取消覆盖地图编辑、撤销、重做、文档替换、同项目外部重载、切图、关闭项目、开始仿真以及主动取消；清空结果、保留输入并提示原因，旧任务不能回写新会话。2D / Script 切换不取消。相同项目重载时，EditorContext 按稳定地图 uid 复用 AnalysisState，保留输入并使派生结果 / 缓存失效；关闭或打开其他项目不携带状态。退出控制器时取消尚未完成任务，不关闭用户编辑器。

预演缓存按地图保存；概率、权重和响应时间变化不清缓存，核心继续核对地图身份、入侵者及覆盖时限。完成状态说明是否复用。结果明细显示选中那次内核复核的一致性和修正轮次、动态事件、规模警告及未采用候选的可读失败原因。画布沿用事件 / CDP 标记，增加动态种类文字、蓝色等待圈和按格累计的等待时长。

### N9：主分析与自定义路线隔离

主任务始终传 `waypoints=[]`。自定义路线独立计算：静态沿用 `custom_route()`，动态使用该接口内部相同的 `create_task(..., custom_only=true)` 分帧执行，因此也可取消；没有把同步的一次执行包装器放在界面帧里阻塞运行。测试将结果与公开 `custom_route()` 逐项对照。

自定义结果单独合并为显示行，失败只产生自定义错误行，不改变四类自动搜索结果。合并显示时复制自定义复核说明，不修改主结果的标签或说明。专用回归构造“自定义路线在按勾选目标上更好”的情况，仍要求主结果等于不带路线点的核心分析，证明没有把自定义候选送回自动池。

### 分析核心的最小公开接口改动

| 接口 | 原因及范围 |
| --- | --- |
| `AnalysisRules.new_rule(..., include_dynamic=false)` | 追加可选参数，界面选择动态种类时需要从同一登记表寻找未占用组合；默认 false，既有静态调用及顺序不变 |
| `AnalysisTask.repair_round` | 只公开当前修正轮次供状态区显示。基础复核为 0，修正搜索 / 复核携带实际轮次；原 phase 格式、搜索、候选、指标和结果格式不变 |

没有修改分析算法或 4a 的候选选择；没有修改 pysim、内核、场景模型、格式、协议或观测。N5–N8 未处理。

## 验收项与证据

| AC | 实现及验证 | 状态 |
| --- | --- | --- |
| AC4.15 | 真实下拉框选择 character / camera，只有对应动态种类；同阵营摄像头和入侵者自身的原因出现在规则行；原静态组合耗尽 / 拒绝回归保留 | 已完成 |
| AC4.16 | 默认自动 / 中；时间整数范围、非法小数 / 布尔 / 文本 / null、空白恢复自动；显示自动 10 tick；两个地图的上限 37 / 23 和高 / 低强度独立恢复 | 已完成 |
| AC4.17 | 真实取消按钮、只读输入 / 工具、跨帧搜索与单调进度；Script / 2D 不中断；编辑、撤销、重做、真实外部文件重载、切图、仿真开始、关闭取消；进度观察者内取消也无迟到结果 | 已完成 |
| AC4.18 | 原生等待 / 动态事件 / CDP 像素；真实内核结果、一致性 / 修正 / 可读抓捕失败；只改 PD、权重、响应时间时缓存对象身份不变，状态说明复用 | 已完成 |
| AC4.19 | 分析前后有效模型、导出、历史状态、保存点、修改标记和整个临时项目目录逐文件字节相同；设置与缓存不进入存储 | 已完成 |
| AC4.20 | 1440×900 / 960×600 下动态表单和七列结果在宽度内；原 R7 / R8 数值精度、字体宽度与完整 tooltip 回归保留 | 已完成 |
| AC4.21 | 中英使用说明、README、架构 / 开发文档已同步；完整 `./tools/verify.sh --native` 见下文 | 已完成 |

## 验证记录

`SIM_FRONT_NODE="$HOME/.nvm/versions/node/v25.9.0/bin/node" ./tools/verify.sh --native`：退出 0，共 110 项 PASS（其中 native 41 项）；`analysis_ui` headless 227 项 / native 235 项零失败；原 `analysis` 3,834 项、`analysis_dynamic` 16,366 项零失败；pysim 697 passed / 164.54 秒。完整日志 `.godot/analyse-phase-4b/verify-native.log`。

- 局部 headless：`./tools/verify.sh analysis_ui`，227 项零失败。原静态界面回归保留，新增 `AnalysisDynamicUICases` 被同一套件调用；新增脚本 uid 已随资源导入生成。
- 新增动态界面的独立真实窗口探针：79 项零失败，包含等待 / 动态事件 / CDP 像素、取消及外部重载。日志 `.godot/analyse-phase-4b/native-probe.log`，探针与日志不入库。
- 原生运行前通过 `CGSessionCopyCurrentDictionary()` 检查：`on_console=1 locked=false`。完整验证前记录 `.godot/analyse-phase-4b/screen-before-full.txt`。测试仅激活 / 关闭自身窗口，不操作用户的 Godot 编辑器。
- 开发验证发现并修复了未编辑数值旧显示值被开始动作提交的问题：表单现在与最后呈现的文本比较，只提交实际编辑，并立即按当前会话规范化；已有跨地图待提交字段回归继续运行。新增取消用例明确要求上限保持 10000，防止任务因旧显示值 37 提前完成而使取消检查失效。
- 既有 `analysis_ui` 仅将固定的节点类型数量改为登记表数量，并在真实选行前滚动到可视区域，适配新增表单；原行为断言保留。`tests/verify_analysis.gd` 和 `tests/verify_analysis_dynamic.gd` 未修改。
- `git diff --check`、暂存检查及禁改差异均通过；两份核心测试和已交接计划 / 验收文件无差异。提交后再运行要求的 `git diff 83754cf..HEAD -- pysim editor/core/sim editor/core/scene docs/scene_format.md`。
- 本轮未重跑 4a 规模 / 质量基准，历史数据仍归属原提交；本轮验证聚焦界面、分帧协调和规定回归。

## 文档核对与交接

- `docs/instruction/usage.zh.md` / `usage.en.md`：同步动态规则、默认 / 手动上限与强度、分帧与取消、缓存、复核 / 失败、等待标记、自定义隔离及静态 / 动态边界。
- `README.md`：更新功能简述及使用说明锚点。
- `docs/architecture.md`：同步状态所有权、进度信号、会话取消 / 重载、N9 及两处最小核心接口。
- `docs/development.md`：同步动态界面验证范围、native 命令及解锁要求。
- `docs/agent/README.md`：索引指向本汇报。

所有测试使用 UIFixture 的临时项目及设置路径；不打开真实浏览器，新用例不启动网络服务，仿真开始用例仅使用本地 directInput / 行为树角色。未写真实 `user://settings.cfg` 或 `~/.config/sim-front/`，未关闭用户编辑器。无计划修改，无推送；提交后停止，交 Claude Code 验收阶段 4b。
