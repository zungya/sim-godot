# analyse：阶段 1 验收

- 任务 ID：analyse
- 日期：2026-11-23（Asia/Singapore）
- 内容作者：Claude Code（审查会话，也是本任务的 PM 对话；不是执行者）
- 当前角色：审查者
- 状态：通过（阶段 1）。AC1.1–AC1.6 通过；阶段 2 等待用户下达执行指令
- 依据：
  - [计划](004-analyse-plan.md)（交接提交 6cbcec1，用户确认）；
  - [阶段 1 执行汇报](005-analyse-phase-1-execution.md)（Codex）。
- Git 基线：sim-front 6cbcec1747ce009e096f402bbcb4040230e83297
- 审查目标：sim-front f3c81886848611d9cfbfbcd6bf2f88640261e79e（实现、测试、文档、汇报与索引同提交）
- 下一接手者：用户（决定何时向 Codex 下达阶段 2 执行指令）

## 审查范围

逐行阅读 6cbcec1..f3c8188 的全部 11 个文件：

- **入口：** `menubar_panel.gd` 与 `.tscn`。
- **模式：** `viewport_workspace.gd`，以及 `workspace.gd` 的动作登记和信号连接。
- **测试：** `verify_analyse_mode_ui.gd` 及其在 `tools/verify.sh` 的登记。
- **文档：** `architecture.md`、`development.md`、执行汇报和索引。

独立核对：

1. **全套验证：** 在 f3c8188 上重跑 `./tools/verify.sh --native`。
2. **生命周期探针：** 用临时项目走执行者套件没有覆盖的路径，共 25 项。
3. **真实窗口：** 截取 Analyse 模式的实际画面。
4. **范围：** 核对模型、导出、内核和 pysim 没有改动。

## 结论

**通过。** 顶部已改为 2D / Script / Analyse，Analyse 复用常驻画布，可用条件和回退路径符合计划。实现只改了中心模式和动作登记，没有触及模型、导出、内核和 pysim。

| AC | 结论 | 证据 |
| --- | --- | --- |
| AC1.1 | 通过 | 按钮节点恰为三个。真实点击和重复点击后只有当前模式高亮，实际画面中 Analyse 高亮 |
| AC1.2 | 通过 | 三种模式切换保留同一 MapView、MapScene、纹理、相机、缩放、选择和 BottomDock 状态 |
| AC1.3 | 通过 | G / C / Home、工具栏、放置、笔刷和撤销在 Analyse 可用，同一笔刷轨迹在 Analyse 和 2D 得到相同格子。Script 专属动作在 Analyse 不可触发，离开 Script 时释放文本焦点 |
| AC1.4 | 通过 | 无地图、损坏地图、运行和暂停时按钮禁用。删除最后一张地图、关闭项目、开始运行、切到损坏地图、删除后落到损坏地图，都回到 2D |
| AC1.5 | 通过 | 切换前后文档身份、节点快照、历史、保存点、修改标记和导出文本一致 |
| AC1.6 | 通过 | `./tools/verify.sh --native` 退出 0，106 项 PASS（含 native 40 项），0 失败，pysim 697 passed |

## 探针结果

探针 `.godot/review-analyse-phase-1/probe.gd` 的 25 项全部通过：

- **切换地图：** 合法地图之间保持 Analyse 并恢复各自相机；切到损坏地图回 2D，再切回合法地图时 Analyse 恢复可用，不强制改变模式。
- **修复损坏地图：** 在 Script 修复后 Analyse 恢复可用，当前仍留在 Script。
- **画布操作：** 放置、撤销和笔刷在 Analyse 中与 2D 结果一致。
- **草稿与运行：** 非法草稿带入 Analyse 后不丢失；运行被拒绝时留在 Analyse；回到 Script 仍可放弃草稿。
- **其他入口：** 节点定位从 Analyse 打开 Script，专注模式保持 Analyse，最小窗口下按钮仍在屏幕内。
- **删除地图：** 后继地图合法时保持 Analyse，后继地图损坏时回 2D。

## 问题与处置

没有返工项。以下是非阻塞后续，不影响阶段 1 通过：

| 编号 | 内容 | 处置 |
| --- | --- | --- |
| N1 | `AGENTS.md:72` 和 `README.md:179` 仍写「2D / Script」两种中心模式。计划要求本阶段同步的 `architecture.md`、`development.md` 已更新 | 阶段 3 更新文档时一并处理 |
| N2 | 计划没有规定「开始分析」遇到未应用的 Script 草稿时怎么办 | 阶段 3 下达前确认。建议拒绝分析并提示先应用或放弃，这样分析不会修改模型 |

## 验证记录

| 核对 | 结果 |
| --- | --- |
| `./tools/verify.sh --native`（head f3c8188） | 退出 0，106 项 PASS，其中 native 40 项，0 失败 |
| pysim | 697 passed |
| `analyse_mode_ui` | headless、native 各 58 项通过 |
| `git diff --check 6cbcec1..f3c8188` | 通过 |
| `git diff 83754cf..f3c8188 -- pysim editor/core/sim editor/core/scene docs/scene_format.md` | 空 |
| 生命周期探针 | 25 项通过 |
| 真实窗口截图 | 顶部三个按钮，Analyse 高亮，画布与 2D 相同 |

- **未运行：** `./tools/verify.sh --display`。本阶段没有改窗口控制和显示设置。
- **测试环境：** 没有打开浏览器，真实设置文件未改动，没有操作用户打开的 Godot 编辑器。
- **日志：** `.godot/review-analyse-phase-1/`（不入库）。

## 交接

阶段 1 通过（f3c8188）。阶段 2（类别表与分析核心）等待用户向 Codex 下达执行指令。阶段 4 仍未授权。
