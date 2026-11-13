# rl-monitor：阶段 1 分包整理执行汇报

- 任务 ID：rl-monitor
- 日期：2026-11-13（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：阶段 1 已完成，待 Claude Code 验收；阶段 2 未开始
- 依据：[已确认计划](009-rl-monitor-plan.md)，交接提交 `cfdad313c327399e7578366186a33a068b696027`；用户本次只授权阶段 1、D1–D6、AC1–AC6。
- sim-front 基线：`cfdad313c327399e7578366186a33a068b696027`；正式说明、索引与本报告同提交，不预填自身 SHA。
- sim-rl 基线：`45a2f4a1eb679946d4e408bb7e9f97dbcc89a360`（既有 main 分支）。
- sim-rl 交付：`fdb412a1a681c0add6f9c7c56746ddae2547e885`，本阶段唯一代码提交，范围 `45a2f4a..fdb412a`；路径 `/Users/zungya/Project/godotProject/sim-rl`。
- 下一接手者：Claude Code。

## 完成与验收对应

| AC / 决策 | 结果与证据 | 状态 |
| --- | --- | --- |
| AC1 / D1 | 根为无 project / build-system 的 uv 工作区，统一成员、来源、开发依赖、锁与 pytest 配置；成员为 packages/sim-rl 和 scenarios/key_door，各有 pyproject、README、测试。根 uv sync --locked 与 pytest 通过。原61项用例按归属全部保留，新增11项，共72项 | 已完成 |
| AC2 / D2 | 自动检查 workspace 依赖方向、源码导入与字面量动态导入，场景之间互不导入；四个故意违规导入的反例都被检查器拒绝。工具 src 不含钥匙 id、地图 uid、生成脚本名、23 / 50 / .9 完成阈值。新解释器导入基础工具不加载场景模块 | 已完成 |
| AC3 / D3 | 仅测试目录有2×2 counter场景、动作事件任务与单层线性网络；在临时 dist-info 中登记真实 sim_rl.scenarios entry point，经过统一 CLI 短训练、v2保存及两回合评估，返回均为1.25、一步成功；没有发布或生产登记此场景 | 已完成 |
| AC4 / D4、D5 | scenarios 列出 key_door；train / evaluate / play 都要求场景名。v2检查点保存 scenario_id，加载时检查 id、场景摘要和尺寸；版本1明确提示重新训练。不同场景、错误摘要 / 尺寸和缺少场景命令均有拒绝测试 | 已完成 |
| AC5 / D6 | 三种训练与原始结果除计时外逐项相同，各12个张量的键、dtype、shape和值完全相同；9组交叉评估27回合均21步成功，三份检查点的两条面板评估JSON逐字节相同；原编辑器结束 / R5回归保留并通过 | 已完成 |
| AC6 / D1–D6 | 根 / 工具 / 场景 README 和 AGENTS 已同步，任务、奖励、网络、参数、演示与历史吞吐迁到场景说明；sim-front README、docs/README、roadmap 更新；两仓 diff检查通过 | 已完成 |

## 分包与行为边界

- **基础工具**仍 import sim_rl：客户端、两种环境、向量化、编码衔接、Stack、转移记账、评估、检查点、PPO、统一 CLI 与登记。环境显式注入 task_factory，PPO从 Scenario取得网络、成功窗口与完成判定；Config类型留在工具，默认值由场景构造。
- **钥匙开门**为 sim_rl_key_door，通过 pyproject 的 sim_rl.scenarios 组登记 key_door。任务、CNN、默认参数、完成判定、每回合 EpisodeState.picked、时间惩罚与塑形的原运算顺序全部归此包。转移仍先按actor累加事件，到请求 / 终止 / 截断才结算。
- **场景文件与生成方式**：包内 data/key_door.simscene.json 是现有真实导出的逐字节副本，测试与 sim-front 的规范示例比较。Godot生成函数、脚本引用和地图uid集中到场景的 project.py；继续调用 sim-front 已有且受测的事务生成器，没有搬走或改写前端的 gd / uid 资源。基础 Stack 只接收生成回调或真实项目。
- **位置定位**：SIM_FRONT 从已安装的 editable pysim 模块位置推导，不再依赖 sim_rl 自身包目录的层级。
- **格式变化仅限批准项**：统一命令加场景名；检查点 sim-rl-policy 版本2新增 scenario_id=key_door。版本1不迁移，明确拒绝。其余检查点元数据保持一致；metrics.json、curve.csv和评估输出格式保持原样。
- **未做阶段2**：没有 packages/rl-monitor、rl-status / rl-control、状态文件、暂停、HTTP服务或网页。没有改 pysim、协议、导出、仿真、网络、奖励数值、算法或超参数。

迁移核对 `migration-check.json`：原61个参数化用例名称全部保留；client.py、encoding.py、environment.py、evaluate.py 的源文件逐字节相同，Policy类AST完全相同。原测试只适配导入 / 命令、任务注入、检查点参数与任务状态的归属（ledger.task_state.picked），没有删除断言或降低期望值；客户端测试继续使用同一原始场景输入。

## 三种训练复现

