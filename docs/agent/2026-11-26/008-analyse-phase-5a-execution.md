# analyse：阶段 5a 分析设置持久化执行汇报

- 任务 ID：analyse
- 日期：2026-11-26（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 5a 已完成并验证，待 Claude Code 验收；5b 未执行
- 依据：用户只授权阶段 5a；[阶段 5 计划](007-analyse-phase-5-plan.md)（0a0dabc，用户确认 D12 缺失即默认、D13–D17 按建议）；前序为[阶段 4b 验收单](006-analyse-phase-4b-review.md)（7958aad）
- Git 基线：sim-front `0a0dabc45fd9e7532b05f8c0d6fb3617dc55df2b`
- 审查目标：本报告与代码、测试、正式文档和索引同提交；实际 head 由本报告的引入提交确定，不预填自身 SHA
- 下一接手者：Claude Code

## 完成与证据

| AC | 改动与结果 | 验证 | 状态 |
| --- | --- | --- | --- |
| AC5.1 | 每张地图的全部输入保存到清单 analysis；关闭重开、明确重新读取和干净外部重载都从磁盘创建新 AnalysisState；删除 4b 同项目内存复用逻辑；结果与缓存不恢复 | analysis_settings 全字段往返及空缓存；analysis_settings_ui 两图真实保存 / 关闭重开 / 重新读取；analysis_ui 动态任务重载取消 | 已完成 |
| AC5.2 | DocumentSession.saved_analysis 与当前规范输入比较，设置差异参与地图与项目 dirty；输入更新通知真实 Save 按钮；回到已存值清除对应修改标记；关闭 / 退出沿用保存提示，设置不进历史 | UI 对入侵者、起终点、两项参考、两项权重、响应、时限、强度、路线点和 PD 规则逐项检查；比较历史、节点文件及导出；真实 close / quit 的提示与取消 | 已完成 |
| AC5.3 | 缺失 analysis 时每图默认且干净，不警告、不写盘；明确保存时每图写出全部默认字段；规范内容未变时保留清单原字节和 revision；sim-project 保持 v9 | storage / UI 测试移除各图 analysis 后重开，对比目录 / 清单，连续保存并逐字节比较 | 已完成 |
| AC5.4 | 清单层只检查固定字段、类型和范围；结构非法只回退该图，通过独立 analysis:<uid> 诊断通道在 Validation 报告清单文件、地图 uid、字段与行号 | 边界测试含未知 / 缺失字段、非对象、错误类型、坐标整数溢出、数值范围、规则结构、禁止的结果 / 缓存 / 断点字段；精确核对第二图未知字段行号；UI 核对实际 Validation | 已完成 |
| AC5.5 | 读取不验证引用 / 地图几何 / 输入间语义，保留已删除目标及越界格；分析时由原 AnalysisRequest / AnalysisRules 报错，失效规则仍可见 | headless 保留未知标识、错误引用、越界格及参考组合；UI 恢复失效 area 目标和越界终点，规则显示「已失效」，开始分析显示原语义诊断 | 已完成 |
| AC5.6 | 沿用 ProjectStorage 临时清单、原子重命名与前后指纹检查；失败不更新 saved_analysis；指纹覆盖 analysis，未保存设置阻止自动重载 | 实际临时目录写权限失败及重试；分析设置单独发生外部变化时分别核对干净重载、未保存冲突及拒绝覆盖，磁盘 / 内存双方保留 | 已完成 |
| AC5.7 | 设置不进入 SceneDocument、节点文件或 SceneExport；未改 pysim、仿真或场景模型 | storage / UI 节点与导出逐字节比较；禁改目录与两个核心测试套件的 diff 检查 | 已完成 |
| AC5.8 | 已同步私有项目格式、架构、开发文档、README 与中英文使用说明；登记新 headless / native 套件 | 完整 `./tools/verify.sh --native`，退出 0，113 项 PASS | 已完成 |

## 实现口径

