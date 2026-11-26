# analyse：阶段 5a 验收

- 任务 ID：analyse
- 日期：2026-11-26（Asia/Singapore）
- 内容作者：Claude Code（审查会话，也是本任务的 PM 对话；不是执行者）
- 当前角色：审查者
- 状态：通过。阶段 5a 的 AC5.1–AC5.8 全部通过，N5 关闭
- 依据：
  - [阶段 5 计划](007-analyse-phase-5-plan.md)（0a0dabc，用户确认：D12 缺失即默认，D13–D17 按建议）；
  - [阶段 5a 执行汇报](008-analyse-phase-5a-execution.md)（Codex）。
- Git 基线：sim-front 0a0dabc45fd9e7532b05f8c0d6fb3617dc55df2b
- 审查目标：sim-front 23e1987b92d6c6ccb36ee096333d287830bbf6df（代码、测试、文档、汇报与索引同提交）
- 下一接手者：用户（向 Codex 下达阶段 5b 的执行指令）

## 审查范围

阅读 0a0dabc..23e1987 的全部 25 个文件：
- `AnalysisSettings` 的编码与结构校验；
- ProjectStorage 的读取、保存和指纹，SceneSnapshot；
- DocumentSession 的修改标记，EditorContext 删除 4b 的重载保留；
- ProjectController 的打开、保存与外部修改检测；
- AnalysisState、AnalysisController 和关闭提示；
- 新套件 `analysis_settings` / `analysis_settings_ui`，以及 `analysis_ui` 中按新口径调整的断言；
- 格式、架构、开发文档和使用说明。

独立核对：
1. **持久化探针：** 用自己的场景和顺序在真实应用中做。场景有两张地图，有墙、守卫和摄像头。依次核对：
   - 删掉清单中的 `analysis`，模拟旧项目；
   - 打开、保存、改设置、重新读取、再保存后重开；
   - 结构错误，语义问题；
   - 干净时和有未保存修改时的外部修改，以及关闭提示。
2. **全套验证：** 在 23e1987 上运行 `./tools/verify.sh --native`。

## 结论

**通过。** 持久化探针 29 项全部通过，没有脚本错误。

| AC | 结论 | 独立核对 |
| --- | --- | --- |
| AC5.1 | 通过 | 第一张地图的输入，包括入侵者、起终点、路线点、只勾 tick、权重 2.5 / 0.3、响应 3、上限 55、强度和三条规则（含两条动态规则），保存后重开逐项恢复；第二张地图保持默认。之前跑出的分析结果不会恢复 |
| AC5.2 | 通过 | 改设置后地图和项目都标记为已修改，撤销历史和导出文本不变；保存后清除；关闭项目时弹出的提示提到「分析设置」；「重新读取」丢弃未保存的设置 |
| AC5.3 | 通过 | 删掉 `analysis` 的旧清单打开时一个字节都不写，项目是干净的，两张地图都是默认设置，没有警告。保存后每张地图都写出 `analysis`，版本仍为 9，节点文件全部复用，第二次保存整个目录逐字节相同 |
| AC5.4 | 通过 | 第一张地图规则 PD 设为 2.5，第二张地图加未知字段 `foo`：两张都退回默认值，场景照常加载，项目不标记修改。两条警告分别指到 `scenes[0].analysis.rules[0].pd`（第 46 行）和 `scenes[1].analysis.foo`（第 79 行） |
| AC5.5 | 通过 | 终点 (99,99) 和目标 `node:ghost` 读取时不报警告，设置原样保留；开始分析时报「规则目标不存在或节点类型不符」 |
| AC5.6 | 通过 | 干净时，磁盘上的强度改动会被自动重载。有未保存的响应时间时，磁盘再改强度：内存保留响应 7、强度不变，不重载，并报告 EXTERNAL_CHANGE。保存失败的路径由执行者用写权限失败的测试覆盖 |
| AC5.7 | 通过 | 分析设置的改动不改变导出文本；禁改范围差异为空 |
| AC5.8 | 通过 | 见验证记录；文档已核对 |

### 行为变化说明

- **内容不变的保存不写盘：** 为了做到「第二次保存字节稳定」，执行者把规范内容没有变化的保存改为不写盘，revision 也不变。这对所有保存生效，不只是分析设置。
  - 我核对了保存流程：节点没变就不写节点文件；清单逐字节相同才跳过，跳过前仍检查指纹，不会留下暂存文件。
  - 只改分析设置时，节点文件全部复用，只换清单。
  - 格式文档「节点与原子保存」一节已写明。
  - 这是安全的改进，不需要处理。
- **N5 关闭：** 4b 那段「同项目重载时保留内存设置」的逻辑已删除，重新读取和外部重载都从磁盘恢复设置。

### 非阻塞后续

| 编号 | 内容 |
| --- | --- |
| N7、N8 | 维持原处置：结果过期时表格显示旧数值；高档比中档提升有限 |

## 验证记录

| 核对 | 结果 |
| --- | --- |
| `./tools/verify.sh --native`（head 23e1987） | 退出 0：113 项 PASS（其中 native 42 项）。各套件零失败：<br>`project_storage` 505 项；<br>`analysis_settings` 109 项；<br>`analysis_settings_ui` headless / native 各 50 项；<br>`analysis_ui` headless 227 项、native 235 项；<br>`analysis` 3,834 项；<br>`analysis_dynamic` 16,366 项。<br>pysim 697 passed。运行前后屏幕均未锁定 |
| 持久化探针 | 29/29 通过，无脚本错误 |
| `git diff --check 0a0dabc..23e1987` | 通过 |
| `git diff 83754cf..23e1987 -- pysim editor/core/sim editor/core/scene` | 空 |
| `git diff 0a0dabc..23e1987 -- tests/verify_analysis.gd tests/verify_analysis_dynamic.gd` | 空 |

- **测试环境：** 没有打开浏览器，真实设置文件未改动，没有操作用户的 Godot 编辑器。
- **探针与日志：** `.godot/review-analyse-phase-5a/` 中的 `probe.gd`、`probe.log`、`verify-native.log`，不入库。

## 交接

阶段 5a 验收结束，代码未推送。阶段 5b（只读 Analyse、时间链与断点）已在计划中获用户确认，由用户向 Codex 下达执行指令。