训练前 top 记录84.24% idle；没有同时运行 verify.sh、其他训练或测量，子进程保留 HOME 等环境。每种路径各训练一次，CPU4线程、seed=0、同一网络与原超参数。新训练目录在运行前断言不存在，原 runs/batch、runs/panel-4、runs/panel-1-long 均保留。

| 路径 | 决策数 | 更新数 | metrics用时 | 含启动墙钟 | 决策/秒 |
| --- | ---: | ---: | ---: | ---: | ---: |
| batch | 51,200 | 25 | 45.81 s | 46.64 s | 1,117.70 |
| panel-4 | 61,440 | 30 | 59.98 s | 62.80 s | 1,024.29 |
| panel-1-long | 51,200 | 25 | 59.92 s | 61.29 s | 854.46 |

命令从 sim-rl 根运行，固定后缀为 `--seed 0 --threads 4 --output <新目录>`：

```sh
uv run --locked sim-rl train key_door --backend batch --envs 16 --rollout 128 --seed 0 --threads 4 --output runs/rl-monitor-phase-1/train-batch
uv run --locked sim-rl train key_door --backend panel --stacks 4 --rollout 512 --seed 0 --threads 4 --output runs/rl-monitor-phase-1/train-panel-4
uv run --locked sim-rl train key_door --backend panel --stacks 1 --rollout 2048 --seed 0 --threads 4 --output runs/rl-monitor-phase-1/train-panel-1-long
```

三份原 / 新 metrics 递归比较时仅排除 seconds、decisions_per_second；CSV仅排除同名两列，其余值包括loss逐项相等。检查点各12个state张量逐项检查键顺序、dtype、shape与torch.equal，共36项完全相同；format、shape、scene、config也一致，仅有批准的version与scenario_id变化。没有为了复现调整任何参数。

曲线与检查点：`runs/rl-monitor-phase-1/train-*/curve.csv`、metrics.json、policy.pt。完整命令、时间与对照结果见同目录 trainings.json、comparison.json、training-progress.log、comparison-evaluation.log；原始stdout / stderr分别留档。以上均不入库。

## 交叉评估

三个新检查点各跑 BatchEnv、面板+pysim、面板+Godot 三条路径，每组3回合，共9组27回合，全部success=true、decisions=21、time=1260。每个检查点的pysim / Godot evaluation.json字节相同，BatchEnv的episodes也逐项相同。

```sh
uv run --locked sim-rl evaluate key_door <新检查点> --backend batch --episodes 3 --threads 4 --output <新评估目录>
uv run --locked sim-rl evaluate key_door <新检查点> --backend panel --simulator pysim --episodes 3 --threads 4 --output <新评估目录>
uv run --locked sim-rl evaluate key_door <新检查点> --backend panel --simulator godot --episodes 3 --threads 4 --output <新评估目录>
```

Godot真实项目由场景生成回调创建，使用既有前端事务生成器。各评估位于 `runs/rl-monitor-phase-1/eval-<训练路径>-<后端>/`，完整九条命令和结论在 evaluations.json。没有打开真实浏览器或修改真实用户设置，结束后没有残留面板 / 仿真进程，用户的Godot编辑器未关闭。

## 文档与验证

- **sim-rl 根 README**：工作区结构、安装、新命令、版本1重训提示、包导航与新增场景步骤。
- **工具 README**：Scenario / 任务 / 网络 / 环境 / Stack / 检查点 / PPO接口与依赖方向。
- **场景 README**：原任务、奖励、网络、超参数、命令、交叉评估、编辑器演示、FAQ与历史吞吐整体迁入，新增本次分包复跑数据；新示例用v2输出目录。
- **AGENTS**：目录、依赖方向、任务状态归属、检查点版本与原边界 / 环境要求。
- **sim-front README、docs/README、roadmap**：同步工作区、场景包入口、显式场景命令和v2检查点，并注明监控仍待阶段2。没有修改冻结计划 / 历史交接。
- **uv sync --locked**：通过，38个锁定包，Torch仍2.14.1，pysim仍为同级editable依赖；锁只调整工作区成员与来源，没有更换第三方版本。
- **uv run --locked pytest**：最终 **72 passed，7.87秒**；日志 final-pytest.log，锁定同步日志 final-sync.log。唯一warning为已知Torch缺少NumPy提示，未额外安装NumPy。
- **迁移期间**：初轮收集发现漏调的Policy导入，修正后61项原测试通过，再加入计划要求的新测试；最后暂存检查发现两处文件末尾多余空行，已清理。最终检查无失败。
- **两仓git diff --check**：通过。sim-front仅说明与交接文档，按本阶段计划未运行其verify.sh；不涉及前端代码 / pysim变化。未复做真实编辑器GUI演示，编辑器结束和RST收尾由保留的默认回归覆盖。

所有执行产物在 sim-rl/runs/rl-monitor-phase-1/，不入库。sim-rl仅提交上述fdb412a，保持main；sim-front文档与本报告、索引同提交，由交接回复提供实际SHA。两个仓库都不推送。执行者在提交后停止，请Claude Code只验收阶段1的AC1–AC6；阶段2需用户另行授权。