- 新增 `editor/core/analysis/settings.gd` 统一清单输入格式。字段按 `intruder, start, goal, waypoints, use_pd, use_ticks, pd_weight, tick_weight, response_time, time_limit, strength, rules` 固定顺序写出，规则按 `node_type, target, type, pd` 排列。运行时仍用 Vector2i；磁盘坐标为有符号 32 位整数对，起终点可为 null，自动时限保存为 null。
- 缺失整个 analysis 才补默认；对象存在时缺失 / 未知字段拒绝该图设置。结构非法用 `ANALYSIS_SETTINGS` warning 提示回退，不混入节点缺省 warning，不改变模型保存点、不阻止正常保存 / 仿真 / 导出。下次明确保存会写出默认设置。JSON 语法错误仍由 StrictJson 拒绝整个清单，不引入宽松解析。
- 语义校验仍在分析入口：字符串形式的节点、目标、规则标识只验类型，坐标只验表示范围；不在读取时校验目标存在、地图边界、阻挡或两项参考的组合。
- 所有项目写入仍在 ProjectStorage。分析设置单独改变时复用全部节点文件；规范清单无变化时保存为空操作，但仍复核指纹，因此包括 revision 在内的第二次保存字节稳定。
- 结果、自动计算的时限、预演缓存、运行进度与选择行不参与设置快照或 dirty。既有 analysis_ui 仅调整与新持久化行为冲突的断言，保留模型 / 历史 / 导出隔离及取消回归；两个核心套件的原断言未改。

## 验证与偏差

| 命令 / 核对 | 实际结果 |
| --- | --- |
| `SIM_FRONT_NODE="$HOME/.nvm/versions/node/v25.9.0/bin/node" ./tools/verify.sh --native` | 退出 0，113 项 PASS（其中 native 42 项），0 failed suites |
| 新持久化套件 | analysis_settings 109 项；analysis_settings_ui headless / native 各 50 项，全部零失败 |
| 受影响及核心回归 | project_storage 505 项、editor_state 663 项；analysis_ui headless 227 / native 235 项；analysis 3,834 项、analysis_dynamic 16,366 项，全部零失败 |
| pysim 默认测试及真实三链路对拍 | 697 passed in 165.48s，包含在上述完整验证中 |
| `git diff --check` | 通过 |
| `git diff 83754cf -- pysim editor/core/sim editor/core/scene` | 交付工作树差异为空（包含未提交改动的检查）；提交后再核对 `83754cf..HEAD` |
| `git diff 0a0dabc -- tests/verify_analysis.gd tests/verify_analysis_dynamic.gd` | 空，两个核心套件已有断言未改 |
| 计划文件差异 | 空 |
| 屏幕锁定状态 | 完整验证前与原生阶段均确认 `on_console=1 locked=false` |

环境为 macOS、Godot 4.7.2；Node.js 通过 SIM_FRONT_NODE 显式指定。完整日志：`.godot/analyse-phase-5a/verify-native.log`，各套件日志：`.godot/verification/`。局部读写与 UI 日志也在 `.godot/analyse-phase-5a/`，均不入库。

新增 UI 套件初跑因 GDScript 不支持 `0o` 八进制字面量发生解析错误，已改为等值整数权限参数；修正后局部 suite 通过。没有放宽断言。

文档核对：

- `docs/scene_format.md`：每图可选 analysis、完整固定字段顺序 / 默认 / 范围、读取恢复与语义延后、v9、第二次保存字节稳定。
- `docs/architecture.md`：AnalysisSettings / SceneSnapshot / saved_analysis、独立诊断通道、磁盘重载、指纹与原子提交。
- `docs/development.md`：存取边界、修改标记与重载纪律、新套件和局部 / 完整验证命令。
- `README.md`、`docs/instruction/usage.zh.md`、`docs/instruction/usage.en.md`：输入随项目保存、未保存提示、重新读取 / 外部冲突、默认与回退，结果缓存仍为内存状态。

未修改计划；未实现 5b 的只读 Analyse、时间链、断点或回放。没有打开真实浏览器、写真实用户设置或关闭用户 Godot 编辑器；测试使用可清理的临时项目与设置，不新增监听端口。

## 交接

请 Claude Code 以本报告引入提交审查 `0a0dabc..head`，逐项验收 AC5.1–AC5.8。重点复核旧 v9 缺失 analysis 的打开 / 保存、结构错误的逐图回退、设置 dirty / 外部冲突，以及显式重新读取恢复磁盘值。代码与本报告同提交，不推送；提交后停止，等待验收，不开始 5b。
