# character：阶段 2 执行汇报

- 任务 ID：character
- 日期：2026-10-15（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 2 实现与全量验证完成，待 Claude Code 验收
- 依据：用户授权执行 [014-character-plan.md](014-character-plan.md)（交接时提交 670e3b8b0c36092c1ba31c5655218d6846e61450）的阶段 2；承接 [阶段 1 验收单](016-character-phase-1-review.md)
- Git 基线：c692d0d7845306001f3c0f99daa2db6e20dbcb72（阶段 1 验收提交；包含已验收的 6aee3aec8056e70c9e4a02bfdce5f371b546945a）
- 实际提交范围：上述 Git 基线之后至本报告引入提交；代码、资源、测试、正式文档、交接索引和本报告同提交，实际 head 从本文件引入提交解析，不预填自身 SHA
- 问题 ID：无返工单；覆盖 AC2.1–AC2.5
- 下一接手者：Claude Code

## 完成与证据

| AC | 实际结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC2.1 | 新 core/cells/CharacterVision，纯读取有效模型；候选为格心欧氏距离 / 扇形角度与 Chebyshev 贴身圈的并集，含边界、原点与网格裁剪；角度使用 1e-9 度容差；结果只读 | character_vision：四种朝向、89/90/91、179/180/181、269/270/271、359/360°、范围边界、贴身感知超过扇形 / 覆盖身后、0 关闭邻格感知、网格边缘 | 已完成 |
| AC2.2 | 仅 kind 非空、IndependentOccupy=true、Layer 与角色有交集的 terrain 遮挡；墙本身可见，墙后不可见；整数穿格比较处理格点双旁格，两个对角遮挡格闭缝，单角擦过可见；不依赖编辑器显隐或其他实体 | character_vision：墙后、门打开、不同 Layer / 第 32 位、未加载地形、其他实体、水平 / 对角 / 非 45° 格点、源 / 目标端点；3000 组确定性射线与独立线段矩形裁剪算法、反向射线一致 | 已完成 |
| AC2.3 | 选中且可见的角色显示自身颜色的 Alpha=0.16 填充与 Alpha=0.65 轮廓，标记绘制于其上；视野 Alpha 与角色 opacity 独立；隐藏 / 取消选择后移除；不登记为 CellTarget，不可编辑且不参与点选 | character_vision_ui 原生像素检查：可见格、墙后黑色、墙格透色、轮廓、opacity / color 改动、继承隐藏、取消选择、Script 返回；真实点击高亮格选中 Grid，节点与历史不变 | 已完成 |
| AC2.4 | MapScene 按网格、角色相关字段、Layer 和实际遮挡格集合缓存只读可见格及 CellGeometry；仅输入改变时重算。颜色 / opacity / 阵营 / 控制参数、无关结构变化、缩放不重算；移动、参数、地形、网格与 undo / redo 更新；切文档清理视图缓存 | character_vision_ui：返回字典身份验证缓存复用；角色六类字段、地形四类字段及 undo / redo；真实加载 / 卸载、笔划 / 擦除、角色移动；网格缩小、Script、地图切换 / 关闭、保存重开；性能见下表 | 已完成 |
| AC2.5 | scene_format 写明外部可复现的候选、遮挡和格点规则；architecture / development 写明模块与缓存，README / roadmap 同步。新增 core 和 UI 套件登记 verify.sh，UI 有 native 变体，uid 已导入 | 全套 ./tools/verify.sh --native：35 个 headless + 23 个 native 套件，共 8476 项检查、0 失败；链接 / 表格 / JSON 示例与 git diff --check | 已完成 |

## 实现说明

