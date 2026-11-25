# analyse：阶段 3 第二轮返工，修复 R8

- 任务 ID：analyse
- 日期：2026-11-25（Asia/Singapore）
- 内容作者：Codex
- 当前角色：返工执行者
- 状态：R8 修复完成，R8.1、R8.2 和 RC 验证通过，待 Claude Code 复审
- 依据：[阶段 3 第二轮返工计划](002-analyse-phase-3-rework-plan-2.md)（交接提交 `6cb2c06d946ba05d2fab8989ff372fb15e41ccaa`）；[上一轮返工汇报](001-analyse-phase-3-rework.md)（`210ccea`）；[原计划](../2026-11-23/004-analyse-plan.md)（`6cbcec1`）。用户只授权修复 R8，N5–N7 不做，阶段 4 未授权。
- Git 基线：`6cb2c06d946ba05d2fab8989ff372fb15e41ccaa`。
- 审查目标：代码、测试、正式文档、返工汇报和索引同本报告提交，由复审者从本报告的引入提交解析实际 head。
- 下一接手者：Claude Code（R8 复审）。

## 按问题修复与验收

| 问题 / 标准 | 改动与结果 | 证据 | 状态 |
| --- | --- | --- | --- |
| R8 / R8.1 | AnalysisPanel 的耗时与步数在 1000–99999 内改为四舍五入后的整数；较小值继续使用原紧凑格式，0–99999 内绝对误差不超过 0.5。tooltip 和事件明细保留原数值，PD / PI 格式不变 | 表格文本直接检查 1049 / 1012、1451 / 1234、12345 / 9876，并用 0、0.2、0.5、999.96、1000、9999.5、98765.49、99998.5、99999 等边界与代表值核对误差；实际主题字体宽度加左右间隔不超过单元格宽度 | 已完成 |
| R8 / R8.2 | 耗时和步数列各 42 px；表格左右文字间隔各 4 px，路径列 40 px，标签继续换行，其余列宽保留。七列合计 272 px，默认内容宽 288 px | 保留 R7.1 全部断言；两种尺寸增加含五标签合并行、多行结果的文本宽度和七列可视边界检查，人工预览核对完整数值 | 已完成 |
| RC | 完整 native 验证通过，指定禁止范围差异为空 | 下表实际运行记录 | 已完成 |

## 测试与真实窗口

- 在既有 `analysis_ui` 的 `analysis_rework_cases.gd` 增加表格回归，不新增套件。复用已求解路径作为展示夹具，仅在测试的临时 AnalysisState 内替换数值，不改场景、内核、搜索算法或真实指标。
- 共 15 组耗时 / 步数样本，覆盖小数、四舍五入进位、四位 / 五位数和上限；在 1440×900、960×600 下检查单元格文本、绝对误差、完整 tooltip、实际字体占宽和七列可视范围。R1–R7 的原回归继续执行。
- 人工预览与自动测试分开：临时项目中显示返工单三组数值和 99999 上限；图片只写 `.godot/analyse/phase3-rework-r8/manual-1440*.png`、`manual-960*.png`，不由自动测试输出。

## 验证记录

| 命令 / 检查 | 结果 |
| --- | --- |
| `SIM_FRONT_NODE="$HOME/.nvm/versions/node/v25.9.0/bin/node" ./tools/verify.sh --native analysis_ui` | 退出 0；analysis_ui headless 150 项 / native 156 项，零失败；R7.1 原断言继续通过 |
| 同 Node 环境 `./tools/verify.sh --native` | 退出 0；109 项 PASS（其中 native 41 项），零失败；pysim 697 passed / 169.97 秒；analysis_ui headless 150 项 / native 156 项 |
| `git diff --check`（含新文件暂存检查） | 通过 |
| `git diff 83754cf..HEAD -- pysim editor/core/sim editor/core/scene docs/scene_format.md` | 空；修复内容相对于同一基线也为空，提交后再次核对 |

日志和人工预览位于 `.godot/analyse/phase3-rework-r8/`，最终局部日志 `local.log`，完整日志 `verify-native.log`，人工预览 `preview.log`；分套件日志在 `.godot/verification/`。验证不打开浏览器、不写真实设置、不操作用户已有的 Godot 编辑器。

## 文档与范围

- 中英文使用说明同步耗时 / 步数的显示精度和大数值取整；开发文档补充文本精度与字体宽度回归。索引更新到本报告。
- 仅修改表格呈现及相应测试 / 文档。N5–N7 不做，不改已验收的交互行为，不改原计划、返工单或前序交接记录，不做阶段 4。

## 交接

请 Claude Code 复审本报告引入提交的 R8.1、R8.2 和 RC；本报告与修复同提交，不预填自身 SHA。提交后停止，不推送，等待复审。