- CharacterVision.cells(document, id) 组合遮挡收集与 compute；line_visible 比较下一条 x / y 格边的相交时刻，使用 `(2×已跨格数+1)×另一轴距离` 的整数交叉乘积。相等时同时跨轴并检查两个旁格；逐格检查穿过内部的遮挡格，排除起终点。距离使用整数平方，角度用双精度标量；不依赖 Vector2 的浮点射线穿越。
- MapScene.vision_cells 每次请求先从有效模型构造遮挡格快照，比较实际输入；值相同则复用可见格和轮廓。即使地形换名、显隐、颜色变化或新增无关对象，也不会重新计算视野。相机平移 / 缩放只变换逻辑格几何；颜色直接读取当前角色，opacity 不进入视野绘图 Alpha。
- 视野保存在 MapScene 派生缓存，不进入 SceneNode、草稿、历史、项目、导出或 session.view。绘制复用现有 CellGeometry 填充与轮廓；选择 / 移动工具、画布常驻与 Script 切换沿用现有流程。
- 阶段 1 的人形与朝向图标继续保留；已有角色原生像素断言按新增视野底色计算叠加结果，仍检查图标透明度与方向。核心模型、属性、schema 与版本没有变化，继续使用 sim-node 5、sim-project 5、sim-scene 4。本阶段未重复阶段 1 的一次性项目清理。

## 性能实测

环境：Godot 4.7.2 / macOS / Apple M5；来自最终全量验证中的 headless 套件。网格 100×100，角色位于 (50,50)，范围 30、角度 360°；每种场景连续测量 7 次 CharacterVision.cells 完整调用，含遮挡收集及可见格计算，不含画布几何构建或绘制。

| 场景 | 可见格数 | 单次最小 | 单次中位 | 单次最大 |
| --- | ---: | ---: | ---: | ---: |
| 无遮挡 | 2821 | 8.895 ms | 9.068 ms | 11.719 ms |
| 52 格墙（x=55，y=20–80，每 7 格留口） | 1761 | 7.794 ms | 7.869 ms | 8.578 ms |

原始微秒记录保留在 `.godot/character-phase-2/character-vision-benchmark.log`；测量时 runner 可同时运行其他 headless 套件，不设置依赖机器速度的测试阈值。缓存命中跳过可见格和轮廓重算，复用性质由字典身份检查验证。

## 验证与处理

- `./tools/verify.sh --native`：资源导入通过；35 个 headless 套件 7006 项、23 个 native 套件 1470 项，合计 8476 项、0 失败。最终日志 `.godot/character-phase-2/full-native-final.log` 与 `.godot/verification/`；没有 SCRIPT ERROR / ERROR。
- 新核心套件 character_vision：39 项检查，其中一项汇总 3000 组独立算法 / 对称性对照；character_vision_ui：headless 57 项、native 65 项。新原生日志另存 `.godot/character-phase-2/native-character-vision-ui.log`。
- 开发首轮 UI 回归中，移动后的测试探测格仍被原墙遮挡，已将期望改为移动后真正可见的相邻行；生产算法未为该测试调整。修正后定向 core / UI / native 检查及全量验证通过。开发日志在 `.godot/character-phase-2/`。
- 原 character 原生 82 项、camera_placement 原生 52 项以及既有地形 / Script / 多地图回归继续通过。未修改窗口控制或显示设置，未运行 --display。
- `git diff --check`、修改正式文档的 87 个本地链接与表格列数检查通过；scene_format 的三个 JSON 示例仍分别为节点 5、项目 5、导出 4。

无范围扩展；本阶段实现视野计算与静态编辑高亮，不实现角色动作或调度器。计划、阶段 1 汇报与验收记录保持冻结。

## 交接

请 Claude Code 以本报告引入提交为 head、c692d0d7845306001f3c0f99daa2db6e20dbcb72 为 base，复核 AC2.1–AC2.5。重点检查格点闭缝 / 擦角与端点对称、只有同层占位地形遮挡、角度边界、缓存实际依赖、绘图透明度与不可编辑性，以及移动 / 地形 / undo / Script / 多地图更新。两个阶段的实现已完成；当前仅记录阶段 2 实现与验证完成，待独立验收。
